# Spec Compliance: When bytes reach the parser needs a timed-chunk probe

**Date**: 2026-11-28
**Lesson**: Which browser does what with the bytes of a body that is still arriving can be measured in minutes, with a server that sends each case in timed chunks and logs both when each chunk went out and when the page's report came back. Engine source and comments about it are claims until that probe agrees.

**Why**: WPT runs most HTML files as one response, so a body that arrives whole hides every streaming difference, and the three engines' decoders look alike in source. Before lane prescan1, Crane's code said Crane held the bytes "as Blink's TextResourceDecoder buffers", but that is WebKit's behaviour, not Blink's. prescan1 then copied Blink, which parses each chunk at once, and cited the other two engines' buffering in its own comment without a ruling. Both choices rested on reading source, and nobody measured.

**What Happened**: Lane prescan2's probe (tmp/plans/prescan2-evidence/) put a report script in each case's first chunk and waited 1.5 s before sending the rest.
- Chrome 157 ran the script at 6-19 ms. Firefox 161 and Safari 27 ran it at 1506-1542 ms, when the rest arrived, and at about 6 s after a 6 s gap, so no timer ends their wait.
- A meta in the scan window decoded the title, a head attribute, and body text and attributes before it in Firefox and Safari. Chrome re-decoded only the title.
- A head that kept arriving held all 16 of its scripts until it ended in Firefox and Safari.
- One upstream WPT file already isolates the mechanism: html/syntax/speculative-charset/speculative-script.tentative.html. Its per-subtest failure messages on wpt.fyi say under which encoding each browser ran the script before the meta.

**Fix**: For a parser-timing question, serve the cases chunked (Transfer-Encoding: chunked, one flush per chunk, a sleep between chunks), with no-store. Log the server's send times next to the page's reports. Frame the cases under a parent labelled windows-1252, which keeps Chrome's and Firefox's encoding auto-detection out of the results, and add one top-level run. Read the WPT failure messages, not the totals. Then implement what the probe shows, citing the probe files, the engine functions and the wpt.fyi run.

**Takeaway**: **A claim about when a browser parses streamed bytes is settled by a timed-chunk probe that logs send and report times, not by its decoder's source or by an earlier comment.**
