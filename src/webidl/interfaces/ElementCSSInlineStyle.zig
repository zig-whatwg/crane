//! Generated from: cssom.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const ElementCSSInlineStyleImpl = @import("impls").ElementCSSInlineStyle;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const CSSStyleProperties = @import("interfaces").CSSStyleProperties;
const StylePropertyMap = @import("interfaces").StylePropertyMap;

pub const ElementCSSInlineStyle = struct {
    pub const Meta = struct {
        pub const name = "ElementCSSInlineStyle";
        pub const is_mixin = true;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("ElementCSSInlineStyle", implemented, .{
            .{ "style", "get_style", "set_style" },
            .{ "attributeStyleMap", "get_attributeStyleMap", null },
        });

        /// [PutForwards] attributes: setting the attribute forwards to a property on the value
        /// Format: { "attrName", "forwardedProperty" }
        pub const put_forwards_attributes = webidl.exposure.rows(.{
            .{ implemented.get_style, .{ "style", "cssText" } },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("ElementCSSInlineStyle", implemented, .{
            .{ "style", "get_style", "set_style" },
            .{ "attributeStyleMap", "get_attributeStyleMap", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("ElementCSSInlineStyle", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_style: ?*runtime.Instance = null,
            cached_attributeStyleMap: ?*runtime.Instance = null,
            _internal: ?*ElementCSSInlineStyleImpl.InternalState = null,
        },
    );

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "ElementCSSInlineStyle")) {
            if (comptime @hasDecl(impls.ElementCSSInlineStyle, "installHooks")) impls.ElementCSSInlineStyle.installHooks();
        }
    }

    /// Extended attributes: [SameObject], [PutForwards=cssText]
    pub fn get_style(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_style) @compileError("ElementCSSInlineStyleImpl declares no get_style: ElementCSSInlineStyle.style is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_style) |cached| {
            return cached;
        }
        const value = try ElementCSSInlineStyleImpl.get_style(instance);
        try @import("dom").same_object_cache.made(instance, value, "style", .per_miss);
        state.own.cached_style = value;
        return value;
    }

    /// Extended attributes: [SameObject], [PutForwards=cssText]
    pub fn set_style(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [PutForwards] - Get target object and set the forwarded property
        // Per WebIDL spec: setting 'style' forwards to 'cssText' on the attribute's value
        const target = try get_style(instance);

        // Use JavaScript [[Set]] semantics to set the forwarded property
        // This respects prototype chain and user-defined setters
        try runtime.setPropertyOnInstance(target, "cssText", value);
    }

    /// Extended attributes: [SameObject]
    pub fn get_attributeStyleMap(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_attributeStyleMap) @compileError("ElementCSSInlineStyleImpl declares no get_attributeStyleMap: ElementCSSInlineStyle.attributeStyleMap is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_attributeStyleMap) |cached| {
            return cached;
        }
        const value = try ElementCSSInlineStyleImpl.get_attributeStyleMap(instance);
        try @import("dom").same_object_cache.made(instance, value, "attributeStyleMap", .per_miss);
        state.own.cached_attributeStyleMap = value;
        return value;
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_style = @hasDecl(ElementCSSInlineStyleImpl, "get_style"),
        .set_style = @hasDecl(ElementCSSInlineStyleImpl, "get_style"),
        .get_attributeStyleMap = @hasDecl(ElementCSSInlineStyleImpl, "get_attributeStyleMap"),
    };
};
