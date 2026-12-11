// crane-wpt-runner-report
//
// Crane's WPT runner's testharnessreport.js. `wpt serve` serves it at
// /resources/testharnessreport.js in place of the stock file (a config alias the
// runner writes: tests/wpt_runner/wpt_server.zig), and the page fetches it over HTTP
// like any other script - exactly as wptrunner serves its own report
// (tools/wptrunner/wptrunner/environment.py, get_routes: the
// "/resources/testharnessreport.js" route over wptrunner/testharnessreport.js). It
// used to be handed to the parser by an engine hook only the runner installed, which
// no browser has (the user, 2026-11-09: "We should never special case something").
// The first line is the marker the runner checks before it trusts a server it adopts.
//
// What it does is what wptrunner's report does: harness settings, then a completion
// callback that hands the results to the runner, which reads them from the page
// (window.__wpt_results / __wpt_complete) as wptrunner's executor reads its message
// queue through WebDriver.
// wptrunner's report route serves executors/message-queue.js first (environment.py
// get_routes: "All testharness tests, even those that don't use testdriver, require
// `message-queue.js`"), so the runner's resume script finds the queue on every page.
// Copied from web-platform-tests (tools/wptrunner/wptrunner/executors/message-queue.js at
// dbb019b7c929ad7a7f49ae83b06ac45f8bcc062b; BSD-3-Clause, as testdriver-vendor.js says),
// unchanged between the BEGIN and END lines.
// ---- BEGIN executors/message-queue.js
(function() {
  if (window.__wptrunner_message_queue && window.__wptrunner_process_next_event) {
    // Another script already set up the testdriver infrastructure.
    return;
  }

  class MessageQueue {
    constructor() {
      this.item_id = 0;
      this._queue = [];
    }

    push(item) {
      let cmd_id = this.item_id++;
      item.id = cmd_id;
      this._queue.push(item);
      __wptrunner_process_next_event();
      return cmd_id;
    }

    shift() {
      return this._queue.shift();
    }
  }

  window.__wptrunner_testdriver_callback = null;
  window.__wptrunner_message_queue = new MessageQueue();
  window.__wptrunner_url = null;

  window.__wptrunner_process_next_event = function() {
    /* This function handles the next testdriver event. The presence of
       window.testdriver_callback is used as a switch; when that function
       is present we are able to handle the next event and when is is not
       present we must wait. Therefore to drive the event processing, this
       function must be called in two circumstances:
         * Every time there is a new event that we may be able to handle
         * Every time we set the callback function
       This function unsets the callback, so no further testdriver actions
       will be run until it is reset, which wptrunner does after it has
       completed handling the current action.
     */

    if (!window.__wptrunner_testdriver_callback) {
      return;
    }
    var data = window.__wptrunner_message_queue.shift();
    if (!data) {
      return;
    }

    var payload = undefined;

    switch(data.type) {
    case "complete":
      var tests = data.tests;
      var status = data.status;
      if (tests && status) {
        var subtest_results = tests.map(function(x) {
          return [x.name, x.status, x.message, x.stack];
        });
        payload = [status.status,
                   status.message,
                   status.stack,
                   subtest_results];
        clearTimeout(window.__wptrunner_timer);
      } else {
        // Non-testharness test.
        payload = [];
      }
      break;
    case "action":
      payload = data;
      break;
    default:
      return;
    }
    var callback = window.__wptrunner_testdriver_callback;
    window.__wptrunner_testdriver_callback = null;
    callback([__wptrunner_url, data.type, payload]);
  };
})();
// ---- END executors/message-queue.js
(function() {
  // As wptrunner's report does: this is the "main" test browsing context, whose
  // testdriver actions go to the runner itself rather than being posted to another
  // window (tools/wptrunner/wptrunner/testharnessreport.js; testdriver-extra.js
  // is_test_context).
  window.__wptrunner_is_test_context = true;

  if (typeof add_completion_callback !== "function") return;

  // No results table and no per-assertion bookkeeping: nothing reads either in a
  // headless run, and the table alone cost 2.16 ms per subtest (wptrunner's report
  // passes `output` too: 0 unless pausing after a test).
  try { setup({ output: false }); } catch (e) { console.log("[wpt runner] could not disable harness output: " + e); }

  // A `long` file's budget is the runner's (60 s): the harness keeps no timer of its
  // own, and the runner calls timeout() at its ceiling, so step_timeout waits stay
  // real time (tests/wpt_runner/config.zig, Timeout.explicitTimeout). Read the way
  // testharness.js reads it (WindowTestEnvironment.test_timeout): the document's
  // <meta name="timeout" content="long">.
  var metas = document.getElementsByTagName("meta");
  for (var i = 0; i < metas.length; i++) {
    if (metas[i].name === "timeout" && metas[i].content === "long") {
      try { setup({ explicit_timeout: true }); } catch (e) { console.log("[wpt runner] could not set an explicit timeout: " + e); }
      break;
    }
  }

  add_completion_callback(function(tests, harness_status) {
    try {
      window.__wpt_results = {
        status: harness_status ? harness_status.status : 0,
        message: harness_status ? (harness_status.message || null) : null,
        tests: (tests || []).map(function(t) {
          return { name: t.name, status: t.status, message: t.message || null };
        })
      };
    } catch (e) {
      window.__wpt_results = { status: 1, message: e.toString(), tests: [] };
    }
    window.__wpt_complete = true;
  });
  window.__wpt_results = null;
  window.__wpt_complete = false;
})();
