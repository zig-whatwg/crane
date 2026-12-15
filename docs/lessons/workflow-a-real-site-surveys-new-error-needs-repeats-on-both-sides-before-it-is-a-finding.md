# Workflow: A real-site survey's new error needs repeats on both sides before it is a finding

**Date**: 2026-12-15
**Lesson**: One base run against one tip run of a live site compares two ad auctions as much as two builds: repeat the site on both sides, interleaved, and tie each error to what the page actually loaded before calling it new.

**Why**: The survey's sites (NYT, YouTube, Airbnb) serve different ads and experiments on every load. A rich-media ad brings its own frames and scripts, and with them errors that appear only when that ad wins the auction. A single pair of runs cannot tell an error the branch caused from one the ad brought.

**What Happened**: Lane blk10's survey (GH #306, [ruling blk10-7]) showed three new uncaught `SecurityError: Failed to read a named property 'href' from 'Location': Blocked a frame with origin "https://<hash>.safeframe.googlesyndication.com"` on NYT at the tip, none at the base. Nine more interleaved runs per side showed the error in exactly the runs where a Google rich-media ad was served - about 1,750-2,000 requests against about 1,200, the s0.2mdn.net creative among the top hosts - 3 of 10 on each side, with the same message and origin shape. The media.net "Maximum call stack size exceeded" rejections likewise doubled whenever that ad was served. Neither came from the branch.

**Fix**:
1. For any message present on one side only, rerun that site at least five times per side, alternating base and tip, on the same Mac.
2. Record each run's request count and top hosts (cdp_capture's `requests` and `top_hosts`) next to its error counts, and check whether the error follows a host set rather than a side.
3. Keep every run's errors.json until the report is written - a batch that keeps only summary counts cannot answer a later "how many runs showed X".
4. Pool Macs' python3 has no `websockets` module: survey1's cdp_capture.py needs a small stdlib RFC 6455 client in its place (check it against headless Chrome first).

**Takeaway**: **A survey difference is a finding only when it follows the build across repeated, interleaved runs - not when it follows the ad that happened to load.**
