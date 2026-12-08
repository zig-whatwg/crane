//! Generated from: css-highlight-api.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const HighlightImpl = @import("impls").Highlight;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const HighlightType = @import("enums").HighlightType;
const AbstractRange = @import("interfaces").AbstractRange;

pub const Highlight = struct {
    pub const Meta = struct {
        pub const name = "Highlight";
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
        pub const properties = webidl.exposure.attributes("Highlight", implemented, .{
            .{ "priority", "get_priority", "set_priority" },
            .{ "type", "get_type", "set_type" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("Highlight", implemented, .{
            .{ "priority", "get_priority", "set_priority" },
            .{ "type", "get_type", "set_type" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("Highlight", implemented, .{});

        pub const has_constructor = implemented.call_constructor;

        /// Setlike declaration (WebIDL 2.5.12): the binding defines its members
        /// (3.7.12) over the impl's set entries (`setlikeEntries`).
        pub const setlike = .{ .value_type = "AbstractRange", .readonly = false };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*HighlightImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_priority = if (implemented.get_priority) &get_priority else null,
        .get_type = if (implemented.get_type) &get_type else null,

        .set_priority = if (implemented.set_priority) &set_priority else null,
        .set_type = if (implemented.set_type) &set_type else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("Highlight has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(HighlightImpl, "init") and @hasDecl(HighlightImpl, "initOwn")) @compileError("HighlightImpl defines both init and initOwn");
        if (comptime @hasDecl(HighlightImpl, "init")) return HighlightImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(HighlightImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try HighlightImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(HighlightImpl, "init")) return false;
        if (comptime @hasDecl(HighlightImpl, "construction_args")) {
            inline for (HighlightImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(HighlightImpl, "deinit") and @hasDecl(HighlightImpl, "deinitOwn")) @compileError("HighlightImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(HighlightImpl, "deinit")) return HighlightImpl.deinit(instance);
        if (comptime @hasDecl(HighlightImpl, "deinitOwn")) HighlightImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "Highlight")) {
            if (comptime @hasDecl(impls.Highlight, "installHooks")) impls.Highlight.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, initialRanges: []const *runtime.Instance) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("HighlightImpl declares no call_constructor: Highlight's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(HighlightImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try HighlightImpl.call_constructor(instance, initialRanges);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try HighlightImpl.call_constructor(ctx, initialRanges);
        }
    }

    /// WebIDL interface types: the interface each interface-typed constructor
    /// argument converts to (ConstructorArgs variant - "" for a sole
    /// constructor -, argument index, interface).
    pub const constructor_interface_arguments = .{
        .{ "", 0, "AbstractRange" },
    };

    pub fn get_priority(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_priority) @compileError("HighlightImpl declares no get_priority: Highlight.priority is not implemented");
        return try HighlightImpl.get_priority(instance);
    }

    pub fn set_priority(instance: *runtime.Instance, value: i32) anyerror!void {
        if (comptime !implemented.set_priority) @compileError("HighlightImpl declares no set_priority: Highlight.priority is not implemented");
        try HighlightImpl.set_priority(instance, value);
    }

    pub fn get_type(instance: *runtime.Instance) anyerror!HighlightType {
        if (comptime !implemented.get_type) @compileError("HighlightImpl declares no get_type: Highlight.type is not implemented");
        return try HighlightImpl.get_type(instance);
    }

    pub fn set_type(instance: *runtime.Instance, value: HighlightType) anyerror!void {
        if (comptime !implemented.set_type) @compileError("HighlightImpl declares no set_type: Highlight.type is not implemented");
        try HighlightImpl.set_type(instance, value);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_priority = @hasDecl(HighlightImpl, "get_priority"),
        .set_priority = @hasDecl(HighlightImpl, "set_priority"),
        .get_type = @hasDecl(HighlightImpl, "get_type"),
        .set_type = @hasDecl(HighlightImpl, "set_type"),
        .call_constructor = @hasDecl(HighlightImpl, "call_constructor"),
    };

    /// The set entries of this setlike object (WebIDL 2.5.12), for the
    /// binding's setlike members.
    pub fn setlikeEntries(instance: *runtime.Instance) ?*webidl.setlike.PlatformObjects {
        return HighlightImpl.setlikeEntries(instance);
    }
};
