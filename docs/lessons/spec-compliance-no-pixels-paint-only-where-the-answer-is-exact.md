# Spec Compliance: No pixels - run every step, paint only where the answer is exact

**Date**: 2026-12-09
**Lesson**: With no renderer, a canvas 2D context still runs every spec step up to rasterization, keeps all of its state, and answers geometry exactly; it paints a pixel only where the pixel's value needs no rasterizer.

**Why**: Crane 0.1 has no layout and no rasterizer. Its geometry reads give "no box" answers (`getBoundingClientRect()` is a zero rectangle), and the canvas needed the matching "no pixels" answers. Hiding the 2D context's members (GitHub #216 hides whole-body stubs) broke sites: vercel.com threw 58 uncaught errors from `setTransform`, `arc`, `fill`, `measureText` and `createLinearGradient`. Painting everything approximately would have answered wrong pixels with confidence.

**What Happened**: GitHub #221 was ruled as "state by the spec, drawing paints nothing, readback is the empty bitmap". The lane then found that an earlier lane had already built an exact rectangle and image painter (fillRect, strokeRect, clearRect, drawImage) and putImageData, and that WPT pixel subtests and two Crane tests depended on it. Removing the painter would have traded passing subtests. The user's second ruling (user-canvas-a, 2026-12-09) refined the model to "paint where the answer is exact":
- rectangles and images are painted only while the current transformation matrix is axis-aligned (a scale and a translation, applied to their corners) and the clipping region is the whole surface or a rectangle whose edges fall on whole device pixels (ruling canvas1-10: browsers anti-alias a clip edge inside a pixel), and only with a solid color (a rectangle) or with global alpha 1, no shadow, source-over and no filter (an image), and an image only when a clip rectangle holds its whole destination;
- with a rotating or skewing matrix, any other clip, a gradient or pattern, or any of those image effects, nothing is painted;
- the one place Crane's pixels may differ from a browser's is anti-aliasing rounding at a rectangle's fractional edge (ruling canvas1-11): the fill painter gives an edge pixel its exact area coverage, which the browsers' anti-aliasing approximates; interior pixels are exact, and no WPT file asserts different bytes there;
- `putImageData` always writes (ruling canvas1-5): HTML 4.12.5.1.16 says it is "not affected by the current transformation matrix, the current clipping region, global alpha, shadows, or the current compositing operator", so its answer is always exact;
- paths and text paint nothing, and `measureText()` returns a TextMetrics whose every member is 0, the text equivalent of the zero rectangle;
- readback (`getImageData`, `toDataURL`, `toBlob`) reads the bitmap as it is: transparent black, except where exact painting or `putImageData` wrote it, and opaque black for a context created with `alpha: false`.

Hit testing is not pixels. `isPointInPath()` and `isPointInStroke()` are path geometry (winding rules, the matrix, the stroke's width, caps, joins, miter limit and dashes), so they are exact and implemented in full. The WPT files that pass are the state, exception and hit-test files. The pixel-reading files stay `needs-renderer`.

**Fix**:
1. Implement each member's spec steps in order: argument conversion, the "infinite or NaN: return" checks, exceptions, and state changes. Stop at "paint", and say so in the step's comment, citing the ruling.
2. Keep painting behind one predicate per painter: `dom.canvas_2d.exactPainting` for rectangles and `exactImagePainting` for images. The predicate is the ruling, not a heuristic, and anything it refuses paints nothing.
3. When a refusal turns a passing subtest red, look for the exact case inside it before accepting the loss: a rectangular clip on whole pixels (2d.path.clip.basic.1) was exact, and the gate grew to cover it.
4. Before removing behaviour a ruling seems to forbid, count what passes because of it, and take the conflict back to the integrator with a recommendation.
5. Answer geometry that needs no layout exactly (hit testing) instead of returning a "no box" value for it.

**Takeaway**: **"No renderer" does not mean "no answer": run every step, keep every bit of state, answer geometry exactly, and paint a pixel only when its value is exact without a rasterizer.** A gate that names exactly when painting is exact keeps the passing subtests and adds no rasterizer.
