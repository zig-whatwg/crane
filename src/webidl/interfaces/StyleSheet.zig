//! Generated from: cssom.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const StyleSheetImpl = @import("impls").StyleSheet;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const CSSStyleSheet = @import("interfaces").CSSStyleSheet;
const CSSOMString = @import("typedefs").CSSOMString;
const ElementOrProcessingInstruction = @import("typedefs").ElementOrProcessingInstruction;
const USVString = @import("typedefs").USVString;
const DOMString = @import("typedefs").DOMString;
const MediaList = @import("interfaces").MediaList;

pub const StyleSheet = struct {
    pub const Meta = struct {
        pub const name = "StyleSheet";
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
        pub const properties = webidl.exposure.attributes("StyleSheet", implemented, .{
            .{ "type", "get_type", null },
            .{ "href", "get_href", null },
            .{ "ownerNode", "get_ownerNode", null },
            .{ "parentStyleSheet", "get_parentStyleSheet", null },
            .{ "title", "get_title", null },
            .{ "media", "get_media", "set_media" },
            .{ "disabled", "get_disabled", "set_disabled" },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "media",
        };

        /// [PutForwards] attributes: setting the attribute forwards to a property on the value
        /// Format: { "attrName", "forwardedProperty" }
        pub const put_forwards_attributes = webidl.exposure.rows(.{
            .{ implemented.get_media, .{ "media", "mediaText" } },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("StyleSheet", implemented, .{
            .{ "type", "get_type", null },
            .{ "href", "get_href", null },
            .{ "ownerNode", "get_ownerNode", null },
            .{ "parentStyleSheet", "get_parentStyleSheet", null },
            .{ "title", "get_title", null },
            .{ "media", "get_media", "set_media" },
            .{ "disabled", "get_disabled", "set_disabled" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("StyleSheet", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_media: ?*runtime.Instance = null,
            _internal: ?*StyleSheetImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_disabled = if (implemented.get_disabled) &get_disabled else null,
        .get_href = if (implemented.get_href) &get_href else null,
        .get_media = if (implemented.get_media) &get_media else null,
        .get_ownerNode = if (implemented.get_ownerNode) &get_ownerNode else null,
        .get_parentStyleSheet = if (implemented.get_parentStyleSheet) &get_parentStyleSheet else null,
        .get_title = if (implemented.get_title) &get_title else null,
        .get_type = if (implemented.get_type) &get_type else null,

        .set_disabled = if (implemented.set_disabled) &set_disabled else null,
        .set_media = if (implemented.set_media) &set_media else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("StyleSheet has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(StyleSheetImpl, "init") and @hasDecl(StyleSheetImpl, "initOwn")) @compileError("StyleSheetImpl defines both init and initOwn");
        if (comptime @hasDecl(StyleSheetImpl, "init")) return StyleSheetImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(StyleSheetImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try StyleSheetImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(StyleSheetImpl, "init")) return false;
        if (comptime @hasDecl(StyleSheetImpl, "construction_args")) {
            inline for (StyleSheetImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(StyleSheetImpl, "deinit") and @hasDecl(StyleSheetImpl, "deinitOwn")) @compileError("StyleSheetImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(StyleSheetImpl, "deinit")) return StyleSheetImpl.deinit(instance);
        if (comptime @hasDecl(StyleSheetImpl, "deinitOwn")) StyleSheetImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "StyleSheet")) {
            if (comptime @hasDecl(impls.StyleSheet, "installHooks")) impls.StyleSheet.installHooks();
        }
    }

    pub fn get_type(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_type) @compileError("StyleSheetImpl declares no get_type: StyleSheet.type is not implemented");
        return try StyleSheetImpl.get_type(instance);
    }

    pub fn get_href(instance: *runtime.Instance) anyerror!?runtime.USVString {
        if (comptime !implemented.get_href) @compileError("StyleSheetImpl declares no get_href: StyleSheet.href is not implemented");
        return try StyleSheetImpl.get_href(instance);
    }

    pub fn get_ownerNode(instance: *runtime.Instance) anyerror!?ElementOrProcessingInstruction {
        if (comptime !implemented.get_ownerNode) @compileError("StyleSheetImpl declares no get_ownerNode: StyleSheet.ownerNode is not implemented");
        return try StyleSheetImpl.get_ownerNode(instance);
    }

    pub fn get_parentStyleSheet(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_parentStyleSheet) @compileError("StyleSheetImpl declares no get_parentStyleSheet: StyleSheet.parentStyleSheet is not implemented");
        return try StyleSheetImpl.get_parentStyleSheet(instance);
    }

    pub fn get_title(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_title) @compileError("StyleSheetImpl declares no get_title: StyleSheet.title is not implemented");
        return try StyleSheetImpl.get_title(instance);
    }

    /// Extended attributes: [SameObject], [PutForwards=mediaText]
    pub fn get_media(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_media) @compileError("StyleSheetImpl declares no get_media: StyleSheet.media is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_media) |cached| {
            return cached;
        }
        const value = try StyleSheetImpl.get_media(instance);
        try @import("dom").same_object_cache.made(instance, value, "media", .per_miss);
        state.own.cached_media = value;
        return value;
    }

    /// Extended attributes: [SameObject], [PutForwards=mediaText]
    pub fn set_media(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [PutForwards] - Get target object and set the forwarded property
        // Per WebIDL spec: setting 'media' forwards to 'mediaText' on the attribute's value
        const target = try get_media(instance);

        // Use JavaScript [[Set]] semantics to set the forwarded property
        // This respects prototype chain and user-defined setters
        try runtime.setPropertyOnInstance(target, "mediaText", value);
    }

    pub fn get_disabled(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_disabled) @compileError("StyleSheetImpl declares no get_disabled: StyleSheet.disabled is not implemented");
        return try StyleSheetImpl.get_disabled(instance);
    }

    pub fn set_disabled(instance: *runtime.Instance, value: bool) anyerror!void {
        if (comptime !implemented.set_disabled) @compileError("StyleSheetImpl declares no set_disabled: StyleSheet.disabled is not implemented");
        try StyleSheetImpl.set_disabled(instance, value);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_type = @hasDecl(StyleSheetImpl, "get_type"),
        .get_href = @hasDecl(StyleSheetImpl, "get_href"),
        .get_ownerNode = @hasDecl(StyleSheetImpl, "get_ownerNode"),
        .get_parentStyleSheet = @hasDecl(StyleSheetImpl, "get_parentStyleSheet"),
        .get_title = @hasDecl(StyleSheetImpl, "get_title"),
        .get_media = @hasDecl(StyleSheetImpl, "get_media"),
        .set_media = @hasDecl(StyleSheetImpl, "get_media"),
        .get_disabled = @hasDecl(StyleSheetImpl, "get_disabled"),
        .set_disabled = @hasDecl(StyleSheetImpl, "set_disabled"),
    };
};
