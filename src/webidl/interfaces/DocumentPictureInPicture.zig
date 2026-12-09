//! Generated from: document-picture-in-picture.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const DocumentPictureInPictureImpl = @import("impls").DocumentPictureInPicture;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const Window = @import("interfaces").Window;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const DOMString = @import("typedefs").DOMString;
const Event = @import("interfaces").Event;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const DocumentPictureInPictureOptions = @import("dictionaries").DocumentPictureInPictureOptions;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const EventHandler = @import("typedefs").EventHandler;
const Observable = @import("interfaces").Observable;

pub const DocumentPictureInPicture = struct {
    pub const Meta = struct {
        pub const name = "DocumentPictureInPicture";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("DocumentPictureInPicture", implemented, .{
            .{ "window", "get_window", null },
            .{ "onenter", "get_onenter", "set_onenter" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "requestWindow", "call_requestWindow", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "requestWindow",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("DocumentPictureInPicture", implemented, .{
            .{ "window", "get_window", null },
            .{ "onenter", "get_onenter", "set_onenter" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("DocumentPictureInPicture", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*DocumentPictureInPictureImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_onenter = if (implemented.get_onenter) &get_onenter else null,
        .get_window = if (implemented.get_window) &get_window else null,

        .set_onenter = if (implemented.set_onenter) &set_onenter else null,

        .call_requestWindow = if (implemented.call_requestWindow) &call_requestWindow else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("DocumentPictureInPicture has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(DocumentPictureInPictureImpl, "init") and @hasDecl(DocumentPictureInPictureImpl, "initOwn")) @compileError("DocumentPictureInPictureImpl defines both init and initOwn");
        if (comptime @hasDecl(DocumentPictureInPictureImpl, "init")) return DocumentPictureInPictureImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(DocumentPictureInPictureImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try DocumentPictureInPictureImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(DocumentPictureInPictureImpl, "init")) return false;
        if (comptime @hasDecl(DocumentPictureInPictureImpl, "construction_args")) {
            inline for (DocumentPictureInPictureImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(DocumentPictureInPictureImpl, "deinit") and @hasDecl(DocumentPictureInPictureImpl, "deinitOwn")) @compileError("DocumentPictureInPictureImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(DocumentPictureInPictureImpl, "deinit")) return DocumentPictureInPictureImpl.deinit(instance);
        if (comptime @hasDecl(DocumentPictureInPictureImpl, "deinitOwn")) DocumentPictureInPictureImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "DocumentPictureInPicture")) {
            if (comptime @hasDecl(impls.DocumentPictureInPicture, "installHooks")) impls.DocumentPictureInPicture.installHooks();
        }
    }

    pub fn get_window(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_window) @compileError("DocumentPictureInPictureImpl declares no get_window: DocumentPictureInPicture.window is not implemented");
        return try DocumentPictureInPictureImpl.get_window(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onenter(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(DocumentPictureInPictureImpl, "get_onenter")) @compileError("DocumentPictureInPictureImpl.get_onenter was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onenter");
    }

    pub fn set_onenter(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(DocumentPictureInPictureImpl, "set_onenter")) @compileError("DocumentPictureInPictureImpl.set_onenter was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onenter", value);
    }

    /// Extended attributes: [NewObject]
    pub fn call_requestWindow(instance: *runtime.Instance, options: webidl.Opt(DocumentPictureInPictureOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_requestWindow) @compileError("DocumentPictureInPictureImpl declares no call_requestWindow: DocumentPictureInPicture.requestWindow is not implemented");
        // [NewObject] - Caller owns the returned object

        return try DocumentPictureInPictureImpl.call_requestWindow(instance, options);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{"set_onenter"};

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_requestWindow",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_window = false, // DocumentPictureInPictureImpl.get_window is a NotImplemented stub
        .get_onenter = true,
        .set_onenter = true,
        .call_requestWindow = false, // DocumentPictureInPictureImpl.call_requestWindow is a NotImplemented stub
    };
};
