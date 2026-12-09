//! Generated from: background-fetch.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const BackgroundFetchRegistrationImpl = @import("impls").BackgroundFetchRegistration;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const CacheQueryOptions = @import("dictionaries").CacheQueryOptions;
const RequestInfo = @import("typedefs").RequestInfo;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const BackgroundFetchFailureReason = @import("enums").BackgroundFetchFailureReason;
const BackgroundFetchResult = @import("enums").BackgroundFetchResult;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const BackgroundFetchRecord = @import("interfaces").BackgroundFetchRecord;
const DOMString = @import("typedefs").DOMString;
const EventHandler = @import("typedefs").EventHandler;

pub const BackgroundFetchRegistration = struct {
    pub const Meta = struct {
        pub const name = "BackgroundFetchRegistration";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{};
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
        pub const properties = webidl.exposure.attributes("BackgroundFetchRegistration", implemented, .{
            .{ "id", "get_id", null },
            .{ "uploadTotal", "get_uploadTotal", null },
            .{ "uploaded", "get_uploaded", null },
            .{ "downloadTotal", "get_downloadTotal", null },
            .{ "downloaded", "get_downloaded", null },
            .{ "result", "get_result", null },
            .{ "failureReason", "get_failureReason", null },
            .{ "recordsAvailable", "get_recordsAvailable", null },
            .{ "onprogress", "get_onprogress", "set_onprogress" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "abort", "call_abort", 0 },
            .{ "match", "call_match", 1 },
            .{ "matchAll", "call_matchAll", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "abort",
            "match",
            "matchAll",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("BackgroundFetchRegistration", implemented, .{
            .{ "id", "get_id", null },
            .{ "uploadTotal", "get_uploadTotal", null },
            .{ "uploaded", "get_uploaded", null },
            .{ "downloadTotal", "get_downloadTotal", null },
            .{ "downloaded", "get_downloaded", null },
            .{ "result", "get_result", null },
            .{ "failureReason", "get_failureReason", null },
            .{ "recordsAvailable", "get_recordsAvailable", null },
            .{ "onprogress", "get_onprogress", "set_onprogress" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("BackgroundFetchRegistration", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*BackgroundFetchRegistrationImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_downloadTotal = if (implemented.get_downloadTotal) &get_downloadTotal else null,
        .get_downloaded = if (implemented.get_downloaded) &get_downloaded else null,
        .get_failureReason = if (implemented.get_failureReason) &get_failureReason else null,
        .get_id = if (implemented.get_id) &get_id else null,
        .get_onprogress = if (implemented.get_onprogress) &get_onprogress else null,
        .get_recordsAvailable = if (implemented.get_recordsAvailable) &get_recordsAvailable else null,
        .get_result = if (implemented.get_result) &get_result else null,
        .get_uploadTotal = if (implemented.get_uploadTotal) &get_uploadTotal else null,
        .get_uploaded = if (implemented.get_uploaded) &get_uploaded else null,

        .set_onprogress = if (implemented.set_onprogress) &set_onprogress else null,

        .call_abort = if (implemented.call_abort) &call_abort else null,
        .call_match = if (implemented.call_match) &call_match else null,
        .call_matchAll = if (implemented.call_matchAll) &call_matchAll else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("BackgroundFetchRegistration has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(BackgroundFetchRegistrationImpl, "init") and @hasDecl(BackgroundFetchRegistrationImpl, "initOwn")) @compileError("BackgroundFetchRegistrationImpl defines both init and initOwn");
        if (comptime @hasDecl(BackgroundFetchRegistrationImpl, "init")) return BackgroundFetchRegistrationImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(BackgroundFetchRegistrationImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try BackgroundFetchRegistrationImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(BackgroundFetchRegistrationImpl, "init")) return false;
        if (comptime @hasDecl(BackgroundFetchRegistrationImpl, "construction_args")) {
            inline for (BackgroundFetchRegistrationImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(BackgroundFetchRegistrationImpl, "deinit") and @hasDecl(BackgroundFetchRegistrationImpl, "deinitOwn")) @compileError("BackgroundFetchRegistrationImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(BackgroundFetchRegistrationImpl, "deinit")) return BackgroundFetchRegistrationImpl.deinit(instance);
        if (comptime @hasDecl(BackgroundFetchRegistrationImpl, "deinitOwn")) BackgroundFetchRegistrationImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "BackgroundFetchRegistration")) {
            if (comptime @hasDecl(impls.BackgroundFetchRegistration, "installHooks")) impls.BackgroundFetchRegistration.installHooks();
        }
    }

    pub fn get_id(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_id) @compileError("BackgroundFetchRegistrationImpl declares no get_id: BackgroundFetchRegistration.id is not implemented");
        return try BackgroundFetchRegistrationImpl.get_id(instance);
    }

    pub fn get_uploadTotal(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_uploadTotal) @compileError("BackgroundFetchRegistrationImpl declares no get_uploadTotal: BackgroundFetchRegistration.uploadTotal is not implemented");
        return try BackgroundFetchRegistrationImpl.get_uploadTotal(instance);
    }

    pub fn get_uploaded(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_uploaded) @compileError("BackgroundFetchRegistrationImpl declares no get_uploaded: BackgroundFetchRegistration.uploaded is not implemented");
        return try BackgroundFetchRegistrationImpl.get_uploaded(instance);
    }

    pub fn get_downloadTotal(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_downloadTotal) @compileError("BackgroundFetchRegistrationImpl declares no get_downloadTotal: BackgroundFetchRegistration.downloadTotal is not implemented");
        return try BackgroundFetchRegistrationImpl.get_downloadTotal(instance);
    }

    pub fn get_downloaded(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_downloaded) @compileError("BackgroundFetchRegistrationImpl declares no get_downloaded: BackgroundFetchRegistration.downloaded is not implemented");
        return try BackgroundFetchRegistrationImpl.get_downloaded(instance);
    }

    pub fn get_result(instance: *runtime.Instance) anyerror!BackgroundFetchResult {
        if (comptime !implemented.get_result) @compileError("BackgroundFetchRegistrationImpl declares no get_result: BackgroundFetchRegistration.result is not implemented");
        return try BackgroundFetchRegistrationImpl.get_result(instance);
    }

    pub fn get_failureReason(instance: *runtime.Instance) anyerror!BackgroundFetchFailureReason {
        if (comptime !implemented.get_failureReason) @compileError("BackgroundFetchRegistrationImpl declares no get_failureReason: BackgroundFetchRegistration.failureReason is not implemented");
        return try BackgroundFetchRegistrationImpl.get_failureReason(instance);
    }

    pub fn get_recordsAvailable(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_recordsAvailable) @compileError("BackgroundFetchRegistrationImpl declares no get_recordsAvailable: BackgroundFetchRegistration.recordsAvailable is not implemented");
        return try BackgroundFetchRegistrationImpl.get_recordsAvailable(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onprogress(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(BackgroundFetchRegistrationImpl, "get_onprogress")) @compileError("BackgroundFetchRegistrationImpl.get_onprogress was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onprogress");
    }

    pub fn set_onprogress(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(BackgroundFetchRegistrationImpl, "set_onprogress")) @compileError("BackgroundFetchRegistrationImpl.set_onprogress was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onprogress", value);
    }

    pub fn call_abort(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_abort) @compileError("BackgroundFetchRegistrationImpl declares no call_abort: BackgroundFetchRegistration.abort is not implemented");
        return try BackgroundFetchRegistrationImpl.call_abort(instance);
    }

    pub fn call_match(instance: *runtime.Instance, request: RequestInfo, options: webidl.Opt(CacheQueryOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_match) @compileError("BackgroundFetchRegistrationImpl declares no call_match: BackgroundFetchRegistration.match is not implemented");

        return try BackgroundFetchRegistrationImpl.call_match(instance, request, options);
    }

    pub fn call_matchAll(instance: *runtime.Instance, request: webidl.Opt(RequestInfo), options: webidl.Opt(CacheQueryOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_matchAll) @compileError("BackgroundFetchRegistrationImpl declares no call_matchAll: BackgroundFetchRegistration.matchAll is not implemented");

        return try BackgroundFetchRegistrationImpl.call_matchAll(instance, request, options);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{"set_onprogress"};

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_abort",
        "call_match",
        "call_matchAll",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_id = false, // BackgroundFetchRegistrationImpl.get_id is a NotImplemented stub
        .get_uploadTotal = false, // BackgroundFetchRegistrationImpl.get_uploadTotal is a NotImplemented stub
        .get_uploaded = false, // BackgroundFetchRegistrationImpl.get_uploaded is a NotImplemented stub
        .get_downloadTotal = false, // BackgroundFetchRegistrationImpl.get_downloadTotal is a NotImplemented stub
        .get_downloaded = false, // BackgroundFetchRegistrationImpl.get_downloaded is a NotImplemented stub
        .get_result = false, // BackgroundFetchRegistrationImpl.get_result is a NotImplemented stub
        .get_failureReason = false, // BackgroundFetchRegistrationImpl.get_failureReason is a NotImplemented stub
        .get_recordsAvailable = false, // BackgroundFetchRegistrationImpl.get_recordsAvailable is a NotImplemented stub
        .get_onprogress = true,
        .set_onprogress = true,
        .call_abort = false, // BackgroundFetchRegistrationImpl.call_abort is a NotImplemented stub
        .call_match = false, // BackgroundFetchRegistrationImpl.call_match is a NotImplemented stub
        .call_matchAll = false, // BackgroundFetchRegistrationImpl.call_matchAll is a NotImplemented stub
    };
};
