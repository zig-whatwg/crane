# Testing: A replacement held byte-identical to its reference copies the reference's bugs

**Date**: 2026-12-18
**Lesson**: Before a cross-check freezes a reference's output as the rule, read the reference's edge cases against the format's owner; byte identity with a buggy reference ships its bug twice.

**Why**: A faster encoder, parser or serializer is usually proved by comparing it with the one it replaces, byte for byte, over many inputs. That proof says the two agree. It says nothing about whether the reference is right, and the edge cases a reference gets wrong are rarely in the corpus: they appear only on a page that reaches them.

**What Happened**: Lane snap2 (GitHub #618) replaced std.json.Stringify on every CDP answer with an encoder compiled per type. A Debug cross-check panicked on any byte that differed from Stringify's. Reviewing the encoder turned up a NaN difference: Stringify quotes a float the f64 cast does not equal, so a NaN is the string "nan", and the encoder wrote it bare. The first fix matched Stringify. Reading the reference's float rule turned up the real bug: Stringify writes an infinity bare, `inf`, which is not JSON. A page reaches one with `aria-valuenow="Infinity"`, through std.fmt.parseFloat in the accessibility tree, and then no client can read getFullAXTree's answer. Chrome's crdtp encoder (json.cc, JSONEncoderHandler::HandleDouble) writes null for every non-finite double. The cross-check would have held the bug in place forever (GitHub #629).

**Fix**: The encoder writes null for a NaN or an infinity, the protocol owner's rule. The Debug cross-check records where it wrote each such null and reads Stringify's spelling there (`inf`, `-inf`, `"nan"`, `"-nan"`) as that null, so every other byte is still compared. The parse that let the infinity in now reads what the three engines read.

**Takeaway**: **List the reference's edge cases (non-finite numbers, invalid UTF-8, empty and huge values) and check each against the format's owner - here Chrome for CDP - before a byte-identity check makes them the rule; where the reference is wrong, the check must name the exception, not copy it.**
