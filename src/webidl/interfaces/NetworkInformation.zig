//! Generated from: netinfo.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const NetworkInformationImpl = @import("impls").NetworkInformation;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const NetworkInformationSaveData = @import("mixins").NetworkInformationSaveData;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const Millisecond = @import("typedefs").Millisecond;
const Megabit = @import("typedefs").Megabit;
const ConnectionType = @import("enums").ConnectionType;
const EffectiveConnectionType = @import("enums").EffectiveConnectionType;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const EventHandler = @import("typedefs").EventHandler;
const DOMString = @import("typedefs").DOMString;

pub const NetworkInformation = struct {
    pub const Meta = struct {
        pub const name = "NetworkInformation";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{
            NetworkInformationSaveData,
        };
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
        pub const properties = webidl.exposure.attributes("NetworkInformation", implemented, .{
            .{ "type", "get_type", null },
            .{ "effectiveType", "get_effectiveType", null },
            .{ "downlinkMax", "get_downlinkMax", null },
            .{ "downlink", "get_downlink", null },
            .{ "rtt", "get_rtt", null },
            .{ "onchange", "get_onchange", "set_onchange" },
            .{ "saveData", "get_saveData", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "saveData",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("NetworkInformation", implemented, .{
            .{ "type", "get_type", null },
            .{ "effectiveType", "get_effectiveType", null },
            .{ "downlinkMax", "get_downlinkMax", null },
            .{ "downlink", "get_downlink", null },
            .{ "rtt", "get_rtt", null },
            .{ "onchange", "get_onchange", "set_onchange" },
            .{ "saveData", "get_saveData", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("NetworkInformation", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_saveData: ?bool = null,
            _internal: ?*NetworkInformationImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_downlink = if (implemented.get_downlink) &get_downlink else null,
        .get_downlinkMax = if (implemented.get_downlinkMax) &get_downlinkMax else null,
        .get_effectiveType = if (implemented.get_effectiveType) &get_effectiveType else null,
        .get_onchange = if (implemented.get_onchange) &get_onchange else null,
        .get_rtt = if (implemented.get_rtt) &get_rtt else null,
        .get_saveData = if (implemented.get_saveData) &get_saveData else null,
        .get_type = if (implemented.get_type) &get_type else null,

        .set_onchange = if (implemented.set_onchange) &set_onchange else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("NetworkInformation has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(NetworkInformationImpl, "init") and @hasDecl(NetworkInformationImpl, "initOwn")) @compileError("NetworkInformationImpl defines both init and initOwn");
        if (comptime @hasDecl(NetworkInformationImpl, "init")) return NetworkInformationImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(NetworkInformationImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try NetworkInformationImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(NetworkInformationImpl, "init")) return false;
        if (comptime @hasDecl(NetworkInformationImpl, "construction_args")) {
            inline for (NetworkInformationImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(NetworkInformationImpl, "deinit") and @hasDecl(NetworkInformationImpl, "deinitOwn")) @compileError("NetworkInformationImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(NetworkInformationImpl, "deinit")) return NetworkInformationImpl.deinit(instance);
        if (comptime @hasDecl(NetworkInformationImpl, "deinitOwn")) NetworkInformationImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "NetworkInformation")) {
            if (comptime @hasDecl(impls.NetworkInformation, "installHooks")) impls.NetworkInformation.installHooks();
        }
    }

    pub fn get_type(instance: *runtime.Instance) anyerror!ConnectionType {
        if (comptime !implemented.get_type) @compileError("NetworkInformationImpl declares no get_type: NetworkInformation.type is not implemented");
        return try NetworkInformationImpl.get_type(instance);
    }

    pub fn get_effectiveType(instance: *runtime.Instance) anyerror!EffectiveConnectionType {
        if (comptime !implemented.get_effectiveType) @compileError("NetworkInformationImpl declares no get_effectiveType: NetworkInformation.effectiveType is not implemented");
        return try NetworkInformationImpl.get_effectiveType(instance);
    }

    pub fn get_downlinkMax(instance: *runtime.Instance) anyerror!Megabit {
        if (comptime !implemented.get_downlinkMax) @compileError("NetworkInformationImpl declares no get_downlinkMax: NetworkInformation.downlinkMax is not implemented");
        return try NetworkInformationImpl.get_downlinkMax(instance);
    }

    pub fn get_downlink(instance: *runtime.Instance) anyerror!Megabit {
        if (comptime !implemented.get_downlink) @compileError("NetworkInformationImpl declares no get_downlink: NetworkInformation.downlink is not implemented");
        return try NetworkInformationImpl.get_downlink(instance);
    }

    pub fn get_rtt(instance: *runtime.Instance) anyerror!Millisecond {
        if (comptime !implemented.get_rtt) @compileError("NetworkInformationImpl declares no get_rtt: NetworkInformation.rtt is not implemented");
        return try NetworkInformationImpl.get_rtt(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onchange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(NetworkInformationImpl, "get_onchange")) @compileError("NetworkInformationImpl.get_onchange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onchange");
    }

    pub fn set_onchange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(NetworkInformationImpl, "set_onchange")) @compileError("NetworkInformationImpl.set_onchange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onchange", value);
    }

    /// Extended attributes: [SameObject]
    pub fn get_saveData(instance: *runtime.Instance) anyerror!bool {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_saveData) |cached| {
            return cached;
        }
        const value = try mixins.NetworkInformationSaveData.get_saveData(instance);
        state.own.cached_saveData = value;
        return value;
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{"set_onchange"};

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_type = false, // NetworkInformationImpl.get_type is a NotImplemented stub
        .get_effectiveType = false, // NetworkInformationImpl.get_effectiveType is a NotImplemented stub
        .get_downlinkMax = false, // NetworkInformationImpl.get_downlinkMax is a NotImplemented stub
        .get_downlink = false, // NetworkInformationImpl.get_downlink is a NotImplemented stub
        .get_rtt = false, // NetworkInformationImpl.get_rtt is a NotImplemented stub
        .get_onchange = true,
        .set_onchange = true,
        .get_saveData = mixins.NetworkInformationSaveData.implemented.get_saveData,
    };
};
