//! Generated from: css-highlight-api.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const HighlightRegistryImpl = @import("impls").HighlightRegistry;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const HighlightsFromPointOptions = @import("dictionaries").HighlightsFromPointOptions;
const HighlightHitResult = @import("dictionaries").HighlightHitResult;

pub const HighlightRegistry = struct {
    pub const Meta = struct {
        pub const name = "HighlightRegistry";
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
        pub const properties = webidl.exposure.attributes("HighlightRegistry", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "highlightsFromPoint", "call_highlightsFromPoint", 2 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "highlightsFromPoint",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("HighlightRegistry", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("HighlightRegistry", implemented, .{});

        pub const has_constructor = false;

        /// Maplike declaration (WebIDL 2.5.11): the binding defines its members
        /// (3.7.11) over the impl's map entries (`maplikeEntries`).
        pub const maplike = .{ .key_type = "DOMString", .value_type = "Highlight", .readonly = false };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*HighlightRegistryImpl.InternalState = null,
        },
    );

    const delegates = .{
        .call_highlightsFromPoint = if (implemented.call_highlightsFromPoint) &call_highlightsFromPoint else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("HighlightRegistry has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(HighlightRegistryImpl, "init") and @hasDecl(HighlightRegistryImpl, "initOwn")) @compileError("HighlightRegistryImpl defines both init and initOwn");
        if (comptime @hasDecl(HighlightRegistryImpl, "init")) return HighlightRegistryImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(HighlightRegistryImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try HighlightRegistryImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(HighlightRegistryImpl, "init")) return false;
        if (comptime @hasDecl(HighlightRegistryImpl, "construction_args")) {
            inline for (HighlightRegistryImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(HighlightRegistryImpl, "deinit") and @hasDecl(HighlightRegistryImpl, "deinitOwn")) @compileError("HighlightRegistryImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(HighlightRegistryImpl, "deinit")) return HighlightRegistryImpl.deinit(instance);
        if (comptime @hasDecl(HighlightRegistryImpl, "deinitOwn")) HighlightRegistryImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "HighlightRegistry")) {
            if (comptime @hasDecl(impls.HighlightRegistry, "installHooks")) impls.HighlightRegistry.installHooks();
        }
    }

    pub fn call_highlightsFromPoint(instance: *runtime.Instance, x: f32, y: f32, options: webidl.Opt(HighlightsFromPointOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_highlightsFromPoint) @compileError("HighlightRegistryImpl declares no call_highlightsFromPoint: HighlightRegistry.highlightsFromPoint is not implemented");

        return try HighlightRegistryImpl.call_highlightsFromPoint(instance, x, y, options);
    }

    /// WebIDL `double` and `float` (not `unrestricted`): the values NaN and
    /// the infinities throw a TypeError for (bit i = argument i; an attribute
    /// setter's value is bit 0).
    pub const restricted_floats = .{
        .{ "call_highlightsFromPoint", 0b11 },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_highlightsFromPoint = @hasDecl(HighlightRegistryImpl, "call_highlightsFromPoint"),
    };

    /// The map entries of this maplike object (WebIDL 2.5.11), for the
    /// binding's maplike members.
    pub fn maplikeEntries(instance: *runtime.Instance) ?*webidl.maplike.PlatformObjects {
        return HighlightRegistryImpl.maplikeEntries(instance);
    }
};
