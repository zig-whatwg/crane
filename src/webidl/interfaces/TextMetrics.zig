//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const TextMetricsImpl = @import("impls").TextMetrics;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");

pub const TextMetrics = struct {
    pub const Meta = struct {
        pub const name = "TextMetrics";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("TextMetrics", implemented, .{
            .{ "width", "get_width", null },
            .{ "actualBoundingBoxLeft", "get_actualBoundingBoxLeft", null },
            .{ "actualBoundingBoxRight", "get_actualBoundingBoxRight", null },
            .{ "fontBoundingBoxAscent", "get_fontBoundingBoxAscent", null },
            .{ "fontBoundingBoxDescent", "get_fontBoundingBoxDescent", null },
            .{ "actualBoundingBoxAscent", "get_actualBoundingBoxAscent", null },
            .{ "actualBoundingBoxDescent", "get_actualBoundingBoxDescent", null },
            .{ "emHeightAscent", "get_emHeightAscent", null },
            .{ "emHeightDescent", "get_emHeightDescent", null },
            .{ "hangingBaseline", "get_hangingBaseline", null },
            .{ "alphabeticBaseline", "get_alphabeticBaseline", null },
            .{ "ideographicBaseline", "get_ideographicBaseline", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("TextMetrics", implemented, .{
            .{ "width", "get_width", null },
            .{ "actualBoundingBoxLeft", "get_actualBoundingBoxLeft", null },
            .{ "actualBoundingBoxRight", "get_actualBoundingBoxRight", null },
            .{ "fontBoundingBoxAscent", "get_fontBoundingBoxAscent", null },
            .{ "fontBoundingBoxDescent", "get_fontBoundingBoxDescent", null },
            .{ "actualBoundingBoxAscent", "get_actualBoundingBoxAscent", null },
            .{ "actualBoundingBoxDescent", "get_actualBoundingBoxDescent", null },
            .{ "emHeightAscent", "get_emHeightAscent", null },
            .{ "emHeightDescent", "get_emHeightDescent", null },
            .{ "hangingBaseline", "get_hangingBaseline", null },
            .{ "alphabeticBaseline", "get_alphabeticBaseline", null },
            .{ "ideographicBaseline", "get_ideographicBaseline", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("TextMetrics", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*TextMetricsImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_actualBoundingBoxAscent = if (implemented.get_actualBoundingBoxAscent) &get_actualBoundingBoxAscent else null,
        .get_actualBoundingBoxDescent = if (implemented.get_actualBoundingBoxDescent) &get_actualBoundingBoxDescent else null,
        .get_actualBoundingBoxLeft = if (implemented.get_actualBoundingBoxLeft) &get_actualBoundingBoxLeft else null,
        .get_actualBoundingBoxRight = if (implemented.get_actualBoundingBoxRight) &get_actualBoundingBoxRight else null,
        .get_alphabeticBaseline = if (implemented.get_alphabeticBaseline) &get_alphabeticBaseline else null,
        .get_emHeightAscent = if (implemented.get_emHeightAscent) &get_emHeightAscent else null,
        .get_emHeightDescent = if (implemented.get_emHeightDescent) &get_emHeightDescent else null,
        .get_fontBoundingBoxAscent = if (implemented.get_fontBoundingBoxAscent) &get_fontBoundingBoxAscent else null,
        .get_fontBoundingBoxDescent = if (implemented.get_fontBoundingBoxDescent) &get_fontBoundingBoxDescent else null,
        .get_hangingBaseline = if (implemented.get_hangingBaseline) &get_hangingBaseline else null,
        .get_ideographicBaseline = if (implemented.get_ideographicBaseline) &get_ideographicBaseline else null,
        .get_width = if (implemented.get_width) &get_width else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("TextMetrics has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(TextMetricsImpl, "init") and @hasDecl(TextMetricsImpl, "initOwn")) @compileError("TextMetricsImpl defines both init and initOwn");
        if (comptime @hasDecl(TextMetricsImpl, "init")) return TextMetricsImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(TextMetricsImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try TextMetricsImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(TextMetricsImpl, "init")) return false;
        if (comptime @hasDecl(TextMetricsImpl, "construction_args")) {
            inline for (TextMetricsImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(TextMetricsImpl, "deinit") and @hasDecl(TextMetricsImpl, "deinitOwn")) @compileError("TextMetricsImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(TextMetricsImpl, "deinit")) return TextMetricsImpl.deinit(instance);
        if (comptime @hasDecl(TextMetricsImpl, "deinitOwn")) TextMetricsImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "TextMetrics")) {
            if (comptime @hasDecl(impls.TextMetrics, "installHooks")) impls.TextMetrics.installHooks();
        }
    }

    pub fn get_width(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_width) @compileError("TextMetricsImpl declares no get_width: TextMetrics.width is not implemented");
        return try TextMetricsImpl.get_width(instance);
    }

    pub fn get_actualBoundingBoxLeft(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_actualBoundingBoxLeft) @compileError("TextMetricsImpl declares no get_actualBoundingBoxLeft: TextMetrics.actualBoundingBoxLeft is not implemented");
        return try TextMetricsImpl.get_actualBoundingBoxLeft(instance);
    }

    pub fn get_actualBoundingBoxRight(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_actualBoundingBoxRight) @compileError("TextMetricsImpl declares no get_actualBoundingBoxRight: TextMetrics.actualBoundingBoxRight is not implemented");
        return try TextMetricsImpl.get_actualBoundingBoxRight(instance);
    }

    pub fn get_fontBoundingBoxAscent(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_fontBoundingBoxAscent) @compileError("TextMetricsImpl declares no get_fontBoundingBoxAscent: TextMetrics.fontBoundingBoxAscent is not implemented");
        return try TextMetricsImpl.get_fontBoundingBoxAscent(instance);
    }

    pub fn get_fontBoundingBoxDescent(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_fontBoundingBoxDescent) @compileError("TextMetricsImpl declares no get_fontBoundingBoxDescent: TextMetrics.fontBoundingBoxDescent is not implemented");
        return try TextMetricsImpl.get_fontBoundingBoxDescent(instance);
    }

    pub fn get_actualBoundingBoxAscent(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_actualBoundingBoxAscent) @compileError("TextMetricsImpl declares no get_actualBoundingBoxAscent: TextMetrics.actualBoundingBoxAscent is not implemented");
        return try TextMetricsImpl.get_actualBoundingBoxAscent(instance);
    }

    pub fn get_actualBoundingBoxDescent(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_actualBoundingBoxDescent) @compileError("TextMetricsImpl declares no get_actualBoundingBoxDescent: TextMetrics.actualBoundingBoxDescent is not implemented");
        return try TextMetricsImpl.get_actualBoundingBoxDescent(instance);
    }

    pub fn get_emHeightAscent(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_emHeightAscent) @compileError("TextMetricsImpl declares no get_emHeightAscent: TextMetrics.emHeightAscent is not implemented");
        return try TextMetricsImpl.get_emHeightAscent(instance);
    }

    pub fn get_emHeightDescent(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_emHeightDescent) @compileError("TextMetricsImpl declares no get_emHeightDescent: TextMetrics.emHeightDescent is not implemented");
        return try TextMetricsImpl.get_emHeightDescent(instance);
    }

    pub fn get_hangingBaseline(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_hangingBaseline) @compileError("TextMetricsImpl declares no get_hangingBaseline: TextMetrics.hangingBaseline is not implemented");
        return try TextMetricsImpl.get_hangingBaseline(instance);
    }

    pub fn get_alphabeticBaseline(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_alphabeticBaseline) @compileError("TextMetricsImpl declares no get_alphabeticBaseline: TextMetrics.alphabeticBaseline is not implemented");
        return try TextMetricsImpl.get_alphabeticBaseline(instance);
    }

    pub fn get_ideographicBaseline(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_ideographicBaseline) @compileError("TextMetricsImpl declares no get_ideographicBaseline: TextMetrics.ideographicBaseline is not implemented");
        return try TextMetricsImpl.get_ideographicBaseline(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_width = false, // TextMetricsImpl.get_width is a NotImplemented stub
        .get_actualBoundingBoxLeft = false, // TextMetricsImpl.get_actualBoundingBoxLeft is a NotImplemented stub
        .get_actualBoundingBoxRight = false, // TextMetricsImpl.get_actualBoundingBoxRight is a NotImplemented stub
        .get_fontBoundingBoxAscent = false, // TextMetricsImpl.get_fontBoundingBoxAscent is a NotImplemented stub
        .get_fontBoundingBoxDescent = false, // TextMetricsImpl.get_fontBoundingBoxDescent is a NotImplemented stub
        .get_actualBoundingBoxAscent = false, // TextMetricsImpl.get_actualBoundingBoxAscent is a NotImplemented stub
        .get_actualBoundingBoxDescent = false, // TextMetricsImpl.get_actualBoundingBoxDescent is a NotImplemented stub
        .get_emHeightAscent = false, // TextMetricsImpl.get_emHeightAscent is a NotImplemented stub
        .get_emHeightDescent = false, // TextMetricsImpl.get_emHeightDescent is a NotImplemented stub
        .get_hangingBaseline = false, // TextMetricsImpl.get_hangingBaseline is a NotImplemented stub
        .get_alphabeticBaseline = false, // TextMetricsImpl.get_alphabeticBaseline is a NotImplemented stub
        .get_ideographicBaseline = false, // TextMetricsImpl.get_ideographicBaseline is a NotImplemented stub
    };
};
