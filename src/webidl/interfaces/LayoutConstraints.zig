//! Generated from: css-layout-api.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const LayoutConstraintsImpl = @import("impls").LayoutConstraints;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const BlockFragmentationType = @import("enums").BlockFragmentationType;

pub const LayoutConstraints = struct {
    pub const Meta = struct {
        pub const name = "LayoutConstraints";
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
        pub const properties = webidl.exposure.attributes("LayoutConstraints", implemented, .{
            .{ "availableInlineSize", "get_availableInlineSize", null },
            .{ "availableBlockSize", "get_availableBlockSize", null },
            .{ "fixedInlineSize", "get_fixedInlineSize", null },
            .{ "fixedBlockSize", "get_fixedBlockSize", null },
            .{ "percentageInlineSize", "get_percentageInlineSize", null },
            .{ "percentageBlockSize", "get_percentageBlockSize", null },
            .{ "blockFragmentationOffset", "get_blockFragmentationOffset", null },
            .{ "blockFragmentationType", "get_blockFragmentationType", null },
            .{ "data", "get_data", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("LayoutConstraints", implemented, .{
            .{ "availableInlineSize", "get_availableInlineSize", null },
            .{ "availableBlockSize", "get_availableBlockSize", null },
            .{ "fixedInlineSize", "get_fixedInlineSize", null },
            .{ "fixedBlockSize", "get_fixedBlockSize", null },
            .{ "percentageInlineSize", "get_percentageInlineSize", null },
            .{ "percentageBlockSize", "get_percentageBlockSize", null },
            .{ "blockFragmentationOffset", "get_blockFragmentationOffset", null },
            .{ "blockFragmentationType", "get_blockFragmentationType", null },
            .{ "data", "get_data", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("LayoutConstraints", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*LayoutConstraintsImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_availableBlockSize = if (implemented.get_availableBlockSize) &get_availableBlockSize else null,
        .get_availableInlineSize = if (implemented.get_availableInlineSize) &get_availableInlineSize else null,
        .get_blockFragmentationOffset = if (implemented.get_blockFragmentationOffset) &get_blockFragmentationOffset else null,
        .get_blockFragmentationType = if (implemented.get_blockFragmentationType) &get_blockFragmentationType else null,
        .get_data = if (implemented.get_data) &get_data else null,
        .get_fixedBlockSize = if (implemented.get_fixedBlockSize) &get_fixedBlockSize else null,
        .get_fixedInlineSize = if (implemented.get_fixedInlineSize) &get_fixedInlineSize else null,
        .get_percentageBlockSize = if (implemented.get_percentageBlockSize) &get_percentageBlockSize else null,
        .get_percentageInlineSize = if (implemented.get_percentageInlineSize) &get_percentageInlineSize else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("LayoutConstraints has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(LayoutConstraintsImpl, "init") and @hasDecl(LayoutConstraintsImpl, "initOwn")) @compileError("LayoutConstraintsImpl defines both init and initOwn");
        if (comptime @hasDecl(LayoutConstraintsImpl, "init")) return LayoutConstraintsImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(LayoutConstraintsImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try LayoutConstraintsImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(LayoutConstraintsImpl, "init")) return false;
        if (comptime @hasDecl(LayoutConstraintsImpl, "construction_args")) {
            inline for (LayoutConstraintsImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(LayoutConstraintsImpl, "deinit") and @hasDecl(LayoutConstraintsImpl, "deinitOwn")) @compileError("LayoutConstraintsImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(LayoutConstraintsImpl, "deinit")) return LayoutConstraintsImpl.deinit(instance);
        if (comptime @hasDecl(LayoutConstraintsImpl, "deinitOwn")) LayoutConstraintsImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "LayoutConstraints")) {
            if (comptime @hasDecl(impls.LayoutConstraints, "installHooks")) impls.LayoutConstraints.installHooks();
        }
    }

    pub fn get_availableInlineSize(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_availableInlineSize) @compileError("LayoutConstraintsImpl declares no get_availableInlineSize: LayoutConstraints.availableInlineSize is not implemented");
        return try LayoutConstraintsImpl.get_availableInlineSize(instance);
    }

    pub fn get_availableBlockSize(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_availableBlockSize) @compileError("LayoutConstraintsImpl declares no get_availableBlockSize: LayoutConstraints.availableBlockSize is not implemented");
        return try LayoutConstraintsImpl.get_availableBlockSize(instance);
    }

    pub fn get_fixedInlineSize(instance: *runtime.Instance) anyerror!?f64 {
        if (comptime !implemented.get_fixedInlineSize) @compileError("LayoutConstraintsImpl declares no get_fixedInlineSize: LayoutConstraints.fixedInlineSize is not implemented");
        return try LayoutConstraintsImpl.get_fixedInlineSize(instance);
    }

    pub fn get_fixedBlockSize(instance: *runtime.Instance) anyerror!?f64 {
        if (comptime !implemented.get_fixedBlockSize) @compileError("LayoutConstraintsImpl declares no get_fixedBlockSize: LayoutConstraints.fixedBlockSize is not implemented");
        return try LayoutConstraintsImpl.get_fixedBlockSize(instance);
    }

    pub fn get_percentageInlineSize(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_percentageInlineSize) @compileError("LayoutConstraintsImpl declares no get_percentageInlineSize: LayoutConstraints.percentageInlineSize is not implemented");
        return try LayoutConstraintsImpl.get_percentageInlineSize(instance);
    }

    pub fn get_percentageBlockSize(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_percentageBlockSize) @compileError("LayoutConstraintsImpl declares no get_percentageBlockSize: LayoutConstraints.percentageBlockSize is not implemented");
        return try LayoutConstraintsImpl.get_percentageBlockSize(instance);
    }

    pub fn get_blockFragmentationOffset(instance: *runtime.Instance) anyerror!?f64 {
        if (comptime !implemented.get_blockFragmentationOffset) @compileError("LayoutConstraintsImpl declares no get_blockFragmentationOffset: LayoutConstraints.blockFragmentationOffset is not implemented");
        return try LayoutConstraintsImpl.get_blockFragmentationOffset(instance);
    }

    pub fn get_blockFragmentationType(instance: *runtime.Instance) anyerror!BlockFragmentationType {
        if (comptime !implemented.get_blockFragmentationType) @compileError("LayoutConstraintsImpl declares no get_blockFragmentationType: LayoutConstraints.blockFragmentationType is not implemented");
        return try LayoutConstraintsImpl.get_blockFragmentationType(instance);
    }

    pub fn get_data(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_data) @compileError("LayoutConstraintsImpl declares no get_data: LayoutConstraints.data is not implemented");
        return try LayoutConstraintsImpl.get_data(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_availableInlineSize = false, // LayoutConstraintsImpl.get_availableInlineSize is a NotImplemented stub
        .get_availableBlockSize = false, // LayoutConstraintsImpl.get_availableBlockSize is a NotImplemented stub
        .get_fixedInlineSize = @hasDecl(LayoutConstraintsImpl, "get_fixedInlineSize"),
        .get_fixedBlockSize = @hasDecl(LayoutConstraintsImpl, "get_fixedBlockSize"),
        .get_percentageInlineSize = false, // LayoutConstraintsImpl.get_percentageInlineSize is a NotImplemented stub
        .get_percentageBlockSize = false, // LayoutConstraintsImpl.get_percentageBlockSize is a NotImplemented stub
        .get_blockFragmentationOffset = @hasDecl(LayoutConstraintsImpl, "get_blockFragmentationOffset"),
        .get_blockFragmentationType = false, // LayoutConstraintsImpl.get_blockFragmentationType is a NotImplemented stub
        .get_data = false, // LayoutConstraintsImpl.get_data is a NotImplemented stub
    };
};
