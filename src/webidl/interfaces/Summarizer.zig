//! Generated from: writing-assistance-apis.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SummarizerImpl = @import("impls").Summarizer;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DestroyableModel = @import("mixins").DestroyableModel;
const Availability = @import("enums").Availability;
const SummarizerCreateOptions = @import("dictionaries").SummarizerCreateOptions;
const SummarizerLength = @import("enums").SummarizerLength;
const PerformancePreference = @import("enums").PerformancePreference;
const ReadableStream = @import("interfaces").ReadableStream;
const SummarizerSummarizeOptions = @import("dictionaries").SummarizerSummarizeOptions;
const SummarizerType = @import("enums").SummarizerType;
const SummarizerCreateCoreOptions = @import("dictionaries").SummarizerCreateCoreOptions;
const SummarizerFormat = @import("enums").SummarizerFormat;
const DOMString = @import("typedefs").DOMString;

pub const Summarizer = struct {
    pub const Meta = struct {
        pub const name = "Summarizer";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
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
        pub const properties = webidl.exposure.attributes("Summarizer", implemented, .{
            .{ "sharedContext", "get_sharedContext", null },
            .{ "type", "get_type", null },
            .{ "format", "get_format", null },
            .{ "length", "get_length", null },
            .{ "preference", "get_preference", null },
            .{ "expectedInputLanguages", "get_expectedInputLanguages", null },
            .{ "expectedContextLanguages", "get_expectedContextLanguages", null },
            .{ "outputLanguage", "get_outputLanguage", null },
            .{ "inputQuota", "get_inputQuota", null },
        });

        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and
        /// the binding gives each isolated world a frozen array of its own.
        pub const frozen_array_attributes = .{
            "expectedInputLanguages",
            "expectedContextLanguages",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "summarize", "call_summarize", 1 },
            .{ "summarizeStreaming", "call_summarizeStreaming", 1 },
            .{ "measureInputUsage", "call_measureInputUsage", 1 },
            .{ "destroy", "call_destroy", 0 },
        });

        /// Static method binding hints for V8Interface (JS name, Zig function name, arity)
        pub const static_methods = webidl.exposure.operations(implemented, .{
            .{ "create", "call_static_create", 0 },
            .{ "availability", "call_static_availability", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "create",
            "availability",
            "summarize",
            "summarizeStreaming",
            "measureInputUsage",
            "destroy",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("Summarizer", implemented, .{
            .{ "sharedContext", "get_sharedContext", null },
            .{ "type", "get_type", null },
            .{ "format", "get_format", null },
            .{ "length", "get_length", null },
            .{ "preference", "get_preference", null },
            .{ "expectedInputLanguages", "get_expectedInputLanguages", null },
            .{ "expectedContextLanguages", "get_expectedContextLanguages", null },
            .{ "outputLanguage", "get_outputLanguage", null },
            .{ "inputQuota", "get_inputQuota", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("Summarizer", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*SummarizerImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_expectedContextLanguages = if (implemented.get_expectedContextLanguages) &get_expectedContextLanguages else null,
        .get_expectedInputLanguages = if (implemented.get_expectedInputLanguages) &get_expectedInputLanguages else null,
        .get_format = if (implemented.get_format) &get_format else null,
        .get_inputQuota = if (implemented.get_inputQuota) &get_inputQuota else null,
        .get_length = if (implemented.get_length) &get_length else null,
        .get_outputLanguage = if (implemented.get_outputLanguage) &get_outputLanguage else null,
        .get_preference = if (implemented.get_preference) &get_preference else null,
        .get_sharedContext = if (implemented.get_sharedContext) &get_sharedContext else null,
        .get_type = if (implemented.get_type) &get_type else null,

        .call_destroy = if (implemented.call_destroy) &call_destroy else null,
        .call_measureInputUsage = if (implemented.call_measureInputUsage) &call_measureInputUsage else null,
        .call_summarize = if (implemented.call_summarize) &call_summarize else null,
        .call_summarizeStreaming = if (implemented.call_summarizeStreaming) &call_summarizeStreaming else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("Summarizer has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(SummarizerImpl, "init") and @hasDecl(SummarizerImpl, "initOwn")) @compileError("SummarizerImpl defines both init and initOwn");
        if (comptime @hasDecl(SummarizerImpl, "init")) return SummarizerImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(SummarizerImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try SummarizerImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(SummarizerImpl, "init")) return false;
        if (comptime @hasDecl(SummarizerImpl, "construction_args")) {
            inline for (SummarizerImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(SummarizerImpl, "deinit") and @hasDecl(SummarizerImpl, "deinitOwn")) @compileError("SummarizerImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(SummarizerImpl, "deinit")) return SummarizerImpl.deinit(instance);
        if (comptime @hasDecl(SummarizerImpl, "deinitOwn")) SummarizerImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "Summarizer")) {
            if (comptime @hasDecl(impls.Summarizer, "installHooks")) impls.Summarizer.installHooks();
        }
    }

    pub fn get_sharedContext(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_sharedContext) @compileError("SummarizerImpl declares no get_sharedContext: Summarizer.sharedContext is not implemented");
        return try SummarizerImpl.get_sharedContext(instance);
    }

    pub fn get_type(instance: *runtime.Instance) anyerror!SummarizerType {
        if (comptime !implemented.get_type) @compileError("SummarizerImpl declares no get_type: Summarizer.type is not implemented");
        return try SummarizerImpl.get_type(instance);
    }

    pub fn get_format(instance: *runtime.Instance) anyerror!SummarizerFormat {
        if (comptime !implemented.get_format) @compileError("SummarizerImpl declares no get_format: Summarizer.format is not implemented");
        return try SummarizerImpl.get_format(instance);
    }

    pub fn get_length(instance: *runtime.Instance) anyerror!SummarizerLength {
        if (comptime !implemented.get_length) @compileError("SummarizerImpl declares no get_length: Summarizer.length is not implemented");
        return try SummarizerImpl.get_length(instance);
    }

    pub fn get_preference(instance: *runtime.Instance) anyerror!PerformancePreference {
        if (comptime !implemented.get_preference) @compileError("SummarizerImpl declares no get_preference: Summarizer.preference is not implemented");
        return try SummarizerImpl.get_preference(instance);
    }

    pub fn get_expectedInputLanguages(instance: *runtime.Instance) anyerror!?runtime.JSValue {
        if (comptime !implemented.get_expectedInputLanguages) @compileError("SummarizerImpl declares no get_expectedInputLanguages: Summarizer.expectedInputLanguages is not implemented");
        return try SummarizerImpl.get_expectedInputLanguages(instance);
    }

    pub fn get_expectedContextLanguages(instance: *runtime.Instance) anyerror!?runtime.JSValue {
        if (comptime !implemented.get_expectedContextLanguages) @compileError("SummarizerImpl declares no get_expectedContextLanguages: Summarizer.expectedContextLanguages is not implemented");
        return try SummarizerImpl.get_expectedContextLanguages(instance);
    }

    pub fn get_outputLanguage(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_outputLanguage) @compileError("SummarizerImpl declares no get_outputLanguage: Summarizer.outputLanguage is not implemented");
        return try SummarizerImpl.get_outputLanguage(instance);
    }

    pub fn get_inputQuota(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_inputQuota) @compileError("SummarizerImpl declares no get_inputQuota: Summarizer.inputQuota is not implemented");
        return try SummarizerImpl.get_inputQuota(instance);
    }

    pub fn call_measureInputUsage(instance: *runtime.Instance, input: runtime.DOMString, options: webidl.Opt(SummarizerSummarizeOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_measureInputUsage) @compileError("SummarizerImpl declares no call_measureInputUsage: Summarizer.measureInputUsage is not implemented");

        return try SummarizerImpl.call_measureInputUsage(instance, input, options);
    }

    pub const call_destroy = mixins.DestroyableModel.call_destroy;

    pub fn call_summarizeStreaming(instance: *runtime.Instance, input: runtime.DOMString, options: webidl.Opt(SummarizerSummarizeOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_summarizeStreaming) @compileError("SummarizerImpl declares no call_summarizeStreaming: Summarizer.summarizeStreaming is not implemented");

        return try SummarizerImpl.call_summarizeStreaming(instance, input, options);
    }

    pub fn call_static_create(instance: *runtime.Instance, options: webidl.Opt(SummarizerCreateOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_static_create) @compileError("SummarizerImpl declares no call_static_create: Summarizer.create is not implemented");

        return try SummarizerImpl.call_static_create(instance, options);
    }

    pub fn call_static_availability(instance: *runtime.Instance, options: webidl.Opt(SummarizerCreateCoreOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_static_availability) @compileError("SummarizerImpl declares no call_static_availability: Summarizer.availability is not implemented");

        return try SummarizerImpl.call_static_availability(instance, options);
    }

    pub fn call_summarize(instance: *runtime.Instance, input: runtime.DOMString, options: webidl.Opt(SummarizerSummarizeOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_summarize) @compileError("SummarizerImpl declares no call_summarize: Summarizer.summarize is not implemented");

        return try SummarizerImpl.call_summarize(instance, input, options);
    }

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_measureInputUsage",
        "call_static_create",
        "call_static_availability",
        "call_summarize",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_sharedContext = false, // SummarizerImpl.get_sharedContext is a NotImplemented stub
        .get_type = false, // SummarizerImpl.get_type is a NotImplemented stub
        .get_format = false, // SummarizerImpl.get_format is a NotImplemented stub
        .get_length = false, // SummarizerImpl.get_length is a NotImplemented stub
        .get_preference = false, // SummarizerImpl.get_preference is a NotImplemented stub
        .get_expectedInputLanguages = @hasDecl(SummarizerImpl, "get_expectedInputLanguages"),
        .get_expectedContextLanguages = @hasDecl(SummarizerImpl, "get_expectedContextLanguages"),
        .get_outputLanguage = @hasDecl(SummarizerImpl, "get_outputLanguage"),
        .get_inputQuota = false, // SummarizerImpl.get_inputQuota is a NotImplemented stub
        .call_measureInputUsage = false, // SummarizerImpl.call_measureInputUsage is a NotImplemented stub
        .call_destroy = mixins.DestroyableModel.implemented.call_destroy,
        .call_summarizeStreaming = false, // SummarizerImpl.call_summarizeStreaming is a NotImplemented stub
        .call_static_create = false, // SummarizerImpl.call_static_create is a NotImplemented stub
        .call_static_availability = false, // SummarizerImpl.call_static_availability is a NotImplemented stub
        .call_summarize = false, // SummarizerImpl.call_summarize is a NotImplemented stub
    };
};
