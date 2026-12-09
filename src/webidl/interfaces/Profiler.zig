//! Generated from: js-self-profiling.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const ProfilerImpl = @import("impls").Profiler;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const ProfilerTrace = @import("dictionaries").ProfilerTrace;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const Event = @import("interfaces").Event;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const ProfilerInitOptions = @import("dictionaries").ProfilerInitOptions;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const DOMString = @import("typedefs").DOMString;
const Observable = @import("interfaces").Observable;

pub const Profiler = struct {
    pub const Meta = struct {
        pub const name = "Profiler";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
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
        pub const properties = webidl.exposure.attributes("Profiler", implemented, .{
            .{ "sampleInterval", "get_sampleInterval", null },
            .{ "stopped", "get_stopped", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "stop", "call_stop", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "stop",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("Profiler", implemented, .{
            .{ "sampleInterval", "get_sampleInterval", null },
            .{ "stopped", "get_stopped", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("Profiler", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*ProfilerImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_sampleInterval = if (implemented.get_sampleInterval) &get_sampleInterval else null,
        .get_stopped = if (implemented.get_stopped) &get_stopped else null,

        .call_stop = if (implemented.call_stop) &call_stop else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("Profiler has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(ProfilerImpl, "init") and @hasDecl(ProfilerImpl, "initOwn")) @compileError("ProfilerImpl defines both init and initOwn");
        if (comptime @hasDecl(ProfilerImpl, "init")) return ProfilerImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(ProfilerImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try ProfilerImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(ProfilerImpl, "init")) return false;
        if (comptime @hasDecl(ProfilerImpl, "construction_args")) {
            inline for (ProfilerImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(ProfilerImpl, "deinit") and @hasDecl(ProfilerImpl, "deinitOwn")) @compileError("ProfilerImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(ProfilerImpl, "deinit")) return ProfilerImpl.deinit(instance);
        if (comptime @hasDecl(ProfilerImpl, "deinitOwn")) ProfilerImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "Profiler")) {
            if (comptime @hasDecl(impls.Profiler, "installHooks")) impls.Profiler.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, options: ProfilerInitOptions) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("ProfilerImpl declares no call_constructor: Profiler's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(ProfilerImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try ProfilerImpl.call_constructor(instance, options);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try ProfilerImpl.call_constructor(ctx, options);
        }
    }

    pub fn get_sampleInterval(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_sampleInterval) @compileError("ProfilerImpl declares no get_sampleInterval: Profiler.sampleInterval is not implemented");
        return try ProfilerImpl.get_sampleInterval(instance);
    }

    pub fn get_stopped(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_stopped) @compileError("ProfilerImpl declares no get_stopped: Profiler.stopped is not implemented");
        return try ProfilerImpl.get_stopped(instance);
    }

    pub fn call_stop(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_stop) @compileError("ProfilerImpl declares no call_stop: Profiler.stop is not implemented");
        return try ProfilerImpl.call_stop(instance);
    }

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_stop",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_sampleInterval = false, // ProfilerImpl.get_sampleInterval is a NotImplemented stub
        .get_stopped = false, // ProfilerImpl.get_stopped is a NotImplemented stub
        .call_stop = false, // ProfilerImpl.call_stop is a NotImplemented stub
        .call_constructor = @hasDecl(ProfilerImpl, "call_constructor"),
    };
};
