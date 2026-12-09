//! Generated from: webgpu.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const GPUCanvasContextImpl = @import("impls").GPUCanvasContext;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const HTMLCanvasElementOrOffscreenCanvas = @import("typedefs").HTMLCanvasElementOrOffscreenCanvas;
const GPUCanvasConfiguration = @import("dictionaries").GPUCanvasConfiguration;
const GPUTexture = @import("interfaces").GPUTexture;

pub const GPUCanvasContext = struct {
    pub const Meta = struct {
        pub const name = "GPUCanvasContext";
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
        pub const properties = webidl.exposure.attributes("GPUCanvasContext", implemented, .{
            .{ "canvas", "get_canvas", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "configure", "call_configure", 1 },
            .{ "unconfigure", "call_unconfigure", 0 },
            .{ "getConfiguration", "call_getConfiguration", 0 },
            .{ "getCurrentTexture", "call_getCurrentTexture", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "configure",
            "unconfigure",
            "getConfiguration",
            "getCurrentTexture",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("GPUCanvasContext", implemented, .{
            .{ "canvas", "get_canvas", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("GPUCanvasContext", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*GPUCanvasContextImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_canvas = if (implemented.get_canvas) &get_canvas else null,

        .call_configure = if (implemented.call_configure) &call_configure else null,
        .call_getConfiguration = if (implemented.call_getConfiguration) &call_getConfiguration else null,
        .call_getCurrentTexture = if (implemented.call_getCurrentTexture) &call_getCurrentTexture else null,
        .call_unconfigure = if (implemented.call_unconfigure) &call_unconfigure else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("GPUCanvasContext has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(GPUCanvasContextImpl, "init") and @hasDecl(GPUCanvasContextImpl, "initOwn")) @compileError("GPUCanvasContextImpl defines both init and initOwn");
        if (comptime @hasDecl(GPUCanvasContextImpl, "init")) return GPUCanvasContextImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(GPUCanvasContextImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try GPUCanvasContextImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(GPUCanvasContextImpl, "init")) return false;
        if (comptime @hasDecl(GPUCanvasContextImpl, "construction_args")) {
            inline for (GPUCanvasContextImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(GPUCanvasContextImpl, "deinit") and @hasDecl(GPUCanvasContextImpl, "deinitOwn")) @compileError("GPUCanvasContextImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(GPUCanvasContextImpl, "deinit")) return GPUCanvasContextImpl.deinit(instance);
        if (comptime @hasDecl(GPUCanvasContextImpl, "deinitOwn")) GPUCanvasContextImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "GPUCanvasContext")) {
            if (comptime @hasDecl(impls.GPUCanvasContext, "installHooks")) impls.GPUCanvasContext.installHooks();
        }
    }

    pub fn get_canvas(instance: *runtime.Instance) anyerror!HTMLCanvasElementOrOffscreenCanvas {
        if (comptime !implemented.get_canvas) @compileError("GPUCanvasContextImpl declares no get_canvas: GPUCanvasContext.canvas is not implemented");
        return try GPUCanvasContextImpl.get_canvas(instance);
    }

    pub fn call_configure(instance: *runtime.Instance, configuration: GPUCanvasConfiguration) anyerror!void {
        if (comptime !implemented.call_configure) @compileError("GPUCanvasContextImpl declares no call_configure: GPUCanvasContext.configure is not implemented");

        return try GPUCanvasContextImpl.call_configure(instance, configuration);
    }

    pub fn call_getCurrentTexture(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_getCurrentTexture) @compileError("GPUCanvasContextImpl declares no call_getCurrentTexture: GPUCanvasContext.getCurrentTexture is not implemented");
        return try GPUCanvasContextImpl.call_getCurrentTexture(instance);
    }

    pub fn call_unconfigure(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_unconfigure) @compileError("GPUCanvasContextImpl declares no call_unconfigure: GPUCanvasContext.unconfigure is not implemented");
        return try GPUCanvasContextImpl.call_unconfigure(instance);
    }

    pub fn call_getConfiguration(instance: *runtime.Instance) anyerror!?GPUCanvasConfiguration {
        if (comptime !implemented.call_getConfiguration) @compileError("GPUCanvasContextImpl declares no call_getConfiguration: GPUCanvasContext.getConfiguration is not implemented");
        return try GPUCanvasContextImpl.call_getConfiguration(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_canvas = false, // GPUCanvasContextImpl.get_canvas is a NotImplemented stub
        .call_configure = false, // GPUCanvasContextImpl.call_configure is a NotImplemented stub
        .call_getCurrentTexture = false, // GPUCanvasContextImpl.call_getCurrentTexture is a NotImplemented stub
        .call_unconfigure = false, // GPUCanvasContextImpl.call_unconfigure is a NotImplemented stub
        .call_getConfiguration = @hasDecl(GPUCanvasContextImpl, "call_getConfiguration"),
    };
};
