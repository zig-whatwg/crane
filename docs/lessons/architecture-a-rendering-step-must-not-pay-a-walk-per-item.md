# Architecture: A rendering step must not pay a walk of the tree for each item it handles

**Date**: 2026-12-07
**Lesson**: Work that runs at every rendering opportunity must cost a bounded amount per node it handles: a sort whose comparator walks the document, or a per-element check that walks every ancestor, is O(k log k x N) or O(N x depth) a frame and takes a real page's whole thread. Compare by ancestor chains; share each ancestor's answer for the step.

**Why**: "Update the rendering" runs up to 60 times a second while anything asks for a frame, and real pages ask all the time (ads, carousels, timers). A cost that is invisible on a test page of ten elements multiplies by the page's size, its depth and its frame count. Two such costs hid in Crane's rendering steps behind the style engine's, which earlier lanes were cutting: profiles named "rendering" and the style resolution under it, not the walks that called it.

**What Happened**: Lane pages2 (GitHub #119) took a 1 s `sample` every 5 s of the Browser thread on eight real sites and summed the samples per function family:
- `rendering.collectDocuments` sorted the tab's documents every frame (HTML 8.1.7.3 step 2) with a comparator that walked the container document from its root until it met either of two sibling frames: 46-61% of the thread on politico.com (31 frames), 22-27% on usatoday, 18% on theguardian. A fixture with 60 frames after 20,000 elements ran at 30 fps against 60.
- `resource_loading.renderingSteps` selected CSS images and used fonts after any DOM change, and each element's and each text's eligibility read every flat-tree ancestor's style again: 55-74% on reddit, 45% on theguardian, up to 30% on espn. A fixture of 3,000 elements 20 deep with one append every 16 ms ran at 30 fps against 60.

**Fix**:
1. Frame order: compare two containers where their shadow-including ancestor chains part (Blink's Node::compareDocumentPosition), siblings by a scan forward from both; read each document's navigable once, when collected. The order is unchanged.
2. Resource selection: one engine.ResourceSelection per step keeps each node's answer to the lineage walks; a walk stops at the first node with an answer and gives every node it passed the answer it ends with. A seeded exactness test (shadow roots, slots, display none/contents, content-visibility, textareas) holds every shared answer equal to a fresh walk's.
3. Count it in a test: a counter of nodes or styles read, threaded through the step's context (no global state), with a bound per node - red at the old code (1,442,850 nodes read to order 31 documents; 46,517 style reads for about 6,000 nodes), green after.
4. Find these with time-resolved samples summed by family (tmp/pages2/families.py in the lane), not by the hottest leaf: the leaf was the style engine both times.

**Takeaway**: **Per-frame work multiplies by the page: a comparator or a per-node check that walks the tree is a whole-thread cost on a real site. Compare by ancestor chains and share each ancestor's answer for the step, and pin the cost with a counter.**
