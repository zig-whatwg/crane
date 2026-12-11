# Testing: A step_func-wrapped callback sees the Test as `this`

**Date**: 2026-12-11
**Lesson**: testharness.js's `t.step_func(fn)` and `t.step_func_done(fn)` call `fn` with `this` = the Test object, so a test that hands a wrapped function to an API and asserts the callback this value inside it can never pass.

**Why**: `Test.prototype.step_func(func, this_obj)` sets `this_obj` to the Test when called with one argument, and the returned wrapper runs `test.step(func, this_obj, ...arguments)`, which calls `func.apply(this_obj, ...)`. The `this` the API passed to the wrapper is dropped. The arguments survive, so the rest of such a test passes and only the `this` assertion fails, which looks like an engine bug.

**What Happened**: Lane conf2 (GH #257): `crane/timers-arguments-and-conversion.html` asserted `assert_equals(this, window, "callback this value")` inside `setTimeout(t.step_func_done(function (a, b, c) {...}), 0, 1, "two")`, and the same for setInterval. Crane failed both cases with `got object "[object Object]"` for months. A three-browser probe showed Chrome 157, Firefox 161 and Safari 27.0.1 failing with exactly that message. Crane's timer passes the WindowProxy correctly (HTML timer initialization steps 8.3-8.4; `page_realm.invokeCallbackFunction` with `.global_this`).

**Fix**: Give the API the plain function, read `this` (and `arguments.length`) in it first, then assert inside `t.step`:
```js
setTimeout(function (a, b) {
  const thisValue = this, argumentCount = arguments.length;
  t.step(() => {
    assert_equals(thisValue, window, "callback this value");
    assert_equals(argumentCount, 2);
  });
  t.done();
}, 0, 1, "two");
```
The fixed file passes 8/8 in Crane and in all three browsers.

**Takeaway**: **To test a callback this value, never wrap the callback in step_func: the wrapper calls it with the Test as `this`. Read `this` in a plain function and assert it inside t.step.**
