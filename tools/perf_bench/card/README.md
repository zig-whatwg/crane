# /performance/'s social card

`card.zig` renders `card.png` (1200x630, og:image and twitter:image of `performance/index.html`) by
compositing this round's figures onto `base.png` with the WPT site's own digit atlas
(`tools/wpt_site/card/atlas.png`, its cuts and advances in `tools/wpt_site/card.zig`): one atlas
for both cards, so they cannot drift apart.

| File | What it is |
|------|------------|
| `base.png` | 1200x630: the card without its numbers - title, the common-set line ("Geometric means over the" N "workloads every browser ran"; N composited at `common_right`), "Round", the progress line ("Since round 0:", time and memory, their `%` signs), the five browser columns (Chrome, Firefox, Safari, Lightpanda, Ladybird), the two rows and their `%` signs, footer |
| `source.html` | the page it is drawn from, in the WPT site's faces (`../../wpt_site/assets/fonts/`) |

The positions in `source.html` (`COLUMN_RIGHT`, `TIME_BASELINE`, `MEMORY_BASELINE`,
`SINCE_TIME_RIGHT`, `SINCE_MEMORY_RIGHT`, `ROUND_BASELINE` and "Round"'s end) are `column_right`,
`time_baseline`, `memory_baseline`, `since_time_right`, `since_memory_right`, `round_baseline` and
`round_x`, `common_right` and `common_baseline` in `card.zig`: change them together. `zig build test` checks that each figure lands where its cell is.

## Remaking it

Made 2026-11-05 with Google Chrome 156 on macOS, device scale factor 1, headless (it takes no
focus); remade 2026-11-06 (lane perfr1, the progress line) with Google Chrome 156.0.8078.49 on the
pool host chat2, and 2026-11-25 (lane lad1, the fifth column for Ladybird) with Google Chrome
156.0.8078.80 on chat2, never on the Mac (wait for the page server to answer before Chrome loads the
page: a Chrome started first fails the load and leaves base.png as it was). From `tools/`:

```bash
python3 -m http.server 8742 --bind 127.0.0.1 &          # fonts do not load from file://
C="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
perl -e 'alarm 40; exec @ARGV' "$C" --headless=new --disable-gpu --hide-scrollbars \
  --force-device-scale-factor=1 --virtual-time-budget=5000 --user-data-dir=../tmp/card-prof \
  --window-size=1200,630 --screenshot=perf_bench/card/base.png \
  "http://127.0.0.1:8742/perf_bench/card/source.html"
kill %1; rm -rf ../tmp/card-prof
```

Open the image before committing it: a capture taken before the fonts load shows a fallback face.

Remade 2026-11-29 (lane crashperf1, the common-set line) with the pool's Chrome on chat.local: the page server's loopback port did not answer on that host, so the page was shot from a copy of source.html with the two fonts inlined as data: URIs (`file://`), same page otherwise.

Remade 2026-12-17 (org rename): `base.png` and `base-linux.png` (`?linux`) with Google Chrome for Testing 157.0.8103.78 on the pool host macos-2 (headless, device scale factor 1), the footer's address changed from zig-whatwg.github.io to crane-casa.github.io when the GitHub organization was renamed: captured in a 1200x720 window and cropped to 1200x630 on the Mac (`magick ... -crop 1200x630+0+0 +repage -strip -define png:color-type=2`), as fw_matrix's card is, since a capture at exactly the page's height can lose its bottom rows; rows 0-559 are pixel for pixel the image it replaced.
