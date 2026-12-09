//! Generated from: webgpu.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const GPUAdapterInfoImpl = @import("impls").GPUAdapterInfo;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMString = @import("typedefs").DOMString;

pub const GPUAdapterInfo = struct {
    pub const Meta = struct {
        pub const name = "GPUAdapterInfo";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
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
        pub const properties = webidl.exposure.attributes("GPUAdapterInfo", implemented, .{
            .{ "vendor", "get_vendor", null },
            .{ "architecture", "get_architecture", null },
            .{ "device", "get_device", null },
            .{ "description", "get_description", null },
            .{ "subgroupMinSize", "get_subgroupMinSize", null },
            .{ "subgroupMaxSize", "get_subgroupMaxSize", null },
            .{ "isFallbackAdapter", "get_isFallbackAdapter", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("GPUAdapterInfo", implemented, .{
            .{ "vendor", "get_vendor", null },
            .{ "architecture", "get_architecture", null },
            .{ "device", "get_device", null },
            .{ "description", "get_description", null },
            .{ "subgroupMinSize", "get_subgroupMinSize", null },
            .{ "subgroupMaxSize", "get_subgroupMaxSize", null },
            .{ "isFallbackAdapter", "get_isFallbackAdapter", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("GPUAdapterInfo", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*GPUAdapterInfoImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_architecture = if (implemented.get_architecture) &get_architecture else null,
        .get_description = if (implemented.get_description) &get_description else null,
        .get_device = if (implemented.get_device) &get_device else null,
        .get_isFallbackAdapter = if (implemented.get_isFallbackAdapter) &get_isFallbackAdapter else null,
        .get_subgroupMaxSize = if (implemented.get_subgroupMaxSize) &get_subgroupMaxSize else null,
        .get_subgroupMinSize = if (implemented.get_subgroupMinSize) &get_subgroupMinSize else null,
        .get_vendor = if (implemented.get_vendor) &get_vendor else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("GPUAdapterInfo has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(GPUAdapterInfoImpl, "init") and @hasDecl(GPUAdapterInfoImpl, "initOwn")) @compileError("GPUAdapterInfoImpl defines both init and initOwn");
        if (comptime @hasDecl(GPUAdapterInfoImpl, "init")) return GPUAdapterInfoImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(GPUAdapterInfoImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try GPUAdapterInfoImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(GPUAdapterInfoImpl, "init")) return false;
        if (comptime @hasDecl(GPUAdapterInfoImpl, "construction_args")) {
            inline for (GPUAdapterInfoImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(GPUAdapterInfoImpl, "deinit") and @hasDecl(GPUAdapterInfoImpl, "deinitOwn")) @compileError("GPUAdapterInfoImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(GPUAdapterInfoImpl, "deinit")) return GPUAdapterInfoImpl.deinit(instance);
        if (comptime @hasDecl(GPUAdapterInfoImpl, "deinitOwn")) GPUAdapterInfoImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "GPUAdapterInfo")) {
            if (comptime @hasDecl(impls.GPUAdapterInfo, "installHooks")) impls.GPUAdapterInfo.installHooks();
        }
    }

    pub fn get_vendor(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_vendor) @compileError("GPUAdapterInfoImpl declares no get_vendor: GPUAdapterInfo.vendor is not implemented");
        return try GPUAdapterInfoImpl.get_vendor(instance);
    }

    pub fn get_architecture(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_architecture) @compileError("GPUAdapterInfoImpl declares no get_architecture: GPUAdapterInfo.architecture is not implemented");
        return try GPUAdapterInfoImpl.get_architecture(instance);
    }

    pub fn get_device(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_device) @compileError("GPUAdapterInfoImpl declares no get_device: GPUAdapterInfo.device is not implemented");
        return try GPUAdapterInfoImpl.get_device(instance);
    }

    pub fn get_description(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_description) @compileError("GPUAdapterInfoImpl declares no get_description: GPUAdapterInfo.description is not implemented");
        return try GPUAdapterInfoImpl.get_description(instance);
    }

    pub fn get_subgroupMinSize(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_subgroupMinSize) @compileError("GPUAdapterInfoImpl declares no get_subgroupMinSize: GPUAdapterInfo.subgroupMinSize is not implemented");
        return try GPUAdapterInfoImpl.get_subgroupMinSize(instance);
    }

    pub fn get_subgroupMaxSize(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_subgroupMaxSize) @compileError("GPUAdapterInfoImpl declares no get_subgroupMaxSize: GPUAdapterInfo.subgroupMaxSize is not implemented");
        return try GPUAdapterInfoImpl.get_subgroupMaxSize(instance);
    }

    pub fn get_isFallbackAdapter(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_isFallbackAdapter) @compileError("GPUAdapterInfoImpl declares no get_isFallbackAdapter: GPUAdapterInfo.isFallbackAdapter is not implemented");
        return try GPUAdapterInfoImpl.get_isFallbackAdapter(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_vendor = false, // GPUAdapterInfoImpl.get_vendor is a NotImplemented stub
        .get_architecture = false, // GPUAdapterInfoImpl.get_architecture is a NotImplemented stub
        .get_device = false, // GPUAdapterInfoImpl.get_device is a NotImplemented stub
        .get_description = false, // GPUAdapterInfoImpl.get_description is a NotImplemented stub
        .get_subgroupMinSize = false, // GPUAdapterInfoImpl.get_subgroupMinSize is a NotImplemented stub
        .get_subgroupMaxSize = false, // GPUAdapterInfoImpl.get_subgroupMaxSize is a NotImplemented stub
        .get_isFallbackAdapter = false, // GPUAdapterInfoImpl.get_isFallbackAdapter is a NotImplemented stub
    };
};
