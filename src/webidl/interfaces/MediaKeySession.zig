//! Generated from: encrypted-media.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const MediaKeySessionImpl = @import("impls").MediaKeySession;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const Observable = @import("interfaces").Observable;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const Event = @import("interfaces").Event;
const BufferSource = @import("typedefs").BufferSource;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const MediaKeyStatusMap = @import("interfaces").MediaKeyStatusMap;
const MediaKeySessionClosedReason = @import("enums").MediaKeySessionClosedReason;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const EventHandler = @import("typedefs").EventHandler;
const DOMString = @import("typedefs").DOMString;

pub const MediaKeySession = struct {
    pub const Meta = struct {
        pub const name = "MediaKeySession";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("MediaKeySession", implemented, .{
            .{ "sessionId", "get_sessionId", null },
            .{ "expiration", "get_expiration", null },
            .{ "closed", "get_closed", null },
            .{ "keyStatuses", "get_keyStatuses", null },
            .{ "onkeystatuseschange", "get_onkeystatuseschange", "set_onkeystatuseschange" },
            .{ "onmessage", "get_onmessage", "set_onmessage" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "generateRequest", "call_generateRequest", 2 },
            .{ "load", "call_load", 1 },
            .{ "update", "call_update", 1 },
            .{ "close", "call_close", 0 },
            .{ "remove", "call_remove", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "generateRequest",
            "load",
            "update",
            "close",
            "remove",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("MediaKeySession", implemented, .{
            .{ "sessionId", "get_sessionId", null },
            .{ "expiration", "get_expiration", null },
            .{ "closed", "get_closed", null },
            .{ "keyStatuses", "get_keyStatuses", null },
            .{ "onkeystatuseschange", "get_onkeystatuseschange", "set_onkeystatuseschange" },
            .{ "onmessage", "get_onmessage", "set_onmessage" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("MediaKeySession", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*MediaKeySessionImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_closed = if (implemented.get_closed) &get_closed else null,
        .get_expiration = if (implemented.get_expiration) &get_expiration else null,
        .get_keyStatuses = if (implemented.get_keyStatuses) &get_keyStatuses else null,
        .get_onkeystatuseschange = if (implemented.get_onkeystatuseschange) &get_onkeystatuseschange else null,
        .get_onmessage = if (implemented.get_onmessage) &get_onmessage else null,
        .get_sessionId = if (implemented.get_sessionId) &get_sessionId else null,

        .set_onkeystatuseschange = if (implemented.set_onkeystatuseschange) &set_onkeystatuseschange else null,
        .set_onmessage = if (implemented.set_onmessage) &set_onmessage else null,

        .call_close = if (implemented.call_close) &call_close else null,
        .call_generateRequest = if (implemented.call_generateRequest) &call_generateRequest else null,
        .call_load = if (implemented.call_load) &call_load else null,
        .call_remove = if (implemented.call_remove) &call_remove else null,
        .call_update = if (implemented.call_update) &call_update else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("MediaKeySession has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(MediaKeySessionImpl, "init") and @hasDecl(MediaKeySessionImpl, "initOwn")) @compileError("MediaKeySessionImpl defines both init and initOwn");
        if (comptime @hasDecl(MediaKeySessionImpl, "init")) return MediaKeySessionImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(MediaKeySessionImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try MediaKeySessionImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(MediaKeySessionImpl, "init")) return false;
        if (comptime @hasDecl(MediaKeySessionImpl, "construction_args")) {
            inline for (MediaKeySessionImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(MediaKeySessionImpl, "deinit") and @hasDecl(MediaKeySessionImpl, "deinitOwn")) @compileError("MediaKeySessionImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(MediaKeySessionImpl, "deinit")) return MediaKeySessionImpl.deinit(instance);
        if (comptime @hasDecl(MediaKeySessionImpl, "deinitOwn")) MediaKeySessionImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "MediaKeySession")) {
            if (comptime @hasDecl(impls.MediaKeySession, "installHooks")) impls.MediaKeySession.installHooks();
        }
    }

    pub fn get_sessionId(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_sessionId) @compileError("MediaKeySessionImpl declares no get_sessionId: MediaKeySession.sessionId is not implemented");
        return try MediaKeySessionImpl.get_sessionId(instance);
    }

    pub fn get_expiration(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_expiration) @compileError("MediaKeySessionImpl declares no get_expiration: MediaKeySession.expiration is not implemented");
        return try MediaKeySessionImpl.get_expiration(instance);
    }

    pub fn get_closed(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_closed) @compileError("MediaKeySessionImpl declares no get_closed: MediaKeySession.closed is not implemented");
        return try MediaKeySessionImpl.get_closed(instance);
    }

    pub fn get_keyStatuses(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_keyStatuses) @compileError("MediaKeySessionImpl declares no get_keyStatuses: MediaKeySession.keyStatuses is not implemented");
        return try MediaKeySessionImpl.get_keyStatuses(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onkeystatuseschange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(MediaKeySessionImpl, "get_onkeystatuseschange")) @compileError("MediaKeySessionImpl.get_onkeystatuseschange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onkeystatuseschange");
    }

    pub fn set_onkeystatuseschange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(MediaKeySessionImpl, "set_onkeystatuseschange")) @compileError("MediaKeySessionImpl.set_onkeystatuseschange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onkeystatuseschange", value);
    }

    pub fn get_onmessage(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(MediaKeySessionImpl, "get_onmessage")) @compileError("MediaKeySessionImpl.get_onmessage was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onmessage");
    }

    pub fn set_onmessage(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(MediaKeySessionImpl, "set_onmessage")) @compileError("MediaKeySessionImpl.set_onmessage was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onmessage", value);
    }

    pub fn call_update(instance: *runtime.Instance, response: BufferSource) anyerror!runtime.JSValue {
        if (comptime !implemented.call_update) @compileError("MediaKeySessionImpl declares no call_update: MediaKeySession.update is not implemented");

        return try MediaKeySessionImpl.call_update(instance, response);
    }

    pub fn call_remove(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_remove) @compileError("MediaKeySessionImpl declares no call_remove: MediaKeySession.remove is not implemented");
        return try MediaKeySessionImpl.call_remove(instance);
    }

    pub fn call_close(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_close) @compileError("MediaKeySessionImpl declares no call_close: MediaKeySession.close is not implemented");
        return try MediaKeySessionImpl.call_close(instance);
    }

    pub fn call_load(instance: *runtime.Instance, sessionId: runtime.DOMString) anyerror!runtime.JSValue {
        if (comptime !implemented.call_load) @compileError("MediaKeySessionImpl declares no call_load: MediaKeySession.load is not implemented");

        return try MediaKeySessionImpl.call_load(instance, sessionId);
    }

    pub fn call_generateRequest(instance: *runtime.Instance, initDataType: runtime.DOMString, initData: BufferSource) anyerror!runtime.JSValue {
        if (comptime !implemented.call_generateRequest) @compileError("MediaKeySessionImpl declares no call_generateRequest: MediaKeySession.generateRequest is not implemented");

        return try MediaKeySessionImpl.call_generateRequest(instance, initDataType, initData);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onkeystatuseschange", "set_onmessage" };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    /// So does a promise-typed attribute's getter.
    pub const promise_returning = .{
        "get_closed",
        "call_update",
        "call_remove",
        "call_close",
        "call_load",
        "call_generateRequest",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_sessionId = false, // MediaKeySessionImpl.get_sessionId is a NotImplemented stub
        .get_expiration = false, // MediaKeySessionImpl.get_expiration is a NotImplemented stub
        .get_closed = false, // MediaKeySessionImpl.get_closed is a NotImplemented stub
        .get_keyStatuses = false, // MediaKeySessionImpl.get_keyStatuses is a NotImplemented stub
        .get_onkeystatuseschange = true,
        .set_onkeystatuseschange = true,
        .get_onmessage = true,
        .set_onmessage = true,
        .call_update = false, // MediaKeySessionImpl.call_update is a NotImplemented stub
        .call_remove = false, // MediaKeySessionImpl.call_remove is a NotImplemented stub
        .call_close = false, // MediaKeySessionImpl.call_close is a NotImplemented stub
        .call_load = false, // MediaKeySessionImpl.call_load is a NotImplemented stub
        .call_generateRequest = false, // MediaKeySessionImpl.call_generateRequest is a NotImplemented stub
    };
};
