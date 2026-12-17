# Workflow: A rename reaches text drawn into committed images

**Date**: 2026-12-17
**Lesson**: `git grep` for an old name finds the page a committed image was drawn from, never the image: when the source changes, the image drawn from it is remade in the same change.

**Why**: The results site's, the performance page's and the frameworks page's social cards (og:image) are composited at publish time onto a committed `base.png` that headless Chrome drew once from the card's `source.html` (each `tools/*/card/README.md`). The footer's site address is pixels in that PNG. Nothing in the build redraws it, and no test reads its text.

**What Happened**: The GitHub organization was renamed from zig-whatwg to crane-casa on 2026-12-17, and zig-whatwg.github.io stopped serving. `git grep zig-whatwg` listed the three `card/source.html` files as one line each. Editing them alone would have left every published card naming the dead address. There were four images, not three: the performance card has a Linux series, `base-linux.png`, drawn from the same page with `?linux`. Its name is in no grep hit.

**Fix**:
1. For each changed source, list every committed image drawn from it (the card README's table and `@embedFile` in the card's `.zig`).
2. Remake each as its README says: headless Chrome on a pool Mac, never on this Mac. Capture in a taller window and crop to 1200x630, because a capture at exactly the page's height can lose its bottom rows.
3. Compare each with the image it replaces outside the changed region. `magick compare -metric AE` over rows 0-559 gave 0 pixels for all four, so only the footer changed. Then look at each image.
4. Record the remake in the card README with the Chrome version and host.

**Takeaway**: **A rename's search covers what was rendered from text: beside each grep hit, list the binaries generated from it (images, atlases, fixtures), remake them in the same change, and diff each against the old one outside the edit.**
