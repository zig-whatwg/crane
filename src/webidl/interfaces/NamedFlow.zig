//! Generated from: css-regions.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const NamedFlowImpl = @import("impls").NamedFlow;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const Event = @import("interfaces").Event;
const Element = @import("interfaces").Element;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const CSSOMString = @import("typedefs").CSSOMString;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const Node = @import("interfaces").Node;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const DOMString = @import("typedefs").DOMString;
const Observable = @import("interfaces").Observable;

pub const NamedFlow = struct {
    pub const Meta = struct {
        pub const name = "NamedFlow";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Globals with no interface object for this interface (golden rule 2:
        /// src/webidl/codegen/interface_object_removals.zig); "*" is every global.
        pub const no_interface_object_in = .{"*"};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("NamedFlow", implemented, .{
            .{ "name", "get_name", null },
            .{ "overset", "get_overset", null },
            .{ "firstEmptyRegionIndex", "get_firstEmptyRegionIndex", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getRegions", "call_getRegions", 0 },
            .{ "getContent", "call_getContent", 0 },
            .{ "getRegionsByContent", "call_getRegionsByContent", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getRegions",
            "getContent",
            "getRegionsByContent",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("NamedFlow", implemented, .{
            .{ "name", "get_name", null },
            .{ "overset", "get_overset", null },
            .{ "firstEmptyRegionIndex", "get_firstEmptyRegionIndex", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("NamedFlow", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*NamedFlowImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_firstEmptyRegionIndex = if (implemented.get_firstEmptyRegionIndex) &get_firstEmptyRegionIndex else null,
        .get_name = if (implemented.get_name) &get_name else null,
        .get_overset = if (implemented.get_overset) &get_overset else null,

        .call_getContent = if (implemented.call_getContent) &call_getContent else null,
        .call_getRegions = if (implemented.call_getRegions) &call_getRegions else null,
        .call_getRegionsByContent = if (implemented.call_getRegionsByContent) &call_getRegionsByContent else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("NamedFlow has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(NamedFlowImpl, "init") and @hasDecl(NamedFlowImpl, "initOwn")) @compileError("NamedFlowImpl defines both init and initOwn");
        if (comptime @hasDecl(NamedFlowImpl, "init")) return NamedFlowImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(NamedFlowImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try NamedFlowImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(NamedFlowImpl, "init")) return false;
        if (comptime @hasDecl(NamedFlowImpl, "construction_args")) {
            inline for (NamedFlowImpl.construction_args) |arg| {
                if (comptime std.mem.eql(u8, arg, name)) return true;
            }
        }
        return Meta.ParentInterface.takesConstructionArg(name);
    }

    /// The vtable's destructor: the destruction chain.
    pub fn deinit(instance: *runtime.Instance) void {
        deinitChain(instance);
    }

    /// The destruction chain: the impl's own part (`deinitOwn`), then the
    /// parent interface's - construction in reverse. An impl that still
    /// defines `deinit` chains by hand.
    pub inline fn deinitChain(instance: *runtime.Instance) void {
        if (comptime @hasDecl(NamedFlowImpl, "deinit") and @hasDecl(NamedFlowImpl, "deinitOwn")) @compileError("NamedFlowImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(NamedFlowImpl, "deinit")) return NamedFlowImpl.deinit(instance);
        if (comptime @hasDecl(NamedFlowImpl, "deinitOwn")) NamedFlowImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "NamedFlow")) {
            if (comptime @hasDecl(impls.NamedFlow, "installHooks")) impls.NamedFlow.installHooks();
        }
    }

    pub fn get_name(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_name) @compileError("NamedFlowImpl declares no get_name: NamedFlow.name is not implemented");
        return try NamedFlowImpl.get_name(instance);
    }

    pub fn get_overset(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_overset) @compileError("NamedFlowImpl declares no get_overset: NamedFlow.overset is not implemented");
        return try NamedFlowImpl.get_overset(instance);
    }

    pub fn get_firstEmptyRegionIndex(instance: *runtime.Instance) anyerror!i16 {
        if (comptime !implemented.get_firstEmptyRegionIndex) @compileError("NamedFlowImpl declares no get_firstEmptyRegionIndex: NamedFlow.firstEmptyRegionIndex is not implemented");
        return try NamedFlowImpl.get_firstEmptyRegionIndex(instance);
    }

    pub fn call_getRegions(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getRegions) @compileError("NamedFlowImpl declares no call_getRegions: NamedFlow.getRegions is not implemented");
        return try NamedFlowImpl.call_getRegions(instance);
    }

    pub fn call_getRegionsByContent(instance: *runtime.Instance, node: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getRegionsByContent) @compileError("NamedFlowImpl declares no call_getRegionsByContent: NamedFlow.getRegionsByContent is not implemented");

        return try NamedFlowImpl.call_getRegionsByContent(instance, node);
    }

    pub fn call_getContent(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getContent) @compileError("NamedFlowImpl declares no call_getContent: NamedFlow.getContent is not implemented");
        return try NamedFlowImpl.call_getContent(instance);
    }

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_getRegionsByContent", 0, "Node" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_name = false, // NamedFlowImpl.get_name is a NotImplemented stub
        .get_overset = false, // NamedFlowImpl.get_overset is a NotImplemented stub
        .get_firstEmptyRegionIndex = false, // NamedFlowImpl.get_firstEmptyRegionIndex is a NotImplemented stub
        .call_getRegions = false, // NamedFlowImpl.call_getRegions is a NotImplemented stub
        .call_getRegionsByContent = false, // NamedFlowImpl.call_getRegionsByContent is a NotImplemented stub
        .call_getContent = false, // NamedFlowImpl.call_getContent is a NotImplemented stub
    };
};
