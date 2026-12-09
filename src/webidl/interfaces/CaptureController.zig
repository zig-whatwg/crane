//! Generated from: screen-capture.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CaptureControllerImpl = @import("impls").CaptureController;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const DOMString = @import("typedefs").DOMString;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const Event = @import("interfaces").Event;
const CaptureStartFocusBehavior = @import("enums").CaptureStartFocusBehavior;
const HTMLElement = @import("interfaces").HTMLElement;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const EventHandler = @import("typedefs").EventHandler;
const Observable = @import("interfaces").Observable;

pub const CaptureController = struct {
    pub const Meta = struct {
        pub const name = "CaptureController";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("CaptureController", implemented, .{
            .{ "oncapturedmousechange", "get_oncapturedmousechange", "set_oncapturedmousechange" },
            .{ "zoomLevel", "get_zoomLevel", null },
            .{ "onzoomlevelchange", "get_onzoomlevelchange", "set_onzoomlevelchange" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "setFocusBehavior", "call_setFocusBehavior", 1 },
            .{ "getSupportedZoomLevels", "call_getSupportedZoomLevels", 0 },
            .{ "increaseZoomLevel", "call_increaseZoomLevel", 0 },
            .{ "decreaseZoomLevel", "call_decreaseZoomLevel", 0 },
            .{ "resetZoomLevel", "call_resetZoomLevel", 0 },
            .{ "forwardWheel", "call_forwardWheel", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "setFocusBehavior",
            "getSupportedZoomLevels",
            "increaseZoomLevel",
            "decreaseZoomLevel",
            "resetZoomLevel",
            "forwardWheel",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CaptureController", implemented, .{
            .{ "oncapturedmousechange", "get_oncapturedmousechange", "set_oncapturedmousechange" },
            .{ "zoomLevel", "get_zoomLevel", null },
            .{ "onzoomlevelchange", "get_onzoomlevelchange", "set_onzoomlevelchange" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CaptureController", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CaptureControllerImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_oncapturedmousechange = if (implemented.get_oncapturedmousechange) &get_oncapturedmousechange else null,
        .get_onzoomlevelchange = if (implemented.get_onzoomlevelchange) &get_onzoomlevelchange else null,
        .get_zoomLevel = if (implemented.get_zoomLevel) &get_zoomLevel else null,

        .set_oncapturedmousechange = if (implemented.set_oncapturedmousechange) &set_oncapturedmousechange else null,
        .set_onzoomlevelchange = if (implemented.set_onzoomlevelchange) &set_onzoomlevelchange else null,

        .call_decreaseZoomLevel = if (implemented.call_decreaseZoomLevel) &call_decreaseZoomLevel else null,
        .call_forwardWheel = if (implemented.call_forwardWheel) &call_forwardWheel else null,
        .call_getSupportedZoomLevels = if (implemented.call_getSupportedZoomLevels) &call_getSupportedZoomLevels else null,
        .call_increaseZoomLevel = if (implemented.call_increaseZoomLevel) &call_increaseZoomLevel else null,
        .call_resetZoomLevel = if (implemented.call_resetZoomLevel) &call_resetZoomLevel else null,
        .call_setFocusBehavior = if (implemented.call_setFocusBehavior) &call_setFocusBehavior else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("CaptureController has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(CaptureControllerImpl, "init") and @hasDecl(CaptureControllerImpl, "initOwn")) @compileError("CaptureControllerImpl defines both init and initOwn");
        if (comptime @hasDecl(CaptureControllerImpl, "init")) return CaptureControllerImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(CaptureControllerImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try CaptureControllerImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(CaptureControllerImpl, "init")) return false;
        if (comptime @hasDecl(CaptureControllerImpl, "construction_args")) {
            inline for (CaptureControllerImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(CaptureControllerImpl, "deinit") and @hasDecl(CaptureControllerImpl, "deinitOwn")) @compileError("CaptureControllerImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(CaptureControllerImpl, "deinit")) return CaptureControllerImpl.deinit(instance);
        if (comptime @hasDecl(CaptureControllerImpl, "deinitOwn")) CaptureControllerImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CaptureController")) {
            if (comptime @hasDecl(impls.CaptureController, "installHooks")) impls.CaptureController.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("CaptureControllerImpl declares no call_constructor: CaptureController's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(CaptureControllerImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try CaptureControllerImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try CaptureControllerImpl.call_constructor(ctx);
        }
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_oncapturedmousechange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(CaptureControllerImpl, "get_oncapturedmousechange")) @compileError("CaptureControllerImpl.get_oncapturedmousechange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "oncapturedmousechange");
    }

    pub fn set_oncapturedmousechange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(CaptureControllerImpl, "set_oncapturedmousechange")) @compileError("CaptureControllerImpl.set_oncapturedmousechange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "oncapturedmousechange", value);
    }

    pub fn get_zoomLevel(instance: *runtime.Instance) anyerror!?i32 {
        if (comptime !implemented.get_zoomLevel) @compileError("CaptureControllerImpl declares no get_zoomLevel: CaptureController.zoomLevel is not implemented");
        return try CaptureControllerImpl.get_zoomLevel(instance);
    }

    pub fn get_onzoomlevelchange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(CaptureControllerImpl, "get_onzoomlevelchange")) @compileError("CaptureControllerImpl.get_onzoomlevelchange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onzoomlevelchange");
    }

    pub fn set_onzoomlevelchange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(CaptureControllerImpl, "set_onzoomlevelchange")) @compileError("CaptureControllerImpl.set_onzoomlevelchange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onzoomlevelchange", value);
    }

    pub fn call_forwardWheel(instance: *runtime.Instance, element: ?*runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_forwardWheel) @compileError("CaptureControllerImpl declares no call_forwardWheel: CaptureController.forwardWheel is not implemented");

        return try CaptureControllerImpl.call_forwardWheel(instance, element);
    }

    pub fn call_setFocusBehavior(instance: *runtime.Instance, focusBehavior: CaptureStartFocusBehavior) anyerror!void {
        if (comptime !implemented.call_setFocusBehavior) @compileError("CaptureControllerImpl declares no call_setFocusBehavior: CaptureController.setFocusBehavior is not implemented");

        return try CaptureControllerImpl.call_setFocusBehavior(instance, focusBehavior);
    }

    pub fn call_increaseZoomLevel(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_increaseZoomLevel) @compileError("CaptureControllerImpl declares no call_increaseZoomLevel: CaptureController.increaseZoomLevel is not implemented");
        return try CaptureControllerImpl.call_increaseZoomLevel(instance);
    }

    pub fn call_decreaseZoomLevel(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_decreaseZoomLevel) @compileError("CaptureControllerImpl declares no call_decreaseZoomLevel: CaptureController.decreaseZoomLevel is not implemented");
        return try CaptureControllerImpl.call_decreaseZoomLevel(instance);
    }

    pub fn call_resetZoomLevel(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_resetZoomLevel) @compileError("CaptureControllerImpl declares no call_resetZoomLevel: CaptureController.resetZoomLevel is not implemented");
        return try CaptureControllerImpl.call_resetZoomLevel(instance);
    }

    pub fn call_getSupportedZoomLevels(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getSupportedZoomLevels) @compileError("CaptureControllerImpl declares no call_getSupportedZoomLevels: CaptureController.getSupportedZoomLevels is not implemented");
        return try CaptureControllerImpl.call_getSupportedZoomLevels(instance);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_oncapturedmousechange", "set_onzoomlevelchange" };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_forwardWheel", 0, "HTMLElement" },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_forwardWheel",
        "call_increaseZoomLevel",
        "call_decreaseZoomLevel",
        "call_resetZoomLevel",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_oncapturedmousechange = true,
        .set_oncapturedmousechange = true,
        .get_zoomLevel = @hasDecl(CaptureControllerImpl, "get_zoomLevel"),
        .get_onzoomlevelchange = true,
        .set_onzoomlevelchange = true,
        .call_forwardWheel = false, // CaptureControllerImpl.call_forwardWheel is a NotImplemented stub
        .call_setFocusBehavior = false, // CaptureControllerImpl.call_setFocusBehavior is a NotImplemented stub
        .call_increaseZoomLevel = false, // CaptureControllerImpl.call_increaseZoomLevel is a NotImplemented stub
        .call_decreaseZoomLevel = false, // CaptureControllerImpl.call_decreaseZoomLevel is a NotImplemented stub
        .call_resetZoomLevel = false, // CaptureControllerImpl.call_resetZoomLevel is a NotImplemented stub
        .call_getSupportedZoomLevels = false, // CaptureControllerImpl.call_getSupportedZoomLevels is a NotImplemented stub
        .call_constructor = @hasDecl(CaptureControllerImpl, "call_constructor"),
    };
};
