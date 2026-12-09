//! Generated from: prompt-api.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const LanguageModelImpl = @import("impls").LanguageModel;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const DestroyableModel = @import("mixins").DestroyableModel;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const Availability = @import("enums").Availability;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const LanguageModelCreateCoreOptions = @import("dictionaries").LanguageModelCreateCoreOptions;
const DOMString = @import("typedefs").DOMString;
const LanguageModelPrompt = @import("typedefs").LanguageModelPrompt;
const LanguageModelCreateOptions = @import("dictionaries").LanguageModelCreateOptions;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const ReadableStream = @import("interfaces").ReadableStream;
const LanguageModelParams = @import("interfaces").LanguageModelParams;
const LanguageModelPromptResult = @import("typedefs").LanguageModelPromptResult;
const LanguageModelSamplingMode = @import("enums").LanguageModelSamplingMode;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const LanguageModelAppendOptions = @import("dictionaries").LanguageModelAppendOptions;
const LanguageModelCloneOptions = @import("dictionaries").LanguageModelCloneOptions;
const LanguageModelPromptOptions = @import("dictionaries").LanguageModelPromptOptions;
const EventHandler = @import("typedefs").EventHandler;

pub const LanguageModel = struct {
    pub const Meta = struct {
        pub const name = "LanguageModel";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{
            DestroyableModel,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("LanguageModel", implemented, .{
            .{ "contextUsage", "get_contextUsage", null },
            .{ "contextWindow", "get_contextWindow", null },
            .{ "oncontextoverflow", "get_oncontextoverflow", "set_oncontextoverflow" },
            .{ "inputUsage", "get_inputUsage", null },
            .{ "inputQuota", "get_inputQuota", null },
            .{ "onquotaoverflow", "get_onquotaoverflow", "set_onquotaoverflow" },
            .{ "topK", "get_topK", null },
            .{ "temperature", "get_temperature", null },
            .{ "samplingMode", "get_samplingMode", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "prompt", "call_prompt", 1 },
            .{ "promptStreaming", "call_promptStreaming", 1 },
            .{ "append", "call_append", 1 },
            .{ "measureContextUsage", "call_measureContextUsage", 1 },
            .{ "measureInputUsage", "call_measureInputUsage", 1 },
            .{ "clone", "call_clone", 0 },
            .{ "destroy", "call_destroy", 0 },
        });

        /// Static method binding hints for V8Interface (JS name, Zig function name, arity)
        pub const static_methods = webidl.exposure.operations(implemented, .{
            .{ "create", "call_static_create", 0 },
            .{ "availability", "call_static_availability", 0 },
            .{ "params", "call_static_params", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "create",
            "availability",
            "params",
            "prompt",
            "promptStreaming",
            "append",
            "measureContextUsage",
            "measureInputUsage",
            "clone",
            "destroy",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("LanguageModel", implemented, .{
            .{ "contextUsage", "get_contextUsage", null },
            .{ "contextWindow", "get_contextWindow", null },
            .{ "oncontextoverflow", "get_oncontextoverflow", "set_oncontextoverflow" },
            .{ "inputUsage", "get_inputUsage", null },
            .{ "inputQuota", "get_inputQuota", null },
            .{ "onquotaoverflow", "get_onquotaoverflow", "set_onquotaoverflow" },
            .{ "topK", "get_topK", null },
            .{ "temperature", "get_temperature", null },
            .{ "samplingMode", "get_samplingMode", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("LanguageModel", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*LanguageModelImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_contextUsage = if (implemented.get_contextUsage) &get_contextUsage else null,
        .get_contextWindow = if (implemented.get_contextWindow) &get_contextWindow else null,
        .get_inputQuota = if (implemented.get_inputQuota) &get_inputQuota else null,
        .get_inputUsage = if (implemented.get_inputUsage) &get_inputUsage else null,
        .get_oncontextoverflow = if (implemented.get_oncontextoverflow) &get_oncontextoverflow else null,
        .get_onquotaoverflow = if (implemented.get_onquotaoverflow) &get_onquotaoverflow else null,
        .get_samplingMode = if (implemented.get_samplingMode) &get_samplingMode else null,
        .get_temperature = if (implemented.get_temperature) &get_temperature else null,
        .get_topK = if (implemented.get_topK) &get_topK else null,

        .set_oncontextoverflow = if (implemented.set_oncontextoverflow) &set_oncontextoverflow else null,
        .set_onquotaoverflow = if (implemented.set_onquotaoverflow) &set_onquotaoverflow else null,

        .call_append = if (implemented.call_append) &call_append else null,
        .call_clone = if (implemented.call_clone) &call_clone else null,
        .call_destroy = if (implemented.call_destroy) &call_destroy else null,
        .call_measureContextUsage = if (implemented.call_measureContextUsage) &call_measureContextUsage else null,
        .call_measureInputUsage = if (implemented.call_measureInputUsage) &call_measureInputUsage else null,
        .call_prompt = if (implemented.call_prompt) &call_prompt else null,
        .call_promptStreaming = if (implemented.call_promptStreaming) &call_promptStreaming else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("LanguageModel has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(LanguageModelImpl, "init") and @hasDecl(LanguageModelImpl, "initOwn")) @compileError("LanguageModelImpl defines both init and initOwn");
        if (comptime @hasDecl(LanguageModelImpl, "init")) return LanguageModelImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(LanguageModelImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try LanguageModelImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(LanguageModelImpl, "init")) return false;
        if (comptime @hasDecl(LanguageModelImpl, "construction_args")) {
            inline for (LanguageModelImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(LanguageModelImpl, "deinit") and @hasDecl(LanguageModelImpl, "deinitOwn")) @compileError("LanguageModelImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(LanguageModelImpl, "deinit")) return LanguageModelImpl.deinit(instance);
        if (comptime @hasDecl(LanguageModelImpl, "deinitOwn")) LanguageModelImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "LanguageModel")) {
            if (comptime @hasDecl(impls.LanguageModel, "installHooks")) impls.LanguageModel.installHooks();
        }
    }

    pub fn get_contextUsage(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_contextUsage) @compileError("LanguageModelImpl declares no get_contextUsage: LanguageModel.contextUsage is not implemented");
        return try LanguageModelImpl.get_contextUsage(instance);
    }

    pub fn get_contextWindow(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_contextWindow) @compileError("LanguageModelImpl declares no get_contextWindow: LanguageModel.contextWindow is not implemented");
        return try LanguageModelImpl.get_contextWindow(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_oncontextoverflow(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(LanguageModelImpl, "get_oncontextoverflow")) return try LanguageModelImpl.get_oncontextoverflow(instance);
        return event_handlers.value(EventHandler, instance, "oncontextoverflow");
    }

    pub fn set_oncontextoverflow(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(LanguageModelImpl, "set_oncontextoverflow")) return try LanguageModelImpl.set_oncontextoverflow(instance, value);
        try event_handlers.setValue(EventHandler, instance, "oncontextoverflow", value);
    }

    pub fn get_inputUsage(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_inputUsage) @compileError("LanguageModelImpl declares no get_inputUsage: LanguageModel.inputUsage is not implemented");
        return try LanguageModelImpl.get_inputUsage(instance);
    }

    pub fn get_inputQuota(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_inputQuota) @compileError("LanguageModelImpl declares no get_inputQuota: LanguageModel.inputQuota is not implemented");
        return try LanguageModelImpl.get_inputQuota(instance);
    }

    pub fn get_onquotaoverflow(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(LanguageModelImpl, "get_onquotaoverflow")) return try LanguageModelImpl.get_onquotaoverflow(instance);
        return event_handlers.value(EventHandler, instance, "onquotaoverflow");
    }

    pub fn set_onquotaoverflow(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(LanguageModelImpl, "set_onquotaoverflow")) return try LanguageModelImpl.set_onquotaoverflow(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onquotaoverflow", value);
    }

    pub fn get_topK(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_topK) @compileError("LanguageModelImpl declares no get_topK: LanguageModel.topK is not implemented");
        return try LanguageModelImpl.get_topK(instance);
    }

    pub fn get_temperature(instance: *runtime.Instance) anyerror!f32 {
        if (comptime !implemented.get_temperature) @compileError("LanguageModelImpl declares no get_temperature: LanguageModel.temperature is not implemented");
        return try LanguageModelImpl.get_temperature(instance);
    }

    pub fn get_samplingMode(instance: *runtime.Instance) anyerror!?LanguageModelSamplingMode {
        if (comptime !implemented.get_samplingMode) @compileError("LanguageModelImpl declares no get_samplingMode: LanguageModel.samplingMode is not implemented");
        return try LanguageModelImpl.get_samplingMode(instance);
    }

    pub fn call_measureInputUsage(instance: *runtime.Instance, input: LanguageModelPrompt, options: webidl.Opt(LanguageModelPromptOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_measureInputUsage) @compileError("LanguageModelImpl declares no call_measureInputUsage: LanguageModel.measureInputUsage is not implemented");

        return try LanguageModelImpl.call_measureInputUsage(instance, input, options);
    }

    pub fn call_clone(instance: *runtime.Instance, options: webidl.Opt(LanguageModelCloneOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_clone) @compileError("LanguageModelImpl declares no call_clone: LanguageModel.clone is not implemented");

        return try LanguageModelImpl.call_clone(instance, options);
    }

    pub const call_destroy = mixins.DestroyableModel.call_destroy;

    pub fn call_static_availability(instance: *runtime.Instance, options: webidl.Opt(LanguageModelCreateCoreOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_static_availability) @compileError("LanguageModelImpl declares no call_static_availability: LanguageModel.availability is not implemented");

        return try LanguageModelImpl.call_static_availability(instance, options);
    }

    pub fn call_prompt(instance: *runtime.Instance, input: LanguageModelPrompt, options: webidl.Opt(LanguageModelPromptOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_prompt) @compileError("LanguageModelImpl declares no call_prompt: LanguageModel.prompt is not implemented");

        return try LanguageModelImpl.call_prompt(instance, input, options);
    }

    pub fn call_static_params(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_static_params) @compileError("LanguageModelImpl declares no call_static_params: LanguageModel.params is not implemented");
        return try LanguageModelImpl.call_static_params(instance);
    }

    pub fn call_promptStreaming(instance: *runtime.Instance, input: LanguageModelPrompt, options: webidl.Opt(LanguageModelPromptOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_promptStreaming) @compileError("LanguageModelImpl declares no call_promptStreaming: LanguageModel.promptStreaming is not implemented");

        return try LanguageModelImpl.call_promptStreaming(instance, input, options);
    }

    pub fn call_static_create(instance: *runtime.Instance, options: webidl.Opt(LanguageModelCreateOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_static_create) @compileError("LanguageModelImpl declares no call_static_create: LanguageModel.create is not implemented");

        return try LanguageModelImpl.call_static_create(instance, options);
    }

    pub fn call_append(instance: *runtime.Instance, input: LanguageModelPrompt, options: webidl.Opt(LanguageModelAppendOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_append) @compileError("LanguageModelImpl declares no call_append: LanguageModel.append is not implemented");

        return try LanguageModelImpl.call_append(instance, input, options);
    }

    pub fn call_measureContextUsage(instance: *runtime.Instance, input: LanguageModelPrompt, options: webidl.Opt(LanguageModelPromptOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_measureContextUsage) @compileError("LanguageModelImpl declares no call_measureContextUsage: LanguageModel.measureContextUsage is not implemented");

        return try LanguageModelImpl.call_measureContextUsage(instance, input, options);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_oncontextoverflow", "set_onquotaoverflow" };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_measureInputUsage",
        "call_clone",
        "call_static_availability",
        "call_prompt",
        "call_static_params",
        "call_static_create",
        "call_append",
        "call_measureContextUsage",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_contextUsage = false, // LanguageModelImpl.get_contextUsage is a NotImplemented stub
        .get_contextWindow = false, // LanguageModelImpl.get_contextWindow is a NotImplemented stub
        .get_oncontextoverflow = true,
        .set_oncontextoverflow = true,
        .get_inputUsage = false, // LanguageModelImpl.get_inputUsage is a NotImplemented stub
        .get_inputQuota = false, // LanguageModelImpl.get_inputQuota is a NotImplemented stub
        .get_onquotaoverflow = true,
        .set_onquotaoverflow = true,
        .get_topK = false, // LanguageModelImpl.get_topK is a NotImplemented stub
        .get_temperature = false, // LanguageModelImpl.get_temperature is a NotImplemented stub
        .get_samplingMode = false, // LanguageModelImpl.get_samplingMode is a NotImplemented stub
        .call_measureInputUsage = false, // LanguageModelImpl.call_measureInputUsage is a NotImplemented stub
        .call_clone = false, // LanguageModelImpl.call_clone is a NotImplemented stub
        .call_destroy = mixins.DestroyableModel.implemented.call_destroy,
        .call_static_availability = false, // LanguageModelImpl.call_static_availability is a NotImplemented stub
        .call_prompt = false, // LanguageModelImpl.call_prompt is a NotImplemented stub
        .call_static_params = false, // LanguageModelImpl.call_static_params is a NotImplemented stub
        .call_promptStreaming = false, // LanguageModelImpl.call_promptStreaming is a NotImplemented stub
        .call_static_create = false, // LanguageModelImpl.call_static_create is a NotImplemented stub
        .call_append = false, // LanguageModelImpl.call_append is a NotImplemented stub
        .call_measureContextUsage = false, // LanguageModelImpl.call_measureContextUsage is a NotImplemented stub
    };
};
