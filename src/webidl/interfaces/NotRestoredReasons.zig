//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const NotRestoredReasonsImpl = @import("impls").NotRestoredReasons;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const NotRestoredReasonDetails = @import("interfaces").NotRestoredReasonDetails;
const USVString = @import("typedefs").USVString;
const DOMString = @import("typedefs").DOMString;

pub const NotRestoredReasons = struct {
    pub const Meta = struct {
        pub const name = "NotRestoredReasons";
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
        pub const properties = webidl.exposure.attributes("NotRestoredReasons", implemented, .{
            .{ "src", "get_src", null },
            .{ "id", "get_id", null },
            .{ "name", "get_name", null },
            .{ "url", "get_url", null },
            .{ "reasons", "get_reasons", null },
            .{ "children", "get_children", null },
        });

        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and
        /// the binding gives each isolated world a frozen array of its own.
        pub const frozen_array_attributes = .{
            "reasons",
            "children",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "toJSON", "call_toJSON", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "toJSON",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("NotRestoredReasons", implemented, .{
            .{ "src", "get_src", null },
            .{ "id", "get_id", null },
            .{ "name", "get_name", null },
            .{ "url", "get_url", null },
            .{ "reasons", "get_reasons", null },
            .{ "children", "get_children", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("NotRestoredReasons", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*NotRestoredReasonsImpl.InternalState = null,
        },
    );

    /// WebIDL 3.7.7.1.1, the default toJSON steps: the attributes they read, in order -
    /// identifier, the interface whose getter runs, its getter. The binding runs them.
    pub const default_to_json = webidl.exposure.rows(.{
        .{ @import("interfaces").NotRestoredReasons.implemented.get_src, .{ "src", @import("interfaces").NotRestoredReasons, "get_src" } },
        .{ @import("interfaces").NotRestoredReasons.implemented.get_id, .{ "id", @import("interfaces").NotRestoredReasons, "get_id" } },
        .{ @import("interfaces").NotRestoredReasons.implemented.get_name, .{ "name", @import("interfaces").NotRestoredReasons, "get_name" } },
        .{ @import("interfaces").NotRestoredReasons.implemented.get_url, .{ "url", @import("interfaces").NotRestoredReasons, "get_url" } },
        .{ @import("interfaces").NotRestoredReasons.implemented.get_reasons, .{ "reasons", @import("interfaces").NotRestoredReasons, "get_reasons" } },
        .{ @import("interfaces").NotRestoredReasons.implemented.get_children, .{ "children", @import("interfaces").NotRestoredReasons, "get_children" } },
    });

    const delegates = .{
        .get_children = if (implemented.get_children) &get_children else null,
        .get_id = if (implemented.get_id) &get_id else null,
        .get_name = if (implemented.get_name) &get_name else null,
        .get_reasons = if (implemented.get_reasons) &get_reasons else null,
        .get_src = if (implemented.get_src) &get_src else null,
        .get_url = if (implemented.get_url) &get_url else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("NotRestoredReasons has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(NotRestoredReasonsImpl, "init") and @hasDecl(NotRestoredReasonsImpl, "initOwn")) @compileError("NotRestoredReasonsImpl defines both init and initOwn");
        if (comptime @hasDecl(NotRestoredReasonsImpl, "init")) return NotRestoredReasonsImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(NotRestoredReasonsImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try NotRestoredReasonsImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(NotRestoredReasonsImpl, "init")) return false;
        if (comptime @hasDecl(NotRestoredReasonsImpl, "construction_args")) {
            inline for (NotRestoredReasonsImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(NotRestoredReasonsImpl, "deinit") and @hasDecl(NotRestoredReasonsImpl, "deinitOwn")) @compileError("NotRestoredReasonsImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(NotRestoredReasonsImpl, "deinit")) return NotRestoredReasonsImpl.deinit(instance);
        if (comptime @hasDecl(NotRestoredReasonsImpl, "deinitOwn")) NotRestoredReasonsImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "NotRestoredReasons")) {
            if (comptime @hasDecl(impls.NotRestoredReasons, "installHooks")) impls.NotRestoredReasons.installHooks();
        }
    }

    pub fn get_src(instance: *runtime.Instance) anyerror!?runtime.USVString {
        if (comptime !implemented.get_src) @compileError("NotRestoredReasonsImpl declares no get_src: NotRestoredReasons.src is not implemented");
        return try NotRestoredReasonsImpl.get_src(instance);
    }

    pub fn get_id(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_id) @compileError("NotRestoredReasonsImpl declares no get_id: NotRestoredReasons.id is not implemented");
        return try NotRestoredReasonsImpl.get_id(instance);
    }

    pub fn get_name(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_name) @compileError("NotRestoredReasonsImpl declares no get_name: NotRestoredReasons.name is not implemented");
        return try NotRestoredReasonsImpl.get_name(instance);
    }

    pub fn get_url(instance: *runtime.Instance) anyerror!?runtime.USVString {
        if (comptime !implemented.get_url) @compileError("NotRestoredReasonsImpl declares no get_url: NotRestoredReasons.url is not implemented");
        return try NotRestoredReasonsImpl.get_url(instance);
    }

    pub fn get_reasons(instance: *runtime.Instance) anyerror!?runtime.JSValue {
        if (comptime !implemented.get_reasons) @compileError("NotRestoredReasonsImpl declares no get_reasons: NotRestoredReasons.reasons is not implemented");
        return try NotRestoredReasonsImpl.get_reasons(instance);
    }

    pub fn get_children(instance: *runtime.Instance) anyerror!?runtime.JSValue {
        if (comptime !implemented.get_children) @compileError("NotRestoredReasonsImpl declares no get_children: NotRestoredReasons.children is not implemented");
        return try NotRestoredReasonsImpl.get_children(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_src = @hasDecl(NotRestoredReasonsImpl, "get_src"),
        .get_id = @hasDecl(NotRestoredReasonsImpl, "get_id"),
        .get_name = @hasDecl(NotRestoredReasonsImpl, "get_name"),
        .get_url = @hasDecl(NotRestoredReasonsImpl, "get_url"),
        .get_reasons = @hasDecl(NotRestoredReasonsImpl, "get_reasons"),
        .get_children = @hasDecl(NotRestoredReasonsImpl, "get_children"),
        .call_toJSON = true,
    };
};
