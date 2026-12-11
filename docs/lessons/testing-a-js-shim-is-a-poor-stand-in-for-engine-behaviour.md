# Testing: A JavaScript shim is a poor stand-in for engine behaviour

**Date**: 2026-12-10

**Lesson**: Before you predict what an engine change will do to real pages, build the change and measure that. A script that replaces a platform API in the page (a shim) measures how pages react to the shim. Also settle which "no box" a ruling means before you implement it: "has no layout box" and "is not being rendered" are two different things in a Crane with no renderer.

**Why**: A shim replaces the interface as well as the answer. Its objects are not the platform's (a plain object where pages expect an `IntersectionObserverEntry`, a constructor whose prototype methods throw on it). Ad and analytics code feature-checks heavily and bails out on anything unexpected, so a shim can cut a page's work for reasons the real change never touches. Separately, Crane with no renderer has no layout box for any element, while "being rendered" (`dom.style.engine.isBeingRendered`, ruling Q4) still separates `display: none` and disconnected elements from shown ones. A ruling worded "a target with no box" can mean either.

**What Happened**: GitHub #320: ad-supported pages made 4-16x Chrome's requests because IntersectionObserver reported every target as intersecting. To estimate the fix, a page-injected shim replaced `IntersectionObserver` with one that delivered a single not-intersecting entry per target. With the shim, finance.yahoo.com fell from 1,062-3,132 requests to 691-716 (Chrome 788). Built in the engine, the same answer left it at 2,762-2,970: its excess was not IntersectionObserver, and the shim's foreign entries had stopped its ad code. Then the engine change took "no box" as "no layout box", made every target not intersecting, and lost 20 intersection-observer/ subtests whose rendered targets had intersected. Page loads also got faster (Airbnb 20-22 s to 6-7 s), and that turned out to come entirely from the strict reading. Main had meant "not being rendered" ([ruling survey1-23]): rendered targets keep the stand-in answer, as the lazy load observer's "rendered means load" does.

**Fix**:
1. Measure the built engine. Run the real-site counts and load times on a release console of the branch, against main's console, back to back in the same window.
2. When a ruling says "no box", "not rendered" or "hidden", ask which predicate it means: the renderer's layout box (`html.layout_reads`), or the layout-less "being rendered" (`dom.style.engine.isBeingRendered`). Then name the predicate in the code and in the test.
3. When a change moves both correctness and speed, report the speed per mechanism. A three-column run (main / the ruled answer / the stricter answer) showed which part of the speed-up belonged to which reading.

**Takeaway**: **A shim answers "how do pages react to my shim", not "what will the engine change do": measure the built change. And pin down which "no box" a ruling means before you implement it.**
