//! Which IDL files define testing APIs: constructs a user agent must not
//! expose in its default configuration (GitHub #601).
//!
//! The TestUtils Standard, section 3 "Availability": "The interfaces defined
//! in this specification must not be enabled in the default shipping
//! configuration of user agents. They must only be enabled in testing
//! configurations for example with special build flags, or when a specific
//! non-default preference is set." (specs/whatwg/testutils.md.)
//!
//! Codegen writes `pub const testing_only = true;` into the Meta of each
//! namespace a listed file defines (generator.zig `writeNamespaceTesting`),
//! and the binding installs such a namespace in a realm only when the realm's
//! Browser enables the testing APIs (runtime.ContextData.exposesTestUtils:
//! BrowserConfig.enable_test_utils, crane's --enable-test-utils) - decided as
//! each realm is made, as Gecko checks its TestUtils.webidl's
//! [Pref="dom.testing.testutils.enabled"] for each global and V8 installs
//! --expose-gc's gc() into each new context (bootstrapper.cc
//! Genesis::InstallExtensions).
//!
//! Namespaces only: the namespace binding is installed per realm, never from
//! the snapshot or a shared template (interface_bindings.zig, "SKIP
//! namespace registration"). An interface would need the conditional-construct
//! path ([SecureContext]'s, installConditionalConstructs) first, so codegen
//! stops on any other definition a listed file makes (ir.zig
//! `checkTestingSpecs`), and on a partial definition it makes of another
//! spec's namespace, which would put a testing member into a shipping one.
//!
//! specs/idl is a pinned webref snapshot, never edited (specs/idl/WEBREF.md):
//! this table is how codegen learns what the Standard's own prose says.

const std = @import("std");

pub const Entry = struct {
    /// The IDL file (basename, as the codegen sources name it).
    file: []const u8,
    /// The spec's words that make its constructs testing APIs.
    reason: []const u8,
};

pub const table = [_]Entry{
    .{
        .file = "testutils.idl",
        .reason = "TestUtils Standard section 3 (Availability): its interfaces must not be enabled in the default shipping configuration, only in testing configurations",
    },
};

/// The entry for `file` in `entries`, if any.
pub fn find(entries: []const Entry, file: []const u8) ?Entry {
    for (entries) |entry| {
        if (std.mem.eql(u8, entry.file, file)) return entry;
    }
    return null;
}

test "the TestUtils Standard's file is listed, and only by its basename" {
    try std.testing.expect(find(&table, "testutils.idl") != null);
    try std.testing.expect(find(&table, "console.idl") == null);
    try std.testing.expect(find(&table, "specs/idl/testutils.idl") == null);
}
