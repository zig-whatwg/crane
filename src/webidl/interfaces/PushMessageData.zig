//! Generated from: push-api.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const PushMessageDataImpl = @import("impls").PushMessageData;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Blob = @import("interfaces").Blob;
const USVString = @import("typedefs").USVString;

pub const PushMessageData = struct {
    pub const Meta = struct {
        pub const name = "PushMessageData";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "ServiceWorker" } },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .ServiceWorker = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("PushMessageData", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "arrayBuffer", "call_arrayBuffer", 0 },
            .{ "blob", "call_blob", 0 },
            .{ "bytes", "call_bytes", 0 },
            .{ "json", "call_json", 0 },
            .{ "text", "call_text", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "arrayBuffer",
            "blob",
            "bytes",
            "json",
            "text",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("PushMessageData", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("PushMessageData", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*PushMessageDataImpl.InternalState = null,
        },
    );

    const delegates = .{
        .call_arrayBuffer = if (implemented.call_arrayBuffer) &call_arrayBuffer else null,
        .call_blob = if (implemented.call_blob) &call_blob else null,
        .call_bytes = if (implemented.call_bytes) &call_bytes else null,
        .call_json = if (implemented.call_json) &call_json else null,
        .call_text = if (implemented.call_text) &call_text else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("PushMessageData has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(PushMessageDataImpl, "init") and @hasDecl(PushMessageDataImpl, "initOwn")) @compileError("PushMessageDataImpl defines both init and initOwn");
        if (comptime @hasDecl(PushMessageDataImpl, "init")) return PushMessageDataImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(PushMessageDataImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try PushMessageDataImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(PushMessageDataImpl, "init")) return false;
        if (comptime @hasDecl(PushMessageDataImpl, "construction_args")) {
            inline for (PushMessageDataImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(PushMessageDataImpl, "deinit") and @hasDecl(PushMessageDataImpl, "deinitOwn")) @compileError("PushMessageDataImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(PushMessageDataImpl, "deinit")) return PushMessageDataImpl.deinit(instance);
        if (comptime @hasDecl(PushMessageDataImpl, "deinitOwn")) PushMessageDataImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "PushMessageData")) {
            if (comptime @hasDecl(impls.PushMessageData, "installHooks")) impls.PushMessageData.installHooks();
        }
    }

    pub fn call_arrayBuffer(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_arrayBuffer) @compileError("PushMessageDataImpl declares no call_arrayBuffer: PushMessageData.arrayBuffer is not implemented");
        return try PushMessageDataImpl.call_arrayBuffer(instance);
    }

    pub fn call_bytes(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_bytes) @compileError("PushMessageDataImpl declares no call_bytes: PushMessageData.bytes is not implemented");
        return try PushMessageDataImpl.call_bytes(instance);
    }

    pub fn call_json(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_json) @compileError("PushMessageDataImpl declares no call_json: PushMessageData.json is not implemented");
        return try PushMessageDataImpl.call_json(instance);
    }

    pub fn call_text(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.call_text) @compileError("PushMessageDataImpl declares no call_text: PushMessageData.text is not implemented");
        return try PushMessageDataImpl.call_text(instance);
    }

    pub fn call_blob(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_blob) @compileError("PushMessageDataImpl declares no call_blob: PushMessageData.blob is not implemented");
        return try PushMessageDataImpl.call_blob(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_arrayBuffer = false, // PushMessageDataImpl.call_arrayBuffer is a NotImplemented stub
        .call_bytes = false, // PushMessageDataImpl.call_bytes is a NotImplemented stub
        .call_json = false, // PushMessageDataImpl.call_json is a NotImplemented stub
        .call_text = false, // PushMessageDataImpl.call_text is a NotImplemented stub
        .call_blob = false, // PushMessageDataImpl.call_blob is a NotImplemented stub
    };
};
