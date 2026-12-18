# Build Tools

This directory contains build-time code generation tools and utilities for WHATWG spec implementations.

## Available Tools

### Encoding (`tools/encoding/`)

Python scripts for generating encoding lookup tables from WHATWG data files:

- **`generate_encoding.py`** - Generate encoding lookup tables
- **`generate_encoding_defs.py`** - Generate encoding definitions
- **`generate_gb18030.py`** - Generate GB18030 specific tables
- **`generate_japanese_korean.py`** - Generate Japanese/Korean encoding tables
- **`generate_labels.py`** - Generate encoding label mappings

**Usage**:
```bash
# Run Python generators
python tools/encoding/generate_encoding.py
python tools/encoding/generate_gb18030.py
```

### URL (`tools/url/`)

Zig and shell tools for URL-related code generation:

- **`generate_idna_tables.zig`** - Generate IDNA Unicode lookup tables
- **`generate_psl.zig`** - Generate Public Suffix List data
- **`download_unicode_data.sh`** - Download Unicode data files
- **`tests/`** - Tests for URL tools
  - `test_simple.zig` - Simple tool tests
  - `test_xn_decode.zig` - Punycode decode tests

**Usage**:
```bash
# Download Unicode data
bash tools/url/download_unicode_data.sh

# Generate IDNA tables
zig run tools/url/generate_idna_tables.zig

# Generate PSL data
zig run tools/url/generate_psl.zig

# Run tool tests
zig test tools/url/tests/test_simple.zig
```

### Approximate geometry harness (`tools/geo_compare/`)

Scores a layout against a reference browser's (GitHub #53): a corpus of local pages (`corpus.zon`: WPT css/
pages and the TodoMVC apps) read over CDP in Chrome and in Crane, compared element by element (all four edges of
getBoundingClientRect within 1, 4 and 16 CSS px) and at each clickable's centre (elementFromPoint), per feature
and per group. `main.zig` documents the commands. A state's input steps are paced as a person types: after each
key the page settles, on the document the key leaves it on (a key that submits a form is waited for), so a case reads
each engine's answer to the same input, never its speed (GitHub #575); a reference collected before that pacing is
not comparable.

The reference is committed beside the harness: `tools/geo_compare/reference/chrome.jsonl`, Chrome for Testing
160.0.8195.19 (its sha256 in the run line) on Linux with DejaVu as fontconfig's serif, sans-serif and monospace (the
run line's `fonts`), collected with the paced steps. Score against it with `--probes=` and `--reference=` that path, on
a host whose `fc-match` names the same fonts. Collect it again in the same commit as any change to `corpus.zon` or to
how the steps are sent, with `--host=linux` and the browser given by a relative path, so the run line names no
machine; a test in `main.zig` holds it to the corpus's sha256 and cases.

```bash
zig build geo-compare -j2
./zig-out/bin/geo_compare collect --engine=chrome --binary=<chrome> --corpus=tools/geo_compare/corpus.zon \
  --wpt-root=tests/wpt --fw-dir=<fw_matrix fetch dir> --out=chrome.jsonl
./zig-out/bin/geo_compare collect --engine=crane --binary=<crane> ... --out=crane.jsonl --probes=tools/geo_compare/reference/chrome.jsonl
./zig-out/bin/geo_compare score --reference=tools/geo_compare/reference/chrome.jsonl --candidate=crane.jsonl --out=<dir>
```

## Tool Development

Tools are standalone executables that run at build-time. They are NOT part of the runtime library.

Example tool structure:

```zig
// tools/url/generate_idna_tables.zig
const std = @import("std");

// Zig 0.16 delivers the argument vector, a gpa, a process arena and the process
// `std.Io` through `std.process.Init`. Taking it is what gives a tool an `Io`,
// which every filesystem call now needs.
pub fn main(init: std.process.Init) !void {
    const allocator = init.gpa;
    const io = init.io;

    // Read data file
    const data = try std.Io.Dir.cwd().readFileAlloc(
        io,
        "data/url/idna/UnicodeData.txt",
        allocator,
        .limited(10 * 1024 * 1024),
    );
    defer allocator.free(data);

    // Parse and generate Zig lookup table
    const output = try generateLookupTable(allocator, data);
    defer allocator.free(output);

    // Write to src/
    try std.Io.Dir.cwd().writeFile(io, .{
        .sub_path = "src/url/idna/unicode_data.zig",
        .data = output,
    });
}
```

## Adding New Tools

1. Create tool source file in appropriate subdirectory
2. Document usage in this README
3. Add build step to `build.zig` if needed (optional)
4. Test the tool with sample data
