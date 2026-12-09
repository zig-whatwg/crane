//! Generated from: streams.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const WritableStreamDefaultControllerImpl = @import("impls").WritableStreamDefaultController;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const AbortSignal = @import("interfaces").AbortSignal;

pub const WritableStreamDefaultController = struct {
    pub const Meta = struct {
        pub const name = "WritableStreamDefaultController";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "*" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in_all_contexts = true;

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("WritableStreamDefaultController", implemented, .{
            .{ "signal", "get_signal", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "error", "call_error", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "error",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("WritableStreamDefaultController", implemented, .{
            .{ "signal", "get_signal", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("WritableStreamDefaultController", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*WritableStreamDefaultControllerImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_signal = if (implemented.get_signal) &get_signal else null,

        .call_error = if (implemented.call_error) &call_error else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("WritableStreamDefaultController has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(WritableStreamDefaultControllerImpl, "init") and @hasDecl(WritableStreamDefaultControllerImpl, "initOwn")) @compileError("WritableStreamDefaultControllerImpl defines both init and initOwn");
        if (comptime @hasDecl(WritableStreamDefaultControllerImpl, "init")) return WritableStreamDefaultControllerImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(WritableStreamDefaultControllerImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try WritableStreamDefaultControllerImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(WritableStreamDefaultControllerImpl, "init")) return false;
        if (comptime @hasDecl(WritableStreamDefaultControllerImpl, "construction_args")) {
            inline for (WritableStreamDefaultControllerImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(WritableStreamDefaultControllerImpl, "deinit") and @hasDecl(WritableStreamDefaultControllerImpl, "deinitOwn")) @compileError("WritableStreamDefaultControllerImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(WritableStreamDefaultControllerImpl, "deinit")) return WritableStreamDefaultControllerImpl.deinit(instance);
        if (comptime @hasDecl(WritableStreamDefaultControllerImpl, "deinitOwn")) WritableStreamDefaultControllerImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "WritableStreamDefaultController")) {
            if (comptime @hasDecl(impls.WritableStreamDefaultController, "installHooks")) impls.WritableStreamDefaultController.installHooks();
        }
    }

    pub fn get_signal(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_signal) @compileError("WritableStreamDefaultControllerImpl declares no get_signal: WritableStreamDefaultController.signal is not implemented");
        return try WritableStreamDefaultControllerImpl.get_signal(instance);
    }

    pub fn call_error(instance: *runtime.Instance, e: webidl.Opt(runtime.JSValue)) anyerror!void {
        if (comptime !implemented.call_error) @compileError("WritableStreamDefaultControllerImpl declares no call_error: WritableStreamDefaultController.error is not implemented");

        return try WritableStreamDefaultControllerImpl.call_error(instance, e);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_signal = @hasDecl(WritableStreamDefaultControllerImpl, "get_signal"),
        .call_error = @hasDecl(WritableStreamDefaultControllerImpl, "call_error"),
    };
};
