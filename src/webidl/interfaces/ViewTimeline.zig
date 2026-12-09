//! Generated from: scroll-animations.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const ViewTimelineImpl = @import("impls").ViewTimeline;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const ScrollTimeline = @import("interfaces").ScrollTimeline;
const CSSNumericValue = @import("interfaces").CSSNumericValue;
const ViewTimelineOptions = @import("dictionaries").ViewTimelineOptions;
const Element = @import("interfaces").Element;
const AnimationEffect = @import("interfaces").AnimationEffect;
const CSSNumberish = @import("typedefs").CSSNumberish;
const Animation = @import("interfaces").Animation;
const ScrollAxis = @import("enums").ScrollAxis;
const ScrollTimelineOptions = @import("dictionaries").ScrollTimelineOptions;

pub const ViewTimeline = struct {
    pub const Meta = struct {
        pub const name = "ViewTimeline";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = ScrollTimeline.State;
        pub const ParentInterface = ScrollTimeline;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("ViewTimeline", implemented, .{
            .{ "subject", "get_subject", null },
            .{ "startOffset", "get_startOffset", null },
            .{ "endOffset", "get_endOffset", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "play",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("ViewTimeline", implemented, .{
            .{ "subject", "get_subject", null },
            .{ "startOffset", "get_startOffset", null },
            .{ "endOffset", "get_endOffset", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("ViewTimeline", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*ViewTimelineImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_endOffset = if (implemented.get_endOffset) &get_endOffset else null,
        .get_startOffset = if (implemented.get_startOffset) &get_startOffset else null,
        .get_subject = if (implemented.get_subject) &get_subject else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("ViewTimeline has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(ViewTimelineImpl, "init") and @hasDecl(ViewTimelineImpl, "initOwn")) @compileError("ViewTimelineImpl defines both init and initOwn");
        if (comptime @hasDecl(ViewTimelineImpl, "init")) return ViewTimelineImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(ViewTimelineImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try ViewTimelineImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(ViewTimelineImpl, "init")) return false;
        if (comptime @hasDecl(ViewTimelineImpl, "construction_args")) {
            inline for (ViewTimelineImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(ViewTimelineImpl, "deinit") and @hasDecl(ViewTimelineImpl, "deinitOwn")) @compileError("ViewTimelineImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(ViewTimelineImpl, "deinit")) return ViewTimelineImpl.deinit(instance);
        if (comptime @hasDecl(ViewTimelineImpl, "deinitOwn")) ViewTimelineImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "ViewTimeline")) {
            if (comptime @hasDecl(impls.ViewTimeline, "installHooks")) impls.ViewTimeline.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, options: ViewTimelineOptions) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("ViewTimelineImpl declares no call_constructor: ViewTimeline's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(ViewTimelineImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try ViewTimelineImpl.call_constructor(instance, options);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try ViewTimelineImpl.call_constructor(ctx, options);
        }
    }

    pub fn get_subject(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_subject) @compileError("ViewTimelineImpl declares no get_subject: ViewTimeline.subject is not implemented");
        return try ViewTimelineImpl.get_subject(instance);
    }

    pub fn get_startOffset(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_startOffset) @compileError("ViewTimelineImpl declares no get_startOffset: ViewTimeline.startOffset is not implemented");
        return try ViewTimelineImpl.get_startOffset(instance);
    }

    pub fn get_endOffset(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_endOffset) @compileError("ViewTimelineImpl declares no get_endOffset: ViewTimeline.endOffset is not implemented");
        return try ViewTimelineImpl.get_endOffset(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_subject = false, // ViewTimelineImpl.get_subject is a NotImplemented stub
        .get_startOffset = false, // ViewTimelineImpl.get_startOffset is a NotImplemented stub
        .get_endOffset = false, // ViewTimelineImpl.get_endOffset is a NotImplemented stub
        .call_constructor = @hasDecl(ViewTimelineImpl, "call_constructor"),
    };
};
