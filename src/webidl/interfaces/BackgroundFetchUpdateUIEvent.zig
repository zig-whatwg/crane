//! Generated from: background-fetch.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const BackgroundFetchUpdateUIEventImpl = @import("impls").BackgroundFetchUpdateUIEvent;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const BackgroundFetchEvent = @import("interfaces").BackgroundFetchEvent;
const BackgroundFetchRegistration = @import("interfaces").BackgroundFetchRegistration;
const BackgroundFetchEventInit = @import("dictionaries").BackgroundFetchEventInit;
const ExtendableEventInit = @import("dictionaries").ExtendableEventInit;
const BackgroundFetchUIOptions = @import("dictionaries").BackgroundFetchUIOptions;
const EventTarget = @import("interfaces").EventTarget;
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const EventInit = @import("dictionaries").EventInit;
const DOMString = @import("typedefs").DOMString;

pub const BackgroundFetchUpdateUIEvent = struct {
    pub const Meta = struct {
        pub const name = "BackgroundFetchUpdateUIEvent";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = BackgroundFetchEvent.State;
        pub const ParentInterface = BackgroundFetchEvent;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "ServiceWorker" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .ServiceWorker = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("BackgroundFetchUpdateUIEvent", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "updateUI", "call_updateUI", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "updateUI",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "composedPath",
            "stopPropagation",
            "stopImmediatePropagation",
            "preventDefault",
            "initEvent",
            "waitUntil",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("BackgroundFetchUpdateUIEvent", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("BackgroundFetchUpdateUIEvent", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*BackgroundFetchUpdateUIEventImpl.InternalState = null,
        },
    );

    const delegates = .{
        .call_updateUI = if (implemented.call_updateUI) &call_updateUI else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("BackgroundFetchUpdateUIEvent has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(BackgroundFetchUpdateUIEventImpl, "init") and @hasDecl(BackgroundFetchUpdateUIEventImpl, "initOwn")) @compileError("BackgroundFetchUpdateUIEventImpl defines both init and initOwn");
        if (comptime @hasDecl(BackgroundFetchUpdateUIEventImpl, "init")) return BackgroundFetchUpdateUIEventImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(BackgroundFetchUpdateUIEventImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try BackgroundFetchUpdateUIEventImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(BackgroundFetchUpdateUIEventImpl, "init")) return false;
        if (comptime @hasDecl(BackgroundFetchUpdateUIEventImpl, "construction_args")) {
            inline for (BackgroundFetchUpdateUIEventImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(BackgroundFetchUpdateUIEventImpl, "deinit") and @hasDecl(BackgroundFetchUpdateUIEventImpl, "deinitOwn")) @compileError("BackgroundFetchUpdateUIEventImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(BackgroundFetchUpdateUIEventImpl, "deinit")) return BackgroundFetchUpdateUIEventImpl.deinit(instance);
        if (comptime @hasDecl(BackgroundFetchUpdateUIEventImpl, "deinitOwn")) BackgroundFetchUpdateUIEventImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "BackgroundFetchUpdateUIEvent")) {
            if (comptime @hasDecl(impls.BackgroundFetchUpdateUIEvent, "installHooks")) impls.BackgroundFetchUpdateUIEvent.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 2;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, @"type": runtime.DOMString, init_data: BackgroundFetchEventInit) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("BackgroundFetchUpdateUIEventImpl declares no call_constructor: BackgroundFetchUpdateUIEvent's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(BackgroundFetchUpdateUIEventImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try BackgroundFetchUpdateUIEventImpl.call_constructor(instance, @"type", init_data);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try BackgroundFetchUpdateUIEventImpl.call_constructor(ctx, @"type", init_data);
        }
    }

    pub fn call_updateUI(instance: *runtime.Instance, options: webidl.Opt(BackgroundFetchUIOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_updateUI) @compileError("BackgroundFetchUpdateUIEventImpl declares no call_updateUI: BackgroundFetchUpdateUIEvent.updateUI is not implemented");

        return try BackgroundFetchUpdateUIEventImpl.call_updateUI(instance, options);
    }

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_updateUI",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_updateUI = false, // BackgroundFetchUpdateUIEventImpl.call_updateUI is a NotImplemented stub
        .call_constructor = @hasDecl(BackgroundFetchUpdateUIEventImpl, "call_constructor"),
    };
};
