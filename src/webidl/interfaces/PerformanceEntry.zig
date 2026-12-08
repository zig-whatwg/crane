//! Generated from: performance-timeline.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const PerformanceEntryImpl = @import("impls").PerformanceEntry;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const DOMString = @import("typedefs").DOMString;

pub const PerformanceEntry = struct {
    pub const Meta = struct {
        pub const name = "PerformanceEntry";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("PerformanceEntry", implemented, .{
            .{ "id", "get_id", null },
            .{ "name", "get_name", null },
            .{ "entryType", "get_entryType", null },
            .{ "startTime", "get_startTime", null },
            .{ "duration", "get_duration", null },
            .{ "navigationId", "get_navigationId", null },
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
        pub const eager_properties = webidl.exposure.attributes("PerformanceEntry", implemented, .{
            .{ "id", "get_id", null },
            .{ "name", "get_name", null },
            .{ "entryType", "get_entryType", null },
            .{ "startTime", "get_startTime", null },
            .{ "duration", "get_duration", null },
            .{ "navigationId", "get_navigationId", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("PerformanceEntry", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*PerformanceEntryImpl.InternalState = null,
        },
    );

    /// WebIDL 3.7.7.1.1, the default toJSON steps: the attributes they read, in order -
    /// identifier, the interface whose getter runs, its getter. The binding runs them.
    pub const default_to_json = webidl.exposure.rows(.{
        .{ @import("interfaces").PerformanceEntry.implemented.get_id, .{ "id", @import("interfaces").PerformanceEntry, "get_id" } },
        .{ @import("interfaces").PerformanceEntry.implemented.get_name, .{ "name", @import("interfaces").PerformanceEntry, "get_name" } },
        .{ @import("interfaces").PerformanceEntry.implemented.get_entryType, .{ "entryType", @import("interfaces").PerformanceEntry, "get_entryType" } },
        .{ @import("interfaces").PerformanceEntry.implemented.get_startTime, .{ "startTime", @import("interfaces").PerformanceEntry, "get_startTime" } },
        .{ @import("interfaces").PerformanceEntry.implemented.get_duration, .{ "duration", @import("interfaces").PerformanceEntry, "get_duration" } },
        .{ @import("interfaces").PerformanceEntry.implemented.get_navigationId, .{ "navigationId", @import("interfaces").PerformanceEntry, "get_navigationId" } },
    });

    const delegates = .{
        .get_duration = if (implemented.get_duration) &get_duration else null,
        .get_entryType = if (implemented.get_entryType) &get_entryType else null,
        .get_id = if (implemented.get_id) &get_id else null,
        .get_name = if (implemented.get_name) &get_name else null,
        .get_navigationId = if (implemented.get_navigationId) &get_navigationId else null,
        .get_startTime = if (implemented.get_startTime) &get_startTime else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("PerformanceEntry has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(PerformanceEntryImpl, "init") and @hasDecl(PerformanceEntryImpl, "initOwn")) @compileError("PerformanceEntryImpl defines both init and initOwn");
        if (comptime @hasDecl(PerformanceEntryImpl, "init")) return PerformanceEntryImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(PerformanceEntryImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try PerformanceEntryImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(PerformanceEntryImpl, "init")) return false;
        if (comptime @hasDecl(PerformanceEntryImpl, "construction_args")) {
            inline for (PerformanceEntryImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(PerformanceEntryImpl, "deinit") and @hasDecl(PerformanceEntryImpl, "deinitOwn")) @compileError("PerformanceEntryImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(PerformanceEntryImpl, "deinit")) return PerformanceEntryImpl.deinit(instance);
        if (comptime @hasDecl(PerformanceEntryImpl, "deinitOwn")) PerformanceEntryImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "PerformanceEntry")) {
            if (comptime @hasDecl(impls.PerformanceEntry, "installHooks")) impls.PerformanceEntry.installHooks();
        }
    }

    pub fn get_id(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_id) @compileError("PerformanceEntryImpl declares no get_id: PerformanceEntry.id is not implemented");
        return try PerformanceEntryImpl.get_id(instance);
    }

    pub fn get_name(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_name) @compileError("PerformanceEntryImpl declares no get_name: PerformanceEntry.name is not implemented");
        return try PerformanceEntryImpl.get_name(instance);
    }

    pub fn get_entryType(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_entryType) @compileError("PerformanceEntryImpl declares no get_entryType: PerformanceEntry.entryType is not implemented");
        return try PerformanceEntryImpl.get_entryType(instance);
    }

    pub fn get_startTime(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_startTime) @compileError("PerformanceEntryImpl declares no get_startTime: PerformanceEntry.startTime is not implemented");
        return try PerformanceEntryImpl.get_startTime(instance);
    }

    pub fn get_duration(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_duration) @compileError("PerformanceEntryImpl declares no get_duration: PerformanceEntry.duration is not implemented");
        return try PerformanceEntryImpl.get_duration(instance);
    }

    pub fn get_navigationId(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_navigationId) @compileError("PerformanceEntryImpl declares no get_navigationId: PerformanceEntry.navigationId is not implemented");
        return try PerformanceEntryImpl.get_navigationId(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_id = @hasDecl(PerformanceEntryImpl, "get_id"),
        .get_name = @hasDecl(PerformanceEntryImpl, "get_name"),
        .get_entryType = @hasDecl(PerformanceEntryImpl, "get_entryType"),
        .get_startTime = @hasDecl(PerformanceEntryImpl, "get_startTime"),
        .get_duration = @hasDecl(PerformanceEntryImpl, "get_duration"),
        .get_navigationId = @hasDecl(PerformanceEntryImpl, "get_navigationId"),
        .call_toJSON = true,
    };
};
