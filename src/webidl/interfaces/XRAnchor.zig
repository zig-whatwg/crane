//! Generated from: anchors.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const XRAnchorImpl = @import("impls").XRAnchor;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMString = @import("typedefs").DOMString;
const XRSpace = @import("interfaces").XRSpace;

pub const XRAnchor = struct {
    pub const Meta = struct {
        pub const name = "XRAnchor";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "SecureContext" },
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("XRAnchor", implemented, .{
            .{ "anchorSpace", "get_anchorSpace", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "requestPersistentHandle", "call_requestPersistentHandle", 0 },
            .{ "delete", "call_delete", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "requestPersistentHandle",
            "delete",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("XRAnchor", implemented, .{
            .{ "anchorSpace", "get_anchorSpace", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("XRAnchor", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*XRAnchorImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_anchorSpace = if (implemented.get_anchorSpace) &get_anchorSpace else null,

        .call_delete = if (implemented.call_delete) &call_delete else null,
        .call_requestPersistentHandle = if (implemented.call_requestPersistentHandle) &call_requestPersistentHandle else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("XRAnchor has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(XRAnchorImpl, "init") and @hasDecl(XRAnchorImpl, "initOwn")) @compileError("XRAnchorImpl defines both init and initOwn");
        if (comptime @hasDecl(XRAnchorImpl, "init")) return XRAnchorImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(XRAnchorImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try XRAnchorImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(XRAnchorImpl, "init")) return false;
        if (comptime @hasDecl(XRAnchorImpl, "construction_args")) {
            inline for (XRAnchorImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(XRAnchorImpl, "deinit") and @hasDecl(XRAnchorImpl, "deinitOwn")) @compileError("XRAnchorImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(XRAnchorImpl, "deinit")) return XRAnchorImpl.deinit(instance);
        if (comptime @hasDecl(XRAnchorImpl, "deinitOwn")) XRAnchorImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "XRAnchor")) {
            if (comptime @hasDecl(impls.XRAnchor, "installHooks")) impls.XRAnchor.installHooks();
        }
    }

    pub fn get_anchorSpace(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_anchorSpace) @compileError("XRAnchorImpl declares no get_anchorSpace: XRAnchor.anchorSpace is not implemented");
        return try XRAnchorImpl.get_anchorSpace(instance);
    }

    pub fn call_requestPersistentHandle(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_requestPersistentHandle) @compileError("XRAnchorImpl declares no call_requestPersistentHandle: XRAnchor.requestPersistentHandle is not implemented");
        return try XRAnchorImpl.call_requestPersistentHandle(instance);
    }

    pub fn call_delete(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_delete) @compileError("XRAnchorImpl declares no call_delete: XRAnchor.delete is not implemented");
        return try XRAnchorImpl.call_delete(instance);
    }

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_requestPersistentHandle",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_anchorSpace = false, // XRAnchorImpl.get_anchorSpace is a NotImplemented stub
        .call_requestPersistentHandle = false, // XRAnchorImpl.call_requestPersistentHandle is a NotImplemented stub
        .call_delete = false, // XRAnchorImpl.call_delete is a NotImplemented stub
    };
};
