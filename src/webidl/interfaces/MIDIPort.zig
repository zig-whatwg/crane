//! Generated from: webmidi.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const MIDIPortImpl = @import("impls").MIDIPort;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const DOMString = @import("typedefs").DOMString;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const MIDIPortType = @import("enums").MIDIPortType;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const MIDIPortConnectionState = @import("enums").MIDIPortConnectionState;
const EventListener = @import("interfaces").EventListener;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const EventHandler = @import("typedefs").EventHandler;
const MIDIPortDeviceState = @import("enums").MIDIPortDeviceState;

pub const MIDIPort = struct {
    pub const Meta = struct {
        pub const name = "MIDIPort";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "SecureContext" },
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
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
        pub const properties = webidl.exposure.attributes("MIDIPort", implemented, .{
            .{ "id", "get_id", null },
            .{ "manufacturer", "get_manufacturer", null },
            .{ "name", "get_name", null },
            .{ "type", "get_type", null },
            .{ "version", "get_version", null },
            .{ "state", "get_state", null },
            .{ "connection", "get_connection", null },
            .{ "onstatechange", "get_onstatechange", "set_onstatechange" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "open", "call_open", 0 },
            .{ "close", "call_close", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "open",
            "close",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("MIDIPort", implemented, .{
            .{ "id", "get_id", null },
            .{ "manufacturer", "get_manufacturer", null },
            .{ "name", "get_name", null },
            .{ "type", "get_type", null },
            .{ "version", "get_version", null },
            .{ "state", "get_state", null },
            .{ "connection", "get_connection", null },
            .{ "onstatechange", "get_onstatechange", "set_onstatechange" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("MIDIPort", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*MIDIPortImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_connection = if (implemented.get_connection) &get_connection else null,
        .get_id = if (implemented.get_id) &get_id else null,
        .get_manufacturer = if (implemented.get_manufacturer) &get_manufacturer else null,
        .get_name = if (implemented.get_name) &get_name else null,
        .get_onstatechange = if (implemented.get_onstatechange) &get_onstatechange else null,
        .get_state = if (implemented.get_state) &get_state else null,
        .get_type = if (implemented.get_type) &get_type else null,
        .get_version = if (implemented.get_version) &get_version else null,

        .set_onstatechange = if (implemented.set_onstatechange) &set_onstatechange else null,

        .call_close = if (implemented.call_close) &call_close else null,
        .call_open = if (implemented.call_open) &call_open else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("MIDIPort has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(MIDIPortImpl, "init") and @hasDecl(MIDIPortImpl, "initOwn")) @compileError("MIDIPortImpl defines both init and initOwn");
        if (comptime @hasDecl(MIDIPortImpl, "init")) return MIDIPortImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(MIDIPortImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try MIDIPortImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(MIDIPortImpl, "init")) return false;
        if (comptime @hasDecl(MIDIPortImpl, "construction_args")) {
            inline for (MIDIPortImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(MIDIPortImpl, "deinit") and @hasDecl(MIDIPortImpl, "deinitOwn")) @compileError("MIDIPortImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(MIDIPortImpl, "deinit")) return MIDIPortImpl.deinit(instance);
        if (comptime @hasDecl(MIDIPortImpl, "deinitOwn")) MIDIPortImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "MIDIPort")) {
            if (comptime @hasDecl(impls.MIDIPort, "installHooks")) impls.MIDIPort.installHooks();
        }
    }

    pub fn get_id(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_id) @compileError("MIDIPortImpl declares no get_id: MIDIPort.id is not implemented");
        return try MIDIPortImpl.get_id(instance);
    }

    pub fn get_manufacturer(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_manufacturer) @compileError("MIDIPortImpl declares no get_manufacturer: MIDIPort.manufacturer is not implemented");
        return try MIDIPortImpl.get_manufacturer(instance);
    }

    pub fn get_name(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_name) @compileError("MIDIPortImpl declares no get_name: MIDIPort.name is not implemented");
        return try MIDIPortImpl.get_name(instance);
    }

    pub fn get_type(instance: *runtime.Instance) anyerror!MIDIPortType {
        if (comptime !implemented.get_type) @compileError("MIDIPortImpl declares no get_type: MIDIPort.type is not implemented");
        return try MIDIPortImpl.get_type(instance);
    }

    pub fn get_version(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_version) @compileError("MIDIPortImpl declares no get_version: MIDIPort.version is not implemented");
        return try MIDIPortImpl.get_version(instance);
    }

    pub fn get_state(instance: *runtime.Instance) anyerror!MIDIPortDeviceState {
        if (comptime !implemented.get_state) @compileError("MIDIPortImpl declares no get_state: MIDIPort.state is not implemented");
        return try MIDIPortImpl.get_state(instance);
    }

    pub fn get_connection(instance: *runtime.Instance) anyerror!MIDIPortConnectionState {
        if (comptime !implemented.get_connection) @compileError("MIDIPortImpl declares no get_connection: MIDIPort.connection is not implemented");
        return try MIDIPortImpl.get_connection(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onstatechange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(MIDIPortImpl, "get_onstatechange")) @compileError("MIDIPortImpl.get_onstatechange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onstatechange");
    }

    pub fn set_onstatechange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(MIDIPortImpl, "set_onstatechange")) @compileError("MIDIPortImpl.set_onstatechange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onstatechange", value);
    }

    pub fn call_close(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_close) @compileError("MIDIPortImpl declares no call_close: MIDIPort.close is not implemented");
        return try MIDIPortImpl.call_close(instance);
    }

    pub fn call_open(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_open) @compileError("MIDIPortImpl declares no call_open: MIDIPort.open is not implemented");
        return try MIDIPortImpl.call_open(instance);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{"set_onstatechange"};

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_close",
        "call_open",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_id = false, // MIDIPortImpl.get_id is a NotImplemented stub
        .get_manufacturer = @hasDecl(MIDIPortImpl, "get_manufacturer"),
        .get_name = @hasDecl(MIDIPortImpl, "get_name"),
        .get_type = false, // MIDIPortImpl.get_type is a NotImplemented stub
        .get_version = @hasDecl(MIDIPortImpl, "get_version"),
        .get_state = false, // MIDIPortImpl.get_state is a NotImplemented stub
        .get_connection = false, // MIDIPortImpl.get_connection is a NotImplemented stub
        .get_onstatechange = true,
        .set_onstatechange = true,
        .call_close = false, // MIDIPortImpl.call_close is a NotImplemented stub
        .call_open = false, // MIDIPortImpl.call_open is a NotImplemented stub
    };
};
