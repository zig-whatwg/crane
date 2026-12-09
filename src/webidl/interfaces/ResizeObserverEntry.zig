//! Generated from: resize-observer.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const ResizeObserverEntryImpl = @import("impls").ResizeObserverEntry;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Element = @import("interfaces").Element;
const DOMRectReadOnly = @import("interfaces").DOMRectReadOnly;
const ResizeObserverSize = @import("interfaces").ResizeObserverSize;

pub const ResizeObserverEntry = struct {
    pub const Meta = struct {
        pub const name = "ResizeObserverEntry";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("ResizeObserverEntry", implemented, .{
            .{ "target", "get_target", null },
            .{ "contentRect", "get_contentRect", null },
            .{ "borderBoxSize", "get_borderBoxSize", null },
            .{ "contentBoxSize", "get_contentBoxSize", null },
            .{ "devicePixelContentBoxSize", "get_devicePixelContentBoxSize", null },
        });

        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and
        /// the binding gives each isolated world a frozen array of its own.
        pub const frozen_array_attributes = .{
            "borderBoxSize",
            "contentBoxSize",
            "devicePixelContentBoxSize",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("ResizeObserverEntry", implemented, .{
            .{ "target", "get_target", null },
            .{ "contentRect", "get_contentRect", null },
            .{ "borderBoxSize", "get_borderBoxSize", null },
            .{ "contentBoxSize", "get_contentBoxSize", null },
            .{ "devicePixelContentBoxSize", "get_devicePixelContentBoxSize", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("ResizeObserverEntry", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*ResizeObserverEntryImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_borderBoxSize = if (implemented.get_borderBoxSize) &get_borderBoxSize else null,
        .get_contentBoxSize = if (implemented.get_contentBoxSize) &get_contentBoxSize else null,
        .get_contentRect = if (implemented.get_contentRect) &get_contentRect else null,
        .get_devicePixelContentBoxSize = if (implemented.get_devicePixelContentBoxSize) &get_devicePixelContentBoxSize else null,
        .get_target = if (implemented.get_target) &get_target else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("ResizeObserverEntry has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(ResizeObserverEntryImpl, "init") and @hasDecl(ResizeObserverEntryImpl, "initOwn")) @compileError("ResizeObserverEntryImpl defines both init and initOwn");
        if (comptime @hasDecl(ResizeObserverEntryImpl, "init")) return ResizeObserverEntryImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(ResizeObserverEntryImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try ResizeObserverEntryImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(ResizeObserverEntryImpl, "init")) return false;
        if (comptime @hasDecl(ResizeObserverEntryImpl, "construction_args")) {
            inline for (ResizeObserverEntryImpl.construction_args) |arg| {
                if (comptime std.mem.eql(u8, arg, name)) return true;
            }
        }
        return false;
    }

    /// The vtable's destructor: the destruction chain.
    pub fn deinit(instance: *runtime.Instance) void {
        deinitChain(instance);
    }

    /// The destruction chain: the impl's own part (`deinitOwn`), then the
    /// parent interface's - construction in reverse. An impl that still
    /// defines `deinit` chains by hand.
    pub inline fn deinitChain(instance: *runtime.Instance) void {
        if (comptime @hasDecl(ResizeObserverEntryImpl, "deinit") and @hasDecl(ResizeObserverEntryImpl, "deinitOwn")) @compileError("ResizeObserverEntryImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(ResizeObserverEntryImpl, "deinit")) return ResizeObserverEntryImpl.deinit(instance);
        if (comptime @hasDecl(ResizeObserverEntryImpl, "deinitOwn")) ResizeObserverEntryImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "ResizeObserverEntry")) {
            if (comptime @hasDecl(impls.ResizeObserverEntry, "installHooks")) impls.ResizeObserverEntry.installHooks();
        }
    }

    pub fn get_target(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_target) @compileError("ResizeObserverEntryImpl declares no get_target: ResizeObserverEntry.target is not implemented");
        return try ResizeObserverEntryImpl.get_target(instance);
    }

    pub fn get_contentRect(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_contentRect) @compileError("ResizeObserverEntryImpl declares no get_contentRect: ResizeObserverEntry.contentRect is not implemented");
        return try ResizeObserverEntryImpl.get_contentRect(instance);
    }

    pub fn get_borderBoxSize(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_borderBoxSize) @compileError("ResizeObserverEntryImpl declares no get_borderBoxSize: ResizeObserverEntry.borderBoxSize is not implemented");
        return try ResizeObserverEntryImpl.get_borderBoxSize(instance);
    }

    pub fn get_contentBoxSize(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_contentBoxSize) @compileError("ResizeObserverEntryImpl declares no get_contentBoxSize: ResizeObserverEntry.contentBoxSize is not implemented");
        return try ResizeObserverEntryImpl.get_contentBoxSize(instance);
    }

    pub fn get_devicePixelContentBoxSize(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_devicePixelContentBoxSize) @compileError("ResizeObserverEntryImpl declares no get_devicePixelContentBoxSize: ResizeObserverEntry.devicePixelContentBoxSize is not implemented");
        return try ResizeObserverEntryImpl.get_devicePixelContentBoxSize(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_target = @hasDecl(ResizeObserverEntryImpl, "get_target"),
        .get_contentRect = @hasDecl(ResizeObserverEntryImpl, "get_contentRect"),
        .get_borderBoxSize = @hasDecl(ResizeObserverEntryImpl, "get_borderBoxSize"),
        .get_contentBoxSize = @hasDecl(ResizeObserverEntryImpl, "get_contentBoxSize"),
        .get_devicePixelContentBoxSize = @hasDecl(ResizeObserverEntryImpl, "get_devicePixelContentBoxSize"),
    };
};
