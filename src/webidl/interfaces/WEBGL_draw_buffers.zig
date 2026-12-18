//! Generated from: WEBGL_draw_buffers.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const WEBGL_draw_buffersImpl = @import("impls").WEBGL_draw_buffers;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const GLenum = @import("typedefs").GLenum;

pub const WEBGL_draw_buffers = struct {
    pub const Meta = struct {
        pub const name = "WEBGL_draw_buffers";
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
        pub const properties = webidl.exposure.attributes("WEBGL_draw_buffers", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "drawBuffersWEBGL", "call_drawBuffersWEBGL", 1 },
        });

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "COLOR_ATTACHMENT0_WEBGL", "get_COLOR_ATTACHMENT0_WEBGL" },
            .{ "COLOR_ATTACHMENT1_WEBGL", "get_COLOR_ATTACHMENT1_WEBGL" },
            .{ "COLOR_ATTACHMENT2_WEBGL", "get_COLOR_ATTACHMENT2_WEBGL" },
            .{ "COLOR_ATTACHMENT3_WEBGL", "get_COLOR_ATTACHMENT3_WEBGL" },
            .{ "COLOR_ATTACHMENT4_WEBGL", "get_COLOR_ATTACHMENT4_WEBGL" },
            .{ "COLOR_ATTACHMENT5_WEBGL", "get_COLOR_ATTACHMENT5_WEBGL" },
            .{ "COLOR_ATTACHMENT6_WEBGL", "get_COLOR_ATTACHMENT6_WEBGL" },
            .{ "COLOR_ATTACHMENT7_WEBGL", "get_COLOR_ATTACHMENT7_WEBGL" },
            .{ "COLOR_ATTACHMENT8_WEBGL", "get_COLOR_ATTACHMENT8_WEBGL" },
            .{ "COLOR_ATTACHMENT9_WEBGL", "get_COLOR_ATTACHMENT9_WEBGL" },
            .{ "COLOR_ATTACHMENT10_WEBGL", "get_COLOR_ATTACHMENT10_WEBGL" },
            .{ "COLOR_ATTACHMENT11_WEBGL", "get_COLOR_ATTACHMENT11_WEBGL" },
            .{ "COLOR_ATTACHMENT12_WEBGL", "get_COLOR_ATTACHMENT12_WEBGL" },
            .{ "COLOR_ATTACHMENT13_WEBGL", "get_COLOR_ATTACHMENT13_WEBGL" },
            .{ "COLOR_ATTACHMENT14_WEBGL", "get_COLOR_ATTACHMENT14_WEBGL" },
            .{ "COLOR_ATTACHMENT15_WEBGL", "get_COLOR_ATTACHMENT15_WEBGL" },
            .{ "DRAW_BUFFER0_WEBGL", "get_DRAW_BUFFER0_WEBGL" },
            .{ "DRAW_BUFFER1_WEBGL", "get_DRAW_BUFFER1_WEBGL" },
            .{ "DRAW_BUFFER2_WEBGL", "get_DRAW_BUFFER2_WEBGL" },
            .{ "DRAW_BUFFER3_WEBGL", "get_DRAW_BUFFER3_WEBGL" },
            .{ "DRAW_BUFFER4_WEBGL", "get_DRAW_BUFFER4_WEBGL" },
            .{ "DRAW_BUFFER5_WEBGL", "get_DRAW_BUFFER5_WEBGL" },
            .{ "DRAW_BUFFER6_WEBGL", "get_DRAW_BUFFER6_WEBGL" },
            .{ "DRAW_BUFFER7_WEBGL", "get_DRAW_BUFFER7_WEBGL" },
            .{ "DRAW_BUFFER8_WEBGL", "get_DRAW_BUFFER8_WEBGL" },
            .{ "DRAW_BUFFER9_WEBGL", "get_DRAW_BUFFER9_WEBGL" },
            .{ "DRAW_BUFFER10_WEBGL", "get_DRAW_BUFFER10_WEBGL" },
            .{ "DRAW_BUFFER11_WEBGL", "get_DRAW_BUFFER11_WEBGL" },
            .{ "DRAW_BUFFER12_WEBGL", "get_DRAW_BUFFER12_WEBGL" },
            .{ "DRAW_BUFFER13_WEBGL", "get_DRAW_BUFFER13_WEBGL" },
            .{ "DRAW_BUFFER14_WEBGL", "get_DRAW_BUFFER14_WEBGL" },
            .{ "DRAW_BUFFER15_WEBGL", "get_DRAW_BUFFER15_WEBGL" },
            .{ "MAX_COLOR_ATTACHMENTS_WEBGL", "get_MAX_COLOR_ATTACHMENTS_WEBGL" },
            .{ "MAX_DRAW_BUFFERS_WEBGL", "get_MAX_DRAW_BUFFERS_WEBGL" },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "drawBuffersWEBGL",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("WEBGL_draw_buffers", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("WEBGL_draw_buffers", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*WEBGL_draw_buffersImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const GLenum COLOR_ATTACHMENT0_WEBGL = 36064;
    pub fn get_COLOR_ATTACHMENT0_WEBGL() GLenum {
        return 36064;
    }

    /// WebIDL constant: const GLenum COLOR_ATTACHMENT1_WEBGL = 36065;
    pub fn get_COLOR_ATTACHMENT1_WEBGL() GLenum {
        return 36065;
    }

    /// WebIDL constant: const GLenum COLOR_ATTACHMENT2_WEBGL = 36066;
    pub fn get_COLOR_ATTACHMENT2_WEBGL() GLenum {
        return 36066;
    }

    /// WebIDL constant: const GLenum COLOR_ATTACHMENT3_WEBGL = 36067;
    pub fn get_COLOR_ATTACHMENT3_WEBGL() GLenum {
        return 36067;
    }

    /// WebIDL constant: const GLenum COLOR_ATTACHMENT4_WEBGL = 36068;
    pub fn get_COLOR_ATTACHMENT4_WEBGL() GLenum {
        return 36068;
    }

    /// WebIDL constant: const GLenum COLOR_ATTACHMENT5_WEBGL = 36069;
    pub fn get_COLOR_ATTACHMENT5_WEBGL() GLenum {
        return 36069;
    }

    /// WebIDL constant: const GLenum COLOR_ATTACHMENT6_WEBGL = 36070;
    pub fn get_COLOR_ATTACHMENT6_WEBGL() GLenum {
        return 36070;
    }

    /// WebIDL constant: const GLenum COLOR_ATTACHMENT7_WEBGL = 36071;
    pub fn get_COLOR_ATTACHMENT7_WEBGL() GLenum {
        return 36071;
    }

    /// WebIDL constant: const GLenum COLOR_ATTACHMENT8_WEBGL = 36072;
    pub fn get_COLOR_ATTACHMENT8_WEBGL() GLenum {
        return 36072;
    }

    /// WebIDL constant: const GLenum COLOR_ATTACHMENT9_WEBGL = 36073;
    pub fn get_COLOR_ATTACHMENT9_WEBGL() GLenum {
        return 36073;
    }

    /// WebIDL constant: const GLenum COLOR_ATTACHMENT10_WEBGL = 36074;
    pub fn get_COLOR_ATTACHMENT10_WEBGL() GLenum {
        return 36074;
    }

    /// WebIDL constant: const GLenum COLOR_ATTACHMENT11_WEBGL = 36075;
    pub fn get_COLOR_ATTACHMENT11_WEBGL() GLenum {
        return 36075;
    }

    /// WebIDL constant: const GLenum COLOR_ATTACHMENT12_WEBGL = 36076;
    pub fn get_COLOR_ATTACHMENT12_WEBGL() GLenum {
        return 36076;
    }

    /// WebIDL constant: const GLenum COLOR_ATTACHMENT13_WEBGL = 36077;
    pub fn get_COLOR_ATTACHMENT13_WEBGL() GLenum {
        return 36077;
    }

    /// WebIDL constant: const GLenum COLOR_ATTACHMENT14_WEBGL = 36078;
    pub fn get_COLOR_ATTACHMENT14_WEBGL() GLenum {
        return 36078;
    }

    /// WebIDL constant: const GLenum COLOR_ATTACHMENT15_WEBGL = 36079;
    pub fn get_COLOR_ATTACHMENT15_WEBGL() GLenum {
        return 36079;
    }

    /// WebIDL constant: const GLenum DRAW_BUFFER0_WEBGL = 34853;
    pub fn get_DRAW_BUFFER0_WEBGL() GLenum {
        return 34853;
    }

    /// WebIDL constant: const GLenum DRAW_BUFFER1_WEBGL = 34854;
    pub fn get_DRAW_BUFFER1_WEBGL() GLenum {
        return 34854;
    }

    /// WebIDL constant: const GLenum DRAW_BUFFER2_WEBGL = 34855;
    pub fn get_DRAW_BUFFER2_WEBGL() GLenum {
        return 34855;
    }

    /// WebIDL constant: const GLenum DRAW_BUFFER3_WEBGL = 34856;
    pub fn get_DRAW_BUFFER3_WEBGL() GLenum {
        return 34856;
    }

    /// WebIDL constant: const GLenum DRAW_BUFFER4_WEBGL = 34857;
    pub fn get_DRAW_BUFFER4_WEBGL() GLenum {
        return 34857;
    }

    /// WebIDL constant: const GLenum DRAW_BUFFER5_WEBGL = 34858;
    pub fn get_DRAW_BUFFER5_WEBGL() GLenum {
        return 34858;
    }

    /// WebIDL constant: const GLenum DRAW_BUFFER6_WEBGL = 34859;
    pub fn get_DRAW_BUFFER6_WEBGL() GLenum {
        return 34859;
    }

    /// WebIDL constant: const GLenum DRAW_BUFFER7_WEBGL = 34860;
    pub fn get_DRAW_BUFFER7_WEBGL() GLenum {
        return 34860;
    }

    /// WebIDL constant: const GLenum DRAW_BUFFER8_WEBGL = 34861;
    pub fn get_DRAW_BUFFER8_WEBGL() GLenum {
        return 34861;
    }

    /// WebIDL constant: const GLenum DRAW_BUFFER9_WEBGL = 34862;
    pub fn get_DRAW_BUFFER9_WEBGL() GLenum {
        return 34862;
    }

    /// WebIDL constant: const GLenum DRAW_BUFFER10_WEBGL = 34863;
    pub fn get_DRAW_BUFFER10_WEBGL() GLenum {
        return 34863;
    }

    /// WebIDL constant: const GLenum DRAW_BUFFER11_WEBGL = 34864;
    pub fn get_DRAW_BUFFER11_WEBGL() GLenum {
        return 34864;
    }

    /// WebIDL constant: const GLenum DRAW_BUFFER12_WEBGL = 34865;
    pub fn get_DRAW_BUFFER12_WEBGL() GLenum {
        return 34865;
    }

    /// WebIDL constant: const GLenum DRAW_BUFFER13_WEBGL = 34866;
    pub fn get_DRAW_BUFFER13_WEBGL() GLenum {
        return 34866;
    }

    /// WebIDL constant: const GLenum DRAW_BUFFER14_WEBGL = 34867;
    pub fn get_DRAW_BUFFER14_WEBGL() GLenum {
        return 34867;
    }

    /// WebIDL constant: const GLenum DRAW_BUFFER15_WEBGL = 34868;
    pub fn get_DRAW_BUFFER15_WEBGL() GLenum {
        return 34868;
    }

    /// WebIDL constant: const GLenum MAX_COLOR_ATTACHMENTS_WEBGL = 36063;
    pub fn get_MAX_COLOR_ATTACHMENTS_WEBGL() GLenum {
        return 36063;
    }

    /// WebIDL constant: const GLenum MAX_DRAW_BUFFERS_WEBGL = 34852;
    pub fn get_MAX_DRAW_BUFFERS_WEBGL() GLenum {
        return 34852;
    }

    const delegates = .{
        .get_COLOR_ATTACHMENT0_WEBGL = &get_COLOR_ATTACHMENT0_WEBGL,
        .get_COLOR_ATTACHMENT10_WEBGL = &get_COLOR_ATTACHMENT10_WEBGL,
        .get_COLOR_ATTACHMENT11_WEBGL = &get_COLOR_ATTACHMENT11_WEBGL,
        .get_COLOR_ATTACHMENT12_WEBGL = &get_COLOR_ATTACHMENT12_WEBGL,
        .get_COLOR_ATTACHMENT13_WEBGL = &get_COLOR_ATTACHMENT13_WEBGL,
        .get_COLOR_ATTACHMENT14_WEBGL = &get_COLOR_ATTACHMENT14_WEBGL,
        .get_COLOR_ATTACHMENT15_WEBGL = &get_COLOR_ATTACHMENT15_WEBGL,
        .get_COLOR_ATTACHMENT1_WEBGL = &get_COLOR_ATTACHMENT1_WEBGL,
        .get_COLOR_ATTACHMENT2_WEBGL = &get_COLOR_ATTACHMENT2_WEBGL,
        .get_COLOR_ATTACHMENT3_WEBGL = &get_COLOR_ATTACHMENT3_WEBGL,
        .get_COLOR_ATTACHMENT4_WEBGL = &get_COLOR_ATTACHMENT4_WEBGL,
        .get_COLOR_ATTACHMENT5_WEBGL = &get_COLOR_ATTACHMENT5_WEBGL,
        .get_COLOR_ATTACHMENT6_WEBGL = &get_COLOR_ATTACHMENT6_WEBGL,
        .get_COLOR_ATTACHMENT7_WEBGL = &get_COLOR_ATTACHMENT7_WEBGL,
        .get_COLOR_ATTACHMENT8_WEBGL = &get_COLOR_ATTACHMENT8_WEBGL,
        .get_COLOR_ATTACHMENT9_WEBGL = &get_COLOR_ATTACHMENT9_WEBGL,
        .get_DRAW_BUFFER0_WEBGL = &get_DRAW_BUFFER0_WEBGL,
        .get_DRAW_BUFFER10_WEBGL = &get_DRAW_BUFFER10_WEBGL,
        .get_DRAW_BUFFER11_WEBGL = &get_DRAW_BUFFER11_WEBGL,
        .get_DRAW_BUFFER12_WEBGL = &get_DRAW_BUFFER12_WEBGL,
        .get_DRAW_BUFFER13_WEBGL = &get_DRAW_BUFFER13_WEBGL,
        .get_DRAW_BUFFER14_WEBGL = &get_DRAW_BUFFER14_WEBGL,
        .get_DRAW_BUFFER15_WEBGL = &get_DRAW_BUFFER15_WEBGL,
        .get_DRAW_BUFFER1_WEBGL = &get_DRAW_BUFFER1_WEBGL,
        .get_DRAW_BUFFER2_WEBGL = &get_DRAW_BUFFER2_WEBGL,
        .get_DRAW_BUFFER3_WEBGL = &get_DRAW_BUFFER3_WEBGL,
        .get_DRAW_BUFFER4_WEBGL = &get_DRAW_BUFFER4_WEBGL,
        .get_DRAW_BUFFER5_WEBGL = &get_DRAW_BUFFER5_WEBGL,
        .get_DRAW_BUFFER6_WEBGL = &get_DRAW_BUFFER6_WEBGL,
        .get_DRAW_BUFFER7_WEBGL = &get_DRAW_BUFFER7_WEBGL,
        .get_DRAW_BUFFER8_WEBGL = &get_DRAW_BUFFER8_WEBGL,
        .get_DRAW_BUFFER9_WEBGL = &get_DRAW_BUFFER9_WEBGL,
        .get_MAX_COLOR_ATTACHMENTS_WEBGL = &get_MAX_COLOR_ATTACHMENTS_WEBGL,
        .get_MAX_DRAW_BUFFERS_WEBGL = &get_MAX_DRAW_BUFFERS_WEBGL,

        .call_drawBuffersWEBGL = if (implemented.call_drawBuffersWEBGL) &call_drawBuffersWEBGL else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("WEBGL_draw_buffers has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(WEBGL_draw_buffersImpl, "init") and @hasDecl(WEBGL_draw_buffersImpl, "initOwn")) @compileError("WEBGL_draw_buffersImpl defines both init and initOwn");
        if (comptime @hasDecl(WEBGL_draw_buffersImpl, "init")) return WEBGL_draw_buffersImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(WEBGL_draw_buffersImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try WEBGL_draw_buffersImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(WEBGL_draw_buffersImpl, "init")) return false;
        if (comptime @hasDecl(WEBGL_draw_buffersImpl, "construction_args")) {
            inline for (WEBGL_draw_buffersImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(WEBGL_draw_buffersImpl, "deinit") and @hasDecl(WEBGL_draw_buffersImpl, "deinitOwn")) @compileError("WEBGL_draw_buffersImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(WEBGL_draw_buffersImpl, "deinit")) return WEBGL_draw_buffersImpl.deinit(instance);
        if (comptime @hasDecl(WEBGL_draw_buffersImpl, "deinitOwn")) WEBGL_draw_buffersImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "WEBGL_draw_buffers")) {
            if (comptime @hasDecl(impls.WEBGL_draw_buffers, "installHooks")) impls.WEBGL_draw_buffers.installHooks();
        }
    }

    pub fn call_drawBuffersWEBGL(instance: *runtime.Instance, buffers: []const GLenum) anyerror!void {
        if (comptime !implemented.call_drawBuffersWEBGL) @compileError("WEBGL_draw_buffersImpl declares no call_drawBuffersWEBGL: WEBGL_draw_buffers.drawBuffersWEBGL is not implemented");

        return try WEBGL_draw_buffersImpl.call_drawBuffersWEBGL(instance, buffers);
    }

    /// WebIDL sequence arguments: the slice parameters that are one sequence
    /// argument, converted in their place, never a variadic (bit i = argument i).
    pub const sequence_arguments = .{
        .{ "call_drawBuffersWEBGL", 0b1 },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_drawBuffersWEBGL = false, // WEBGL_draw_buffersImpl.call_drawBuffersWEBGL is a NotImplemented stub
    };
};
