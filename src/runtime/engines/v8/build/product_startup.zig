//! Which snapshot generator writes the blob built into the build's products
//! (GitHub #211; ../engine_build.zig `addStartupData`, the build protocol's
//! `ProductStartup`). A helper of the V8 adapter's build side.
//!
//! A snapshot is a function of the V8 build that writes it and of its
//! architecture, so the products' blob comes from a generator built for the
//! products' target and run on the build machine: the host's own generator
//! in a native build; one built for the target and run under the OS's
//! emulator - Rosetta 2 for x86_64 macOS on Apple silicon, qemu-user for
//! aarch64 Linux on x86_64 (`-frosetta`, `-fqemu`) - for another architecture
//! of the build machine's OS (lane rel2: until then the linux-arm64 and
//! macos-x86_64 nightlies of 2026-11-27 shipped no snapshot). A target of
//! another OS (an iOS phone) runs nothing here: its products carry none, and
//! say why when they start (`noneReason`), never silently.
//!
//! std-only, so the test step pins it (v8-build-product_startup: the
//! adapter's `facts.build_tests`).

const std = @import("std");

const Os = std.Target.Os.Tag;

/// The generator that writes the products' blob.
pub const Generator = enum {
    /// The host's: the products are built for this machine.
    host,
    /// One built for the products' target, run here under the OS's
    /// emulator.
    target,
    /// None: the target is another OS, whose programs nothing here runs.
    none,
};

/// The products' generator for a build whose target is `native` (this
/// machine's own) or of OS `target_os`, on a machine of OS `host_os`.
pub fn productGenerator(native: bool, target_os: Os, host_os: Os) Generator {
    if (native) return .host;
    if (target_os != host_os) return .none;
    return .target;
}

/// Why the products of a build for `target_os` on a `host_os` machine carry
/// no snapshot (`Generator.none`): what a program logs when it starts.
pub fn noneReason(allocator: std.mem.Allocator, target_os: Os, host_os: Os) std.mem.Allocator.Error![]const u8 {
    return std.fmt.allocPrint(allocator, "this program was built for {t} on a {t} machine, which runs no snapshot generator built for {t}", .{ target_os, host_os, target_os });
}

const testing = std.testing;

test "a native build's products carry the blob the host's generator writes" {
    try testing.expectEqual(Generator.host, productGenerator(true, .macos, .macos));
    try testing.expectEqual(Generator.host, productGenerator(true, .linux, .linux));
}

test "a cross build of the machine's own OS carries the target's blob, from a generator built for the target" {
    // The nightly's macos-x86_64 (Rosetta 2) and linux-arm64 (qemu-user):
    // the products restore the target's snapshot, never the host's.
    try testing.expectEqual(Generator.target, productGenerator(false, .macos, .macos));
    try testing.expectEqual(Generator.target, productGenerator(false, .linux, .linux));
}

test "a build for another OS carries no blob, and its reason names both OSes" {
    try testing.expectEqual(Generator.none, productGenerator(false, .ios, .macos));
    try testing.expectEqual(Generator.none, productGenerator(false, .linux, .macos));
    const why = try noneReason(testing.allocator, .ios, .macos);
    defer testing.allocator.free(why);
    try testing.expectEqualStrings("this program was built for ios on a macos machine, which runs no snapshot generator built for ios", why);
}
