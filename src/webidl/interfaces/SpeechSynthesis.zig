//! Generated from: speech-api.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SpeechSynthesisImpl = @import("impls").SpeechSynthesis;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const DOMString = @import("typedefs").DOMString;
const Event = @import("interfaces").Event;
const SpeechSynthesisVoice = @import("interfaces").SpeechSynthesisVoice;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const SpeechSynthesisUtterance = @import("interfaces").SpeechSynthesisUtterance;
const EventHandler = @import("typedefs").EventHandler;
const Observable = @import("interfaces").Observable;

pub const SpeechSynthesis = struct {
    pub const Meta = struct {
        pub const name = "SpeechSynthesis";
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
        pub const properties = webidl.exposure.attributes("SpeechSynthesis", implemented, .{
            .{ "pending", "get_pending", null },
            .{ "speaking", "get_speaking", null },
            .{ "paused", "get_paused", null },
            .{ "onvoiceschanged", "get_onvoiceschanged", "set_onvoiceschanged" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "speak", "call_speak", 1 },
            .{ "cancel", "call_cancel", 0 },
            .{ "pause", "call_pause", 0 },
            .{ "resume", "call_resume", 0 },
            .{ "getVoices", "call_getVoices", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "speak",
            "cancel",
            "pause",
            "resume",
            "getVoices",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("SpeechSynthesis", implemented, .{
            .{ "pending", "get_pending", null },
            .{ "speaking", "get_speaking", null },
            .{ "paused", "get_paused", null },
            .{ "onvoiceschanged", "get_onvoiceschanged", "set_onvoiceschanged" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("SpeechSynthesis", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*SpeechSynthesisImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_onvoiceschanged = if (implemented.get_onvoiceschanged) &get_onvoiceschanged else null,
        .get_paused = if (implemented.get_paused) &get_paused else null,
        .get_pending = if (implemented.get_pending) &get_pending else null,
        .get_speaking = if (implemented.get_speaking) &get_speaking else null,

        .set_onvoiceschanged = if (implemented.set_onvoiceschanged) &set_onvoiceschanged else null,

        .call_cancel = if (implemented.call_cancel) &call_cancel else null,
        .call_getVoices = if (implemented.call_getVoices) &call_getVoices else null,
        .call_pause = if (implemented.call_pause) &call_pause else null,
        .call_resume = if (implemented.call_resume) &call_resume else null,
        .call_speak = if (implemented.call_speak) &call_speak else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("SpeechSynthesis has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(SpeechSynthesisImpl, "init") and @hasDecl(SpeechSynthesisImpl, "initOwn")) @compileError("SpeechSynthesisImpl defines both init and initOwn");
        if (comptime @hasDecl(SpeechSynthesisImpl, "init")) return SpeechSynthesisImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(SpeechSynthesisImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try SpeechSynthesisImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(SpeechSynthesisImpl, "init")) return false;
        if (comptime @hasDecl(SpeechSynthesisImpl, "construction_args")) {
            inline for (SpeechSynthesisImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(SpeechSynthesisImpl, "deinit") and @hasDecl(SpeechSynthesisImpl, "deinitOwn")) @compileError("SpeechSynthesisImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(SpeechSynthesisImpl, "deinit")) return SpeechSynthesisImpl.deinit(instance);
        if (comptime @hasDecl(SpeechSynthesisImpl, "deinitOwn")) SpeechSynthesisImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "SpeechSynthesis")) {
            if (comptime @hasDecl(impls.SpeechSynthesis, "installHooks")) impls.SpeechSynthesis.installHooks();
        }
    }

    pub fn get_pending(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_pending) @compileError("SpeechSynthesisImpl declares no get_pending: SpeechSynthesis.pending is not implemented");
        return try SpeechSynthesisImpl.get_pending(instance);
    }

    pub fn get_speaking(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_speaking) @compileError("SpeechSynthesisImpl declares no get_speaking: SpeechSynthesis.speaking is not implemented");
        return try SpeechSynthesisImpl.get_speaking(instance);
    }

    pub fn get_paused(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_paused) @compileError("SpeechSynthesisImpl declares no get_paused: SpeechSynthesis.paused is not implemented");
        return try SpeechSynthesisImpl.get_paused(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onvoiceschanged(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(SpeechSynthesisImpl, "get_onvoiceschanged")) @compileError("SpeechSynthesisImpl.get_onvoiceschanged was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onvoiceschanged");
    }

    pub fn set_onvoiceschanged(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(SpeechSynthesisImpl, "set_onvoiceschanged")) @compileError("SpeechSynthesisImpl.set_onvoiceschanged was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onvoiceschanged", value);
    }

    pub fn call_resume(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_resume) @compileError("SpeechSynthesisImpl declares no call_resume: SpeechSynthesis.resume is not implemented");
        return try SpeechSynthesisImpl.call_resume(instance);
    }

    pub fn call_pause(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_pause) @compileError("SpeechSynthesisImpl declares no call_pause: SpeechSynthesis.pause is not implemented");
        return try SpeechSynthesisImpl.call_pause(instance);
    }

    pub fn call_speak(instance: *runtime.Instance, utterance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_speak) @compileError("SpeechSynthesisImpl declares no call_speak: SpeechSynthesis.speak is not implemented");

        return try SpeechSynthesisImpl.call_speak(instance, utterance);
    }

    pub fn call_getVoices(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getVoices) @compileError("SpeechSynthesisImpl declares no call_getVoices: SpeechSynthesis.getVoices is not implemented");
        return try SpeechSynthesisImpl.call_getVoices(instance);
    }

    pub fn call_cancel(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_cancel) @compileError("SpeechSynthesisImpl declares no call_cancel: SpeechSynthesis.cancel is not implemented");
        return try SpeechSynthesisImpl.call_cancel(instance);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{"set_onvoiceschanged"};

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_speak", 0, "SpeechSynthesisUtterance" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_pending = false, // SpeechSynthesisImpl.get_pending is a NotImplemented stub
        .get_speaking = false, // SpeechSynthesisImpl.get_speaking is a NotImplemented stub
        .get_paused = false, // SpeechSynthesisImpl.get_paused is a NotImplemented stub
        .get_onvoiceschanged = true,
        .set_onvoiceschanged = true,
        .call_resume = false, // SpeechSynthesisImpl.call_resume is a NotImplemented stub
        .call_pause = false, // SpeechSynthesisImpl.call_pause is a NotImplemented stub
        .call_speak = false, // SpeechSynthesisImpl.call_speak is a NotImplemented stub
        .call_getVoices = false, // SpeechSynthesisImpl.call_getVoices is a NotImplemented stub
        .call_cancel = false, // SpeechSynthesisImpl.call_cancel is a NotImplemented stub
    };
};
