//! Generated from: layout-instability.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const LayoutShiftAttributionImpl = @import("impls").LayoutShiftAttribution;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Node = @import("interfaces").Node;
const DOMRectReadOnly = @import("interfaces").DOMRectReadOnly;

pub const LayoutShiftAttribution = struct {
    pub const Meta = struct {
        pub const name = "LayoutShiftAttribution";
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
        pub const properties = webidl.exposure.attributes("LayoutShiftAttribution", implemented, .{
            .{ "node", "get_node", null },
            .{ "previousRect", "get_previousRect", null },
            .{ "currentRect", "get_currentRect", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "toJSON", "call_toJSON", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "toJSON",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("LayoutShiftAttribution", implemented, .{
            .{ "node", "get_node", null },
            .{ "previousRect", "get_previousRect", null },
            .{ "currentRect", "get_currentRect", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("LayoutShiftAttribution", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*LayoutShiftAttributionImpl.InternalState = null,
        },
    );

    /// WebIDL 3.7.7.1.1, the default toJSON steps: the attributes they read, in order -
    /// identifier, the interface whose getter runs, its getter. The binding runs them.
    pub const default_to_json = webidl.exposure.rows(.{
        .{ @import("interfaces").LayoutShiftAttribution.implemented.get_previousRect, .{ "previousRect", @import("interfaces").LayoutShiftAttribution, "get_previousRect" } },
        .{ @import("interfaces").LayoutShiftAttribution.implemented.get_currentRect, .{ "currentRect", @import("interfaces").LayoutShiftAttribution, "get_currentRect" } },
    });

    const delegates = .{
        .get_currentRect = if (implemented.get_currentRect) &get_currentRect else null,
        .get_node = if (implemented.get_node) &get_node else null,
        .get_previousRect = if (implemented.get_previousRect) &get_previousRect else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("LayoutShiftAttribution has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(LayoutShiftAttributionImpl, "init") and @hasDecl(LayoutShiftAttributionImpl, "initOwn")) @compileError("LayoutShiftAttributionImpl defines both init and initOwn");
        if (comptime @hasDecl(LayoutShiftAttributionImpl, "init")) return LayoutShiftAttributionImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(LayoutShiftAttributionImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try LayoutShiftAttributionImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(LayoutShiftAttributionImpl, "init")) return false;
        if (comptime @hasDecl(LayoutShiftAttributionImpl, "construction_args")) {
            inline for (LayoutShiftAttributionImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(LayoutShiftAttributionImpl, "deinit") and @hasDecl(LayoutShiftAttributionImpl, "deinitOwn")) @compileError("LayoutShiftAttributionImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(LayoutShiftAttributionImpl, "deinit")) return LayoutShiftAttributionImpl.deinit(instance);
        if (comptime @hasDecl(LayoutShiftAttributionImpl, "deinitOwn")) LayoutShiftAttributionImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "LayoutShiftAttribution")) {
            if (comptime @hasDecl(impls.LayoutShiftAttribution, "installHooks")) impls.LayoutShiftAttribution.installHooks();
        }
    }

    pub fn get_node(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_node) @compileError("LayoutShiftAttributionImpl declares no get_node: LayoutShiftAttribution.node is not implemented");
        return try LayoutShiftAttributionImpl.get_node(instance);
    }

    pub fn get_previousRect(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_previousRect) @compileError("LayoutShiftAttributionImpl declares no get_previousRect: LayoutShiftAttribution.previousRect is not implemented");
        return try LayoutShiftAttributionImpl.get_previousRect(instance);
    }

    pub fn get_currentRect(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_currentRect) @compileError("LayoutShiftAttributionImpl declares no get_currentRect: LayoutShiftAttribution.currentRect is not implemented");
        return try LayoutShiftAttributionImpl.get_currentRect(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_node = @hasDecl(LayoutShiftAttributionImpl, "get_node"),
        .get_previousRect = false, // LayoutShiftAttributionImpl.get_previousRect is a NotImplemented stub
        .get_currentRect = false, // LayoutShiftAttributionImpl.get_currentRect is a NotImplemented stub
        .call_toJSON = true,
    };
};
