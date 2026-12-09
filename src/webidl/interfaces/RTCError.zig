//! Generated from: webrtc.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const RTCErrorImpl = @import("impls").RTCError;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMException = @import("interfaces").DOMException;
const RTCErrorInit = @import("dictionaries").RTCErrorInit;
const DOMString = @import("typedefs").DOMString;
const RTCErrorDetailType = @import("enums").RTCErrorDetailType;

pub const RTCError = struct {
    pub const Meta = struct {
        pub const name = "RTCError";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = DOMException.State;
        pub const ParentInterface = DOMException;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("RTCError", implemented, .{
            .{ "errorDetail", "get_errorDetail", null },
            .{ "sdpLineNumber", "get_sdpLineNumber", null },
            .{ "sctpCauseCode", "get_sctpCauseCode", null },
            .{ "receivedAlert", "get_receivedAlert", null },
            .{ "sentAlert", "get_sentAlert", null },
            .{ "httpRequestStatusCode", "get_httpRequestStatusCode", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("RTCError", implemented, .{
            .{ "errorDetail", "get_errorDetail", null },
            .{ "sdpLineNumber", "get_sdpLineNumber", null },
            .{ "sctpCauseCode", "get_sctpCauseCode", null },
            .{ "receivedAlert", "get_receivedAlert", null },
            .{ "sentAlert", "get_sentAlert", null },
            .{ "httpRequestStatusCode", "get_httpRequestStatusCode", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("RTCError", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*RTCErrorImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_errorDetail = if (implemented.get_errorDetail) &get_errorDetail else null,
        .get_httpRequestStatusCode = if (implemented.get_httpRequestStatusCode) &get_httpRequestStatusCode else null,
        .get_receivedAlert = if (implemented.get_receivedAlert) &get_receivedAlert else null,
        .get_sctpCauseCode = if (implemented.get_sctpCauseCode) &get_sctpCauseCode else null,
        .get_sdpLineNumber = if (implemented.get_sdpLineNumber) &get_sdpLineNumber else null,
        .get_sentAlert = if (implemented.get_sentAlert) &get_sentAlert else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("RTCError has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(RTCErrorImpl, "init") and @hasDecl(RTCErrorImpl, "initOwn")) @compileError("RTCErrorImpl defines both init and initOwn");
        if (comptime @hasDecl(RTCErrorImpl, "init")) return RTCErrorImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(RTCErrorImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try RTCErrorImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(RTCErrorImpl, "init")) return false;
        if (comptime @hasDecl(RTCErrorImpl, "construction_args")) {
            inline for (RTCErrorImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(RTCErrorImpl, "deinit") and @hasDecl(RTCErrorImpl, "deinitOwn")) @compileError("RTCErrorImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(RTCErrorImpl, "deinit")) return RTCErrorImpl.deinit(instance);
        if (comptime @hasDecl(RTCErrorImpl, "deinitOwn")) RTCErrorImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "RTCError")) {
            if (comptime @hasDecl(impls.RTCError, "installHooks")) impls.RTCError.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, init_data: RTCErrorInit, message: webidl.Opt(runtime.DOMString)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("RTCErrorImpl declares no call_constructor: RTCError's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(RTCErrorImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try RTCErrorImpl.call_constructor(instance, init_data, message);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try RTCErrorImpl.call_constructor(ctx, init_data, message);
        }
    }

    pub fn get_errorDetail(instance: *runtime.Instance) anyerror!RTCErrorDetailType {
        if (comptime !implemented.get_errorDetail) @compileError("RTCErrorImpl declares no get_errorDetail: RTCError.errorDetail is not implemented");
        return try RTCErrorImpl.get_errorDetail(instance);
    }

    pub fn get_sdpLineNumber(instance: *runtime.Instance) anyerror!?i32 {
        if (comptime !implemented.get_sdpLineNumber) @compileError("RTCErrorImpl declares no get_sdpLineNumber: RTCError.sdpLineNumber is not implemented");
        return try RTCErrorImpl.get_sdpLineNumber(instance);
    }

    pub fn get_sctpCauseCode(instance: *runtime.Instance) anyerror!?i32 {
        if (comptime !implemented.get_sctpCauseCode) @compileError("RTCErrorImpl declares no get_sctpCauseCode: RTCError.sctpCauseCode is not implemented");
        return try RTCErrorImpl.get_sctpCauseCode(instance);
    }

    pub fn get_receivedAlert(instance: *runtime.Instance) anyerror!?u32 {
        if (comptime !implemented.get_receivedAlert) @compileError("RTCErrorImpl declares no get_receivedAlert: RTCError.receivedAlert is not implemented");
        return try RTCErrorImpl.get_receivedAlert(instance);
    }

    pub fn get_sentAlert(instance: *runtime.Instance) anyerror!?u32 {
        if (comptime !implemented.get_sentAlert) @compileError("RTCErrorImpl declares no get_sentAlert: RTCError.sentAlert is not implemented");
        return try RTCErrorImpl.get_sentAlert(instance);
    }

    pub fn get_httpRequestStatusCode(instance: *runtime.Instance) anyerror!?i32 {
        if (comptime !implemented.get_httpRequestStatusCode) @compileError("RTCErrorImpl declares no get_httpRequestStatusCode: RTCError.httpRequestStatusCode is not implemented");
        return try RTCErrorImpl.get_httpRequestStatusCode(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_errorDetail = false, // RTCErrorImpl.get_errorDetail is a NotImplemented stub
        .get_sdpLineNumber = @hasDecl(RTCErrorImpl, "get_sdpLineNumber"),
        .get_sctpCauseCode = @hasDecl(RTCErrorImpl, "get_sctpCauseCode"),
        .get_receivedAlert = @hasDecl(RTCErrorImpl, "get_receivedAlert"),
        .get_sentAlert = @hasDecl(RTCErrorImpl, "get_sentAlert"),
        .get_httpRequestStatusCode = @hasDecl(RTCErrorImpl, "get_httpRequestStatusCode"),
        .call_constructor = @hasDecl(RTCErrorImpl, "call_constructor"),
    };
};
