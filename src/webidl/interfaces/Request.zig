//! Generated from: fetch.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const RequestImpl = @import("impls").Request;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Body = @import("mixins").Body;
const RequestDestination = @import("enums").RequestDestination;
const RequestCredentials = @import("enums").RequestCredentials;
const ByteString = @import("typedefs").ByteString;
const RequestMode = @import("enums").RequestMode;
const RequestInfo = @import("typedefs").RequestInfo;
const Blob = @import("interfaces").Blob;
const ReferrerPolicy = @import("enums").ReferrerPolicy;
const RequestInit = @import("dictionaries").RequestInit;
const RequestRedirect = @import("enums").RequestRedirect;
const USVString = @import("typedefs").USVString;
const RequestDuplex = @import("enums").RequestDuplex;
const RequestCache = @import("enums").RequestCache;
const IPAddressSpace = @import("enums").IPAddressSpace;
const ReadableStream = @import("interfaces").ReadableStream;
const AbortSignal = @import("interfaces").AbortSignal;
const FormData = @import("interfaces").FormData;
const DOMString = @import("typedefs").DOMString;
const Headers = @import("interfaces").Headers;

pub const Request = struct {
    pub const Meta = struct {
        pub const name = "Request";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{
            Body,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("Request", implemented, .{
            .{ "method", "get_method", null },
            .{ "url", "get_url", null },
            .{ "headers", "get_headers", null },
            .{ "destination", "get_destination", null },
            .{ "referrer", "get_referrer", null },
            .{ "referrerPolicy", "get_referrerPolicy", null },
            .{ "mode", "get_mode", null },
            .{ "credentials", "get_credentials", null },
            .{ "cache", "get_cache", null },
            .{ "redirect", "get_redirect", null },
            .{ "integrity", "get_integrity", null },
            .{ "keepalive", "get_keepalive", null },
            .{ "isReloadNavigation", "get_isReloadNavigation", null },
            .{ "isHistoryNavigation", "get_isHistoryNavigation", null },
            .{ "signal", "get_signal", null },
            .{ "duplex", "get_duplex", null },
            .{ "targetAddressSpace", "get_targetAddressSpace", null },
            .{ "body", "get_body", null },
            .{ "bodyUsed", "get_bodyUsed", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "headers",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "clone", "call_clone", 0 },
            .{ "arrayBuffer", "call_arrayBuffer", 0 },
            .{ "blob", "call_blob", 0 },
            .{ "bytes", "call_bytes", 0 },
            .{ "formData", "call_formData", 0 },
            .{ "json", "call_json", 0 },
            .{ "text", "call_text", 0 },
            .{ "textStream", "call_textStream", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "clone",
            "arrayBuffer",
            "blob",
            "bytes",
            "formData",
            "json",
            "text",
            "textStream",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("Request", implemented, .{
            .{ "method", "get_method", null },
            .{ "url", "get_url", null },
            .{ "headers", "get_headers", null },
            .{ "destination", "get_destination", null },
            .{ "referrer", "get_referrer", null },
            .{ "referrerPolicy", "get_referrerPolicy", null },
            .{ "mode", "get_mode", null },
            .{ "credentials", "get_credentials", null },
            .{ "cache", "get_cache", null },
            .{ "redirect", "get_redirect", null },
            .{ "integrity", "get_integrity", null },
            .{ "keepalive", "get_keepalive", null },
            .{ "isReloadNavigation", "get_isReloadNavigation", null },
            .{ "isHistoryNavigation", "get_isHistoryNavigation", null },
            .{ "signal", "get_signal", null },
            .{ "duplex", "get_duplex", null },
            .{ "targetAddressSpace", "get_targetAddressSpace", null },
            .{ "body", "get_body", null },
            .{ "bodyUsed", "get_bodyUsed", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("Request", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            signal: *runtime.Instance = undefined,
            body: ?*runtime.Instance = null,
            cached_headers: ?*runtime.Instance = null,
            _internal: ?*RequestImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_body = if (implemented.get_body) &get_body else null,
        .get_bodyUsed = if (implemented.get_bodyUsed) &get_bodyUsed else null,
        .get_cache = if (implemented.get_cache) &get_cache else null,
        .get_credentials = if (implemented.get_credentials) &get_credentials else null,
        .get_destination = if (implemented.get_destination) &get_destination else null,
        .get_duplex = if (implemented.get_duplex) &get_duplex else null,
        .get_headers = if (implemented.get_headers) &get_headers else null,
        .get_integrity = if (implemented.get_integrity) &get_integrity else null,
        .get_isHistoryNavigation = if (implemented.get_isHistoryNavigation) &get_isHistoryNavigation else null,
        .get_isReloadNavigation = if (implemented.get_isReloadNavigation) &get_isReloadNavigation else null,
        .get_keepalive = if (implemented.get_keepalive) &get_keepalive else null,
        .get_method = if (implemented.get_method) &get_method else null,
        .get_mode = if (implemented.get_mode) &get_mode else null,
        .get_redirect = if (implemented.get_redirect) &get_redirect else null,
        .get_referrer = if (implemented.get_referrer) &get_referrer else null,
        .get_referrerPolicy = if (implemented.get_referrerPolicy) &get_referrerPolicy else null,
        .get_signal = if (implemented.get_signal) &get_signal else null,
        .get_targetAddressSpace = if (implemented.get_targetAddressSpace) &get_targetAddressSpace else null,
        .get_url = if (implemented.get_url) &get_url else null,

        .call_arrayBuffer = if (implemented.call_arrayBuffer) &call_arrayBuffer else null,
        .call_blob = if (implemented.call_blob) &call_blob else null,
        .call_bytes = if (implemented.call_bytes) &call_bytes else null,
        .call_clone = if (implemented.call_clone) &call_clone else null,
        .call_formData = if (implemented.call_formData) &call_formData else null,
        .call_json = if (implemented.call_json) &call_json else null,
        .call_text = if (implemented.call_text) &call_text else null,
        .call_textStream = if (implemented.call_textStream) &call_textStream else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("Request has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(RequestImpl, "init") and @hasDecl(RequestImpl, "initOwn")) @compileError("RequestImpl defines both init and initOwn");
        if (comptime @hasDecl(RequestImpl, "init")) return RequestImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(RequestImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try RequestImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(RequestImpl, "init")) return false;
        if (comptime @hasDecl(RequestImpl, "construction_args")) {
            inline for (RequestImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(RequestImpl, "deinit") and @hasDecl(RequestImpl, "deinitOwn")) @compileError("RequestImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(RequestImpl, "deinit")) return RequestImpl.deinit(instance);
        if (comptime @hasDecl(RequestImpl, "deinitOwn")) RequestImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "Request")) {
            if (comptime @hasDecl(impls.Request, "installHooks")) impls.Request.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, input: RequestInfo, init_data: webidl.Opt(RequestInit)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("RequestImpl declares no call_constructor: Request's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(RequestImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try RequestImpl.call_constructor(instance, input, init_data);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try RequestImpl.call_constructor(ctx, input, init_data);
        }
    }

    pub fn get_method(instance: *runtime.Instance) anyerror!runtime.ByteString {
        if (comptime !implemented.get_method) @compileError("RequestImpl declares no get_method: Request.method is not implemented");
        return try RequestImpl.get_method(instance);
    }

    pub fn get_url(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_url) @compileError("RequestImpl declares no get_url: Request.url is not implemented");
        return try RequestImpl.get_url(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_headers(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_headers) @compileError("RequestImpl declares no get_headers: Request.headers is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_headers) |cached| {
            return cached;
        }
        const value = try RequestImpl.get_headers(instance);
        try @import("dom").same_object_cache.made(instance, value, "headers", .per_miss);
        state.own.cached_headers = value;
        return value;
    }

    pub fn get_destination(instance: *runtime.Instance) anyerror!RequestDestination {
        if (comptime !implemented.get_destination) @compileError("RequestImpl declares no get_destination: Request.destination is not implemented");
        return try RequestImpl.get_destination(instance);
    }

    pub fn get_referrer(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_referrer) @compileError("RequestImpl declares no get_referrer: Request.referrer is not implemented");
        return try RequestImpl.get_referrer(instance);
    }

    pub fn get_referrerPolicy(instance: *runtime.Instance) anyerror!ReferrerPolicy {
        if (comptime !implemented.get_referrerPolicy) @compileError("RequestImpl declares no get_referrerPolicy: Request.referrerPolicy is not implemented");
        return try RequestImpl.get_referrerPolicy(instance);
    }

    pub fn get_mode(instance: *runtime.Instance) anyerror!RequestMode {
        if (comptime !implemented.get_mode) @compileError("RequestImpl declares no get_mode: Request.mode is not implemented");
        return try RequestImpl.get_mode(instance);
    }

    pub fn get_credentials(instance: *runtime.Instance) anyerror!RequestCredentials {
        if (comptime !implemented.get_credentials) @compileError("RequestImpl declares no get_credentials: Request.credentials is not implemented");
        return try RequestImpl.get_credentials(instance);
    }

    pub fn get_cache(instance: *runtime.Instance) anyerror!RequestCache {
        if (comptime !implemented.get_cache) @compileError("RequestImpl declares no get_cache: Request.cache is not implemented");
        return try RequestImpl.get_cache(instance);
    }

    pub fn get_redirect(instance: *runtime.Instance) anyerror!RequestRedirect {
        if (comptime !implemented.get_redirect) @compileError("RequestImpl declares no get_redirect: Request.redirect is not implemented");
        return try RequestImpl.get_redirect(instance);
    }

    pub fn get_integrity(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_integrity) @compileError("RequestImpl declares no get_integrity: Request.integrity is not implemented");
        return try RequestImpl.get_integrity(instance);
    }

    pub fn get_keepalive(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_keepalive) @compileError("RequestImpl declares no get_keepalive: Request.keepalive is not implemented");
        return try RequestImpl.get_keepalive(instance);
    }

    pub fn get_isReloadNavigation(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_isReloadNavigation) @compileError("RequestImpl declares no get_isReloadNavigation: Request.isReloadNavigation is not implemented");
        return try RequestImpl.get_isReloadNavigation(instance);
    }

    pub fn get_isHistoryNavigation(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_isHistoryNavigation) @compileError("RequestImpl declares no get_isHistoryNavigation: Request.isHistoryNavigation is not implemented");
        return try RequestImpl.get_isHistoryNavigation(instance);
    }

    pub fn get_signal(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_signal) @compileError("RequestImpl declares no get_signal: Request.signal is not implemented");
        return try RequestImpl.get_signal(instance);
    }

    pub fn get_duplex(instance: *runtime.Instance) anyerror!RequestDuplex {
        if (comptime !implemented.get_duplex) @compileError("RequestImpl declares no get_duplex: Request.duplex is not implemented");
        return try RequestImpl.get_duplex(instance);
    }

    pub fn get_targetAddressSpace(instance: *runtime.Instance) anyerror!IPAddressSpace {
        if (comptime !implemented.get_targetAddressSpace) @compileError("RequestImpl declares no get_targetAddressSpace: Request.targetAddressSpace is not implemented");
        return try RequestImpl.get_targetAddressSpace(instance);
    }

    pub const get_body = mixins.Body.get_body;

    pub const get_bodyUsed = mixins.Body.get_bodyUsed;

    pub const call_arrayBuffer = mixins.Body.call_arrayBuffer;

    pub const call_json = mixins.Body.call_json;

    pub const call_text = mixins.Body.call_text;

    pub const call_blob = mixins.Body.call_blob;

    pub const call_bytes = mixins.Body.call_bytes;

    pub const call_textStream = mixins.Body.call_textStream;

    pub const call_formData = mixins.Body.call_formData;

    /// Extended attributes: [NewObject]
    pub fn call_clone(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_clone) @compileError("RequestImpl declares no call_clone: Request.clone is not implemented");
        // [NewObject] - Caller owns the returned object
        return try RequestImpl.call_clone(instance);
    }

    /// WebIDL ByteString results: each byte becomes the code unit of its value.
    pub const byte_string_returns = .{
        "get_method",
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_arrayBuffer",
        "call_json",
        "call_text",
        "call_blob",
        "call_bytes",
        "call_formData",
    };

    /// WebIDL [NewObject] operations: a new platform object per call, which
    /// the binding frees itself when it cannot wrap it.
    pub const new_object_operations = .{
        "call_textStream",
        "call_clone",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_method = @hasDecl(RequestImpl, "get_method"),
        .get_url = @hasDecl(RequestImpl, "get_url"),
        .get_headers = @hasDecl(RequestImpl, "get_headers"),
        .get_destination = @hasDecl(RequestImpl, "get_destination"),
        .get_referrer = @hasDecl(RequestImpl, "get_referrer"),
        .get_referrerPolicy = @hasDecl(RequestImpl, "get_referrerPolicy"),
        .get_mode = @hasDecl(RequestImpl, "get_mode"),
        .get_credentials = @hasDecl(RequestImpl, "get_credentials"),
        .get_cache = @hasDecl(RequestImpl, "get_cache"),
        .get_redirect = @hasDecl(RequestImpl, "get_redirect"),
        .get_integrity = @hasDecl(RequestImpl, "get_integrity"),
        .get_keepalive = @hasDecl(RequestImpl, "get_keepalive"),
        .get_isReloadNavigation = @hasDecl(RequestImpl, "get_isReloadNavigation"),
        .get_isHistoryNavigation = @hasDecl(RequestImpl, "get_isHistoryNavigation"),
        .get_signal = @hasDecl(RequestImpl, "get_signal"),
        .get_duplex = @hasDecl(RequestImpl, "get_duplex"),
        .get_targetAddressSpace = @hasDecl(RequestImpl, "get_targetAddressSpace"),
        .get_body = mixins.Body.implemented.get_body,
        .get_bodyUsed = mixins.Body.implemented.get_bodyUsed,
        .call_arrayBuffer = mixins.Body.implemented.call_arrayBuffer,
        .call_json = mixins.Body.implemented.call_json,
        .call_text = mixins.Body.implemented.call_text,
        .call_blob = mixins.Body.implemented.call_blob,
        .call_bytes = mixins.Body.implemented.call_bytes,
        .call_textStream = mixins.Body.implemented.call_textStream,
        .call_formData = mixins.Body.implemented.call_formData,
        .call_clone = @hasDecl(RequestImpl, "call_clone"),
        .call_constructor = @hasDecl(RequestImpl, "call_constructor"),
    };
};
