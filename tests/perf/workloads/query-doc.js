// The query workloads' shared document and rows (GitHub #548; docs/performance.md, "What each
// workload measures"). Loaded by workloads/query-*.html after ../harness.js, in every engine: it
// uses only what the harness uses and what every browser has (the DOM, querySelector,
// innerHTML), and no Crane-only API. A page mounts its size ('small': about 3,000 elements,
// 'large': about 53,000) and registers its rows; the rows' names end with the size, so a report
// shows how each kind's cost scales.
//
// The document is made by string concatenation from the card's index alone (no random numbers),
// so every engine parses byte-for-byte the same page. It is a real-world-shaped page: sections
// of cards inside columns and rows, each card an article with a header (title, tag, link), a
// body that sits 1 to 8 wrapper divs deep (a list of four items with a leaf and a button each, a
// form with a label and an input) and a footer; about 60 classes, data and ARIA attributes.
// Elements per card: 27 plus its wrapper depth.
//
// Every row is a fixed `ops`; `run(n)` does n operations and keeps a sum in `this.sink` so no
// engine can drop the work. The selectors are the same strings in every engine. A selector a
// browser has not shipped (an engine without `:has()` or `:nth-child(... of ...)`) is probed in
// the row's setup, and the row is marked unsupported there (perf.Unsupported), never timed on
// an error.
(function () {
  'use strict';

  const SIZES = {
    // cards, cards per section
    small: { cards: 100, perSection: 20 },
    large: { cards: 1700, perSection: 20 },
  };
  const X = ['y', 'z', 'w'];

  function card(i) {
    const depth = (i % 8) + 1;
    const cls = 'card k' + (i % 12) + (i % 3 === 0 ? ' featured' : '') + (i % 11 === 0 ? ' pinned' : '') +
      (i % 17 === 0 ? ' hidden' : '') + ' u' + ((i * 7) % 30) + ' u' + ((i * 13) % 30);
    let h = '<article class="' + cls + '" id="c-' + i + '" role="article" data-rank="' + (i % 10) +
      '" data-x="' + X[i % 3] + '" data-testid="card-' + i + '">';
    h += '<header class="card-head flex items-center"><h3 class="title">Card ' + i + '</h3>' +
      '<span class="tag t' + (i % 7) + '">tag ' + (i % 7) + '</span>' +
      '<a class="link" href="/p/' + i + '" data-x="' + X[(i + 1) % 3] + '">Open ' + i + '</a></header>';
    for (let d = 0; d < depth; d++) {
      h += '<div class="w w' + d + (d % 2 ? ' flex' : '') + '"' + (d === depth - 1 && i % 5 === 0 ? ' data-x="y"' : '') +
        (d === 0 && i % 13 === 0 ? ' aria-hidden="true"' : '') + '>';
    }
    h += '<p class="text">Text <em>of</em> card ' + i + '</p><ul class="items">';
    for (let j = 0; j < 4; j++) {
      h += '<li class="item' + (j % 2 ? ' odd' : '') + (j === 3 ? ' last' : '') + ((i + j) % 4 === 0 ? ' hot' : '') +
        '" data-id="' + i + '-' + j + '"' + ((i + j) % 5 === 0 ? ' data-x="Y"' : '') + '>' +
        '<span class="leaf"' + (j === 2 ? ' tabindex="0"' : j === 3 ? ' tabindex="-1"' : '') + '>' + (j ? 'b' : 'a') + '</span>' +
        '<button class="btn' + (j === 0 ? ' primary' : '') + '" type="button" aria-label="Action ' + j + ' ' + i + '"' +
        (j === 1 ? ' aria-expanded="false"' : '') + (j === 3 && i % 6 === 0 ? ' disabled' : '') + '>Go ' + j + '</button></li>';
    }
    h += '</ul><form class="reply" role="form"><label for="f-' + i + '">Reply ' + i + '</label>' +
      '<input id="f-' + i + '" name="f' + (i % 5) + '" type="text"' + (i % 4 === 0 ? ' aria-required="true"' : '') +
      (i % 9 === 0 ? ' disabled' : '') + '><button type="submit" class="btn">Send</button></form>';
    for (let d = 0; d < depth; d++) h += '</div>';
    h += '<footer class="card-foot"><span class="meta">' + (i % 7) + ' replies</span>' +
      '<a class="link" href="/q/' + i + '">more</a></footer></article>';
    return h;
  }

  function documentHtml(size) {
    const s = SIZES[size];
    const parts = ['<nav id="top" aria-label="Main"><a href="/">Home</a><a href="/news">News</a><a href="/about">About</a></nav>',
      '<main id="app" class="page"><div class="col"><div class="row">'];
    for (let i = 0; i < s.cards; i++) {
      if (i % s.perSection === 0) parts.push('<section class="group g' + ((i / s.perSection) % 8) + '" id="s-' + (i / s.perSection) +
        '"><h2 class="group-title">Group ' + (i / s.perSection) + '</h2>');
      parts.push(card(i));
      if (i % s.perSection === s.perSection - 1 || i === s.cards - 1) parts.push('</section>');
    }
    parts.push('</div></div></main><footer id="bottom"><a href="/terms">Terms</a></footer>');
    return parts.join('');
  }

  // The selector kinds of #548, each a selector the document has matches for.
  const KINDS = [
    ['attr-presence', 'attr', '[data-x]'],
    ['attr-equals', 'attr', '[data-x="y"]'],
    ['attr-prefix', 'attr', 'a[href^="/p/1"]'],
    ['attr-substring', 'attr', 'a[href*="/p/12"]'],
    ['attr-case-insensitive', 'attr', '[data-x="Y" i]'],
    ['nth-child-of', 'structural', 'li:nth-child(2n+1 of .hot)'],
    ['nth-of-type', 'structural', 'li:nth-of-type(2n)'],
    ['first-child', 'structural', 'li:first-child'],
    ['only-child', 'structural', 'em:only-child'],
    ['is', 'logical', '.card :is(h3, .tag, a.link)'],
    ['where', 'logical', ':where(.card-head, .card-foot) > a'],
    ['not-list', 'logical', 'li:not(.hot, .last, [data-x="Y"])'],
    ['has', 'relational', 'article:has(li.hot > .leaf)'],
    ['sibling-general', 'relational', '.title ~ .link'],
    ['sibling-adjacent', 'relational', '.title + .tag'],
    ['long-compound', 'compound', 'article.card.featured.k3[data-rank="3"][role="article"][data-testid^="card-"]:not(.pinned):not(.hidden)'],
  ];
  // Per family: four selectors, hits and misses in turn, for the querySelector and matches rows.
  const FAMILIES = {
    attr: ['[data-x="y"]', 'a[href^="/nope"]', '[data-x="Y" i]', '[data-nope]'],
    structural: ['li:nth-child(2n+1 of .hot)', 'li:nth-child(2n+1 of .nope)', 'li:first-child', 'em:only-child.nope'],
    logical: ['.card :is(h3, .tag, a.link)', ':is(.nope, .nada) > li', 'li:not(.hot, .last)', ':where(.nope) a'],
    relational: ['article:has(li.hot > .leaf)', 'article:has(.nope)', '.title ~ .link', '.nope + .tag'],
    compound: [
      'article.card.featured.k3[data-rank="3"][role="article"][data-testid^="card-"]:not(.pinned):not(.hidden)',
      'article.card.featured.k3[data-rank="3"][role="nope"]:not(.pinned):not(.hidden)',
      'section.group article.card.featured > .w.w0 .items li.hot > span.leaf',
      'section.group article.card.pinned.hidden .w.w7 .btn.nope',
    ],
  };
  // A mix of 32 different selectors: the kinds and variants of them.
  const MIX = KINDS.map((k) => k[2]).concat([
    '#c-7 .leaf', '.k5 > header > .tag', 'a.link[href$="9"]', 'li.item.odd:not(.last)',
    'article:not(.featured) > footer', 'ul.items > li:last-child', 'h3.title', '.w3 > .w4 > .w5',
    'button[aria-label^="Action 2"]', 'input[name="f3"]', 'label[for]', 'span.tag.t2',
    'section > h2.group-title', '.card.pinned', 'li:nth-last-child(2)', 'p.text > em',
  ]);

  function probe(selector) {
    try { document.querySelector(selector); } catch (e) { throw new perf.Unsupported('selector not supported: ' + selector); }
  }

  let current = null;

  // Makes the page's document; returns { size, cards, elements }.
  function mount(size) {
    const root = document.createElement('div');
    root.id = 'root';
    document.body.appendChild(root);
    root.innerHTML = documentHtml(size);
    const elements = document.getElementsByTagName('*').length;
    current = { size, cards: SIZES[size].cards, elements, root };
    lookups();
    selectorKinds();
    mixes();
    agent();
    return current;
  }

  // Each row's operations [small document, large document], fixed. Chosen from a first run of
  // the rows in Crane and Chrome (Linux, 2026-12-16) so that a sample takes Crane about 40 ms (at
  // most 100) and Chrome as long as that allows, as the older rows' samples do; a sample that
  // reads 100 times the timer's resolution or more is a sample of the work, not the clock.
  const OPS = {
    'get-element-by-id-hit': [100000, 100000],
    'get-element-by-id-miss': [100000, 100000],
    'get-element-by-id-renamed': [15000, 15000],
    'get-elements-by-tag-live': [1500, 100],
    'get-elements-by-name': [6000, 6000],
    'get-elements-by-name-mutated': [500, 30],
    'closest-hit': [200000, 150000],
    'closest-miss': [100000, 100000],
    'qsa-attr-presence': [1000, 60],
    'qsa-attr-equals': [1000, 60],
    'qsa-attr-prefix': [1500, 90],
    'qsa-attr-substring': [1500, 90],
    'qsa-attr-case-insensitive': [1000, 60],
    'qsa-nth-child-of': [1500, 70],
    'qsa-nth-of-type': [1500, 80],
    'qsa-first-child': [1500, 90],
    'qsa-only-child': [1000, 100],
    'qsa-is': [400, 20],
    'qsa-where': [1500, 80],
    'qsa-not-list': [1000, 60],
    'qsa-has': [800, 50],
    'qsa-sibling-general': [1000, 60],
    'qsa-sibling-adjacent': [1000, 70],
    'qsa-long-compound': [2000, 100],
    'qs-attr': [2500, 150],
    'qs-structural': [3000, 200],
    'qs-logical': [2000, 100],
    'qs-relational': [2000, 100],
    'qs-compound': [2500, 150],
    'matches-attr': [250000, 250000],
    'matches-structural': [250000, 250000],
    'matches-logical': [250000, 250000],
    'matches-relational': [250000, 250000],
    'matches-compound': [250000, 250000],
    'qsa-mix': [960, 64],
    'qs-mix': [32000, 32000],
    'matches-mix': [250000, 250000],
    'qsa-generated': [1500, 90],
    'agent-by-role': [150, 10],
    'agent-by-text': [18, 1],
    'agent-by-label': [1000, 60],
    'agent-by-test-id': [2500, 6000],
    'agent-aria-scan': [80, 4],
    'agent-interactive': [50, 2],
  };

  // The rows by name, without the 'query.' prefix and the size: a page registers each one in its
  // own source, `perf.add('query.<name>-<size>', queryDoc.row('<name>'))`, because the suite check
  // (perf_bench check-suite) reads a page's own text for its workload names.
  const rows = {};
  function add(base, spec) {
    const ops = OPS[base];
    if (!ops) throw new Error('no ops for query row ' + base);
    spec.ops = ops[current.size === 'small' ? 0 : 1];
    rows[base] = spec;
  }

  // `count` elements spread evenly over the document's elements of a kind (a selector).
  function spread(selector, count) {
    const all = document.querySelectorAll(selector);
    const out = [];
    for (let i = 0; i < count; i++) out.push(all[Math.floor(i * all.length / count)]);
    return out;
  }

  function lookups() {
    const n = current.cards;
    add('get-element-by-id-hit', {
      run(c) { let k = 0; for (let i = 0; i < c; i++) { const e = document.getElementById('c-' + (i % n)); if (e) k++; } this.sink = k; },
    });
    add('get-element-by-id-miss', {
      run(c) { let k = 0; for (let i = 0; i < c; i++) { const e = document.getElementById('x-' + (i % n)); if (e) k++; } this.sink = k; },
    });
    // The id changed and looked up under the new and the old: the lookup table's update.
    add('get-element-by-id-renamed', {
      run(c) {
        let k = 0;
        for (let i = 0; i < c; i++) {
          const j = i % n;
          const e = document.getElementById('c-' + j);
          e.id = 'r-' + j;
          if (document.getElementById('r-' + j) === e) k++;
          if (document.getElementById('c-' + j) === null) k++;
          e.id = 'c-' + j;
        }
        this.sink = k;
      },
    });
    // A live collection, read after a mutation of the tree it covers: each op appends a list
    // item or removes it, then reads the collection's length and an item.
    add('get-elements-by-tag-live', {
      setup() { this.items = document.getElementsByTagName('li'); this.list = document.querySelector('ul.items'); this.extra = null; },
      run(c) {
        let k = 0;
        for (let i = 0; i < c; i++) {
          if (this.extra) { this.list.removeChild(this.extra); this.extra = null; }
          else { this.extra = document.createElement('li'); this.list.appendChild(this.extra); }
          k += this.items.length + this.items[i % 50].tagName.length;
        }
        if (this.extra) { this.list.removeChild(this.extra); this.extra = null; }
        this.sink = k;
      },
    });
    add('get-elements-by-name', {
      run(c) { let k = 0; for (let i = 0; i < c; i++) { const l = document.getElementsByName('f' + (i % 5)); k += l.length + l[i % 20].id.length; } this.sink = k; },
    });
    // The name changed on one input, then looked up under its new name.
    add('get-elements-by-name-mutated', {
      setup() { this.inputs = spread('input', 20); },
      run(c) {
        let k = 0;
        for (let i = 0; i < c; i++) {
          const e = this.inputs[i % 20];
          e.setAttribute('name', 'g' + (i % 3));
          k += document.getElementsByName('g' + (i % 3)).length;
          e.setAttribute('name', 'f' + (i % 5));
        }
        this.sink = k;
      },
    });
    // closest() from the deepest nodes: 256 leaves, the nearest article (a hit 8 to 15 steps up)
    // and a class nothing has (the walk to the root).
    add('closest-hit', {
      setup() { this.leaves = spread('.w7 .leaf, .w6 .leaf, .w5 .leaf', 256); },
      run(c) { let k = 0; for (let i = 0; i < c; i++) if (this.leaves[i % 256].closest('article.card')) k++; this.sink = k; },
    });
    add('closest-miss', {
      setup() { this.leaves = spread('.w7 .leaf, .w6 .leaf, .w5 .leaf', 256); },
      run(c) { let k = 0; for (let i = 0; i < c; i++) if (this.leaves[i % 256].closest('.nothing-has-this')) k++; this.sink = k; },
    });
  }

  function selectorKinds() {
    for (const kind of KINDS) {
      const sel = kind[2];
      add('qsa-' + kind[0], {
        setup() { probe(sel); },
        run(c) { let k = 0; for (let i = 0; i < c; i++) k += document.querySelectorAll(sel).length; this.sink = k; },
      });
    }
    for (const fam of Object.keys(FAMILIES)) {
      const sels = FAMILIES[fam];
      // querySelector: two hits and two misses; the misses scan the whole document.
      add('qs-' + fam, {
        setup() { for (const s of sels) probe(s); },
        run(c) { let k = 0; for (let i = 0; i < c; i++) if (document.querySelector(sels[i % 4])) k++; this.sink = k; },
      });
      // matches: 256 elements spread over the document (articles, titles, tags, links, items,
      // leaves, ems and buttons) against the family's four selectors.
      add('matches-' + fam, {
        setup() {
          for (const s of sels) probe(s);
          this.els = [];
          const per = ['article', 'h3', '.tag', 'header > .link', 'li.item', '.leaf', 'em', '.btn'];
          for (const p of per) for (const e of spread(p, 32)) this.els.push(e);
        },
        run(c) { let k = 0; const els = this.els; for (let i = 0; i < c; i++) if (els[i % els.length].matches(sels[(i + (i >> 8)) % 4])) k++; this.sink = k; },
      });
    }
  }

  function mixes() {
    add('qsa-mix', {
      setup() { for (const s of MIX) probe(s); },
      run(c) { let k = 0; for (let i = 0; i < c; i++) k += document.querySelectorAll(MIX[i % 32]).length; this.sink = k; },
    });
    add('qs-mix', {
      setup() { for (const s of MIX) probe(s); },
      run(c) { let k = 0; for (let i = 0; i < c; i++) if (document.querySelector(MIX[i % 32])) k++; this.sink = k; },
    });
    add('matches-mix', {
      setup() {
        for (const s of MIX) probe(s);
        this.els = [];
        const per = ['article', 'h3', '.tag', 'header > .link', 'li.item', '.leaf', 'em', '.btn'];
        for (const p of per) for (const e of spread(p, 32)) this.els.push(e);
      },
      run(c) { let k = 0; const els = this.els; for (let i = 0; i < c; i++) if (els[i % els.length].matches(MIX[(i * 7 + (i >> 8)) % 32])) k++; this.sink = k; },
    });
    // Selectors made per operation: none is parsed twice in a row, so a cache of the last
    // selector, or of a few, carries nothing.
    add('qsa-generated', {
      run(c) {
        const n = current.cards;
        let k = 0;
        for (let i = 0; i < c; i++) {
          let s;
          switch (i % 6) {
            case 0: s = '[data-id="' + (i % n) + '-' + (i % 4) + '"]'; break;
            case 1: s = '.k' + (i % 12) + '.t' + (i % 7); break;
            case 2: s = '#c-' + (i % n) + ' .leaf'; break;
            case 3: s = 'article[data-rank="' + (i % 10) + '"] > header .tag.t' + (i % 7); break;
            case 4: s = 'a[href="/p/' + (i % n) + '"]'; break;
            default: s = 'li[data-id^="' + (i % n) + '-"]:not(.last)'; break;
          }
          k += document.querySelectorAll(s).length;
        }
        this.sink = k;
      },
    });
  }

  // Typical agent and testing-library queries, written the way those libraries write them
  // (a candidate selector, then a filter in script).
  function agent() {
    const n = current.cards;
    add('agent-by-role', {
      run(c) {
        let k = 0;
        for (let i = 0; i < c; i++) {
          const want = 'Action ' + (i % 4) + ' ' + (i % n);
          const cands = document.querySelectorAll('button, [role="button"], input[type="button"], input[type="submit"], input[type="reset"], summary');
          for (let j = 0; j < cands.length; j++) {
            const e = cands[j];
            const label = e.getAttribute('aria-label') || e.textContent.trim();
            if (label === want) k++;
          }
        }
        this.sink = k;
      },
    });
    // getByText: every element whose own text nodes read the wanted text.
    add('agent-by-text', {
      run(c) {
        let k = 0;
        for (let i = 0; i < c; i++) {
          const want = 'Open ' + (i % n);
          const all = document.querySelectorAll('*');
          for (let j = 0; j < all.length; j++) {
            const nodes = all[j].childNodes;
            let text = '';
            for (let m = 0; m < nodes.length; m++) if (nodes[m].nodeType === 3) text += nodes[m].textContent;
            if (text.trim() === want) k++;
          }
        }
        this.sink = k;
      },
    });
    // getByLabelText: the label with the wanted text, then the control it names.
    add('agent-by-label', {
      run(c) {
        let k = 0;
        for (let i = 0; i < c; i++) {
          const want = 'Reply ' + (i % n);
          const labels = document.querySelectorAll('label');
          for (let j = 0; j < labels.length; j++) {
            if (labels[j].textContent.trim() === want && document.getElementById(labels[j].getAttribute('for'))) k++;
          }
        }
        this.sink = k;
      },
    });
    add('agent-by-test-id', {
      run(c) { let k = 0; for (let i = 0; i < c; i++) if (document.querySelector('[data-testid="card-' + ((i * 37) % n) + '"]')) k++; this.sink = k; },
    });
    // An ARIA attribute scan: every element that has an accessibility attribute, its role and
    // label read.
    add('agent-aria-scan', {
      run(c) {
        let k = 0;
        for (let i = 0; i < c; i++) {
          const els = document.querySelectorAll('[aria-label], [aria-labelledby], [aria-describedby], [aria-hidden="true"], [aria-expanded], [aria-required], [role]');
          for (let j = 0; j < els.length; j++) {
            const e = els[j];
            k += (e.getAttribute('role') || '').length + (e.getAttribute('aria-label') || '').length;
          }
        }
        this.sink = k;
      },
    });
    // The elements an agent can act on, minus those hidden by an ancestor.
    add('agent-interactive', {
      run(c) {
        let k = 0;
        for (let i = 0; i < c; i++) {
          const els = document.querySelectorAll('a[href], button:not([disabled]), input:not([type="hidden"]):not([disabled]), select, textarea, [tabindex]:not([tabindex="-1"]), [contenteditable="true"], summary');
          for (let j = 0; j < els.length; j++) if (!els[j].closest('[aria-hidden="true"], [hidden]')) k++;
        }
        this.sink = k;
      },
    });
  }

  function row(base) {
    if (!rows[base]) throw new Error('no query row ' + base);
    return rows[base];
  }

  globalThis.queryDoc = { mount, row, documentHtml };
})();
