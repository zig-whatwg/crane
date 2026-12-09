//! Generated from: entries-api.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const FileSystemEntryImpl = @import("impls").FileSystemEntry;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const FileSystemEntryCallback = @import("callbacks").FileSystemEntryCallback;
const USVString = @import("typedefs").USVString;
const FileSystem = @import("interfaces").FileSystem;
const ErrorCallback = @import("callbacks").ErrorCallback;

pub const FileSystemEntry = struct {
    pub const Meta = struct {
        pub const name = "FileSystemEntry";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("FileSystemEntry", implemented, .{
            .{ "isFile", "get_isFile", null },
            .{ "isDirectory", "get_isDirectory", null },
            .{ "name", "get_name", null },
            .{ "fullPath", "get_fullPath", null },
            .{ "filesystem", "get_filesystem", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getParent", "call_getParent", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getParent",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("FileSystemEntry", implemented, .{
            .{ "isFile", "get_isFile", null },
            .{ "isDirectory", "get_isDirectory", null },
            .{ "name", "get_name", null },
            .{ "fullPath", "get_fullPath", null },
            .{ "filesystem", "get_filesystem", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("FileSystemEntry", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*FileSystemEntryImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_filesystem = if (implemented.get_filesystem) &get_filesystem else null,
        .get_fullPath = if (implemented.get_fullPath) &get_fullPath else null,
        .get_isDirectory = if (implemented.get_isDirectory) &get_isDirectory else null,
        .get_isFile = if (implemented.get_isFile) &get_isFile else null,
        .get_name = if (implemented.get_name) &get_name else null,

        .call_getParent = if (implemented.call_getParent) &call_getParent else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("FileSystemEntry has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(FileSystemEntryImpl, "init") and @hasDecl(FileSystemEntryImpl, "initOwn")) @compileError("FileSystemEntryImpl defines both init and initOwn");
        if (comptime @hasDecl(FileSystemEntryImpl, "init")) return FileSystemEntryImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(FileSystemEntryImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try FileSystemEntryImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(FileSystemEntryImpl, "init")) return false;
        if (comptime @hasDecl(FileSystemEntryImpl, "construction_args")) {
            inline for (FileSystemEntryImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(FileSystemEntryImpl, "deinit") and @hasDecl(FileSystemEntryImpl, "deinitOwn")) @compileError("FileSystemEntryImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(FileSystemEntryImpl, "deinit")) return FileSystemEntryImpl.deinit(instance);
        if (comptime @hasDecl(FileSystemEntryImpl, "deinitOwn")) FileSystemEntryImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "FileSystemEntry")) {
            if (comptime @hasDecl(impls.FileSystemEntry, "installHooks")) impls.FileSystemEntry.installHooks();
        }
    }

    pub fn get_isFile(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_isFile) @compileError("FileSystemEntryImpl declares no get_isFile: FileSystemEntry.isFile is not implemented");
        return try FileSystemEntryImpl.get_isFile(instance);
    }

    pub fn get_isDirectory(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_isDirectory) @compileError("FileSystemEntryImpl declares no get_isDirectory: FileSystemEntry.isDirectory is not implemented");
        return try FileSystemEntryImpl.get_isDirectory(instance);
    }

    pub fn get_name(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_name) @compileError("FileSystemEntryImpl declares no get_name: FileSystemEntry.name is not implemented");
        return try FileSystemEntryImpl.get_name(instance);
    }

    pub fn get_fullPath(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_fullPath) @compileError("FileSystemEntryImpl declares no get_fullPath: FileSystemEntry.fullPath is not implemented");
        return try FileSystemEntryImpl.get_fullPath(instance);
    }

    pub fn get_filesystem(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_filesystem) @compileError("FileSystemEntryImpl declares no get_filesystem: FileSystemEntry.filesystem is not implemented");
        return try FileSystemEntryImpl.get_filesystem(instance);
    }

    pub fn call_getParent(instance: *runtime.Instance, successCallback: webidl.Opt(FileSystemEntryCallback), errorCallback: webidl.Opt(ErrorCallback)) anyerror!void {
        if (comptime !implemented.call_getParent) @compileError("FileSystemEntryImpl declares no call_getParent: FileSystemEntry.getParent is not implemented");

        return try FileSystemEntryImpl.call_getParent(instance, successCallback, errorCallback);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_isFile = false, // FileSystemEntryImpl.get_isFile is a NotImplemented stub
        .get_isDirectory = false, // FileSystemEntryImpl.get_isDirectory is a NotImplemented stub
        .get_name = false, // FileSystemEntryImpl.get_name is a NotImplemented stub
        .get_fullPath = false, // FileSystemEntryImpl.get_fullPath is a NotImplemented stub
        .get_filesystem = false, // FileSystemEntryImpl.get_filesystem is a NotImplemented stub
        .call_getParent = false, // FileSystemEntryImpl.call_getParent is a NotImplemented stub
    };
};
