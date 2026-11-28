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
(function() {
  "use strict";
  const internal = window.test_driver_internal;
  internal.in_automation = true;
  internal.click = __crane_test_driver_click;
  internal.send_keys = __crane_test_driver_send_keys;
  internal.action_sequence = __crane_test_driver_action_sequence;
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
    return __crane_test_driver_set_permission({
      descriptor: params.descriptor,
      state: params.state,
      origin,
    });
  };
  internal.bidi.emulation.set_geolocation_override = function(params = {}) {
    return __crane_test_driver_bidi_set_geolocation_override(params);
  };
  // A plain function, as upstream's is: tests call it with `new` too.
  window.test_driver.click = function(element) {
    return internal.click(element);
  };
})();
