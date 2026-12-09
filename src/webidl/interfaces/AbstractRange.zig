//! Generated from: dom.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const AbstractRangeImpl = @import("impls").AbstractRange;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Node = @import("interfaces").Node;

pub const AbstractRange = struct {
    pub const Meta = struct {
        pub const name = "AbstractRange";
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
        pub const properties = webidl.exposure.attributes("AbstractRange", implemented, .{
            .{ "startContainer", "get_startContainer", null },
            .{ "startOffset", "get_startOffset", null },
            .{ "endContainer", "get_endContainer", null },
            .{ "endOffset", "get_endOffset", null },
            .{ "collapsed", "get_collapsed", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("AbstractRange", implemented, .{
            .{ "startContainer", "get_startContainer", null },
            .{ "startOffset", "get_startOffset", null },
            .{ "endContainer", "get_endContainer", null },
            .{ "endOffset", "get_endOffset", null },
            .{ "collapsed", "get_collapsed", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("AbstractRange", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*AbstractRangeImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_collapsed = if (implemented.get_collapsed) &get_collapsed else null,
        .get_endContainer = if (implemented.get_endContainer) &get_endContainer else null,
        .get_endOffset = if (implemented.get_endOffset) &get_endOffset else null,
        .get_startContainer = if (implemented.get_startContainer) &get_startContainer else null,
        .get_startOffset = if (implemented.get_startOffset) &get_startOffset else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("AbstractRange has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(AbstractRangeImpl, "init") and @hasDecl(AbstractRangeImpl, "initOwn")) @compileError("AbstractRangeImpl defines both init and initOwn");
        if (comptime @hasDecl(AbstractRangeImpl, "init")) return AbstractRangeImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(AbstractRangeImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try AbstractRangeImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(AbstractRangeImpl, "init")) return false;
        if (comptime @hasDecl(AbstractRangeImpl, "construction_args")) {
            inline for (AbstractRangeImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(AbstractRangeImpl, "deinit") and @hasDecl(AbstractRangeImpl, "deinitOwn")) @compileError("AbstractRangeImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(AbstractRangeImpl, "deinit")) return AbstractRangeImpl.deinit(instance);
        if (comptime @hasDecl(AbstractRangeImpl, "deinitOwn")) AbstractRangeImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "AbstractRange")) {
            if (comptime @hasDecl(impls.AbstractRange, "installHooks")) impls.AbstractRange.installHooks();
        }
    }

    pub fn get_startContainer(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_startContainer) @compileError("AbstractRangeImpl declares no get_startContainer: AbstractRange.startContainer is not implemented");
        return try AbstractRangeImpl.get_startContainer(instance);
    }

    pub fn get_startOffset(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_startOffset) @compileError("AbstractRangeImpl declares no get_startOffset: AbstractRange.startOffset is not implemented");
        return try AbstractRangeImpl.get_startOffset(instance);
    }

    pub fn get_endContainer(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_endContainer) @compileError("AbstractRangeImpl declares no get_endContainer: AbstractRange.endContainer is not implemented");
        return try AbstractRangeImpl.get_endContainer(instance);
    }

    pub fn get_endOffset(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_endOffset) @compileError("AbstractRangeImpl declares no get_endOffset: AbstractRange.endOffset is not implemented");
        return try AbstractRangeImpl.get_endOffset(instance);
    }

    pub fn get_collapsed(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_collapsed) @compileError("AbstractRangeImpl declares no get_collapsed: AbstractRange.collapsed is not implemented");
        return try AbstractRangeImpl.get_collapsed(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_startContainer = @hasDecl(AbstractRangeImpl, "get_startContainer"),
        .get_startOffset = @hasDecl(AbstractRangeImpl, "get_startOffset"),
        .get_endContainer = @hasDecl(AbstractRangeImpl, "get_endContainer"),
        .get_endOffset = @hasDecl(AbstractRangeImpl, "get_endOffset"),
        .get_collapsed = @hasDecl(AbstractRangeImpl, "get_collapsed"),
    };
};
