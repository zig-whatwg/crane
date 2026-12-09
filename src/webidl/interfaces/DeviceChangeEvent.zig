//! Generated from: mediacapture-streams.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const DeviceChangeEventImpl = @import("impls").DeviceChangeEvent;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Event = @import("interfaces").Event;
const MediaDeviceInfo = @import("interfaces").MediaDeviceInfo;
const EventTarget = @import("interfaces").EventTarget;
const DeviceChangeEventInit = @import("dictionaries").DeviceChangeEventInit;
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const EventInit = @import("dictionaries").EventInit;
const DOMString = @import("typedefs").DOMString;

pub const DeviceChangeEvent = struct {
    pub const Meta = struct {
        pub const name = "DeviceChangeEvent";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = Event.State;
        pub const ParentInterface = Event;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("DeviceChangeEvent", implemented, .{
            .{ "devices", "get_devices", null },
            .{ "userInsertedDevices", "get_userInsertedDevices", null },
        });

        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and
        /// the binding gives each isolated world a frozen array of its own.
        pub const frozen_array_attributes = .{
            "devices",
            "userInsertedDevices",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "composedPath",
            "stopPropagation",
            "stopImmediatePropagation",
            "preventDefault",
            "initEvent",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("DeviceChangeEvent", implemented, .{
            .{ "devices", "get_devices", null },
            .{ "userInsertedDevices", "get_userInsertedDevices", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("DeviceChangeEvent", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_devices: ?runtime.JSValue = null,
            cached_userInsertedDevices: ?runtime.JSValue = null,
            _internal: ?*DeviceChangeEventImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_devices = if (implemented.get_devices) &get_devices else null,
        .get_userInsertedDevices = if (implemented.get_userInsertedDevices) &get_userInsertedDevices else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("DeviceChangeEvent has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(DeviceChangeEventImpl, "init") and @hasDecl(DeviceChangeEventImpl, "initOwn")) @compileError("DeviceChangeEventImpl defines both init and initOwn");
        if (comptime @hasDecl(DeviceChangeEventImpl, "init")) return DeviceChangeEventImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(DeviceChangeEventImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try DeviceChangeEventImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(DeviceChangeEventImpl, "init")) return false;
        if (comptime @hasDecl(DeviceChangeEventImpl, "construction_args")) {
            inline for (DeviceChangeEventImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(DeviceChangeEventImpl, "deinit") and @hasDecl(DeviceChangeEventImpl, "deinitOwn")) @compileError("DeviceChangeEventImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(DeviceChangeEventImpl, "deinit")) return DeviceChangeEventImpl.deinit(instance);
        if (comptime @hasDecl(DeviceChangeEventImpl, "deinitOwn")) DeviceChangeEventImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "DeviceChangeEvent")) {
            if (comptime @hasDecl(impls.DeviceChangeEvent, "installHooks")) impls.DeviceChangeEvent.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, @"type": runtime.DOMString, eventInitDict: webidl.Opt(DeviceChangeEventInit)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("DeviceChangeEventImpl declares no call_constructor: DeviceChangeEvent's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(DeviceChangeEventImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try DeviceChangeEventImpl.call_constructor(instance, @"type", eventInitDict);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try DeviceChangeEventImpl.call_constructor(ctx, @"type", eventInitDict);
        }
    }

    /// Extended attributes: [SameObject]
    pub fn get_devices(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_devices) @compileError("DeviceChangeEventImpl declares no get_devices: DeviceChangeEvent.devices is not implemented");
        return try DeviceChangeEventImpl.get_devices(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_userInsertedDevices(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_userInsertedDevices) @compileError("DeviceChangeEventImpl declares no get_userInsertedDevices: DeviceChangeEvent.userInsertedDevices is not implemented");
        return try DeviceChangeEventImpl.get_userInsertedDevices(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_devices = false, // DeviceChangeEventImpl.get_devices is a NotImplemented stub
        .get_userInsertedDevices = false, // DeviceChangeEventImpl.get_userInsertedDevices is a NotImplemented stub
        .call_constructor = @hasDecl(DeviceChangeEventImpl, "call_constructor"),
    };
};
