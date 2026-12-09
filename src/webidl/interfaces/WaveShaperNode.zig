//! Generated from: webaudio.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const WaveShaperNodeImpl = @import("impls").WaveShaperNode;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const AudioNode = @import("interfaces").AudioNode;
const BaseAudioContext = @import("interfaces").BaseAudioContext;
const WaveShaperOptions = @import("dictionaries").WaveShaperOptions;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const ChannelCountMode = @import("enums").ChannelCountMode;
const Event = @import("interfaces").Event;
const Observable = @import("interfaces").Observable;
const OverSampleType = @import("enums").OverSampleType;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const AudioParam = @import("interfaces").AudioParam;
const ChannelInterpretation = @import("enums").ChannelInterpretation;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const DOMString = @import("typedefs").DOMString;

pub const WaveShaperNode = struct {
    pub const Meta = struct {
        pub const name = "WaveShaperNode";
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
        pub const properties = webidl.exposure.attributes("WaveShaperNode", implemented, .{
            .{ "curve", "get_curve", "set_curve" },
            .{ "oversample", "get_oversample", "set_oversample" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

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
        pub const eager_properties = webidl.exposure.attributes("WaveShaperNode", implemented, .{
            .{ "curve", "get_curve", "set_curve" },
            .{ "oversample", "get_oversample", "set_oversample" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("WaveShaperNode", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*WaveShaperNodeImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_curve = if (implemented.get_curve) &get_curve else null,
        .get_oversample = if (implemented.get_oversample) &get_oversample else null,

        .set_curve = if (implemented.set_curve) &set_curve else null,
        .set_oversample = if (implemented.set_oversample) &set_oversample else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("WaveShaperNode has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(WaveShaperNodeImpl, "init") and @hasDecl(WaveShaperNodeImpl, "initOwn")) @compileError("WaveShaperNodeImpl defines both init and initOwn");
        if (comptime @hasDecl(WaveShaperNodeImpl, "init")) return WaveShaperNodeImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(WaveShaperNodeImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try WaveShaperNodeImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(WaveShaperNodeImpl, "init")) return false;
        if (comptime @hasDecl(WaveShaperNodeImpl, "construction_args")) {
            inline for (WaveShaperNodeImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(WaveShaperNodeImpl, "deinit") and @hasDecl(WaveShaperNodeImpl, "deinitOwn")) @compileError("WaveShaperNodeImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(WaveShaperNodeImpl, "deinit")) return WaveShaperNodeImpl.deinit(instance);
        if (comptime @hasDecl(WaveShaperNodeImpl, "deinitOwn")) WaveShaperNodeImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "WaveShaperNode")) {
            if (comptime @hasDecl(impls.WaveShaperNode, "installHooks")) impls.WaveShaperNode.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, context: *runtime.Instance, options: webidl.Opt(WaveShaperOptions)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("WaveShaperNodeImpl declares no call_constructor: WaveShaperNode's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(WaveShaperNodeImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try WaveShaperNodeImpl.call_constructor(instance, context, options);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try WaveShaperNodeImpl.call_constructor(ctx, context, options);
        }
    }

    /// WebIDL interface types: the interface each interface-typed constructor
    /// argument converts to (ConstructorArgs variant - "" for a sole
    /// constructor -, argument index, interface).
    pub const constructor_interface_arguments = .{
        .{ "", 0, "BaseAudioContext" },
    };

    pub fn get_curve(instance: *runtime.Instance) anyerror!?runtime.JSValue {
        if (comptime !implemented.get_curve) @compileError("WaveShaperNodeImpl declares no get_curve: WaveShaperNode.curve is not implemented");
        return try WaveShaperNodeImpl.get_curve(instance);
    }

    pub fn set_curve(instance: *runtime.Instance, value: ?runtime.JSValue) anyerror!void {
        if (comptime !implemented.set_curve) @compileError("WaveShaperNodeImpl declares no set_curve: WaveShaperNode.curve is not implemented");
        try WaveShaperNodeImpl.set_curve(instance, value);
    }

    pub fn get_oversample(instance: *runtime.Instance) anyerror!OverSampleType {
        if (comptime !implemented.get_oversample) @compileError("WaveShaperNodeImpl declares no get_oversample: WaveShaperNode.oversample is not implemented");
        return try WaveShaperNodeImpl.get_oversample(instance);
    }

    pub fn set_oversample(instance: *runtime.Instance, value: OverSampleType) anyerror!void {
        if (comptime !implemented.set_oversample) @compileError("WaveShaperNodeImpl declares no set_oversample: WaveShaperNode.oversample is not implemented");
        try WaveShaperNodeImpl.set_oversample(instance, value);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_curve = false, // hidden: WaveShaperNodeImpl.set_curve is a NotImplemented stub
        .set_curve = false, // WaveShaperNodeImpl.set_curve is a NotImplemented stub
        .get_oversample = false, // WaveShaperNodeImpl.get_oversample is a NotImplemented stub
        .set_oversample = false, // WaveShaperNodeImpl.set_oversample is a NotImplemented stub
        .call_constructor = @hasDecl(WaveShaperNodeImpl, "call_constructor"),
    };
};
