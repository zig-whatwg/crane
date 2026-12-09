//! Generated from: speech-api.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SpeechSynthesisUtteranceImpl = @import("impls").SpeechSynthesisUtterance;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const DOMString = @import("typedefs").DOMString;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const Event = @import("interfaces").Event;
const SpeechSynthesisVoice = @import("interfaces").SpeechSynthesisVoice;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const EventHandler = @import("typedefs").EventHandler;
const Observable = @import("interfaces").Observable;

pub const SpeechSynthesisUtterance = struct {
    pub const Meta = struct {
        pub const name = "SpeechSynthesisUtterance";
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
        pub const properties = webidl.exposure.attributes("SpeechSynthesisUtterance", implemented, .{
            .{ "text", "get_text", "set_text" },
            .{ "lang", "get_lang", "set_lang" },
            .{ "voice", "get_voice", "set_voice" },
            .{ "volume", "get_volume", "set_volume" },
            .{ "rate", "get_rate", "set_rate" },
            .{ "pitch", "get_pitch", "set_pitch" },
            .{ "onstart", "get_onstart", "set_onstart" },
            .{ "onend", "get_onend", "set_onend" },
            .{ "onerror", "get_onerror", "set_onerror" },
            .{ "onpause", "get_onpause", "set_onpause" },
            .{ "onresume", "get_onresume", "set_onresume" },
            .{ "onmark", "get_onmark", "set_onmark" },
            .{ "onboundary", "get_onboundary", "set_onboundary" },
        });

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
        pub const eager_properties = webidl.exposure.attributes("SpeechSynthesisUtterance", implemented, .{
            .{ "text", "get_text", "set_text" },
            .{ "lang", "get_lang", "set_lang" },
            .{ "voice", "get_voice", "set_voice" },
            .{ "volume", "get_volume", "set_volume" },
            .{ "rate", "get_rate", "set_rate" },
            .{ "pitch", "get_pitch", "set_pitch" },
            .{ "onstart", "get_onstart", "set_onstart" },
            .{ "onend", "get_onend", "set_onend" },
            .{ "onerror", "get_onerror", "set_onerror" },
            .{ "onpause", "get_onpause", "set_onpause" },
            .{ "onresume", "get_onresume", "set_onresume" },
            .{ "onmark", "get_onmark", "set_onmark" },
            .{ "onboundary", "get_onboundary", "set_onboundary" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("SpeechSynthesisUtterance", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*SpeechSynthesisUtteranceImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_lang = if (implemented.get_lang) &get_lang else null,
        .get_onboundary = if (implemented.get_onboundary) &get_onboundary else null,
        .get_onend = if (implemented.get_onend) &get_onend else null,
        .get_onerror = if (implemented.get_onerror) &get_onerror else null,
        .get_onmark = if (implemented.get_onmark) &get_onmark else null,
        .get_onpause = if (implemented.get_onpause) &get_onpause else null,
        .get_onresume = if (implemented.get_onresume) &get_onresume else null,
        .get_onstart = if (implemented.get_onstart) &get_onstart else null,
        .get_pitch = if (implemented.get_pitch) &get_pitch else null,
        .get_rate = if (implemented.get_rate) &get_rate else null,
        .get_text = if (implemented.get_text) &get_text else null,
        .get_voice = if (implemented.get_voice) &get_voice else null,
        .get_volume = if (implemented.get_volume) &get_volume else null,

        .set_lang = if (implemented.set_lang) &set_lang else null,
        .set_onboundary = if (implemented.set_onboundary) &set_onboundary else null,
        .set_onend = if (implemented.set_onend) &set_onend else null,
        .set_onerror = if (implemented.set_onerror) &set_onerror else null,
        .set_onmark = if (implemented.set_onmark) &set_onmark else null,
        .set_onpause = if (implemented.set_onpause) &set_onpause else null,
        .set_onresume = if (implemented.set_onresume) &set_onresume else null,
        .set_onstart = if (implemented.set_onstart) &set_onstart else null,
        .set_pitch = if (implemented.set_pitch) &set_pitch else null,
        .set_rate = if (implemented.set_rate) &set_rate else null,
        .set_text = if (implemented.set_text) &set_text else null,
        .set_voice = if (implemented.set_voice) &set_voice else null,
        .set_volume = if (implemented.set_volume) &set_volume else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("SpeechSynthesisUtterance has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(SpeechSynthesisUtteranceImpl, "init") and @hasDecl(SpeechSynthesisUtteranceImpl, "initOwn")) @compileError("SpeechSynthesisUtteranceImpl defines both init and initOwn");
        if (comptime @hasDecl(SpeechSynthesisUtteranceImpl, "init")) return SpeechSynthesisUtteranceImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(SpeechSynthesisUtteranceImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try SpeechSynthesisUtteranceImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(SpeechSynthesisUtteranceImpl, "init")) return false;
        if (comptime @hasDecl(SpeechSynthesisUtteranceImpl, "construction_args")) {
            inline for (SpeechSynthesisUtteranceImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(SpeechSynthesisUtteranceImpl, "deinit") and @hasDecl(SpeechSynthesisUtteranceImpl, "deinitOwn")) @compileError("SpeechSynthesisUtteranceImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(SpeechSynthesisUtteranceImpl, "deinit")) return SpeechSynthesisUtteranceImpl.deinit(instance);
        if (comptime @hasDecl(SpeechSynthesisUtteranceImpl, "deinitOwn")) SpeechSynthesisUtteranceImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "SpeechSynthesisUtterance")) {
            if (comptime @hasDecl(impls.SpeechSynthesisUtterance, "installHooks")) impls.SpeechSynthesisUtterance.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, text: webidl.Opt(runtime.DOMString)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("SpeechSynthesisUtteranceImpl declares no call_constructor: SpeechSynthesisUtterance's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(SpeechSynthesisUtteranceImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try SpeechSynthesisUtteranceImpl.call_constructor(instance, text);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try SpeechSynthesisUtteranceImpl.call_constructor(ctx, text);
        }
    }

    pub fn get_text(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_text) @compileError("SpeechSynthesisUtteranceImpl declares no get_text: SpeechSynthesisUtterance.text is not implemented");
        return try SpeechSynthesisUtteranceImpl.get_text(instance);
    }

    pub fn set_text(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_text) @compileError("SpeechSynthesisUtteranceImpl declares no set_text: SpeechSynthesisUtterance.text is not implemented");
        try SpeechSynthesisUtteranceImpl.set_text(instance, value);
    }

    pub fn get_lang(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_lang) @compileError("SpeechSynthesisUtteranceImpl declares no get_lang: SpeechSynthesisUtterance.lang is not implemented");
        return try SpeechSynthesisUtteranceImpl.get_lang(instance);
    }

    pub fn set_lang(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_lang) @compileError("SpeechSynthesisUtteranceImpl declares no set_lang: SpeechSynthesisUtterance.lang is not implemented");
        try SpeechSynthesisUtteranceImpl.set_lang(instance, value);
    }

    pub fn get_voice(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_voice) @compileError("SpeechSynthesisUtteranceImpl declares no get_voice: SpeechSynthesisUtterance.voice is not implemented");
        return try SpeechSynthesisUtteranceImpl.get_voice(instance);
    }

    pub fn set_voice(instance: *runtime.Instance, value: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.set_voice) @compileError("SpeechSynthesisUtteranceImpl declares no set_voice: SpeechSynthesisUtterance.voice is not implemented");
        try SpeechSynthesisUtteranceImpl.set_voice(instance, value);
    }

    pub fn get_volume(instance: *runtime.Instance) anyerror!f32 {
        if (comptime !implemented.get_volume) @compileError("SpeechSynthesisUtteranceImpl declares no get_volume: SpeechSynthesisUtterance.volume is not implemented");
        return try SpeechSynthesisUtteranceImpl.get_volume(instance);
    }

    pub fn set_volume(instance: *runtime.Instance, value: f32) anyerror!void {
        if (comptime !implemented.set_volume) @compileError("SpeechSynthesisUtteranceImpl declares no set_volume: SpeechSynthesisUtterance.volume is not implemented");
        try SpeechSynthesisUtteranceImpl.set_volume(instance, value);
    }

    pub fn get_rate(instance: *runtime.Instance) anyerror!f32 {
        if (comptime !implemented.get_rate) @compileError("SpeechSynthesisUtteranceImpl declares no get_rate: SpeechSynthesisUtterance.rate is not implemented");
        return try SpeechSynthesisUtteranceImpl.get_rate(instance);
    }

    pub fn set_rate(instance: *runtime.Instance, value: f32) anyerror!void {
        if (comptime !implemented.set_rate) @compileError("SpeechSynthesisUtteranceImpl declares no set_rate: SpeechSynthesisUtterance.rate is not implemented");
        try SpeechSynthesisUtteranceImpl.set_rate(instance, value);
    }

    pub fn get_pitch(instance: *runtime.Instance) anyerror!f32 {
        if (comptime !implemented.get_pitch) @compileError("SpeechSynthesisUtteranceImpl declares no get_pitch: SpeechSynthesisUtterance.pitch is not implemented");
        return try SpeechSynthesisUtteranceImpl.get_pitch(instance);
    }

    pub fn set_pitch(instance: *runtime.Instance, value: f32) anyerror!void {
        if (comptime !implemented.set_pitch) @compileError("SpeechSynthesisUtteranceImpl declares no set_pitch: SpeechSynthesisUtterance.pitch is not implemented");
        try SpeechSynthesisUtteranceImpl.set_pitch(instance, value);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onstart(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(SpeechSynthesisUtteranceImpl, "get_onstart")) @compileError("SpeechSynthesisUtteranceImpl.get_onstart was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onstart");
    }

    pub fn set_onstart(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(SpeechSynthesisUtteranceImpl, "set_onstart")) @compileError("SpeechSynthesisUtteranceImpl.set_onstart was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onstart", value);
    }

    pub fn get_onend(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(SpeechSynthesisUtteranceImpl, "get_onend")) @compileError("SpeechSynthesisUtteranceImpl.get_onend was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onend");
    }

    pub fn set_onend(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(SpeechSynthesisUtteranceImpl, "set_onend")) @compileError("SpeechSynthesisUtteranceImpl.set_onend was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onend", value);
    }

    pub fn get_onerror(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(SpeechSynthesisUtteranceImpl, "get_onerror")) @compileError("SpeechSynthesisUtteranceImpl.get_onerror was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onerror");
    }

    pub fn set_onerror(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(SpeechSynthesisUtteranceImpl, "set_onerror")) @compileError("SpeechSynthesisUtteranceImpl.set_onerror was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onerror", value);
    }

    pub fn get_onpause(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(SpeechSynthesisUtteranceImpl, "get_onpause")) @compileError("SpeechSynthesisUtteranceImpl.get_onpause was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onpause");
    }

    pub fn set_onpause(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(SpeechSynthesisUtteranceImpl, "set_onpause")) @compileError("SpeechSynthesisUtteranceImpl.set_onpause was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onpause", value);
    }

    pub fn get_onresume(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(SpeechSynthesisUtteranceImpl, "get_onresume")) @compileError("SpeechSynthesisUtteranceImpl.get_onresume was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onresume");
    }

    pub fn set_onresume(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(SpeechSynthesisUtteranceImpl, "set_onresume")) @compileError("SpeechSynthesisUtteranceImpl.set_onresume was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onresume", value);
    }

    pub fn get_onmark(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(SpeechSynthesisUtteranceImpl, "get_onmark")) @compileError("SpeechSynthesisUtteranceImpl.get_onmark was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onmark");
    }

    pub fn set_onmark(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(SpeechSynthesisUtteranceImpl, "set_onmark")) @compileError("SpeechSynthesisUtteranceImpl.set_onmark was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onmark", value);
    }

    pub fn get_onboundary(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(SpeechSynthesisUtteranceImpl, "get_onboundary")) @compileError("SpeechSynthesisUtteranceImpl.get_onboundary was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onboundary");
    }

    pub fn set_onboundary(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(SpeechSynthesisUtteranceImpl, "set_onboundary")) @compileError("SpeechSynthesisUtteranceImpl.set_onboundary was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onboundary", value);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onstart", "set_onend", "set_onerror", "set_onpause", "set_onresume", "set_onmark", "set_onboundary" };

    /// WebIDL `double` and `float` (not `unrestricted`): the values NaN and
    /// the infinities throw a TypeError for (bit i = argument i; an attribute
    /// setter's value is bit 0).
    pub const restricted_floats = .{
        .{ "set_volume", 0b1 },
        .{ "set_rate", 0b1 },
        .{ "set_pitch", 0b1 },
    };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "set_voice", 0, "SpeechSynthesisVoice" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_text = false, // SpeechSynthesisUtteranceImpl.get_text is a NotImplemented stub
        .set_text = false, // SpeechSynthesisUtteranceImpl.set_text is a NotImplemented stub
        .get_lang = false, // SpeechSynthesisUtteranceImpl.get_lang is a NotImplemented stub
        .set_lang = false, // SpeechSynthesisUtteranceImpl.set_lang is a NotImplemented stub
        .get_voice = false, // hidden: SpeechSynthesisUtteranceImpl.set_voice is a NotImplemented stub
        .set_voice = false, // SpeechSynthesisUtteranceImpl.set_voice is a NotImplemented stub
        .get_volume = false, // SpeechSynthesisUtteranceImpl.get_volume is a NotImplemented stub
        .set_volume = false, // SpeechSynthesisUtteranceImpl.set_volume is a NotImplemented stub
        .get_rate = false, // SpeechSynthesisUtteranceImpl.get_rate is a NotImplemented stub
        .set_rate = false, // SpeechSynthesisUtteranceImpl.set_rate is a NotImplemented stub
        .get_pitch = false, // SpeechSynthesisUtteranceImpl.get_pitch is a NotImplemented stub
        .set_pitch = false, // SpeechSynthesisUtteranceImpl.set_pitch is a NotImplemented stub
        .get_onstart = true,
        .set_onstart = true,
        .get_onend = true,
        .set_onend = true,
        .get_onerror = true,
        .set_onerror = true,
        .get_onpause = true,
        .set_onpause = true,
        .get_onresume = true,
        .set_onresume = true,
        .get_onmark = true,
        .set_onmark = true,
        .get_onboundary = true,
        .set_onboundary = true,
        .call_constructor = @hasDecl(SpeechSynthesisUtteranceImpl, "call_constructor"),
    };
};
