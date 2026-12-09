//! Generated from: dom.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const EventImpl = @import("impls").Event;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const EventInit = @import("dictionaries").EventInit;
const EventTarget = @import("interfaces").EventTarget;
const DOMString = @import("typedefs").DOMString;

pub const Event = struct {
    pub const Meta = struct {
        pub const name = "Event";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "*" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in_all_contexts = true;

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("Event", implemented, .{
            .{ "type", "get_type", null },
            .{ "target", "get_target", null },
            .{ "srcElement", "get_srcElement", null },
            .{ "currentTarget", "get_currentTarget", null },
            .{ "eventPhase", "get_eventPhase", null },
            .{ "cancelBubble", "get_cancelBubble", "set_cancelBubble" },
            .{ "bubbles", "get_bubbles", null },
            .{ "cancelable", "get_cancelable", null },
            .{ "returnValue", "get_returnValue", "set_returnValue" },
            .{ "defaultPrevented", "get_defaultPrevented", null },
            .{ "composed", "get_composed", null },
            .{ "isTrusted", "get_isTrusted", null },
            .{ "timeStamp", "get_timeStamp", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "composedPath", "call_composedPath", 0 },
            .{ "stopPropagation", "call_stopPropagation", 0 },
            .{ "stopImmediatePropagation", "call_stopImmediatePropagation", 0 },
            .{ "preventDefault", "call_preventDefault", 0 },
            .{ "initEvent", "call_initEvent", 1 },
        });

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "NONE", "get_NONE" },
            .{ "CAPTURING_PHASE", "get_CAPTURING_PHASE" },
            .{ "AT_TARGET", "get_AT_TARGET" },
            .{ "BUBBLING_PHASE", "get_BUBBLING_PHASE" },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "composedPath",
            "stopPropagation",
            "stopImmediatePropagation",
            "preventDefault",
            "initEvent",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("Event", implemented, .{
            .{ "type", "get_type", null },
            .{ "target", "get_target", null },
            .{ "srcElement", "get_srcElement", null },
            .{ "currentTarget", "get_currentTarget", null },
            .{ "eventPhase", "get_eventPhase", null },
            .{ "cancelBubble", "get_cancelBubble", "set_cancelBubble" },
            .{ "bubbles", "get_bubbles", null },
            .{ "cancelable", "get_cancelable", null },
            .{ "returnValue", "get_returnValue", "set_returnValue" },
            .{ "defaultPrevented", "get_defaultPrevented", null },
            .{ "composed", "get_composed", null },
            .{ "isTrusted", "get_isTrusted", null },
            .{ "timeStamp", "get_timeStamp", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("Event", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
        pub const unforgeable_members = webidl.exposure.rows(.{.{ implemented.get_isTrusted, "isTrusted" }});
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            type: runtime.DOMString = undefined,
            cancelBubble: bool = undefined,
            bubbles: bool = undefined,
            cancelable: bool = undefined,
            returnValue: bool = undefined,
            defaultPrevented: bool = undefined,
            composed: bool = undefined,
            timeStamp: typedefs.DOMHighResTimeStamp = undefined,
            _internal: ?*EventImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const unsigned short NONE = 0;
    pub fn get_NONE() u16 {
        return 0;
    }

    /// WebIDL constant: const unsigned short CAPTURING_PHASE = 1;
    pub fn get_CAPTURING_PHASE() u16 {
        return 1;
    }

    /// WebIDL constant: const unsigned short AT_TARGET = 2;
    pub fn get_AT_TARGET() u16 {
        return 2;
    }

    /// WebIDL constant: const unsigned short BUBBLING_PHASE = 3;
    pub fn get_BUBBLING_PHASE() u16 {
        return 3;
    }

    const delegates = .{
        .get_AT_TARGET = &get_AT_TARGET,
        .get_BUBBLING_PHASE = &get_BUBBLING_PHASE,
        .get_CAPTURING_PHASE = &get_CAPTURING_PHASE,
        .get_NONE = &get_NONE,
        .get_bubbles = if (implemented.get_bubbles) &get_bubbles else null,
        .get_cancelBubble = if (implemented.get_cancelBubble) &get_cancelBubble else null,
        .get_cancelable = if (implemented.get_cancelable) &get_cancelable else null,
        .get_composed = if (implemented.get_composed) &get_composed else null,
        .get_currentTarget = if (implemented.get_currentTarget) &get_currentTarget else null,
        .get_defaultPrevented = if (implemented.get_defaultPrevented) &get_defaultPrevented else null,
        .get_eventPhase = if (implemented.get_eventPhase) &get_eventPhase else null,
        .get_isTrusted = if (implemented.get_isTrusted) &get_isTrusted else null,
        .get_returnValue = if (implemented.get_returnValue) &get_returnValue else null,
        .get_srcElement = if (implemented.get_srcElement) &get_srcElement else null,
        .get_target = if (implemented.get_target) &get_target else null,
        .get_timeStamp = if (implemented.get_timeStamp) &get_timeStamp else null,
        .get_type = if (implemented.get_type) &get_type else null,

        .set_cancelBubble = if (implemented.set_cancelBubble) &set_cancelBubble else null,
        .set_returnValue = if (implemented.set_returnValue) &set_returnValue else null,

        .call_composedPath = if (implemented.call_composedPath) &call_composedPath else null,
        .call_initEvent = if (implemented.call_initEvent) &call_initEvent else null,
        .call_preventDefault = if (implemented.call_preventDefault) &call_preventDefault else null,
        .call_stopImmediatePropagation = if (implemented.call_stopImmediatePropagation) &call_stopImmediatePropagation else null,
        .call_stopPropagation = if (implemented.call_stopPropagation) &call_stopPropagation else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("Event has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(EventImpl, "init") and @hasDecl(EventImpl, "initOwn")) @compileError("EventImpl defines both init and initOwn");
        if (comptime @hasDecl(EventImpl, "init")) return EventImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(EventImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try EventImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(EventImpl, "init")) return false;
        if (comptime @hasDecl(EventImpl, "construction_args")) {
            inline for (EventImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(EventImpl, "deinit") and @hasDecl(EventImpl, "deinitOwn")) @compileError("EventImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(EventImpl, "deinit")) return EventImpl.deinit(instance);
        if (comptime @hasDecl(EventImpl, "deinitOwn")) EventImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "Event")) {
            if (comptime @hasDecl(impls.Event, "installHooks")) impls.Event.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, @"type": runtime.DOMString, eventInitDict: webidl.Opt(EventInit)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("EventImpl declares no call_constructor: Event's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(EventImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try EventImpl.call_constructor(instance, @"type", eventInitDict);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try EventImpl.call_constructor(ctx, @"type", eventInitDict);
        }
    }

    pub fn get_type(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_type) @compileError("EventImpl declares no get_type: Event.type is not implemented");
        return try EventImpl.get_type(instance);
    }

    pub fn get_target(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_target) @compileError("EventImpl declares no get_target: Event.target is not implemented");
        return try EventImpl.get_target(instance);
    }

    pub fn get_srcElement(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_srcElement) @compileError("EventImpl declares no get_srcElement: Event.srcElement is not implemented");
        return try EventImpl.get_srcElement(instance);
    }

    pub fn get_currentTarget(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_currentTarget) @compileError("EventImpl declares no get_currentTarget: Event.currentTarget is not implemented");
        return try EventImpl.get_currentTarget(instance);
    }

    pub fn get_eventPhase(instance: *runtime.Instance) anyerror!u16 {
        if (comptime !implemented.get_eventPhase) @compileError("EventImpl declares no get_eventPhase: Event.eventPhase is not implemented");
        return try EventImpl.get_eventPhase(instance);
    }

    pub fn get_cancelBubble(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_cancelBubble) @compileError("EventImpl declares no get_cancelBubble: Event.cancelBubble is not implemented");
        return try EventImpl.get_cancelBubble(instance);
    }

    pub fn set_cancelBubble(instance: *runtime.Instance, value: bool) anyerror!void {
        if (comptime !implemented.set_cancelBubble) @compileError("EventImpl declares no set_cancelBubble: Event.cancelBubble is not implemented");
        try EventImpl.set_cancelBubble(instance, value);
    }

    pub fn get_bubbles(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_bubbles) @compileError("EventImpl declares no get_bubbles: Event.bubbles is not implemented");
        return try EventImpl.get_bubbles(instance);
    }

    pub fn get_cancelable(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_cancelable) @compileError("EventImpl declares no get_cancelable: Event.cancelable is not implemented");
        return try EventImpl.get_cancelable(instance);
    }

    pub fn get_returnValue(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_returnValue) @compileError("EventImpl declares no get_returnValue: Event.returnValue is not implemented");
        return try EventImpl.get_returnValue(instance);
    }

    pub fn set_returnValue(instance: *runtime.Instance, value: bool) anyerror!void {
        if (comptime !implemented.set_returnValue) @compileError("EventImpl declares no set_returnValue: Event.returnValue is not implemented");
        try EventImpl.set_returnValue(instance, value);
    }

    pub fn get_defaultPrevented(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_defaultPrevented) @compileError("EventImpl declares no get_defaultPrevented: Event.defaultPrevented is not implemented");
        return try EventImpl.get_defaultPrevented(instance);
    }

    pub fn get_composed(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_composed) @compileError("EventImpl declares no get_composed: Event.composed is not implemented");
        return try EventImpl.get_composed(instance);
    }

    /// Extended attributes: [LegacyUnforgeable]
    pub fn get_isTrusted(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_isTrusted) @compileError("EventImpl declares no get_isTrusted: Event.isTrusted is not implemented");
        return try EventImpl.get_isTrusted(instance);
    }

    pub fn get_timeStamp(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_timeStamp) @compileError("EventImpl declares no get_timeStamp: Event.timeStamp is not implemented");
        return try EventImpl.get_timeStamp(instance);
    }

    pub fn call_initEvent(instance: *runtime.Instance, @"type": runtime.DOMString, bubbles: webidl.Opt(bool), cancelable: webidl.Opt(bool)) anyerror!void {
        if (comptime !implemented.call_initEvent) @compileError("EventImpl declares no call_initEvent: Event.initEvent is not implemented");

        return try EventImpl.call_initEvent(instance, @"type", bubbles, cancelable);
    }

    pub fn call_composedPath(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_composedPath) @compileError("EventImpl declares no call_composedPath: Event.composedPath is not implemented");
        return try EventImpl.call_composedPath(instance);
    }

    pub fn call_stopPropagation(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_stopPropagation) @compileError("EventImpl declares no call_stopPropagation: Event.stopPropagation is not implemented");
        return try EventImpl.call_stopPropagation(instance);
    }

    pub fn call_stopImmediatePropagation(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_stopImmediatePropagation) @compileError("EventImpl declares no call_stopImmediatePropagation: Event.stopImmediatePropagation is not implemented");
        return try EventImpl.call_stopImmediatePropagation(instance);
    }

    pub fn call_preventDefault(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_preventDefault) @compileError("EventImpl declares no call_preventDefault: Event.preventDefault is not implemented");
        return try EventImpl.call_preventDefault(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_type = @hasDecl(EventImpl, "get_type"),
        .get_target = @hasDecl(EventImpl, "get_target"),
        .get_srcElement = @hasDecl(EventImpl, "get_srcElement"),
        .get_currentTarget = @hasDecl(EventImpl, "get_currentTarget"),
        .get_eventPhase = @hasDecl(EventImpl, "get_eventPhase"),
        .get_cancelBubble = @hasDecl(EventImpl, "get_cancelBubble"),
        .set_cancelBubble = @hasDecl(EventImpl, "set_cancelBubble"),
        .get_bubbles = @hasDecl(EventImpl, "get_bubbles"),
        .get_cancelable = @hasDecl(EventImpl, "get_cancelable"),
        .get_returnValue = @hasDecl(EventImpl, "get_returnValue"),
        .set_returnValue = @hasDecl(EventImpl, "set_returnValue"),
        .get_defaultPrevented = @hasDecl(EventImpl, "get_defaultPrevented"),
        .get_composed = @hasDecl(EventImpl, "get_composed"),
        .get_isTrusted = @hasDecl(EventImpl, "get_isTrusted"),
        .get_timeStamp = @hasDecl(EventImpl, "get_timeStamp"),
        .call_initEvent = @hasDecl(EventImpl, "call_initEvent"),
        .call_composedPath = @hasDecl(EventImpl, "call_composedPath"),
        .call_stopPropagation = @hasDecl(EventImpl, "call_stopPropagation"),
        .call_stopImmediatePropagation = @hasDecl(EventImpl, "call_stopImmediatePropagation"),
        .call_preventDefault = @hasDecl(EventImpl, "call_preventDefault"),
        .call_constructor = @hasDecl(EventImpl, "call_constructor"),
    };
};
