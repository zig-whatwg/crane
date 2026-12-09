//! Generated from: webaudio.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const PannerNodeImpl = @import("impls").PannerNode;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const AudioNode = @import("interfaces").AudioNode;
const DOMString = @import("typedefs").DOMString;
const BaseAudioContext = @import("interfaces").BaseAudioContext;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const DistanceModelType = @import("enums").DistanceModelType;
const ChannelCountMode = @import("enums").ChannelCountMode;
const Event = @import("interfaces").Event;
const Observable = @import("interfaces").Observable;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const AudioParam = @import("interfaces").AudioParam;
const PanningModelType = @import("enums").PanningModelType;
const PannerOptions = @import("dictionaries").PannerOptions;
const EventListener = @import("interfaces").EventListener;
const ChannelInterpretation = @import("enums").ChannelInterpretation;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;

pub const PannerNode = struct {
    pub const Meta = struct {
        pub const name = "PannerNode";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = AudioNode.State;
        pub const ParentInterface = AudioNode;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("PannerNode", implemented, .{
            .{ "panningModel", "get_panningModel", "set_panningModel" },
            .{ "positionX", "get_positionX", null },
            .{ "positionY", "get_positionY", null },
            .{ "positionZ", "get_positionZ", null },
            .{ "orientationX", "get_orientationX", null },
            .{ "orientationY", "get_orientationY", null },
            .{ "orientationZ", "get_orientationZ", null },
            .{ "distanceModel", "get_distanceModel", "set_distanceModel" },
            .{ "refDistance", "get_refDistance", "set_refDistance" },
            .{ "maxDistance", "get_maxDistance", "set_maxDistance" },
            .{ "rolloffFactor", "get_rolloffFactor", "set_rolloffFactor" },
            .{ "coneInnerAngle", "get_coneInnerAngle", "set_coneInnerAngle" },
            .{ "coneOuterAngle", "get_coneOuterAngle", "set_coneOuterAngle" },
            .{ "coneOuterGain", "get_coneOuterGain", "set_coneOuterGain" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "setPosition", "call_setPosition", 3 },
            .{ "setOrientation", "call_setOrientation", 3 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "setPosition",
            "setOrientation",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
            "connect",
            "connect",
            "disconnect",
            "disconnect",
            "disconnect",
            "disconnect",
            "disconnect",
            "disconnect",
            "disconnect",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("PannerNode", implemented, .{
            .{ "panningModel", "get_panningModel", "set_panningModel" },
            .{ "positionX", "get_positionX", null },
            .{ "positionY", "get_positionY", null },
            .{ "positionZ", "get_positionZ", null },
            .{ "orientationX", "get_orientationX", null },
            .{ "orientationY", "get_orientationY", null },
            .{ "orientationZ", "get_orientationZ", null },
            .{ "distanceModel", "get_distanceModel", "set_distanceModel" },
            .{ "refDistance", "get_refDistance", "set_refDistance" },
            .{ "maxDistance", "get_maxDistance", "set_maxDistance" },
            .{ "rolloffFactor", "get_rolloffFactor", "set_rolloffFactor" },
            .{ "coneInnerAngle", "get_coneInnerAngle", "set_coneInnerAngle" },
            .{ "coneOuterAngle", "get_coneOuterAngle", "set_coneOuterAngle" },
            .{ "coneOuterGain", "get_coneOuterGain", "set_coneOuterGain" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("PannerNode", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*PannerNodeImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_coneInnerAngle = if (implemented.get_coneInnerAngle) &get_coneInnerAngle else null,
        .get_coneOuterAngle = if (implemented.get_coneOuterAngle) &get_coneOuterAngle else null,
        .get_coneOuterGain = if (implemented.get_coneOuterGain) &get_coneOuterGain else null,
        .get_distanceModel = if (implemented.get_distanceModel) &get_distanceModel else null,
        .get_maxDistance = if (implemented.get_maxDistance) &get_maxDistance else null,
        .get_orientationX = if (implemented.get_orientationX) &get_orientationX else null,
        .get_orientationY = if (implemented.get_orientationY) &get_orientationY else null,
        .get_orientationZ = if (implemented.get_orientationZ) &get_orientationZ else null,
        .get_panningModel = if (implemented.get_panningModel) &get_panningModel else null,
        .get_positionX = if (implemented.get_positionX) &get_positionX else null,
        .get_positionY = if (implemented.get_positionY) &get_positionY else null,
        .get_positionZ = if (implemented.get_positionZ) &get_positionZ else null,
        .get_refDistance = if (implemented.get_refDistance) &get_refDistance else null,
        .get_rolloffFactor = if (implemented.get_rolloffFactor) &get_rolloffFactor else null,

        .set_coneInnerAngle = if (implemented.set_coneInnerAngle) &set_coneInnerAngle else null,
        .set_coneOuterAngle = if (implemented.set_coneOuterAngle) &set_coneOuterAngle else null,
        .set_coneOuterGain = if (implemented.set_coneOuterGain) &set_coneOuterGain else null,
        .set_distanceModel = if (implemented.set_distanceModel) &set_distanceModel else null,
        .set_maxDistance = if (implemented.set_maxDistance) &set_maxDistance else null,
        .set_panningModel = if (implemented.set_panningModel) &set_panningModel else null,
        .set_refDistance = if (implemented.set_refDistance) &set_refDistance else null,
        .set_rolloffFactor = if (implemented.set_rolloffFactor) &set_rolloffFactor else null,

        .call_setOrientation = if (implemented.call_setOrientation) &call_setOrientation else null,
        .call_setPosition = if (implemented.call_setPosition) &call_setPosition else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("PannerNode has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(PannerNodeImpl, "init") and @hasDecl(PannerNodeImpl, "initOwn")) @compileError("PannerNodeImpl defines both init and initOwn");
        if (comptime @hasDecl(PannerNodeImpl, "init")) return PannerNodeImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(PannerNodeImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try PannerNodeImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(PannerNodeImpl, "init")) return false;
        if (comptime @hasDecl(PannerNodeImpl, "construction_args")) {
            inline for (PannerNodeImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(PannerNodeImpl, "deinit") and @hasDecl(PannerNodeImpl, "deinitOwn")) @compileError("PannerNodeImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(PannerNodeImpl, "deinit")) return PannerNodeImpl.deinit(instance);
        if (comptime @hasDecl(PannerNodeImpl, "deinitOwn")) PannerNodeImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "PannerNode")) {
            if (comptime @hasDecl(impls.PannerNode, "installHooks")) impls.PannerNode.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, context: *runtime.Instance, options: webidl.Opt(PannerOptions)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("PannerNodeImpl declares no call_constructor: PannerNode's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(PannerNodeImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try PannerNodeImpl.call_constructor(instance, context, options);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try PannerNodeImpl.call_constructor(ctx, context, options);
        }
    }

    /// WebIDL interface types: the interface each interface-typed constructor
    /// argument converts to (ConstructorArgs variant - "" for a sole
    /// constructor -, argument index, interface).
    pub const constructor_interface_arguments = .{
        .{ "", 0, "BaseAudioContext" },
    };

    pub fn get_panningModel(instance: *runtime.Instance) anyerror!PanningModelType {
        if (comptime !implemented.get_panningModel) @compileError("PannerNodeImpl declares no get_panningModel: PannerNode.panningModel is not implemented");
        return try PannerNodeImpl.get_panningModel(instance);
    }

    pub fn set_panningModel(instance: *runtime.Instance, value: PanningModelType) anyerror!void {
        if (comptime !implemented.set_panningModel) @compileError("PannerNodeImpl declares no set_panningModel: PannerNode.panningModel is not implemented");
        try PannerNodeImpl.set_panningModel(instance, value);
    }

    pub fn get_positionX(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_positionX) @compileError("PannerNodeImpl declares no get_positionX: PannerNode.positionX is not implemented");
        return try PannerNodeImpl.get_positionX(instance);
    }

    pub fn get_positionY(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_positionY) @compileError("PannerNodeImpl declares no get_positionY: PannerNode.positionY is not implemented");
        return try PannerNodeImpl.get_positionY(instance);
    }

    pub fn get_positionZ(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_positionZ) @compileError("PannerNodeImpl declares no get_positionZ: PannerNode.positionZ is not implemented");
        return try PannerNodeImpl.get_positionZ(instance);
    }

    pub fn get_orientationX(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_orientationX) @compileError("PannerNodeImpl declares no get_orientationX: PannerNode.orientationX is not implemented");
        return try PannerNodeImpl.get_orientationX(instance);
    }

    pub fn get_orientationY(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_orientationY) @compileError("PannerNodeImpl declares no get_orientationY: PannerNode.orientationY is not implemented");
        return try PannerNodeImpl.get_orientationY(instance);
    }

    pub fn get_orientationZ(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_orientationZ) @compileError("PannerNodeImpl declares no get_orientationZ: PannerNode.orientationZ is not implemented");
        return try PannerNodeImpl.get_orientationZ(instance);
    }

    pub fn get_distanceModel(instance: *runtime.Instance) anyerror!DistanceModelType {
        if (comptime !implemented.get_distanceModel) @compileError("PannerNodeImpl declares no get_distanceModel: PannerNode.distanceModel is not implemented");
        return try PannerNodeImpl.get_distanceModel(instance);
    }

    pub fn set_distanceModel(instance: *runtime.Instance, value: DistanceModelType) anyerror!void {
        if (comptime !implemented.set_distanceModel) @compileError("PannerNodeImpl declares no set_distanceModel: PannerNode.distanceModel is not implemented");
        try PannerNodeImpl.set_distanceModel(instance, value);
    }

    pub fn get_refDistance(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_refDistance) @compileError("PannerNodeImpl declares no get_refDistance: PannerNode.refDistance is not implemented");
        return try PannerNodeImpl.get_refDistance(instance);
    }

    pub fn set_refDistance(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_refDistance) @compileError("PannerNodeImpl declares no set_refDistance: PannerNode.refDistance is not implemented");
        try PannerNodeImpl.set_refDistance(instance, value);
    }

    pub fn get_maxDistance(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_maxDistance) @compileError("PannerNodeImpl declares no get_maxDistance: PannerNode.maxDistance is not implemented");
        return try PannerNodeImpl.get_maxDistance(instance);
    }

    pub fn set_maxDistance(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_maxDistance) @compileError("PannerNodeImpl declares no set_maxDistance: PannerNode.maxDistance is not implemented");
        try PannerNodeImpl.set_maxDistance(instance, value);
    }

    pub fn get_rolloffFactor(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_rolloffFactor) @compileError("PannerNodeImpl declares no get_rolloffFactor: PannerNode.rolloffFactor is not implemented");
        return try PannerNodeImpl.get_rolloffFactor(instance);
    }

    pub fn set_rolloffFactor(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_rolloffFactor) @compileError("PannerNodeImpl declares no set_rolloffFactor: PannerNode.rolloffFactor is not implemented");
        try PannerNodeImpl.set_rolloffFactor(instance, value);
    }

    pub fn get_coneInnerAngle(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_coneInnerAngle) @compileError("PannerNodeImpl declares no get_coneInnerAngle: PannerNode.coneInnerAngle is not implemented");
        return try PannerNodeImpl.get_coneInnerAngle(instance);
    }

    pub fn set_coneInnerAngle(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_coneInnerAngle) @compileError("PannerNodeImpl declares no set_coneInnerAngle: PannerNode.coneInnerAngle is not implemented");
        try PannerNodeImpl.set_coneInnerAngle(instance, value);
    }

    pub fn get_coneOuterAngle(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_coneOuterAngle) @compileError("PannerNodeImpl declares no get_coneOuterAngle: PannerNode.coneOuterAngle is not implemented");
        return try PannerNodeImpl.get_coneOuterAngle(instance);
    }

    pub fn set_coneOuterAngle(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_coneOuterAngle) @compileError("PannerNodeImpl declares no set_coneOuterAngle: PannerNode.coneOuterAngle is not implemented");
        try PannerNodeImpl.set_coneOuterAngle(instance, value);
    }

    pub fn get_coneOuterGain(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_coneOuterGain) @compileError("PannerNodeImpl declares no get_coneOuterGain: PannerNode.coneOuterGain is not implemented");
        return try PannerNodeImpl.get_coneOuterGain(instance);
    }

    pub fn set_coneOuterGain(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_coneOuterGain) @compileError("PannerNodeImpl declares no set_coneOuterGain: PannerNode.coneOuterGain is not implemented");
        try PannerNodeImpl.set_coneOuterGain(instance, value);
    }

    pub fn call_setOrientation(instance: *runtime.Instance, x: f32, y: f32, z: f32) anyerror!void {
        if (comptime !implemented.call_setOrientation) @compileError("PannerNodeImpl declares no call_setOrientation: PannerNode.setOrientation is not implemented");

        return try PannerNodeImpl.call_setOrientation(instance, x, y, z);
    }

    pub fn call_setPosition(instance: *runtime.Instance, x: f32, y: f32, z: f32) anyerror!void {
        if (comptime !implemented.call_setPosition) @compileError("PannerNodeImpl declares no call_setPosition: PannerNode.setPosition is not implemented");

        return try PannerNodeImpl.call_setPosition(instance, x, y, z);
    }

    /// WebIDL `double` and `float` (not `unrestricted`): the values NaN and
    /// the infinities throw a TypeError for (bit i = argument i; an attribute
    /// setter's value is bit 0).
    pub const restricted_floats = .{
        .{ "set_refDistance", 0b1 },
        .{ "set_maxDistance", 0b1 },
        .{ "set_rolloffFactor", 0b1 },
        .{ "set_coneInnerAngle", 0b1 },
        .{ "set_coneOuterAngle", 0b1 },
        .{ "set_coneOuterGain", 0b1 },
        .{ "call_setOrientation", 0b111 },
        .{ "call_setPosition", 0b111 },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_panningModel = false, // PannerNodeImpl.get_panningModel is a NotImplemented stub
        .set_panningModel = false, // PannerNodeImpl.set_panningModel is a NotImplemented stub
        .get_positionX = false, // PannerNodeImpl.get_positionX is a NotImplemented stub
        .get_positionY = false, // PannerNodeImpl.get_positionY is a NotImplemented stub
        .get_positionZ = false, // PannerNodeImpl.get_positionZ is a NotImplemented stub
        .get_orientationX = false, // PannerNodeImpl.get_orientationX is a NotImplemented stub
        .get_orientationY = false, // PannerNodeImpl.get_orientationY is a NotImplemented stub
        .get_orientationZ = false, // PannerNodeImpl.get_orientationZ is a NotImplemented stub
        .get_distanceModel = false, // PannerNodeImpl.get_distanceModel is a NotImplemented stub
        .set_distanceModel = false, // PannerNodeImpl.set_distanceModel is a NotImplemented stub
        .get_refDistance = false, // PannerNodeImpl.get_refDistance is a NotImplemented stub
        .set_refDistance = false, // PannerNodeImpl.set_refDistance is a NotImplemented stub
        .get_maxDistance = false, // PannerNodeImpl.get_maxDistance is a NotImplemented stub
        .set_maxDistance = false, // PannerNodeImpl.set_maxDistance is a NotImplemented stub
        .get_rolloffFactor = false, // PannerNodeImpl.get_rolloffFactor is a NotImplemented stub
        .set_rolloffFactor = false, // PannerNodeImpl.set_rolloffFactor is a NotImplemented stub
        .get_coneInnerAngle = false, // PannerNodeImpl.get_coneInnerAngle is a NotImplemented stub
        .set_coneInnerAngle = false, // PannerNodeImpl.set_coneInnerAngle is a NotImplemented stub
        .get_coneOuterAngle = false, // PannerNodeImpl.get_coneOuterAngle is a NotImplemented stub
        .set_coneOuterAngle = false, // PannerNodeImpl.set_coneOuterAngle is a NotImplemented stub
        .get_coneOuterGain = false, // PannerNodeImpl.get_coneOuterGain is a NotImplemented stub
        .set_coneOuterGain = false, // PannerNodeImpl.set_coneOuterGain is a NotImplemented stub
        .call_setOrientation = false, // PannerNodeImpl.call_setOrientation is a NotImplemented stub
        .call_setPosition = false, // PannerNodeImpl.call_setPosition is a NotImplemented stub
        .call_constructor = @hasDecl(PannerNodeImpl, "call_constructor"),
    };
};
