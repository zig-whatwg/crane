//! Generated from: WEBGL_draw_instanced_base_vertex_base_instance.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const WEBGL_draw_instanced_base_vertex_base_instanceImpl = @import("impls").WEBGL_draw_instanced_base_vertex_base_instance;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const GLenum = @import("typedefs").GLenum;
const GLint = @import("typedefs").GLint;
const GLintptr = @import("typedefs").GLintptr;
const GLsizei = @import("typedefs").GLsizei;
const GLuint = @import("typedefs").GLuint;

pub const WEBGL_draw_instanced_base_vertex_base_instance = struct {
    pub const Meta = struct {
        pub const name = "WEBGL_draw_instanced_base_vertex_base_instance";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
            .{ .name = "LegacyNoInterfaceObject" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("WEBGL_draw_instanced_base_vertex_base_instance", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "drawArraysInstancedBaseInstanceWEBGL", "call_drawArraysInstancedBaseInstanceWEBGL", 5 },
            .{ "drawElementsInstancedBaseVertexBaseInstanceWEBGL", "call_drawElementsInstancedBaseVertexBaseInstanceWEBGL", 7 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "drawArraysInstancedBaseInstanceWEBGL",
            "drawElementsInstancedBaseVertexBaseInstanceWEBGL",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("WEBGL_draw_instanced_base_vertex_base_instance", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("WEBGL_draw_instanced_base_vertex_base_instance", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*WEBGL_draw_instanced_base_vertex_base_instanceImpl.InternalState = null,
        },
    );

    const delegates = .{
        .call_drawArraysInstancedBaseInstanceWEBGL = if (implemented.call_drawArraysInstancedBaseInstanceWEBGL) &call_drawArraysInstancedBaseInstanceWEBGL else null,
        .call_drawElementsInstancedBaseVertexBaseInstanceWEBGL = if (implemented.call_drawElementsInstancedBaseVertexBaseInstanceWEBGL) &call_drawElementsInstancedBaseVertexBaseInstanceWEBGL else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("WEBGL_draw_instanced_base_vertex_base_instance has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(WEBGL_draw_instanced_base_vertex_base_instanceImpl, "init") and @hasDecl(WEBGL_draw_instanced_base_vertex_base_instanceImpl, "initOwn")) @compileError("WEBGL_draw_instanced_base_vertex_base_instanceImpl defines both init and initOwn");
        if (comptime @hasDecl(WEBGL_draw_instanced_base_vertex_base_instanceImpl, "init")) return WEBGL_draw_instanced_base_vertex_base_instanceImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(WEBGL_draw_instanced_base_vertex_base_instanceImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try WEBGL_draw_instanced_base_vertex_base_instanceImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(WEBGL_draw_instanced_base_vertex_base_instanceImpl, "init")) return false;
        if (comptime @hasDecl(WEBGL_draw_instanced_base_vertex_base_instanceImpl, "construction_args")) {
            inline for (WEBGL_draw_instanced_base_vertex_base_instanceImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(WEBGL_draw_instanced_base_vertex_base_instanceImpl, "deinit") and @hasDecl(WEBGL_draw_instanced_base_vertex_base_instanceImpl, "deinitOwn")) @compileError("WEBGL_draw_instanced_base_vertex_base_instanceImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(WEBGL_draw_instanced_base_vertex_base_instanceImpl, "deinit")) return WEBGL_draw_instanced_base_vertex_base_instanceImpl.deinit(instance);
        if (comptime @hasDecl(WEBGL_draw_instanced_base_vertex_base_instanceImpl, "deinitOwn")) WEBGL_draw_instanced_base_vertex_base_instanceImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "WEBGL_draw_instanced_base_vertex_base_instance")) {
            if (comptime @hasDecl(impls.WEBGL_draw_instanced_base_vertex_base_instance, "installHooks")) impls.WEBGL_draw_instanced_base_vertex_base_instance.installHooks();
        }
    }

    pub fn call_drawElementsInstancedBaseVertexBaseInstanceWEBGL(instance: *runtime.Instance, mode: GLenum, count: GLsizei, @"type": GLenum, offset: GLintptr, instanceCount: GLsizei, baseVertex: GLint, baseInstance: GLuint) anyerror!void {
        if (comptime !implemented.call_drawElementsInstancedBaseVertexBaseInstanceWEBGL) @compileError("WEBGL_draw_instanced_base_vertex_base_instanceImpl declares no call_drawElementsInstancedBaseVertexBaseInstanceWEBGL: WEBGL_draw_instanced_base_vertex_base_instance.drawElementsInstancedBaseVertexBaseInstanceWEBGL is not implemented");

        return try WEBGL_draw_instanced_base_vertex_base_instanceImpl.call_drawElementsInstancedBaseVertexBaseInstanceWEBGL(instance, mode, count, @"type", offset, instanceCount, baseVertex, baseInstance);
    }

    pub fn call_drawArraysInstancedBaseInstanceWEBGL(instance: *runtime.Instance, mode: GLenum, first: GLint, count: GLsizei, instanceCount: GLsizei, baseInstance: GLuint) anyerror!void {
        if (comptime !implemented.call_drawArraysInstancedBaseInstanceWEBGL) @compileError("WEBGL_draw_instanced_base_vertex_base_instanceImpl declares no call_drawArraysInstancedBaseInstanceWEBGL: WEBGL_draw_instanced_base_vertex_base_instance.drawArraysInstancedBaseInstanceWEBGL is not implemented");

        return try WEBGL_draw_instanced_base_vertex_base_instanceImpl.call_drawArraysInstancedBaseInstanceWEBGL(instance, mode, first, count, instanceCount, baseInstance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_drawElementsInstancedBaseVertexBaseInstanceWEBGL = false, // WEBGL_draw_instanced_base_vertex_base_instanceImpl.call_drawElementsInstancedBaseVertexBaseInstanceWEBGL is a NotImplemented stub
        .call_drawArraysInstancedBaseInstanceWEBGL = false, // WEBGL_draw_instanced_base_vertex_base_instanceImpl.call_drawArraysInstancedBaseInstanceWEBGL is a NotImplemented stub
    };
};
