//! The platform backend's old C ABI is retired (GitHub #519; docs/platform-protocol-recipes.md
//! step 15): the PlatformBackend and its capability VTables, the exports libwhatwg (later
//! libcrane_platform) was built from and their stub. Its last consumers, the Swift and Kotlin
//! bindings, were removed with it; Crane's C API is include/crane.h (libcrane). The facade
//! names none of them now, so a caller that reaches for one fails to compile, and this pins it.

const std = @import("std");
const platform = @import("platform");

/// The facade's declarations of the old C ABI, until #519.
const retired = [_][]const u8{ "PlatformBackend", "platform_backend", "vtables", "exports", "stub_platform_backend" };

test "the platform facade names no part of the retired C ABI" {
    // The facade's public declarations, by name (no @hasDecl probe:
    // lint-hasdecl), compared at run time (hundreds of names).
    const names: []const [:0]const u8 = @typeInfo(platform).@"struct".decl_names;
    for (names) |decl_name| {
        for (retired) |name| try std.testing.expect(!std.mem.eql(u8, decl_name, name));
    }
}
