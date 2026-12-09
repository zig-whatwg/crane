//! Generated from: fetch.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const ResponseImpl = @import("impls").Response;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Body = @import("mixins").Body;
const ByteString = @import("typedefs").ByteString;
const Blob = @import("interfaces").Blob;
const ResponseType = @import("enums").ResponseType;
const USVString = @import("typedefs").USVString;
const ReadableStream = @import("interfaces").ReadableStream;
const BodyInit = @import("typedefs").BodyInit;
const ResponseInit = @import("dictionaries").ResponseInit;
const FormData = @import("interfaces").FormData;
const Headers = @import("interfaces").Headers;

pub const Response = struct {
    pub const Meta = struct {
        pub const name = "Response";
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
        pub const properties = webidl.exposure.attributes("Response", implemented, .{
            .{ "type", "get_type", null },
            .{ "url", "get_url", null },
            .{ "redirected", "get_redirected", null },
            .{ "status", "get_status", null },
            .{ "ok", "get_ok", null },
            .{ "statusText", "get_statusText", null },
            .{ "headers", "get_headers", null },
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

        /// Static method binding hints for V8Interface (JS name, Zig function name, arity)
        pub const static_methods = webidl.exposure.operations(implemented, .{
            .{ "error", "call_static_error", 0 },
            .{ "redirect", "call_static_redirect", 1 },
            .{ "json", "call_static_json", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "error",
            "redirect",
            "json",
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
        pub const eager_properties = webidl.exposure.attributes("Response", implemented, .{
            .{ "type", "get_type", null },
            .{ "url", "get_url", null },
            .{ "redirected", "get_redirected", null },
            .{ "status", "get_status", null },
            .{ "ok", "get_ok", null },
            .{ "statusText", "get_statusText", null },
            .{ "headers", "get_headers", null },
            .{ "body", "get_body", null },
            .{ "bodyUsed", "get_bodyUsed", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("Response", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            body: ?*runtime.Instance = null,
            cached_headers: ?*runtime.Instance = null,
            _internal: ?*ResponseImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_body = if (implemented.get_body) &get_body else null,
        .get_bodyUsed = if (implemented.get_bodyUsed) &get_bodyUsed else null,
        .get_headers = if (implemented.get_headers) &get_headers else null,
        .get_ok = if (implemented.get_ok) &get_ok else null,
        .get_redirected = if (implemented.get_redirected) &get_redirected else null,
        .get_status = if (implemented.get_status) &get_status else null,
        .get_statusText = if (implemented.get_statusText) &get_statusText else null,
        .get_type = if (implemented.get_type) &get_type else null,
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
            if (comptime !takesConstructionArg(field_name)) @compileError("Response has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(ResponseImpl, "init") and @hasDecl(ResponseImpl, "initOwn")) @compileError("ResponseImpl defines both init and initOwn");
        if (comptime @hasDecl(ResponseImpl, "init")) return ResponseImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(ResponseImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try ResponseImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(ResponseImpl, "init")) return false;
        if (comptime @hasDecl(ResponseImpl, "construction_args")) {
            inline for (ResponseImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(ResponseImpl, "deinit") and @hasDecl(ResponseImpl, "deinitOwn")) @compileError("ResponseImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(ResponseImpl, "deinit")) return ResponseImpl.deinit(instance);
        if (comptime @hasDecl(ResponseImpl, "deinitOwn")) ResponseImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "Response")) {
            if (comptime @hasDecl(impls.Response, "installHooks")) impls.Response.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, body: webidl.Opt(?BodyInit), init_data: webidl.Opt(ResponseInit)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("ResponseImpl declares no call_constructor: Response's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(ResponseImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try ResponseImpl.call_constructor(instance, body, init_data);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try ResponseImpl.call_constructor(ctx, body, init_data);
        }
    }

    pub fn get_type(instance: *runtime.Instance) anyerror!ResponseType {
        if (comptime !implemented.get_type) @compileError("ResponseImpl declares no get_type: Response.type is not implemented");
        return try ResponseImpl.get_type(instance);
    }

    pub fn get_url(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_url) @compileError("ResponseImpl declares no get_url: Response.url is not implemented");
        return try ResponseImpl.get_url(instance);
    }

    pub fn get_redirected(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_redirected) @compileError("ResponseImpl declares no get_redirected: Response.redirected is not implemented");
        return try ResponseImpl.get_redirected(instance);
    }

    pub fn get_status(instance: *runtime.Instance) anyerror!u16 {
        if (comptime !implemented.get_status) @compileError("ResponseImpl declares no get_status: Response.status is not implemented");
        return try ResponseImpl.get_status(instance);
    }

    pub fn get_ok(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_ok) @compileError("ResponseImpl declares no get_ok: Response.ok is not implemented");
        return try ResponseImpl.get_ok(instance);
    }

    pub fn get_statusText(instance: *runtime.Instance) anyerror!runtime.ByteString {
        if (comptime !implemented.get_statusText) @compileError("ResponseImpl declares no get_statusText: Response.statusText is not implemented");
        return try ResponseImpl.get_statusText(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_headers(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_headers) @compileError("ResponseImpl declares no get_headers: Response.headers is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_headers) |cached| {
            return cached;
        }
        const value = try ResponseImpl.get_headers(instance);
        try @import("dom").same_object_cache.made(instance, value, "headers", .per_miss);
        state.own.cached_headers = value;
        return value;
    }

    pub const get_body = mixins.Body.get_body;

    pub const get_bodyUsed = mixins.Body.get_bodyUsed;

    pub const call_arrayBuffer = mixins.Body.call_arrayBuffer;

    pub const call_json = mixins.Body.call_json;

    pub const call_text = mixins.Body.call_text;

    /// Extended attributes: [NewObject]
    pub fn call_static_json(instance: *runtime.Instance, data: runtime.JSValue, init_data: webidl.Opt(ResponseInit)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_static_json) @compileError("ResponseImpl declares no call_static_json: Response.json is not implemented");
        // [NewObject] - Caller owns the returned object

        return try ResponseImpl.call_static_json(instance, data, init_data);
    }

    pub const call_blob = mixins.Body.call_blob;

    /// Extended attributes: [NewObject]
    pub fn call_static_error(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_static_error) @compileError("ResponseImpl declares no call_static_error: Response.error is not implemented");
        // [NewObject] - Caller owns the returned object
        return try ResponseImpl.call_static_error(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_static_redirect(instance: *runtime.Instance, url: runtime.USVString, status: webidl.Opt(u16)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_static_redirect) @compileError("ResponseImpl declares no call_static_redirect: Response.redirect is not implemented");
        // [NewObject] - Caller owns the returned object

        return try ResponseImpl.call_static_redirect(instance, url, status);
    }

    pub const call_bytes = mixins.Body.call_bytes;

    pub const call_textStream = mixins.Body.call_textStream;

    pub const call_formData = mixins.Body.call_formData;

    /// Extended attributes: [NewObject]
    pub fn call_clone(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_clone) @compileError("ResponseImpl declares no call_clone: Response.clone is not implemented");
        // [NewObject] - Caller owns the returned object
        return try ResponseImpl.call_clone(instance);
    }

    /// WebIDL ByteString results: each byte becomes the code unit of its value.
    pub const byte_string_returns = .{
        "get_statusText",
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
        "call_static_json",
        "call_static_error",
        "call_static_redirect",
        "call_textStream",
        "call_clone",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_type = @hasDecl(ResponseImpl, "get_type"),
        .get_url = @hasDecl(ResponseImpl, "get_url"),
        .get_redirected = @hasDecl(ResponseImpl, "get_redirected"),
        .get_status = @hasDecl(ResponseImpl, "get_status"),
        .get_ok = @hasDecl(ResponseImpl, "get_ok"),
        .get_statusText = @hasDecl(ResponseImpl, "get_statusText"),
        .get_headers = @hasDecl(ResponseImpl, "get_headers"),
        .get_body = mixins.Body.implemented.get_body,
        .get_bodyUsed = mixins.Body.implemented.get_bodyUsed,
        .call_arrayBuffer = mixins.Body.implemented.call_arrayBuffer,
        .call_json = mixins.Body.implemented.call_json,
        .call_text = mixins.Body.implemented.call_text,
        .call_static_json = @hasDecl(ResponseImpl, "call_static_json"),
        .call_blob = mixins.Body.implemented.call_blob,
        .call_static_error = @hasDecl(ResponseImpl, "call_static_error"),
        .call_static_redirect = @hasDecl(ResponseImpl, "call_static_redirect"),
        .call_bytes = mixins.Body.implemented.call_bytes,
        .call_textStream = mixins.Body.implemented.call_textStream,
        .call_formData = mixins.Body.implemented.call_formData,
        .call_clone = @hasDecl(ResponseImpl, "call_clone"),
        .call_constructor = @hasDecl(ResponseImpl, "call_constructor"),
    };
};
