//! ajv 6's validation error text (lane mcp4, [ruling mcp4-4]):
//! chrome-devtools-mcp v1.13.0's execute_3p_developer_tool checks a page
//! tool's params with its bundled ajv 6.15.0 (`new ajv().compile(
//! tool.inputSchema)`, then `errorsText(validate.errors)`;
//! src/tools/thirdPartyDeveloper.ts), so a failing check answers in ajv's
//! words, not zod's (validate.zig).
//!
//! Translated from ajv 6.15.0 (https://github.com/ajv-validator/ajv, tag
//! v6.15.0, Copyright (c) 2015-2017 Evgeny Poberezkin, MIT;
//! THIRD_PARTY_NOTICES.md): lib/compile/rules.js (the keyword groups and
//! their order), lib/dotjs/validate.jst (the type check: up front, or at
//! its group when the group has keywords; a $ref alone), lib/dotjs/
//! {_limit, _limitItems, _limitLength, _limitProperties, multipleOf, items,
//! contains, uniqueItems, required, dependencies, properties, const, enum,
//! not, anyOf, oneOf, allOf, if, ref}.jst, lib/compile/util.js
//! (checkDataType, getProperty, escapeQuotes, schemaHasRules, ucs2length)
//! and lib/ajv.js errorsText - with ajv's defaults: allErrors false (each
//! schema stops at its first failing keyword), errorDataPath "object",
//! jsonPointers false, extendRefs "ignore", loopRequired Infinity.
//!
//! Not checked (a stated deviation, TODO(mcp4)): `pattern`, `format`,
//! `patternProperties` and `propertyNames`, which need ECMAScript regular
//! expressions or ajv's format table; a $ref other than a local "#..."
//! JSON pointer.

const std = @import("std");
const Allocator = std.mem.Allocator;
const Value = std.json.Value;

/// ajv 6.15.0's `errorsText(validate.errors)` for `data` against `schema`
/// (`new ajv()`'s defaults), or null when the data is valid.
pub fn errorsText(arena: Allocator, schema: Value, data: Value) Allocator.Error!?[]const u8 {
    var v: Validator = .{ .arena = arena, .root = schema };
    if (try v.validate(schema, data, "")) return null;
    // errorsText: dataVar + dataPath + " " + message, joined by ", ".
    var out: std.ArrayList(u8) = .empty;
    for (v.errors.items, 0..) |e, i| {
        if (i != 0) try out.appendSlice(arena, ", ");
        try out.print(arena, "data{s} {s}", .{ e.path, e.message });
    }
    return out.items;
}

const Error = struct { path: []const u8, message: []const u8 };

/// rules.js's groups, in order, and the keywords each implements.
const Group = enum { number, string, array, object, general };

const Validator = struct {
    arena: Allocator,
    root: Value,
    errors: std.ArrayList(Error) = .empty,

    fn fail(self: *Validator, path: []const u8, comptime format: []const u8, args: anytype) Allocator.Error!bool {
        try self.errors.append(self.arena, .{ .path = path, .message = try std.fmt.allocPrint(self.arena, format, args) });
        return false;
    }

    /// One schema against one value: true when valid. Errors of the first
    /// failing keyword are appended (allErrors false).
    fn validate(self: *Validator, schema: Value, data: Value, path: []const u8) Allocator.Error!bool {
        switch (schema) {
            .bool => |b| return b or try self.fail(path, "boolean schema is false", .{}),
            .object => {},
            else => return true,
        }
        const s = schema.object;
        // validate.jst: a $ref with extendRefs "ignore" validates the ref
        // alone.
        if (s.get("$ref")) |ref| {
            if (ref == .string) if (self.resolve(ref.string)) |target| return self.validate(target, data, path);
            return true;
        }
        // The type: checked at its group when that group has keywords here,
        // else up front.
        const type_schema = s.get("type");
        var deferred_group: ?Group = null;
        if (type_schema) |t| {
            const group: ?Group = if (t == .string) groupOfType(t.string) else null;
            if (group != null and groupUsed(s, group.?)) {
                deferred_group = group;
            } else if (!matchesType(t, data)) {
                return self.fail(path, "should be {s}", .{try typeNames(self.arena, t)});
            }
        }
        inline for (.{ Group.number, Group.string, Group.array, Group.object, Group.general }) |group| {
            if (groupUsed(s, group)) {
                const applies = switch (group) {
                    .number => isNumber(data),
                    .string => data == .string,
                    .array => data == .array,
                    .object => data == .object,
                    .general => true,
                };
                if (applies) {
                    if (!try self.groupRules(group, s, data, path)) return false;
                } else if (deferred_group == group) {
                    return self.fail(path, "should be {s}", .{try typeNames(self.arena, type_schema.?)});
                }
            }
        }
        return true;
    }

    fn groupRules(self: *Validator, comptime group: Group, s: std.json.ObjectMap, data: Value, path: []const u8) Allocator.Error!bool {
        switch (group) {
            .number => {
                if (s.contains("maximum") or s.contains("exclusiveMaximum")) {
                    if (!try self.limit(s, data, path, true)) return false;
                }
                if (s.contains("minimum") or s.contains("exclusiveMinimum")) {
                    if (!try self.limit(s, data, path, false)) return false;
                }
                if (s.get("multipleOf")) |m| if (numberOf(m)) |divisor| {
                    // multipleOf.jst: `division === parseInt(division)`.
                    const division = numberOf(data).? / divisor;
                    if (!(std.math.isFinite(division) and @floor(division) == division and @abs(division) < 1e21)) {
                        return self.fail(path, "should be multiple of {s}", .{try jsNumber(self.arena, m)});
                    }
                };
            },
            .string => {
                const length = ucs2length(data.string);
                if (s.get("maxLength")) |m| if (numberOf(m)) |n| if (@as(f64, @floatFromInt(length)) > n) {
                    return self.fail(path, "should NOT be longer than {s} characters", .{try jsNumber(self.arena, m)});
                };
                if (s.get("minLength")) |m| if (numberOf(m)) |n| if (@as(f64, @floatFromInt(length)) < n) {
                    return self.fail(path, "should NOT be shorter than {s} characters", .{try jsNumber(self.arena, m)});
                };
            },
            .array => return self.arrayRules(s, data.array.items, path),
            .object => return self.objectRules(s, data.object, path),
            .general => return self.generalRules(s, data, path),
        }
        return true;
    }

    /// _limit.jst for maximum (`is_max`) or minimum, with its exclusive
    /// keyword (a number, draft-06+, or a boolean, draft-04).
    fn limit(self: *Validator, s: std.json.ObjectMap, data: Value, path: []const u8, is_max: bool) Allocator.Error!bool {
        const keyword_value = s.get(if (is_max) "maximum" else "minimum");
        const excl_value = s.get(if (is_max) "exclusiveMaximum" else "exclusiveMinimum");
        const x = numberOf(data).?;
        var bound: Value = undefined;
        var exclusive = false;
        if (excl_value != null and numberOf(excl_value.?) != null) {
            const e = numberOf(excl_value.?).?;
            if (keyword_value == null or numberOf(keyword_value.?) == null) {
                bound = excl_value.?;
                exclusive = true;
            } else {
                const m = numberOf(keyword_value.?).?;
                // `Math[min|max](exclusive, schema)`: the exclusive bound
                // wins when it is the stricter (or equal).
                const stricter = if (is_max) e <= m else e >= m;
                bound = if (stricter) excl_value.? else keyword_value.?;
                exclusive = stricter;
            }
        } else {
            bound = keyword_value orelse return true;
            if (numberOf(bound) == null) return true;
            exclusive = if (excl_value) |e| e == .bool and e.bool else false;
        }
        const b = numberOf(bound).?;
        const beyond = if (is_max)
            (if (exclusive) x >= b else x > b)
        else
            (if (exclusive) x <= b else x < b);
        const failed = std.math.isNan(x) or beyond;
        if (!failed) return true;
        const op = if (is_max) (if (exclusive) "<" else "<=") else (if (exclusive) ">" else ">=");
        return self.fail(path, "should be {s} {s}", .{ op, try jsNumber(self.arena, bound) });
    }

    fn arrayRules(self: *Validator, s: std.json.ObjectMap, items: []const Value, path: []const u8) Allocator.Error!bool {
        if (s.get("maxItems")) |m| if (numberOf(m)) |n| if (@as(f64, @floatFromInt(items.len)) > n) {
            return self.fail(path, "should NOT have more than {s} items", .{try jsNumber(self.arena, m)});
        };
        if (s.get("minItems")) |m| if (numberOf(m)) |n| if (@as(f64, @floatFromInt(items.len)) < n) {
            return self.fail(path, "should NOT have fewer than {s} items", .{try jsNumber(self.arena, m)});
        };
        if (s.get("items")) |items_schema| switch (items_schema) {
            .array => |tuple| {
                // items.jst: additionalItems false is checked first.
                const additional = s.get("additionalItems");
                if (additional) |a| if (a == .bool and !a.bool and items.len > tuple.items.len) {
                    return self.fail(path, "should NOT have more than {d} items", .{tuple.items.len});
                };
                for (tuple.items, 0..) |sub, i| {
                    if (i >= items.len) break;
                    if (!hasRules(sub)) continue;
                    if (!try self.validate(sub, items[i], try indexPath(self.arena, path, i))) return false;
                }
                if (additional) |a| if (a == .object and hasRules(a)) {
                    var i = tuple.items.len;
                    while (i < items.len) : (i += 1) {
                        if (!try self.validate(a, items[i], try indexPath(self.arena, path, i))) return false;
                    }
                };
            },
            else => if (hasRules(items_schema)) {
                for (items, 0..) |item, i| {
                    if (!try self.validate(items_schema, item, try indexPath(self.arena, path, i))) return false;
                }
            },
        };
        if (s.get("contains")) |sub| {
            const mark = self.errors.items.len;
            var found = false;
            for (items, 0..) |item, i| {
                if (try self.validate(sub, item, try indexPath(self.arena, path, i))) {
                    found = true;
                    break;
                }
            }
            self.errors.shrinkRetainingCapacity(mark);
            if (!found) return self.fail(path, "should contain a valid item", .{});
        }
        if (s.get("uniqueItems")) |u| if (u == .bool and u.bool and items.len > 1) {
            // uniqueItems.jst: scalar item types use a first-seen index from
            // the end (`itemIndices`), anything else a pairwise deep equal.
            const scalar = if (s.get("items")) |it| it == .object and scalarType(it.object.get("type")) else false;
            var i = items.len;
            if (scalar) {
                var seen: std.ArrayList(struct { value: Value, index: usize }) = .empty;
                while (i > 0) {
                    i -= 1;
                    for (seen.items) |entry| if (deepEqual(entry.value, items[i])) {
                        return self.fail(path, "should NOT have duplicate items (items ## {d} and {d} are identical)", .{ entry.index, i });
                    };
                    try seen.append(self.arena, .{ .value = items[i], .index = i });
                }
            } else {
                while (i > 0) {
                    i -= 1;
                    var j = i;
                    while (j > 0) {
                        j -= 1;
                        if (deepEqual(items[i], items[j])) {
                            return self.fail(path, "should NOT have duplicate items (items ## {d} and {d} are identical)", .{ j, i });
                        }
                    }
                }
            }
        };
        return true;
    }

    fn objectRules(self: *Validator, s: std.json.ObjectMap, object: std.json.ObjectMap, path: []const u8) Allocator.Error!bool {
        const count: f64 = @floatFromInt(object.count());
        if (s.get("maxProperties")) |m| if (numberOf(m)) |n| if (count > n) {
            return self.fail(path, "should NOT have more than {s} properties", .{try jsNumber(self.arena, m)});
        };
        if (s.get("minProperties")) |m| if (numberOf(m)) |n| if (count < n) {
            return self.fail(path, "should NOT have fewer than {s} properties", .{try jsNumber(self.arena, m)});
        };
        const properties: ?std.json.ObjectMap = if (s.get("properties")) |p| (if (p == .object) p.object else null) else null;
        const required: []const Value = if (s.get("required")) |r| (if (r == .array) r.array.items else &.{}) else &.{};
        // required.jst: with `properties`, a required property whose schema
        // has rules is checked by properties.jst instead; the rest in
        // order, the first missing one named by its data path.
        for (required) |r| {
            if (r != .string) continue;
            if (properties) |p| if (p.count() > 0) if (p.get(r.string)) |sub| if (hasRules(sub)) continue;
            if (object.get(r.string) == null) {
                return self.fail(path, "should have required property '{s}'", .{try propertyPath(self.arena, r.string)});
            }
        }
        if (s.get("dependencies")) |deps| if (deps == .object) {
            for (try orderedKeys(self.arena, deps.object)) |key| {
                if (object.get(key) == null) continue;
                const dep = deps.object.get(key).?;
                if (dep == .array) {
                    for (dep.array.items) |d| {
                        if (d == .string and object.get(d.string) == null) {
                            var names: std.ArrayList([]const u8) = .empty;
                            for (dep.array.items) |n| if (n == .string) try names.append(self.arena, n.string);
                            if (names.items.len == 1) return self.fail(path, "should have property {s} when property {s} is present", .{ names.items[0], key });
                            return self.fail(path, "should have properties {s} when property {s} is present", .{ try std.mem.join(self.arena, ", ", names.items), key });
                        }
                    }
                } else if (hasRules(dep)) {
                    if (!try self.validate(dep, .{ .object = object }, path)) return false;
                }
            }
        };
        if (properties != null or s.contains("additionalProperties")) {
            if (!try self.propertiesRule(s, properties, required, object, path)) return false;
        }
        return true;
    }

    /// properties.jst: additional properties first (in the data's key
    /// order), then each property of the schema in its key order.
    fn propertiesRule(self: *Validator, s: std.json.ObjectMap, properties: ?std.json.ObjectMap, required: []const Value, object: std.json.ObjectMap, path: []const u8) Allocator.Error!bool {
        const additional = s.get("additionalProperties");
        const no_additional = additional != null and additional.? == .bool and !additional.?.bool;
        const additional_schema = additional != null and additional.? == .object and additional.?.object.count() > 0;
        if (no_additional or additional_schema) {
            for (try orderedKeys(self.arena, object)) |key| {
                if (properties) |p| if (p.contains(key)) continue;
                if (no_additional) return self.fail(path, "should NOT have additional properties", .{});
                if (!try self.validate(additional.?, object.get(key).?, try keyPath(self.arena, path, key))) return false;
            }
        }
        const p = properties orelse return true;
        for (try orderedKeys(self.arena, p)) |key| {
            const sub = p.get(key).?;
            if (!hasRules(sub)) continue;
            if (object.get(key)) |value| {
                if (!try self.validate(sub, value, try keyPath(self.arena, path, key))) return false;
            } else {
                const is_required = for (required) |r| {
                    if (r == .string and std.mem.eql(u8, r.string, key)) break true;
                } else false;
                if (is_required) return self.fail(path, "should have required property '{s}'", .{key});
            }
        }
        return true;
    }

    fn generalRules(self: *Validator, s: std.json.ObjectMap, data: Value, path: []const u8) Allocator.Error!bool {
        if (s.get("const")) |c| if (!deepEqual(c, data)) return self.fail(path, "should be equal to constant", .{});
        if (s.get("enum")) |e| if (e == .array) {
            const found = for (e.array.items) |item| {
                if (deepEqual(item, data)) break true;
            } else false;
            if (!found) return self.fail(path, "should be equal to one of the allowed values", .{});
        };
        if (s.get("not")) |sub| {
            const mark = self.errors.items.len;
            const valid = try self.validate(sub, data, path);
            self.errors.shrinkRetainingCapacity(mark);
            if (valid) return self.fail(path, "should NOT be valid", .{});
        }
        if (s.get("anyOf")) |branches| if (branches == .array) {
            // anyOf.jst: a branch without rules makes the keyword pass.
            const trivially = for (branches.array.items) |b| {
                if (!hasRules(b)) break true;
            } else false;
            if (!trivially) {
                const mark = self.errors.items.len;
                const matched = for (branches.array.items) |b| {
                    if (try self.validate(b, data, path)) break true;
                } else false;
                if (matched) {
                    self.errors.shrinkRetainingCapacity(mark);
                } else return self.fail(path, "should match some schema in anyOf", .{});
            }
        };
        if (s.get("oneOf")) |branches| if (branches == .array) {
            const mark = self.errors.items.len;
            var valid_count: usize = 0;
            for (branches.array.items) |b| {
                if (try self.validate(b, data, path)) valid_count += 1;
            }
            if (valid_count == 1) {
                self.errors.shrinkRetainingCapacity(mark);
            } else {
                // Two or more valid: the failing branches' errors and the
                // keyword's (none failed: only the keyword's).
                return self.fail(path, "should match exactly one schema in oneOf", .{});
            }
        };
        if (s.get("allOf")) |branches| if (branches == .array) {
            for (branches.array.items) |b| {
                if (!hasRules(b)) continue;
                if (!try self.validate(b, data, path)) return false;
            }
        };
        if (s.get("if")) |condition| {
            const then_schema = s.get("then");
            const else_schema = s.get("else");
            if (then_schema != null or else_schema != null) {
                const mark = self.errors.items.len;
                const holds = try self.validate(condition, data, path);
                self.errors.shrinkRetainingCapacity(mark);
                const branch = if (holds) then_schema else else_schema;
                if (branch) |b| if (!try self.validate(b, data, path)) return false;
            }
        }
        return true;
    }

    /// A local $ref ("#", "#/definitions/x"): a JSON pointer into the root.
    fn resolve(self: *Validator, ref: []const u8) ?Value {
        if (!std.mem.startsWith(u8, ref, "#")) return null;
        var current = self.root;
        var it = std.mem.splitScalar(u8, ref[1..], '/');
        _ = it.next();
        while (it.next()) |raw| {
            if (raw.len == 0) continue;
            const token = std.mem.replaceOwned(u8, self.arena, raw, "~1", "/") catch return null;
            const key = std.mem.replaceOwned(u8, self.arena, token, "~0", "~") catch return null;
            current = switch (current) {
                .object => |o| o.get(key) orelse return null,
                .array => |a| blk: {
                    const i = std.fmt.parseUnsigned(usize, key, 10) catch return null;
                    if (i >= a.items.len) return null;
                    break :blk a.items[i];
                },
                else => return null,
            };
        }
        return current;
    }
};

/// RULES.types: the types with a keyword group.
fn groupOfType(name: []const u8) ?Group {
    if (std.mem.eql(u8, name, "number")) return .number;
    if (std.mem.eql(u8, name, "string")) return .string;
    if (std.mem.eql(u8, name, "array")) return .array;
    if (std.mem.eql(u8, name, "object")) return .object;
    return null;
}

/// $shouldUseGroup: the schema has one of the group's keywords (the ones
/// this translation checks).
fn groupUsed(s: std.json.ObjectMap, group: Group) bool {
    const keywords: []const []const u8 = switch (group) {
        .number => &.{ "maximum", "exclusiveMaximum", "minimum", "exclusiveMinimum", "multipleOf" },
        .string => &.{ "maxLength", "minLength" },
        .array => &.{ "maxItems", "minItems", "items", "contains", "uniqueItems" },
        .object => &.{ "maxProperties", "minProperties", "required", "dependencies", "properties", "additionalProperties" },
        .general => &.{ "const", "enum", "not", "anyOf", "oneOf", "allOf", "if" },
    };
    for (keywords) |k| if (s.contains(k)) return true;
    return false;
}

/// util.schemaHasRules against RULES.all: false has rules, true none, an
/// object when it names any keyword.
fn hasRules(schema: Value) bool {
    return switch (schema) {
        .bool => |b| !b,
        .object => |o| blk: {
            const all = [_][]const u8{ "type", "$comment", "$ref", "const", "enum", "not", "anyOf", "oneOf", "allOf", "if", "maximum", "exclusiveMaximum", "minimum", "exclusiveMinimum", "multipleOf", "format", "maxLength", "minLength", "pattern", "maxItems", "minItems", "items", "additionalItems", "contains", "uniqueItems", "maxProperties", "minProperties", "required", "dependencies", "propertyNames", "properties", "additionalProperties", "patternProperties" };
            for (all) |k| if (o.contains(k)) break :blk true;
            break :blk false;
        },
        else => false,
    };
}

fn scalarType(t: ?Value) bool {
    const v = t orelse return false;
    if (v != .string) return false;
    for ([_][]const u8{ "number", "integer", "string", "boolean", "null" }) |name| if (std.mem.eql(u8, v.string, name)) return true;
    return false;
}

fn isNumber(v: Value) bool {
    return switch (v) {
        .integer, .float, .number_string => true,
        else => false,
    };
}

fn numberOf(v: Value) ?f64 {
    return switch (v) {
        .integer => |i| @floatFromInt(i),
        .float => |f| f,
        .number_string => |s| std.fmt.parseFloat(f64, s) catch null,
        else => null,
    };
}

/// util.checkDataType.
fn checkType(name: []const u8, data: Value) bool {
    if (std.mem.eql(u8, name, "null")) return data == .null;
    if (std.mem.eql(u8, name, "array")) return data == .array;
    if (std.mem.eql(u8, name, "object")) return data == .object;
    if (std.mem.eql(u8, name, "string")) return data == .string;
    if (std.mem.eql(u8, name, "boolean")) return data == .bool;
    if (std.mem.eql(u8, name, "number")) return isNumber(data);
    if (std.mem.eql(u8, name, "integer")) {
        const n = numberOf(data) orelse return false;
        return !std.math.isNan(n) and @floor(n) == n;
    }
    return true;
}

fn matchesType(t: Value, data: Value) bool {
    return switch (t) {
        .string => |name| checkType(name, data),
        .array => |names| for (names.items) |n| {
            if (n == .string and checkType(n.string, data)) break true;
        } else false,
        else => true,
    };
}

/// The type in the message: an array's names joined by ",".
fn typeNames(arena: Allocator, t: Value) ![]const u8 {
    return switch (t) {
        .string => |s| s,
        .array => |names| blk: {
            var parts: std.ArrayList([]const u8) = .empty;
            for (names.items) |n| if (n == .string) try parts.append(arena, n.string);
            break :blk std.mem.join(arena, ",", parts.items);
        },
        else => "",
    };
}

/// A schema number as JavaScript's string concatenation writes it.
fn jsNumber(arena: Allocator, v: Value) ![]const u8 {
    return switch (v) {
        .integer => |i| std.fmt.allocPrint(arena, "{d}", .{i}),
        .number_string => |s| s,
        .float => |f| if (f == @floor(f) and @abs(f) < 1e21)
            std.fmt.allocPrint(arena, "{d}", .{@as(i64, @intFromFloat(f))})
        else
            std.fmt.allocPrint(arena, "{d}", .{f}),
        else => "",
    };
}

/// util.ucs2length: code points (a surrogate pair counts one).
fn ucs2length(s: []const u8) usize {
    const view = std.unicode.Utf8View.init(s) catch return s.len;
    var it = view.iterator();
    var n: usize = 0;
    while (it.nextCodepoint()) |_| n += 1;
    return n;
}

const identifier_start = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ$_";

/// util.getProperty's value at run time: ".key" for an identifier, else
/// "['key']" with escapeQuotes' escapes.
fn propertyPath(arena: Allocator, key: []const u8) ![]const u8 {
    const is_identifier = key.len > 0 and std.mem.indexOfScalar(u8, identifier_start, key[0]) != null and for (key[1..]) |c| {
        if (std.mem.indexOfScalar(u8, identifier_start, c) == null and !std.ascii.isDigit(c)) break false;
    } else true;
    if (is_identifier) return std.fmt.allocPrint(arena, ".{s}", .{key});
    var out: std.ArrayList(u8) = .empty;
    try out.appendSlice(arena, "['");
    for (key) |c| switch (c) {
        '\'', '\\' => {
            try out.append(arena, '\\');
            try out.append(arena, c);
        },
        '\n' => try out.appendSlice(arena, "\\n"),
        '\r' => try out.appendSlice(arena, "\\r"),
        0x0c => try out.appendSlice(arena, "\\f"),
        '\t' => try out.appendSlice(arena, "\\t"),
        else => try out.append(arena, c),
    };
    try out.appendSlice(arena, "']");
    return out.items;
}

fn keyPath(arena: Allocator, path: []const u8, key: []const u8) ![]const u8 {
    return std.fmt.allocPrint(arena, "{s}{s}", .{ path, try propertyPath(arena, key) });
}

fn indexPath(arena: Allocator, path: []const u8, i: usize) ![]const u8 {
    return std.fmt.allocPrint(arena, "{s}[{d}]", .{ path, i });
}

/// A JavaScript object's own keys in Object.keys / for-in order: array
/// indices ascending, then the other keys in insertion order.
fn orderedKeys(arena: Allocator, object: std.json.ObjectMap) ![]const []const u8 {
    var indices: std.ArrayList(IndexKey) = .empty;
    var others: std.ArrayList([]const u8) = .empty;
    var it = object.iterator();
    while (it.next()) |entry| {
        const key = entry.key_ptr.*;
        if (arrayIndex(key)) |n| try indices.append(arena, .{ .n = n, .key = key }) else try others.append(arena, key);
    }
    std.mem.sort(IndexKey, indices.items, {}, IndexKey.lessThan);
    const out = try arena.alloc([]const u8, indices.items.len + others.items.len);
    for (indices.items, 0..) |e, i| out[i] = e.key;
    @memcpy(out[indices.items.len..], others.items);
    return out;
}

const IndexKey = struct {
    n: u32,
    key: []const u8,

    fn lessThan(_: void, a: IndexKey, b: IndexKey) bool {
        return a.n < b.n;
    }
};

/// An array index: the canonical decimal of an integer below 2^32 - 1.
fn arrayIndex(key: []const u8) ?u32 {
    if (key.len == 0 or (key.len > 1 and key[0] == '0')) return null;
    const n = std.fmt.parseUnsigned(u32, key, 10) catch return null;
    if (n == std.math.maxInt(u32)) return null;
    return n;
}

/// fast-deep-equal: numbers by value, objects by their keys' values.
fn deepEqual(a: Value, b: Value) bool {
    if (isNumber(a) and isNumber(b)) return numberOf(a).? == numberOf(b).?;
    switch (a) {
        .null => return b == .null,
        .bool => |x| return b == .bool and b.bool == x,
        .string => |x| return b == .string and std.mem.eql(u8, x, b.string),
        .array => |x| {
            if (b != .array or b.array.items.len != x.items.len) return false;
            for (x.items, b.array.items) |p, q| if (!deepEqual(p, q)) return false;
            return true;
        },
        .object => |x| {
            if (b != .object or b.object.count() != x.count()) return false;
            var it = x.iterator();
            while (it.next()) |entry| {
                const other = b.object.get(entry.key_ptr.*) orelse return false;
                if (!deepEqual(entry.value_ptr.*, other)) return false;
            }
            return true;
        },
        else => return false,
    }
}
