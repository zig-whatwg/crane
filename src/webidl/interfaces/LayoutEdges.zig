//! Generated from: css-layout-api.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const LayoutEdgesImpl = @import("impls").LayoutEdges;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");

pub const LayoutEdges = struct {
    pub const Meta = struct {
        pub const name = "LayoutEdges";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "LayoutWorklet" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .LayoutWorklet = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("LayoutEdges", implemented, .{
            .{ "inlineStart", "get_inlineStart", null },
            .{ "inlineEnd", "get_inlineEnd", null },
            .{ "blockStart", "get_blockStart", null },
            .{ "blockEnd", "get_blockEnd", null },
            .{ "inline", "get_inline", null },
            .{ "block", "get_block", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("LayoutEdges", implemented, .{
            .{ "inlineStart", "get_inlineStart", null },
            .{ "inlineEnd", "get_inlineEnd", null },
            .{ "blockStart", "get_blockStart", null },
            .{ "blockEnd", "get_blockEnd", null },
            .{ "inline", "get_inline", null },
            .{ "block", "get_block", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("LayoutEdges", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*LayoutEdgesImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_block = if (implemented.get_block) &get_block else null,
        .get_blockEnd = if (implemented.get_blockEnd) &get_blockEnd else null,
        .get_blockStart = if (implemented.get_blockStart) &get_blockStart else null,
        .get_inline = if (implemented.get_inline) &get_inline else null,
        .get_inlineEnd = if (implemented.get_inlineEnd) &get_inlineEnd else null,
        .get_inlineStart = if (implemented.get_inlineStart) &get_inlineStart else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("LayoutEdges has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(LayoutEdgesImpl, "init") and @hasDecl(LayoutEdgesImpl, "initOwn")) @compileError("LayoutEdgesImpl defines both init and initOwn");
        if (comptime @hasDecl(LayoutEdgesImpl, "init")) return LayoutEdgesImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(LayoutEdgesImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try LayoutEdgesImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(LayoutEdgesImpl, "init")) return false;
        if (comptime @hasDecl(LayoutEdgesImpl, "construction_args")) {
            inline for (LayoutEdgesImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(LayoutEdgesImpl, "deinit") and @hasDecl(LayoutEdgesImpl, "deinitOwn")) @compileError("LayoutEdgesImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(LayoutEdgesImpl, "deinit")) return LayoutEdgesImpl.deinit(instance);
        if (comptime @hasDecl(LayoutEdgesImpl, "deinitOwn")) LayoutEdgesImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "LayoutEdges")) {
            if (comptime @hasDecl(impls.LayoutEdges, "installHooks")) impls.LayoutEdges.installHooks();
        }
    }

    pub fn get_inlineStart(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_inlineStart) @compileError("LayoutEdgesImpl declares no get_inlineStart: LayoutEdges.inlineStart is not implemented");
        return try LayoutEdgesImpl.get_inlineStart(instance);
    }

    pub fn get_inlineEnd(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_inlineEnd) @compileError("LayoutEdgesImpl declares no get_inlineEnd: LayoutEdges.inlineEnd is not implemented");
        return try LayoutEdgesImpl.get_inlineEnd(instance);
    }

    pub fn get_blockStart(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_blockStart) @compileError("LayoutEdgesImpl declares no get_blockStart: LayoutEdges.blockStart is not implemented");
        return try LayoutEdgesImpl.get_blockStart(instance);
    }

    pub fn get_blockEnd(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_blockEnd) @compileError("LayoutEdgesImpl declares no get_blockEnd: LayoutEdges.blockEnd is not implemented");
        return try LayoutEdgesImpl.get_blockEnd(instance);
    }

    pub fn get_inline(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_inline) @compileError("LayoutEdgesImpl declares no get_inline: LayoutEdges.inline is not implemented");
        return try LayoutEdgesImpl.get_inline(instance);
    }

    pub fn get_block(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_block) @compileError("LayoutEdgesImpl declares no get_block: LayoutEdges.block is not implemented");
        return try LayoutEdgesImpl.get_block(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_inlineStart = false, // LayoutEdgesImpl.get_inlineStart is a NotImplemented stub
        .get_inlineEnd = false, // LayoutEdgesImpl.get_inlineEnd is a NotImplemented stub
        .get_blockStart = false, // LayoutEdgesImpl.get_blockStart is a NotImplemented stub
        .get_blockEnd = false, // LayoutEdgesImpl.get_blockEnd is a NotImplemented stub
        .get_inline = false, // LayoutEdgesImpl.get_inline is a NotImplemented stub
        .get_block = false, // LayoutEdgesImpl.get_block is a NotImplemented stub
    };
};
