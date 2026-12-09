//! Generated from: dom.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const XPathNSResolverImpl = @import("impls").XPathNSResolver;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMString = @import("typedefs").DOMString;

pub const XPathNSResolver = struct {
    pub const Meta = struct {
        pub const name = "XPathNSResolver";
        pub const is_mixin = false;
        pub const is_callback_interface = true;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("XPathNSResolver", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "lookupNamespaceURI", "call_lookupNamespaceURI", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "lookupNamespaceURI",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("XPathNSResolver", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("XPathNSResolver", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*XPathNSResolverImpl.InternalState = null,
        },
    );

    const delegates = .{
        .call_lookupNamespaceURI = if (implemented.call_lookupNamespaceURI) &call_lookupNamespaceURI else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("XPathNSResolver has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(XPathNSResolverImpl, "init") and @hasDecl(XPathNSResolverImpl, "initOwn")) @compileError("XPathNSResolverImpl defines both init and initOwn");
        if (comptime @hasDecl(XPathNSResolverImpl, "init")) return XPathNSResolverImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(XPathNSResolverImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try XPathNSResolverImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(XPathNSResolverImpl, "init")) return false;
        if (comptime @hasDecl(XPathNSResolverImpl, "construction_args")) {
            inline for (XPathNSResolverImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(XPathNSResolverImpl, "deinit") and @hasDecl(XPathNSResolverImpl, "deinitOwn")) @compileError("XPathNSResolverImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(XPathNSResolverImpl, "deinit")) return XPathNSResolverImpl.deinit(instance);
        if (comptime @hasDecl(XPathNSResolverImpl, "deinitOwn")) XPathNSResolverImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "XPathNSResolver")) {
            if (comptime @hasDecl(impls.XPathNSResolver, "installHooks")) impls.XPathNSResolver.installHooks();
        }
    }

    pub fn call_lookupNamespaceURI(instance: *runtime.Instance, prefix: ?runtime.DOMString) anyerror!?runtime.DOMString {
        if (comptime !implemented.call_lookupNamespaceURI) @compileError("XPathNSResolverImpl declares no call_lookupNamespaceURI: XPathNSResolver.lookupNamespaceURI is not implemented");

        return try XPathNSResolverImpl.call_lookupNamespaceURI(instance, prefix);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_lookupNamespaceURI = @hasDecl(XPathNSResolverImpl, "call_lookupNamespaceURI"),
    };

    const engine = @import("engine");

    /// WebIDL 3.11 "call a user object's operation" for `lookupNamespaceURI`.
    pub fn invoke_lookupNamespaceURI(
        realm: engine.Context,
        callback: *const engine.CallbackInterface,
        this_arg: engine.CallbackThis,
        prefix: ?runtime.DOMString,
        behavior: engine.ExceptionBehavior,
        allocator: std.mem.Allocator,
    ) engine.Error!engine.Returned(?runtime.DOMString) {
        return engine.callUserObjectOperationAs(?runtime.DOMString, .{ .identifier = "XPathNSResolver" }, realm, callback, "lookupNamespaceURI", this_arg, .{prefix}, behavior, allocator);
    }
};
