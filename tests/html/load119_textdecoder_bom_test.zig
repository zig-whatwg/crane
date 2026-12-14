//! GitHub #119 ([ruling load119-36]): TextDecoder's direct UTF-8 path
//! (processAndSerializeDirectUtf8, which UTF-8 takes since its UTF-8 to
//! UTF-8 fast path) settled BOM seen only on an output of three bytes or
//! more, so a 1- or 2-byte first scalar left it unsettled and a later
//! U+FEFF was dropped. Encoding "serialize I/O queue": the first item
//! settles BOM seen, and only a U+FEFF item is dropped; a call that emits
//! nothing (a partial sequence held by a stream) settles nothing.
const std = @import("std");
const helpers = @import("edges_node_holders_helpers.zig");

fn bomCases() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\const check = (got, want, what) => { if (got !== want) throw new Error(what + ': ' + JSON.stringify(got) + ', expected ' + JSON.stringify(want)); };
        \\const BOM = [0xEF, 0xBB, 0xBF];
        \\let d = new TextDecoder('utf-8');
        \\check(d.decode(Uint8Array.from([0xC2, 0xA0]), { stream: true }), ' ', 'a 2-byte first scalar');
        \\check(d.decode(Uint8Array.from(BOM)), '﻿', 'a BOM after a 2-byte first scalar is kept');
        \\d = new TextDecoder('utf-8');
        \\check(d.decode(Uint8Array.from([0x41]), { stream: true }), 'A', 'a 1-byte first scalar');
        \\check(d.decode(Uint8Array.from(BOM)), '﻿', 'a BOM after a 1-byte first scalar is kept');
        \\d = new TextDecoder('utf-8');
        \\let out = d.decode(Uint8Array.from([0xEF]), { stream: true }) + d.decode(Uint8Array.from([0xBB]), { stream: true }) + d.decode(Uint8Array.from([0xBF, 0x41]));
        \\check(out, 'A', 'a BOM split across three stream calls is stripped');
        \\d = new TextDecoder('utf-8');
        \\check(d.decode(new Uint8Array(0), { stream: true }), '', 'an empty call');
        \\check(d.decode(Uint8Array.from([0xE2]), { stream: true }), '', 'a partial sequence held');
        \\check(d.decode(Uint8Array.from([0x82, 0xAC])), '€', 'the sequence completed');
        \\d = new TextDecoder('utf-8');
        \\check(d.decode(new Uint8Array(0), { stream: true }) + d.decode(Uint8Array.from([...BOM, 0x41])), 'A', 'a BOM after an empty call is stripped');
        \\d = new TextDecoder('utf-8', { ignoreBOM: true });
        \\check(d.decode(Uint8Array.from([...BOM, 0x41])), '﻿A', 'ignoreBOM keeps the BOM');
        \\for (const [label, bom, a] of [['utf-16le', [0xFF, 0xFE], [0x41, 0x00]], ['utf-16be', [0xFE, 0xFF], [0x00, 0x41]]]) {
        \\  d = new TextDecoder(label);
        \\  check(d.decode(Uint8Array.from(a), { stream: true }), 'A', label + ' first scalar');
        \\  check(d.decode(Uint8Array.from(bom)), '﻿', label + ' BOM after a first scalar is kept');
        \\  d = new TextDecoder(label);
        \\  check(d.decode(Uint8Array.from([...bom, ...a])), 'A', label + ' leading BOM is stripped');
        \\}
    );
}

test "TextDecoder's first output scalar settles BOM handling whatever its length; an empty output settles nothing" {
    try helpers.onFreshThread(bomCases);
}
