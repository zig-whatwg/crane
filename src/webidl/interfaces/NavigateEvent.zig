//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const NavigateEventImpl = @import("impls").NavigateEvent;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Event = @import("interfaces").Event;
const NavigationType = @import("enums").NavigationType;
const NavigationDestination = @import("interfaces").NavigationDestination;
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const Element = @import("interfaces").Element;
const AbortSignal = @import("interfaces").AbortSignal;
const NavigateEventInit = @import("dictionaries").NavigateEventInit;
const NavigationInterceptOptions = @import("dictionaries").NavigationInterceptOptions;
const EventTarget = @import("interfaces").EventTarget;
const EventInit = @import("dictionaries").EventInit;
const FormData = @import("interfaces").FormData;
const DOMString = @import("typedefs").DOMString;

pub const NavigateEvent = struct {
    pub const Meta = struct {
        pub const name = "NavigateEvent";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = Event.State;
        pub const ParentInterface = Event;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("NavigateEvent", implemented, .{
            .{ "navigationType", "get_navigationType", null },
            .{ "destination", "get_destination", null },
            .{ "canIntercept", "get_canIntercept", null },
            .{ "userInitiated", "get_userInitiated", null },
            .{ "hashChange", "get_hashChange", null },
            .{ "signal", "get_signal", null },
            .{ "formData", "get_formData", null },
            .{ "downloadRequest", "get_downloadRequest", null },
            .{ "info", "get_info", null },
            .{ "hasUAVisualTransition", "get_hasUAVisualTransition", null },
            .{ "sourceElement", "get_sourceElement", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "intercept", "call_intercept", 0 },
            .{ "scroll", "call_scroll", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "intercept",
            "scroll",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "composedPath",
            "stopPropagation",
            "stopImmediatePropagation",
            "preventDefault",
            "initEvent",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("NavigateEvent", implemented, .{
            .{ "navigationType", "get_navigationType", null },
            .{ "destination", "get_destination", null },
            .{ "canIntercept", "get_canIntercept", null },
            .{ "userInitiated", "get_userInitiated", null },
            .{ "hashChange", "get_hashChange", null },
            .{ "signal", "get_signal", null },
            .{ "formData", "get_formData", null },
            .{ "downloadRequest", "get_downloadRequest", null },
            .{ "info", "get_info", null },
            .{ "hasUAVisualTransition", "get_hasUAVisualTransition", null },
            .{ "sourceElement", "get_sourceElement", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("NavigateEvent", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            navigationType: enums.NavigationType = undefined,
            destination: *runtime.Instance = undefined,
            canIntercept: bool = undefined,
            userInitiated: bool = undefined,
            hashChange: bool = undefined,
            signal: *runtime.Instance = undefined,
            formData: ?*runtime.Instance = null,
            downloadRequest: ?runtime.DOMString = null,
            info: runtime.JSValue = undefined,
            hasUAVisualTransition: bool = undefined,
            sourceElement: ?*runtime.Instance = null,
            _internal: ?*NavigateEventImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_canIntercept = if (implemented.get_canIntercept) &get_canIntercept else null,
        .get_destination = if (implemented.get_destination) &get_destination else null,
        .get_downloadRequest = if (implemented.get_downloadRequest) &get_downloadRequest else null,
        .get_formData = if (implemented.get_formData) &get_formData else null,
        .get_hasUAVisualTransition = if (implemented.get_hasUAVisualTransition) &get_hasUAVisualTransition else null,
        .get_hashChange = if (implemented.get_hashChange) &get_hashChange else null,
        .get_info = if (implemented.get_info) &get_info else null,
        .get_navigationType = if (implemented.get_navigationType) &get_navigationType else null,
        .get_signal = if (implemented.get_signal) &get_signal else null,
        .get_sourceElement = if (implemented.get_sourceElement) &get_sourceElement else null,
        .get_userInitiated = if (implemented.get_userInitiated) &get_userInitiated else null,

        .call_intercept = if (implemented.call_intercept) &call_intercept else null,
        .call_scroll = if (implemented.call_scroll) &call_scroll else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("NavigateEvent has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(NavigateEventImpl, "init") and @hasDecl(NavigateEventImpl, "initOwn")) @compileError("NavigateEventImpl defines both init and initOwn");
        if (comptime @hasDecl(NavigateEventImpl, "init")) return NavigateEventImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(NavigateEventImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try NavigateEventImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(NavigateEventImpl, "init")) return false;
        if (comptime @hasDecl(NavigateEventImpl, "construction_args")) {
            inline for (NavigateEventImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(NavigateEventImpl, "deinit") and @hasDecl(NavigateEventImpl, "deinitOwn")) @compileError("NavigateEventImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(NavigateEventImpl, "deinit")) return NavigateEventImpl.deinit(instance);
        if (comptime @hasDecl(NavigateEventImpl, "deinitOwn")) NavigateEventImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "NavigateEvent")) {
            if (comptime @hasDecl(impls.NavigateEvent, "installHooks")) impls.NavigateEvent.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 2;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, @"type": runtime.DOMString, eventInitDict: NavigateEventInit) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("NavigateEventImpl declares no call_constructor: NavigateEvent's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(NavigateEventImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try NavigateEventImpl.call_constructor(instance, @"type", eventInitDict);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try NavigateEventImpl.call_constructor(ctx, @"type", eventInitDict);
        }
    }

    pub fn get_navigationType(instance: *runtime.Instance) anyerror!NavigationType {
        if (comptime !implemented.get_navigationType) @compileError("NavigateEventImpl declares no get_navigationType: NavigateEvent.navigationType is not implemented");
        return try NavigateEventImpl.get_navigationType(instance);
    }

    pub fn get_destination(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_destination) @compileError("NavigateEventImpl declares no get_destination: NavigateEvent.destination is not implemented");
        return try NavigateEventImpl.get_destination(instance);
    }

    pub fn get_canIntercept(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_canIntercept) @compileError("NavigateEventImpl declares no get_canIntercept: NavigateEvent.canIntercept is not implemented");
        return try NavigateEventImpl.get_canIntercept(instance);
    }

    pub fn get_userInitiated(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_userInitiated) @compileError("NavigateEventImpl declares no get_userInitiated: NavigateEvent.userInitiated is not implemented");
        return try NavigateEventImpl.get_userInitiated(instance);
    }

    pub fn get_hashChange(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_hashChange) @compileError("NavigateEventImpl declares no get_hashChange: NavigateEvent.hashChange is not implemented");
        return try NavigateEventImpl.get_hashChange(instance);
    }

    pub fn get_signal(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_signal) @compileError("NavigateEventImpl declares no get_signal: NavigateEvent.signal is not implemented");
        return try NavigateEventImpl.get_signal(instance);
    }

    pub fn get_formData(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_formData) @compileError("NavigateEventImpl declares no get_formData: NavigateEvent.formData is not implemented");
        return try NavigateEventImpl.get_formData(instance);
    }

    pub fn get_downloadRequest(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_downloadRequest) @compileError("NavigateEventImpl declares no get_downloadRequest: NavigateEvent.downloadRequest is not implemented");
        return try NavigateEventImpl.get_downloadRequest(instance);
    }

    pub fn get_info(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_info) @compileError("NavigateEventImpl declares no get_info: NavigateEvent.info is not implemented");
        return try NavigateEventImpl.get_info(instance);
    }

    pub fn get_hasUAVisualTransition(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_hasUAVisualTransition) @compileError("NavigateEventImpl declares no get_hasUAVisualTransition: NavigateEvent.hasUAVisualTransition is not implemented");
        return try NavigateEventImpl.get_hasUAVisualTransition(instance);
    }

    pub fn get_sourceElement(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_sourceElement) @compileError("NavigateEventImpl declares no get_sourceElement: NavigateEvent.sourceElement is not implemented");
        return try NavigateEventImpl.get_sourceElement(instance);
    }

    pub fn call_scroll(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_scroll) @compileError("NavigateEventImpl declares no call_scroll: NavigateEvent.scroll is not implemented");
        return try NavigateEventImpl.call_scroll(instance);
    }

    pub fn call_intercept(instance: *runtime.Instance, options: webidl.Opt(NavigationInterceptOptions)) anyerror!void {
        if (comptime !implemented.call_intercept) @compileError("NavigateEventImpl declares no call_intercept: NavigateEvent.intercept is not implemented");

        return try NavigateEventImpl.call_intercept(instance, options);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_navigationType = @hasDecl(NavigateEventImpl, "get_navigationType"),
        .get_destination = @hasDecl(NavigateEventImpl, "get_destination"),
        .get_canIntercept = @hasDecl(NavigateEventImpl, "get_canIntercept"),
        .get_userInitiated = @hasDecl(NavigateEventImpl, "get_userInitiated"),
        .get_hashChange = @hasDecl(NavigateEventImpl, "get_hashChange"),
        .get_signal = @hasDecl(NavigateEventImpl, "get_signal"),
        .get_formData = @hasDecl(NavigateEventImpl, "get_formData"),
        .get_downloadRequest = @hasDecl(NavigateEventImpl, "get_downloadRequest"),
        .get_info = @hasDecl(NavigateEventImpl, "get_info"),
        .get_hasUAVisualTransition = @hasDecl(NavigateEventImpl, "get_hasUAVisualTransition"),
        .get_sourceElement = @hasDecl(NavigateEventImpl, "get_sourceElement"),
        .call_scroll = @hasDecl(NavigateEventImpl, "call_scroll"),
        .call_intercept = @hasDecl(NavigateEventImpl, "call_intercept"),
        .call_constructor = @hasDecl(NavigateEventImpl, "call_constructor"),
    };
};
