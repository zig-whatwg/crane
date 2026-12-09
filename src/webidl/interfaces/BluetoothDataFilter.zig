//! Generated from: bluetooth-scanning.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const BluetoothDataFilterImpl = @import("impls").BluetoothDataFilter;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const BluetoothDataFilterInit = @import("dictionaries").BluetoothDataFilterInit;

pub const BluetoothDataFilter = struct {
    pub const Meta = struct {
        pub const name = "BluetoothDataFilter";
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
        pub const properties = webidl.exposure.attributes("BluetoothDataFilter", implemented, .{
            .{ "dataPrefix", "get_dataPrefix", null },
            .{ "mask", "get_mask", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("BluetoothDataFilter", implemented, .{
            .{ "dataPrefix", "get_dataPrefix", null },
            .{ "mask", "get_mask", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("BluetoothDataFilter", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*BluetoothDataFilterImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_dataPrefix = if (implemented.get_dataPrefix) &get_dataPrefix else null,
        .get_mask = if (implemented.get_mask) &get_mask else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("BluetoothDataFilter has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(BluetoothDataFilterImpl, "init") and @hasDecl(BluetoothDataFilterImpl, "initOwn")) @compileError("BluetoothDataFilterImpl defines both init and initOwn");
        if (comptime @hasDecl(BluetoothDataFilterImpl, "init")) return BluetoothDataFilterImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(BluetoothDataFilterImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try BluetoothDataFilterImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(BluetoothDataFilterImpl, "init")) return false;
        if (comptime @hasDecl(BluetoothDataFilterImpl, "construction_args")) {
            inline for (BluetoothDataFilterImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(BluetoothDataFilterImpl, "deinit") and @hasDecl(BluetoothDataFilterImpl, "deinitOwn")) @compileError("BluetoothDataFilterImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(BluetoothDataFilterImpl, "deinit")) return BluetoothDataFilterImpl.deinit(instance);
        if (comptime @hasDecl(BluetoothDataFilterImpl, "deinitOwn")) BluetoothDataFilterImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "BluetoothDataFilter")) {
            if (comptime @hasDecl(impls.BluetoothDataFilter, "installHooks")) impls.BluetoothDataFilter.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, init_data: webidl.Opt(BluetoothDataFilterInit)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("BluetoothDataFilterImpl declares no call_constructor: BluetoothDataFilter's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(BluetoothDataFilterImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try BluetoothDataFilterImpl.call_constructor(instance, init_data);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try BluetoothDataFilterImpl.call_constructor(ctx, init_data);
        }
    }

    pub fn get_dataPrefix(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_dataPrefix) @compileError("BluetoothDataFilterImpl declares no get_dataPrefix: BluetoothDataFilter.dataPrefix is not implemented");
        return try BluetoothDataFilterImpl.get_dataPrefix(instance);
    }

    pub fn get_mask(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_mask) @compileError("BluetoothDataFilterImpl declares no get_mask: BluetoothDataFilter.mask is not implemented");
        return try BluetoothDataFilterImpl.get_mask(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_dataPrefix = false, // BluetoothDataFilterImpl.get_dataPrefix is a NotImplemented stub
        .get_mask = false, // BluetoothDataFilterImpl.get_mask is a NotImplemented stub
        .call_constructor = @hasDecl(BluetoothDataFilterImpl, "call_constructor"),
    };
};
