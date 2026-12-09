//! Generated from: css-anchor-position.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CSSPositionTryDescriptorsImpl = @import("impls").CSSPositionTryDescriptors;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const CSSStyleDeclaration = @import("interfaces").CSSStyleDeclaration;
const CSSOMString = @import("typedefs").CSSOMString;
const CSSRule = @import("interfaces").CSSRule;

pub const CSSPositionTryDescriptors = struct {
    pub const Meta = struct {
        pub const name = "CSSPositionTryDescriptors";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = CSSStyleDeclaration.State;
        pub const ParentInterface = CSSStyleDeclaration;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("CSSPositionTryDescriptors", implemented, .{
            .{ "margin", "get_margin", "set_margin" },
            .{ "marginTop", "get_marginTop", "set_marginTop" },
            .{ "marginRight", "get_marginRight", "set_marginRight" },
            .{ "marginBottom", "get_marginBottom", "set_marginBottom" },
            .{ "marginLeft", "get_marginLeft", "set_marginLeft" },
            .{ "marginBlock", "get_marginBlock", "set_marginBlock" },
            .{ "marginBlockStart", "get_marginBlockStart", "set_marginBlockStart" },
            .{ "marginBlockEnd", "get_marginBlockEnd", "set_marginBlockEnd" },
            .{ "marginInline", "get_marginInline", "set_marginInline" },
            .{ "marginInlineStart", "get_marginInlineStart", "set_marginInlineStart" },
            .{ "marginInlineEnd", "get_marginInlineEnd", "set_marginInlineEnd" },
            .{ "margin-top", "get_margin_top", "set_margin_top" },
            .{ "margin-right", "get_margin_right", "set_margin_right" },
            .{ "margin-bottom", "get_margin_bottom", "set_margin_bottom" },
            .{ "margin-left", "get_margin_left", "set_margin_left" },
            .{ "margin-block", "get_margin_block", "set_margin_block" },
            .{ "margin-block-start", "get_margin_block_start", "set_margin_block_start" },
            .{ "margin-block-end", "get_margin_block_end", "set_margin_block_end" },
            .{ "margin-inline", "get_margin_inline", "set_margin_inline" },
            .{ "margin-inline-start", "get_margin_inline_start", "set_margin_inline_start" },
            .{ "margin-inline-end", "get_margin_inline_end", "set_margin_inline_end" },
            .{ "inset", "get_inset", "set_inset" },
            .{ "insetBlock", "get_insetBlock", "set_insetBlock" },
            .{ "insetBlockStart", "get_insetBlockStart", "set_insetBlockStart" },
            .{ "insetBlockEnd", "get_insetBlockEnd", "set_insetBlockEnd" },
            .{ "insetInline", "get_insetInline", "set_insetInline" },
            .{ "insetInlineStart", "get_insetInlineStart", "set_insetInlineStart" },
            .{ "insetInlineEnd", "get_insetInlineEnd", "set_insetInlineEnd" },
            .{ "top", "get_top", "set_top" },
            .{ "left", "get_left", "set_left" },
            .{ "right", "get_right", "set_right" },
            .{ "bottom", "get_bottom", "set_bottom" },
            .{ "inset-block", "get_inset_block", "set_inset_block" },
            .{ "inset-block-start", "get_inset_block_start", "set_inset_block_start" },
            .{ "inset-block-end", "get_inset_block_end", "set_inset_block_end" },
            .{ "inset-inline", "get_inset_inline", "set_inset_inline" },
            .{ "inset-inline-start", "get_inset_inline_start", "set_inset_inline_start" },
            .{ "inset-inline-end", "get_inset_inline_end", "set_inset_inline_end" },
            .{ "width", "get_width", "set_width" },
            .{ "minWidth", "get_minWidth", "set_minWidth" },
            .{ "maxWidth", "get_maxWidth", "set_maxWidth" },
            .{ "height", "get_height", "set_height" },
            .{ "minHeight", "get_minHeight", "set_minHeight" },
            .{ "maxHeight", "get_maxHeight", "set_maxHeight" },
            .{ "blockSize", "get_blockSize", "set_blockSize" },
            .{ "minBlockSize", "get_minBlockSize", "set_minBlockSize" },
            .{ "maxBlockSize", "get_maxBlockSize", "set_maxBlockSize" },
            .{ "inlineSize", "get_inlineSize", "set_inlineSize" },
            .{ "minInlineSize", "get_minInlineSize", "set_minInlineSize" },
            .{ "maxInlineSize", "get_maxInlineSize", "set_maxInlineSize" },
            .{ "min-width", "get_min_width", "set_min_width" },
            .{ "max-width", "get_max_width", "set_max_width" },
            .{ "min-height", "get_min_height", "set_min_height" },
            .{ "max-height", "get_max_height", "set_max_height" },
            .{ "block-size", "get_block_size", "set_block_size" },
            .{ "min-block-size", "get_min_block_size", "set_min_block_size" },
            .{ "max-block-size", "get_max_block_size", "set_max_block_size" },
            .{ "inline-size", "get_inline_size", "set_inline_size" },
            .{ "min-inline-size", "get_min_inline_size", "set_min_inline_size" },
            .{ "max-inline-size", "get_max_inline_size", "set_max_inline_size" },
            .{ "placeSelf", "get_placeSelf", "set_placeSelf" },
            .{ "alignSelf", "get_alignSelf", "set_alignSelf" },
            .{ "justifySelf", "get_justifySelf", "set_justifySelf" },
            .{ "place-self", "get_place_self", "set_place_self" },
            .{ "align-self", "get_align_self", "set_align_self" },
            .{ "justify-self", "get_justify_self", "set_justify_self" },
            .{ "positionAnchor", "get_positionAnchor", "set_positionAnchor" },
            .{ "position-anchor", "get_position_anchor", "set_position_anchor" },
            .{ "positionArea", "get_positionArea", "set_positionArea" },
            .{ "position-area", "get_position_area", "set_position_area" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "item",
            "getPropertyValue",
            "getPropertyPriority",
            "setProperty",
            "removeProperty",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CSSPositionTryDescriptors", implemented, .{
            .{ "margin", "get_margin", "set_margin" },
            .{ "marginTop", "get_marginTop", "set_marginTop" },
            .{ "marginRight", "get_marginRight", "set_marginRight" },
            .{ "marginBottom", "get_marginBottom", "set_marginBottom" },
            .{ "marginLeft", "get_marginLeft", "set_marginLeft" },
            .{ "marginBlock", "get_marginBlock", "set_marginBlock" },
            .{ "marginBlockStart", "get_marginBlockStart", "set_marginBlockStart" },
            .{ "marginBlockEnd", "get_marginBlockEnd", "set_marginBlockEnd" },
            .{ "marginInline", "get_marginInline", "set_marginInline" },
            .{ "marginInlineStart", "get_marginInlineStart", "set_marginInlineStart" },
            .{ "marginInlineEnd", "get_marginInlineEnd", "set_marginInlineEnd" },
            .{ "margin-top", "get_margin_top", "set_margin_top" },
            .{ "margin-right", "get_margin_right", "set_margin_right" },
            .{ "margin-bottom", "get_margin_bottom", "set_margin_bottom" },
            .{ "margin-left", "get_margin_left", "set_margin_left" },
            .{ "margin-block", "get_margin_block", "set_margin_block" },
            .{ "margin-block-start", "get_margin_block_start", "set_margin_block_start" },
            .{ "margin-block-end", "get_margin_block_end", "set_margin_block_end" },
            .{ "margin-inline", "get_margin_inline", "set_margin_inline" },
            .{ "margin-inline-start", "get_margin_inline_start", "set_margin_inline_start" },
            .{ "margin-inline-end", "get_margin_inline_end", "set_margin_inline_end" },
            .{ "inset", "get_inset", "set_inset" },
            .{ "insetBlock", "get_insetBlock", "set_insetBlock" },
            .{ "insetBlockStart", "get_insetBlockStart", "set_insetBlockStart" },
            .{ "insetBlockEnd", "get_insetBlockEnd", "set_insetBlockEnd" },
            .{ "insetInline", "get_insetInline", "set_insetInline" },
            .{ "insetInlineStart", "get_insetInlineStart", "set_insetInlineStart" },
            .{ "insetInlineEnd", "get_insetInlineEnd", "set_insetInlineEnd" },
            .{ "top", "get_top", "set_top" },
            .{ "left", "get_left", "set_left" },
            .{ "right", "get_right", "set_right" },
            .{ "bottom", "get_bottom", "set_bottom" },
            .{ "inset-block", "get_inset_block", "set_inset_block" },
            .{ "inset-block-start", "get_inset_block_start", "set_inset_block_start" },
            .{ "inset-block-end", "get_inset_block_end", "set_inset_block_end" },
            .{ "inset-inline", "get_inset_inline", "set_inset_inline" },
            .{ "inset-inline-start", "get_inset_inline_start", "set_inset_inline_start" },
            .{ "inset-inline-end", "get_inset_inline_end", "set_inset_inline_end" },
            .{ "width", "get_width", "set_width" },
            .{ "minWidth", "get_minWidth", "set_minWidth" },
            .{ "maxWidth", "get_maxWidth", "set_maxWidth" },
            .{ "height", "get_height", "set_height" },
            .{ "minHeight", "get_minHeight", "set_minHeight" },
            .{ "maxHeight", "get_maxHeight", "set_maxHeight" },
            .{ "blockSize", "get_blockSize", "set_blockSize" },
            .{ "minBlockSize", "get_minBlockSize", "set_minBlockSize" },
            .{ "maxBlockSize", "get_maxBlockSize", "set_maxBlockSize" },
            .{ "inlineSize", "get_inlineSize", "set_inlineSize" },
            .{ "minInlineSize", "get_minInlineSize", "set_minInlineSize" },
            .{ "maxInlineSize", "get_maxInlineSize", "set_maxInlineSize" },
            .{ "min-width", "get_min_width", "set_min_width" },
            .{ "max-width", "get_max_width", "set_max_width" },
            .{ "min-height", "get_min_height", "set_min_height" },
            .{ "max-height", "get_max_height", "set_max_height" },
            .{ "block-size", "get_block_size", "set_block_size" },
            .{ "min-block-size", "get_min_block_size", "set_min_block_size" },
            .{ "max-block-size", "get_max_block_size", "set_max_block_size" },
            .{ "inline-size", "get_inline_size", "set_inline_size" },
            .{ "min-inline-size", "get_min_inline_size", "set_min_inline_size" },
            .{ "max-inline-size", "get_max_inline_size", "set_max_inline_size" },
            .{ "placeSelf", "get_placeSelf", "set_placeSelf" },
            .{ "alignSelf", "get_alignSelf", "set_alignSelf" },
            .{ "justifySelf", "get_justifySelf", "set_justifySelf" },
            .{ "place-self", "get_place_self", "set_place_self" },
            .{ "align-self", "get_align_self", "set_align_self" },
            .{ "justify-self", "get_justify_self", "set_justify_self" },
            .{ "positionAnchor", "get_positionAnchor", "set_positionAnchor" },
            .{ "position-anchor", "get_position_anchor", "set_position_anchor" },
            .{ "positionArea", "get_positionArea", "set_positionArea" },
            .{ "position-area", "get_position_area", "set_position_area" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CSSPositionTryDescriptors", implemented, .{});

        pub const has_constructor = false;

        /// WebIDL 2.5.6 special operations, own or inherited (the derived-most):
        /// the function that runs each. The binding installs indexed and named
        /// property handlers from this table (webidl.SpecialOperations).
        pub const special_operations: webidl.SpecialOperations = .{
            .indexed_getter = .{ .function = "call_item" },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CSSPositionTryDescriptorsImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_alignSelf = if (implemented.get_alignSelf) &get_alignSelf else null,
        .get_align_self = if (implemented.get_align_self) &get_align_self else null,
        .get_blockSize = if (implemented.get_blockSize) &get_blockSize else null,
        .get_block_size = if (implemented.get_block_size) &get_block_size else null,
        .get_bottom = if (implemented.get_bottom) &get_bottom else null,
        .get_height = if (implemented.get_height) &get_height else null,
        .get_inlineSize = if (implemented.get_inlineSize) &get_inlineSize else null,
        .get_inline_size = if (implemented.get_inline_size) &get_inline_size else null,
        .get_inset = if (implemented.get_inset) &get_inset else null,
        .get_insetBlock = if (implemented.get_insetBlock) &get_insetBlock else null,
        .get_insetBlockEnd = if (implemented.get_insetBlockEnd) &get_insetBlockEnd else null,
        .get_insetBlockStart = if (implemented.get_insetBlockStart) &get_insetBlockStart else null,
        .get_insetInline = if (implemented.get_insetInline) &get_insetInline else null,
        .get_insetInlineEnd = if (implemented.get_insetInlineEnd) &get_insetInlineEnd else null,
        .get_insetInlineStart = if (implemented.get_insetInlineStart) &get_insetInlineStart else null,
        .get_inset_block = if (implemented.get_inset_block) &get_inset_block else null,
        .get_inset_block_end = if (implemented.get_inset_block_end) &get_inset_block_end else null,
        .get_inset_block_start = if (implemented.get_inset_block_start) &get_inset_block_start else null,
        .get_inset_inline = if (implemented.get_inset_inline) &get_inset_inline else null,
        .get_inset_inline_end = if (implemented.get_inset_inline_end) &get_inset_inline_end else null,
        .get_inset_inline_start = if (implemented.get_inset_inline_start) &get_inset_inline_start else null,
        .get_justifySelf = if (implemented.get_justifySelf) &get_justifySelf else null,
        .get_justify_self = if (implemented.get_justify_self) &get_justify_self else null,
        .get_left = if (implemented.get_left) &get_left else null,
        .get_margin = if (implemented.get_margin) &get_margin else null,
        .get_marginBlock = if (implemented.get_marginBlock) &get_marginBlock else null,
        .get_marginBlockEnd = if (implemented.get_marginBlockEnd) &get_marginBlockEnd else null,
        .get_marginBlockStart = if (implemented.get_marginBlockStart) &get_marginBlockStart else null,
        .get_marginBottom = if (implemented.get_marginBottom) &get_marginBottom else null,
        .get_marginInline = if (implemented.get_marginInline) &get_marginInline else null,
        .get_marginInlineEnd = if (implemented.get_marginInlineEnd) &get_marginInlineEnd else null,
        .get_marginInlineStart = if (implemented.get_marginInlineStart) &get_marginInlineStart else null,
        .get_marginLeft = if (implemented.get_marginLeft) &get_marginLeft else null,
        .get_marginRight = if (implemented.get_marginRight) &get_marginRight else null,
        .get_marginTop = if (implemented.get_marginTop) &get_marginTop else null,
        .get_margin_block = if (implemented.get_margin_block) &get_margin_block else null,
        .get_margin_block_end = if (implemented.get_margin_block_end) &get_margin_block_end else null,
        .get_margin_block_start = if (implemented.get_margin_block_start) &get_margin_block_start else null,
        .get_margin_bottom = if (implemented.get_margin_bottom) &get_margin_bottom else null,
        .get_margin_inline = if (implemented.get_margin_inline) &get_margin_inline else null,
        .get_margin_inline_end = if (implemented.get_margin_inline_end) &get_margin_inline_end else null,
        .get_margin_inline_start = if (implemented.get_margin_inline_start) &get_margin_inline_start else null,
        .get_margin_left = if (implemented.get_margin_left) &get_margin_left else null,
        .get_margin_right = if (implemented.get_margin_right) &get_margin_right else null,
        .get_margin_top = if (implemented.get_margin_top) &get_margin_top else null,
        .get_maxBlockSize = if (implemented.get_maxBlockSize) &get_maxBlockSize else null,
        .get_maxHeight = if (implemented.get_maxHeight) &get_maxHeight else null,
        .get_maxInlineSize = if (implemented.get_maxInlineSize) &get_maxInlineSize else null,
        .get_maxWidth = if (implemented.get_maxWidth) &get_maxWidth else null,
        .get_max_block_size = if (implemented.get_max_block_size) &get_max_block_size else null,
        .get_max_height = if (implemented.get_max_height) &get_max_height else null,
        .get_max_inline_size = if (implemented.get_max_inline_size) &get_max_inline_size else null,
        .get_max_width = if (implemented.get_max_width) &get_max_width else null,
        .get_minBlockSize = if (implemented.get_minBlockSize) &get_minBlockSize else null,
        .get_minHeight = if (implemented.get_minHeight) &get_minHeight else null,
        .get_minInlineSize = if (implemented.get_minInlineSize) &get_minInlineSize else null,
        .get_minWidth = if (implemented.get_minWidth) &get_minWidth else null,
        .get_min_block_size = if (implemented.get_min_block_size) &get_min_block_size else null,
        .get_min_height = if (implemented.get_min_height) &get_min_height else null,
        .get_min_inline_size = if (implemented.get_min_inline_size) &get_min_inline_size else null,
        .get_min_width = if (implemented.get_min_width) &get_min_width else null,
        .get_placeSelf = if (implemented.get_placeSelf) &get_placeSelf else null,
        .get_place_self = if (implemented.get_place_self) &get_place_self else null,
        .get_positionAnchor = if (implemented.get_positionAnchor) &get_positionAnchor else null,
        .get_positionArea = if (implemented.get_positionArea) &get_positionArea else null,
        .get_position_anchor = if (implemented.get_position_anchor) &get_position_anchor else null,
        .get_position_area = if (implemented.get_position_area) &get_position_area else null,
        .get_right = if (implemented.get_right) &get_right else null,
        .get_top = if (implemented.get_top) &get_top else null,
        .get_width = if (implemented.get_width) &get_width else null,

        .set_alignSelf = if (implemented.set_alignSelf) &set_alignSelf else null,
        .set_align_self = if (implemented.set_align_self) &set_align_self else null,
        .set_blockSize = if (implemented.set_blockSize) &set_blockSize else null,
        .set_block_size = if (implemented.set_block_size) &set_block_size else null,
        .set_bottom = if (implemented.set_bottom) &set_bottom else null,
        .set_height = if (implemented.set_height) &set_height else null,
        .set_inlineSize = if (implemented.set_inlineSize) &set_inlineSize else null,
        .set_inline_size = if (implemented.set_inline_size) &set_inline_size else null,
        .set_inset = if (implemented.set_inset) &set_inset else null,
        .set_insetBlock = if (implemented.set_insetBlock) &set_insetBlock else null,
        .set_insetBlockEnd = if (implemented.set_insetBlockEnd) &set_insetBlockEnd else null,
        .set_insetBlockStart = if (implemented.set_insetBlockStart) &set_insetBlockStart else null,
        .set_insetInline = if (implemented.set_insetInline) &set_insetInline else null,
        .set_insetInlineEnd = if (implemented.set_insetInlineEnd) &set_insetInlineEnd else null,
        .set_insetInlineStart = if (implemented.set_insetInlineStart) &set_insetInlineStart else null,
        .set_inset_block = if (implemented.set_inset_block) &set_inset_block else null,
        .set_inset_block_end = if (implemented.set_inset_block_end) &set_inset_block_end else null,
        .set_inset_block_start = if (implemented.set_inset_block_start) &set_inset_block_start else null,
        .set_inset_inline = if (implemented.set_inset_inline) &set_inset_inline else null,
        .set_inset_inline_end = if (implemented.set_inset_inline_end) &set_inset_inline_end else null,
        .set_inset_inline_start = if (implemented.set_inset_inline_start) &set_inset_inline_start else null,
        .set_justifySelf = if (implemented.set_justifySelf) &set_justifySelf else null,
        .set_justify_self = if (implemented.set_justify_self) &set_justify_self else null,
        .set_left = if (implemented.set_left) &set_left else null,
        .set_margin = if (implemented.set_margin) &set_margin else null,
        .set_marginBlock = if (implemented.set_marginBlock) &set_marginBlock else null,
        .set_marginBlockEnd = if (implemented.set_marginBlockEnd) &set_marginBlockEnd else null,
        .set_marginBlockStart = if (implemented.set_marginBlockStart) &set_marginBlockStart else null,
        .set_marginBottom = if (implemented.set_marginBottom) &set_marginBottom else null,
        .set_marginInline = if (implemented.set_marginInline) &set_marginInline else null,
        .set_marginInlineEnd = if (implemented.set_marginInlineEnd) &set_marginInlineEnd else null,
        .set_marginInlineStart = if (implemented.set_marginInlineStart) &set_marginInlineStart else null,
        .set_marginLeft = if (implemented.set_marginLeft) &set_marginLeft else null,
        .set_marginRight = if (implemented.set_marginRight) &set_marginRight else null,
        .set_marginTop = if (implemented.set_marginTop) &set_marginTop else null,
        .set_margin_block = if (implemented.set_margin_block) &set_margin_block else null,
        .set_margin_block_end = if (implemented.set_margin_block_end) &set_margin_block_end else null,
        .set_margin_block_start = if (implemented.set_margin_block_start) &set_margin_block_start else null,
        .set_margin_bottom = if (implemented.set_margin_bottom) &set_margin_bottom else null,
        .set_margin_inline = if (implemented.set_margin_inline) &set_margin_inline else null,
        .set_margin_inline_end = if (implemented.set_margin_inline_end) &set_margin_inline_end else null,
        .set_margin_inline_start = if (implemented.set_margin_inline_start) &set_margin_inline_start else null,
        .set_margin_left = if (implemented.set_margin_left) &set_margin_left else null,
        .set_margin_right = if (implemented.set_margin_right) &set_margin_right else null,
        .set_margin_top = if (implemented.set_margin_top) &set_margin_top else null,
        .set_maxBlockSize = if (implemented.set_maxBlockSize) &set_maxBlockSize else null,
        .set_maxHeight = if (implemented.set_maxHeight) &set_maxHeight else null,
        .set_maxInlineSize = if (implemented.set_maxInlineSize) &set_maxInlineSize else null,
        .set_maxWidth = if (implemented.set_maxWidth) &set_maxWidth else null,
        .set_max_block_size = if (implemented.set_max_block_size) &set_max_block_size else null,
        .set_max_height = if (implemented.set_max_height) &set_max_height else null,
        .set_max_inline_size = if (implemented.set_max_inline_size) &set_max_inline_size else null,
        .set_max_width = if (implemented.set_max_width) &set_max_width else null,
        .set_minBlockSize = if (implemented.set_minBlockSize) &set_minBlockSize else null,
        .set_minHeight = if (implemented.set_minHeight) &set_minHeight else null,
        .set_minInlineSize = if (implemented.set_minInlineSize) &set_minInlineSize else null,
        .set_minWidth = if (implemented.set_minWidth) &set_minWidth else null,
        .set_min_block_size = if (implemented.set_min_block_size) &set_min_block_size else null,
        .set_min_height = if (implemented.set_min_height) &set_min_height else null,
        .set_min_inline_size = if (implemented.set_min_inline_size) &set_min_inline_size else null,
        .set_min_width = if (implemented.set_min_width) &set_min_width else null,
        .set_placeSelf = if (implemented.set_placeSelf) &set_placeSelf else null,
        .set_place_self = if (implemented.set_place_self) &set_place_self else null,
        .set_positionAnchor = if (implemented.set_positionAnchor) &set_positionAnchor else null,
        .set_positionArea = if (implemented.set_positionArea) &set_positionArea else null,
        .set_position_anchor = if (implemented.set_position_anchor) &set_position_anchor else null,
        .set_position_area = if (implemented.set_position_area) &set_position_area else null,
        .set_right = if (implemented.set_right) &set_right else null,
        .set_top = if (implemented.set_top) &set_top else null,
        .set_width = if (implemented.set_width) &set_width else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("CSSPositionTryDescriptors has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(CSSPositionTryDescriptorsImpl, "init") and @hasDecl(CSSPositionTryDescriptorsImpl, "initOwn")) @compileError("CSSPositionTryDescriptorsImpl defines both init and initOwn");
        if (comptime @hasDecl(CSSPositionTryDescriptorsImpl, "init")) return CSSPositionTryDescriptorsImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(CSSPositionTryDescriptorsImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try CSSPositionTryDescriptorsImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(CSSPositionTryDescriptorsImpl, "init")) return false;
        if (comptime @hasDecl(CSSPositionTryDescriptorsImpl, "construction_args")) {
            inline for (CSSPositionTryDescriptorsImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(CSSPositionTryDescriptorsImpl, "deinit") and @hasDecl(CSSPositionTryDescriptorsImpl, "deinitOwn")) @compileError("CSSPositionTryDescriptorsImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(CSSPositionTryDescriptorsImpl, "deinit")) return CSSPositionTryDescriptorsImpl.deinit(instance);
        if (comptime @hasDecl(CSSPositionTryDescriptorsImpl, "deinitOwn")) CSSPositionTryDescriptorsImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CSSPositionTryDescriptors")) {
            if (comptime @hasDecl(impls.CSSPositionTryDescriptors, "installHooks")) impls.CSSPositionTryDescriptors.installHooks();
        }
    }

    pub fn get_margin(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_margin) @compileError("CSSPositionTryDescriptorsImpl declares no get_margin: CSSPositionTryDescriptors.margin is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_margin(instance);
    }

    pub fn set_margin(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_margin) @compileError("CSSPositionTryDescriptorsImpl declares no set_margin: CSSPositionTryDescriptors.margin is not implemented");
        try CSSPositionTryDescriptorsImpl.set_margin(instance, value);
    }

    pub fn get_marginTop(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_marginTop) @compileError("CSSPositionTryDescriptorsImpl declares no get_marginTop: CSSPositionTryDescriptors.marginTop is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_marginTop(instance);
    }

    pub fn set_marginTop(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_marginTop) @compileError("CSSPositionTryDescriptorsImpl declares no set_marginTop: CSSPositionTryDescriptors.marginTop is not implemented");
        try CSSPositionTryDescriptorsImpl.set_marginTop(instance, value);
    }

    pub fn get_marginRight(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_marginRight) @compileError("CSSPositionTryDescriptorsImpl declares no get_marginRight: CSSPositionTryDescriptors.marginRight is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_marginRight(instance);
    }

    pub fn set_marginRight(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_marginRight) @compileError("CSSPositionTryDescriptorsImpl declares no set_marginRight: CSSPositionTryDescriptors.marginRight is not implemented");
        try CSSPositionTryDescriptorsImpl.set_marginRight(instance, value);
    }

    pub fn get_marginBottom(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_marginBottom) @compileError("CSSPositionTryDescriptorsImpl declares no get_marginBottom: CSSPositionTryDescriptors.marginBottom is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_marginBottom(instance);
    }

    pub fn set_marginBottom(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_marginBottom) @compileError("CSSPositionTryDescriptorsImpl declares no set_marginBottom: CSSPositionTryDescriptors.marginBottom is not implemented");
        try CSSPositionTryDescriptorsImpl.set_marginBottom(instance, value);
    }

    pub fn get_marginLeft(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_marginLeft) @compileError("CSSPositionTryDescriptorsImpl declares no get_marginLeft: CSSPositionTryDescriptors.marginLeft is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_marginLeft(instance);
    }

    pub fn set_marginLeft(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_marginLeft) @compileError("CSSPositionTryDescriptorsImpl declares no set_marginLeft: CSSPositionTryDescriptors.marginLeft is not implemented");
        try CSSPositionTryDescriptorsImpl.set_marginLeft(instance, value);
    }

    pub fn get_marginBlock(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_marginBlock) @compileError("CSSPositionTryDescriptorsImpl declares no get_marginBlock: CSSPositionTryDescriptors.marginBlock is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_marginBlock(instance);
    }

    pub fn set_marginBlock(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_marginBlock) @compileError("CSSPositionTryDescriptorsImpl declares no set_marginBlock: CSSPositionTryDescriptors.marginBlock is not implemented");
        try CSSPositionTryDescriptorsImpl.set_marginBlock(instance, value);
    }

    pub fn get_marginBlockStart(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_marginBlockStart) @compileError("CSSPositionTryDescriptorsImpl declares no get_marginBlockStart: CSSPositionTryDescriptors.marginBlockStart is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_marginBlockStart(instance);
    }

    pub fn set_marginBlockStart(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_marginBlockStart) @compileError("CSSPositionTryDescriptorsImpl declares no set_marginBlockStart: CSSPositionTryDescriptors.marginBlockStart is not implemented");
        try CSSPositionTryDescriptorsImpl.set_marginBlockStart(instance, value);
    }

    pub fn get_marginBlockEnd(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_marginBlockEnd) @compileError("CSSPositionTryDescriptorsImpl declares no get_marginBlockEnd: CSSPositionTryDescriptors.marginBlockEnd is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_marginBlockEnd(instance);
    }

    pub fn set_marginBlockEnd(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_marginBlockEnd) @compileError("CSSPositionTryDescriptorsImpl declares no set_marginBlockEnd: CSSPositionTryDescriptors.marginBlockEnd is not implemented");
        try CSSPositionTryDescriptorsImpl.set_marginBlockEnd(instance, value);
    }

    pub fn get_marginInline(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_marginInline) @compileError("CSSPositionTryDescriptorsImpl declares no get_marginInline: CSSPositionTryDescriptors.marginInline is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_marginInline(instance);
    }

    pub fn set_marginInline(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_marginInline) @compileError("CSSPositionTryDescriptorsImpl declares no set_marginInline: CSSPositionTryDescriptors.marginInline is not implemented");
        try CSSPositionTryDescriptorsImpl.set_marginInline(instance, value);
    }

    pub fn get_marginInlineStart(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_marginInlineStart) @compileError("CSSPositionTryDescriptorsImpl declares no get_marginInlineStart: CSSPositionTryDescriptors.marginInlineStart is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_marginInlineStart(instance);
    }

    pub fn set_marginInlineStart(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_marginInlineStart) @compileError("CSSPositionTryDescriptorsImpl declares no set_marginInlineStart: CSSPositionTryDescriptors.marginInlineStart is not implemented");
        try CSSPositionTryDescriptorsImpl.set_marginInlineStart(instance, value);
    }

    pub fn get_marginInlineEnd(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_marginInlineEnd) @compileError("CSSPositionTryDescriptorsImpl declares no get_marginInlineEnd: CSSPositionTryDescriptors.marginInlineEnd is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_marginInlineEnd(instance);
    }

    pub fn set_marginInlineEnd(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_marginInlineEnd) @compileError("CSSPositionTryDescriptorsImpl declares no set_marginInlineEnd: CSSPositionTryDescriptors.marginInlineEnd is not implemented");
        try CSSPositionTryDescriptorsImpl.set_marginInlineEnd(instance, value);
    }

    pub fn get_margin_top(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_margin_top) @compileError("CSSPositionTryDescriptorsImpl declares no get_margin_top: CSSPositionTryDescriptors.margin-top is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_margin_top(instance);
    }

    pub fn set_margin_top(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_margin_top) @compileError("CSSPositionTryDescriptorsImpl declares no set_margin_top: CSSPositionTryDescriptors.margin-top is not implemented");
        try CSSPositionTryDescriptorsImpl.set_margin_top(instance, value);
    }

    pub fn get_margin_right(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_margin_right) @compileError("CSSPositionTryDescriptorsImpl declares no get_margin_right: CSSPositionTryDescriptors.margin-right is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_margin_right(instance);
    }

    pub fn set_margin_right(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_margin_right) @compileError("CSSPositionTryDescriptorsImpl declares no set_margin_right: CSSPositionTryDescriptors.margin-right is not implemented");
        try CSSPositionTryDescriptorsImpl.set_margin_right(instance, value);
    }

    pub fn get_margin_bottom(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_margin_bottom) @compileError("CSSPositionTryDescriptorsImpl declares no get_margin_bottom: CSSPositionTryDescriptors.margin-bottom is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_margin_bottom(instance);
    }

    pub fn set_margin_bottom(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_margin_bottom) @compileError("CSSPositionTryDescriptorsImpl declares no set_margin_bottom: CSSPositionTryDescriptors.margin-bottom is not implemented");
        try CSSPositionTryDescriptorsImpl.set_margin_bottom(instance, value);
    }

    pub fn get_margin_left(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_margin_left) @compileError("CSSPositionTryDescriptorsImpl declares no get_margin_left: CSSPositionTryDescriptors.margin-left is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_margin_left(instance);
    }

    pub fn set_margin_left(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_margin_left) @compileError("CSSPositionTryDescriptorsImpl declares no set_margin_left: CSSPositionTryDescriptors.margin-left is not implemented");
        try CSSPositionTryDescriptorsImpl.set_margin_left(instance, value);
    }

    pub fn get_margin_block(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_margin_block) @compileError("CSSPositionTryDescriptorsImpl declares no get_margin_block: CSSPositionTryDescriptors.margin-block is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_margin_block(instance);
    }

    pub fn set_margin_block(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_margin_block) @compileError("CSSPositionTryDescriptorsImpl declares no set_margin_block: CSSPositionTryDescriptors.margin-block is not implemented");
        try CSSPositionTryDescriptorsImpl.set_margin_block(instance, value);
    }

    pub fn get_margin_block_start(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_margin_block_start) @compileError("CSSPositionTryDescriptorsImpl declares no get_margin_block_start: CSSPositionTryDescriptors.margin-block-start is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_margin_block_start(instance);
    }

    pub fn set_margin_block_start(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_margin_block_start) @compileError("CSSPositionTryDescriptorsImpl declares no set_margin_block_start: CSSPositionTryDescriptors.margin-block-start is not implemented");
        try CSSPositionTryDescriptorsImpl.set_margin_block_start(instance, value);
    }

    pub fn get_margin_block_end(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_margin_block_end) @compileError("CSSPositionTryDescriptorsImpl declares no get_margin_block_end: CSSPositionTryDescriptors.margin-block-end is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_margin_block_end(instance);
    }

    pub fn set_margin_block_end(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_margin_block_end) @compileError("CSSPositionTryDescriptorsImpl declares no set_margin_block_end: CSSPositionTryDescriptors.margin-block-end is not implemented");
        try CSSPositionTryDescriptorsImpl.set_margin_block_end(instance, value);
    }

    pub fn get_margin_inline(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_margin_inline) @compileError("CSSPositionTryDescriptorsImpl declares no get_margin_inline: CSSPositionTryDescriptors.margin-inline is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_margin_inline(instance);
    }

    pub fn set_margin_inline(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_margin_inline) @compileError("CSSPositionTryDescriptorsImpl declares no set_margin_inline: CSSPositionTryDescriptors.margin-inline is not implemented");
        try CSSPositionTryDescriptorsImpl.set_margin_inline(instance, value);
    }

    pub fn get_margin_inline_start(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_margin_inline_start) @compileError("CSSPositionTryDescriptorsImpl declares no get_margin_inline_start: CSSPositionTryDescriptors.margin-inline-start is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_margin_inline_start(instance);
    }

    pub fn set_margin_inline_start(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_margin_inline_start) @compileError("CSSPositionTryDescriptorsImpl declares no set_margin_inline_start: CSSPositionTryDescriptors.margin-inline-start is not implemented");
        try CSSPositionTryDescriptorsImpl.set_margin_inline_start(instance, value);
    }

    pub fn get_margin_inline_end(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_margin_inline_end) @compileError("CSSPositionTryDescriptorsImpl declares no get_margin_inline_end: CSSPositionTryDescriptors.margin-inline-end is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_margin_inline_end(instance);
    }

    pub fn set_margin_inline_end(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_margin_inline_end) @compileError("CSSPositionTryDescriptorsImpl declares no set_margin_inline_end: CSSPositionTryDescriptors.margin-inline-end is not implemented");
        try CSSPositionTryDescriptorsImpl.set_margin_inline_end(instance, value);
    }

    pub fn get_inset(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_inset) @compileError("CSSPositionTryDescriptorsImpl declares no get_inset: CSSPositionTryDescriptors.inset is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_inset(instance);
    }

    pub fn set_inset(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_inset) @compileError("CSSPositionTryDescriptorsImpl declares no set_inset: CSSPositionTryDescriptors.inset is not implemented");
        try CSSPositionTryDescriptorsImpl.set_inset(instance, value);
    }

    pub fn get_insetBlock(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_insetBlock) @compileError("CSSPositionTryDescriptorsImpl declares no get_insetBlock: CSSPositionTryDescriptors.insetBlock is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_insetBlock(instance);
    }

    pub fn set_insetBlock(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_insetBlock) @compileError("CSSPositionTryDescriptorsImpl declares no set_insetBlock: CSSPositionTryDescriptors.insetBlock is not implemented");
        try CSSPositionTryDescriptorsImpl.set_insetBlock(instance, value);
    }

    pub fn get_insetBlockStart(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_insetBlockStart) @compileError("CSSPositionTryDescriptorsImpl declares no get_insetBlockStart: CSSPositionTryDescriptors.insetBlockStart is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_insetBlockStart(instance);
    }

    pub fn set_insetBlockStart(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_insetBlockStart) @compileError("CSSPositionTryDescriptorsImpl declares no set_insetBlockStart: CSSPositionTryDescriptors.insetBlockStart is not implemented");
        try CSSPositionTryDescriptorsImpl.set_insetBlockStart(instance, value);
    }

    pub fn get_insetBlockEnd(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_insetBlockEnd) @compileError("CSSPositionTryDescriptorsImpl declares no get_insetBlockEnd: CSSPositionTryDescriptors.insetBlockEnd is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_insetBlockEnd(instance);
    }

    pub fn set_insetBlockEnd(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_insetBlockEnd) @compileError("CSSPositionTryDescriptorsImpl declares no set_insetBlockEnd: CSSPositionTryDescriptors.insetBlockEnd is not implemented");
        try CSSPositionTryDescriptorsImpl.set_insetBlockEnd(instance, value);
    }

    pub fn get_insetInline(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_insetInline) @compileError("CSSPositionTryDescriptorsImpl declares no get_insetInline: CSSPositionTryDescriptors.insetInline is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_insetInline(instance);
    }

    pub fn set_insetInline(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_insetInline) @compileError("CSSPositionTryDescriptorsImpl declares no set_insetInline: CSSPositionTryDescriptors.insetInline is not implemented");
        try CSSPositionTryDescriptorsImpl.set_insetInline(instance, value);
    }

    pub fn get_insetInlineStart(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_insetInlineStart) @compileError("CSSPositionTryDescriptorsImpl declares no get_insetInlineStart: CSSPositionTryDescriptors.insetInlineStart is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_insetInlineStart(instance);
    }

    pub fn set_insetInlineStart(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_insetInlineStart) @compileError("CSSPositionTryDescriptorsImpl declares no set_insetInlineStart: CSSPositionTryDescriptors.insetInlineStart is not implemented");
        try CSSPositionTryDescriptorsImpl.set_insetInlineStart(instance, value);
    }

    pub fn get_insetInlineEnd(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_insetInlineEnd) @compileError("CSSPositionTryDescriptorsImpl declares no get_insetInlineEnd: CSSPositionTryDescriptors.insetInlineEnd is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_insetInlineEnd(instance);
    }

    pub fn set_insetInlineEnd(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_insetInlineEnd) @compileError("CSSPositionTryDescriptorsImpl declares no set_insetInlineEnd: CSSPositionTryDescriptors.insetInlineEnd is not implemented");
        try CSSPositionTryDescriptorsImpl.set_insetInlineEnd(instance, value);
    }

    pub fn get_top(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_top) @compileError("CSSPositionTryDescriptorsImpl declares no get_top: CSSPositionTryDescriptors.top is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_top(instance);
    }

    pub fn set_top(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_top) @compileError("CSSPositionTryDescriptorsImpl declares no set_top: CSSPositionTryDescriptors.top is not implemented");
        try CSSPositionTryDescriptorsImpl.set_top(instance, value);
    }

    pub fn get_left(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_left) @compileError("CSSPositionTryDescriptorsImpl declares no get_left: CSSPositionTryDescriptors.left is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_left(instance);
    }

    pub fn set_left(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_left) @compileError("CSSPositionTryDescriptorsImpl declares no set_left: CSSPositionTryDescriptors.left is not implemented");
        try CSSPositionTryDescriptorsImpl.set_left(instance, value);
    }

    pub fn get_right(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_right) @compileError("CSSPositionTryDescriptorsImpl declares no get_right: CSSPositionTryDescriptors.right is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_right(instance);
    }

    pub fn set_right(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_right) @compileError("CSSPositionTryDescriptorsImpl declares no set_right: CSSPositionTryDescriptors.right is not implemented");
        try CSSPositionTryDescriptorsImpl.set_right(instance, value);
    }

    pub fn get_bottom(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_bottom) @compileError("CSSPositionTryDescriptorsImpl declares no get_bottom: CSSPositionTryDescriptors.bottom is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_bottom(instance);
    }

    pub fn set_bottom(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_bottom) @compileError("CSSPositionTryDescriptorsImpl declares no set_bottom: CSSPositionTryDescriptors.bottom is not implemented");
        try CSSPositionTryDescriptorsImpl.set_bottom(instance, value);
    }

    pub fn get_inset_block(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_inset_block) @compileError("CSSPositionTryDescriptorsImpl declares no get_inset_block: CSSPositionTryDescriptors.inset-block is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_inset_block(instance);
    }

    pub fn set_inset_block(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_inset_block) @compileError("CSSPositionTryDescriptorsImpl declares no set_inset_block: CSSPositionTryDescriptors.inset-block is not implemented");
        try CSSPositionTryDescriptorsImpl.set_inset_block(instance, value);
    }

    pub fn get_inset_block_start(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_inset_block_start) @compileError("CSSPositionTryDescriptorsImpl declares no get_inset_block_start: CSSPositionTryDescriptors.inset-block-start is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_inset_block_start(instance);
    }

    pub fn set_inset_block_start(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_inset_block_start) @compileError("CSSPositionTryDescriptorsImpl declares no set_inset_block_start: CSSPositionTryDescriptors.inset-block-start is not implemented");
        try CSSPositionTryDescriptorsImpl.set_inset_block_start(instance, value);
    }

    pub fn get_inset_block_end(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_inset_block_end) @compileError("CSSPositionTryDescriptorsImpl declares no get_inset_block_end: CSSPositionTryDescriptors.inset-block-end is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_inset_block_end(instance);
    }

    pub fn set_inset_block_end(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_inset_block_end) @compileError("CSSPositionTryDescriptorsImpl declares no set_inset_block_end: CSSPositionTryDescriptors.inset-block-end is not implemented");
        try CSSPositionTryDescriptorsImpl.set_inset_block_end(instance, value);
    }

    pub fn get_inset_inline(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_inset_inline) @compileError("CSSPositionTryDescriptorsImpl declares no get_inset_inline: CSSPositionTryDescriptors.inset-inline is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_inset_inline(instance);
    }

    pub fn set_inset_inline(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_inset_inline) @compileError("CSSPositionTryDescriptorsImpl declares no set_inset_inline: CSSPositionTryDescriptors.inset-inline is not implemented");
        try CSSPositionTryDescriptorsImpl.set_inset_inline(instance, value);
    }

    pub fn get_inset_inline_start(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_inset_inline_start) @compileError("CSSPositionTryDescriptorsImpl declares no get_inset_inline_start: CSSPositionTryDescriptors.inset-inline-start is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_inset_inline_start(instance);
    }

    pub fn set_inset_inline_start(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_inset_inline_start) @compileError("CSSPositionTryDescriptorsImpl declares no set_inset_inline_start: CSSPositionTryDescriptors.inset-inline-start is not implemented");
        try CSSPositionTryDescriptorsImpl.set_inset_inline_start(instance, value);
    }

    pub fn get_inset_inline_end(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_inset_inline_end) @compileError("CSSPositionTryDescriptorsImpl declares no get_inset_inline_end: CSSPositionTryDescriptors.inset-inline-end is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_inset_inline_end(instance);
    }

    pub fn set_inset_inline_end(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_inset_inline_end) @compileError("CSSPositionTryDescriptorsImpl declares no set_inset_inline_end: CSSPositionTryDescriptors.inset-inline-end is not implemented");
        try CSSPositionTryDescriptorsImpl.set_inset_inline_end(instance, value);
    }

    pub fn get_width(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_width) @compileError("CSSPositionTryDescriptorsImpl declares no get_width: CSSPositionTryDescriptors.width is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_width(instance);
    }

    pub fn set_width(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_width) @compileError("CSSPositionTryDescriptorsImpl declares no set_width: CSSPositionTryDescriptors.width is not implemented");
        try CSSPositionTryDescriptorsImpl.set_width(instance, value);
    }

    pub fn get_minWidth(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_minWidth) @compileError("CSSPositionTryDescriptorsImpl declares no get_minWidth: CSSPositionTryDescriptors.minWidth is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_minWidth(instance);
    }

    pub fn set_minWidth(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_minWidth) @compileError("CSSPositionTryDescriptorsImpl declares no set_minWidth: CSSPositionTryDescriptors.minWidth is not implemented");
        try CSSPositionTryDescriptorsImpl.set_minWidth(instance, value);
    }

    pub fn get_maxWidth(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_maxWidth) @compileError("CSSPositionTryDescriptorsImpl declares no get_maxWidth: CSSPositionTryDescriptors.maxWidth is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_maxWidth(instance);
    }

    pub fn set_maxWidth(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_maxWidth) @compileError("CSSPositionTryDescriptorsImpl declares no set_maxWidth: CSSPositionTryDescriptors.maxWidth is not implemented");
        try CSSPositionTryDescriptorsImpl.set_maxWidth(instance, value);
    }

    pub fn get_height(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_height) @compileError("CSSPositionTryDescriptorsImpl declares no get_height: CSSPositionTryDescriptors.height is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_height(instance);
    }

    pub fn set_height(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_height) @compileError("CSSPositionTryDescriptorsImpl declares no set_height: CSSPositionTryDescriptors.height is not implemented");
        try CSSPositionTryDescriptorsImpl.set_height(instance, value);
    }

    pub fn get_minHeight(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_minHeight) @compileError("CSSPositionTryDescriptorsImpl declares no get_minHeight: CSSPositionTryDescriptors.minHeight is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_minHeight(instance);
    }

    pub fn set_minHeight(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_minHeight) @compileError("CSSPositionTryDescriptorsImpl declares no set_minHeight: CSSPositionTryDescriptors.minHeight is not implemented");
        try CSSPositionTryDescriptorsImpl.set_minHeight(instance, value);
    }

    pub fn get_maxHeight(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_maxHeight) @compileError("CSSPositionTryDescriptorsImpl declares no get_maxHeight: CSSPositionTryDescriptors.maxHeight is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_maxHeight(instance);
    }

    pub fn set_maxHeight(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_maxHeight) @compileError("CSSPositionTryDescriptorsImpl declares no set_maxHeight: CSSPositionTryDescriptors.maxHeight is not implemented");
        try CSSPositionTryDescriptorsImpl.set_maxHeight(instance, value);
    }

    pub fn get_blockSize(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_blockSize) @compileError("CSSPositionTryDescriptorsImpl declares no get_blockSize: CSSPositionTryDescriptors.blockSize is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_blockSize(instance);
    }

    pub fn set_blockSize(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_blockSize) @compileError("CSSPositionTryDescriptorsImpl declares no set_blockSize: CSSPositionTryDescriptors.blockSize is not implemented");
        try CSSPositionTryDescriptorsImpl.set_blockSize(instance, value);
    }

    pub fn get_minBlockSize(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_minBlockSize) @compileError("CSSPositionTryDescriptorsImpl declares no get_minBlockSize: CSSPositionTryDescriptors.minBlockSize is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_minBlockSize(instance);
    }

    pub fn set_minBlockSize(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_minBlockSize) @compileError("CSSPositionTryDescriptorsImpl declares no set_minBlockSize: CSSPositionTryDescriptors.minBlockSize is not implemented");
        try CSSPositionTryDescriptorsImpl.set_minBlockSize(instance, value);
    }

    pub fn get_maxBlockSize(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_maxBlockSize) @compileError("CSSPositionTryDescriptorsImpl declares no get_maxBlockSize: CSSPositionTryDescriptors.maxBlockSize is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_maxBlockSize(instance);
    }

    pub fn set_maxBlockSize(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_maxBlockSize) @compileError("CSSPositionTryDescriptorsImpl declares no set_maxBlockSize: CSSPositionTryDescriptors.maxBlockSize is not implemented");
        try CSSPositionTryDescriptorsImpl.set_maxBlockSize(instance, value);
    }

    pub fn get_inlineSize(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_inlineSize) @compileError("CSSPositionTryDescriptorsImpl declares no get_inlineSize: CSSPositionTryDescriptors.inlineSize is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_inlineSize(instance);
    }

    pub fn set_inlineSize(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_inlineSize) @compileError("CSSPositionTryDescriptorsImpl declares no set_inlineSize: CSSPositionTryDescriptors.inlineSize is not implemented");
        try CSSPositionTryDescriptorsImpl.set_inlineSize(instance, value);
    }

    pub fn get_minInlineSize(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_minInlineSize) @compileError("CSSPositionTryDescriptorsImpl declares no get_minInlineSize: CSSPositionTryDescriptors.minInlineSize is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_minInlineSize(instance);
    }

    pub fn set_minInlineSize(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_minInlineSize) @compileError("CSSPositionTryDescriptorsImpl declares no set_minInlineSize: CSSPositionTryDescriptors.minInlineSize is not implemented");
        try CSSPositionTryDescriptorsImpl.set_minInlineSize(instance, value);
    }

    pub fn get_maxInlineSize(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_maxInlineSize) @compileError("CSSPositionTryDescriptorsImpl declares no get_maxInlineSize: CSSPositionTryDescriptors.maxInlineSize is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_maxInlineSize(instance);
    }

    pub fn set_maxInlineSize(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_maxInlineSize) @compileError("CSSPositionTryDescriptorsImpl declares no set_maxInlineSize: CSSPositionTryDescriptors.maxInlineSize is not implemented");
        try CSSPositionTryDescriptorsImpl.set_maxInlineSize(instance, value);
    }

    pub fn get_min_width(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_min_width) @compileError("CSSPositionTryDescriptorsImpl declares no get_min_width: CSSPositionTryDescriptors.min-width is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_min_width(instance);
    }

    pub fn set_min_width(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_min_width) @compileError("CSSPositionTryDescriptorsImpl declares no set_min_width: CSSPositionTryDescriptors.min-width is not implemented");
        try CSSPositionTryDescriptorsImpl.set_min_width(instance, value);
    }

    pub fn get_max_width(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_max_width) @compileError("CSSPositionTryDescriptorsImpl declares no get_max_width: CSSPositionTryDescriptors.max-width is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_max_width(instance);
    }

    pub fn set_max_width(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_max_width) @compileError("CSSPositionTryDescriptorsImpl declares no set_max_width: CSSPositionTryDescriptors.max-width is not implemented");
        try CSSPositionTryDescriptorsImpl.set_max_width(instance, value);
    }

    pub fn get_min_height(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_min_height) @compileError("CSSPositionTryDescriptorsImpl declares no get_min_height: CSSPositionTryDescriptors.min-height is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_min_height(instance);
    }

    pub fn set_min_height(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_min_height) @compileError("CSSPositionTryDescriptorsImpl declares no set_min_height: CSSPositionTryDescriptors.min-height is not implemented");
        try CSSPositionTryDescriptorsImpl.set_min_height(instance, value);
    }

    pub fn get_max_height(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_max_height) @compileError("CSSPositionTryDescriptorsImpl declares no get_max_height: CSSPositionTryDescriptors.max-height is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_max_height(instance);
    }

    pub fn set_max_height(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_max_height) @compileError("CSSPositionTryDescriptorsImpl declares no set_max_height: CSSPositionTryDescriptors.max-height is not implemented");
        try CSSPositionTryDescriptorsImpl.set_max_height(instance, value);
    }

    pub fn get_block_size(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_block_size) @compileError("CSSPositionTryDescriptorsImpl declares no get_block_size: CSSPositionTryDescriptors.block-size is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_block_size(instance);
    }

    pub fn set_block_size(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_block_size) @compileError("CSSPositionTryDescriptorsImpl declares no set_block_size: CSSPositionTryDescriptors.block-size is not implemented");
        try CSSPositionTryDescriptorsImpl.set_block_size(instance, value);
    }

    pub fn get_min_block_size(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_min_block_size) @compileError("CSSPositionTryDescriptorsImpl declares no get_min_block_size: CSSPositionTryDescriptors.min-block-size is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_min_block_size(instance);
    }

    pub fn set_min_block_size(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_min_block_size) @compileError("CSSPositionTryDescriptorsImpl declares no set_min_block_size: CSSPositionTryDescriptors.min-block-size is not implemented");
        try CSSPositionTryDescriptorsImpl.set_min_block_size(instance, value);
    }

    pub fn get_max_block_size(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_max_block_size) @compileError("CSSPositionTryDescriptorsImpl declares no get_max_block_size: CSSPositionTryDescriptors.max-block-size is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_max_block_size(instance);
    }

    pub fn set_max_block_size(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_max_block_size) @compileError("CSSPositionTryDescriptorsImpl declares no set_max_block_size: CSSPositionTryDescriptors.max-block-size is not implemented");
        try CSSPositionTryDescriptorsImpl.set_max_block_size(instance, value);
    }

    pub fn get_inline_size(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_inline_size) @compileError("CSSPositionTryDescriptorsImpl declares no get_inline_size: CSSPositionTryDescriptors.inline-size is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_inline_size(instance);
    }

    pub fn set_inline_size(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_inline_size) @compileError("CSSPositionTryDescriptorsImpl declares no set_inline_size: CSSPositionTryDescriptors.inline-size is not implemented");
        try CSSPositionTryDescriptorsImpl.set_inline_size(instance, value);
    }

    pub fn get_min_inline_size(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_min_inline_size) @compileError("CSSPositionTryDescriptorsImpl declares no get_min_inline_size: CSSPositionTryDescriptors.min-inline-size is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_min_inline_size(instance);
    }

    pub fn set_min_inline_size(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_min_inline_size) @compileError("CSSPositionTryDescriptorsImpl declares no set_min_inline_size: CSSPositionTryDescriptors.min-inline-size is not implemented");
        try CSSPositionTryDescriptorsImpl.set_min_inline_size(instance, value);
    }

    pub fn get_max_inline_size(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_max_inline_size) @compileError("CSSPositionTryDescriptorsImpl declares no get_max_inline_size: CSSPositionTryDescriptors.max-inline-size is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_max_inline_size(instance);
    }

    pub fn set_max_inline_size(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_max_inline_size) @compileError("CSSPositionTryDescriptorsImpl declares no set_max_inline_size: CSSPositionTryDescriptors.max-inline-size is not implemented");
        try CSSPositionTryDescriptorsImpl.set_max_inline_size(instance, value);
    }

    pub fn get_placeSelf(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_placeSelf) @compileError("CSSPositionTryDescriptorsImpl declares no get_placeSelf: CSSPositionTryDescriptors.placeSelf is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_placeSelf(instance);
    }

    pub fn set_placeSelf(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_placeSelf) @compileError("CSSPositionTryDescriptorsImpl declares no set_placeSelf: CSSPositionTryDescriptors.placeSelf is not implemented");
        try CSSPositionTryDescriptorsImpl.set_placeSelf(instance, value);
    }

    pub fn get_alignSelf(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_alignSelf) @compileError("CSSPositionTryDescriptorsImpl declares no get_alignSelf: CSSPositionTryDescriptors.alignSelf is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_alignSelf(instance);
    }

    pub fn set_alignSelf(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_alignSelf) @compileError("CSSPositionTryDescriptorsImpl declares no set_alignSelf: CSSPositionTryDescriptors.alignSelf is not implemented");
        try CSSPositionTryDescriptorsImpl.set_alignSelf(instance, value);
    }

    pub fn get_justifySelf(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_justifySelf) @compileError("CSSPositionTryDescriptorsImpl declares no get_justifySelf: CSSPositionTryDescriptors.justifySelf is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_justifySelf(instance);
    }

    pub fn set_justifySelf(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_justifySelf) @compileError("CSSPositionTryDescriptorsImpl declares no set_justifySelf: CSSPositionTryDescriptors.justifySelf is not implemented");
        try CSSPositionTryDescriptorsImpl.set_justifySelf(instance, value);
    }

    pub fn get_place_self(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_place_self) @compileError("CSSPositionTryDescriptorsImpl declares no get_place_self: CSSPositionTryDescriptors.place-self is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_place_self(instance);
    }

    pub fn set_place_self(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_place_self) @compileError("CSSPositionTryDescriptorsImpl declares no set_place_self: CSSPositionTryDescriptors.place-self is not implemented");
        try CSSPositionTryDescriptorsImpl.set_place_self(instance, value);
    }

    pub fn get_align_self(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_align_self) @compileError("CSSPositionTryDescriptorsImpl declares no get_align_self: CSSPositionTryDescriptors.align-self is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_align_self(instance);
    }

    pub fn set_align_self(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_align_self) @compileError("CSSPositionTryDescriptorsImpl declares no set_align_self: CSSPositionTryDescriptors.align-self is not implemented");
        try CSSPositionTryDescriptorsImpl.set_align_self(instance, value);
    }

    pub fn get_justify_self(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_justify_self) @compileError("CSSPositionTryDescriptorsImpl declares no get_justify_self: CSSPositionTryDescriptors.justify-self is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_justify_self(instance);
    }

    pub fn set_justify_self(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_justify_self) @compileError("CSSPositionTryDescriptorsImpl declares no set_justify_self: CSSPositionTryDescriptors.justify-self is not implemented");
        try CSSPositionTryDescriptorsImpl.set_justify_self(instance, value);
    }

    pub fn get_positionAnchor(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_positionAnchor) @compileError("CSSPositionTryDescriptorsImpl declares no get_positionAnchor: CSSPositionTryDescriptors.positionAnchor is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_positionAnchor(instance);
    }

    pub fn set_positionAnchor(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_positionAnchor) @compileError("CSSPositionTryDescriptorsImpl declares no set_positionAnchor: CSSPositionTryDescriptors.positionAnchor is not implemented");
        try CSSPositionTryDescriptorsImpl.set_positionAnchor(instance, value);
    }

    pub fn get_position_anchor(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_position_anchor) @compileError("CSSPositionTryDescriptorsImpl declares no get_position_anchor: CSSPositionTryDescriptors.position-anchor is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_position_anchor(instance);
    }

    pub fn set_position_anchor(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_position_anchor) @compileError("CSSPositionTryDescriptorsImpl declares no set_position_anchor: CSSPositionTryDescriptors.position-anchor is not implemented");
        try CSSPositionTryDescriptorsImpl.set_position_anchor(instance, value);
    }

    pub fn get_positionArea(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_positionArea) @compileError("CSSPositionTryDescriptorsImpl declares no get_positionArea: CSSPositionTryDescriptors.positionArea is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_positionArea(instance);
    }

    pub fn set_positionArea(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_positionArea) @compileError("CSSPositionTryDescriptorsImpl declares no set_positionArea: CSSPositionTryDescriptors.positionArea is not implemented");
        try CSSPositionTryDescriptorsImpl.set_positionArea(instance, value);
    }

    pub fn get_position_area(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_position_area) @compileError("CSSPositionTryDescriptorsImpl declares no get_position_area: CSSPositionTryDescriptors.position-area is not implemented");
        return try CSSPositionTryDescriptorsImpl.get_position_area(instance);
    }

    pub fn set_position_area(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_position_area) @compileError("CSSPositionTryDescriptorsImpl declares no set_position_area: CSSPositionTryDescriptors.position-area is not implemented");
        try CSSPositionTryDescriptorsImpl.set_position_area(instance, value);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_margin = @hasDecl(CSSPositionTryDescriptorsImpl, "get_margin"),
        .set_margin = @hasDecl(CSSPositionTryDescriptorsImpl, "set_margin"),
        .get_marginTop = @hasDecl(CSSPositionTryDescriptorsImpl, "get_marginTop"),
        .set_marginTop = @hasDecl(CSSPositionTryDescriptorsImpl, "set_marginTop"),
        .get_marginRight = @hasDecl(CSSPositionTryDescriptorsImpl, "get_marginRight"),
        .set_marginRight = @hasDecl(CSSPositionTryDescriptorsImpl, "set_marginRight"),
        .get_marginBottom = @hasDecl(CSSPositionTryDescriptorsImpl, "get_marginBottom"),
        .set_marginBottom = @hasDecl(CSSPositionTryDescriptorsImpl, "set_marginBottom"),
        .get_marginLeft = @hasDecl(CSSPositionTryDescriptorsImpl, "get_marginLeft"),
        .set_marginLeft = @hasDecl(CSSPositionTryDescriptorsImpl, "set_marginLeft"),
        .get_marginBlock = @hasDecl(CSSPositionTryDescriptorsImpl, "get_marginBlock"),
        .set_marginBlock = @hasDecl(CSSPositionTryDescriptorsImpl, "set_marginBlock"),
        .get_marginBlockStart = @hasDecl(CSSPositionTryDescriptorsImpl, "get_marginBlockStart"),
        .set_marginBlockStart = @hasDecl(CSSPositionTryDescriptorsImpl, "set_marginBlockStart"),
        .get_marginBlockEnd = @hasDecl(CSSPositionTryDescriptorsImpl, "get_marginBlockEnd"),
        .set_marginBlockEnd = @hasDecl(CSSPositionTryDescriptorsImpl, "set_marginBlockEnd"),
        .get_marginInline = @hasDecl(CSSPositionTryDescriptorsImpl, "get_marginInline"),
        .set_marginInline = @hasDecl(CSSPositionTryDescriptorsImpl, "set_marginInline"),
        .get_marginInlineStart = @hasDecl(CSSPositionTryDescriptorsImpl, "get_marginInlineStart"),
        .set_marginInlineStart = @hasDecl(CSSPositionTryDescriptorsImpl, "set_marginInlineStart"),
        .get_marginInlineEnd = @hasDecl(CSSPositionTryDescriptorsImpl, "get_marginInlineEnd"),
        .set_marginInlineEnd = @hasDecl(CSSPositionTryDescriptorsImpl, "set_marginInlineEnd"),
        .get_margin_top = @hasDecl(CSSPositionTryDescriptorsImpl, "get_margin_top"),
        .set_margin_top = @hasDecl(CSSPositionTryDescriptorsImpl, "set_margin_top"),
        .get_margin_right = @hasDecl(CSSPositionTryDescriptorsImpl, "get_margin_right"),
        .set_margin_right = @hasDecl(CSSPositionTryDescriptorsImpl, "set_margin_right"),
        .get_margin_bottom = @hasDecl(CSSPositionTryDescriptorsImpl, "get_margin_bottom"),
        .set_margin_bottom = @hasDecl(CSSPositionTryDescriptorsImpl, "set_margin_bottom"),
        .get_margin_left = @hasDecl(CSSPositionTryDescriptorsImpl, "get_margin_left"),
        .set_margin_left = @hasDecl(CSSPositionTryDescriptorsImpl, "set_margin_left"),
        .get_margin_block = @hasDecl(CSSPositionTryDescriptorsImpl, "get_margin_block"),
        .set_margin_block = @hasDecl(CSSPositionTryDescriptorsImpl, "set_margin_block"),
        .get_margin_block_start = @hasDecl(CSSPositionTryDescriptorsImpl, "get_margin_block_start"),
        .set_margin_block_start = @hasDecl(CSSPositionTryDescriptorsImpl, "set_margin_block_start"),
        .get_margin_block_end = @hasDecl(CSSPositionTryDescriptorsImpl, "get_margin_block_end"),
        .set_margin_block_end = @hasDecl(CSSPositionTryDescriptorsImpl, "set_margin_block_end"),
        .get_margin_inline = @hasDecl(CSSPositionTryDescriptorsImpl, "get_margin_inline"),
        .set_margin_inline = @hasDecl(CSSPositionTryDescriptorsImpl, "set_margin_inline"),
        .get_margin_inline_start = @hasDecl(CSSPositionTryDescriptorsImpl, "get_margin_inline_start"),
        .set_margin_inline_start = @hasDecl(CSSPositionTryDescriptorsImpl, "set_margin_inline_start"),
        .get_margin_inline_end = @hasDecl(CSSPositionTryDescriptorsImpl, "get_margin_inline_end"),
        .set_margin_inline_end = @hasDecl(CSSPositionTryDescriptorsImpl, "set_margin_inline_end"),
        .get_inset = @hasDecl(CSSPositionTryDescriptorsImpl, "get_inset"),
        .set_inset = @hasDecl(CSSPositionTryDescriptorsImpl, "set_inset"),
        .get_insetBlock = @hasDecl(CSSPositionTryDescriptorsImpl, "get_insetBlock"),
        .set_insetBlock = @hasDecl(CSSPositionTryDescriptorsImpl, "set_insetBlock"),
        .get_insetBlockStart = @hasDecl(CSSPositionTryDescriptorsImpl, "get_insetBlockStart"),
        .set_insetBlockStart = @hasDecl(CSSPositionTryDescriptorsImpl, "set_insetBlockStart"),
        .get_insetBlockEnd = @hasDecl(CSSPositionTryDescriptorsImpl, "get_insetBlockEnd"),
        .set_insetBlockEnd = @hasDecl(CSSPositionTryDescriptorsImpl, "set_insetBlockEnd"),
        .get_insetInline = @hasDecl(CSSPositionTryDescriptorsImpl, "get_insetInline"),
        .set_insetInline = @hasDecl(CSSPositionTryDescriptorsImpl, "set_insetInline"),
        .get_insetInlineStart = @hasDecl(CSSPositionTryDescriptorsImpl, "get_insetInlineStart"),
        .set_insetInlineStart = @hasDecl(CSSPositionTryDescriptorsImpl, "set_insetInlineStart"),
        .get_insetInlineEnd = @hasDecl(CSSPositionTryDescriptorsImpl, "get_insetInlineEnd"),
        .set_insetInlineEnd = @hasDecl(CSSPositionTryDescriptorsImpl, "set_insetInlineEnd"),
        .get_top = @hasDecl(CSSPositionTryDescriptorsImpl, "get_top"),
        .set_top = @hasDecl(CSSPositionTryDescriptorsImpl, "set_top"),
        .get_left = @hasDecl(CSSPositionTryDescriptorsImpl, "get_left"),
        .set_left = @hasDecl(CSSPositionTryDescriptorsImpl, "set_left"),
        .get_right = @hasDecl(CSSPositionTryDescriptorsImpl, "get_right"),
        .set_right = @hasDecl(CSSPositionTryDescriptorsImpl, "set_right"),
        .get_bottom = @hasDecl(CSSPositionTryDescriptorsImpl, "get_bottom"),
        .set_bottom = @hasDecl(CSSPositionTryDescriptorsImpl, "set_bottom"),
        .get_inset_block = @hasDecl(CSSPositionTryDescriptorsImpl, "get_inset_block"),
        .set_inset_block = @hasDecl(CSSPositionTryDescriptorsImpl, "set_inset_block"),
        .get_inset_block_start = @hasDecl(CSSPositionTryDescriptorsImpl, "get_inset_block_start"),
        .set_inset_block_start = @hasDecl(CSSPositionTryDescriptorsImpl, "set_inset_block_start"),
        .get_inset_block_end = @hasDecl(CSSPositionTryDescriptorsImpl, "get_inset_block_end"),
        .set_inset_block_end = @hasDecl(CSSPositionTryDescriptorsImpl, "set_inset_block_end"),
        .get_inset_inline = @hasDecl(CSSPositionTryDescriptorsImpl, "get_inset_inline"),
        .set_inset_inline = @hasDecl(CSSPositionTryDescriptorsImpl, "set_inset_inline"),
        .get_inset_inline_start = @hasDecl(CSSPositionTryDescriptorsImpl, "get_inset_inline_start"),
        .set_inset_inline_start = @hasDecl(CSSPositionTryDescriptorsImpl, "set_inset_inline_start"),
        .get_inset_inline_end = @hasDecl(CSSPositionTryDescriptorsImpl, "get_inset_inline_end"),
        .set_inset_inline_end = @hasDecl(CSSPositionTryDescriptorsImpl, "set_inset_inline_end"),
        .get_width = @hasDecl(CSSPositionTryDescriptorsImpl, "get_width"),
        .set_width = @hasDecl(CSSPositionTryDescriptorsImpl, "set_width"),
        .get_minWidth = @hasDecl(CSSPositionTryDescriptorsImpl, "get_minWidth"),
        .set_minWidth = @hasDecl(CSSPositionTryDescriptorsImpl, "set_minWidth"),
        .get_maxWidth = @hasDecl(CSSPositionTryDescriptorsImpl, "get_maxWidth"),
        .set_maxWidth = @hasDecl(CSSPositionTryDescriptorsImpl, "set_maxWidth"),
        .get_height = @hasDecl(CSSPositionTryDescriptorsImpl, "get_height"),
        .set_height = @hasDecl(CSSPositionTryDescriptorsImpl, "set_height"),
        .get_minHeight = @hasDecl(CSSPositionTryDescriptorsImpl, "get_minHeight"),
        .set_minHeight = @hasDecl(CSSPositionTryDescriptorsImpl, "set_minHeight"),
        .get_maxHeight = @hasDecl(CSSPositionTryDescriptorsImpl, "get_maxHeight"),
        .set_maxHeight = @hasDecl(CSSPositionTryDescriptorsImpl, "set_maxHeight"),
        .get_blockSize = @hasDecl(CSSPositionTryDescriptorsImpl, "get_blockSize"),
        .set_blockSize = @hasDecl(CSSPositionTryDescriptorsImpl, "set_blockSize"),
        .get_minBlockSize = @hasDecl(CSSPositionTryDescriptorsImpl, "get_minBlockSize"),
        .set_minBlockSize = @hasDecl(CSSPositionTryDescriptorsImpl, "set_minBlockSize"),
        .get_maxBlockSize = @hasDecl(CSSPositionTryDescriptorsImpl, "get_maxBlockSize"),
        .set_maxBlockSize = @hasDecl(CSSPositionTryDescriptorsImpl, "set_maxBlockSize"),
        .get_inlineSize = @hasDecl(CSSPositionTryDescriptorsImpl, "get_inlineSize"),
        .set_inlineSize = @hasDecl(CSSPositionTryDescriptorsImpl, "set_inlineSize"),
        .get_minInlineSize = @hasDecl(CSSPositionTryDescriptorsImpl, "get_minInlineSize"),
        .set_minInlineSize = @hasDecl(CSSPositionTryDescriptorsImpl, "set_minInlineSize"),
        .get_maxInlineSize = @hasDecl(CSSPositionTryDescriptorsImpl, "get_maxInlineSize"),
        .set_maxInlineSize = @hasDecl(CSSPositionTryDescriptorsImpl, "set_maxInlineSize"),
        .get_min_width = @hasDecl(CSSPositionTryDescriptorsImpl, "get_min_width"),
        .set_min_width = @hasDecl(CSSPositionTryDescriptorsImpl, "set_min_width"),
        .get_max_width = @hasDecl(CSSPositionTryDescriptorsImpl, "get_max_width"),
        .set_max_width = @hasDecl(CSSPositionTryDescriptorsImpl, "set_max_width"),
        .get_min_height = @hasDecl(CSSPositionTryDescriptorsImpl, "get_min_height"),
        .set_min_height = @hasDecl(CSSPositionTryDescriptorsImpl, "set_min_height"),
        .get_max_height = @hasDecl(CSSPositionTryDescriptorsImpl, "get_max_height"),
        .set_max_height = @hasDecl(CSSPositionTryDescriptorsImpl, "set_max_height"),
        .get_block_size = @hasDecl(CSSPositionTryDescriptorsImpl, "get_block_size"),
        .set_block_size = @hasDecl(CSSPositionTryDescriptorsImpl, "set_block_size"),
        .get_min_block_size = @hasDecl(CSSPositionTryDescriptorsImpl, "get_min_block_size"),
        .set_min_block_size = @hasDecl(CSSPositionTryDescriptorsImpl, "set_min_block_size"),
        .get_max_block_size = @hasDecl(CSSPositionTryDescriptorsImpl, "get_max_block_size"),
        .set_max_block_size = @hasDecl(CSSPositionTryDescriptorsImpl, "set_max_block_size"),
        .get_inline_size = @hasDecl(CSSPositionTryDescriptorsImpl, "get_inline_size"),
        .set_inline_size = @hasDecl(CSSPositionTryDescriptorsImpl, "set_inline_size"),
        .get_min_inline_size = @hasDecl(CSSPositionTryDescriptorsImpl, "get_min_inline_size"),
        .set_min_inline_size = @hasDecl(CSSPositionTryDescriptorsImpl, "set_min_inline_size"),
        .get_max_inline_size = @hasDecl(CSSPositionTryDescriptorsImpl, "get_max_inline_size"),
        .set_max_inline_size = @hasDecl(CSSPositionTryDescriptorsImpl, "set_max_inline_size"),
        .get_placeSelf = @hasDecl(CSSPositionTryDescriptorsImpl, "get_placeSelf"),
        .set_placeSelf = @hasDecl(CSSPositionTryDescriptorsImpl, "set_placeSelf"),
        .get_alignSelf = @hasDecl(CSSPositionTryDescriptorsImpl, "get_alignSelf"),
        .set_alignSelf = @hasDecl(CSSPositionTryDescriptorsImpl, "set_alignSelf"),
        .get_justifySelf = @hasDecl(CSSPositionTryDescriptorsImpl, "get_justifySelf"),
        .set_justifySelf = @hasDecl(CSSPositionTryDescriptorsImpl, "set_justifySelf"),
        .get_place_self = @hasDecl(CSSPositionTryDescriptorsImpl, "get_place_self"),
        .set_place_self = @hasDecl(CSSPositionTryDescriptorsImpl, "set_place_self"),
        .get_align_self = @hasDecl(CSSPositionTryDescriptorsImpl, "get_align_self"),
        .set_align_self = @hasDecl(CSSPositionTryDescriptorsImpl, "set_align_self"),
        .get_justify_self = @hasDecl(CSSPositionTryDescriptorsImpl, "get_justify_self"),
        .set_justify_self = @hasDecl(CSSPositionTryDescriptorsImpl, "set_justify_self"),
        .get_positionAnchor = @hasDecl(CSSPositionTryDescriptorsImpl, "get_positionAnchor"),
        .set_positionAnchor = @hasDecl(CSSPositionTryDescriptorsImpl, "set_positionAnchor"),
        .get_position_anchor = @hasDecl(CSSPositionTryDescriptorsImpl, "get_position_anchor"),
        .set_position_anchor = @hasDecl(CSSPositionTryDescriptorsImpl, "set_position_anchor"),
        .get_positionArea = @hasDecl(CSSPositionTryDescriptorsImpl, "get_positionArea"),
        .set_positionArea = @hasDecl(CSSPositionTryDescriptorsImpl, "set_positionArea"),
        .get_position_area = @hasDecl(CSSPositionTryDescriptorsImpl, "get_position_area"),
        .set_position_area = @hasDecl(CSSPositionTryDescriptorsImpl, "set_position_area"),
    };

    pub const call_item = CSSStyleDeclaration.call_item;

    pub const get_length = CSSStyleDeclaration.get_length;
};
