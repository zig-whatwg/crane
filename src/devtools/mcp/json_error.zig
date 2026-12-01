//! JSON.parse's SyntaxError messages, as V8 writes them (lane mcp4, queue
//! item 37). chrome-devtools-mcp v1.13.0 parses two of its tools' string
//! parameters with JSON.parse under Node - execute_3p_developer_tool's
//! `params` (jsonObjectTransform, src/tools/ToolDefinition.ts) and emulate's
//! `extraHttpHeaders` (headerStringTransform, src/tools/emulation.ts) - and
//! answers a malformed one with the SyntaxError's message. Crane's MCP
//! server parses with std.json, so this module finds the first error the way
//! V8's JsonParser does and writes V8's message for it.
//!
//! Translated from V8 13.6.233.10 (the V8 of Node 24, which runs the
//! reference server): src/json/json-parser.cc - JsonParser's
//! ParseJson, ParseJsonValueRecursive, ParseJsonObject, ParseJsonArray,
//! ScanLiteral, ParseJsonNumberAsDoubleOrSmi, ScanJsonString,
//! ScanUnicodeCharacter, ReportUnexpectedCharacter, ReportUnexpectedToken,
//! LookUpErrorMessageForJsonToken, GetErrorMessageWithEllipses,
//! IsSpecialString, CalculateFileLocation, and the one-character token and
//! scan-flag tables - and src/common/message-template.h (the JsonParse*
//! templates). Copyright 2016 the V8 project authors; BSD-3-Clause, notice
//! in THIRD_PARTY_NOTICES.md. https://github.com/v8/v8/blob/13.6.233.10/src/json/json-parser.cc
//!
//! Only the error path is kept: values are checked, never built. V8 parses
//! deep nesting iteratively once its stack check trips (ParseJsonValue);
//! this translation is iterative throughout, with the same error points.
//! Positions, columns and the context excerpt count UTF-16 code units, as
//! the JavaScript string V8 parses does.

const std = @import("std");
const Allocator = std.mem.Allocator;

/// V8's JSON.parse(text) SyntaxError message for `text` (UTF-8, as the
/// MCP argument arrived), or null when JSON.parse would accept it.
pub fn parseError(arena: Allocator, text: []const u8) Allocator.Error!?[]const u8 {
    _ = .{ arena, text };
    // TODO(mcp4): red stub - the V8 JsonParser translation lands next.
    return null;
}
