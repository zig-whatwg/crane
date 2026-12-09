//! Generated from: window-controls-overlay.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const WindowControlsOverlayGeometryChangeEventImpl = @import("impls").WindowControlsOverlayGeometryChangeEvent;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Event = @import("interfaces").Event;
const DOMRect = @import("interfaces").DOMRect;
const EventTarget = @import("interfaces").EventTarget;
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const EventInit = @import("dictionaries").EventInit;
const WindowControlsOverlayGeometryChangeEventInit = @import("dictionaries").WindowControlsOverlayGeometryChangeEventInit;
const DOMString = @import("typedefs").DOMString;

pub const WindowControlsOverlayGeometryChangeEvent = struct {
    pub const Meta = struct {
        pub const name = "WindowControlsOverlayGeometryChangeEvent";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = Event.State;
        pub const ParentInterface = Event;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("WindowControlsOverlayGeometryChangeEvent", implemented, .{
            .{ "titlebarAreaRect", "get_titlebarAreaRect", null },
            .{ "visible", "get_visible", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "titlebarAreaRect",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "composedPath",
            "stopPropagation",
            "stopImmediatePropagation",
            "preventDefault",
            "initEvent",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("WindowControlsOverlayGeometryChangeEvent", implemented, .{
            .{ "titlebarAreaRect", "get_titlebarAreaRect", null },
            .{ "visible", "get_visible", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("WindowControlsOverlayGeometryChangeEvent", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_titlebarAreaRect: ?*runtime.Instance = null,
            _internal: ?*WindowControlsOverlayGeometryChangeEventImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_titlebarAreaRect = if (implemented.get_titlebarAreaRect) &get_titlebarAreaRect else null,
        .get_visible = if (implemented.get_visible) &get_visible else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("WindowControlsOverlayGeometryChangeEvent has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(WindowControlsOverlayGeometryChangeEventImpl, "init") and @hasDecl(WindowControlsOverlayGeometryChangeEventImpl, "initOwn")) @compileError("WindowControlsOverlayGeometryChangeEventImpl defines both init and initOwn");
        if (comptime @hasDecl(WindowControlsOverlayGeometryChangeEventImpl, "init")) return WindowControlsOverlayGeometryChangeEventImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(WindowControlsOverlayGeometryChangeEventImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try WindowControlsOverlayGeometryChangeEventImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(WindowControlsOverlayGeometryChangeEventImpl, "init")) return false;
        if (comptime @hasDecl(WindowControlsOverlayGeometryChangeEventImpl, "construction_args")) {
            inline for (WindowControlsOverlayGeometryChangeEventImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(WindowControlsOverlayGeometryChangeEventImpl, "deinit") and @hasDecl(WindowControlsOverlayGeometryChangeEventImpl, "deinitOwn")) @compileError("WindowControlsOverlayGeometryChangeEventImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(WindowControlsOverlayGeometryChangeEventImpl, "deinit")) return WindowControlsOverlayGeometryChangeEventImpl.deinit(instance);
        if (comptime @hasDecl(WindowControlsOverlayGeometryChangeEventImpl, "deinitOwn")) WindowControlsOverlayGeometryChangeEventImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "WindowControlsOverlayGeometryChangeEvent")) {
            if (comptime @hasDecl(impls.WindowControlsOverlayGeometryChangeEvent, "installHooks")) impls.WindowControlsOverlayGeometryChangeEvent.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 2;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, @"type": runtime.DOMString, eventInitDict: WindowControlsOverlayGeometryChangeEventInit) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("WindowControlsOverlayGeometryChangeEventImpl declares no call_constructor: WindowControlsOverlayGeometryChangeEvent's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(WindowControlsOverlayGeometryChangeEventImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try WindowControlsOverlayGeometryChangeEventImpl.call_constructor(instance, @"type", eventInitDict);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try WindowControlsOverlayGeometryChangeEventImpl.call_constructor(ctx, @"type", eventInitDict);
        }
    }

    /// Extended attributes: [SameObject]
    pub fn get_titlebarAreaRect(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_titlebarAreaRect) @compileError("WindowControlsOverlayGeometryChangeEventImpl declares no get_titlebarAreaRect: WindowControlsOverlayGeometryChangeEvent.titlebarAreaRect is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_titlebarAreaRect) |cached| {
            return cached;
        }
        const value = try WindowControlsOverlayGeometryChangeEventImpl.get_titlebarAreaRect(instance);
        try @import("dom").same_object_cache.made(instance, value, "titlebarAreaRect", .impl_keeps);
        state.own.cached_titlebarAreaRect = value;
        return value;
    }

    pub fn get_visible(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_visible) @compileError("WindowControlsOverlayGeometryChangeEventImpl declares no get_visible: WindowControlsOverlayGeometryChangeEvent.visible is not implemented");
        return try WindowControlsOverlayGeometryChangeEventImpl.get_visible(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_titlebarAreaRect = false, // WindowControlsOverlayGeometryChangeEventImpl.get_titlebarAreaRect is a NotImplemented stub
        .get_visible = false, // WindowControlsOverlayGeometryChangeEventImpl.get_visible is a NotImplemented stub
        .call_constructor = @hasDecl(WindowControlsOverlayGeometryChangeEventImpl, "call_constructor"),
    };
};
