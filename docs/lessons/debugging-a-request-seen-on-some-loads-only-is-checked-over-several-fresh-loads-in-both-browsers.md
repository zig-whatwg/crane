# Debugging: A request seen on some loads only is checked over several fresh loads in both browsers

**Date**: 2026-12-15
**Lesson**: When a real site makes a request on some loads and not others, record the page's server-sent switches (its experiment flags) on each of several fresh-profile loads in Crane and in Chrome before blaming a Crane commit or a date; one Chrome load with no such request proves nothing.

**Why**: Large sites assign a fresh visitor to experiment buckets on every load with a new profile, and the survey tools start every load with a new profile. A request behind such a flag appears and disappears from run to run with no change in the engine, so a before/after survey or a day-by-day comparison reads the bucket assignment as a regression or a fix.

**What Happened**: The user saw YouTube's home and watch pages request `rr*---sn-*.googlevideo.com/videoplayback?itag=18` six times, each failing with 403 or a DNS error, on some days and not others. The URLs carried impossible values (an `expire` anywhere from 1974 to 2274, an `ip` with every octet under 100), and one Chrome load had none. Reading YouTube's late module (`ytmainappweb ... m=late,app`) showed where they come from:
1. A function builds a whole fake player response with `Math.random()`: a host from a fixed list of `rr*---sn-*` names, `expire` = ten random digits, `ip` = four random numbers under 100. Its `formats[0]` is itag 18.
2. YouTube's ad-blocker check, gated by the experiment flag `ab_det_apb_b`, takes that URL, makes a copy with `ctier=L` added, and calls `fetch(url, {cache: "no-store"})` three times on each in parallel. It then compares the statuses: an ad blocker that filters `ctier=L` makes them differ. When the flag `ab_fix_creator_view_cnt` is on too, the check uses `/api/stats/atr` and `/generate_204` instead.
3. Over six fresh loads of each page on 2026-12-15, the requests followed the flags load by load in both Crane and headless Chrome 157. Every load with `ab_det_apb_b` on (and `ab_fix_creator_view_cnt` off) made these fetches in groups of six (3 with `ctier=L`, 3 without; one Chrome load ran the check twice and made twelve). Every other load made none. In the 12-10/12-11 survey files, one commit flipped between "6 requests" and "none" on two loads minutes apart. No media element was ever given a googlevideo URL.

**Fix**: For a request that comes and goes on a real site:
1. Wrap `fetch`, `XMLHttpRequest.open` and the media `src` setter in an init script (`Page.addScriptToEvaluateOnNewDocument`) and record the URL and a short stack, so the API and the function that make the request are known.
2. On each load, also read the site's switches (YouTube: `ytcfg.get('EXPERIMENT_FLAGS')`, `INNERTUBE_CLIENT_VERSION`, `PLAYER_JS_URL`).
3. Run at least six fresh-profile loads per page in Crane and in Chrome, and put requests and flags side by side, one row per load.
4. Treat it as a Crane finding only when a flag-for-flag comparison differs. Here one did: with two parallel fetches to a host that does not resolve, Crane reports one as `net::ERR_CONNECTION_REFUSED`, while Chrome reports both as `net::ERR_NAME_NOT_RESOLVED`.

**Takeaway**: **A request that comes and goes between loads is a server-side switch until one table, a row per fresh load with that load's flags, shows Crane and Chrome differing on the same flags.**
