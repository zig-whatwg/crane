//! Every snapshot blob the generator writes carries a build stamp - the
//! identity of the V8 build that made it, the digests of the tables it
//! addresses by position, a magic and its external-reference count - and
//! the loader refuses a blob without one, from another engine build, from
//! other tables (snapstamp1_tables_test.zig) or with another count, before
//! V8 sees it.
//!
//! V8 resolves each callback in a snapshot by its index in the embedder's
//! external-reference table. A blob restored against another build's table
//! wires callbacks to whatever sits at those indices now, and nothing in V8
//! notices: a January snapshot tracked in git was restored by every run from
//! the repo root for nine months (docs/lessons/
//! debugging-a-tracked-build-artifact-shadows-the-build.md). And V8 compares
//! only its version string: a blob of another build of the same version
//! (a component build's beside a static build) passed every check and then
//! aborted the process inside V8's deserializer, "Check failed:
//! table->address(index) == table->address(encoded_index)" (chat.local,
//! 2026-11-27).

const std = @import("std");
const v8 = @import("v8");
const loader = v8.snapshot_loader;

test "a stamped blob splits back into the blob, its count and the engine build that made it" {
    var buffer: [4 + loader.stamp_len]u8 = undefined;
    @memcpy(buffer[0..4], "blob");
    loader.writeStamp(buffer[4..][0..loader.stamp_len], 11506, "0123456789abcdef0123456789abcdef");

    const split = loader.splitStamp(&buffer) orelse return error.TestUnexpectedResult;
    try std.testing.expectEqualStrings("blob", split.blob);
    try std.testing.expectEqual(@as(u64, 11506), split.reference_count);
    try std.testing.expectEqualStrings("0123456789abcdef0123456789abcdef", split.build_id);
    try std.testing.expect(!split.old);
}

test "a blob with no stamp is refused, not guessed at" {
    // What the January file looks like: V8's bytes and nothing after them.
    try std.testing.expect(loader.splitStamp("a snapshot from another build") == null);
    try std.testing.expect(loader.splitStamp("") == null);
    try std.testing.expect(loader.splitStamp("CRANESN2") == null);
}

test "a blob of another engine build is refused, naming both builds, before V8 sees it" {
    var buffer: [16 + loader.stamp_len]u8 = undefined;
    @memset(buffer[0..16], 0xab);
    // The 2026-11-27 case: the same count (the same Crane source), another
    // V8 build - a component build's blob beside a static build.
    loader.writeStamp(buffer[16..][0..loader.stamp_len], 11506, "d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0");
    const split = loader.splitStamp(&buffer) orelse return error.TestUnexpectedResult;
    try std.testing.expectEqual(loader.Mismatch.other_engine_build, loader.mismatch(split, 11506, "5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a"));
    try std.testing.expect(!loader.stampMatches(split, 11506, "5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a"));
    // The same engine build and count: restored.
    try std.testing.expectEqual(loader.Mismatch.none, loader.mismatch(split, 11506, "d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0"));
    // An engine build whose archives carry no sums is "unidentified": held to
    // the count alone, as before, but never taken for an identified build.
    loader.writeStamp(buffer[16..][0..loader.stamp_len], 11506, "unidentified");
    const unidentified = loader.splitStamp(&buffer) orelse return error.TestUnexpectedResult;
    try std.testing.expectEqualStrings("unidentified", unidentified.build_id);
    try std.testing.expectEqual(loader.Mismatch.none, loader.mismatch(unidentified, 11506, "unidentified"));
    try std.testing.expectEqual(loader.Mismatch.other_engine_build, loader.mismatch(unidentified, 11506, "d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0"));
}

test "an old stamp, which names no engine build, is refused" {
    // The stamp before the engine build's identity: magic, then the count.
    var buffer: [4 + 16]u8 = undefined;
    @memcpy(buffer[0..4], "blob");
    @memcpy(buffer[4..12], loader.old_stamp_magic);
    std.mem.writeInt(u64, buffer[12..20], 11506, .little);
    const split = loader.splitStamp(&buffer) orelse return error.TestUnexpectedResult;
    try std.testing.expect(split.old);
    try std.testing.expectEqualStrings("blob", split.blob);
    try std.testing.expectEqual(loader.Mismatch.old_stamp, loader.mismatch(split, 11506, loader.build_id));
}

test "only the reference count the runtime registered is accepted" {
    const id = "0123456789abcdef0123456789abcdef";
    // This build's tables: only the count differs.
    const tables = loader.tablesHere();
    try std.testing.expect(loader.stampMatches(.{ .blob = "", .reference_count = 11506, .build_id = id, .tables = tables }, 11506, id));
    try std.testing.expectEqual(loader.Mismatch.other_references, loader.mismatch(.{ .blob = "", .reference_count = 11168, .build_id = id, .tables = tables }, 11506, id));
}

test "this build has an engine identity, and its generator stamps with it" {
    // engine_build.zig engineBuildId: 32 hex characters of the archive
    // set's SHA256SUMS digest, or "unidentified".
    try std.testing.expect(loader.build_id.len > 0 and loader.build_id.len <= loader.build_id_len);
}
