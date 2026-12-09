//! Generated from: fs.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const FileSystemSyncAccessHandleImpl = @import("impls").FileSystemSyncAccessHandle;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const AllowSharedBufferSource = @import("typedefs").AllowSharedBufferSource;
const FileSystemReadWriteOptions = @import("dictionaries").FileSystemReadWriteOptions;

pub const FileSystemSyncAccessHandle = struct {
    pub const Meta = struct {
        pub const name = "FileSystemSyncAccessHandle";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "DedicatedWorker" } },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .DedicatedWorker = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("FileSystemSyncAccessHandle", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "read", "call_read", 1 },
            .{ "write", "call_write", 1 },
            .{ "truncate", "call_truncate", 1 },
            .{ "getSize", "call_getSize", 0 },
            .{ "flush", "call_flush", 0 },
            .{ "close", "call_close", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "read",
            "write",
            "truncate",
            "getSize",
            "flush",
            "close",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("FileSystemSyncAccessHandle", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("FileSystemSyncAccessHandle", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*FileSystemSyncAccessHandleImpl.InternalState = null,
        },
    );

    const delegates = .{
        .call_close = if (implemented.call_close) &call_close else null,
        .call_flush = if (implemented.call_flush) &call_flush else null,
        .call_getSize = if (implemented.call_getSize) &call_getSize else null,
        .call_read = if (implemented.call_read) &call_read else null,
        .call_truncate = if (implemented.call_truncate) &call_truncate else null,
        .call_write = if (implemented.call_write) &call_write else null,

        .deinit = &deinit,
    };
    pub const vtable = runtime.buildVTable(&delegates, Meta.name, State);

    /// Make a new instance: the construction chain, this interface's State
    /// and vtable.
    pub fn init(allocator: std.mem.Allocator, ctx: runtime.Context) !*runtime.Instance {
        return initChain(allocator, State, &vtable, ctx, .{});
    }

    /// Make a new instance with construction arguments: facts given at
    /// construction, as a C++ constructor's parameters. Each field of `args`
    /// must be taken by an impl on the chain (its `construction_args`).
    pub fn initWith(allocator: std.mem.Allocator, ctx: runtime.Context, args: anytype) !*runtime.Instance {
        inline for (@typeInfo(@TypeOf(args)).@"struct".field_names) |field_name| {
            if (comptime !takesConstructionArg(field_name)) @compileError("FileSystemSyncAccessHandle has no construction argument '" ++ field_name ++ "'");
        }
        return initChain(allocator, State, &vtable, ctx, args);
    }

    /// The construction chain for a descendant's State and vtable, for an
    /// impl that still chains by hand.
    pub fn initWithState(
        allocator: std.mem.Allocator,
        comptime StateType: type,
        vtable_ptr: *const runtime.VTable,
        ctx: runtime.Context,
    ) !*runtime.Instance {
        return initChain(allocator, StateType, vtable_ptr, ctx, .{});
    }

    /// The construction chain: the parent interface's, then the impl's own
    /// steps (`initOwn`), whose failure unwinds the parent's part and frees
    /// the slot. An impl that still defines `init` chains by hand.
    pub inline fn initChain(
        allocator: std.mem.Allocator,
        comptime StateType: type,
        vtable_ptr: *const runtime.VTable,
        ctx: runtime.Context,
        args: anytype,
    ) !*runtime.Instance {
        if (comptime @hasDecl(FileSystemSyncAccessHandleImpl, "init") and @hasDecl(FileSystemSyncAccessHandleImpl, "initOwn")) @compileError("FileSystemSyncAccessHandleImpl defines both init and initOwn");
        if (comptime @hasDecl(FileSystemSyncAccessHandleImpl, "init")) return FileSystemSyncAccessHandleImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(FileSystemSyncAccessHandleImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try FileSystemSyncAccessHandleImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(FileSystemSyncAccessHandleImpl, "init")) return false;
        if (comptime @hasDecl(FileSystemSyncAccessHandleImpl, "construction_args")) {
            inline for (FileSystemSyncAccessHandleImpl.construction_args) |arg| {
                if (comptime std.mem.eql(u8, arg, name)) return true;
            }
        }
        return false;
    }

    /// The vtable's destructor: the destruction chain.
    pub fn deinit(instance: *runtime.Instance) void {
        deinitChain(instance);
    }

    /// The destruction chain: the impl's own part (`deinitOwn`), then the
    /// parent interface's - construction in reverse. An impl that still
    /// defines `deinit` chains by hand.
    pub inline fn deinitChain(instance: *runtime.Instance) void {
        if (comptime @hasDecl(FileSystemSyncAccessHandleImpl, "deinit") and @hasDecl(FileSystemSyncAccessHandleImpl, "deinitOwn")) @compileError("FileSystemSyncAccessHandleImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(FileSystemSyncAccessHandleImpl, "deinit")) return FileSystemSyncAccessHandleImpl.deinit(instance);
        if (comptime @hasDecl(FileSystemSyncAccessHandleImpl, "deinitOwn")) FileSystemSyncAccessHandleImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "FileSystemSyncAccessHandle")) {
            if (comptime @hasDecl(impls.FileSystemSyncAccessHandle, "installHooks")) impls.FileSystemSyncAccessHandle.installHooks();
        }
    }

    pub fn call_getSize(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.call_getSize) @compileError("FileSystemSyncAccessHandleImpl declares no call_getSize: FileSystemSyncAccessHandle.getSize is not implemented");
        return try FileSystemSyncAccessHandleImpl.call_getSize(instance);
    }

    pub fn call_flush(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_flush) @compileError("FileSystemSyncAccessHandleImpl declares no call_flush: FileSystemSyncAccessHandle.flush is not implemented");
        return try FileSystemSyncAccessHandleImpl.call_flush(instance);
    }

    pub fn call_read(instance: *runtime.Instance, buffer: AllowSharedBufferSource, options: webidl.Opt(FileSystemReadWriteOptions)) anyerror!u64 {
        if (comptime !implemented.call_read) @compileError("FileSystemSyncAccessHandleImpl declares no call_read: FileSystemSyncAccessHandle.read is not implemented");

        return try FileSystemSyncAccessHandleImpl.call_read(instance, buffer, options);
    }

    pub fn call_write(instance: *runtime.Instance, buffer: AllowSharedBufferSource, options: webidl.Opt(FileSystemReadWriteOptions)) anyerror!u64 {
        if (comptime !implemented.call_write) @compileError("FileSystemSyncAccessHandleImpl declares no call_write: FileSystemSyncAccessHandle.write is not implemented");

        return try FileSystemSyncAccessHandleImpl.call_write(instance, buffer, options);
    }

    pub fn call_truncate(instance: *runtime.Instance, newSize: u64) anyerror!void {
        if (comptime !implemented.call_truncate) @compileError("FileSystemSyncAccessHandleImpl declares no call_truncate: FileSystemSyncAccessHandle.truncate is not implemented");

        return try FileSystemSyncAccessHandleImpl.call_truncate(instance, newSize);
    }

    pub fn call_close(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_close) @compileError("FileSystemSyncAccessHandleImpl declares no call_close: FileSystemSyncAccessHandle.close is not implemented");
        return try FileSystemSyncAccessHandleImpl.call_close(instance);
    }

    /// WebIDL [EnforceRange]: the integer arguments and attribute values
    /// whose conversion takes that branch of ConvertToInt (bit i = argument i;
    /// an attribute setter's value is bit 0).
    pub const enforce_range = .{
        .{ "call_truncate", 0b1 },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_getSize = false, // FileSystemSyncAccessHandleImpl.call_getSize is a NotImplemented stub
        .call_flush = false, // FileSystemSyncAccessHandleImpl.call_flush is a NotImplemented stub
        .call_read = false, // FileSystemSyncAccessHandleImpl.call_read is a NotImplemented stub
        .call_write = false, // FileSystemSyncAccessHandleImpl.call_write is a NotImplemented stub
        .call_truncate = false, // FileSystemSyncAccessHandleImpl.call_truncate is a NotImplemented stub
        .call_close = false, // FileSystemSyncAccessHandleImpl.call_close is a NotImplemented stub
    };
};
