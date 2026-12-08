//! The engine's startup data built into a program (GitHub #211): the module
//! every products graph's browser module imports as "startup_data" (browser
//! process.zig; build.zig ModuleConfig.startup_data), made by the build
//! protocol's `ProductStartup` (src/runtime/engine_build_protocol.zig). The
//! engine adapter's build file either embeds the file its generator made for
//! the build's target - an anonymous import - or says why there is none.
//! A test build's graph imports another module under that name, whose
//! `path` names its generator's file.
//!
//! The bytes are static data in the program's read-only segment: nobody owns
//! or frees them, and the engine borrows them from the process's start to
//! its end (engine.EngineOptions.snapshot). They are aligned as V8 aligns
//! its own embedded blob (src/snapshot/mksnapshot.cc WriteSnapshotFileData:
//! `alignas(kPointerAlignment)`); Crane's build stamp is at the blob's end
//! (snapshot_loader.zig splitStamp), so the engine's part starts at its first
//! byte, aligned.
//!
//! Engine-neutral: no engine code, and the blob's format is the adapter's.
//! One module for every products graph: the build roots it at a copy of
//! this file (engine_build.ProductStartup.create), and it imports only its
//! facts and the blob.

const facts = @import("engine_startup_facts");

/// The startup data built into this program; null when it carries none
/// (`none` says why).
pub const embedded: ?[]const u8 = if (facts.embedded) &aligned else null;

/// Why this program carries no startup data - a target whose generator the
/// build machine cannot run, an engine that starts from none; "" when it
/// carries some.
pub const none: []const u8 = facts.none;

/// At least V8's kPointerAlignment on every target Crane builds (8 on 64-bit).
const alignment = 8;

/// Analysed only when `facts.embedded`: the import exists only then.
const aligned: [blob.len]u8 align(alignment) = blob.*;
const blob = @embedFile("engine_startup_blob");
