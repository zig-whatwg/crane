//! Generated from: soft-navigations.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const InteractionContentfulPaintImpl = @import("impls").InteractionContentfulPaint;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const PerformanceEntry = @import("interfaces").PerformanceEntry;
const PaintTimingMixin = @import("mixins").PaintTimingMixin;
const LargestContentfulPaint = @import("interfaces").LargestContentfulPaint;
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const DOMString = @import("typedefs").DOMString;

pub const InteractionContentfulPaint = struct {
    pub const Meta = struct {
        pub const name = "InteractionContentfulPaint";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = PerformanceEntry.State;
        pub const ParentInterface = PerformanceEntry;
        pub const MixinTypes = &.{
            PaintTimingMixin,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("InteractionContentfulPaint", implemented, .{
            .{ "largestContentfulPaint", "get_largestContentfulPaint", null },
            .{ "interactionId", "get_interactionId", null },
            .{ "paintTime", "get_paintTime", null },
            .{ "presentationTime", "get_presentationTime", null },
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
        pub const eager_properties = webidl.exposure.attributes("InteractionContentfulPaint", implemented, .{
            .{ "largestContentfulPaint", "get_largestContentfulPaint", null },
            .{ "interactionId", "get_interactionId", null },
            .{ "paintTime", "get_paintTime", null },
            .{ "presentationTime", "get_presentationTime", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("InteractionContentfulPaint", implemented, .{});

        pub const has_constructor = false;
        /// Member-level [Exposed] overrides; unlisted members inherit the interface.
        pub const exposed_members = .{
            .{ "paintTime", .{"Window"} },
            .{ "presentationTime", .{"Window"} },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*InteractionContentfulPaintImpl.InternalState = null,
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
        .{ @import("interfaces").InteractionContentfulPaint.implemented.get_largestContentfulPaint, .{ "largestContentfulPaint", @import("interfaces").InteractionContentfulPaint, "get_largestContentfulPaint" } },
        .{ @import("interfaces").InteractionContentfulPaint.implemented.get_interactionId, .{ "interactionId", @import("interfaces").InteractionContentfulPaint, "get_interactionId" } },
        .{ @import("interfaces").InteractionContentfulPaint.implemented.get_paintTime, .{ "paintTime", @import("interfaces").InteractionContentfulPaint, "get_paintTime" } },
        .{ @import("interfaces").InteractionContentfulPaint.implemented.get_presentationTime, .{ "presentationTime", @import("interfaces").InteractionContentfulPaint, "get_presentationTime" } },
    });

    const delegates = .{
        .get_interactionId = if (implemented.get_interactionId) &get_interactionId else null,
        .get_largestContentfulPaint = if (implemented.get_largestContentfulPaint) &get_largestContentfulPaint else null,
        .get_paintTime = if (implemented.get_paintTime) &get_paintTime else null,
        .get_presentationTime = if (implemented.get_presentationTime) &get_presentationTime else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("InteractionContentfulPaint has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(InteractionContentfulPaintImpl, "init") and @hasDecl(InteractionContentfulPaintImpl, "initOwn")) @compileError("InteractionContentfulPaintImpl defines both init and initOwn");
        if (comptime @hasDecl(InteractionContentfulPaintImpl, "init")) return InteractionContentfulPaintImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(InteractionContentfulPaintImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try InteractionContentfulPaintImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(InteractionContentfulPaintImpl, "init")) return false;
        if (comptime @hasDecl(InteractionContentfulPaintImpl, "construction_args")) {
            inline for (InteractionContentfulPaintImpl.construction_args) |arg| {
                if (comptime std.mem.eql(u8, arg, name)) return true;
            }
        }
        return Meta.ParentInterface.takesConstructionArg(name);
    }

    /// The vtable's destructor: the destruction chain.
    pub fn deinit(instance: *runtime.Instance) void {
        deinitChain(instance);
    }

    /// The destruction chain: the impl's own part (`deinitOwn`), then the
    /// parent interface's - construction in reverse. An impl that still
    /// defines `deinit` chains by hand.
    pub inline fn deinitChain(instance: *runtime.Instance) void {
        if (comptime @hasDecl(InteractionContentfulPaintImpl, "deinit") and @hasDecl(InteractionContentfulPaintImpl, "deinitOwn")) @compileError("InteractionContentfulPaintImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(InteractionContentfulPaintImpl, "deinit")) return InteractionContentfulPaintImpl.deinit(instance);
        if (comptime @hasDecl(InteractionContentfulPaintImpl, "deinitOwn")) InteractionContentfulPaintImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "InteractionContentfulPaint")) {
            if (comptime @hasDecl(impls.InteractionContentfulPaint, "installHooks")) impls.InteractionContentfulPaint.installHooks();
        }
    }

    pub fn get_largestContentfulPaint(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_largestContentfulPaint) @compileError("InteractionContentfulPaintImpl declares no get_largestContentfulPaint: InteractionContentfulPaint.largestContentfulPaint is not implemented");
        return try InteractionContentfulPaintImpl.get_largestContentfulPaint(instance);
    }

    pub fn get_interactionId(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_interactionId) @compileError("InteractionContentfulPaintImpl declares no get_interactionId: InteractionContentfulPaint.interactionId is not implemented");
        return try InteractionContentfulPaintImpl.get_interactionId(instance);
    }

    /// Extended attributes: [Exposed=Window]
    pub const get_paintTime = mixins.PaintTimingMixin.get_paintTime;

    /// Extended attributes: [Exposed=Window]
    pub const get_presentationTime = mixins.PaintTimingMixin.get_presentationTime;

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_largestContentfulPaint = false, // InteractionContentfulPaintImpl.get_largestContentfulPaint is a NotImplemented stub
        .get_interactionId = false, // InteractionContentfulPaintImpl.get_interactionId is a NotImplemented stub
        .get_paintTime = mixins.PaintTimingMixin.implemented.get_paintTime,
        .get_presentationTime = mixins.PaintTimingMixin.implemented.get_presentationTime,
        .call_toJSON = true,
    };
};
