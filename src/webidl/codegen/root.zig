//! WebIDL Code Generator Root Module
//!
//! This module exports all code generation functionality.

pub const config = @import("config.zig");
pub const cli = @import("cli.zig");
pub const drift = @import("drift.zig");
/// GH #216: which impl functions are whole-body NotImplemented stubs.
pub const stubs = @import("stubs.zig");
pub const format = @import("format.zig");
pub const types = @import("types.zig");
pub const parser = @import("parser.zig");
pub const idl_parser = @import("idl_parser.zig");
pub const idl_scanner = @import("idl_scanner.zig");
pub const lexer = @import("lexer.zig");
pub const writer = @import("writer.zig");
pub const files = @import("files.zig");
pub const refs = @import("refs.zig");
pub const extattr = @import("extattr.zig");
pub const reflect = @import("reflect.zig");
pub const generator = @import("generator.zig");
pub const ir = @import("ir.zig");
pub const type_registry = @import("type_registry.zig");
pub const pipeline = @import("pipeline.zig");
pub const argument_unions = @import("argument_unions.zig");
pub const callback_returns = @import("callback_returns.zig");
pub const setlike = @import("setlike.zig");
pub const maplike = @import("maplike.zig");
pub const duplicates = @import("duplicates.zig");
pub const member_overrides = @import("member_overrides.zig");
pub const member_removals = @import("member_removals.zig");
pub const include_removals = @import("include_removals.zig");
pub const alias_removals = @import("alias_removals.zig");
pub const interface_object_removals = @import("interface_object_removals.zig");
/// GitHub #601: which IDL files define testing APIs (the TestUtils Standard).
pub const testing_specs = @import("testing_specs.zig");
pub const adapter = @import("adapter.zig");
pub const overload = @import("overload.zig");
pub const special_operations = @import("special_operations.zig");
pub const property_classifier = @import("property_classifier.zig");
// v8_bindings removed - will be replaced by proper JS bindings system (epic webidl-gbjt)

// Re-export commonly used functions
pub const generateInterface = generator.generateInterface;
pub const generateFromFile = generator.generateFromFile;
pub const generateFromDirectory = generator.generateFromDirectory;

// Multi-stage pipeline
pub const processDirectory = pipeline.processDirectory;
pub const processSources = pipeline.processSources;

test {
    const std = @import("std");
    std.testing.refAllDecls(@This());
}
