//! Generated from: mediaqueries-5.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const PreferenceManagerImpl = @import("impls").PreferenceManager;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const PreferenceObject = @import("interfaces").PreferenceObject;

pub const PreferenceManager = struct {
    pub const Meta = struct {
        pub const name = "PreferenceManager";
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
        pub const properties = webidl.exposure.attributes("PreferenceManager", implemented, .{
            .{ "colorScheme", "get_colorScheme", null },
            .{ "contrast", "get_contrast", null },
            .{ "reducedMotion", "get_reducedMotion", null },
            .{ "reducedTransparency", "get_reducedTransparency", null },
            .{ "reducedData", "get_reducedData", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("PreferenceManager", implemented, .{
            .{ "colorScheme", "get_colorScheme", null },
            .{ "contrast", "get_contrast", null },
            .{ "reducedMotion", "get_reducedMotion", null },
            .{ "reducedTransparency", "get_reducedTransparency", null },
            .{ "reducedData", "get_reducedData", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("PreferenceManager", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*PreferenceManagerImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_colorScheme = if (implemented.get_colorScheme) &get_colorScheme else null,
        .get_contrast = if (implemented.get_contrast) &get_contrast else null,
        .get_reducedData = if (implemented.get_reducedData) &get_reducedData else null,
        .get_reducedMotion = if (implemented.get_reducedMotion) &get_reducedMotion else null,
        .get_reducedTransparency = if (implemented.get_reducedTransparency) &get_reducedTransparency else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("PreferenceManager has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(PreferenceManagerImpl, "init") and @hasDecl(PreferenceManagerImpl, "initOwn")) @compileError("PreferenceManagerImpl defines both init and initOwn");
        if (comptime @hasDecl(PreferenceManagerImpl, "init")) return PreferenceManagerImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(PreferenceManagerImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try PreferenceManagerImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(PreferenceManagerImpl, "init")) return false;
        if (comptime @hasDecl(PreferenceManagerImpl, "construction_args")) {
            inline for (PreferenceManagerImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(PreferenceManagerImpl, "deinit") and @hasDecl(PreferenceManagerImpl, "deinitOwn")) @compileError("PreferenceManagerImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(PreferenceManagerImpl, "deinit")) return PreferenceManagerImpl.deinit(instance);
        if (comptime @hasDecl(PreferenceManagerImpl, "deinitOwn")) PreferenceManagerImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "PreferenceManager")) {
            if (comptime @hasDecl(impls.PreferenceManager, "installHooks")) impls.PreferenceManager.installHooks();
        }
    }

    pub fn get_colorScheme(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_colorScheme) @compileError("PreferenceManagerImpl declares no get_colorScheme: PreferenceManager.colorScheme is not implemented");
        return try PreferenceManagerImpl.get_colorScheme(instance);
    }

    pub fn get_contrast(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_contrast) @compileError("PreferenceManagerImpl declares no get_contrast: PreferenceManager.contrast is not implemented");
        return try PreferenceManagerImpl.get_contrast(instance);
    }

    pub fn get_reducedMotion(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_reducedMotion) @compileError("PreferenceManagerImpl declares no get_reducedMotion: PreferenceManager.reducedMotion is not implemented");
        return try PreferenceManagerImpl.get_reducedMotion(instance);
    }

    pub fn get_reducedTransparency(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_reducedTransparency) @compileError("PreferenceManagerImpl declares no get_reducedTransparency: PreferenceManager.reducedTransparency is not implemented");
        return try PreferenceManagerImpl.get_reducedTransparency(instance);
    }

    pub fn get_reducedData(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_reducedData) @compileError("PreferenceManagerImpl declares no get_reducedData: PreferenceManager.reducedData is not implemented");
        return try PreferenceManagerImpl.get_reducedData(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_colorScheme = false, // PreferenceManagerImpl.get_colorScheme is a NotImplemented stub
        .get_contrast = false, // PreferenceManagerImpl.get_contrast is a NotImplemented stub
        .get_reducedMotion = false, // PreferenceManagerImpl.get_reducedMotion is a NotImplemented stub
        .get_reducedTransparency = false, // PreferenceManagerImpl.get_reducedTransparency is a NotImplemented stub
        .get_reducedData = false, // PreferenceManagerImpl.get_reducedData is a NotImplemented stub
    };
};
