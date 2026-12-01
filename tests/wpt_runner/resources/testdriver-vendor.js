// Crane's testdriver vendor file.
//
// WPT's extension point for an automation backend is /resources/testdriver-vendor.js,
// which upstream ships empty and every browser's harness replaces (wptrunner,
// Chromium's web_tests, WebKit's LayoutTests). Crane's WPT runner serves THIS file
// in its place, to the test document and to every frame and popup document the test
// loads (tests/wpt_runner/wpt_browser.zig, src/html/embedder_scripts.zig).
//
// It is wiring only. Each command is a native the runner defines on this realm before
// this file runs: tests/wpt_runner/test_driver.zig, the WebDriver remote end. The
// natives return promises that settle once the command's events have been dispatched.
//
// One deviation from upstream testdriver.js, because Crane has no layout: test_driver.click
// hit-tests the element with getClientRects() and elementsFromPoint() before it reaches
// test_driver_internal, and without boxes that test rejects every click. Here click goes
// straight to the native, which treats a connected element as in view and unobscured,
// and clicks the element itself (WebDriver's in-view centre point, with no coordinates).
//
// The element argument of click, send_keys and a pointerMove origin reaches a native as
// wptrunner's client sends it (lane loaf2, queue 53, [ruling loaf2-1]): the element's
// context (its window) and its selector array, taken when the test calls test_driver.
// The native finds the element by them only when the command runs, as wptrunner's
// executor does with WebDriver's Find Elements - so a command reaches whatever element is
// at that path then (long-animation-frame/loaf-first-ui-event.html passes in every
// browser's wpt.fyi run only through that). The functions below are copied from
// wptrunner's own client; their license follows.
(function() {
  "use strict";

  // --- Copied from web-platform-tests, tools/wptrunner/wptrunner/testdriver-extra.js
  // (https://github.com/web-platform-tests/wpt at 2358bd48357992d5f3f9d6aaa2040aa018aaa093):
  // get_context, get_selector and get_selector_array, unchanged.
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
  // --- End of the copy from testdriver-extra.js.

  const internal = window.test_driver_internal;
  internal.in_automation = true;
  // testdriver-extra.js's test_driver_internal.click and send_keys: the
  // element's selector array and context, then the command.
  internal.click = function(element) {
    const selectors = get_selector_array(element);
    const context = get_context(element);
    return __crane_test_driver_click(selectors, context);
  };
  internal.send_keys = function(element, keys) {
    const selectors = get_selector_array(element);
    const context = get_context(element);
    return __crane_test_driver_send_keys(selectors, keys, context);
  };
  // testdriver-extra.js's test_driver_internal.action_sequence: each element
  // origin of a pointerMove becomes {selectors}, and the actions' context is
  // their elements' window.
  internal.action_sequence = function(actions, context = null) {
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
    return __crane_test_driver_action_sequence(actions, context);
  };
  internal.minimize_window = __crane_test_driver_minimize_window;
  internal.set_window_rect = __crane_test_driver_set_window_rect;
  internal.get_window_rect = __crane_test_driver_get_window_rect;
  internal.get_all_cookies = __crane_test_driver_get_all_cookies;
  internal.get_named_cookie = __crane_test_driver_get_named_cookie;
  internal.delete_all_cookies = __crane_test_driver_delete_all_cookies;
  internal.set_permission = __crane_test_driver_set_permission;
  internal.get_computed_role = __crane_test_driver_get_computed_role;
  internal.get_computed_label = __crane_test_driver_get_computed_label;
  // WebAuthn's WebDriver extension commands (WebAuthn 11.3-11.10): their
  // JSON parameters cross as JSON text, the remote end's request bodies.
  internal.add_virtual_authenticator = function(config, context = null) {
    return __crane_test_driver_add_virtual_authenticator(JSON.stringify(config), context);
  };
  internal.remove_virtual_authenticator = function(authenticator_id, context = null) {
    return __crane_test_driver_remove_virtual_authenticator(authenticator_id, context);
  };
  internal.add_credential = function(authenticator_id, credential, context = null) {
    return __crane_test_driver_add_credential(authenticator_id, JSON.stringify(credential), context);
  };
  internal.get_credentials = function(authenticator_id, context = null) {
    return __crane_test_driver_get_credentials(authenticator_id, context);
  };
  internal.remove_credential = function(authenticator_id, credential_id, context = null) {
    return __crane_test_driver_remove_credential(authenticator_id, credential_id, context);
  };
  internal.remove_all_credentials = function(authenticator_id, context = null) {
    return __crane_test_driver_remove_all_credentials(authenticator_id, context);
  };
  // testdriver.js documents `uv` as the flag itself; wptrunner sends it as
  // the Set User Verified Parameters ({isUserVerified}). Both are taken.
  internal.set_user_verified = function(authenticator_id, uv, context = null) {
    const parameters = typeof uv === "boolean" ? {isUserVerified: uv} : uv;
    return __crane_test_driver_set_user_verified(authenticator_id, JSON.stringify(parameters), context);
  };
  internal.set_credential_properties = function(authenticator_id, credential_id, properties, context = null) {
    return __crane_test_driver_set_credential_properties(authenticator_id, credential_id, JSON.stringify(properties), context);
  };
  // WebDriver BiDi's log.entryAdded (test_driver.bidi.log.entry_added): the runner
  // subscribes the session and emits each log.Entry as JSON to `emit`, which hands the
  // event object to the listeners `on` added.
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
  // WebDriver BiDi permissions.setPermission & emulation.setGeolocationOverride.
  internal.bidi.permissions.set_permission = function(params = {}) {
    const origin = params.origin ? new URL(params.origin, location.href).origin : undefined;
    // `true`: a WebDriver BiDi command, which runs beside the classic ones
    // (wptrunner's AsyncCallbackHandler).
    return __crane_test_driver_set_permission({
      descriptor: params.descriptor,
      state: params.state,
      origin,
    }, null, true);
  };
  internal.bidi.emulation.set_geolocation_override = function(params = {}) {
    return __crane_test_driver_bidi_set_geolocation_override(params);
  };
  // A plain function, as upstream's is: tests call it with `new` too.
  window.test_driver.click = function(element) {
    return internal.click(element);
  };
})();
