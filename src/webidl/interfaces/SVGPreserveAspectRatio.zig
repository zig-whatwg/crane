//! Generated from: SVG.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SVGPreserveAspectRatioImpl = @import("impls").SVGPreserveAspectRatio;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");

pub const SVGPreserveAspectRatio = struct {
    pub const Meta = struct {
        pub const name = "SVGPreserveAspectRatio";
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
        pub const properties = webidl.exposure.attributes("SVGPreserveAspectRatio", implemented, .{
            .{ "align", "get_align", "set_align" },
            .{ "meetOrSlice", "get_meetOrSlice", "set_meetOrSlice" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "SVG_PRESERVEASPECTRATIO_UNKNOWN", "get_SVG_PRESERVEASPECTRATIO_UNKNOWN" },
            .{ "SVG_PRESERVEASPECTRATIO_NONE", "get_SVG_PRESERVEASPECTRATIO_NONE" },
            .{ "SVG_PRESERVEASPECTRATIO_XMINYMIN", "get_SVG_PRESERVEASPECTRATIO_XMINYMIN" },
            .{ "SVG_PRESERVEASPECTRATIO_XMIDYMIN", "get_SVG_PRESERVEASPECTRATIO_XMIDYMIN" },
            .{ "SVG_PRESERVEASPECTRATIO_XMAXYMIN", "get_SVG_PRESERVEASPECTRATIO_XMAXYMIN" },
            .{ "SVG_PRESERVEASPECTRATIO_XMINYMID", "get_SVG_PRESERVEASPECTRATIO_XMINYMID" },
            .{ "SVG_PRESERVEASPECTRATIO_XMIDYMID", "get_SVG_PRESERVEASPECTRATIO_XMIDYMID" },
            .{ "SVG_PRESERVEASPECTRATIO_XMAXYMID", "get_SVG_PRESERVEASPECTRATIO_XMAXYMID" },
            .{ "SVG_PRESERVEASPECTRATIO_XMINYMAX", "get_SVG_PRESERVEASPECTRATIO_XMINYMAX" },
            .{ "SVG_PRESERVEASPECTRATIO_XMIDYMAX", "get_SVG_PRESERVEASPECTRATIO_XMIDYMAX" },
            .{ "SVG_PRESERVEASPECTRATIO_XMAXYMAX", "get_SVG_PRESERVEASPECTRATIO_XMAXYMAX" },
            .{ "SVG_MEETORSLICE_UNKNOWN", "get_SVG_MEETORSLICE_UNKNOWN" },
            .{ "SVG_MEETORSLICE_MEET", "get_SVG_MEETORSLICE_MEET" },
            .{ "SVG_MEETORSLICE_SLICE", "get_SVG_MEETORSLICE_SLICE" },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("SVGPreserveAspectRatio", implemented, .{
            .{ "align", "get_align", "set_align" },
            .{ "meetOrSlice", "get_meetOrSlice", "set_meetOrSlice" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("SVGPreserveAspectRatio", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*SVGPreserveAspectRatioImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const unsigned short SVG_PRESERVEASPECTRATIO_UNKNOWN = 0;
    pub fn get_SVG_PRESERVEASPECTRATIO_UNKNOWN() u16 {
        return 0;
    }

    /// WebIDL constant: const unsigned short SVG_PRESERVEASPECTRATIO_NONE = 1;
    pub fn get_SVG_PRESERVEASPECTRATIO_NONE() u16 {
        return 1;
    }

    /// WebIDL constant: const unsigned short SVG_PRESERVEASPECTRATIO_XMINYMIN = 2;
    pub fn get_SVG_PRESERVEASPECTRATIO_XMINYMIN() u16 {
        return 2;
    }

    /// WebIDL constant: const unsigned short SVG_PRESERVEASPECTRATIO_XMIDYMIN = 3;
    pub fn get_SVG_PRESERVEASPECTRATIO_XMIDYMIN() u16 {
        return 3;
    }

    /// WebIDL constant: const unsigned short SVG_PRESERVEASPECTRATIO_XMAXYMIN = 4;
    pub fn get_SVG_PRESERVEASPECTRATIO_XMAXYMIN() u16 {
        return 4;
    }

    /// WebIDL constant: const unsigned short SVG_PRESERVEASPECTRATIO_XMINYMID = 5;
    pub fn get_SVG_PRESERVEASPECTRATIO_XMINYMID() u16 {
        return 5;
    }

    /// WebIDL constant: const unsigned short SVG_PRESERVEASPECTRATIO_XMIDYMID = 6;
    pub fn get_SVG_PRESERVEASPECTRATIO_XMIDYMID() u16 {
        return 6;
    }

    /// WebIDL constant: const unsigned short SVG_PRESERVEASPECTRATIO_XMAXYMID = 7;
    pub fn get_SVG_PRESERVEASPECTRATIO_XMAXYMID() u16 {
        return 7;
    }

    /// WebIDL constant: const unsigned short SVG_PRESERVEASPECTRATIO_XMINYMAX = 8;
    pub fn get_SVG_PRESERVEASPECTRATIO_XMINYMAX() u16 {
        return 8;
    }

    /// WebIDL constant: const unsigned short SVG_PRESERVEASPECTRATIO_XMIDYMAX = 9;
    pub fn get_SVG_PRESERVEASPECTRATIO_XMIDYMAX() u16 {
        return 9;
    }

    /// WebIDL constant: const unsigned short SVG_PRESERVEASPECTRATIO_XMAXYMAX = 10;
    pub fn get_SVG_PRESERVEASPECTRATIO_XMAXYMAX() u16 {
        return 10;
    }

    /// WebIDL constant: const unsigned short SVG_MEETORSLICE_UNKNOWN = 0;
    pub fn get_SVG_MEETORSLICE_UNKNOWN() u16 {
        return 0;
    }

    /// WebIDL constant: const unsigned short SVG_MEETORSLICE_MEET = 1;
    pub fn get_SVG_MEETORSLICE_MEET() u16 {
        return 1;
    }

    /// WebIDL constant: const unsigned short SVG_MEETORSLICE_SLICE = 2;
    pub fn get_SVG_MEETORSLICE_SLICE() u16 {
        return 2;
    }

    const delegates = .{
        .get_SVG_MEETORSLICE_MEET = &get_SVG_MEETORSLICE_MEET,
        .get_SVG_MEETORSLICE_SLICE = &get_SVG_MEETORSLICE_SLICE,
        .get_SVG_MEETORSLICE_UNKNOWN = &get_SVG_MEETORSLICE_UNKNOWN,
        .get_SVG_PRESERVEASPECTRATIO_NONE = &get_SVG_PRESERVEASPECTRATIO_NONE,
        .get_SVG_PRESERVEASPECTRATIO_UNKNOWN = &get_SVG_PRESERVEASPECTRATIO_UNKNOWN,
        .get_SVG_PRESERVEASPECTRATIO_XMAXYMAX = &get_SVG_PRESERVEASPECTRATIO_XMAXYMAX,
        .get_SVG_PRESERVEASPECTRATIO_XMAXYMID = &get_SVG_PRESERVEASPECTRATIO_XMAXYMID,
        .get_SVG_PRESERVEASPECTRATIO_XMAXYMIN = &get_SVG_PRESERVEASPECTRATIO_XMAXYMIN,
        .get_SVG_PRESERVEASPECTRATIO_XMIDYMAX = &get_SVG_PRESERVEASPECTRATIO_XMIDYMAX,
        .get_SVG_PRESERVEASPECTRATIO_XMIDYMID = &get_SVG_PRESERVEASPECTRATIO_XMIDYMID,
        .get_SVG_PRESERVEASPECTRATIO_XMIDYMIN = &get_SVG_PRESERVEASPECTRATIO_XMIDYMIN,
        .get_SVG_PRESERVEASPECTRATIO_XMINYMAX = &get_SVG_PRESERVEASPECTRATIO_XMINYMAX,
        .get_SVG_PRESERVEASPECTRATIO_XMINYMID = &get_SVG_PRESERVEASPECTRATIO_XMINYMID,
        .get_SVG_PRESERVEASPECTRATIO_XMINYMIN = &get_SVG_PRESERVEASPECTRATIO_XMINYMIN,
        .get_align = if (implemented.get_align) &get_align else null,
        .get_meetOrSlice = if (implemented.get_meetOrSlice) &get_meetOrSlice else null,

        .set_align = if (implemented.set_align) &set_align else null,
        .set_meetOrSlice = if (implemented.set_meetOrSlice) &set_meetOrSlice else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("SVGPreserveAspectRatio has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(SVGPreserveAspectRatioImpl, "init") and @hasDecl(SVGPreserveAspectRatioImpl, "initOwn")) @compileError("SVGPreserveAspectRatioImpl defines both init and initOwn");
        if (comptime @hasDecl(SVGPreserveAspectRatioImpl, "init")) return SVGPreserveAspectRatioImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(SVGPreserveAspectRatioImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try SVGPreserveAspectRatioImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(SVGPreserveAspectRatioImpl, "init")) return false;
        if (comptime @hasDecl(SVGPreserveAspectRatioImpl, "construction_args")) {
            inline for (SVGPreserveAspectRatioImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(SVGPreserveAspectRatioImpl, "deinit") and @hasDecl(SVGPreserveAspectRatioImpl, "deinitOwn")) @compileError("SVGPreserveAspectRatioImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(SVGPreserveAspectRatioImpl, "deinit")) return SVGPreserveAspectRatioImpl.deinit(instance);
        if (comptime @hasDecl(SVGPreserveAspectRatioImpl, "deinitOwn")) SVGPreserveAspectRatioImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "SVGPreserveAspectRatio")) {
            if (comptime @hasDecl(impls.SVGPreserveAspectRatio, "installHooks")) impls.SVGPreserveAspectRatio.installHooks();
        }
    }

    pub fn get_align(instance: *runtime.Instance) anyerror!u16 {
        if (comptime !implemented.get_align) @compileError("SVGPreserveAspectRatioImpl declares no get_align: SVGPreserveAspectRatio.align is not implemented");
        return try SVGPreserveAspectRatioImpl.get_align(instance);
    }

    pub fn set_align(instance: *runtime.Instance, value: u16) anyerror!void {
        if (comptime !implemented.set_align) @compileError("SVGPreserveAspectRatioImpl declares no set_align: SVGPreserveAspectRatio.align is not implemented");
        try SVGPreserveAspectRatioImpl.set_align(instance, value);
    }

    pub fn get_meetOrSlice(instance: *runtime.Instance) anyerror!u16 {
        if (comptime !implemented.get_meetOrSlice) @compileError("SVGPreserveAspectRatioImpl declares no get_meetOrSlice: SVGPreserveAspectRatio.meetOrSlice is not implemented");
        return try SVGPreserveAspectRatioImpl.get_meetOrSlice(instance);
    }

    pub fn set_meetOrSlice(instance: *runtime.Instance, value: u16) anyerror!void {
        if (comptime !implemented.set_meetOrSlice) @compileError("SVGPreserveAspectRatioImpl declares no set_meetOrSlice: SVGPreserveAspectRatio.meetOrSlice is not implemented");
        try SVGPreserveAspectRatioImpl.set_meetOrSlice(instance, value);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_align = @hasDecl(SVGPreserveAspectRatioImpl, "get_align"),
        .set_align = @hasDecl(SVGPreserveAspectRatioImpl, "set_align"),
        .get_meetOrSlice = @hasDecl(SVGPreserveAspectRatioImpl, "get_meetOrSlice"),
        .set_meetOrSlice = @hasDecl(SVGPreserveAspectRatioImpl, "set_meetOrSlice"),
    };
};
