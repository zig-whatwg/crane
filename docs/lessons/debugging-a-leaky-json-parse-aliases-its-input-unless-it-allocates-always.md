# Debugging: A leaky JSON parse aliases its input unless it allocates always

**Date**: 2026-12-01
**Lesson**: `std.json.parseFromSliceLeaky(..., .{})` puts the arena's parsed values over the input text: a string with no escapes is a slice of the input. When the input lives in a buffer that is freed first (a CDP answer's `defer r.deinit()`), every such string dangles, even though the values themselves were allocated in the long-lived arena.

**Why**: The default `ParseOptions.allocate` is `.alloc_if_needed`. Only strings that must be unescaped are copied into the allocator; the others reference the source slice. The arena makes the values look owned, so nothing in the types warns that a string's bytes are someone else's.

**What Happened**: Lane mcp4 batch E1 added structuredContent to MCP answers. Three crashes appeared, all with the same cause: strings that pointed into CDP answers already freed.
- The structuredContent was built after the tool returned, from values read out of those answers.
- The snapshot tree pointed into the Accessibility answers. `capture` frees them on return, so building the JSON later segfaulted (snapshot.zig toJson, std.mem.startsWith).
- The configure_webauthn credentials pointed into the getCredentials answer.
- The third-party tool groups (third_party.zig discover) pointed into a Runtime.evaluate answer's `json_str`. They were parsed leaky, with the default options, into ctx.arena. The section's text read them after `discover` returned. It had passed until then only because the freed memory had not been reused yet.

**Fix**:
1. Parse with `.{ .allocate = .alloc_always }` when the parsed values must outlive the input buffer.
2. Build anything derived from a CDP answer inside the scope that owns the answer. Then copy it into the call's arena before returning (response.zig `ownJson`: stringify and parse again).
3. Treat "parsed into the arena" as owned only when the input itself is in that arena.

**Takeaway**: **An arena-parsed `std.json.Value` is only as long-lived as the text it was parsed from, unless the parse allocates always. Copy out before the answer's `deinit`.**
