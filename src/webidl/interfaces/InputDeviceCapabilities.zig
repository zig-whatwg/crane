//! Generated from: input-device-capabilities.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const InputDeviceCapabilitiesImpl = @import("impls").InputDeviceCapabilities;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const InputDeviceCapabilitiesInit = @import("dictionaries").InputDeviceCapabilitiesInit;

pub const InputDeviceCapabilities = struct {
    pub const Meta = struct {
        pub const name = "InputDeviceCapabilities";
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
        pub const properties = webidl.exposure.attributes("InputDeviceCapabilities", implemented, .{
            .{ "firesTouchEvents", "get_firesTouchEvents", null },
            .{ "pointerMovementScrolls", "get_pointerMovementScrolls", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("InputDeviceCapabilities", implemented, .{
            .{ "firesTouchEvents", "get_firesTouchEvents", null },
            .{ "pointerMovementScrolls", "get_pointerMovementScrolls", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("InputDeviceCapabilities", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*InputDeviceCapabilitiesImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_firesTouchEvents = if (implemented.get_firesTouchEvents) &get_firesTouchEvents else null,
        .get_pointerMovementScrolls = if (implemented.get_pointerMovementScrolls) &get_pointerMovementScrolls else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("InputDeviceCapabilities has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(InputDeviceCapabilitiesImpl, "init") and @hasDecl(InputDeviceCapabilitiesImpl, "initOwn")) @compileError("InputDeviceCapabilitiesImpl defines both init and initOwn");
        if (comptime @hasDecl(InputDeviceCapabilitiesImpl, "init")) return InputDeviceCapabilitiesImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(InputDeviceCapabilitiesImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try InputDeviceCapabilitiesImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(InputDeviceCapabilitiesImpl, "init")) return false;
        if (comptime @hasDecl(InputDeviceCapabilitiesImpl, "construction_args")) {
            inline for (InputDeviceCapabilitiesImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(InputDeviceCapabilitiesImpl, "deinit") and @hasDecl(InputDeviceCapabilitiesImpl, "deinitOwn")) @compileError("InputDeviceCapabilitiesImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(InputDeviceCapabilitiesImpl, "deinit")) return InputDeviceCapabilitiesImpl.deinit(instance);
        if (comptime @hasDecl(InputDeviceCapabilitiesImpl, "deinitOwn")) InputDeviceCapabilitiesImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "InputDeviceCapabilities")) {
            if (comptime @hasDecl(impls.InputDeviceCapabilities, "installHooks")) impls.InputDeviceCapabilities.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, deviceInitDict: webidl.Opt(InputDeviceCapabilitiesInit)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("InputDeviceCapabilitiesImpl declares no call_constructor: InputDeviceCapabilities's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(InputDeviceCapabilitiesImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try InputDeviceCapabilitiesImpl.call_constructor(instance, deviceInitDict);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try InputDeviceCapabilitiesImpl.call_constructor(ctx, deviceInitDict);
        }
    }

    pub fn get_firesTouchEvents(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_firesTouchEvents) @compileError("InputDeviceCapabilitiesImpl declares no get_firesTouchEvents: InputDeviceCapabilities.firesTouchEvents is not implemented");
        return try InputDeviceCapabilitiesImpl.get_firesTouchEvents(instance);
    }

    pub fn get_pointerMovementScrolls(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_pointerMovementScrolls) @compileError("InputDeviceCapabilitiesImpl declares no get_pointerMovementScrolls: InputDeviceCapabilities.pointerMovementScrolls is not implemented");
        return try InputDeviceCapabilitiesImpl.get_pointerMovementScrolls(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_firesTouchEvents = false, // InputDeviceCapabilitiesImpl.get_firesTouchEvents is a NotImplemented stub
        .get_pointerMovementScrolls = false, // InputDeviceCapabilitiesImpl.get_pointerMovementScrolls is a NotImplemented stub
        .call_constructor = @hasDecl(InputDeviceCapabilitiesImpl, "call_constructor"),
    };
};
