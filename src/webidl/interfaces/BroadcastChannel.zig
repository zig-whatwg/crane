//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const BroadcastChannelImpl = @import("impls").BroadcastChannel;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const EventHandler = @import("typedefs").EventHandler;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const Event = @import("interfaces").Event;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const DOMString = @import("typedefs").DOMString;
const Observable = @import("interfaces").Observable;

pub const BroadcastChannel = struct {
    pub const Meta = struct {
        pub const name = "BroadcastChannel";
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

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("BroadcastChannel", implemented, .{
            .{ "name", "get_name", null },
            .{ "onmessage", "get_onmessage", "set_onmessage" },
            .{ "onmessageerror", "get_onmessageerror", "set_onmessageerror" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "postMessage", "call_postMessage", 1 },
            .{ "close", "call_close", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "postMessage",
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
        pub const eager_properties = webidl.exposure.attributes("BroadcastChannel", implemented, .{
            .{ "name", "get_name", null },
            .{ "onmessage", "get_onmessage", "set_onmessage" },
            .{ "onmessageerror", "get_onmessageerror", "set_onmessageerror" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("BroadcastChannel", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*BroadcastChannelImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_name = if (implemented.get_name) &get_name else null,
        .get_onmessage = if (implemented.get_onmessage) &get_onmessage else null,
        .get_onmessageerror = if (implemented.get_onmessageerror) &get_onmessageerror else null,

        .set_onmessage = if (implemented.set_onmessage) &set_onmessage else null,
        .set_onmessageerror = if (implemented.set_onmessageerror) &set_onmessageerror else null,

        .call_close = if (implemented.call_close) &call_close else null,
        .call_postMessage = if (implemented.call_postMessage) &call_postMessage else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("BroadcastChannel has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(BroadcastChannelImpl, "init") and @hasDecl(BroadcastChannelImpl, "initOwn")) @compileError("BroadcastChannelImpl defines both init and initOwn");
        if (comptime @hasDecl(BroadcastChannelImpl, "init")) return BroadcastChannelImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(BroadcastChannelImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try BroadcastChannelImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(BroadcastChannelImpl, "init")) return false;
        if (comptime @hasDecl(BroadcastChannelImpl, "construction_args")) {
            inline for (BroadcastChannelImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(BroadcastChannelImpl, "deinit") and @hasDecl(BroadcastChannelImpl, "deinitOwn")) @compileError("BroadcastChannelImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(BroadcastChannelImpl, "deinit")) return BroadcastChannelImpl.deinit(instance);
        if (comptime @hasDecl(BroadcastChannelImpl, "deinitOwn")) BroadcastChannelImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "BroadcastChannel")) {
            if (comptime @hasDecl(impls.BroadcastChannel, "installHooks")) impls.BroadcastChannel.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, name: runtime.DOMString) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("BroadcastChannelImpl declares no call_constructor: BroadcastChannel's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(BroadcastChannelImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try BroadcastChannelImpl.call_constructor(instance, name);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try BroadcastChannelImpl.call_constructor(ctx, name);
        }
    }

    pub fn get_name(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_name) @compileError("BroadcastChannelImpl declares no get_name: BroadcastChannel.name is not implemented");
        return try BroadcastChannelImpl.get_name(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onmessage(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(BroadcastChannelImpl, "get_onmessage")) return try BroadcastChannelImpl.get_onmessage(instance);
        return event_handlers.value(EventHandler, instance, "onmessage");
    }

    pub fn set_onmessage(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(BroadcastChannelImpl, "set_onmessage")) return try BroadcastChannelImpl.set_onmessage(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onmessage", value);
    }

    pub fn get_onmessageerror(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(BroadcastChannelImpl, "get_onmessageerror")) return try BroadcastChannelImpl.get_onmessageerror(instance);
        return event_handlers.value(EventHandler, instance, "onmessageerror");
    }

    pub fn set_onmessageerror(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(BroadcastChannelImpl, "set_onmessageerror")) return try BroadcastChannelImpl.set_onmessageerror(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onmessageerror", value);
    }

    pub fn call_postMessage(instance: *runtime.Instance, message: runtime.JSValue) anyerror!void {
        if (comptime !implemented.call_postMessage) @compileError("BroadcastChannelImpl declares no call_postMessage: BroadcastChannel.postMessage is not implemented");

        return try BroadcastChannelImpl.call_postMessage(instance, message);
    }

    pub fn call_close(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_close) @compileError("BroadcastChannelImpl declares no call_close: BroadcastChannel.close is not implemented");
        return try BroadcastChannelImpl.call_close(instance);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onmessage", "set_onmessageerror" };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_name = @hasDecl(BroadcastChannelImpl, "get_name"),
        .get_onmessage = true,
        .set_onmessage = true,
        .get_onmessageerror = true,
        .set_onmessageerror = true,
        .call_postMessage = @hasDecl(BroadcastChannelImpl, "call_postMessage"),
        .call_close = @hasDecl(BroadcastChannelImpl, "call_close"),
        .call_constructor = @hasDecl(BroadcastChannelImpl, "call_constructor"),
    };
};
