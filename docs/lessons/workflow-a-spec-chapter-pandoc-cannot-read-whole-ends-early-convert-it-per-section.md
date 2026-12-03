# Workflow: A spec chapter pandoc cannot read whole ends early - convert it per section

**Date**: 2026-12-02
**Lesson**: `specs/get` pipes a whole page through one pandoc run, and malformed markup in one table can end the conversion there, silently dropping every later section of the chapter.

**Why**: Pandoc's HTML reader gives up on a table it cannot parse and emits what it has so far, with no error and a zero exit status. The cleanup filter then runs on a valid but short Markdown file. The file looks fine at the top, and its size still looks like a spec chapter's.

**What Happened**: Lane svgtyped1 (#96) refreshed SVG 2's types, coords, struct and painting chapters from the editor's draft. The new coords.md was 53 KB against the cached 123 KB. It ended inside 8.11 "Object bounding box units", whose table has stray `<span>` lines between `<tr>` and `<td>`, and sections 8.12-8.15 were gone, including the DOM interfaces the lane needed (SVGTransform, SVGTransformList, SVGPreserveAspectRatio). painting.md had lost a quarter of its size the same way. Only a grep for an interface heading showed it.

**Fix**:
1. After any fetch, compare the chapter's last `## ` heading with the page's table of contents, and grep for a heading you know is near the end.
2. Remove lines that hold only `<span>` or `</span>`.
3. Split the HTML at each `<h2 class="heading` and run pandoc once per section, wrapping each in `<html><body>`. Concatenate the outputs and apply specs/get's own perl cleanup to the result. A bad table then costs at most its own section's tail.
4. Say in the commit that the chapter was converted per section, and why.

**Takeaway**: **Check a fetched chapter's last heading against its table of contents: pandoc truncates at a bad table without failing, and a per-section conversion confines the damage to one section.**
