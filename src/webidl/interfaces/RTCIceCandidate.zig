//! Generated from: webrtc.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const RTCIceCandidateImpl = @import("impls").RTCIceCandidate;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const RTCLocalIceCandidateInit = @import("dictionaries").RTCLocalIceCandidateInit;
const RTCIceComponent = @import("enums").RTCIceComponent;
const RTCIceProtocol = @import("enums").RTCIceProtocol;
const RTCIceTcpCandidateType = @import("enums").RTCIceTcpCandidateType;
const RTCIceCandidateType = @import("enums").RTCIceCandidateType;
const RTCIceServerTransportProtocol = @import("enums").RTCIceServerTransportProtocol;
const USVString = @import("typedefs").USVString;
const DOMString = @import("typedefs").DOMString;
const RTCIceCandidateInit = @import("dictionaries").RTCIceCandidateInit;

pub const RTCIceCandidate = struct {
    pub const Meta = struct {
        pub const name = "RTCIceCandidate";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("RTCIceCandidate", implemented, .{
            .{ "candidate", "get_candidate", null },
            .{ "sdpMid", "get_sdpMid", null },
            .{ "sdpMLineIndex", "get_sdpMLineIndex", null },
            .{ "foundation", "get_foundation", null },
            .{ "component", "get_component", null },
            .{ "priority", "get_priority", null },
            .{ "address", "get_address", null },
            .{ "protocol", "get_protocol", null },
            .{ "port", "get_port", null },
            .{ "type", "get_type", null },
            .{ "tcpType", "get_tcpType", null },
            .{ "relatedAddress", "get_relatedAddress", null },
            .{ "relatedPort", "get_relatedPort", null },
            .{ "usernameFragment", "get_usernameFragment", null },
            .{ "relayProtocol", "get_relayProtocol", null },
            .{ "url", "get_url", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "toJSON", "call_toJSON", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "toJSON",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("RTCIceCandidate", implemented, .{
            .{ "candidate", "get_candidate", null },
            .{ "sdpMid", "get_sdpMid", null },
            .{ "sdpMLineIndex", "get_sdpMLineIndex", null },
            .{ "foundation", "get_foundation", null },
            .{ "component", "get_component", null },
            .{ "priority", "get_priority", null },
            .{ "address", "get_address", null },
            .{ "protocol", "get_protocol", null },
            .{ "port", "get_port", null },
            .{ "type", "get_type", null },
            .{ "tcpType", "get_tcpType", null },
            .{ "relatedAddress", "get_relatedAddress", null },
            .{ "relatedPort", "get_relatedPort", null },
            .{ "usernameFragment", "get_usernameFragment", null },
            .{ "relayProtocol", "get_relayProtocol", null },
            .{ "url", "get_url", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("RTCIceCandidate", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*RTCIceCandidateImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_address = if (implemented.get_address) &get_address else null,
        .get_candidate = if (implemented.get_candidate) &get_candidate else null,
        .get_component = if (implemented.get_component) &get_component else null,
        .get_foundation = if (implemented.get_foundation) &get_foundation else null,
        .get_port = if (implemented.get_port) &get_port else null,
        .get_priority = if (implemented.get_priority) &get_priority else null,
        .get_protocol = if (implemented.get_protocol) &get_protocol else null,
        .get_relatedAddress = if (implemented.get_relatedAddress) &get_relatedAddress else null,
        .get_relatedPort = if (implemented.get_relatedPort) &get_relatedPort else null,
        .get_relayProtocol = if (implemented.get_relayProtocol) &get_relayProtocol else null,
        .get_sdpMLineIndex = if (implemented.get_sdpMLineIndex) &get_sdpMLineIndex else null,
        .get_sdpMid = if (implemented.get_sdpMid) &get_sdpMid else null,
        .get_tcpType = if (implemented.get_tcpType) &get_tcpType else null,
        .get_type = if (implemented.get_type) &get_type else null,
        .get_url = if (implemented.get_url) &get_url else null,
        .get_usernameFragment = if (implemented.get_usernameFragment) &get_usernameFragment else null,

        .call_toJSON = if (implemented.call_toJSON) &call_toJSON else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("RTCIceCandidate has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(RTCIceCandidateImpl, "init") and @hasDecl(RTCIceCandidateImpl, "initOwn")) @compileError("RTCIceCandidateImpl defines both init and initOwn");
        if (comptime @hasDecl(RTCIceCandidateImpl, "init")) return RTCIceCandidateImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(RTCIceCandidateImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try RTCIceCandidateImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(RTCIceCandidateImpl, "init")) return false;
        if (comptime @hasDecl(RTCIceCandidateImpl, "construction_args")) {
            inline for (RTCIceCandidateImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(RTCIceCandidateImpl, "deinit") and @hasDecl(RTCIceCandidateImpl, "deinitOwn")) @compileError("RTCIceCandidateImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(RTCIceCandidateImpl, "deinit")) return RTCIceCandidateImpl.deinit(instance);
        if (comptime @hasDecl(RTCIceCandidateImpl, "deinitOwn")) RTCIceCandidateImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "RTCIceCandidate")) {
            if (comptime @hasDecl(impls.RTCIceCandidate, "installHooks")) impls.RTCIceCandidate.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, candidateInitDict: webidl.Opt(RTCLocalIceCandidateInit)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("RTCIceCandidateImpl declares no call_constructor: RTCIceCandidate's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(RTCIceCandidateImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try RTCIceCandidateImpl.call_constructor(instance, candidateInitDict);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try RTCIceCandidateImpl.call_constructor(ctx, candidateInitDict);
        }
    }

    pub fn get_candidate(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_candidate) @compileError("RTCIceCandidateImpl declares no get_candidate: RTCIceCandidate.candidate is not implemented");
        return try RTCIceCandidateImpl.get_candidate(instance);
    }

    pub fn get_sdpMid(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_sdpMid) @compileError("RTCIceCandidateImpl declares no get_sdpMid: RTCIceCandidate.sdpMid is not implemented");
        return try RTCIceCandidateImpl.get_sdpMid(instance);
    }

    pub fn get_sdpMLineIndex(instance: *runtime.Instance) anyerror!?u16 {
        if (comptime !implemented.get_sdpMLineIndex) @compileError("RTCIceCandidateImpl declares no get_sdpMLineIndex: RTCIceCandidate.sdpMLineIndex is not implemented");
        return try RTCIceCandidateImpl.get_sdpMLineIndex(instance);
    }

    pub fn get_foundation(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_foundation) @compileError("RTCIceCandidateImpl declares no get_foundation: RTCIceCandidate.foundation is not implemented");
        return try RTCIceCandidateImpl.get_foundation(instance);
    }

    pub fn get_component(instance: *runtime.Instance) anyerror!?RTCIceComponent {
        if (comptime !implemented.get_component) @compileError("RTCIceCandidateImpl declares no get_component: RTCIceCandidate.component is not implemented");
        return try RTCIceCandidateImpl.get_component(instance);
    }

    pub fn get_priority(instance: *runtime.Instance) anyerror!?u32 {
        if (comptime !implemented.get_priority) @compileError("RTCIceCandidateImpl declares no get_priority: RTCIceCandidate.priority is not implemented");
        return try RTCIceCandidateImpl.get_priority(instance);
    }

    pub fn get_address(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_address) @compileError("RTCIceCandidateImpl declares no get_address: RTCIceCandidate.address is not implemented");
        return try RTCIceCandidateImpl.get_address(instance);
    }

    pub fn get_protocol(instance: *runtime.Instance) anyerror!?RTCIceProtocol {
        if (comptime !implemented.get_protocol) @compileError("RTCIceCandidateImpl declares no get_protocol: RTCIceCandidate.protocol is not implemented");
        return try RTCIceCandidateImpl.get_protocol(instance);
    }

    pub fn get_port(instance: *runtime.Instance) anyerror!?u16 {
        if (comptime !implemented.get_port) @compileError("RTCIceCandidateImpl declares no get_port: RTCIceCandidate.port is not implemented");
        return try RTCIceCandidateImpl.get_port(instance);
    }

    pub fn get_type(instance: *runtime.Instance) anyerror!?RTCIceCandidateType {
        if (comptime !implemented.get_type) @compileError("RTCIceCandidateImpl declares no get_type: RTCIceCandidate.type is not implemented");
        return try RTCIceCandidateImpl.get_type(instance);
    }

    pub fn get_tcpType(instance: *runtime.Instance) anyerror!?RTCIceTcpCandidateType {
        if (comptime !implemented.get_tcpType) @compileError("RTCIceCandidateImpl declares no get_tcpType: RTCIceCandidate.tcpType is not implemented");
        return try RTCIceCandidateImpl.get_tcpType(instance);
    }

    pub fn get_relatedAddress(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_relatedAddress) @compileError("RTCIceCandidateImpl declares no get_relatedAddress: RTCIceCandidate.relatedAddress is not implemented");
        return try RTCIceCandidateImpl.get_relatedAddress(instance);
    }

    pub fn get_relatedPort(instance: *runtime.Instance) anyerror!?u16 {
        if (comptime !implemented.get_relatedPort) @compileError("RTCIceCandidateImpl declares no get_relatedPort: RTCIceCandidate.relatedPort is not implemented");
        return try RTCIceCandidateImpl.get_relatedPort(instance);
    }

    pub fn get_usernameFragment(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_usernameFragment) @compileError("RTCIceCandidateImpl declares no get_usernameFragment: RTCIceCandidate.usernameFragment is not implemented");
        return try RTCIceCandidateImpl.get_usernameFragment(instance);
    }

    pub fn get_relayProtocol(instance: *runtime.Instance) anyerror!?RTCIceServerTransportProtocol {
        if (comptime !implemented.get_relayProtocol) @compileError("RTCIceCandidateImpl declares no get_relayProtocol: RTCIceCandidate.relayProtocol is not implemented");
        return try RTCIceCandidateImpl.get_relayProtocol(instance);
    }

    pub fn get_url(instance: *runtime.Instance) anyerror!?runtime.USVString {
        if (comptime !implemented.get_url) @compileError("RTCIceCandidateImpl declares no get_url: RTCIceCandidate.url is not implemented");
        return try RTCIceCandidateImpl.get_url(instance);
    }

    pub fn call_toJSON(instance: *runtime.Instance) anyerror!RTCIceCandidateInit {
        if (comptime !implemented.call_toJSON) @compileError("RTCIceCandidateImpl declares no call_toJSON: RTCIceCandidate.toJSON is not implemented");
        return try RTCIceCandidateImpl.call_toJSON(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_candidate = false, // RTCIceCandidateImpl.get_candidate is a NotImplemented stub
        .get_sdpMid = @hasDecl(RTCIceCandidateImpl, "get_sdpMid"),
        .get_sdpMLineIndex = @hasDecl(RTCIceCandidateImpl, "get_sdpMLineIndex"),
        .get_foundation = @hasDecl(RTCIceCandidateImpl, "get_foundation"),
        .get_component = @hasDecl(RTCIceCandidateImpl, "get_component"),
        .get_priority = @hasDecl(RTCIceCandidateImpl, "get_priority"),
        .get_address = @hasDecl(RTCIceCandidateImpl, "get_address"),
        .get_protocol = @hasDecl(RTCIceCandidateImpl, "get_protocol"),
        .get_port = @hasDecl(RTCIceCandidateImpl, "get_port"),
        .get_type = @hasDecl(RTCIceCandidateImpl, "get_type"),
        .get_tcpType = @hasDecl(RTCIceCandidateImpl, "get_tcpType"),
        .get_relatedAddress = @hasDecl(RTCIceCandidateImpl, "get_relatedAddress"),
        .get_relatedPort = @hasDecl(RTCIceCandidateImpl, "get_relatedPort"),
        .get_usernameFragment = @hasDecl(RTCIceCandidateImpl, "get_usernameFragment"),
        .get_relayProtocol = @hasDecl(RTCIceCandidateImpl, "get_relayProtocol"),
        .get_url = @hasDecl(RTCIceCandidateImpl, "get_url"),
        .call_toJSON = false, // RTCIceCandidateImpl.call_toJSON is a NotImplemented stub
        .call_constructor = @hasDecl(RTCIceCandidateImpl, "call_constructor"),
    };
};
