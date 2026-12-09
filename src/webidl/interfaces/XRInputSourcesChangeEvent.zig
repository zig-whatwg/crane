//! Generated from: webxr.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const XRInputSourcesChangeEventImpl = @import("impls").XRInputSourcesChangeEvent;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Event = @import("interfaces").Event;
const XRInputSource = @import("interfaces").XRInputSource;
const EventTarget = @import("interfaces").EventTarget;
const XRInputSourcesChangeEventInit = @import("dictionaries").XRInputSourcesChangeEventInit;
const XRSession = @import("interfaces").XRSession;
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const EventInit = @import("dictionaries").EventInit;
const DOMString = @import("typedefs").DOMString;

pub const XRInputSourcesChangeEvent = struct {
    pub const Meta = struct {
        pub const name = "XRInputSourcesChangeEvent";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = Event.State;
        pub const ParentInterface = Event;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "SecureContext" },
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("XRInputSourcesChangeEvent", implemented, .{
            .{ "session", "get_session", null },
            .{ "added", "get_added", null },
            .{ "removed", "get_removed", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "session",
        };

        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and
        /// the binding gives each isolated world a frozen array of its own.
        pub const frozen_array_attributes = .{
            "added",
            "removed",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "composedPath",
            "stopPropagation",
            "stopImmediatePropagation",
            "preventDefault",
            "initEvent",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("XRInputSourcesChangeEvent", implemented, .{
            .{ "session", "get_session", null },
            .{ "added", "get_added", null },
            .{ "removed", "get_removed", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("XRInputSourcesChangeEvent", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_session: ?*runtime.Instance = null,
            cached_added: ?runtime.JSValue = null,
            cached_removed: ?runtime.JSValue = null,
            _internal: ?*XRInputSourcesChangeEventImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_added = if (implemented.get_added) &get_added else null,
        .get_removed = if (implemented.get_removed) &get_removed else null,
        .get_session = if (implemented.get_session) &get_session else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("XRInputSourcesChangeEvent has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(XRInputSourcesChangeEventImpl, "init") and @hasDecl(XRInputSourcesChangeEventImpl, "initOwn")) @compileError("XRInputSourcesChangeEventImpl defines both init and initOwn");
        if (comptime @hasDecl(XRInputSourcesChangeEventImpl, "init")) return XRInputSourcesChangeEventImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(XRInputSourcesChangeEventImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try XRInputSourcesChangeEventImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(XRInputSourcesChangeEventImpl, "init")) return false;
        if (comptime @hasDecl(XRInputSourcesChangeEventImpl, "construction_args")) {
            inline for (XRInputSourcesChangeEventImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(XRInputSourcesChangeEventImpl, "deinit") and @hasDecl(XRInputSourcesChangeEventImpl, "deinitOwn")) @compileError("XRInputSourcesChangeEventImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(XRInputSourcesChangeEventImpl, "deinit")) return XRInputSourcesChangeEventImpl.deinit(instance);
        if (comptime @hasDecl(XRInputSourcesChangeEventImpl, "deinitOwn")) XRInputSourcesChangeEventImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "XRInputSourcesChangeEvent")) {
            if (comptime @hasDecl(impls.XRInputSourcesChangeEvent, "installHooks")) impls.XRInputSourcesChangeEvent.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 2;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, @"type": runtime.DOMString, eventInitDict: XRInputSourcesChangeEventInit) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("XRInputSourcesChangeEventImpl declares no call_constructor: XRInputSourcesChangeEvent's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(XRInputSourcesChangeEventImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try XRInputSourcesChangeEventImpl.call_constructor(instance, @"type", eventInitDict);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try XRInputSourcesChangeEventImpl.call_constructor(ctx, @"type", eventInitDict);
        }
    }

    /// Extended attributes: [SameObject]
    pub fn get_session(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_session) @compileError("XRInputSourcesChangeEventImpl declares no get_session: XRInputSourcesChangeEvent.session is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_session) |cached| {
            return cached;
        }
        const value = try XRInputSourcesChangeEventImpl.get_session(instance);
        try @import("dom").same_object_cache.made(instance, value, "session", .impl_keeps);
        state.own.cached_session = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_added(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_added) @compileError("XRInputSourcesChangeEventImpl declares no get_added: XRInputSourcesChangeEvent.added is not implemented");
        return try XRInputSourcesChangeEventImpl.get_added(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_removed(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_removed) @compileError("XRInputSourcesChangeEventImpl declares no get_removed: XRInputSourcesChangeEvent.removed is not implemented");
        return try XRInputSourcesChangeEventImpl.get_removed(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_session = false, // XRInputSourcesChangeEventImpl.get_session is a NotImplemented stub
        .get_added = false, // XRInputSourcesChangeEventImpl.get_added is a NotImplemented stub
        .get_removed = false, // XRInputSourcesChangeEventImpl.get_removed is a NotImplemented stub
        .call_constructor = @hasDecl(XRInputSourcesChangeEventImpl, "call_constructor"),
    };
};
