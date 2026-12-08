//! Generated from: intersection-observer.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const IntersectionObserverImpl = @import("impls").IntersectionObserver;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Element = @import("interfaces").Element;
const ElementOrDocument = @import("typedefs").ElementOrDocument;
const IntersectionObserverCallback = @import("callbacks").IntersectionObserverCallback;
const IntersectionObserverInit = @import("dictionaries").IntersectionObserverInit;
const IntersectionObserverEntry = @import("interfaces").IntersectionObserverEntry;
const DOMString = @import("typedefs").DOMString;

pub const IntersectionObserver = struct {
    pub const Meta = struct {
        pub const name = "IntersectionObserver";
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
        pub const properties = webidl.exposure.attributes("IntersectionObserver", implemented, .{
            .{ "root", "get_root", null },
            .{ "rootMargin", "get_rootMargin", null },
            .{ "scrollMargin", "get_scrollMargin", null },
            .{ "thresholds", "get_thresholds", null },
            .{ "delay", "get_delay", null },
            .{ "trackVisibility", "get_trackVisibility", null },
        });

        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and
        /// the binding gives each isolated world a frozen array of its own.
        pub const frozen_array_attributes = .{
            "thresholds",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "observe", "call_observe", 1 },
            .{ "unobserve", "call_unobserve", 1 },
            .{ "disconnect", "call_disconnect", 0 },
            .{ "takeRecords", "call_takeRecords", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "observe",
            "unobserve",
            "disconnect",
            "takeRecords",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("IntersectionObserver", implemented, .{
            .{ "root", "get_root", null },
            .{ "rootMargin", "get_rootMargin", null },
            .{ "scrollMargin", "get_scrollMargin", null },
            .{ "thresholds", "get_thresholds", null },
            .{ "delay", "get_delay", null },
            .{ "trackVisibility", "get_trackVisibility", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("IntersectionObserver", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            rootMargin: runtime.DOMString = undefined,
            scrollMargin: runtime.DOMString = undefined,
            delay: i32 = undefined,
            trackVisibility: bool = undefined,
            _internal: ?*IntersectionObserverImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_delay = if (implemented.get_delay) &get_delay else null,
        .get_root = if (implemented.get_root) &get_root else null,
        .get_rootMargin = if (implemented.get_rootMargin) &get_rootMargin else null,
        .get_scrollMargin = if (implemented.get_scrollMargin) &get_scrollMargin else null,
        .get_thresholds = if (implemented.get_thresholds) &get_thresholds else null,
        .get_trackVisibility = if (implemented.get_trackVisibility) &get_trackVisibility else null,

        .call_disconnect = if (implemented.call_disconnect) &call_disconnect else null,
        .call_observe = if (implemented.call_observe) &call_observe else null,
        .call_takeRecords = if (implemented.call_takeRecords) &call_takeRecords else null,
        .call_unobserve = if (implemented.call_unobserve) &call_unobserve else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("IntersectionObserver has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(IntersectionObserverImpl, "init") and @hasDecl(IntersectionObserverImpl, "initOwn")) @compileError("IntersectionObserverImpl defines both init and initOwn");
        if (comptime @hasDecl(IntersectionObserverImpl, "init")) return IntersectionObserverImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(IntersectionObserverImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try IntersectionObserverImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(IntersectionObserverImpl, "init")) return false;
        if (comptime @hasDecl(IntersectionObserverImpl, "construction_args")) {
            inline for (IntersectionObserverImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(IntersectionObserverImpl, "deinit") and @hasDecl(IntersectionObserverImpl, "deinitOwn")) @compileError("IntersectionObserverImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(IntersectionObserverImpl, "deinit")) return IntersectionObserverImpl.deinit(instance);
        if (comptime @hasDecl(IntersectionObserverImpl, "deinitOwn")) IntersectionObserverImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "IntersectionObserver")) {
            if (comptime @hasDecl(impls.IntersectionObserver, "installHooks")) impls.IntersectionObserver.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, callback: IntersectionObserverCallback, options: webidl.Opt(IntersectionObserverInit)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("IntersectionObserverImpl declares no call_constructor: IntersectionObserver's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(IntersectionObserverImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try IntersectionObserverImpl.call_constructor(instance, callback, options);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try IntersectionObserverImpl.call_constructor(ctx, callback, options);
        }
    }

    pub fn get_root(instance: *runtime.Instance) anyerror!?ElementOrDocument {
        if (comptime !implemented.get_root) @compileError("IntersectionObserverImpl declares no get_root: IntersectionObserver.root is not implemented");
        return try IntersectionObserverImpl.get_root(instance);
    }

    pub fn get_rootMargin(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_rootMargin) @compileError("IntersectionObserverImpl declares no get_rootMargin: IntersectionObserver.rootMargin is not implemented");
        return try IntersectionObserverImpl.get_rootMargin(instance);
    }

    pub fn get_scrollMargin(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_scrollMargin) @compileError("IntersectionObserverImpl declares no get_scrollMargin: IntersectionObserver.scrollMargin is not implemented");
        return try IntersectionObserverImpl.get_scrollMargin(instance);
    }

    pub fn get_thresholds(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_thresholds) @compileError("IntersectionObserverImpl declares no get_thresholds: IntersectionObserver.thresholds is not implemented");
        return try IntersectionObserverImpl.get_thresholds(instance);
    }

    pub fn get_delay(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_delay) @compileError("IntersectionObserverImpl declares no get_delay: IntersectionObserver.delay is not implemented");
        return try IntersectionObserverImpl.get_delay(instance);
    }

    pub fn get_trackVisibility(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_trackVisibility) @compileError("IntersectionObserverImpl declares no get_trackVisibility: IntersectionObserver.trackVisibility is not implemented");
        return try IntersectionObserverImpl.get_trackVisibility(instance);
    }

    pub fn call_unobserve(instance: *runtime.Instance, target: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_unobserve) @compileError("IntersectionObserverImpl declares no call_unobserve: IntersectionObserver.unobserve is not implemented");

        return try IntersectionObserverImpl.call_unobserve(instance, target);
    }

    pub fn call_observe(instance: *runtime.Instance, target: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_observe) @compileError("IntersectionObserverImpl declares no call_observe: IntersectionObserver.observe is not implemented");

        return try IntersectionObserverImpl.call_observe(instance, target);
    }

    pub fn call_disconnect(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_disconnect) @compileError("IntersectionObserverImpl declares no call_disconnect: IntersectionObserver.disconnect is not implemented");
        return try IntersectionObserverImpl.call_disconnect(instance);
    }

    pub fn call_takeRecords(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_takeRecords) @compileError("IntersectionObserverImpl declares no call_takeRecords: IntersectionObserver.takeRecords is not implemented");
        return try IntersectionObserverImpl.call_takeRecords(instance);
    }

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_unobserve", 0, "Element" },
        .{ "call_observe", 0, "Element" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_root = @hasDecl(IntersectionObserverImpl, "get_root"),
        .get_rootMargin = @hasDecl(IntersectionObserverImpl, "get_rootMargin"),
        .get_scrollMargin = @hasDecl(IntersectionObserverImpl, "get_scrollMargin"),
        .get_thresholds = @hasDecl(IntersectionObserverImpl, "get_thresholds"),
        .get_delay = @hasDecl(IntersectionObserverImpl, "get_delay"),
        .get_trackVisibility = @hasDecl(IntersectionObserverImpl, "get_trackVisibility"),
        .call_unobserve = @hasDecl(IntersectionObserverImpl, "call_unobserve"),
        .call_observe = @hasDecl(IntersectionObserverImpl, "call_observe"),
        .call_disconnect = @hasDecl(IntersectionObserverImpl, "call_disconnect"),
        .call_takeRecords = @hasDecl(IntersectionObserverImpl, "call_takeRecords"),
        .call_constructor = @hasDecl(IntersectionObserverImpl, "call_constructor"),
    };
};
