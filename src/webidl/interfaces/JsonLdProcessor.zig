//! Generated from: json-ld-api.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const JsonLdProcessorImpl = @import("impls").JsonLdProcessor;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const RdfDataset = @import("interfaces").RdfDataset;
const JsonLdOptions = @import("dictionaries").JsonLdOptions;
const JsonLdInput = @import("typedefs").JsonLdInput;
const JsonLdRecord = @import("typedefs").JsonLdRecord;
const JsonLdContext = @import("typedefs").JsonLdContext;

pub const JsonLdProcessor = struct {
    pub const Meta = struct {
        pub const name = "JsonLdProcessor";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "JsonLd" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .JsonLd = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("JsonLdProcessor", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Static method binding hints for V8Interface (JS name, Zig function name, arity)
        pub const static_methods = webidl.exposure.operations(implemented, .{
            .{ "compact", "call_static_compact", 1 },
            .{ "expand", "call_static_expand", 1 },
            .{ "flatten", "call_static_flatten", 1 },
            .{ "fromRdf", "call_static_fromRdf", 1 },
            .{ "toRdf", "call_static_toRdf", 1 },
            .{ "frame", "call_static_frame", 2 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "compact",
            "expand",
            "flatten",
            "fromRdf",
            "toRdf",
            "frame",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("JsonLdProcessor", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("JsonLdProcessor", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
        /// Member-level [Exposed] overrides; unlisted members inherit the interface.
        pub const exposed_static_members = .{
            .{ "frame", .{"JsonLd"} },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*JsonLdProcessorImpl.InternalState = null,
        },
    );

    const delegates = .{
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
            if (comptime !takesConstructionArg(field_name)) @compileError("JsonLdProcessor has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(JsonLdProcessorImpl, "init") and @hasDecl(JsonLdProcessorImpl, "initOwn")) @compileError("JsonLdProcessorImpl defines both init and initOwn");
        if (comptime @hasDecl(JsonLdProcessorImpl, "init")) return JsonLdProcessorImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(JsonLdProcessorImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try JsonLdProcessorImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(JsonLdProcessorImpl, "init")) return false;
        if (comptime @hasDecl(JsonLdProcessorImpl, "construction_args")) {
            inline for (JsonLdProcessorImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(JsonLdProcessorImpl, "deinit") and @hasDecl(JsonLdProcessorImpl, "deinitOwn")) @compileError("JsonLdProcessorImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(JsonLdProcessorImpl, "deinit")) return JsonLdProcessorImpl.deinit(instance);
        if (comptime @hasDecl(JsonLdProcessorImpl, "deinitOwn")) JsonLdProcessorImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "JsonLdProcessor")) {
            if (comptime @hasDecl(impls.JsonLdProcessor, "installHooks")) impls.JsonLdProcessor.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("JsonLdProcessorImpl declares no call_constructor: JsonLdProcessor's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(JsonLdProcessorImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try JsonLdProcessorImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try JsonLdProcessorImpl.call_constructor(ctx);
        }
    }

    pub fn call_static_compact(instance: *runtime.Instance, input: JsonLdInput, context: webidl.Opt(JsonLdContext), options: webidl.Opt(JsonLdOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_static_compact) @compileError("JsonLdProcessorImpl declares no call_static_compact: JsonLdProcessor.compact is not implemented");

        return try JsonLdProcessorImpl.call_static_compact(instance, input, context, options);
    }

    pub fn call_static_fromRdf(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(JsonLdOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_static_fromRdf) @compileError("JsonLdProcessorImpl declares no call_static_fromRdf: JsonLdProcessor.fromRdf is not implemented");

        return try JsonLdProcessorImpl.call_static_fromRdf(instance, input, options);
    }

    pub fn call_static_toRdf(instance: *runtime.Instance, input: JsonLdInput, options: webidl.Opt(JsonLdOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_static_toRdf) @compileError("JsonLdProcessorImpl declares no call_static_toRdf: JsonLdProcessor.toRdf is not implemented");

        return try JsonLdProcessorImpl.call_static_toRdf(instance, input, options);
    }

    pub fn call_static_expand(instance: *runtime.Instance, input: JsonLdInput, options: webidl.Opt(JsonLdOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_static_expand) @compileError("JsonLdProcessorImpl declares no call_static_expand: JsonLdProcessor.expand is not implemented");

        return try JsonLdProcessorImpl.call_static_expand(instance, input, options);
    }

    /// Extended attributes: [Exposed=JsonLd]
    pub fn call_static_frame(instance: *runtime.Instance, input: JsonLdInput, frame: JsonLdInput, options: webidl.Opt(JsonLdOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_static_frame) @compileError("JsonLdProcessorImpl declares no call_static_frame: JsonLdProcessor.frame is not implemented");

        return try JsonLdProcessorImpl.call_static_frame(instance, input, frame, options);
    }

    pub fn call_static_flatten(instance: *runtime.Instance, input: JsonLdInput, context: webidl.Opt(JsonLdContext), options: webidl.Opt(JsonLdOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_static_flatten) @compileError("JsonLdProcessorImpl declares no call_static_flatten: JsonLdProcessor.flatten is not implemented");

        return try JsonLdProcessorImpl.call_static_flatten(instance, input, context, options);
    }

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_static_fromRdf", 0, "RdfDataset" },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_static_compact",
        "call_static_fromRdf",
        "call_static_toRdf",
        "call_static_expand",
        "call_static_frame",
        "call_static_flatten",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_static_compact = false, // JsonLdProcessorImpl.call_static_compact is a NotImplemented stub
        .call_static_fromRdf = false, // JsonLdProcessorImpl.call_static_fromRdf is a NotImplemented stub
        .call_static_toRdf = false, // JsonLdProcessorImpl.call_static_toRdf is a NotImplemented stub
        .call_static_expand = false, // JsonLdProcessorImpl.call_static_expand is a NotImplemented stub
        .call_static_frame = false, // JsonLdProcessorImpl.call_static_frame is a NotImplemented stub
        .call_static_flatten = false, // JsonLdProcessorImpl.call_static_flatten is a NotImplemented stub
        .call_constructor = @hasDecl(JsonLdProcessorImpl, "call_constructor"),
    };
};
