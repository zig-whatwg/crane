//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const MessagePortImpl = @import("impls").MessagePort;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const MessageEventTarget = @import("mixins").MessageEventTarget;
const DOMString = @import("typedefs").DOMString;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const Event = @import("interfaces").Event;
const StructuredSerializeOptions = @import("dictionaries").StructuredSerializeOptions;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const EventHandler = @import("typedefs").EventHandler;
const Observable = @import("interfaces").Observable;

pub const MessagePort = struct {
    pub const Meta = struct {
        pub const name = "MessagePort";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{
            MessageEventTarget,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker", "AudioWorklet" } } },
            .{ .name = "Transferable" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
            .AudioWorklet = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("MessagePort", implemented, .{
            .{ "onmessage", "get_onmessage", "set_onmessage" },
            .{ "onmessageerror", "get_onmessageerror", "set_onmessageerror" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "postMessage", "call_postMessage", 1 },
            .{ "start", "call_start", 0 },
            .{ "close", "call_close", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "postMessage",
            "start",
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
        pub const eager_properties = webidl.exposure.attributes("MessagePort", implemented, .{
            .{ "onmessage", "get_onmessage", "set_onmessage" },
            .{ "onmessageerror", "get_onmessageerror", "set_onmessageerror" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("MessagePort", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*MessagePortImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_onmessage = if (implemented.get_onmessage) &get_onmessage else null,
        .get_onmessageerror = if (implemented.get_onmessageerror) &get_onmessageerror else null,

        .set_onmessage = if (implemented.set_onmessage) &set_onmessage else null,
        .set_onmessageerror = if (implemented.set_onmessageerror) &set_onmessageerror else null,

        .call_close = if (implemented.call_close) &call_close else null,
        .call_postMessage = if (implemented.call_postMessage) &call_postMessage else null,
        .call_start = if (implemented.call_start) &call_start else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("MessagePort has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(MessagePortImpl, "init") and @hasDecl(MessagePortImpl, "initOwn")) @compileError("MessagePortImpl defines both init and initOwn");
        if (comptime @hasDecl(MessagePortImpl, "init")) return MessagePortImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(MessagePortImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try MessagePortImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(MessagePortImpl, "init")) return false;
        if (comptime @hasDecl(MessagePortImpl, "construction_args")) {
            inline for (MessagePortImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(MessagePortImpl, "deinit") and @hasDecl(MessagePortImpl, "deinitOwn")) @compileError("MessagePortImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(MessagePortImpl, "deinit")) return MessagePortImpl.deinit(instance);
        if (comptime @hasDecl(MessagePortImpl, "deinitOwn")) MessagePortImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "MessagePort")) {
            if (comptime @hasDecl(impls.MessagePort, "installHooks")) impls.MessagePort.installHooks();
        }
    }

    pub const get_onmessage = mixins.MessageEventTarget.get_onmessage;
    pub const set_onmessage = mixins.MessageEventTarget.set_onmessage;

    pub const get_onmessageerror = mixins.MessageEventTarget.get_onmessageerror;
    pub const set_onmessageerror = mixins.MessageEventTarget.set_onmessageerror;

    pub fn call_postMessage(instance: *runtime.Instance, message: runtime.JSValue, transfer: []const runtime.JSValue) anyerror!void {
        if (comptime !implemented.call_postMessage) @compileError("MessagePortImpl declares no call_postMessage: MessagePort.postMessage is not implemented");

        return try MessagePortImpl.call_postMessage(instance, message, transfer);
    }

    pub fn call_start(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_start) @compileError("MessagePortImpl declares no call_start: MessagePort.start is not implemented");
        return try MessagePortImpl.call_start(instance);
    }

    pub fn call_close(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_close) @compileError("MessagePortImpl declares no call_close: MessagePort.close is not implemented");
        return try MessagePortImpl.call_close(instance);
    }

    pub fn call_postMessage__1(instance: *runtime.Instance, message: runtime.JSValue, options: webidl.Opt(StructuredSerializeOptions)) anyerror!void {
        if (comptime @hasDecl(MessagePortImpl, "call_postMessage__1")) {
            return try MessagePortImpl.call_postMessage__1(instance, message, options);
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
            .{ .function = "call_postMessage__1", .implemented = @hasDecl(MessagePortImpl, "call_postMessage__1"), .args = &.{ .{ .kinds = &.{.any} }, .{ .kinds = &.{.dictionary}, .optionality = .optional } } },
        } },
    };

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onmessage", "set_onmessageerror" };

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
        .get_onmessage = mixins.MessageEventTarget.implemented.get_onmessage,
        .set_onmessage = mixins.MessageEventTarget.implemented.set_onmessage,
        .get_onmessageerror = mixins.MessageEventTarget.implemented.get_onmessageerror,
        .set_onmessageerror = mixins.MessageEventTarget.implemented.set_onmessageerror,
        .call_postMessage = webidl.exposure.overloadSet("MessagePort", "postMessage", .{ @hasDecl(MessagePortImpl, "call_postMessage"), @hasDecl(MessagePortImpl, "call_postMessage__1") }),
        .call_start = @hasDecl(MessagePortImpl, "call_start"),
        .call_close = @hasDecl(MessagePortImpl, "call_close"),
    };
};
