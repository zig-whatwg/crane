//! Generated from: websockets.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CloseEventImpl = @import("impls").CloseEvent;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Event = @import("interfaces").Event;
const DOMString = @import("typedefs").DOMString;
const EventTarget = @import("interfaces").EventTarget;
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const EventInit = @import("dictionaries").EventInit;
const USVString = @import("typedefs").USVString;
const CloseEventInit = @import("dictionaries").CloseEventInit;

pub const CloseEvent = struct {
    pub const Meta = struct {
        pub const name = "CloseEvent";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = Event.State;
        pub const ParentInterface = Event;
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
        pub const properties = webidl.exposure.attributes("CloseEvent", implemented, .{
            .{ "wasClean", "get_wasClean", null },
            .{ "code", "get_code", null },
            .{ "reason", "get_reason", null },
        });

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
        pub const eager_properties = webidl.exposure.attributes("CloseEvent", implemented, .{
            .{ "wasClean", "get_wasClean", null },
            .{ "code", "get_code", null },
            .{ "reason", "get_reason", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CloseEvent", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            wasClean: bool = undefined,
            code: u16 = undefined,
            reason: runtime.USVString = undefined,
            _internal: ?*CloseEventImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_code = if (implemented.get_code) &get_code else null,
        .get_reason = if (implemented.get_reason) &get_reason else null,
        .get_wasClean = if (implemented.get_wasClean) &get_wasClean else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("CloseEvent has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(CloseEventImpl, "init") and @hasDecl(CloseEventImpl, "initOwn")) @compileError("CloseEventImpl defines both init and initOwn");
        if (comptime @hasDecl(CloseEventImpl, "init")) return CloseEventImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(CloseEventImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try CloseEventImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(CloseEventImpl, "init")) return false;
        if (comptime @hasDecl(CloseEventImpl, "construction_args")) {
            inline for (CloseEventImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(CloseEventImpl, "deinit") and @hasDecl(CloseEventImpl, "deinitOwn")) @compileError("CloseEventImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(CloseEventImpl, "deinit")) return CloseEventImpl.deinit(instance);
        if (comptime @hasDecl(CloseEventImpl, "deinitOwn")) CloseEventImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CloseEvent")) {
            if (comptime @hasDecl(impls.CloseEvent, "installHooks")) impls.CloseEvent.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, @"type": runtime.DOMString, eventInitDict: webidl.Opt(CloseEventInit)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("CloseEventImpl declares no call_constructor: CloseEvent's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(CloseEventImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try CloseEventImpl.call_constructor(instance, @"type", eventInitDict);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try CloseEventImpl.call_constructor(ctx, @"type", eventInitDict);
        }
    }

    pub fn get_wasClean(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_wasClean) @compileError("CloseEventImpl declares no get_wasClean: CloseEvent.wasClean is not implemented");
        return try CloseEventImpl.get_wasClean(instance);
    }

    pub fn get_code(instance: *runtime.Instance) anyerror!u16 {
        if (comptime !implemented.get_code) @compileError("CloseEventImpl declares no get_code: CloseEvent.code is not implemented");
        return try CloseEventImpl.get_code(instance);
    }

    pub fn get_reason(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_reason) @compileError("CloseEventImpl declares no get_reason: CloseEvent.reason is not implemented");
        return try CloseEventImpl.get_reason(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_wasClean = @hasDecl(CloseEventImpl, "get_wasClean"),
        .get_code = @hasDecl(CloseEventImpl, "get_code"),
        .get_reason = @hasDecl(CloseEventImpl, "get_reason"),
        .call_constructor = @hasDecl(CloseEventImpl, "call_constructor"),
    };
};
