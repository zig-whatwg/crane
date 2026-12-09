//! Generated from: webaudio.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const BiquadFilterNodeImpl = @import("impls").BiquadFilterNode;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const AudioNode = @import("interfaces").AudioNode;
const BaseAudioContext = @import("interfaces").BaseAudioContext;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const ChannelCountMode = @import("enums").ChannelCountMode;
const Event = @import("interfaces").Event;
const Observable = @import("interfaces").Observable;
const BiquadFilterOptions = @import("dictionaries").BiquadFilterOptions;
const BiquadFilterType = @import("enums").BiquadFilterType;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const AudioParam = @import("interfaces").AudioParam;
const EventListener = @import("interfaces").EventListener;
const ChannelInterpretation = @import("enums").ChannelInterpretation;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const DOMString = @import("typedefs").DOMString;

pub const BiquadFilterNode = struct {
    pub const Meta = struct {
        pub const name = "BiquadFilterNode";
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
        pub const properties = webidl.exposure.attributes("BiquadFilterNode", implemented, .{
            .{ "type", "get_type", "set_type" },
            .{ "frequency", "get_frequency", null },
            .{ "detune", "get_detune", null },
            .{ "Q", "get_Q", null },
            .{ "gain", "get_gain", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getFrequencyResponse", "call_getFrequencyResponse", 3 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getFrequencyResponse",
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
        pub const eager_properties = webidl.exposure.attributes("BiquadFilterNode", implemented, .{
            .{ "type", "get_type", "set_type" },
            .{ "frequency", "get_frequency", null },
            .{ "detune", "get_detune", null },
            .{ "Q", "get_Q", null },
            .{ "gain", "get_gain", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("BiquadFilterNode", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*BiquadFilterNodeImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_Q = if (implemented.get_Q) &get_Q else null,
        .get_detune = if (implemented.get_detune) &get_detune else null,
        .get_frequency = if (implemented.get_frequency) &get_frequency else null,
        .get_gain = if (implemented.get_gain) &get_gain else null,
        .get_type = if (implemented.get_type) &get_type else null,

        .set_type = if (implemented.set_type) &set_type else null,

        .call_getFrequencyResponse = if (implemented.call_getFrequencyResponse) &call_getFrequencyResponse else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("BiquadFilterNode has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(BiquadFilterNodeImpl, "init") and @hasDecl(BiquadFilterNodeImpl, "initOwn")) @compileError("BiquadFilterNodeImpl defines both init and initOwn");
        if (comptime @hasDecl(BiquadFilterNodeImpl, "init")) return BiquadFilterNodeImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(BiquadFilterNodeImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try BiquadFilterNodeImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(BiquadFilterNodeImpl, "init")) return false;
        if (comptime @hasDecl(BiquadFilterNodeImpl, "construction_args")) {
            inline for (BiquadFilterNodeImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(BiquadFilterNodeImpl, "deinit") and @hasDecl(BiquadFilterNodeImpl, "deinitOwn")) @compileError("BiquadFilterNodeImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(BiquadFilterNodeImpl, "deinit")) return BiquadFilterNodeImpl.deinit(instance);
        if (comptime @hasDecl(BiquadFilterNodeImpl, "deinitOwn")) BiquadFilterNodeImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "BiquadFilterNode")) {
            if (comptime @hasDecl(impls.BiquadFilterNode, "installHooks")) impls.BiquadFilterNode.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, context: *runtime.Instance, options: webidl.Opt(BiquadFilterOptions)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("BiquadFilterNodeImpl declares no call_constructor: BiquadFilterNode's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(BiquadFilterNodeImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try BiquadFilterNodeImpl.call_constructor(instance, context, options);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try BiquadFilterNodeImpl.call_constructor(ctx, context, options);
        }
    }

    /// WebIDL interface types: the interface each interface-typed constructor
    /// argument converts to (ConstructorArgs variant - "" for a sole
    /// constructor -, argument index, interface).
    pub const constructor_interface_arguments = .{
        .{ "", 0, "BaseAudioContext" },
    };

    pub fn get_type(instance: *runtime.Instance) anyerror!BiquadFilterType {
        if (comptime !implemented.get_type) @compileError("BiquadFilterNodeImpl declares no get_type: BiquadFilterNode.type is not implemented");
        return try BiquadFilterNodeImpl.get_type(instance);
    }

    pub fn set_type(instance: *runtime.Instance, value: BiquadFilterType) anyerror!void {
        if (comptime !implemented.set_type) @compileError("BiquadFilterNodeImpl declares no set_type: BiquadFilterNode.type is not implemented");
        try BiquadFilterNodeImpl.set_type(instance, value);
    }

    pub fn get_frequency(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_frequency) @compileError("BiquadFilterNodeImpl declares no get_frequency: BiquadFilterNode.frequency is not implemented");
        return try BiquadFilterNodeImpl.get_frequency(instance);
    }

    pub fn get_detune(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_detune) @compileError("BiquadFilterNodeImpl declares no get_detune: BiquadFilterNode.detune is not implemented");
        return try BiquadFilterNodeImpl.get_detune(instance);
    }

    pub fn get_Q(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_Q) @compileError("BiquadFilterNodeImpl declares no get_Q: BiquadFilterNode.Q is not implemented");
        return try BiquadFilterNodeImpl.get_Q(instance);
    }

    pub fn get_gain(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_gain) @compileError("BiquadFilterNodeImpl declares no get_gain: BiquadFilterNode.gain is not implemented");
        return try BiquadFilterNodeImpl.get_gain(instance);
    }

    pub fn call_getFrequencyResponse(instance: *runtime.Instance, frequencyHz: runtime.JSValue, magResponse: runtime.JSValue, phaseResponse: runtime.JSValue) anyerror!void {
        if (comptime !implemented.call_getFrequencyResponse) @compileError("BiquadFilterNodeImpl declares no call_getFrequencyResponse: BiquadFilterNode.getFrequencyResponse is not implemented");

        return try BiquadFilterNodeImpl.call_getFrequencyResponse(instance, frequencyHz, magResponse, phaseResponse);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_type = false, // BiquadFilterNodeImpl.get_type is a NotImplemented stub
        .set_type = false, // BiquadFilterNodeImpl.set_type is a NotImplemented stub
        .get_frequency = false, // BiquadFilterNodeImpl.get_frequency is a NotImplemented stub
        .get_detune = false, // BiquadFilterNodeImpl.get_detune is a NotImplemented stub
        .get_Q = false, // BiquadFilterNodeImpl.get_Q is a NotImplemented stub
        .get_gain = false, // BiquadFilterNodeImpl.get_gain is a NotImplemented stub
        .call_getFrequencyResponse = false, // BiquadFilterNodeImpl.call_getFrequencyResponse is a NotImplemented stub
        .call_constructor = @hasDecl(BiquadFilterNodeImpl, "call_constructor"),
    };
};
