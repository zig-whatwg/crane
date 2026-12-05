# Workflow: A wpt-loss key is the subtest name trimmed, not the ab-compare text

**Date**: 2026-12-04
**Lesson**: When you write merge_gate's `wpt-loss` keys from ab-compare.txt, trim each subtest name. A name that ends in a space shows in the compare line as three spaces before `PASS ->`. merge_gate matches on the trimmed name, and it never trims a key in rulings.txt.

**Why**: merge_gate builds a subtest's key as `<test id> :: <subtest>` from the parsed compare, whose name has no trailing space. A key in rulings.txt is compared byte for byte (`parseRulings` strips only `\r`). An untrimmed key matches nothing, and merge_gate reports both "matched no finding" (a NOTE on the ruling) and the loss as REFUSED.

**What Happened**: Lane exposure2 wrote 1,079 keys for the approved exposure1 trade. One web-nfc idlharness subtest, `Stringification of new NDEFReadingEvent("reading", { message: {...} )`, ends in a space. Its key kept the space, and merge_gate refused that one loss while accepting the other 1,078.

**Fix**: Generate keys with the name stripped of surrounding whitespace (Python: `re.match(r'^\s+(/\S.*? :: .*?)\s+PASS -> \S+$', line)` then `.strip()`), and re-run merge_gate locally (`~/crane-bin/merge_gate --lane=<lane> --tip=<sha>`) to check that no `NOTE rulings.txt:N ... matched no finding` line is left.

**Takeaway**: **Trim every subtest name before writing it as a key, and treat "matched no finding" as a malformed key.**
