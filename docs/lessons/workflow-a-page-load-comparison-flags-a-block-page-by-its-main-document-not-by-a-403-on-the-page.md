# Workflow: A page-load comparison flags a block page by its main document, not by a 403 or a bot script on the page

**Date**: 2026-12-10
**Lesson**: A run counts as "served a challenge" only when the TOP document is the challenge: its title or status. A 403 on some frame document, or a bot-management script on a normal page, says nothing about the page the engine was measured on.

**Why**: Ad-supported pages routinely carry a Cloudflare `challenge-platform` script, reCAPTCHA or Turnstile frames, and cookie-sync frames that answer 403. The pages3 kit's checks (any `Document` response with 403/429/503, and a selector for `challenge-platform` scripts or captcha frames) were built to spot reddit's block page (#262). On a news-site sweep they fire on normal pages too.

**What Happened**: In lane loadcmp1 (13 news and travel sites, Crane vs Chrome, 3 rounds each), those checks flagged 24 of 78 runs: all three rounds of apnews and politico in BOTH engines, all of Crane's techcrunch, Guardian and Yahoo runs, and one Verge round each plus one Chrome Engadget round. Read naively, that is "anti-bot pages, don't count them": five of the thirteen sites would have lost every Crane run, and they are among the sites where Crane is slowest. Every flagged run actually had the site's real title and URL. A frame's document had answered 403 (an ad-sync iframe), or the page carried a bot-management script while rendering normally.

**Fix**:
1. Mark a run as blocked only when the top document is the block page: its title matches a challenge pattern ("Just a moment", "Attention Required", "Access denied", "Are you a robot", "Pardon Our Interruption", "Prove your humanity"), or the main frame's own response is 403/429/503.
2. Keep frame 403s and bot scripts as an informational column ("frame-403 (page ok)", "bot-script (page ok)"), never as a reason to drop the run.
3. Before excluding any run, print its title and final URL beside the flag and read them.

**Takeaway**: **A block page is a property of the top document. Read the title and the main response before you drop a run: a 403 inside a frame or a challenge script on a working page is the normal state of an ad-supported site.**
