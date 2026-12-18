//! CSS Custom Functions and Mixins 1: custom functions (`@function`).
//!
//! Spec: https://drafts.csswg.org/css-mixins-1/#defining-custom-functions
const std = @import("std");
const syntax = @import("syntax_definitions.zig");
const custom_properties = @import("custom_properties.zig");
const properties = @import("properties.zig");
const Allocator = std.mem.Allocator;

/// §2.1: one function parameter.
pub const Parameter = struct {
    name: []u8,
    type: syntax.Definition,
    default: ?custom_properties.Specified = null,

    pub fn serializeDefault(self: *const Parameter, out: *std.ArrayList(u8), allocator: Allocator) Allocator.Error!bool {
        _ = self;
        _ = out;
        _ = allocator;
        return false;
    }
};

/// §2.1: a custom function's definition, from its rule's prelude.
pub const Definition = struct {
    allocator: Allocator,
    refs: u32 = 1,
    name: []u8,
    parameters: []Parameter,
    return_type: syntax.Definition,

    // TODO(mix1): the prelude parser.
    pub fn parse(options: properties.ParseOptions, prelude: []const u8) Allocator.Error!?*Definition {
        _ = options;
        _ = prelude;
        return null;
    }

    pub fn unref(self: *Definition) void {
        _ = self;
    }

    pub fn serializePrelude(self: *const Definition, out: *std.ArrayList(u8), allocator: Allocator) Allocator.Error!void {
        _ = self;
        _ = out;
        _ = allocator;
    }
};

pub fn serializeSyntax(definition: *const syntax.Definition, out: *std.ArrayList(u8), allocator: Allocator) Allocator.Error!void {
    _ = definition;
    _ = out;
    _ = allocator;
}
