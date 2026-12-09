//! Generated from: speech-api.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SpeechRecognitionImpl = @import("impls").SpeechRecognition;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const SpeechRecognitionAvailabilityStatus = @import("enums").SpeechRecognitionAvailabilityStatus;
const MediaStreamTrack = @import("interfaces").MediaStreamTrack;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const SpeechRecognitionOptions = @import("dictionaries").SpeechRecognitionOptions;
const SpeechGrammarList = @import("interfaces").SpeechGrammarList;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const SpeechRecognitionPhrase = @import("interfaces").SpeechRecognitionPhrase;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const DOMString = @import("typedefs").DOMString;
const EventHandler = @import("typedefs").EventHandler;

pub const SpeechRecognition = struct {
    pub const Meta = struct {
        pub const name = "SpeechRecognition";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "SecureContext" },
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("SpeechRecognition", implemented, .{
            .{ "grammars", "get_grammars", "set_grammars" },
            .{ "lang", "get_lang", "set_lang" },
            .{ "continuous", "get_continuous", "set_continuous" },
            .{ "interimResults", "get_interimResults", "set_interimResults" },
            .{ "unspokenPunctuation", "get_unspokenPunctuation", "set_unspokenPunctuation" },
            .{ "maxAlternatives", "get_maxAlternatives", "set_maxAlternatives" },
            .{ "processLocally", "get_processLocally", "set_processLocally" },
            .{ "phrases", "get_phrases", "set_phrases" },
            .{ "onaudiostart", "get_onaudiostart", "set_onaudiostart" },
            .{ "onsoundstart", "get_onsoundstart", "set_onsoundstart" },
            .{ "onspeechstart", "get_onspeechstart", "set_onspeechstart" },
            .{ "onspeechend", "get_onspeechend", "set_onspeechend" },
            .{ "onsoundend", "get_onsoundend", "set_onsoundend" },
            .{ "onaudioend", "get_onaudioend", "set_onaudioend" },
            .{ "onresult", "get_onresult", "set_onresult" },
            .{ "onnomatch", "get_onnomatch", "set_onnomatch" },
            .{ "onerror", "get_onerror", "set_onerror" },
            .{ "onstart", "get_onstart", "set_onstart" },
            .{ "onend", "get_onend", "set_onend" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "start", "call_start", 0 },
            .{ "stop", "call_stop", 0 },
            .{ "abort", "call_abort", 0 },
        });

        /// Static method binding hints for V8Interface (JS name, Zig function name, arity)
        pub const static_methods = webidl.exposure.operations(implemented, .{
            .{ "available", "call_static_available", 1 },
            .{ "install", "call_static_install", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "start",
            "stop",
            "abort",
            "available",
            "install",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("SpeechRecognition", implemented, .{
            .{ "grammars", "get_grammars", "set_grammars" },
            .{ "lang", "get_lang", "set_lang" },
            .{ "continuous", "get_continuous", "set_continuous" },
            .{ "interimResults", "get_interimResults", "set_interimResults" },
            .{ "unspokenPunctuation", "get_unspokenPunctuation", "set_unspokenPunctuation" },
            .{ "maxAlternatives", "get_maxAlternatives", "set_maxAlternatives" },
            .{ "processLocally", "get_processLocally", "set_processLocally" },
            .{ "phrases", "get_phrases", "set_phrases" },
            .{ "onaudiostart", "get_onaudiostart", "set_onaudiostart" },
            .{ "onsoundstart", "get_onsoundstart", "set_onsoundstart" },
            .{ "onspeechstart", "get_onspeechstart", "set_onspeechstart" },
            .{ "onspeechend", "get_onspeechend", "set_onspeechend" },
            .{ "onsoundend", "get_onsoundend", "set_onsoundend" },
            .{ "onaudioend", "get_onaudioend", "set_onaudioend" },
            .{ "onresult", "get_onresult", "set_onresult" },
            .{ "onnomatch", "get_onnomatch", "set_onnomatch" },
            .{ "onerror", "get_onerror", "set_onerror" },
            .{ "onstart", "get_onstart", "set_onstart" },
            .{ "onend", "get_onend", "set_onend" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("SpeechRecognition", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*SpeechRecognitionImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_continuous = if (implemented.get_continuous) &get_continuous else null,
        .get_grammars = if (implemented.get_grammars) &get_grammars else null,
        .get_interimResults = if (implemented.get_interimResults) &get_interimResults else null,
        .get_lang = if (implemented.get_lang) &get_lang else null,
        .get_maxAlternatives = if (implemented.get_maxAlternatives) &get_maxAlternatives else null,
        .get_onaudioend = if (implemented.get_onaudioend) &get_onaudioend else null,
        .get_onaudiostart = if (implemented.get_onaudiostart) &get_onaudiostart else null,
        .get_onend = if (implemented.get_onend) &get_onend else null,
        .get_onerror = if (implemented.get_onerror) &get_onerror else null,
        .get_onnomatch = if (implemented.get_onnomatch) &get_onnomatch else null,
        .get_onresult = if (implemented.get_onresult) &get_onresult else null,
        .get_onsoundend = if (implemented.get_onsoundend) &get_onsoundend else null,
        .get_onsoundstart = if (implemented.get_onsoundstart) &get_onsoundstart else null,
        .get_onspeechend = if (implemented.get_onspeechend) &get_onspeechend else null,
        .get_onspeechstart = if (implemented.get_onspeechstart) &get_onspeechstart else null,
        .get_onstart = if (implemented.get_onstart) &get_onstart else null,
        .get_phrases = if (implemented.get_phrases) &get_phrases else null,
        .get_processLocally = if (implemented.get_processLocally) &get_processLocally else null,
        .get_unspokenPunctuation = if (implemented.get_unspokenPunctuation) &get_unspokenPunctuation else null,

        .set_continuous = if (implemented.set_continuous) &set_continuous else null,
        .set_grammars = if (implemented.set_grammars) &set_grammars else null,
        .set_interimResults = if (implemented.set_interimResults) &set_interimResults else null,
        .set_lang = if (implemented.set_lang) &set_lang else null,
        .set_maxAlternatives = if (implemented.set_maxAlternatives) &set_maxAlternatives else null,
        .set_onaudioend = if (implemented.set_onaudioend) &set_onaudioend else null,
        .set_onaudiostart = if (implemented.set_onaudiostart) &set_onaudiostart else null,
        .set_onend = if (implemented.set_onend) &set_onend else null,
        .set_onerror = if (implemented.set_onerror) &set_onerror else null,
        .set_onnomatch = if (implemented.set_onnomatch) &set_onnomatch else null,
        .set_onresult = if (implemented.set_onresult) &set_onresult else null,
        .set_onsoundend = if (implemented.set_onsoundend) &set_onsoundend else null,
        .set_onsoundstart = if (implemented.set_onsoundstart) &set_onsoundstart else null,
        .set_onspeechend = if (implemented.set_onspeechend) &set_onspeechend else null,
        .set_onspeechstart = if (implemented.set_onspeechstart) &set_onspeechstart else null,
        .set_onstart = if (implemented.set_onstart) &set_onstart else null,
        .set_phrases = if (implemented.set_phrases) &set_phrases else null,
        .set_processLocally = if (implemented.set_processLocally) &set_processLocally else null,
        .set_unspokenPunctuation = if (implemented.set_unspokenPunctuation) &set_unspokenPunctuation else null,

        .call_abort = if (implemented.call_abort) &call_abort else null,
        .call_start = if (implemented.call_start) &call_start else null,
        .call_stop = if (implemented.call_stop) &call_stop else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("SpeechRecognition has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(SpeechRecognitionImpl, "init") and @hasDecl(SpeechRecognitionImpl, "initOwn")) @compileError("SpeechRecognitionImpl defines both init and initOwn");
        if (comptime @hasDecl(SpeechRecognitionImpl, "init")) return SpeechRecognitionImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(SpeechRecognitionImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try SpeechRecognitionImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(SpeechRecognitionImpl, "init")) return false;
        if (comptime @hasDecl(SpeechRecognitionImpl, "construction_args")) {
            inline for (SpeechRecognitionImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(SpeechRecognitionImpl, "deinit") and @hasDecl(SpeechRecognitionImpl, "deinitOwn")) @compileError("SpeechRecognitionImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(SpeechRecognitionImpl, "deinit")) return SpeechRecognitionImpl.deinit(instance);
        if (comptime @hasDecl(SpeechRecognitionImpl, "deinitOwn")) SpeechRecognitionImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "SpeechRecognition")) {
            if (comptime @hasDecl(impls.SpeechRecognition, "installHooks")) impls.SpeechRecognition.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("SpeechRecognitionImpl declares no call_constructor: SpeechRecognition's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(SpeechRecognitionImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try SpeechRecognitionImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try SpeechRecognitionImpl.call_constructor(ctx);
        }
    }

    pub fn get_grammars(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_grammars) @compileError("SpeechRecognitionImpl declares no get_grammars: SpeechRecognition.grammars is not implemented");
        return try SpeechRecognitionImpl.get_grammars(instance);
    }

    pub fn set_grammars(instance: *runtime.Instance, value: *runtime.Instance) anyerror!void {
        if (comptime !implemented.set_grammars) @compileError("SpeechRecognitionImpl declares no set_grammars: SpeechRecognition.grammars is not implemented");
        try SpeechRecognitionImpl.set_grammars(instance, value);
    }

    pub fn get_lang(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_lang) @compileError("SpeechRecognitionImpl declares no get_lang: SpeechRecognition.lang is not implemented");
        return try SpeechRecognitionImpl.get_lang(instance);
    }

    pub fn set_lang(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_lang) @compileError("SpeechRecognitionImpl declares no set_lang: SpeechRecognition.lang is not implemented");
        try SpeechRecognitionImpl.set_lang(instance, value);
    }

    pub fn get_continuous(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_continuous) @compileError("SpeechRecognitionImpl declares no get_continuous: SpeechRecognition.continuous is not implemented");
        return try SpeechRecognitionImpl.get_continuous(instance);
    }

    pub fn set_continuous(instance: *runtime.Instance, value: bool) anyerror!void {
        if (comptime !implemented.set_continuous) @compileError("SpeechRecognitionImpl declares no set_continuous: SpeechRecognition.continuous is not implemented");
        try SpeechRecognitionImpl.set_continuous(instance, value);
    }

    pub fn get_interimResults(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_interimResults) @compileError("SpeechRecognitionImpl declares no get_interimResults: SpeechRecognition.interimResults is not implemented");
        return try SpeechRecognitionImpl.get_interimResults(instance);
    }

    pub fn set_interimResults(instance: *runtime.Instance, value: bool) anyerror!void {
        if (comptime !implemented.set_interimResults) @compileError("SpeechRecognitionImpl declares no set_interimResults: SpeechRecognition.interimResults is not implemented");
        try SpeechRecognitionImpl.set_interimResults(instance, value);
    }

    pub fn get_unspokenPunctuation(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_unspokenPunctuation) @compileError("SpeechRecognitionImpl declares no get_unspokenPunctuation: SpeechRecognition.unspokenPunctuation is not implemented");
        return try SpeechRecognitionImpl.get_unspokenPunctuation(instance);
    }

    pub fn set_unspokenPunctuation(instance: *runtime.Instance, value: bool) anyerror!void {
        if (comptime !implemented.set_unspokenPunctuation) @compileError("SpeechRecognitionImpl declares no set_unspokenPunctuation: SpeechRecognition.unspokenPunctuation is not implemented");
        try SpeechRecognitionImpl.set_unspokenPunctuation(instance, value);
    }

    pub fn get_maxAlternatives(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxAlternatives) @compileError("SpeechRecognitionImpl declares no get_maxAlternatives: SpeechRecognition.maxAlternatives is not implemented");
        return try SpeechRecognitionImpl.get_maxAlternatives(instance);
    }

    pub fn set_maxAlternatives(instance: *runtime.Instance, value: u32) anyerror!void {
        if (comptime !implemented.set_maxAlternatives) @compileError("SpeechRecognitionImpl declares no set_maxAlternatives: SpeechRecognition.maxAlternatives is not implemented");
        try SpeechRecognitionImpl.set_maxAlternatives(instance, value);
    }

    pub fn get_processLocally(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_processLocally) @compileError("SpeechRecognitionImpl declares no get_processLocally: SpeechRecognition.processLocally is not implemented");
        return try SpeechRecognitionImpl.get_processLocally(instance);
    }

    pub fn set_processLocally(instance: *runtime.Instance, value: bool) anyerror!void {
        if (comptime !implemented.set_processLocally) @compileError("SpeechRecognitionImpl declares no set_processLocally: SpeechRecognition.processLocally is not implemented");
        try SpeechRecognitionImpl.set_processLocally(instance, value);
    }

    pub fn get_phrases(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_phrases) @compileError("SpeechRecognitionImpl declares no get_phrases: SpeechRecognition.phrases is not implemented");
        return try SpeechRecognitionImpl.get_phrases(instance);
    }

    pub fn set_phrases(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        if (comptime !implemented.set_phrases) @compileError("SpeechRecognitionImpl declares no set_phrases: SpeechRecognition.phrases is not implemented");
        try SpeechRecognitionImpl.set_phrases(instance, value);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onaudiostart(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(SpeechRecognitionImpl, "get_onaudiostart")) @compileError("SpeechRecognitionImpl.get_onaudiostart was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onaudiostart");
    }

    pub fn set_onaudiostart(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(SpeechRecognitionImpl, "set_onaudiostart")) @compileError("SpeechRecognitionImpl.set_onaudiostart was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onaudiostart", value);
    }

    pub fn get_onsoundstart(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(SpeechRecognitionImpl, "get_onsoundstart")) @compileError("SpeechRecognitionImpl.get_onsoundstart was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onsoundstart");
    }

    pub fn set_onsoundstart(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(SpeechRecognitionImpl, "set_onsoundstart")) @compileError("SpeechRecognitionImpl.set_onsoundstart was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onsoundstart", value);
    }

    pub fn get_onspeechstart(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(SpeechRecognitionImpl, "get_onspeechstart")) @compileError("SpeechRecognitionImpl.get_onspeechstart was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onspeechstart");
    }

    pub fn set_onspeechstart(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(SpeechRecognitionImpl, "set_onspeechstart")) @compileError("SpeechRecognitionImpl.set_onspeechstart was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onspeechstart", value);
    }

    pub fn get_onspeechend(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(SpeechRecognitionImpl, "get_onspeechend")) @compileError("SpeechRecognitionImpl.get_onspeechend was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onspeechend");
    }

    pub fn set_onspeechend(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(SpeechRecognitionImpl, "set_onspeechend")) @compileError("SpeechRecognitionImpl.set_onspeechend was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onspeechend", value);
    }

    pub fn get_onsoundend(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(SpeechRecognitionImpl, "get_onsoundend")) @compileError("SpeechRecognitionImpl.get_onsoundend was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onsoundend");
    }

    pub fn set_onsoundend(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(SpeechRecognitionImpl, "set_onsoundend")) @compileError("SpeechRecognitionImpl.set_onsoundend was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onsoundend", value);
    }

    pub fn get_onaudioend(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(SpeechRecognitionImpl, "get_onaudioend")) @compileError("SpeechRecognitionImpl.get_onaudioend was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onaudioend");
    }

    pub fn set_onaudioend(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(SpeechRecognitionImpl, "set_onaudioend")) @compileError("SpeechRecognitionImpl.set_onaudioend was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onaudioend", value);
    }

    pub fn get_onresult(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(SpeechRecognitionImpl, "get_onresult")) @compileError("SpeechRecognitionImpl.get_onresult was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onresult");
    }

    pub fn set_onresult(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(SpeechRecognitionImpl, "set_onresult")) @compileError("SpeechRecognitionImpl.set_onresult was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onresult", value);
    }

    pub fn get_onnomatch(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(SpeechRecognitionImpl, "get_onnomatch")) @compileError("SpeechRecognitionImpl.get_onnomatch was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onnomatch");
    }

    pub fn set_onnomatch(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(SpeechRecognitionImpl, "set_onnomatch")) @compileError("SpeechRecognitionImpl.set_onnomatch was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onnomatch", value);
    }

    pub fn get_onerror(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(SpeechRecognitionImpl, "get_onerror")) @compileError("SpeechRecognitionImpl.get_onerror was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onerror");
    }

    pub fn set_onerror(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(SpeechRecognitionImpl, "set_onerror")) @compileError("SpeechRecognitionImpl.set_onerror was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onerror", value);
    }

    pub fn get_onstart(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(SpeechRecognitionImpl, "get_onstart")) @compileError("SpeechRecognitionImpl.get_onstart was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onstart");
    }

    pub fn set_onstart(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(SpeechRecognitionImpl, "set_onstart")) @compileError("SpeechRecognitionImpl.set_onstart was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onstart", value);
    }

    pub fn get_onend(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(SpeechRecognitionImpl, "get_onend")) @compileError("SpeechRecognitionImpl.get_onend was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onend");
    }

    pub fn set_onend(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(SpeechRecognitionImpl, "set_onend")) @compileError("SpeechRecognitionImpl.set_onend was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onend", value);
    }

    pub fn call_abort(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_abort) @compileError("SpeechRecognitionImpl declares no call_abort: SpeechRecognition.abort is not implemented");
        return try SpeechRecognitionImpl.call_abort(instance);
    }

    pub fn call_start(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_start) @compileError("SpeechRecognitionImpl declares no call_start: SpeechRecognition.start is not implemented");
        return try SpeechRecognitionImpl.call_start(instance);
    }

    pub fn call_stop(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_stop) @compileError("SpeechRecognitionImpl declares no call_stop: SpeechRecognition.stop is not implemented");
        return try SpeechRecognitionImpl.call_stop(instance);
    }

    pub fn call_static_install(instance: *runtime.Instance, options: SpeechRecognitionOptions) anyerror!runtime.JSValue {
        if (comptime !implemented.call_static_install) @compileError("SpeechRecognitionImpl declares no call_static_install: SpeechRecognition.install is not implemented");

        return try SpeechRecognitionImpl.call_static_install(instance, options);
    }

    pub fn call_static_available(instance: *runtime.Instance, options: SpeechRecognitionOptions) anyerror!runtime.JSValue {
        if (comptime !implemented.call_static_available) @compileError("SpeechRecognitionImpl declares no call_static_available: SpeechRecognition.available is not implemented");

        return try SpeechRecognitionImpl.call_static_available(instance, options);
    }

    pub fn call_start__1(instance: *runtime.Instance, audioTrack: *runtime.Instance) anyerror!void {
        if (comptime @hasDecl(SpeechRecognitionImpl, "call_start__1")) {
            return try SpeechRecognitionImpl.call_start__1(instance, audioTrack);
        } else {
            return error.NotImplemented;
        }
    }

    /// WebIDL overload sets: every overload of each overloaded operation,
    /// in IDL order, for the overload resolution algorithm
    /// (webidl.overload_resolution). The binding is installed for the first
    /// overload and forwards to the one the arguments select.
    pub const overloads = .{
        .{ "start", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_start", .args = &.{} },
            .{ .function = "call_start__1", .implemented = @hasDecl(SpeechRecognitionImpl, "call_start__1"), .args = &.{.{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "MediaStreamTrack")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").MediaStreamTrack.State) } else .other)} }} },
        } },
    };

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onaudiostart", "set_onsoundstart", "set_onspeechstart", "set_onspeechend", "set_onsoundend", "set_onaudioend", "set_onresult", "set_onnomatch", "set_onerror", "set_onstart", "set_onend" };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "set_grammars", 0, "SpeechGrammarList" },
        .{ "call_start__1", 0, "MediaStreamTrack" },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_static_install",
        "call_static_available",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_grammars = false, // SpeechRecognitionImpl.get_grammars is a NotImplemented stub
        .set_grammars = false, // SpeechRecognitionImpl.set_grammars is a NotImplemented stub
        .get_lang = false, // SpeechRecognitionImpl.get_lang is a NotImplemented stub
        .set_lang = false, // SpeechRecognitionImpl.set_lang is a NotImplemented stub
        .get_continuous = false, // SpeechRecognitionImpl.get_continuous is a NotImplemented stub
        .set_continuous = false, // SpeechRecognitionImpl.set_continuous is a NotImplemented stub
        .get_interimResults = false, // SpeechRecognitionImpl.get_interimResults is a NotImplemented stub
        .set_interimResults = false, // SpeechRecognitionImpl.set_interimResults is a NotImplemented stub
        .get_unspokenPunctuation = false, // SpeechRecognitionImpl.get_unspokenPunctuation is a NotImplemented stub
        .set_unspokenPunctuation = false, // SpeechRecognitionImpl.set_unspokenPunctuation is a NotImplemented stub
        .get_maxAlternatives = false, // SpeechRecognitionImpl.get_maxAlternatives is a NotImplemented stub
        .set_maxAlternatives = false, // SpeechRecognitionImpl.set_maxAlternatives is a NotImplemented stub
        .get_processLocally = false, // SpeechRecognitionImpl.get_processLocally is a NotImplemented stub
        .set_processLocally = false, // SpeechRecognitionImpl.set_processLocally is a NotImplemented stub
        .get_phrases = false, // SpeechRecognitionImpl.get_phrases is a NotImplemented stub
        .set_phrases = false, // SpeechRecognitionImpl.set_phrases is a NotImplemented stub
        .get_onaudiostart = true,
        .set_onaudiostart = true,
        .get_onsoundstart = true,
        .set_onsoundstart = true,
        .get_onspeechstart = true,
        .set_onspeechstart = true,
        .get_onspeechend = true,
        .set_onspeechend = true,
        .get_onsoundend = true,
        .set_onsoundend = true,
        .get_onaudioend = true,
        .set_onaudioend = true,
        .get_onresult = true,
        .set_onresult = true,
        .get_onnomatch = true,
        .set_onnomatch = true,
        .get_onerror = true,
        .set_onerror = true,
        .get_onstart = true,
        .set_onstart = true,
        .get_onend = true,
        .set_onend = true,
        .call_abort = false, // SpeechRecognitionImpl.call_abort is a NotImplemented stub
        .call_start = webidl.exposure.overloadSet("SpeechRecognition", "start", .{ false, @hasDecl(SpeechRecognitionImpl, "call_start__1") }),
        .call_stop = false, // SpeechRecognitionImpl.call_stop is a NotImplemented stub
        .call_static_install = false, // SpeechRecognitionImpl.call_static_install is a NotImplemented stub
        .call_static_available = false, // SpeechRecognitionImpl.call_static_available is a NotImplemented stub
        .call_constructor = @hasDecl(SpeechRecognitionImpl, "call_constructor"),
    };
};
