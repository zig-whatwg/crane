//! Generated from: webmidi.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const MIDIAccessImpl = @import("impls").MIDIAccess;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const DOMString = @import("typedefs").DOMString;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const Event = @import("interfaces").Event;
const MIDIOutputMap = @import("interfaces").MIDIOutputMap;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const MIDIInputMap = @import("interfaces").MIDIInputMap;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const EventHandler = @import("typedefs").EventHandler;
const Observable = @import("interfaces").Observable;

pub const MIDIAccess = struct {
    pub const Meta = struct {
        pub const name = "MIDIAccess";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "SecureContext" },
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
            .{ .name = "Transferable" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Globals with no interface object for this interface (golden rule 2:
        /// src/webidl/codegen/interface_object_removals.zig); "*" is every global.
        pub const no_interface_object_in = .{ "DedicatedWorker", "SharedWorker", "ServiceWorker" };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("MIDIAccess", implemented, .{
            .{ "inputs", "get_inputs", null },
            .{ "outputs", "get_outputs", null },
            .{ "onstatechange", "get_onstatechange", "set_onstatechange" },
            .{ "sysexEnabled", "get_sysexEnabled", null },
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
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("MIDIAccess", implemented, .{
            .{ "inputs", "get_inputs", null },
            .{ "outputs", "get_outputs", null },
            .{ "onstatechange", "get_onstatechange", "set_onstatechange" },
            .{ "sysexEnabled", "get_sysexEnabled", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("MIDIAccess", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*MIDIAccessImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_inputs = if (implemented.get_inputs) &get_inputs else null,
        .get_onstatechange = if (implemented.get_onstatechange) &get_onstatechange else null,
        .get_outputs = if (implemented.get_outputs) &get_outputs else null,
        .get_sysexEnabled = if (implemented.get_sysexEnabled) &get_sysexEnabled else null,

        .set_onstatechange = if (implemented.set_onstatechange) &set_onstatechange else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("MIDIAccess has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(MIDIAccessImpl, "init") and @hasDecl(MIDIAccessImpl, "initOwn")) @compileError("MIDIAccessImpl defines both init and initOwn");
        if (comptime @hasDecl(MIDIAccessImpl, "init")) return MIDIAccessImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(MIDIAccessImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try MIDIAccessImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(MIDIAccessImpl, "init")) return false;
        if (comptime @hasDecl(MIDIAccessImpl, "construction_args")) {
            inline for (MIDIAccessImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(MIDIAccessImpl, "deinit") and @hasDecl(MIDIAccessImpl, "deinitOwn")) @compileError("MIDIAccessImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(MIDIAccessImpl, "deinit")) return MIDIAccessImpl.deinit(instance);
        if (comptime @hasDecl(MIDIAccessImpl, "deinitOwn")) MIDIAccessImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "MIDIAccess")) {
            if (comptime @hasDecl(impls.MIDIAccess, "installHooks")) impls.MIDIAccess.installHooks();
        }
    }

    pub fn get_inputs(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_inputs) @compileError("MIDIAccessImpl declares no get_inputs: MIDIAccess.inputs is not implemented");
        return try MIDIAccessImpl.get_inputs(instance);
    }

    pub fn get_outputs(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_outputs) @compileError("MIDIAccessImpl declares no get_outputs: MIDIAccess.outputs is not implemented");
        return try MIDIAccessImpl.get_outputs(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onstatechange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(MIDIAccessImpl, "get_onstatechange")) @compileError("MIDIAccessImpl.get_onstatechange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onstatechange");
    }

    pub fn set_onstatechange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(MIDIAccessImpl, "set_onstatechange")) @compileError("MIDIAccessImpl.set_onstatechange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onstatechange", value);
    }

    pub fn get_sysexEnabled(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_sysexEnabled) @compileError("MIDIAccessImpl declares no get_sysexEnabled: MIDIAccess.sysexEnabled is not implemented");
        return try MIDIAccessImpl.get_sysexEnabled(instance);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{"set_onstatechange"};

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_inputs = false, // MIDIAccessImpl.get_inputs is a NotImplemented stub
        .get_outputs = false, // MIDIAccessImpl.get_outputs is a NotImplemented stub
        .get_onstatechange = true,
        .set_onstatechange = true,
        .get_sysexEnabled = false, // MIDIAccessImpl.get_sysexEnabled is a NotImplemented stub
    };
};
