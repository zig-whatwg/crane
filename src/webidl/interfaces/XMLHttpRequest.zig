//! Generated from: xhr.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const XMLHttpRequestImpl = @import("impls").XMLHttpRequest;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const XMLHttpRequestEventTarget = @import("interfaces").XMLHttpRequestEventTarget;
const Document = @import("interfaces").Document;
const XMLHttpRequestResponseType = @import("enums").XMLHttpRequestResponseType;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const ByteString = @import("typedefs").ByteString;
const XMLHttpRequestUpload = @import("interfaces").XMLHttpRequestUpload;
const USVString = @import("typedefs").USVString;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const DocumentOrXMLHttpRequestBodyInit = @import("typedefs").DocumentOrXMLHttpRequestBodyInit;
const PrivateToken = @import("dictionaries").PrivateToken;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const EventHandler = @import("typedefs").EventHandler;
const DOMString = @import("typedefs").DOMString;

pub const XMLHttpRequest = struct {
    pub const Meta = struct {
        pub const name = "XMLHttpRequest";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = XMLHttpRequestEventTarget.State;
        pub const ParentInterface = XMLHttpRequestEventTarget;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "DedicatedWorker", "SharedWorker" } } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .DedicatedWorker = true,
            .SharedWorker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("XMLHttpRequest", implemented, .{
            .{ "onreadystatechange", "get_onreadystatechange", "set_onreadystatechange" },
            .{ "readyState", "get_readyState", null },
            .{ "timeout", "get_timeout", "set_timeout" },
            .{ "withCredentials", "get_withCredentials", "set_withCredentials" },
            .{ "upload", "get_upload", null },
            .{ "responseURL", "get_responseURL", null },
            .{ "status", "get_status", null },
            .{ "statusText", "get_statusText", null },
            .{ "responseType", "get_responseType", "set_responseType" },
            .{ "response", "get_response", null },
            .{ "responseText", "get_responseText", null },
            .{ "responseXML", "get_responseXML", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "upload",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "open", "call_open", 2 },
            .{ "setRequestHeader", "call_setRequestHeader", 2 },
            .{ "send", "call_send", 0 },
            .{ "abort", "call_abort", 0 },
            .{ "getResponseHeader", "call_getResponseHeader", 1 },
            .{ "getAllResponseHeaders", "call_getAllResponseHeaders", 0 },
            .{ "overrideMimeType", "call_overrideMimeType", 1 },
            .{ "setPrivateToken", "call_setPrivateToken", 1 },
        });

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "UNSENT", "get_UNSENT" },
            .{ "OPENED", "get_OPENED" },
            .{ "HEADERS_RECEIVED", "get_HEADERS_RECEIVED" },
            .{ "LOADING", "get_LOADING" },
            .{ "DONE", "get_DONE" },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "open",
            "setRequestHeader",
            "send",
            "abort",
            "getResponseHeader",
            "getAllResponseHeaders",
            "overrideMimeType",
            "setPrivateToken",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("XMLHttpRequest", implemented, .{
            .{ "onreadystatechange", "get_onreadystatechange", "set_onreadystatechange" },
            .{ "readyState", "get_readyState", null },
            .{ "timeout", "get_timeout", "set_timeout" },
            .{ "withCredentials", "get_withCredentials", "set_withCredentials" },
            .{ "upload", "get_upload", null },
            .{ "responseURL", "get_responseURL", null },
            .{ "status", "get_status", null },
            .{ "statusText", "get_statusText", null },
            .{ "responseType", "get_responseType", "set_responseType" },
            .{ "response", "get_response", null },
            .{ "responseText", "get_responseText", null },
            .{ "responseXML", "get_responseXML", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("XMLHttpRequest", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
        /// Member-level [Exposed] overrides; unlisted members inherit the interface.
        pub const exposed_members = .{
            .{ "responseXML", .{"Window"} },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_upload: ?*runtime.Instance = null,
            _internal: ?*XMLHttpRequestImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const unsigned short UNSENT = 0;
    pub fn get_UNSENT() u16 {
        return 0;
    }

    /// WebIDL constant: const unsigned short OPENED = 1;
    pub fn get_OPENED() u16 {
        return 1;
    }

    /// WebIDL constant: const unsigned short HEADERS_RECEIVED = 2;
    pub fn get_HEADERS_RECEIVED() u16 {
        return 2;
    }

    /// WebIDL constant: const unsigned short LOADING = 3;
    pub fn get_LOADING() u16 {
        return 3;
    }

    /// WebIDL constant: const unsigned short DONE = 4;
    pub fn get_DONE() u16 {
        return 4;
    }

    const delegates = .{
        .get_DONE = &get_DONE,
        .get_HEADERS_RECEIVED = &get_HEADERS_RECEIVED,
        .get_LOADING = &get_LOADING,
        .get_OPENED = &get_OPENED,
        .get_UNSENT = &get_UNSENT,
        .get_onreadystatechange = if (implemented.get_onreadystatechange) &get_onreadystatechange else null,
        .get_readyState = if (implemented.get_readyState) &get_readyState else null,
        .get_response = if (implemented.get_response) &get_response else null,
        .get_responseText = if (implemented.get_responseText) &get_responseText else null,
        .get_responseType = if (implemented.get_responseType) &get_responseType else null,
        .get_responseURL = if (implemented.get_responseURL) &get_responseURL else null,
        .get_responseXML = if (implemented.get_responseXML) &get_responseXML else null,
        .get_status = if (implemented.get_status) &get_status else null,
        .get_statusText = if (implemented.get_statusText) &get_statusText else null,
        .get_timeout = if (implemented.get_timeout) &get_timeout else null,
        .get_upload = if (implemented.get_upload) &get_upload else null,
        .get_withCredentials = if (implemented.get_withCredentials) &get_withCredentials else null,

        .set_onreadystatechange = if (implemented.set_onreadystatechange) &set_onreadystatechange else null,
        .set_responseType = if (implemented.set_responseType) &set_responseType else null,
        .set_timeout = if (implemented.set_timeout) &set_timeout else null,
        .set_withCredentials = if (implemented.set_withCredentials) &set_withCredentials else null,

        .call_abort = if (implemented.call_abort) &call_abort else null,
        .call_getAllResponseHeaders = if (implemented.call_getAllResponseHeaders) &call_getAllResponseHeaders else null,
        .call_getResponseHeader = if (implemented.call_getResponseHeader) &call_getResponseHeader else null,
        .call_open = if (implemented.call_open) &call_open else null,
        .call_overrideMimeType = if (implemented.call_overrideMimeType) &call_overrideMimeType else null,
        .call_send = if (implemented.call_send) &call_send else null,
        .call_setPrivateToken = if (implemented.call_setPrivateToken) &call_setPrivateToken else null,
        .call_setRequestHeader = if (implemented.call_setRequestHeader) &call_setRequestHeader else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("XMLHttpRequest has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(XMLHttpRequestImpl, "init") and @hasDecl(XMLHttpRequestImpl, "initOwn")) @compileError("XMLHttpRequestImpl defines both init and initOwn");
        if (comptime @hasDecl(XMLHttpRequestImpl, "init")) return XMLHttpRequestImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(XMLHttpRequestImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try XMLHttpRequestImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(XMLHttpRequestImpl, "init")) return false;
        if (comptime @hasDecl(XMLHttpRequestImpl, "construction_args")) {
            inline for (XMLHttpRequestImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(XMLHttpRequestImpl, "deinit") and @hasDecl(XMLHttpRequestImpl, "deinitOwn")) @compileError("XMLHttpRequestImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(XMLHttpRequestImpl, "deinit")) return XMLHttpRequestImpl.deinit(instance);
        if (comptime @hasDecl(XMLHttpRequestImpl, "deinitOwn")) XMLHttpRequestImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "XMLHttpRequest")) {
            if (comptime @hasDecl(impls.XMLHttpRequest, "installHooks")) impls.XMLHttpRequest.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("XMLHttpRequestImpl declares no call_constructor: XMLHttpRequest's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(XMLHttpRequestImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try XMLHttpRequestImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try XMLHttpRequestImpl.call_constructor(ctx);
        }
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onreadystatechange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(XMLHttpRequestImpl, "get_onreadystatechange")) return try XMLHttpRequestImpl.get_onreadystatechange(instance);
        return event_handlers.value(EventHandler, instance, "onreadystatechange");
    }

    pub fn set_onreadystatechange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(XMLHttpRequestImpl, "set_onreadystatechange")) return try XMLHttpRequestImpl.set_onreadystatechange(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onreadystatechange", value);
    }

    pub fn get_readyState(instance: *runtime.Instance) anyerror!u16 {
        if (comptime !implemented.get_readyState) @compileError("XMLHttpRequestImpl declares no get_readyState: XMLHttpRequest.readyState is not implemented");
        return try XMLHttpRequestImpl.get_readyState(instance);
    }

    pub fn get_timeout(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_timeout) @compileError("XMLHttpRequestImpl declares no get_timeout: XMLHttpRequest.timeout is not implemented");
        return try XMLHttpRequestImpl.get_timeout(instance);
    }

    pub fn set_timeout(instance: *runtime.Instance, value: u32) anyerror!void {
        if (comptime !implemented.set_timeout) @compileError("XMLHttpRequestImpl declares no set_timeout: XMLHttpRequest.timeout is not implemented");
        try XMLHttpRequestImpl.set_timeout(instance, value);
    }

    pub fn get_withCredentials(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_withCredentials) @compileError("XMLHttpRequestImpl declares no get_withCredentials: XMLHttpRequest.withCredentials is not implemented");
        return try XMLHttpRequestImpl.get_withCredentials(instance);
    }

    pub fn set_withCredentials(instance: *runtime.Instance, value: bool) anyerror!void {
        if (comptime !implemented.set_withCredentials) @compileError("XMLHttpRequestImpl declares no set_withCredentials: XMLHttpRequest.withCredentials is not implemented");
        try XMLHttpRequestImpl.set_withCredentials(instance, value);
    }

    /// Extended attributes: [SameObject]
    pub fn get_upload(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_upload) @compileError("XMLHttpRequestImpl declares no get_upload: XMLHttpRequest.upload is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_upload) |cached| {
            return cached;
        }
        const value = try XMLHttpRequestImpl.get_upload(instance);
        try @import("dom").same_object_cache.made(instance, value, "upload", .impl_keeps);
        state.own.cached_upload = value;
        return value;
    }

    pub fn get_responseURL(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_responseURL) @compileError("XMLHttpRequestImpl declares no get_responseURL: XMLHttpRequest.responseURL is not implemented");
        return try XMLHttpRequestImpl.get_responseURL(instance);
    }

    pub fn get_status(instance: *runtime.Instance) anyerror!u16 {
        if (comptime !implemented.get_status) @compileError("XMLHttpRequestImpl declares no get_status: XMLHttpRequest.status is not implemented");
        return try XMLHttpRequestImpl.get_status(instance);
    }

    pub fn get_statusText(instance: *runtime.Instance) anyerror!runtime.ByteString {
        if (comptime !implemented.get_statusText) @compileError("XMLHttpRequestImpl declares no get_statusText: XMLHttpRequest.statusText is not implemented");
        return try XMLHttpRequestImpl.get_statusText(instance);
    }

    pub fn get_responseType(instance: *runtime.Instance) anyerror!XMLHttpRequestResponseType {
        if (comptime !implemented.get_responseType) @compileError("XMLHttpRequestImpl declares no get_responseType: XMLHttpRequest.responseType is not implemented");
        return try XMLHttpRequestImpl.get_responseType(instance);
    }

    pub fn set_responseType(instance: *runtime.Instance, value: XMLHttpRequestResponseType) anyerror!void {
        if (comptime !implemented.set_responseType) @compileError("XMLHttpRequestImpl declares no set_responseType: XMLHttpRequest.responseType is not implemented");
        try XMLHttpRequestImpl.set_responseType(instance, value);
    }

    pub fn get_response(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_response) @compileError("XMLHttpRequestImpl declares no get_response: XMLHttpRequest.response is not implemented");
        return try XMLHttpRequestImpl.get_response(instance);
    }

    pub fn get_responseText(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_responseText) @compileError("XMLHttpRequestImpl declares no get_responseText: XMLHttpRequest.responseText is not implemented");
        return try XMLHttpRequestImpl.get_responseText(instance);
    }

    /// Extended attributes: [Exposed=Window]
    pub fn get_responseXML(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_responseXML) @compileError("XMLHttpRequestImpl declares no get_responseXML: XMLHttpRequest.responseXML is not implemented");
        return try XMLHttpRequestImpl.get_responseXML(instance);
    }

    pub fn call_setRequestHeader(instance: *runtime.Instance, name: runtime.ByteString, value: runtime.ByteString) anyerror!void {
        if (comptime !implemented.call_setRequestHeader) @compileError("XMLHttpRequestImpl declares no call_setRequestHeader: XMLHttpRequest.setRequestHeader is not implemented");

        return try XMLHttpRequestImpl.call_setRequestHeader(instance, name, value);
    }

    pub fn call_send(instance: *runtime.Instance, body: webidl.Opt(?DocumentOrXMLHttpRequestBodyInit)) anyerror!void {
        if (comptime !implemented.call_send) @compileError("XMLHttpRequestImpl declares no call_send: XMLHttpRequest.send is not implemented");

        return try XMLHttpRequestImpl.call_send(instance, body);
    }

    pub fn call_abort(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_abort) @compileError("XMLHttpRequestImpl declares no call_abort: XMLHttpRequest.abort is not implemented");
        return try XMLHttpRequestImpl.call_abort(instance);
    }

    pub fn call_getResponseHeader(instance: *runtime.Instance, name: runtime.ByteString) anyerror!?runtime.ByteString {
        if (comptime !implemented.call_getResponseHeader) @compileError("XMLHttpRequestImpl declares no call_getResponseHeader: XMLHttpRequest.getResponseHeader is not implemented");

        return try XMLHttpRequestImpl.call_getResponseHeader(instance, name);
    }

    pub fn call_setPrivateToken(instance: *runtime.Instance, privateToken: PrivateToken) anyerror!void {
        if (comptime !implemented.call_setPrivateToken) @compileError("XMLHttpRequestImpl declares no call_setPrivateToken: XMLHttpRequest.setPrivateToken is not implemented");

        return try XMLHttpRequestImpl.call_setPrivateToken(instance, privateToken);
    }

    pub fn call_open(instance: *runtime.Instance, method: runtime.ByteString, url: runtime.USVString) anyerror!void {
        if (comptime !implemented.call_open) @compileError("XMLHttpRequestImpl declares no call_open: XMLHttpRequest.open is not implemented");

        return try XMLHttpRequestImpl.call_open(instance, method, url);
    }

    pub fn call_overrideMimeType(instance: *runtime.Instance, mime: runtime.DOMString) anyerror!void {
        if (comptime !implemented.call_overrideMimeType) @compileError("XMLHttpRequestImpl declares no call_overrideMimeType: XMLHttpRequest.overrideMimeType is not implemented");

        return try XMLHttpRequestImpl.call_overrideMimeType(instance, mime);
    }

    pub fn call_getAllResponseHeaders(instance: *runtime.Instance) anyerror!runtime.ByteString {
        if (comptime !implemented.call_getAllResponseHeaders) @compileError("XMLHttpRequestImpl declares no call_getAllResponseHeaders: XMLHttpRequest.getAllResponseHeaders is not implemented");
        return try XMLHttpRequestImpl.call_getAllResponseHeaders(instance);
    }

    pub fn call_open__1(instance: *runtime.Instance, method: runtime.ByteString, url: runtime.USVString, async: bool, username: webidl.Opt(?runtime.USVString), password: webidl.Opt(?runtime.USVString)) anyerror!void {
        if (comptime @hasDecl(XMLHttpRequestImpl, "call_open__1")) {
            return try XMLHttpRequestImpl.call_open__1(instance, method, url, async, username, password);
        } else {
            return error.NotImplemented;
        }
    }

    /// WebIDL overload sets: every overload of each overloaded operation,
    /// in IDL order, for the overload resolution algorithm
    /// (webidl.overload_resolution). The binding is installed for the first
    /// overload and forwards to the one the arguments select.
    pub const overloads = .{
        .{ "open", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_open", .args = &.{ .{ .kinds = &.{.string} }, .{ .kinds = &.{.string} } } },
            .{ .function = "call_open__1", .implemented = @hasDecl(XMLHttpRequestImpl, "call_open__1"), .args = &.{ .{ .kinds = &.{.string} }, .{ .kinds = &.{.string} }, .{ .kinds = &.{.boolean} }, .{ .kinds = &.{.string}, .nullable = true, .optionality = .optional }, .{ .kinds = &.{.string}, .nullable = true, .optionality = .optional } } },
        } },
    };

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{"set_onreadystatechange"};

    /// WebIDL ByteString values: a code unit above 0xFF throws a TypeError
    /// for (bit i = argument i; an attribute setter's value is bit 0).
    pub const byte_string_arguments = .{
        .{ "call_setRequestHeader", 0b11 },
        .{ "call_getResponseHeader", 0b1 },
        .{ "call_open", 0b1 },
        .{ "call_open__1", 0b1 },
    };

    /// WebIDL ByteString results: each byte becomes the code unit of its value.
    pub const byte_string_returns = .{
        "get_statusText",
        "call_getResponseHeader",
        "call_getAllResponseHeaders",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_onreadystatechange = true,
        .set_onreadystatechange = true,
        .get_readyState = @hasDecl(XMLHttpRequestImpl, "get_readyState"),
        .get_timeout = @hasDecl(XMLHttpRequestImpl, "get_timeout"),
        .set_timeout = @hasDecl(XMLHttpRequestImpl, "set_timeout"),
        .get_withCredentials = @hasDecl(XMLHttpRequestImpl, "get_withCredentials"),
        .set_withCredentials = @hasDecl(XMLHttpRequestImpl, "set_withCredentials"),
        .get_upload = @hasDecl(XMLHttpRequestImpl, "get_upload"),
        .get_responseURL = @hasDecl(XMLHttpRequestImpl, "get_responseURL"),
        .get_status = @hasDecl(XMLHttpRequestImpl, "get_status"),
        .get_statusText = @hasDecl(XMLHttpRequestImpl, "get_statusText"),
        .get_responseType = @hasDecl(XMLHttpRequestImpl, "get_responseType"),
        .set_responseType = @hasDecl(XMLHttpRequestImpl, "set_responseType"),
        .get_response = @hasDecl(XMLHttpRequestImpl, "get_response"),
        .get_responseText = @hasDecl(XMLHttpRequestImpl, "get_responseText"),
        .get_responseXML = @hasDecl(XMLHttpRequestImpl, "get_responseXML"),
        .call_setRequestHeader = @hasDecl(XMLHttpRequestImpl, "call_setRequestHeader"),
        .call_send = @hasDecl(XMLHttpRequestImpl, "call_send"),
        .call_abort = @hasDecl(XMLHttpRequestImpl, "call_abort"),
        .call_getResponseHeader = @hasDecl(XMLHttpRequestImpl, "call_getResponseHeader"),
        .call_setPrivateToken = false, // XMLHttpRequestImpl.call_setPrivateToken is a NotImplemented stub
        .call_open = webidl.exposure.overloadSet("XMLHttpRequest", "open", .{ @hasDecl(XMLHttpRequestImpl, "call_open"), @hasDecl(XMLHttpRequestImpl, "call_open__1") }),
        .call_overrideMimeType = @hasDecl(XMLHttpRequestImpl, "call_overrideMimeType"),
        .call_getAllResponseHeaders = @hasDecl(XMLHttpRequestImpl, "call_getAllResponseHeaders"),
        .call_constructor = @hasDecl(XMLHttpRequestImpl, "call_constructor"),
    };
};
