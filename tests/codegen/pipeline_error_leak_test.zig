//! A codegen run that fails part of the way leaks nothing: the pipeline
//! copies each definition's name for its root.zig as it generates it, and a
//! run that ended in an error left every copy made so far allocated (found by
//! lane flakes11, queue 296: a run over specs/supplementary alone ends in an
//! error and std.testing.allocator reported the interfaces' names leaked).

const std = @import("std");
const codegen = @import("codegen");
const testing = std.testing;

test "a run that fails while it generates leaks nothing" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const out = try tmp.dir.realPathFileAlloc(testing.io, ".", testing.allocator);
    defer testing.allocator.free(out);

    var cfg = codegen.config.CodegenConfig{ .allocator = testing.allocator, .dest_root = out };
    defer cfg.deinit();
    // The fixture parses and merges; its nullable setlike value fails in
    // generation, after the pipeline has copied the interfaces' names.
    // std.testing.allocator fails the test on whatever the failed run left.
    try testing.expectError(error.UnsupportedSetlikeValueType, codegen.processSources(testing.allocator, &.{"tests/codegen/fixtures/generation_error"}, &cfg));
}
