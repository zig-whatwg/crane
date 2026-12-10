// Crane's testdriver vendor file.
//
// WPT's extension point for an automation backend is /resources/testdriver-vendor.js,
// which upstream ships empty and every browser's harness replaces (wptrunner,
// Chromium's web_tests, WebKit's LayoutTests). Crane's WPT runner serves THIS file
// in its place, to the test document and to every frame and popup document the test
// loads (tests/wpt_runner/wpt_browser.zig, src/html/embedder_scripts.zig).
//
// It is wptrunner's own client half (tools/wptrunner/wptrunner/testdriver-extra.js,
// copied below): each test_driver call becomes an action message, {action, params},
// with an element given as its selector array and context, and a window as its
// testdriver window id (window.__wptrunner_id) - and the message goes to the runner,
// which runs it through Crane's shipped WebDriver remote end (src/webdriver) as
// wptrunner's executor runs it through a browser's (tests/wpt_runner/
// testdriver_client.zig). For now the message reaches the runner through one native,
// __crane_test_driver_action, defined on this realm before this file runs; lane
// vendor1 (GH #283) moves it to testdriver-extra.js's own message queue.
//
// One deviation from upstream testdriver.js, because Crane has no layout: test_driver.click
// hit-tests the element with getClientRects() and elementsFromPoint() before it reaches
// test_driver_internal, and without boxes that test rejects every click. Here click goes
// straight to test_driver_internal.click: WebDriver Element Click's in-view centre
// point (12.5.1 steps 5-7) is a renderer read, and the remote end treats a connected
// element as in view and unobscured (needs-renderer).
(function() {
  "use strict";

  // --- Copied from web-platform-tests, tools/wptrunner/wptrunner/testdriver-extra.js
  // (https://github.com/web-platform-tests/wpt at dbb019b7c929ad7a7f49ae83b06ac45f8bcc062b):
  // is_test_context, rand_int, to_hex, get_window_id, get_context, get_selector,
  // get_selector_array, create_context_action, and the test_driver_internal functions
  // below, unchanged; create_action sends through the runner's native instead of the
  // message queue.
  //
  // Copyright (c) web-platform-tests contributors
  //
  // Redistribution and use in source and binary forms, with or without modification, are
  // permitted provided that the following conditions are met:
  // 1. Redistributions of source code must retain the above copyright notice, this list of
  //    conditions and the following disclaimer.
  // 2. Redistributions in binary form must reproduce the above copyright notice, this list
  //    of conditions and the following disclaimer in the documentation and/or other
  //    materials provided with the distribution.
  // 3. Neither the name of the copyright holder nor the names of its contributors may be
  //    used to endorse or promote products derived from this software without specific
  //    prior written permission.
  //
  // THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY
  // EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF
  // MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL
  // THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
  // SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO,
  // PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
  // INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT,
  // STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF
  // THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

    // wptrunner's report marks the test window (__wptrunner_is_test_context). The
    // runner's report gains that mark with the message queue, when the served report
    // and this file move to wpt serve together; until then no window is marked, so
    // each context action names its window by its __wptrunner_id and the runner finds
    // it among the windows (wptrunner's ActionContext), the test window included.
    function is_test_context() {
      return !!window.__wptrunner_is_test_context;
    }

    // Code copied from /common/utils.js
    function rand_int(bits) {
        if (bits < 1 || bits > 53) {
            throw new TypeError();
        } else {
            if (bits >= 1 && bits <= 30) {
                return 0 | ((1 << bits) * Math.random());
             } else {
                var high = (0 | ((1 << (bits - 30)) * Math.random())) * (1 << 30);
                var low = 0 | ((1 << 30) * Math.random());
                return  high + low;
            }
        }
    }

    function to_hex(x, length) {
        var rv = x.toString(16);
        while (rv.length < length) {
            rv = "0" + rv;
        }
        return rv;
    }

    function get_window_id(win) {
        if (win == window && is_test_context()) {
            return null;
        }
        if (!win.__wptrunner_id) {
            // generate a uuid
            win.__wptrunner_id = [to_hex(rand_int(32), 8),
                                  to_hex(rand_int(16), 4),
                                  to_hex(0x4000 | rand_int(12), 4),
                                  to_hex(0x8000 | rand_int(14), 4),
                                  to_hex(rand_int(48), 12)].join("-");
        }
        return win.__wptrunner_id;
    }

    const get_context = function(element) {
        if (!element) {
            return null;
        }
        let elementWindow = element.ownerDocument.defaultView;
        if (!elementWindow) {
            throw new Error("Browsing context for element was detached");
        }
        return elementWindow;
    };

    const get_selector = function(element) {
        let selector;

        if (element.id) {
            const id = element.id;

            selector = "#";
            // escape everything, because it's easy to implement
            for (let i = 0, len = id.length; i < len; i++) {
                selector += '\\' + id.charCodeAt(i).toString(16) + ' ';
            }
        } else {
            // push and then reverse to avoid O(n) unshift in the loop
            let segments = [];
            let el = element;
            while (el && el.parentElement) {
                let segment = "*|" + el.localName;
                let nth = Array.prototype.indexOf.call(el.parentNode.children, el) + 1;
                segments.push(segment + ":nth-child(" + nth + ")");
                el = el.parentElement;
            }
            if (element.getRootNode() == element.ownerDocument) {
              segments.push(":root");
            } else {
              segments.push(":scope");
            }
            segments.reverse();

            selector = segments.join(" > ");
        }

        return selector;
    };

    const get_selector_array = function(element) {
        let selectors = [];
        let current = element;

        do {
            selectors.push(get_selector(current));
            current = current.getRootNode().host;
        } while (current);

        return selectors.reverse();
    };

    // Crane's change: the message goes to the runner through its native, which answers
    // as the message queue's executor does (the promise resolves with the action's
    // result, or rejects with "<status>: <message>").
    const create_action = function(name, params) {
        return __crane_test_driver_action({type: "action", action: name, params});
    };

    const create_context_action = function (name, context, params) {
        const context_params = {...params};
        if (context) {
            // A string context is already a WebDriver window handle,
            // only WindowProxy needs converting to an id.
            context_params.context = typeof context === "string" ?
                context : get_window_id(context);
        }
        if (context === null && !is_test_context()) {
            context_params.context = get_window_id(window);
        }
        return create_action(name, context_params);
    };

    window.test_driver_internal.in_automation = true;

    window.test_driver_internal.bidi.emulation.set_geolocation_override =
        function (params) {
            if ('coordinates' in params && 'error' in params) {
                throw new Error(
                    "`coordinates` and `error` are mutually exclusive in set_geolocation_override");
            }

            return create_action("bidi.emulation.set_geolocation_override", {
                // Default to the current window.
                contexts: [window],
                ...(params ?? {})
            });
        }

    window.test_driver_internal.bidi.permissions.set_permission = function (params) {
        return create_action("bidi.permissions.set_permission", {
            // Default to the current window's origin.
            origin: window.location.origin,
            ...params
        });
    };

    window.test_driver_internal.click = function(element) {
        const selectors = get_selector_array(element);
        const context = get_context(element);
        return create_context_action("click", context, {selectors});
    };

    window.test_driver_internal.delete_all_cookies = function(context=null) {
        return create_context_action("delete_all_cookies", context, {});
    };

    window.test_driver_internal.get_all_cookies = function(context=null) {
        return create_context_action("get_all_cookies", context, {});
    };

    window.test_driver_internal.get_computed_label = function(element) {
        const selectors = get_selector_array(element);
        const context = get_context(element);
        return create_context_action("get_computed_label", context, {selectors});
    };

    window.test_driver_internal.get_computed_role = function(element) {
        const selectors = get_selector_array(element);
        const context = get_context(element);
        return create_context_action("get_computed_role", context, {selectors});
    };

    window.test_driver_internal.get_named_cookie = function(name, context=null) {
        return create_context_action("get_named_cookie", context, {name});
    };

    window.test_driver_internal.minimize_window = function(context=null) {
        return create_context_action("minimize_window", context, {});
    };

    window.test_driver_internal.set_window_rect = function(rect, context=null) {
        return create_context_action("set_window_rect", context, {rect});
    };

    window.test_driver_internal.get_window_rect = function(context=null) {
        return create_context_action("get_window_rect", context, {});
    };

    window.test_driver_internal.send_keys = function(element, keys) {
        const selectors = get_selector_array(element);
        const context = get_context(element);
        return create_context_action("send_keys", context, {selectors, keys});
    };

    window.test_driver_internal.action_sequence = function(actions, context=null) {
        for (let actionSequence of actions) {
            if (actionSequence.type == "pointer") {
                for (let action of actionSequence.actions) {
                    // The origin of each action can only be an element or a string of a value "viewport" or "pointer".
                    if (action.type == "pointerMove" && typeof(action.origin) != 'string') {
                        let action_context = get_context(action.origin);
                        action.origin = {selectors: get_selector_array(action.origin)};
                        if (context !== null && action_context !== context) {
                            throw new Error("Actions must be in a single context");
                        }
                        context = action_context;
                    }
                }
            }
        }
        return create_context_action("action_sequence", context, {actions});
    };

    window.test_driver_internal.set_permission = function(permission_params, context=null) {
        return create_context_action("set_permission", context, {permission_params});
    };

    window.test_driver_internal.add_virtual_authenticator = function(config, context=null) {
        return create_context_action("add_virtual_authenticator", context, {config});
    };

    window.test_driver_internal.remove_virtual_authenticator = function(authenticator_id, context=null) {
        return create_context_action("remove_virtual_authenticator", context, {authenticator_id});
    };

    window.test_driver_internal.add_credential = function(authenticator_id, credential, context=null) {
        return create_context_action("add_credential", context, {authenticator_id, credential});
    };

    window.test_driver_internal.get_credentials = function(authenticator_id, context=null) {
        return create_context_action("get_credentials", context, {authenticator_id});
    };

    window.test_driver_internal.remove_credential = function(authenticator_id, credential_id, context=null) {
        return create_context_action("remove_credential", context, {authenticator_id, credential_id});
    };

    window.test_driver_internal.remove_all_credentials = function(authenticator_id, context=null) {
        return create_context_action("remove_all_credentials", context, {authenticator_id});
    };

    window.test_driver_internal.set_user_verified = function(authenticator_id, uv, context=null) {
        return create_context_action("set_user_verified", context, {authenticator_id, uv});
    };

    window.test_driver_internal.set_credential_properties = function(authenticator_id, credential_id, props, context=null) {
        return create_context_action("set_credential_properties", context, {authenticator_id, credential_id, props});
    };
  // --- End of the copy from testdriver-extra.js.

  // WebDriver BiDi's log.entryAdded (test_driver.bidi.log.entry_added): the runner
  // subscribes the session and emits each log.Entry as JSON to `emit`, which hands the
  // event object to the listeners `on` added.
  const internal = window.test_driver_internal;
  const logListeners = [];
  const emit = (json) => {
    const entry = JSON.parse(json);
    for (const listener of logListeners.slice()) listener(entry);
  };
  internal.bidi.log.entry_added.subscribe = async function(params = {}) {
    // Omitted contexts: the current browsing context; null: global.
    const contexts = params.contexts === undefined ? [window] : params.contexts;
    const id = __crane_test_driver_bidi_log_subscribe(emit, contexts === null, ...(contexts || []));
    return async function() {
      __crane_test_driver_bidi_log_unsubscribe(id);
    };
  };
  internal.bidi.log.entry_added.on = function(callback) {
    logListeners.push(callback);
    return function() {
      const index = logListeners.indexOf(callback);
      if (index !== -1) logListeners.splice(index, 1);
    };
  };
  // No layout: click goes straight to test_driver_internal.click (above). A plain
  // function, as upstream's is: tests call it with `new` too.
  window.test_driver.click = function(element) {
    return internal.click(element);
  };
})();
