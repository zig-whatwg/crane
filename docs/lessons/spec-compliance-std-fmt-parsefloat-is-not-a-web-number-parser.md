# Spec Compliance: std.fmt.parseFloat is not a web number parser

**Date**: 2026-12-18
**Lesson**: Zig's std.fmt.parseFloat takes "inf", "infinity", "nan" (any case), hex floats ("0x10") and digit separators ("1_000"), and gives an infinity for "1e400"; no web number grammar takes any of them.

**Why**: parseFloat parses Zig's own float literals plus the special values. An attribute, a CSS value or a JSON number read with it accepts text no browser reads as a number, and it can hand a NaN or an infinity to code that never expected one, all the way out to a serializer.

**What Happened**: The accessibility tree read aria-valuenow, -valuemin and -valuemax with parseFloat after trimming both ends. `aria-valuenow="Infinity"` became an AXValue of infinity, and the CDP encoder wrote it as a bare `inf`, which made getFullAXTree's whole answer unreadable (GitHub #629). Blink (StringToFloat), WebKit (String::toFloat) and Gecko (nsTStringRepr::ToDouble) all parse these attributes with double-conversion: leading whitespace, a decimal number, no infinity or NaN symbol, no hex, nothing after it, and in Gecko a non-finite result is an error.

**Fix**: Check the text against the grammar the web uses first, then call parseFloat on what passed, and refuse a non-finite result (accessibility_tree.zig `decimalNumber`). HTML's own numbers have their own rules (the "rules for parsing floating-point number values"); use those where HTML is the spec.

**Takeaway**: **Never hand page text straight to std.fmt.parseFloat: validate the web grammar first, and treat a NaN or an infinity from it as no number.**
