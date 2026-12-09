//! Generated from: json-ld-api.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const RdfDatasetImpl = @import("impls").RdfDataset;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const RdfGraph = @import("interfaces").RdfGraph;
const USVString = @import("typedefs").USVString;

pub const RdfDataset = struct {
    pub const Meta = struct {
        pub const name = "RdfDataset";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "JsonLd" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .JsonLd = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("RdfDataset", implemented, .{
            .{ "defaultGraph", "get_defaultGraph", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "add", "call_add", 2 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "add",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("RdfDataset", implemented, .{
            .{ "defaultGraph", "get_defaultGraph", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("RdfDataset", implemented, .{});

        pub const has_constructor = implemented.call_constructor;

        /// Iterable declaration (for Symbol.iterator support)
        pub const iterable = .{
            .value_type = "RdfGraph",
            .key_type = "runtime.USVString",
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*RdfDatasetImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_defaultGraph = if (implemented.get_defaultGraph) &get_defaultGraph else null,

        .call_add = if (implemented.call_add) &call_add else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("RdfDataset has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(RdfDatasetImpl, "init") and @hasDecl(RdfDatasetImpl, "initOwn")) @compileError("RdfDatasetImpl defines both init and initOwn");
        if (comptime @hasDecl(RdfDatasetImpl, "init")) return RdfDatasetImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(RdfDatasetImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try RdfDatasetImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(RdfDatasetImpl, "init")) return false;
        if (comptime @hasDecl(RdfDatasetImpl, "construction_args")) {
            inline for (RdfDatasetImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(RdfDatasetImpl, "deinit") and @hasDecl(RdfDatasetImpl, "deinitOwn")) @compileError("RdfDatasetImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(RdfDatasetImpl, "deinit")) return RdfDatasetImpl.deinit(instance);
        if (comptime @hasDecl(RdfDatasetImpl, "deinitOwn")) RdfDatasetImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "RdfDataset")) {
            if (comptime @hasDecl(impls.RdfDataset, "installHooks")) impls.RdfDataset.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("RdfDatasetImpl declares no call_constructor: RdfDataset's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(RdfDatasetImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try RdfDatasetImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try RdfDatasetImpl.call_constructor(ctx);
        }
    }

    pub fn get_defaultGraph(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_defaultGraph) @compileError("RdfDatasetImpl declares no get_defaultGraph: RdfDataset.defaultGraph is not implemented");
        return try RdfDatasetImpl.get_defaultGraph(instance);
    }

    pub fn call_add(instance: *runtime.Instance, graphName: runtime.USVString, graph: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_add) @compileError("RdfDatasetImpl declares no call_add: RdfDataset.add is not implemented");

        return try RdfDatasetImpl.call_add(instance, graphName, graph);
    }

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_add", 1, "RdfGraph" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_defaultGraph = false, // RdfDatasetImpl.get_defaultGraph is a NotImplemented stub
        .call_add = false, // RdfDatasetImpl.call_add is a NotImplemented stub
        .call_constructor = @hasDecl(RdfDatasetImpl, "call_constructor"),
    };

    /// Get entries for pair iterable support (used by V8 for iteration)
    /// Returns slice of entries with .name and .value fields
    pub fn getEntriesForIterable(instance: *runtime.Instance) ?[]const RdfDatasetImpl.IterableEntry {
        return RdfDatasetImpl.getEntriesInternal(instance);
    }

    /// The impl's snapshot of the value pairs to iterate over, taken once
    /// when iteration starts (`iterableSnapshot`), or null when the
    /// impl's live list (`getEntriesInternal`) is read at each step.
    pub const iterable_snapshot = if (@hasDecl(RdfDatasetImpl, "iterableSnapshot")) RdfDatasetImpl.iterableSnapshot else null;
};
