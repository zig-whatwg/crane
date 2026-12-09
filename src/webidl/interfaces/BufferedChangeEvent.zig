//! Generated from: media-source.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const BufferedChangeEventImpl = @import("impls").BufferedChangeEvent;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Event = @import("interfaces").Event;
const TimeRanges = @import("interfaces").TimeRanges;
const EventTarget = @import("interfaces").EventTarget;
const BufferedChangeEventInit = @import("dictionaries").BufferedChangeEventInit;
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const EventInit = @import("dictionaries").EventInit;
const DOMString = @import("typedefs").DOMString;

pub const BufferedChangeEvent = struct {
    pub const Meta = struct {
        pub const name = "BufferedChangeEvent";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = Event.State;
        pub const ParentInterface = Event;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "DedicatedWorker" } } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .DedicatedWorker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("BufferedChangeEvent", implemented, .{
            .{ "addedRanges", "get_addedRanges", null },
            .{ "removedRanges", "get_removedRanges", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "addedRanges",
            "removedRanges",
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
        pub const eager_properties = webidl.exposure.attributes("BufferedChangeEvent", implemented, .{
            .{ "addedRanges", "get_addedRanges", null },
            .{ "removedRanges", "get_removedRanges", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("BufferedChangeEvent", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_addedRanges: ?*runtime.Instance = null,
            cached_removedRanges: ?*runtime.Instance = null,
            _internal: ?*BufferedChangeEventImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_addedRanges = if (implemented.get_addedRanges) &get_addedRanges else null,
        .get_removedRanges = if (implemented.get_removedRanges) &get_removedRanges else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("BufferedChangeEvent has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(BufferedChangeEventImpl, "init") and @hasDecl(BufferedChangeEventImpl, "initOwn")) @compileError("BufferedChangeEventImpl defines both init and initOwn");
        if (comptime @hasDecl(BufferedChangeEventImpl, "init")) return BufferedChangeEventImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(BufferedChangeEventImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try BufferedChangeEventImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(BufferedChangeEventImpl, "init")) return false;
        if (comptime @hasDecl(BufferedChangeEventImpl, "construction_args")) {
            inline for (BufferedChangeEventImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(BufferedChangeEventImpl, "deinit") and @hasDecl(BufferedChangeEventImpl, "deinitOwn")) @compileError("BufferedChangeEventImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(BufferedChangeEventImpl, "deinit")) return BufferedChangeEventImpl.deinit(instance);
        if (comptime @hasDecl(BufferedChangeEventImpl, "deinitOwn")) BufferedChangeEventImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "BufferedChangeEvent")) {
            if (comptime @hasDecl(impls.BufferedChangeEvent, "installHooks")) impls.BufferedChangeEvent.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, @"type": runtime.DOMString, eventInitDict: webidl.Opt(BufferedChangeEventInit)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("BufferedChangeEventImpl declares no call_constructor: BufferedChangeEvent's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(BufferedChangeEventImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try BufferedChangeEventImpl.call_constructor(instance, @"type", eventInitDict);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try BufferedChangeEventImpl.call_constructor(ctx, @"type", eventInitDict);
        }
    }

    /// Extended attributes: [SameObject]
    pub fn get_addedRanges(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_addedRanges) @compileError("BufferedChangeEventImpl declares no get_addedRanges: BufferedChangeEvent.addedRanges is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_addedRanges) |cached| {
            return cached;
        }
        const value = try BufferedChangeEventImpl.get_addedRanges(instance);
        try @import("dom").same_object_cache.made(instance, value, "addedRanges", .impl_keeps);
        state.own.cached_addedRanges = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_removedRanges(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_removedRanges) @compileError("BufferedChangeEventImpl declares no get_removedRanges: BufferedChangeEvent.removedRanges is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_removedRanges) |cached| {
            return cached;
        }
        const value = try BufferedChangeEventImpl.get_removedRanges(instance);
        try @import("dom").same_object_cache.made(instance, value, "removedRanges", .impl_keeps);
        state.own.cached_removedRanges = value;
        return value;
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_addedRanges = false, // BufferedChangeEventImpl.get_addedRanges is a NotImplemented stub
        .get_removedRanges = false, // BufferedChangeEventImpl.get_removedRanges is a NotImplemented stub
        .call_constructor = @hasDecl(BufferedChangeEventImpl, "call_constructor"),
    };
};
