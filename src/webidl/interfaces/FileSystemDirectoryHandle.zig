//! Generated from: fs.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const FileSystemDirectoryHandleImpl = @import("impls").FileSystemDirectoryHandle;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const FileSystemHandle = @import("interfaces").FileSystemHandle;
const FileSystemRemoveOptions = @import("dictionaries").FileSystemRemoveOptions;
const PermissionState = @import("enums").PermissionState;
const FileSystemGetFileOptions = @import("dictionaries").FileSystemGetFileOptions;
const FileSystemHandlePermissionDescriptor = @import("dictionaries").FileSystemHandlePermissionDescriptor;
const FileSystemGetDirectoryOptions = @import("dictionaries").FileSystemGetDirectoryOptions;
const FileSystemHandleKind = @import("enums").FileSystemHandleKind;
const USVString = @import("typedefs").USVString;
const FileSystemFileHandle = @import("interfaces").FileSystemFileHandle;

pub const FileSystemDirectoryHandle = struct {
    pub const Meta = struct {
        pub const name = "FileSystemDirectoryHandle";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = FileSystemHandle.State;
        pub const ParentInterface = FileSystemHandle;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
            .{ .name = "SecureContext" },
            .{ .name = "Serializable" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("FileSystemDirectoryHandle", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getFileHandle", "call_getFileHandle", 1 },
            .{ "getDirectoryHandle", "call_getDirectoryHandle", 1 },
            .{ "removeEntry", "call_removeEntry", 1 },
            .{ "resolve", "call_resolve", 1 },
            .{ "values", "call_values", 0 },
            .{ "getAsyncIterator", "call_getAsyncIterator", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getFileHandle",
            "getDirectoryHandle",
            "removeEntry",
            "resolve",
            "values",
            "getAsyncIterator",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "isSameEntry",
            "queryPermission",
            "requestPermission",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("FileSystemDirectoryHandle", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("FileSystemDirectoryHandle", implemented, .{});

        pub const has_constructor = false;

        /// Async iterable declaration (for Symbol.asyncIterator support)
        pub const async_iterable = .{
            .value_type = "FileSystemHandle",
            .key_type = "runtime.USVString",
            .options_type = null,
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*FileSystemDirectoryHandleImpl.InternalState = null,
        },
    );

    const delegates = .{
        .call_getAsyncIterator = if (implemented.call_getAsyncIterator) &call_getAsyncIterator else null,
        .call_getDirectoryHandle = if (implemented.call_getDirectoryHandle) &call_getDirectoryHandle else null,
        .call_getFileHandle = if (implemented.call_getFileHandle) &call_getFileHandle else null,
        .call_removeEntry = if (implemented.call_removeEntry) &call_removeEntry else null,
        .call_resolve = if (implemented.call_resolve) &call_resolve else null,
        .call_values = if (implemented.call_values) &call_values else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("FileSystemDirectoryHandle has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(FileSystemDirectoryHandleImpl, "init") and @hasDecl(FileSystemDirectoryHandleImpl, "initOwn")) @compileError("FileSystemDirectoryHandleImpl defines both init and initOwn");
        if (comptime @hasDecl(FileSystemDirectoryHandleImpl, "init")) return FileSystemDirectoryHandleImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(FileSystemDirectoryHandleImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try FileSystemDirectoryHandleImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(FileSystemDirectoryHandleImpl, "init")) return false;
        if (comptime @hasDecl(FileSystemDirectoryHandleImpl, "construction_args")) {
            inline for (FileSystemDirectoryHandleImpl.construction_args) |arg| {
                if (comptime std.mem.eql(u8, arg, name)) return true;
            }
        }
        return Meta.ParentInterface.takesConstructionArg(name);
    }

    /// The vtable's destructor: the destruction chain.
    pub fn deinit(instance: *runtime.Instance) void {
        deinitChain(instance);
    }

    /// The destruction chain: the impl's own part (`deinitOwn`), then the
    /// parent interface's - construction in reverse. An impl that still
    /// defines `deinit` chains by hand.
    pub inline fn deinitChain(instance: *runtime.Instance) void {
        if (comptime @hasDecl(FileSystemDirectoryHandleImpl, "deinit") and @hasDecl(FileSystemDirectoryHandleImpl, "deinitOwn")) @compileError("FileSystemDirectoryHandleImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(FileSystemDirectoryHandleImpl, "deinit")) return FileSystemDirectoryHandleImpl.deinit(instance);
        if (comptime @hasDecl(FileSystemDirectoryHandleImpl, "deinitOwn")) FileSystemDirectoryHandleImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "FileSystemDirectoryHandle")) {
            if (comptime @hasDecl(impls.FileSystemDirectoryHandle, "installHooks")) impls.FileSystemDirectoryHandle.installHooks();
        }
    }

    // HTML 2.7.1 serializable objects: FileSystemDirectoryHandle is [Serializable].

    /// FileSystemDirectoryHandle's serialization steps, given `value` and `serialized`: its impl's.
    pub fn serializationSteps(value: *runtime.Instance, serialized: *runtime.SerializationRecord) anyerror!void {
        return @import("impls").FileSystemDirectoryHandle.serializationSteps(value, serialized);
    }

    /// FileSystemDirectoryHandle's deserialization steps, given `serialized`, `value` and
    /// `target_realm`: its impl's.
    pub fn deserializationSteps(serialized: *runtime.DeserializationRecord, value: *runtime.Instance, target_realm: runtime.Context) anyerror!void {
        return @import("impls").FileSystemDirectoryHandle.deserializationSteps(serialized, value, target_realm);
    }

    /// HTML StructuredDeserialize steps 22.3 and 24.4: a new instance of
    /// FileSystemDirectoryHandle, created in `target_realm`, set up by its deserialization steps.
    /// Unwrapped: the engine wraps it in `target_realm`.
    fn deserializeNew(serialized: *runtime.DeserializationRecord, target_realm: runtime.Context) anyerror!*runtime.Instance {
        const value = try init(target_realm.allocator, target_realm);
        const generation = runtime.SlabAllocator.generationOf(value);
        errdefer value.releaseIfUnwrapped(generation);
        try deserializationSteps(serialized, value, target_realm);
        return value;
    }

    /// FileSystemDirectoryHandle's serialization and deserialization steps, as an engine finds
    /// them by interface identifier; null while its impl defines none.
    pub const serializable_steps: ?runtime.SerializableSteps = if (has_serializable_steps) .{
        .serialize = &serializationSteps,
        .deserialize = &deserializeNew,
    } else null;

    const has_serializable_steps = blk: {
        const impls = @import("impls");
        if (!@hasDecl(impls, "FileSystemDirectoryHandle")) break :blk false;
        break :blk @hasDecl(impls.FileSystemDirectoryHandle, "serializationSteps") and @hasDecl(impls.FileSystemDirectoryHandle, "deserializationSteps");
    };

    pub fn call_removeEntry(instance: *runtime.Instance, name: runtime.USVString, options: webidl.Opt(FileSystemRemoveOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_removeEntry) @compileError("FileSystemDirectoryHandleImpl declares no call_removeEntry: FileSystemDirectoryHandle.removeEntry is not implemented");

        return try FileSystemDirectoryHandleImpl.call_removeEntry(instance, name, options);
    }

    pub fn call_values(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_values) @compileError("FileSystemDirectoryHandleImpl declares no call_values: FileSystemDirectoryHandle.values is not implemented");
        return try FileSystemDirectoryHandleImpl.call_values(instance);
    }

    pub fn call_resolve(instance: *runtime.Instance, possibleDescendant: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_resolve) @compileError("FileSystemDirectoryHandleImpl declares no call_resolve: FileSystemDirectoryHandle.resolve is not implemented");

        return try FileSystemDirectoryHandleImpl.call_resolve(instance, possibleDescendant);
    }

    pub fn call_getDirectoryHandle(instance: *runtime.Instance, name: runtime.USVString, options: webidl.Opt(FileSystemGetDirectoryOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getDirectoryHandle) @compileError("FileSystemDirectoryHandleImpl declares no call_getDirectoryHandle: FileSystemDirectoryHandle.getDirectoryHandle is not implemented");

        return try FileSystemDirectoryHandleImpl.call_getDirectoryHandle(instance, name, options);
    }

    pub fn call_getAsyncIterator(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getAsyncIterator) @compileError("FileSystemDirectoryHandleImpl declares no call_getAsyncIterator: FileSystemDirectoryHandle.getAsyncIterator is not implemented");
        return try FileSystemDirectoryHandleImpl.call_getAsyncIterator(instance);
    }

    pub fn call_getFileHandle(instance: *runtime.Instance, name: runtime.USVString, options: webidl.Opt(FileSystemGetFileOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getFileHandle) @compileError("FileSystemDirectoryHandleImpl declares no call_getFileHandle: FileSystemDirectoryHandle.getFileHandle is not implemented");

        return try FileSystemDirectoryHandleImpl.call_getFileHandle(instance, name, options);
    }

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_resolve", 0, "FileSystemHandle" },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_removeEntry",
        "call_resolve",
        "call_getDirectoryHandle",
        "call_getFileHandle",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_removeEntry = false, // FileSystemDirectoryHandleImpl.call_removeEntry is a NotImplemented stub
        .call_values = false, // FileSystemDirectoryHandleImpl.call_values is a NotImplemented stub
        .call_resolve = false, // FileSystemDirectoryHandleImpl.call_resolve is a NotImplemented stub
        .call_getDirectoryHandle = false, // FileSystemDirectoryHandleImpl.call_getDirectoryHandle is a NotImplemented stub
        .call_getAsyncIterator = false, // FileSystemDirectoryHandleImpl.call_getAsyncIterator is a NotImplemented stub
        .call_getFileHandle = false, // FileSystemDirectoryHandleImpl.call_getFileHandle is a NotImplemented stub
    };
};
