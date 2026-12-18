// Crane's benchmark harness (docs/performance.md, "The harness"): the same file in Crane,
// Chrome, Firefox, Safari and Lightpanda. It uses only what every one of them has - fetch,
// performance.now(), promises, URLSearchParams - and reports to the benchmark server
// (tools/perf_bench/server.zig) with a POST to /__perf/mark for each mark. The server reads
// the engine's process set (CPU, instructions, memory) when each mark arrives and answers
// only after it has, so the page is idle while it is read.
//
// A page declares its workloads and the harness runs them on its load event:
//   perf.add(name, { ops, setup(), run(n), teardown() })   timed: `run(ops)` is one sample
//   perf.chain(name, ready)                                the page is one step of a chain;
//                                                          `ready()`, when given, returns a promise
//                                                          the page is ready at (an app's data
//                                                          rendered), else the load event is
//   perf.idle(name)                                        the page loads and is left alone
//   perf.retain(name, { setup(n), create(n) })             objects made and kept: the footprint is
//                                                          read before `create(count)` and after,
//                                                          each time after a collection where the
//                                                          engine lets a page ask for one, and
//                                                          `settle` ms of idle time
//   perf.mcp(tool, args, n)                                in a timed workload's run, on a page the
//                                                          suite marks "mcp": the runner calls MCP
//                                                          tool `tool` with `args` on this page `n`
//                                                          times before the returned promise settles
//                                                          (GitHub #557; a Crane build's MCP server,
//                                                          tools/perf_bench/runner.zig `McpLink`)
// `run` may return a promise; a sample then ends when it settles. `this` in setup, run and
// teardown is one object per workload, for its state. A setup that throws perf.Unsupported
// marks the workload unsupported in this engine (the message says what is missing).
//
// The URL's query: perf=<token> (from the runner), iterations, warmup, warmup_ms (the least time a
// timed workload's warm-up runs for, beside its `warmup` runs; the end mark says what it ran),
// steps (a chain's length), step (this document's place in the chain), settle (ms the page is left alone after
// each timed workload's teardown, and before its done mark, for the steady footprint the runner
// reads at the `settled` and `done` marks; a retained page's idle time before each reading),
// count (how many objects a retained page makes and keeps), collect (1: a memory-only pass of
// a lane's cost pair, `perf_bench run --collected` - after each timed workload's settled mark
// the page asks for a full collection, stays idle for the settle time again and posts a
// `collected` mark, so that the runner also reads what the workload keeps once its garbage is
// gone; no published round passes it, and without it the page does nothing it did not do
// before), pressure (1: the pressure pass, `perf_bench run --pressure`, with collect=1 - after
// each collection the page posts a `pressure` mark, which the runner answers only after it has
// sent the engine the critical memory-pressure notice over CDP (Memory.simulatePressureNotification),
// where it drives the engine over CDP: Crane's console in that pass ([ruling perf-2] and
// [ruling mempress1-3], 2026-11-30; tools/perf_bench/runner.zig `PressureLink`), as Chromium's
// memory_extras benchmark reads memory after ForceGarbageCollection and
// SimulateMemoryPressureNotification('critical') (tools/perf/contrib/memory_extras/memory_extras.py
// `_DumpMemory`); only that pass's collected figure is read, and without pressure=1 the page posts
// no such mark).
//
// A retained page (docs/performance.md, "Memory per element") holds everything it makes in
// `this` from setup on, so nothing it keeps is garbage at either reading; what `setup` makes
// (an array with a slot per object, a string to parse) is made before the first reading and
// held to the end, so the difference between the readings is the objects alone. A page makes
// one case and the runner launches each case in a fresh process: memory one case freed would
// otherwise stay in the allocators and make the next case read smaller.
(function () {
  'use strict';
  const params = new URLSearchParams(location.search);
  const token = params.get('perf') || '';
  const iterations = Math.max(1, +(params.get('iterations') || 10));
  const warmup = Math.max(0, +(params.get('warmup') || 3));
  // The least time a timed workload warms up for, beside its `warmup` runs (perf_bench
  // --warmup-ms, 200 by default; 0: the runs alone). After the idle time before a workload (the
  // settle time after the one before it) the CPU's clock is still rising: lane netthread1's
  // probe (GitHub #76, 2026-12-02) read fetch.loopback-stream's P cores at 1.5 GHz when its warm-up
  // began, climbing 0.4 GHz per 10 ms, so its 3 short runs and its samples (55 ms in all) were
  // timed on the rise - 1.3x the time it takes once the clock is up, with the same instructions.
  // A floor in time, as criterion (warm_up_time), JMH (timed warm-up iterations) and Google
  // Benchmark (min_warmup_time) have one. perf_bench asks for it on its default pass only: the
  // memory and pressure passes of a lane's cost pair pass warmup_ms=0 ([ruling netthread1-13]).
  const warmupMs = params.has('warmup_ms') ? Math.max(0, +params.get('warmup_ms') || 0) : 200;
  const steps = Math.max(0, +(params.get('steps') || 0));
  const step = Math.max(0, +(params.get('step') || 0));
  const settle = Math.max(0, +(params.get('settle') || 0));
  const count = Math.max(0, +(params.get('count') || 0));
  const collectAfterSettled = params.get('collect') === '1';
  const pressureAfterCollect = params.get('pressure') === '1';
  const idle = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
  const workloads = [];
  let chainName = null;
  let chainReady = null;
  let idleName = null;
  let retained = null;
  // The timed workload running now, which an `mcp` mark names.
  let currentWorkload = '';
  // What a retained page made, held until the page ends.
  let kept = null;

  class Unsupported extends Error {}

  async function post(type, body) {
    const message = Object.assign({ token, type }, body || {});
    try {
      const r = await fetch('/__perf/mark', {
        method: 'POST',
        body: JSON.stringify(message),
        headers: { 'Content-Type': 'application/json' },
        cache: 'no-store',
      });
      await r.text();
    } catch (e) {
      // Nothing to report to: the runner times the page out.
    }
  }

  function describe(e) {
    if (e && e.stack) return String(e.stack).slice(0, 2000);
    return String(e).slice(0, 2000);
  }

  // A page's uncaught errors go to the run's log: the engines without a console in the
  // runner's view still say what went wrong. The first `maxPostedErrors` of them, each with a
  // POST of its own; the rest are counted and the count is posted before the page's done mark.
  // Without the bound, a workload that reports many errors (reportError in a loop) timed the
  // harness's own POSTs, thousands in flight at once, not the workload (lane tpc, 2026-11-22).
  const maxPostedErrors = 20;
  let postedErrors = 0;
  let unpostedErrors = 0;
  function logError(message) {
    if (postedErrors < maxPostedErrors) {
      postedErrors++;
      post('log', { message });
    } else {
      unpostedErrors++;
    }
  }
  async function postUnpostedErrors() {
    if (unpostedErrors === 0) return;
    const count = unpostedErrors;
    unpostedErrors = 0;
    await post('log', { message: count + ' more error events, not posted one by one' });
  }
  addEventListener('error', (e) => { logError('error: ' + (e.message || describe(e.error))); });
  addEventListener('unhandledrejection', (e) => { logError('unhandled rejection: ' + describe(e.reason)); });

  async function runOne(w) {
    currentWorkload = w.name;
    const ctx = {};
    try {
      if (w.setup) await w.setup.call(ctx);
    } catch (e) {
      await post('error', { workload: w.name, message: describe(e), unsupported: e instanceof Unsupported });
      return;
    }
    try {
      // At least `warmup` runs, and on until `warmupMs` have passed since the first began.
      const w0 = performance.now();
      let warmupRuns = 0;
      while (warmupRuns < warmup || performance.now() - w0 < warmupMs) {
        const r = w.run.call(ctx, w.ops);
        if (r && typeof r.then === 'function') await r;
        warmupRuns++;
      }
      const warmed = { runs: warmupRuns, ms: performance.now() - w0 };
      await post('begin', { workload: w.name });
      const samples = [];
      for (let i = 0; i < iterations; i++) {
        const t0 = performance.now();
        const r = w.run.call(ctx, w.ops);
        if (r && typeof r.then === 'function') await r;
        samples.push(performance.now() - t0);
      }
      await post('end', { workload: w.name, ops: w.ops, wall_ms: samples, warmup: warmed });
    } catch (e) {
      await post('error', { workload: w.name, message: describe(e), unsupported: e instanceof Unsupported });
    }
    try {
      if (w.teardown) await w.teardown.call(ctx);
    } catch (e) {
      await post('log', { message: w.name + ' teardown: ' + describe(e) });
    }
    // What the workload kept, once it is over and the page has been idle a while.
    if (settle > 0) await idle(settle);
    await post('settled', { workload: w.name });
    // A collected pass: the same reading once more, after a full collection and the settle time
    // again - the collector's own schedule can no longer choose what is read. In the pressure
    // pass, after the critical memory-pressure notice too (the runner sends it before it answers
    // the `pressure` mark): the memory the collection freed has been given back.
    if (collectAfterSettled) {
      const method = await collect();
      if (pressureAfterCollect) await post('pressure', { workload: w.name });
      if (settle > 0) await idle(settle);
      await post('collected', { workload: w.name, gc: method });
    }
  }

  async function runTimed() {
    for (const w of workloads) await runOne(w);
    // The settle time was spent after the last workload: the done mark is the page's steady
    // footprint.
    await postUnpostedErrors();
    await post('done', {});
  }

  // A full collection, where the engine lets a page ask for one: the TestUtils Standard's
  // TestUtils.gc() (Crane's console), or gc() where the engine exposes it (Chrome with
  // --js-flags=--expose-gc). Twice, as gc_bench does: one pass can leave what only becomes
  // unreachable once the first has cleared what referenced it. Says which it used.
  async function collect() {
    if (typeof TestUtils === 'object' && TestUtils && typeof TestUtils.gc === 'function') {
      await TestUtils.gc();
      await TestUtils.gc();
      return 'TestUtils.gc';
    }
    if (typeof gc === 'function') {
      gc();
      gc();
      return 'gc';
    }
    return 'none';
  }

  // The JS heap where the engine tells a page (Chrome's performance.memory), else null.
  function jsHeap() {
    const m = performance.memory;
    return m && typeof m.usedJSHeapSize === 'number' ? m.usedJSHeapSize : null;
  }

  async function runRetained() {
    const w = retained;
    const ctx = {};
    kept = ctx;
    try {
      if (w.setup) await w.setup.call(ctx, count);
      let method = await collect();
      await idle(settle);
      await post('before', { workload: w.name, gc: method, js_heap: jsHeap() });
      const t0 = performance.now();
      const r = w.create.call(ctx, count);
      if (r && typeof r.then === 'function') await r;
      const ms = performance.now() - t0;
      method = await collect();
      await idle(settle);
      await post('after', { workload: w.name, ops: count, wall_ms: [ms], gc: method, js_heap: jsHeap() });
    } catch (e) {
      await post('error', { workload: w.name, message: describe(e), unsupported: e instanceof Unsupported });
    }
    await postUnpostedErrors();
    await post('done', { kept: kept === ctx });
  }

  async function runChain(loadMs) {
    await post('step', { workload: chainName, step, load_ms: loadMs });
    if (step + 1 < steps) {
      const next = new URL(location.href);
      next.searchParams.set('step', String(step + 1));
      location.assign(next.href);
    } else {
      await postUnpostedErrors();
      await post('done', {});
    }
  }

  function start() {
    // Time from this document's time origin (its navigation's start) to its load event.
    const loadMs = performance.now();
    // After the load event's task, so that nothing the page does in `load` is timed as a workload.
    setTimeout(async () => {
      if (chainName) {
        // A page that says when it is ready (its data rendered) is timed to then, or to its
        // load event if that is later.
        // The promise resolves with performance.now() at the moment the page was ready.
        const ready = chainReady && chainReady();
        if (ready && typeof ready.then === 'function') {
          let readyMs = loadMs;
          try {
            const t = await ready;
            readyMs = typeof t === 'number' ? t : performance.now();
          } catch (e) {
            await post('log', { message: chainName + ' ready failed: ' + describe(e) });
          }
          return runChain(Math.max(loadMs, readyMs));
        }
        return runChain(loadMs);
      }
      await post('loaded', { load_ms: loadMs });
      if (idleName) return;
      if (retained) return runRetained();
      runTimed();
    }, 0);
  }

  const perf = {
    Unsupported,
    add(name, spec) {
      workloads.push({ name, ops: spec.ops || 1, setup: spec.setup, run: spec.run, teardown: spec.teardown });
    },
    chain(name, ready) { chainName = name; chainReady = ready || null; },
    idle(name) { idleName = name; },
    retain(name, spec) { retained = { name, setup: spec.setup, create: spec.create }; },
    // The runner calls MCP tool `tool` with `args` `n` times on this page, and answers the mark
    // when they are done: one run of an `mcp` page's workload.
    mcp(tool, args, n) {
      return post('mcp', { workload: currentWorkload, tool, arguments: JSON.stringify(args || {}), ops: n || 1 });
    },
    // For a page's own scripts: a deterministic pseudo-random sequence, so every engine
    // gets the same data.
    random(seed) {
      let s = seed >>> 0 || 1;
      return () => {
        s ^= s << 13; s >>>= 0;
        s ^= s >>> 17;
        s ^= s << 5; s >>>= 0;
        return s / 4294967296;
      };
    },
  };
  globalThis.perf = perf;

  if (document.readyState === 'complete') start();
  else addEventListener('load', start, { once: true });
})();
