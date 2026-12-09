//! Generated from: dom.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const DocumentOrShadowRootImpl = @import("impls").DocumentOrShadowRoot;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Element = @import("interfaces").Element;
const StyleSheetList = @import("interfaces").StyleSheetList;
const CustomElementRegistry = @import("interfaces").CustomElementRegistry;
const CSSStyleSheet = @import("interfaces").CSSStyleSheet;
const Animation = @import("interfaces").Animation;

pub const DocumentOrShadowRoot = struct {
    pub const Meta = struct {
        pub const name = "DocumentOrShadowRoot";
        pub const is_mixin = true;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("DocumentOrShadowRoot", implemented, .{
            .{ "customElementRegistry", "get_customElementRegistry", null },
            .{ "styleSheets", "get_styleSheets", null },
            .{ "adoptedStyleSheets", "get_adoptedStyleSheets", "set_adoptedStyleSheets" },
            .{ "fullscreenElement", "get_fullscreenElement", "set_fullscreenElement" },
            .{ "activeElement", "get_activeElement", null },
            .{ "pictureInPictureElement", "get_pictureInPictureElement", null },
            .{ "pointerLockElement", "get_pointerLockElement", null },
        });

        /// [LegacyLenientSetter] attributes: readonly with no-op setters
        /// Setters silently do nothing (don't throw, don't modify)
        pub const lenient_setter_attributes = .{
            "fullscreenElement",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getAnimations", "call_getAnimations", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getAnimations",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("DocumentOrShadowRoot", implemented, .{
            .{ "customElementRegistry", "get_customElementRegistry", null },
            .{ "styleSheets", "get_styleSheets", null },
            .{ "adoptedStyleSheets", "get_adoptedStyleSheets", "set_adoptedStyleSheets" },
            .{ "fullscreenElement", "get_fullscreenElement", "set_fullscreenElement" },
            .{ "activeElement", "get_activeElement", null },
            .{ "pictureInPictureElement", "get_pictureInPictureElement", null },
            .{ "pointerLockElement", "get_pointerLockElement", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("DocumentOrShadowRoot", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_styleSheets: ?*runtime.Instance = null,
            _internal: ?*DocumentOrShadowRootImpl.InternalState = null,
        },
    );

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "DocumentOrShadowRoot")) {
            if (comptime @hasDecl(impls.DocumentOrShadowRoot, "installHooks")) impls.DocumentOrShadowRoot.installHooks();
        }
    }

    pub fn get_customElementRegistry(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_customElementRegistry) @compileError("DocumentOrShadowRootImpl declares no get_customElementRegistry: DocumentOrShadowRoot.customElementRegistry is not implemented");
        return try DocumentOrShadowRootImpl.get_customElementRegistry(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_styleSheets(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_styleSheets) @compileError("DocumentOrShadowRootImpl declares no get_styleSheets: DocumentOrShadowRoot.styleSheets is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_styleSheets) |cached| {
            return cached;
        }
        const value = try DocumentOrShadowRootImpl.get_styleSheets(instance);
        try @import("dom").same_object_cache.made(instance, value, "styleSheets", .impl_keeps);
        state.own.cached_styleSheets = value;
        return value;
    }

    pub fn get_adoptedStyleSheets(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_adoptedStyleSheets) @compileError("DocumentOrShadowRootImpl declares no get_adoptedStyleSheets: DocumentOrShadowRoot.adoptedStyleSheets is not implemented");
        return try DocumentOrShadowRootImpl.get_adoptedStyleSheets(instance);
    }

    pub fn set_adoptedStyleSheets(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        if (comptime !implemented.set_adoptedStyleSheets) @compileError("DocumentOrShadowRootImpl declares no set_adoptedStyleSheets: DocumentOrShadowRoot.adoptedStyleSheets is not implemented");
        try DocumentOrShadowRootImpl.set_adoptedStyleSheets(instance, value);
    }

    /// Extended attributes: [LegacyLenientSetter]
    pub fn get_fullscreenElement(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_fullscreenElement) @compileError("DocumentOrShadowRootImpl declares no get_fullscreenElement: DocumentOrShadowRoot.fullscreenElement is not implemented");
        return try DocumentOrShadowRootImpl.get_fullscreenElement(instance);
    }

    /// Extended attributes: [LegacyLenientSetter]
    pub fn set_fullscreenElement(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [LegacyLenientSetter] - Silently do nothing (no-op setter)
        // Per WebIDL §4.3.10: The setter steps are to return.
        _ = instance;
        _ = value;
    }

    pub fn get_activeElement(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_activeElement) @compileError("DocumentOrShadowRootImpl declares no get_activeElement: DocumentOrShadowRoot.activeElement is not implemented");
        return try DocumentOrShadowRootImpl.get_activeElement(instance);
    }

    pub fn get_pictureInPictureElement(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_pictureInPictureElement) @compileError("DocumentOrShadowRootImpl declares no get_pictureInPictureElement: DocumentOrShadowRoot.pictureInPictureElement is not implemented");
        return try DocumentOrShadowRootImpl.get_pictureInPictureElement(instance);
    }

    pub fn get_pointerLockElement(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_pointerLockElement) @compileError("DocumentOrShadowRootImpl declares no get_pointerLockElement: DocumentOrShadowRoot.pointerLockElement is not implemented");
        return try DocumentOrShadowRootImpl.get_pointerLockElement(instance);
    }

    pub fn call_getAnimations(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getAnimations) @compileError("DocumentOrShadowRootImpl declares no call_getAnimations: DocumentOrShadowRoot.getAnimations is not implemented");
        return try DocumentOrShadowRootImpl.call_getAnimations(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_customElementRegistry = @hasDecl(DocumentOrShadowRootImpl, "get_customElementRegistry"),
        .get_styleSheets = @hasDecl(DocumentOrShadowRootImpl, "get_styleSheets"),
        .get_adoptedStyleSheets = @hasDecl(DocumentOrShadowRootImpl, "get_adoptedStyleSheets"),
        .set_adoptedStyleSheets = @hasDecl(DocumentOrShadowRootImpl, "set_adoptedStyleSheets"),
        .get_fullscreenElement = @hasDecl(DocumentOrShadowRootImpl, "get_fullscreenElement"),
        .set_fullscreenElement = @hasDecl(DocumentOrShadowRootImpl, "get_fullscreenElement"),
        .get_activeElement = @hasDecl(DocumentOrShadowRootImpl, "get_activeElement"),
        .get_pictureInPictureElement = @hasDecl(DocumentOrShadowRootImpl, "get_pictureInPictureElement"),
        .get_pointerLockElement = @hasDecl(DocumentOrShadowRootImpl, "get_pointerLockElement"),
        .call_getAnimations = @hasDecl(DocumentOrShadowRootImpl, "call_getAnimations"),
    };
};
