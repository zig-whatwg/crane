//! Generated from: webgpu.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const GPUBufferImpl = @import("impls").GPUBuffer;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const GPUObjectBase = @import("mixins").GPUObjectBase;
const GPUSize64Out = @import("typedefs").GPUSize64Out;
const GPUBufferMapState = @import("enums").GPUBufferMapState;
const GPUSize64 = @import("typedefs").GPUSize64;
const GPUFlagsConstant = @import("typedefs").GPUFlagsConstant;
const GPUMapModeFlags = @import("typedefs").GPUMapModeFlags;
const USVString = @import("typedefs").USVString;

pub const GPUBuffer = struct {
    pub const Meta = struct {
        pub const name = "GPUBuffer";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{
            GPUObjectBase,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("GPUBuffer", implemented, .{
            .{ "size", "get_size", null },
            .{ "usage", "get_usage", null },
            .{ "mapState", "get_mapState", null },
            .{ "label", "get_label", "set_label" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "mapAsync", "call_mapAsync", 1 },
            .{ "getMappedRange", "call_getMappedRange", 0 },
            .{ "unmap", "call_unmap", 0 },
            .{ "destroy", "call_destroy", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "mapAsync",
            "getMappedRange",
            "unmap",
            "destroy",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("GPUBuffer", implemented, .{
            .{ "size", "get_size", null },
            .{ "usage", "get_usage", null },
            .{ "mapState", "get_mapState", null },
            .{ "label", "get_label", "set_label" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("GPUBuffer", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*GPUBufferImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_label = if (implemented.get_label) &get_label else null,
        .get_mapState = if (implemented.get_mapState) &get_mapState else null,
        .get_size = if (implemented.get_size) &get_size else null,
        .get_usage = if (implemented.get_usage) &get_usage else null,

        .set_label = if (implemented.set_label) &set_label else null,

        .call_destroy = if (implemented.call_destroy) &call_destroy else null,
        .call_getMappedRange = if (implemented.call_getMappedRange) &call_getMappedRange else null,
        .call_mapAsync = if (implemented.call_mapAsync) &call_mapAsync else null,
        .call_unmap = if (implemented.call_unmap) &call_unmap else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("GPUBuffer has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(GPUBufferImpl, "init") and @hasDecl(GPUBufferImpl, "initOwn")) @compileError("GPUBufferImpl defines both init and initOwn");
        if (comptime @hasDecl(GPUBufferImpl, "init")) return GPUBufferImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(GPUBufferImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try GPUBufferImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(GPUBufferImpl, "init")) return false;
        if (comptime @hasDecl(GPUBufferImpl, "construction_args")) {
            inline for (GPUBufferImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(GPUBufferImpl, "deinit") and @hasDecl(GPUBufferImpl, "deinitOwn")) @compileError("GPUBufferImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(GPUBufferImpl, "deinit")) return GPUBufferImpl.deinit(instance);
        if (comptime @hasDecl(GPUBufferImpl, "deinitOwn")) GPUBufferImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "GPUBuffer")) {
            if (comptime @hasDecl(impls.GPUBuffer, "installHooks")) impls.GPUBuffer.installHooks();
        }
    }

    pub fn get_size(instance: *runtime.Instance) anyerror!GPUSize64Out {
        if (comptime !implemented.get_size) @compileError("GPUBufferImpl declares no get_size: GPUBuffer.size is not implemented");
        return try GPUBufferImpl.get_size(instance);
    }

    pub fn get_usage(instance: *runtime.Instance) anyerror!GPUFlagsConstant {
        if (comptime !implemented.get_usage) @compileError("GPUBufferImpl declares no get_usage: GPUBuffer.usage is not implemented");
        return try GPUBufferImpl.get_usage(instance);
    }

    pub fn get_mapState(instance: *runtime.Instance) anyerror!GPUBufferMapState {
        if (comptime !implemented.get_mapState) @compileError("GPUBufferImpl declares no get_mapState: GPUBuffer.mapState is not implemented");
        return try GPUBufferImpl.get_mapState(instance);
    }

    pub const get_label = mixins.GPUObjectBase.get_label;
    pub const set_label = mixins.GPUObjectBase.set_label;

    pub fn call_unmap(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_unmap) @compileError("GPUBufferImpl declares no call_unmap: GPUBuffer.unmap is not implemented");
        return try GPUBufferImpl.call_unmap(instance);
    }

    pub fn call_destroy(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_destroy) @compileError("GPUBufferImpl declares no call_destroy: GPUBuffer.destroy is not implemented");
        return try GPUBufferImpl.call_destroy(instance);
    }

    pub fn call_mapAsync(instance: *runtime.Instance, mode: GPUMapModeFlags, offset: webidl.Opt(GPUSize64), size: webidl.Opt(GPUSize64)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_mapAsync) @compileError("GPUBufferImpl declares no call_mapAsync: GPUBuffer.mapAsync is not implemented");

        return try GPUBufferImpl.call_mapAsync(instance, mode, offset, size);
    }

    pub fn call_getMappedRange(instance: *runtime.Instance, offset: webidl.Opt(GPUSize64), size: webidl.Opt(GPUSize64)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getMappedRange) @compileError("GPUBufferImpl declares no call_getMappedRange: GPUBuffer.getMappedRange is not implemented");

        return try GPUBufferImpl.call_getMappedRange(instance, offset, size);
    }

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_mapAsync",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_size = false, // GPUBufferImpl.get_size is a NotImplemented stub
        .get_usage = false, // GPUBufferImpl.get_usage is a NotImplemented stub
        .get_mapState = false, // GPUBufferImpl.get_mapState is a NotImplemented stub
        .get_label = mixins.GPUObjectBase.implemented.get_label,
        .set_label = mixins.GPUObjectBase.implemented.set_label,
        .call_unmap = false, // GPUBufferImpl.call_unmap is a NotImplemented stub
        .call_destroy = false, // GPUBufferImpl.call_destroy is a NotImplemented stub
        .call_mapAsync = false, // GPUBufferImpl.call_mapAsync is a NotImplemented stub
        .call_getMappedRange = false, // GPUBufferImpl.call_getMappedRange is a NotImplemented stub
    };
};
