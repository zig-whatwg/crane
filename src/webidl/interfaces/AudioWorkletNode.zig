//! Generated from: webaudio.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const AudioWorkletNodeImpl = @import("impls").AudioWorkletNode;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const AudioNode = @import("interfaces").AudioNode;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const BaseAudioContext = @import("interfaces").BaseAudioContext;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const ChannelCountMode = @import("enums").ChannelCountMode;
const AudioParamMap = @import("interfaces").AudioParamMap;
const AudioWorkletNodeOptions = @import("dictionaries").AudioWorkletNodeOptions;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const AudioParam = @import("interfaces").AudioParam;
const ChannelInterpretation = @import("enums").ChannelInterpretation;
const MessagePort = @import("interfaces").MessagePort;
const DOMString = @import("typedefs").DOMString;
const EventHandler = @import("typedefs").EventHandler;

pub const AudioWorkletNode = struct {
    pub const Meta = struct {
        pub const name = "AudioWorkletNode";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = AudioNode.State;
        pub const ParentInterface = AudioNode;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("AudioWorkletNode", implemented, .{
            .{ "parameters", "get_parameters", null },
            .{ "port", "get_port", null },
            .{ "onprocessorerror", "get_onprocessorerror", "set_onprocessorerror" },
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
        pub const eager_properties = webidl.exposure.attributes("AudioWorkletNode", implemented, .{
            .{ "parameters", "get_parameters", null },
            .{ "port", "get_port", null },
            .{ "onprocessorerror", "get_onprocessorerror", "set_onprocessorerror" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("AudioWorkletNode", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*AudioWorkletNodeImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_onprocessorerror = if (implemented.get_onprocessorerror) &get_onprocessorerror else null,
        .get_parameters = if (implemented.get_parameters) &get_parameters else null,
        .get_port = if (implemented.get_port) &get_port else null,

        .set_onprocessorerror = if (implemented.set_onprocessorerror) &set_onprocessorerror else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("AudioWorkletNode has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(AudioWorkletNodeImpl, "init") and @hasDecl(AudioWorkletNodeImpl, "initOwn")) @compileError("AudioWorkletNodeImpl defines both init and initOwn");
        if (comptime @hasDecl(AudioWorkletNodeImpl, "init")) return AudioWorkletNodeImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(AudioWorkletNodeImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try AudioWorkletNodeImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(AudioWorkletNodeImpl, "init")) return false;
        if (comptime @hasDecl(AudioWorkletNodeImpl, "construction_args")) {
            inline for (AudioWorkletNodeImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(AudioWorkletNodeImpl, "deinit") and @hasDecl(AudioWorkletNodeImpl, "deinitOwn")) @compileError("AudioWorkletNodeImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(AudioWorkletNodeImpl, "deinit")) return AudioWorkletNodeImpl.deinit(instance);
        if (comptime @hasDecl(AudioWorkletNodeImpl, "deinitOwn")) AudioWorkletNodeImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "AudioWorkletNode")) {
            if (comptime @hasDecl(impls.AudioWorkletNode, "installHooks")) impls.AudioWorkletNode.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 2;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, context: *runtime.Instance, name: runtime.DOMString, options: webidl.Opt(AudioWorkletNodeOptions)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("AudioWorkletNodeImpl declares no call_constructor: AudioWorkletNode's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(AudioWorkletNodeImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try AudioWorkletNodeImpl.call_constructor(instance, context, name, options);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try AudioWorkletNodeImpl.call_constructor(ctx, context, name, options);
        }
    }

    /// WebIDL interface types: the interface each interface-typed constructor
    /// argument converts to (ConstructorArgs variant - "" for a sole
    /// constructor -, argument index, interface).
    pub const constructor_interface_arguments = .{
        .{ "", 0, "BaseAudioContext" },
    };

    pub fn get_parameters(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_parameters) @compileError("AudioWorkletNodeImpl declares no get_parameters: AudioWorkletNode.parameters is not implemented");
        return try AudioWorkletNodeImpl.get_parameters(instance);
    }

    pub fn get_port(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_port) @compileError("AudioWorkletNodeImpl declares no get_port: AudioWorkletNode.port is not implemented");
        return try AudioWorkletNodeImpl.get_port(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onprocessorerror(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(AudioWorkletNodeImpl, "get_onprocessorerror")) @compileError("AudioWorkletNodeImpl.get_onprocessorerror was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onprocessorerror");
    }

    pub fn set_onprocessorerror(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(AudioWorkletNodeImpl, "set_onprocessorerror")) @compileError("AudioWorkletNodeImpl.set_onprocessorerror was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onprocessorerror", value);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{"set_onprocessorerror"};

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_parameters = false, // AudioWorkletNodeImpl.get_parameters is a NotImplemented stub
        .get_port = false, // AudioWorkletNodeImpl.get_port is a NotImplemented stub
        .get_onprocessorerror = true,
        .set_onprocessorerror = true,
        .call_constructor = @hasDecl(AudioWorkletNodeImpl, "call_constructor"),
    };
};
