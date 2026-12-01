# Workflow: A report parser ends a section on every line the section does not own - never on the shape of its own lines

**Date**: 2026-11-30
**Lesson**: When a gate reads another tool's report section by section, a section must end at any line that announces something else, matched by its prefix. Do not rely on the next line failing to look like one of the section's own lines.

**Why**: merge_gate read wpt_build_compare's `NEW differences` section as every TAB-holding line after its header, until a line it knew ended it (a gate line, `differences:`, `build compare:`, `STALE known differences`). build_compare later (lane gatefix2, queue 19) added `intermittent: seen|clean <test>\t<subtest>` lines after the NEW and STALE sections, for the next runs' `--history`. Each of them holds a TAB, so merge_gate kept reading them as NEW differences. No test covered the two tools together: build_compare's tests pinned its output, merge_gate's tests used a report written before the new lines existed.

**What Happened**: icon2's FULL A/B at 509077127 printed 4 NEW differences and then 8 `intermittent: clean` lines, one for each known intermittent entry the run did not show (tools/wpt_build_differences.txt entries 27-34). merge_gate refused all 12 lines as `NEW difference ... without a ruling`, including the 8 known-and-passing entries (queue 94). The red test, built from icon2's own bug-compare.txt, read `expected 4, found 12`.

**Fix**:
1. In the parser, match every line type the report prints by its prefix, and end the current section on any line that belongs to another type (`intermittent: ` now ends the NEW section, and is counted as a note).
2. Pin the parser to a real report of the producing tool (tools/merge_gate_fixtures/icon2-bug-compare-intermittent.txt), not to a report typed from memory.
3. When a tool adds a line type to a report that another tool reads, grep for that reader and add the new line to the reader's fixture in the same change.

**Takeaway**: **A section parser that stops only at the lines it expects reads every later addition to the report as its own: end each section by prefix, and pin the reader to the producer's real output.**
