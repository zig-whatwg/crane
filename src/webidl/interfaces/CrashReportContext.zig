//! Generated from: crash-reporting.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CrashReportContextImpl = @import("impls").CrashReportContext;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMString = @import("typedefs").DOMString;

pub const CrashReportContext = struct {
    pub const Meta = struct {
        pub const name = "CrashReportContext";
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
        pub const properties = webidl.exposure.attributes("CrashReportContext", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "initialize", "call_initialize", 1 },
            .{ "set", "call_set", 2 },
            .{ "delete", "call_delete", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "initialize",
            "set",
            "delete",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CrashReportContext", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CrashReportContext", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CrashReportContextImpl.InternalState = null,
        },
    );

    const delegates = .{
        .call_delete = if (implemented.call_delete) &call_delete else null,
        .call_initialize = if (implemented.call_initialize) &call_initialize else null,
        .call_set = if (implemented.call_set) &call_set else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("CrashReportContext has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(CrashReportContextImpl, "init") and @hasDecl(CrashReportContextImpl, "initOwn")) @compileError("CrashReportContextImpl defines both init and initOwn");
        if (comptime @hasDecl(CrashReportContextImpl, "init")) return CrashReportContextImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(CrashReportContextImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try CrashReportContextImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(CrashReportContextImpl, "init")) return false;
        if (comptime @hasDecl(CrashReportContextImpl, "construction_args")) {
            inline for (CrashReportContextImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(CrashReportContextImpl, "deinit") and @hasDecl(CrashReportContextImpl, "deinitOwn")) @compileError("CrashReportContextImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(CrashReportContextImpl, "deinit")) return CrashReportContextImpl.deinit(instance);
        if (comptime @hasDecl(CrashReportContextImpl, "deinitOwn")) CrashReportContextImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CrashReportContext")) {
            if (comptime @hasDecl(impls.CrashReportContext, "installHooks")) impls.CrashReportContext.installHooks();
        }
    }

    pub fn call_set(instance: *runtime.Instance, key: runtime.DOMString, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.call_set) @compileError("CrashReportContextImpl declares no call_set: CrashReportContext.set is not implemented");

        return try CrashReportContextImpl.call_set(instance, key, value);
    }

    pub fn call_delete(instance: *runtime.Instance, key: runtime.DOMString) anyerror!void {
        if (comptime !implemented.call_delete) @compileError("CrashReportContextImpl declares no call_delete: CrashReportContext.delete is not implemented");

        return try CrashReportContextImpl.call_delete(instance, key);
    }

    pub fn call_initialize(instance: *runtime.Instance, length: u64) anyerror!runtime.JSValue {
        if (comptime !implemented.call_initialize) @compileError("CrashReportContextImpl declares no call_initialize: CrashReportContext.initialize is not implemented");

        return try CrashReportContextImpl.call_initialize(instance, length);
    }

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_initialize",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_set = false, // CrashReportContextImpl.call_set is a NotImplemented stub
        .call_delete = false, // CrashReportContextImpl.call_delete is a NotImplemented stub
        .call_initialize = false, // CrashReportContextImpl.call_initialize is a NotImplemented stub
    };
};
