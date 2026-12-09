//! Generated from: presentation-api.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const PresentationImpl = @import("impls").Presentation;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const PresentationRequest = @import("interfaces").PresentationRequest;
const PresentationReceiver = @import("interfaces").PresentationReceiver;

pub const Presentation = struct {
    pub const Meta = struct {
        pub const name = "Presentation";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "SecureContext" },
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("Presentation", implemented, .{
            .{ "defaultRequest", "get_defaultRequest", "set_defaultRequest" },
            .{ "receiver", "get_receiver", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("Presentation", implemented, .{
            .{ "defaultRequest", "get_defaultRequest", "set_defaultRequest" },
            .{ "receiver", "get_receiver", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("Presentation", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*PresentationImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_defaultRequest = if (implemented.get_defaultRequest) &get_defaultRequest else null,
        .get_receiver = if (implemented.get_receiver) &get_receiver else null,

        .set_defaultRequest = if (implemented.set_defaultRequest) &set_defaultRequest else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("Presentation has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(PresentationImpl, "init") and @hasDecl(PresentationImpl, "initOwn")) @compileError("PresentationImpl defines both init and initOwn");
        if (comptime @hasDecl(PresentationImpl, "init")) return PresentationImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(PresentationImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try PresentationImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(PresentationImpl, "init")) return false;
        if (comptime @hasDecl(PresentationImpl, "construction_args")) {
            inline for (PresentationImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(PresentationImpl, "deinit") and @hasDecl(PresentationImpl, "deinitOwn")) @compileError("PresentationImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(PresentationImpl, "deinit")) return PresentationImpl.deinit(instance);
        if (comptime @hasDecl(PresentationImpl, "deinitOwn")) PresentationImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "Presentation")) {
            if (comptime @hasDecl(impls.Presentation, "installHooks")) impls.Presentation.installHooks();
        }
    }

    pub fn get_defaultRequest(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_defaultRequest) @compileError("PresentationImpl declares no get_defaultRequest: Presentation.defaultRequest is not implemented");
        return try PresentationImpl.get_defaultRequest(instance);
    }

    pub fn set_defaultRequest(instance: *runtime.Instance, value: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.set_defaultRequest) @compileError("PresentationImpl declares no set_defaultRequest: Presentation.defaultRequest is not implemented");
        try PresentationImpl.set_defaultRequest(instance, value);
    }

    pub fn get_receiver(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_receiver) @compileError("PresentationImpl declares no get_receiver: Presentation.receiver is not implemented");
        return try PresentationImpl.get_receiver(instance);
    }

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "set_defaultRequest", 0, "PresentationRequest" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_defaultRequest = false, // hidden: PresentationImpl.set_defaultRequest is a NotImplemented stub
        .set_defaultRequest = false, // PresentationImpl.set_defaultRequest is a NotImplemented stub
        .get_receiver = @hasDecl(PresentationImpl, "get_receiver"),
    };
};
