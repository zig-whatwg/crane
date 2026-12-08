//! Generated from: writing-assistance-apis.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const RewriterImpl = @import("impls").Rewriter;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DestroyableModel = @import("mixins").DestroyableModel;
const Availability = @import("enums").Availability;
const RewriterTone = @import("enums").RewriterTone;
const ReadableStream = @import("interfaces").ReadableStream;
const RewriterFormat = @import("enums").RewriterFormat;
const RewriterCreateCoreOptions = @import("dictionaries").RewriterCreateCoreOptions;
const RewriterRewriteOptions = @import("dictionaries").RewriterRewriteOptions;
const RewriterLength = @import("enums").RewriterLength;
const DOMString = @import("typedefs").DOMString;
const RewriterCreateOptions = @import("dictionaries").RewriterCreateOptions;

pub const Rewriter = struct {
    pub const Meta = struct {
        pub const name = "Rewriter";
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

        /// Globals with no interface object for this interface (golden rule 2:
        /// src/webidl/codegen/interface_object_removals.zig); "*" is every global.
        pub const no_interface_object_in = .{"*"};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("Rewriter", implemented, .{
            .{ "sharedContext", "get_sharedContext", null },
            .{ "tone", "get_tone", null },
            .{ "format", "get_format", null },
            .{ "length", "get_length", null },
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
            .{ "rewrite", "call_rewrite", 1 },
            .{ "rewriteStreaming", "call_rewriteStreaming", 1 },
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
            "rewrite",
            "rewriteStreaming",
            "measureInputUsage",
            "destroy",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("Rewriter", implemented, .{
            .{ "sharedContext", "get_sharedContext", null },
            .{ "tone", "get_tone", null },
            .{ "format", "get_format", null },
            .{ "length", "get_length", null },
            .{ "expectedInputLanguages", "get_expectedInputLanguages", null },
            .{ "expectedContextLanguages", "get_expectedContextLanguages", null },
            .{ "outputLanguage", "get_outputLanguage", null },
            .{ "inputQuota", "get_inputQuota", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("Rewriter", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*RewriterImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_expectedContextLanguages = if (implemented.get_expectedContextLanguages) &get_expectedContextLanguages else null,
        .get_expectedInputLanguages = if (implemented.get_expectedInputLanguages) &get_expectedInputLanguages else null,
        .get_format = if (implemented.get_format) &get_format else null,
        .get_inputQuota = if (implemented.get_inputQuota) &get_inputQuota else null,
        .get_length = if (implemented.get_length) &get_length else null,
        .get_outputLanguage = if (implemented.get_outputLanguage) &get_outputLanguage else null,
        .get_sharedContext = if (implemented.get_sharedContext) &get_sharedContext else null,
        .get_tone = if (implemented.get_tone) &get_tone else null,

        .call_destroy = if (implemented.call_destroy) &call_destroy else null,
        .call_measureInputUsage = if (implemented.call_measureInputUsage) &call_measureInputUsage else null,
        .call_rewrite = if (implemented.call_rewrite) &call_rewrite else null,
        .call_rewriteStreaming = if (implemented.call_rewriteStreaming) &call_rewriteStreaming else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("Rewriter has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(RewriterImpl, "init") and @hasDecl(RewriterImpl, "initOwn")) @compileError("RewriterImpl defines both init and initOwn");
        if (comptime @hasDecl(RewriterImpl, "init")) return RewriterImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(RewriterImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try RewriterImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(RewriterImpl, "init")) return false;
        if (comptime @hasDecl(RewriterImpl, "construction_args")) {
            inline for (RewriterImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(RewriterImpl, "deinit") and @hasDecl(RewriterImpl, "deinitOwn")) @compileError("RewriterImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(RewriterImpl, "deinit")) return RewriterImpl.deinit(instance);
        if (comptime @hasDecl(RewriterImpl, "deinitOwn")) RewriterImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "Rewriter")) {
            if (comptime @hasDecl(impls.Rewriter, "installHooks")) impls.Rewriter.installHooks();
        }
    }

    pub fn get_sharedContext(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_sharedContext) @compileError("RewriterImpl declares no get_sharedContext: Rewriter.sharedContext is not implemented");
        return try RewriterImpl.get_sharedContext(instance);
    }

    pub fn get_tone(instance: *runtime.Instance) anyerror!RewriterTone {
        if (comptime !implemented.get_tone) @compileError("RewriterImpl declares no get_tone: Rewriter.tone is not implemented");
        return try RewriterImpl.get_tone(instance);
    }

    pub fn get_format(instance: *runtime.Instance) anyerror!RewriterFormat {
        if (comptime !implemented.get_format) @compileError("RewriterImpl declares no get_format: Rewriter.format is not implemented");
        return try RewriterImpl.get_format(instance);
    }

    pub fn get_length(instance: *runtime.Instance) anyerror!RewriterLength {
        if (comptime !implemented.get_length) @compileError("RewriterImpl declares no get_length: Rewriter.length is not implemented");
        return try RewriterImpl.get_length(instance);
    }

    pub fn get_expectedInputLanguages(instance: *runtime.Instance) anyerror!?runtime.JSValue {
        if (comptime !implemented.get_expectedInputLanguages) @compileError("RewriterImpl declares no get_expectedInputLanguages: Rewriter.expectedInputLanguages is not implemented");
        return try RewriterImpl.get_expectedInputLanguages(instance);
    }

    pub fn get_expectedContextLanguages(instance: *runtime.Instance) anyerror!?runtime.JSValue {
        if (comptime !implemented.get_expectedContextLanguages) @compileError("RewriterImpl declares no get_expectedContextLanguages: Rewriter.expectedContextLanguages is not implemented");
        return try RewriterImpl.get_expectedContextLanguages(instance);
    }

    pub fn get_outputLanguage(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_outputLanguage) @compileError("RewriterImpl declares no get_outputLanguage: Rewriter.outputLanguage is not implemented");
        return try RewriterImpl.get_outputLanguage(instance);
    }

    pub fn get_inputQuota(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_inputQuota) @compileError("RewriterImpl declares no get_inputQuota: Rewriter.inputQuota is not implemented");
        return try RewriterImpl.get_inputQuota(instance);
    }

    pub fn call_rewriteStreaming(instance: *runtime.Instance, input: runtime.DOMString, options: webidl.Opt(RewriterRewriteOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_rewriteStreaming) @compileError("RewriterImpl declares no call_rewriteStreaming: Rewriter.rewriteStreaming is not implemented");

        return try RewriterImpl.call_rewriteStreaming(instance, input, options);
    }

    pub fn call_measureInputUsage(instance: *runtime.Instance, input: runtime.DOMString, options: webidl.Opt(RewriterRewriteOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_measureInputUsage) @compileError("RewriterImpl declares no call_measureInputUsage: Rewriter.measureInputUsage is not implemented");

        return try RewriterImpl.call_measureInputUsage(instance, input, options);
    }

    pub const call_destroy = mixins.DestroyableModel.call_destroy;

    pub fn call_static_create(instance: *runtime.Instance, options: webidl.Opt(RewriterCreateOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_static_create) @compileError("RewriterImpl declares no call_static_create: Rewriter.create is not implemented");

        return try RewriterImpl.call_static_create(instance, options);
    }

    pub fn call_static_availability(instance: *runtime.Instance, options: webidl.Opt(RewriterCreateCoreOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_static_availability) @compileError("RewriterImpl declares no call_static_availability: Rewriter.availability is not implemented");

        return try RewriterImpl.call_static_availability(instance, options);
    }

    pub fn call_rewrite(instance: *runtime.Instance, input: runtime.DOMString, options: webidl.Opt(RewriterRewriteOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_rewrite) @compileError("RewriterImpl declares no call_rewrite: Rewriter.rewrite is not implemented");

        return try RewriterImpl.call_rewrite(instance, input, options);
    }

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_measureInputUsage",
        "call_static_create",
        "call_static_availability",
        "call_rewrite",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_sharedContext = false, // RewriterImpl.get_sharedContext is a NotImplemented stub
        .get_tone = false, // RewriterImpl.get_tone is a NotImplemented stub
        .get_format = false, // RewriterImpl.get_format is a NotImplemented stub
        .get_length = false, // RewriterImpl.get_length is a NotImplemented stub
        .get_expectedInputLanguages = @hasDecl(RewriterImpl, "get_expectedInputLanguages"),
        .get_expectedContextLanguages = @hasDecl(RewriterImpl, "get_expectedContextLanguages"),
        .get_outputLanguage = @hasDecl(RewriterImpl, "get_outputLanguage"),
        .get_inputQuota = false, // RewriterImpl.get_inputQuota is a NotImplemented stub
        .call_rewriteStreaming = false, // RewriterImpl.call_rewriteStreaming is a NotImplemented stub
        .call_measureInputUsage = false, // RewriterImpl.call_measureInputUsage is a NotImplemented stub
        .call_destroy = mixins.DestroyableModel.implemented.call_destroy,
        .call_static_create = false, // RewriterImpl.call_static_create is a NotImplemented stub
        .call_static_availability = false, // RewriterImpl.call_static_availability is a NotImplemented stub
        .call_rewrite = false, // RewriterImpl.call_rewrite is a NotImplemented stub
    };
};
