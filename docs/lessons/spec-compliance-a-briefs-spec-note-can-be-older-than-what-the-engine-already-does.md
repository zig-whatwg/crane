# Spec Compliance: A brief's spec note can be older than what the engine already does

**Date**: 2026-12-02
**Lesson**: Before implementing a spec note a brief quotes (here, "animVal is an alias of baseVal"), check what Crane's sibling interfaces already do and what the browsers do. The engine may have grown the very mechanism the note says to ignore.

**Why**: Briefs are written from the spec text and the queue item. They do not re-read every subsystem that landed since. SVG 2 4.6 says animVal "no longer represents the current animated value and is instead an alias of baseVal". Crane gained a SMIL timeline in lane dnd1 (d7f41cd1f), and SVGAnimatedString.animVal already reads the animated value from it. Taking the note literally would have made two SVGAnimated* interfaces disagree, and Crane would have differed from all three browsers.

**What Happened**: Lane svgenum1's brief said: implement animVal = baseVal, "Crane runs no SMIL animation of these". Reading SVGAnimatedString's impl showed `dom.smil.document_animations.animatedAttributeValue`. wpt.fyi showed svg/animations/svgenum-animation-1..13 at 1/1 in Chrome, Firefox and Safari: every browser reports the animated value. The integrator ruled for the browsers (svgenum1-3) before any code was written.

**Fix**:
1. For each spec note a brief relies on, grep the sibling impls (same family, same mechanism) for what they do now.
2. Find the WPT files that assert the behaviour and their wpt.fyi results, and put both in the design message.
3. Let the integrator rule before writing the code: golden rule 2 applies to the note like any spec text.

**Takeaway**: **A brief's premise about what the engine lacks is a claim to check: read the sibling impl before implementing a spec note, because the engine may already do what the browsers do.**
