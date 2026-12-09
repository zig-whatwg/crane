//! Generated from: prompt-api.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const LanguageModelToolErrorImpl = @import("impls").LanguageModelToolError;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const LanguageModelToolErrorInit = @import("dictionaries").LanguageModelToolErrorInit;
const DOMString = @import("typedefs").DOMString;

pub const LanguageModelToolError = struct {
    pub const Meta = struct {
        pub const name = "LanguageModelToolError";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Globals with no interface object for this interface (golden rule 2:
        /// src/webidl/codegen/interface_object_removals.zig); "*" is every global.
        pub const no_interface_object_in = .{"*"};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("LanguageModelToolError", implemented, .{
            .{ "callId", "get_callId", null },
            .{ "name", "get_name", null },
            .{ "errorMessage", "get_errorMessage", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("LanguageModelToolError", implemented, .{
            .{ "callId", "get_callId", null },
            .{ "name", "get_name", null },
            .{ "errorMessage", "get_errorMessage", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("LanguageModelToolError", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*LanguageModelToolErrorImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_callId = if (implemented.get_callId) &get_callId else null,
        .get_errorMessage = if (implemented.get_errorMessage) &get_errorMessage else null,
        .get_name = if (implemented.get_name) &get_name else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("LanguageModelToolError has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(LanguageModelToolErrorImpl, "init") and @hasDecl(LanguageModelToolErrorImpl, "initOwn")) @compileError("LanguageModelToolErrorImpl defines both init and initOwn");
        if (comptime @hasDecl(LanguageModelToolErrorImpl, "init")) return LanguageModelToolErrorImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(LanguageModelToolErrorImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try LanguageModelToolErrorImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(LanguageModelToolErrorImpl, "init")) return false;
        if (comptime @hasDecl(LanguageModelToolErrorImpl, "construction_args")) {
            inline for (LanguageModelToolErrorImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(LanguageModelToolErrorImpl, "deinit") and @hasDecl(LanguageModelToolErrorImpl, "deinitOwn")) @compileError("LanguageModelToolErrorImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(LanguageModelToolErrorImpl, "deinit")) return LanguageModelToolErrorImpl.deinit(instance);
        if (comptime @hasDecl(LanguageModelToolErrorImpl, "deinitOwn")) LanguageModelToolErrorImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "LanguageModelToolError")) {
            if (comptime @hasDecl(impls.LanguageModelToolError, "installHooks")) impls.LanguageModelToolError.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, init_data: LanguageModelToolErrorInit) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("LanguageModelToolErrorImpl declares no call_constructor: LanguageModelToolError's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(LanguageModelToolErrorImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try LanguageModelToolErrorImpl.call_constructor(instance, init_data);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try LanguageModelToolErrorImpl.call_constructor(ctx, init_data);
        }
    }

    pub fn get_callId(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_callId) @compileError("LanguageModelToolErrorImpl declares no get_callId: LanguageModelToolError.callId is not implemented");
        return try LanguageModelToolErrorImpl.get_callId(instance);
    }

    pub fn get_name(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_name) @compileError("LanguageModelToolErrorImpl declares no get_name: LanguageModelToolError.name is not implemented");
        return try LanguageModelToolErrorImpl.get_name(instance);
    }

    pub fn get_errorMessage(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_errorMessage) @compileError("LanguageModelToolErrorImpl declares no get_errorMessage: LanguageModelToolError.errorMessage is not implemented");
        return try LanguageModelToolErrorImpl.get_errorMessage(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_callId = false, // LanguageModelToolErrorImpl.get_callId is a NotImplemented stub
        .get_name = false, // LanguageModelToolErrorImpl.get_name is a NotImplemented stub
        .get_errorMessage = false, // LanguageModelToolErrorImpl.get_errorMessage is a NotImplemented stub
        .call_constructor = false, // LanguageModelToolErrorImpl.call_constructor is a NotImplemented stub
    };
};
