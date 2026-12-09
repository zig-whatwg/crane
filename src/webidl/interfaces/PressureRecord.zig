//! Generated from: compute-pressure.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const PressureRecordImpl = @import("impls").PressureRecord;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const PressureSource = @import("enums").PressureSource;
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const PressureState = @import("enums").PressureState;

pub const PressureRecord = struct {
    pub const Meta = struct {
        pub const name = "PressureRecord";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "DedicatedWorker", "SharedWorker", "Window" } } },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .DedicatedWorker = true,
            .SharedWorker = true,
            .Window = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("PressureRecord", implemented, .{
            .{ "source", "get_source", null },
            .{ "state", "get_state", null },
            .{ "time", "get_time", null },
        });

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
        pub const eager_properties = webidl.exposure.attributes("PressureRecord", implemented, .{
            .{ "source", "get_source", null },
            .{ "state", "get_state", null },
            .{ "time", "get_time", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("PressureRecord", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*PressureRecordImpl.InternalState = null,
        },
    );

    /// WebIDL 3.7.7.1.1, the default toJSON steps: the attributes they read, in order -
    /// identifier, the interface whose getter runs, its getter. The binding runs them.
    pub const default_to_json = webidl.exposure.rows(.{
        .{ @import("interfaces").PressureRecord.implemented.get_source, .{ "source", @import("interfaces").PressureRecord, "get_source" } },
        .{ @import("interfaces").PressureRecord.implemented.get_state, .{ "state", @import("interfaces").PressureRecord, "get_state" } },
        .{ @import("interfaces").PressureRecord.implemented.get_time, .{ "time", @import("interfaces").PressureRecord, "get_time" } },
    });

    const delegates = .{
        .get_source = if (implemented.get_source) &get_source else null,
        .get_state = if (implemented.get_state) &get_state else null,
        .get_time = if (implemented.get_time) &get_time else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("PressureRecord has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(PressureRecordImpl, "init") and @hasDecl(PressureRecordImpl, "initOwn")) @compileError("PressureRecordImpl defines both init and initOwn");
        if (comptime @hasDecl(PressureRecordImpl, "init")) return PressureRecordImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(PressureRecordImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try PressureRecordImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(PressureRecordImpl, "init")) return false;
        if (comptime @hasDecl(PressureRecordImpl, "construction_args")) {
            inline for (PressureRecordImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(PressureRecordImpl, "deinit") and @hasDecl(PressureRecordImpl, "deinitOwn")) @compileError("PressureRecordImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(PressureRecordImpl, "deinit")) return PressureRecordImpl.deinit(instance);
        if (comptime @hasDecl(PressureRecordImpl, "deinitOwn")) PressureRecordImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "PressureRecord")) {
            if (comptime @hasDecl(impls.PressureRecord, "installHooks")) impls.PressureRecord.installHooks();
        }
    }

    pub fn get_source(instance: *runtime.Instance) anyerror!PressureSource {
        if (comptime !implemented.get_source) @compileError("PressureRecordImpl declares no get_source: PressureRecord.source is not implemented");
        return try PressureRecordImpl.get_source(instance);
    }

    pub fn get_state(instance: *runtime.Instance) anyerror!PressureState {
        if (comptime !implemented.get_state) @compileError("PressureRecordImpl declares no get_state: PressureRecord.state is not implemented");
        return try PressureRecordImpl.get_state(instance);
    }

    pub fn get_time(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_time) @compileError("PressureRecordImpl declares no get_time: PressureRecord.time is not implemented");
        return try PressureRecordImpl.get_time(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_source = false, // PressureRecordImpl.get_source is a NotImplemented stub
        .get_state = false, // PressureRecordImpl.get_state is a NotImplemented stub
        .get_time = false, // PressureRecordImpl.get_time is a NotImplemented stub
        .call_toJSON = true,
    };
};
