//! Commands for the nightly's other build host, over ssh. ssh hands its
//! command line to the remote user's LOGIN shell - zsh on the macOS hosts -
//! and zsh's rules are not bash's: its NOMATCH aborts a command whose glob
//! matches nothing, so `rm -f dist/crane-*` on an empty dist stopped the
//! nightly's macos-x86_64 target (lane rel2's dry run, 12:45 PM ET
//! 2026-11-28). A script for another host therefore runs under bash, named,
//! whatever the login shell is: `bash -c '<script>'`, with the script as one
//! single-quoted word that any POSIX login shell (sh, bash, zsh) reads back
//! unchanged, quotes and spaces in it included. std only.

const std = @import("std");
const Allocator = std.mem.Allocator;

/// `s` as one single-quoted shell word: each `'` in it closes the quote,
/// adds an escaped quote and reopens it (`'it'\''s'`).
pub fn shellQuote(arena: Allocator, s: []const u8) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    try out.append(arena, '\'');
    for (s) |ch| {
        if (ch == '\'') try out.appendSlice(arena, "'\\''") else try out.append(arena, ch);
    }
    try out.append(arena, '\'');
    return out.toOwnedSlice(arena);
}

/// The command line that runs `script` under bash on the other host, for
/// ssh's last argument.
pub fn bashCommand(arena: Allocator, script: []const u8) ![]const u8 {
    return std.fmt.allocPrint(arena, "bash -c {s}", .{try shellQuote(arena, script)});
}
