//! Generated from: web-animations.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const AnimationImpl = @import("impls").Animation;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const AnimationPlayState = @import("enums").AnimationPlayState;
const AnimationTrigger = @import("interfaces").AnimationTrigger;
const AnimationTimeline = @import("interfaces").AnimationTimeline;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const AnimationEffect = @import("interfaces").AnimationEffect;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const AnimationReplaceState = @import("enums").AnimationReplaceState;
const EventListener = @import("interfaces").EventListener;
const CSSNumberish = @import("typedefs").CSSNumberish;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const DOMString = @import("typedefs").DOMString;
const EventHandler = @import("typedefs").EventHandler;

pub const Animation = struct {
    pub const Meta = struct {
        pub const name = "Animation";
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

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("Animation", implemented, .{
            .{ "id", "get_id", "set_id" },
            .{ "effect", "get_effect", "set_effect" },
            .{ "timeline", "get_timeline", "set_timeline" },
            .{ "playbackRate", "get_playbackRate", "set_playbackRate" },
            .{ "playState", "get_playState", null },
            .{ "replaceState", "get_replaceState", null },
            .{ "pending", "get_pending", null },
            .{ "ready", "get_ready", null },
            .{ "finished", "get_finished", null },
            .{ "onfinish", "get_onfinish", "set_onfinish" },
            .{ "oncancel", "get_oncancel", "set_oncancel" },
            .{ "onremove", "get_onremove", "set_onremove" },
            .{ "startTime", "get_startTime", "set_startTime" },
            .{ "currentTime", "get_currentTime", "set_currentTime" },
            .{ "trigger", "get_trigger", "set_trigger" },
            .{ "overallProgress", "get_overallProgress", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "cancel", "call_cancel", 0 },
            .{ "finish", "call_finish", 0 },
            .{ "play", "call_play", 0 },
            .{ "pause", "call_pause", 0 },
            .{ "updatePlaybackRate", "call_updatePlaybackRate", 1 },
            .{ "reverse", "call_reverse", 0 },
            .{ "persist", "call_persist", 0 },
            .{ "commitStyles", "call_commitStyles", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "cancel",
            "finish",
            "play",
            "pause",
            "updatePlaybackRate",
            "reverse",
            "persist",
            "commitStyles",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("Animation", implemented, .{
            .{ "id", "get_id", "set_id" },
            .{ "effect", "get_effect", "set_effect" },
            .{ "timeline", "get_timeline", "set_timeline" },
            .{ "playbackRate", "get_playbackRate", "set_playbackRate" },
            .{ "playState", "get_playState", null },
            .{ "replaceState", "get_replaceState", null },
            .{ "pending", "get_pending", null },
            .{ "ready", "get_ready", null },
            .{ "finished", "get_finished", null },
            .{ "onfinish", "get_onfinish", "set_onfinish" },
            .{ "oncancel", "get_oncancel", "set_oncancel" },
            .{ "onremove", "get_onremove", "set_onremove" },
            .{ "startTime", "get_startTime", "set_startTime" },
            .{ "currentTime", "get_currentTime", "set_currentTime" },
            .{ "trigger", "get_trigger", "set_trigger" },
            .{ "overallProgress", "get_overallProgress", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("Animation", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
        /// Member-level [Exposed] overrides; unlisted members inherit the interface.
        pub const exposed_members = .{
            .{ "startTime", .{"Window"} },
            .{ "currentTime", .{"Window"} },
            .{ "trigger", .{"Window"} },
            .{ "overallProgress", .{"Window"} },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*AnimationImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_currentTime = if (implemented.get_currentTime) &get_currentTime else null,
        .get_effect = if (implemented.get_effect) &get_effect else null,
        .get_finished = if (implemented.get_finished) &get_finished else null,
        .get_id = if (implemented.get_id) &get_id else null,
        .get_oncancel = if (implemented.get_oncancel) &get_oncancel else null,
        .get_onfinish = if (implemented.get_onfinish) &get_onfinish else null,
        .get_onremove = if (implemented.get_onremove) &get_onremove else null,
        .get_overallProgress = if (implemented.get_overallProgress) &get_overallProgress else null,
        .get_pending = if (implemented.get_pending) &get_pending else null,
        .get_playState = if (implemented.get_playState) &get_playState else null,
        .get_playbackRate = if (implemented.get_playbackRate) &get_playbackRate else null,
        .get_ready = if (implemented.get_ready) &get_ready else null,
        .get_replaceState = if (implemented.get_replaceState) &get_replaceState else null,
        .get_startTime = if (implemented.get_startTime) &get_startTime else null,
        .get_timeline = if (implemented.get_timeline) &get_timeline else null,
        .get_trigger = if (implemented.get_trigger) &get_trigger else null,

        .set_currentTime = if (implemented.set_currentTime) &set_currentTime else null,
        .set_effect = if (implemented.set_effect) &set_effect else null,
        .set_id = if (implemented.set_id) &set_id else null,
        .set_oncancel = if (implemented.set_oncancel) &set_oncancel else null,
        .set_onfinish = if (implemented.set_onfinish) &set_onfinish else null,
        .set_onremove = if (implemented.set_onremove) &set_onremove else null,
        .set_playbackRate = if (implemented.set_playbackRate) &set_playbackRate else null,
        .set_startTime = if (implemented.set_startTime) &set_startTime else null,
        .set_timeline = if (implemented.set_timeline) &set_timeline else null,
        .set_trigger = if (implemented.set_trigger) &set_trigger else null,

        .call_cancel = if (implemented.call_cancel) &call_cancel else null,
        .call_commitStyles = if (implemented.call_commitStyles) &call_commitStyles else null,
        .call_finish = if (implemented.call_finish) &call_finish else null,
        .call_pause = if (implemented.call_pause) &call_pause else null,
        .call_persist = if (implemented.call_persist) &call_persist else null,
        .call_play = if (implemented.call_play) &call_play else null,
        .call_reverse = if (implemented.call_reverse) &call_reverse else null,
        .call_updatePlaybackRate = if (implemented.call_updatePlaybackRate) &call_updatePlaybackRate else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("Animation has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(AnimationImpl, "init") and @hasDecl(AnimationImpl, "initOwn")) @compileError("AnimationImpl defines both init and initOwn");
        if (comptime @hasDecl(AnimationImpl, "init")) return AnimationImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(AnimationImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try AnimationImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(AnimationImpl, "init")) return false;
        if (comptime @hasDecl(AnimationImpl, "construction_args")) {
            inline for (AnimationImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(AnimationImpl, "deinit") and @hasDecl(AnimationImpl, "deinitOwn")) @compileError("AnimationImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(AnimationImpl, "deinit")) return AnimationImpl.deinit(instance);
        if (comptime @hasDecl(AnimationImpl, "deinitOwn")) AnimationImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "Animation")) {
            if (comptime @hasDecl(impls.Animation, "installHooks")) impls.Animation.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, effect: webidl.Opt(?*runtime.Instance), timeline: webidl.Opt(?*runtime.Instance)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("AnimationImpl declares no call_constructor: Animation's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(AnimationImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try AnimationImpl.call_constructor(instance, effect, timeline);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try AnimationImpl.call_constructor(ctx, effect, timeline);
        }
    }

    /// WebIDL interface types: the interface each interface-typed constructor
    /// argument converts to (ConstructorArgs variant - "" for a sole
    /// constructor -, argument index, interface).
    pub const constructor_interface_arguments = .{
        .{ "", 0, "AnimationEffect" },
        .{ "", 1, "AnimationTimeline" },
    };

    pub fn get_id(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_id) @compileError("AnimationImpl declares no get_id: Animation.id is not implemented");
        return try AnimationImpl.get_id(instance);
    }

    pub fn set_id(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_id) @compileError("AnimationImpl declares no set_id: Animation.id is not implemented");
        try AnimationImpl.set_id(instance, value);
    }

    pub fn get_effect(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_effect) @compileError("AnimationImpl declares no get_effect: Animation.effect is not implemented");
        return try AnimationImpl.get_effect(instance);
    }

    pub fn set_effect(instance: *runtime.Instance, value: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.set_effect) @compileError("AnimationImpl declares no set_effect: Animation.effect is not implemented");
        try AnimationImpl.set_effect(instance, value);
    }

    pub fn get_timeline(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_timeline) @compileError("AnimationImpl declares no get_timeline: Animation.timeline is not implemented");
        return try AnimationImpl.get_timeline(instance);
    }

    pub fn set_timeline(instance: *runtime.Instance, value: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.set_timeline) @compileError("AnimationImpl declares no set_timeline: Animation.timeline is not implemented");
        try AnimationImpl.set_timeline(instance, value);
    }

    pub fn get_playbackRate(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_playbackRate) @compileError("AnimationImpl declares no get_playbackRate: Animation.playbackRate is not implemented");
        return try AnimationImpl.get_playbackRate(instance);
    }

    pub fn set_playbackRate(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_playbackRate) @compileError("AnimationImpl declares no set_playbackRate: Animation.playbackRate is not implemented");
        try AnimationImpl.set_playbackRate(instance, value);
    }

    pub fn get_playState(instance: *runtime.Instance) anyerror!AnimationPlayState {
        if (comptime !implemented.get_playState) @compileError("AnimationImpl declares no get_playState: Animation.playState is not implemented");
        return try AnimationImpl.get_playState(instance);
    }

    pub fn get_replaceState(instance: *runtime.Instance) anyerror!AnimationReplaceState {
        if (comptime !implemented.get_replaceState) @compileError("AnimationImpl declares no get_replaceState: Animation.replaceState is not implemented");
        return try AnimationImpl.get_replaceState(instance);
    }

    pub fn get_pending(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_pending) @compileError("AnimationImpl declares no get_pending: Animation.pending is not implemented");
        return try AnimationImpl.get_pending(instance);
    }

    pub fn get_ready(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_ready) @compileError("AnimationImpl declares no get_ready: Animation.ready is not implemented");
        return try AnimationImpl.get_ready(instance);
    }

    pub fn get_finished(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_finished) @compileError("AnimationImpl declares no get_finished: Animation.finished is not implemented");
        return try AnimationImpl.get_finished(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onfinish(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(AnimationImpl, "get_onfinish")) return try AnimationImpl.get_onfinish(instance);
        return event_handlers.value(EventHandler, instance, "onfinish");
    }

    pub fn set_onfinish(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(AnimationImpl, "set_onfinish")) return try AnimationImpl.set_onfinish(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onfinish", value);
    }

    pub fn get_oncancel(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(AnimationImpl, "get_oncancel")) return try AnimationImpl.get_oncancel(instance);
        return event_handlers.value(EventHandler, instance, "oncancel");
    }

    pub fn set_oncancel(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(AnimationImpl, "set_oncancel")) return try AnimationImpl.set_oncancel(instance, value);
        try event_handlers.setValue(EventHandler, instance, "oncancel", value);
    }

    pub fn get_onremove(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(AnimationImpl, "get_onremove")) return try AnimationImpl.get_onremove(instance);
        return event_handlers.value(EventHandler, instance, "onremove");
    }

    pub fn set_onremove(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(AnimationImpl, "set_onremove")) return try AnimationImpl.set_onremove(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onremove", value);
    }

    /// Extended attributes: [Exposed=Window]
    pub fn get_startTime(instance: *runtime.Instance) anyerror!?CSSNumberish {
        if (comptime !implemented.get_startTime) @compileError("AnimationImpl declares no get_startTime: Animation.startTime is not implemented");
        return try AnimationImpl.get_startTime(instance);
    }

    /// Extended attributes: [Exposed=Window]
    pub fn set_startTime(instance: *runtime.Instance, value: ?CSSNumberish) anyerror!void {
        if (comptime !implemented.set_startTime) @compileError("AnimationImpl declares no set_startTime: Animation.startTime is not implemented");
        try AnimationImpl.set_startTime(instance, value);
    }

    /// Extended attributes: [Exposed=Window]
    pub fn get_currentTime(instance: *runtime.Instance) anyerror!?CSSNumberish {
        if (comptime !implemented.get_currentTime) @compileError("AnimationImpl declares no get_currentTime: Animation.currentTime is not implemented");
        return try AnimationImpl.get_currentTime(instance);
    }

    /// Extended attributes: [Exposed=Window]
    pub fn set_currentTime(instance: *runtime.Instance, value: ?CSSNumberish) anyerror!void {
        if (comptime !implemented.set_currentTime) @compileError("AnimationImpl declares no set_currentTime: Animation.currentTime is not implemented");
        try AnimationImpl.set_currentTime(instance, value);
    }

    /// Extended attributes: [Exposed=Window]
    pub fn get_trigger(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_trigger) @compileError("AnimationImpl declares no get_trigger: Animation.trigger is not implemented");
        return try AnimationImpl.get_trigger(instance);
    }

    /// Extended attributes: [Exposed=Window]
    pub fn set_trigger(instance: *runtime.Instance, value: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.set_trigger) @compileError("AnimationImpl declares no set_trigger: Animation.trigger is not implemented");
        try AnimationImpl.set_trigger(instance, value);
    }

    /// Extended attributes: [Exposed=Window]
    pub fn get_overallProgress(instance: *runtime.Instance) anyerror!?f64 {
        if (comptime !implemented.get_overallProgress) @compileError("AnimationImpl declares no get_overallProgress: Animation.overallProgress is not implemented");
        return try AnimationImpl.get_overallProgress(instance);
    }

    pub fn call_finish(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_finish) @compileError("AnimationImpl declares no call_finish: Animation.finish is not implemented");
        return try AnimationImpl.call_finish(instance);
    }

    pub fn call_pause(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_pause) @compileError("AnimationImpl declares no call_pause: Animation.pause is not implemented");
        return try AnimationImpl.call_pause(instance);
    }

    pub fn call_persist(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_persist) @compileError("AnimationImpl declares no call_persist: Animation.persist is not implemented");
        return try AnimationImpl.call_persist(instance);
    }

    pub fn call_play(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_play) @compileError("AnimationImpl declares no call_play: Animation.play is not implemented");
        return try AnimationImpl.call_play(instance);
    }

    pub fn call_reverse(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_reverse) @compileError("AnimationImpl declares no call_reverse: Animation.reverse is not implemented");
        return try AnimationImpl.call_reverse(instance);
    }

    pub fn call_updatePlaybackRate(instance: *runtime.Instance, playbackRate: f64) anyerror!void {
        if (comptime !implemented.call_updatePlaybackRate) @compileError("AnimationImpl declares no call_updatePlaybackRate: Animation.updatePlaybackRate is not implemented");

        return try AnimationImpl.call_updatePlaybackRate(instance, playbackRate);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_commitStyles(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_commitStyles) @compileError("AnimationImpl declares no call_commitStyles: Animation.commitStyles is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try AnimationImpl.call_commitStyles(instance);
    }

    pub fn call_cancel(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_cancel) @compileError("AnimationImpl declares no call_cancel: Animation.cancel is not implemented");
        return try AnimationImpl.call_cancel(instance);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onfinish", "set_oncancel", "set_onremove" };

    /// WebIDL `double` and `float` (not `unrestricted`): the values NaN and
    /// the infinities throw a TypeError for (bit i = argument i; an attribute
    /// setter's value is bit 0).
    pub const restricted_floats = .{
        .{ "set_playbackRate", 0b1 },
        .{ "call_updatePlaybackRate", 0b1 },
    };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "set_effect", 0, "AnimationEffect" },
        .{ "set_timeline", 0, "AnimationTimeline" },
        .{ "set_trigger", 0, "AnimationTrigger" },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    /// So does a promise-typed attribute's getter.
    pub const promise_returning = .{
        "get_ready",
        "get_finished",
    };

    /// HTML [CEReactions]: the functions that run a custom element reactions
    /// bracket - the binding dispatches each in a catch scope, where
    /// engine.withPendingExceptionSetAside sets aside what the member leaves
    /// pending.
    pub const ce_reactions = .{
        "call_commitStyles",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_id = @hasDecl(AnimationImpl, "get_id"),
        .set_id = @hasDecl(AnimationImpl, "set_id"),
        .get_effect = @hasDecl(AnimationImpl, "get_effect"),
        .set_effect = @hasDecl(AnimationImpl, "set_effect"),
        .get_timeline = @hasDecl(AnimationImpl, "get_timeline"),
        .set_timeline = @hasDecl(AnimationImpl, "set_timeline"),
        .get_playbackRate = @hasDecl(AnimationImpl, "get_playbackRate"),
        .set_playbackRate = @hasDecl(AnimationImpl, "set_playbackRate"),
        .get_playState = @hasDecl(AnimationImpl, "get_playState"),
        .get_replaceState = @hasDecl(AnimationImpl, "get_replaceState"),
        .get_pending = @hasDecl(AnimationImpl, "get_pending"),
        .get_ready = @hasDecl(AnimationImpl, "get_ready"),
        .get_finished = @hasDecl(AnimationImpl, "get_finished"),
        .get_onfinish = true,
        .set_onfinish = true,
        .get_oncancel = true,
        .set_oncancel = true,
        .get_onremove = true,
        .set_onremove = true,
        .get_startTime = @hasDecl(AnimationImpl, "get_startTime"),
        .set_startTime = @hasDecl(AnimationImpl, "set_startTime"),
        .get_currentTime = @hasDecl(AnimationImpl, "get_currentTime"),
        .set_currentTime = @hasDecl(AnimationImpl, "set_currentTime"),
        .get_trigger = false, // hidden: AnimationImpl.set_trigger is a NotImplemented stub
        .set_trigger = false, // AnimationImpl.set_trigger is a NotImplemented stub
        .get_overallProgress = @hasDecl(AnimationImpl, "get_overallProgress"),
        .call_finish = @hasDecl(AnimationImpl, "call_finish"),
        .call_pause = @hasDecl(AnimationImpl, "call_pause"),
        .call_persist = @hasDecl(AnimationImpl, "call_persist"),
        .call_play = @hasDecl(AnimationImpl, "call_play"),
        .call_reverse = @hasDecl(AnimationImpl, "call_reverse"),
        .call_updatePlaybackRate = @hasDecl(AnimationImpl, "call_updatePlaybackRate"),
        .call_commitStyles = @hasDecl(AnimationImpl, "call_commitStyles"),
        .call_cancel = @hasDecl(AnimationImpl, "call_cancel"),
        .call_constructor = @hasDecl(AnimationImpl, "call_constructor"),
    };
};
