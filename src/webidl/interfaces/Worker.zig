//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const WorkerImpl = @import("impls").Worker;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const AbstractWorker = @import("mixins").AbstractWorker;
const MessageEventTarget = @import("mixins").MessageEventTarget;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const TrustedScriptURLOrUSVString = @import("typedefs").TrustedScriptURLOrUSVString;
const StructuredSerializeOptions = @import("dictionaries").StructuredSerializeOptions;
const Observable = @import("interfaces").Observable;
const WorkerOptions = @import("dictionaries").WorkerOptions;
const Event = @import("interfaces").Event;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const EventHandler = @import("typedefs").EventHandler;
const DOMString = @import("typedefs").DOMString;

pub const Worker = struct {
    pub const Meta = struct {
        pub const name = "Worker";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{
            AbstractWorker,
            MessageEventTarget,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "DedicatedWorker", "SharedWorker" } } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .DedicatedWorker = true,
            .SharedWorker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("Worker", implemented, .{
            .{ "onerror", "get_onerror", "set_onerror" },
            .{ "onmessage", "get_onmessage", "set_onmessage" },
            .{ "onmessageerror", "get_onmessageerror", "set_onmessageerror" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "terminate", "call_terminate", 0 },
            .{ "postMessage", "call_postMessage", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "terminate",
            "postMessage",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("Worker", implemented, .{
            .{ "onerror", "get_onerror", "set_onerror" },
            .{ "onmessage", "get_onmessage", "set_onmessage" },
            .{ "onmessageerror", "get_onmessageerror", "set_onmessageerror" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("Worker", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*WorkerImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_onerror = if (implemented.get_onerror) &get_onerror else null,
        .get_onmessage = if (implemented.get_onmessage) &get_onmessage else null,
        .get_onmessageerror = if (implemented.get_onmessageerror) &get_onmessageerror else null,

        .set_onerror = if (implemented.set_onerror) &set_onerror else null,
        .set_onmessage = if (implemented.set_onmessage) &set_onmessage else null,
        .set_onmessageerror = if (implemented.set_onmessageerror) &set_onmessageerror else null,

        .call_postMessage = if (implemented.call_postMessage) &call_postMessage else null,
        .call_terminate = if (implemented.call_terminate) &call_terminate else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("Worker has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(WorkerImpl, "init") and @hasDecl(WorkerImpl, "initOwn")) @compileError("WorkerImpl defines both init and initOwn");
        if (comptime @hasDecl(WorkerImpl, "init")) return WorkerImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(WorkerImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try WorkerImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(WorkerImpl, "init")) return false;
        if (comptime @hasDecl(WorkerImpl, "construction_args")) {
            inline for (WorkerImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(WorkerImpl, "deinit") and @hasDecl(WorkerImpl, "deinitOwn")) @compileError("WorkerImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(WorkerImpl, "deinit")) return WorkerImpl.deinit(instance);
        if (comptime @hasDecl(WorkerImpl, "deinitOwn")) WorkerImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "Worker")) {
            if (comptime @hasDecl(impls.Worker, "installHooks")) impls.Worker.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, scriptURL: TrustedScriptURLOrUSVString, options: webidl.Opt(WorkerOptions)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("WorkerImpl declares no call_constructor: Worker's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(WorkerImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try WorkerImpl.call_constructor(instance, scriptURL, options);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try WorkerImpl.call_constructor(ctx, scriptURL, options);
        }
    }

    pub const get_onerror = mixins.AbstractWorker.get_onerror;
    pub const set_onerror = mixins.AbstractWorker.set_onerror;

    pub const get_onmessage = mixins.MessageEventTarget.get_onmessage;
    pub const set_onmessage = mixins.MessageEventTarget.set_onmessage;

    pub const get_onmessageerror = mixins.MessageEventTarget.get_onmessageerror;
    pub const set_onmessageerror = mixins.MessageEventTarget.set_onmessageerror;

    pub fn call_postMessage(instance: *runtime.Instance, message: runtime.JSValue, transfer: []const runtime.JSValue) anyerror!void {
        if (comptime !implemented.call_postMessage) @compileError("WorkerImpl declares no call_postMessage: Worker.postMessage is not implemented");

        return try WorkerImpl.call_postMessage(instance, message, transfer);
    }

    pub fn call_terminate(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_terminate) @compileError("WorkerImpl declares no call_terminate: Worker.terminate is not implemented");
        return try WorkerImpl.call_terminate(instance);
    }

    pub fn call_postMessage__1(instance: *runtime.Instance, message: runtime.JSValue, options: webidl.Opt(StructuredSerializeOptions)) anyerror!void {
        if (comptime @hasDecl(WorkerImpl, "call_postMessage__1")) {
            return try WorkerImpl.call_postMessage__1(instance, message, options);
        } else {
            return error.NotImplemented;
        }
    }

    /// WebIDL overload sets: every overload of each overloaded operation,
    /// in IDL order, for the overload resolution algorithm
    /// (webidl.overload_resolution). The binding is installed for the first
    /// overload and forwards to the one the arguments select.
    pub const overloads = .{
        .{ "postMessage", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_postMessage", .args = &.{ .{ .kinds = &.{.any} }, .{ .kinds = &.{.sequence} } } },
            .{ .function = "call_postMessage__1", .implemented = @hasDecl(WorkerImpl, "call_postMessage__1"), .args = &.{ .{ .kinds = &.{.any} }, .{ .kinds = &.{.dictionary}, .optionality = .optional } } },
        } },
    };

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onerror", "set_onmessage", "set_onmessageerror" };

    /// WebIDL `object` arguments (or sequences of `object`): a value that is
    /// not an Object throws a TypeError (bit i = argument i).
    pub const object_arguments = .{
        .{ "call_postMessage", 0b10 },
    };

    /// WebIDL sequence arguments: the slice parameters that are one sequence
    /// argument, converted in their place, never a variadic (bit i = argument i).
    pub const sequence_arguments = .{
        .{ "call_postMessage", 0b10 },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_onerror = mixins.AbstractWorker.implemented.get_onerror,
        .set_onerror = mixins.AbstractWorker.implemented.set_onerror,
        .get_onmessage = mixins.MessageEventTarget.implemented.get_onmessage,
        .set_onmessage = mixins.MessageEventTarget.implemented.set_onmessage,
        .get_onmessageerror = mixins.MessageEventTarget.implemented.get_onmessageerror,
        .set_onmessageerror = mixins.MessageEventTarget.implemented.set_onmessageerror,
        .call_postMessage = webidl.exposure.overloadSet("Worker", "postMessage", .{ @hasDecl(WorkerImpl, "call_postMessage"), @hasDecl(WorkerImpl, "call_postMessage__1") }),
        .call_terminate = @hasDecl(WorkerImpl, "call_terminate"),
        .call_constructor = @hasDecl(WorkerImpl, "call_constructor"),
    };
};
