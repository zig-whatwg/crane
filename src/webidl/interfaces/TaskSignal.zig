//! Generated from: scheduling-apis.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const TaskSignalImpl = @import("impls").TaskSignal;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const AbortSignal = @import("interfaces").AbortSignal;
const Observable = @import("interfaces").Observable;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const Event = @import("interfaces").Event;
const TaskPriority = @import("enums").TaskPriority;
const DOMString = @import("typedefs").DOMString;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const TaskSignalAnyInit = @import("dictionaries").TaskSignalAnyInit;
const EventHandler = @import("typedefs").EventHandler;

pub const TaskSignal = struct {
    pub const Meta = struct {
        pub const name = "TaskSignal";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = AbortSignal.State;
        pub const ParentInterface = AbortSignal;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("TaskSignal", implemented, .{
            .{ "priority", "get_priority", null },
            .{ "onprioritychange", "get_onprioritychange", "set_onprioritychange" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Static method binding hints for V8Interface (JS name, Zig function name, arity)
        pub const static_methods = webidl.exposure.operations(implemented, .{
            .{ "any", "call_static_any", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "any",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
            "abort",
            "timeout",
            "throwIfAborted",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("TaskSignal", implemented, .{
            .{ "priority", "get_priority", null },
            .{ "onprioritychange", "get_onprioritychange", "set_onprioritychange" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("TaskSignal", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*TaskSignalImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_onprioritychange = if (implemented.get_onprioritychange) &get_onprioritychange else null,
        .get_priority = if (implemented.get_priority) &get_priority else null,

        .set_onprioritychange = if (implemented.set_onprioritychange) &set_onprioritychange else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("TaskSignal has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(TaskSignalImpl, "init") and @hasDecl(TaskSignalImpl, "initOwn")) @compileError("TaskSignalImpl defines both init and initOwn");
        if (comptime @hasDecl(TaskSignalImpl, "init")) return TaskSignalImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(TaskSignalImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try TaskSignalImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(TaskSignalImpl, "init")) return false;
        if (comptime @hasDecl(TaskSignalImpl, "construction_args")) {
            inline for (TaskSignalImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(TaskSignalImpl, "deinit") and @hasDecl(TaskSignalImpl, "deinitOwn")) @compileError("TaskSignalImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(TaskSignalImpl, "deinit")) return TaskSignalImpl.deinit(instance);
        if (comptime @hasDecl(TaskSignalImpl, "deinitOwn")) TaskSignalImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "TaskSignal")) {
            if (comptime @hasDecl(impls.TaskSignal, "installHooks")) impls.TaskSignal.installHooks();
        }
    }

    pub fn get_priority(instance: *runtime.Instance) anyerror!TaskPriority {
        if (comptime !implemented.get_priority) @compileError("TaskSignalImpl declares no get_priority: TaskSignal.priority is not implemented");
        return try TaskSignalImpl.get_priority(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onprioritychange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(TaskSignalImpl, "get_onprioritychange")) @compileError("TaskSignalImpl.get_onprioritychange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onprioritychange");
    }

    pub fn set_onprioritychange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(TaskSignalImpl, "set_onprioritychange")) @compileError("TaskSignalImpl.set_onprioritychange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onprioritychange", value);
    }

    /// Extended attributes: [NewObject]
    pub fn call_static_any(instance: *runtime.Instance, signals: []const *runtime.Instance, init_data: webidl.Opt(TaskSignalAnyInit)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_static_any) @compileError("TaskSignalImpl declares no call_static_any: TaskSignal.any is not implemented");
        // [NewObject] - Caller owns the returned object

        return try TaskSignalImpl.call_static_any(instance, signals, init_data);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{"set_onprioritychange"};

    /// WebIDL sequence arguments: the slice parameters that are one sequence
    /// argument, converted in their place, never a variadic (bit i = argument i).
    pub const sequence_arguments = .{
        .{ "call_static_any", 0b1 },
    };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_static_any", 0, "AbortSignal" },
    };

    /// WebIDL [NewObject] operations: a new platform object per call, which
    /// the binding frees itself when it cannot wrap it.
    pub const new_object_operations = .{
        "call_static_any",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_priority = false, // TaskSignalImpl.get_priority is a NotImplemented stub
        .get_onprioritychange = true,
        .set_onprioritychange = true,
        .call_static_any = false, // TaskSignalImpl.call_static_any is a NotImplemented stub
    };
};
