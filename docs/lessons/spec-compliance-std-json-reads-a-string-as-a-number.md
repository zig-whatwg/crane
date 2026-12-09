# Spec Compliance: std.json reads a string as a number

**Date**: 2026-12-09
**Lesson**: A protocol's typed params decoded with `std.json.parseFromValueLeaky` accept `"123"` for a number field and `"8080"` for an integer one; Chrome's crdtp refuses both with -32602 "Invalid parameters", so a field whose type the reference checks needs its own check.

**Why**: Zig's `std.json` decodes a `std.json.Value` into a struct leniently: its float and int branches (`std/json/static.zig` `innerParseFromValue`) take `.integer`, `.float`, `.number_string` and `.string` alike, parsing the string. crdtp decodes CDP params from CBOR by type: a string where a double is declared is "BINDINGS: double value expected". The DevTools dispatcher (src/devtools/dispatch.zig) decodes every generated `Params` this way, so every numeric param of every command takes a string.

**What Happened**: Lane cookie1's probe of Chrome for Testing 157 (tmp/probes/cookie1/probe1.mjs) sent `Network.setCookie` with `"expires":"123"`: Chrome answered -32602 "Invalid parameters". Crane's decoding of the same field as `?f64` read it as 123 seconds - a time in 1970 - and would have answered success while deleting the cookie of that name. The difference showed only because the probe tried a wrong type; no client sends one.

**Fix**: For the cookie params (src/devtools/cookies.zig `Param`), `expires` and `sourcePort` are `?std.json.Value`, and `Param.decoded` accepts only a JSON number (or null) before anything runs, answering "Invalid parameters" otherwise. The other generated `Params` still take a string for a number: a general fix belongs in the dispatcher (a strict decode of the generated types), not per command.

**Takeaway**: **A typed JSON decode is only as strict as its library: when the reference refuses a wrong type, probe a wrong type, and check the type yourself where the library converts it.**
