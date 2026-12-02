# specs/idl - pinned webref snapshot

The generated WebIDL tree under `src/webidl/{interfaces,typedefs,dictionaries,callbacks,mixins,namespaces,enums}/`
is committed, so it must be a pure function of committed inputs. Its inputs are this directory and
`specs/supplementary/`, read together by one codegen invocation.

## Revision

- Source: https://github.com/w3c/webref, branch `curated`, directory `ed/idl/`
- Commit: `bb927df3d6cc86f1c0beca204844a170a0843a18`
- Commit date: 2026-10-22T15:02:20Z ("Publish curated data from ecfe1180367a0d5ecc5d0184791f2aa5af55119c"),
  the commit tagged `@webref/idl@3.86.0`
- Files: 350 `.idl` files, byte-identical to that commit's `ed/idl/` tree (git blob hashes)

The source is webref's **curated** branch, not `main`. `main`'s `ed/idl/` is the raw crawl; the
curated branch applies webref's patches and is what the `@webref/idl` package publishes. WPT's
`interfaces/` is synced from that package, and the pinned WPT tests assert it, so Crane's IDL is
taken from the same place.

This commit was chosen on 2026-12-02 (lane webref1) by matching the git blob hash of every file in
the pinned WPT's `interfaces/` (tests/wpt at 1addb6b50: upstream 2358bd4835, synced 2026-11-14,
plus Crane's own tests) against the `ed/idl/` tree of every curated commit from 2026-09-01 to
2026-12-02 (211 commits). It matches best, tied only with curated 07371cb9f34e (the same day),
whose `ed/idl/` tree is identical; the tagged commit is the one taken:

- 345 of the 346 names in both are identical;
- `cssom.idl` differs only by WPT's own "GENERATED PREAMBLE" (`typedef DOMString CSSOMString`),
  which Crane defines in `specs/supplementary/CSSTypedefs.idl`;
- 15 files only in WPT: its own 13 `*.tentative.idl` files, `META.yml` and `README.md`;
- 4 files only here: `epub-rs`, `json-ld-api`, `json-ld-framing`, `yaml-ld` (WPT does not sync
  them).

Residual differences - what Crane's IDL has that this snapshot lacks, each in a
`specs/supplementary/` file whose header says to delete it at the next update:

- `device-memory.idl` and `longtasks.idl`: 3.86.0 alone lost them. Device Memory and Long Tasks
  moved from their W3C URLs to WICG ones, and webref's crawl dropped both files for that release;
  neither spec removed anything. 3.85.2 had them and 3.87.0 (curated 8e683c5e65b0, 2026-11-13)
  has them back; the copies are 3.87.0's text, which differs from 3.84.0's only in the Source line.
  WPT's `interfaces/` synced the gap too, so the device-memory/ and longtask-timing/ idlharness
  files cannot load their IDL (ruling webref1-1).
- `html-insertion-streaming.idl`: HTML's streaming methods (`streamHTML` ...
  `streamReplaceWithHTMLUnsafe`), which webref gained in 3.87.0.
- `font-face-width.idl`: `FontFace.width` and `FontFaceDescriptors.width`, which webref gained in
  curated 2adc2369a25b (2026-10-23), first released in 3.87.0.

The previous revision was curated `bfbec43f445931190d9bc68e8c0d7844b7daba65`
(`@webref/idl@3.84.0`, 2026-09-17, 338 files), chosen on 2026-10-16 by the same matching against
the WPT pinned then (upstream afe89a5df4). Before it: main
`08fb1a310e343019f154e18521e1612ad6d149c0` (2025-12-17, 334 files), whose revision was not
recorded when the files were downloaded; it was recovered on 2026-10-01 by the same blob-hash
matching.

Nothing in this directory is Crane's. Crane's own IDL - definitions webref lacks, or that codegen
needs spelled out - lives in `specs/supplementary/`. Seven such files used to sit here beside the
webref ones; they moved there when this snapshot was committed, so that an IDL update cannot drop
them.

## Updating

1. Pick a commit on webref's `curated` branch (the one whose `ed/idl/` best matches the pinned
   WPT's `interfaces/` by blob hash - normally a commit tagged `@webref/idl@<version>`) and
   download its `ed/idl/` into this directory, replacing every `.idl` file (delete files webref
   removed):

   ```bash
   sha=<full webref commit SHA>
   tmp=$(mktemp -d)
   curl -sL "https://github.com/w3c/webref/archive/$sha.tar.gz" | tar -xz -C "$tmp"
   rm specs/idl/*.idl && cp "$tmp"/webref-$sha/ed/idl/*.idl specs/idl/ && rm -rf "$tmp"
   ```

   Then delete every `specs/supplementary/` file whose header says to delete it at the next
   snapshot update (it restates definitions webref has since gained - today
   `html-insertion-streaming.idl`, `font-face-width.idl`, `device-memory.idl` and
   `longtasks.idl`), with its entries in `src/webidl/codegen/member_overrides.zig`, and every
   `src/webidl/codegen/member_removals.zig` entry for a member the new snapshot no longer declares
   (codegen stops on a stale one). Check each file against the new snapshot first: one it does
   NOT yet cover stays, with its header updated (3.86.0 had none of the stream* methods
   html-insertion-streaming.idl was written for), and a file the snapshot dropped without its spec
   removing anything is restored as a supplementary copy (3.86.0's device-memory and longtasks).

2. Record the full SHA and its commit date above.
3. Regenerate from both sources in one invocation (see src/webidl/AGENTS.md, "WebIDL codegen"). If codegen
   stops with "duplicate definition of X", a name is now defined in more than one file: find
   webref's `curated` branch commit "Curated data generated from raw data at <sha>", read
   `ed/idlnamesparsed/X.json` (`defined.href` names the defining spec) and add X to `definers` in
   `src/webidl/codegen/duplicates.zig`; drop entries for names no longer duplicated.
4. Diff `src/webidl/impls_tmp/` against `src/webidl/impls/` and merge signature changes into the
   impls by hand.
5. Build, run `zig build test` (which runs the codegen drift check), and run a full WPT worklist
   A/B against the previous main before merging.
