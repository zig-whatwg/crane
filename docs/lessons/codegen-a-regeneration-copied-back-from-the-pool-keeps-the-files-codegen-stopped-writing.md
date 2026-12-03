# Codegen: A regeneration copied back from the pool keeps the files codegen stopped writing

**Date**: 2026-12-02
**Lesson**: Codegen writes the files it generates but deletes none, so a regeneration run in a pool mirror and copied back keeps every generated file that the IDL change made obsolete.

**Why**: The mirror is a copy of the lane's tree. Codegen run there with `--dest-root src/webidl/` rewrites what it still generates and leaves the rest. A tarball of the generated directories carries the stale files along, and an `rsync --delete` from that tarball deletes nothing that is still in it.

**What Happened**: Lane svgtyped1 (#96) replaced specs/supplementary/svg-geometry-aliases.idl (typedefs SVGRect, SVGPoint and SVGMatrix) with interfaces of those names. The regeneration it fetched from its mirror still held typedefs/SVGRect.zig, SVGPoint.zig and SVGMatrix.zig. Only `codegen-check` caught them, in the next test run: "typedefs/SVGRect.zig is committed but codegen no longer writes it".

**Fix**:
1. After copying a regeneration back, run `codegen-check` (`zig build test` runs it) before committing.
2. `git rm` each file it names as "committed but codegen no longer writes it".
3. Better still, remove the generated directories in the mirror before regenerating. `codegen-check` itself regenerates from scratch, as src/webidl/AGENTS.md advises.

**Takeaway**: **A copied-back regeneration adds and changes files but never removes one: when the IDL drops a definition, delete its generated file yourself, and let codegen-check name what you missed.**
