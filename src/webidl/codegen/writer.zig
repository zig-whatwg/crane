//! WebIDL Code Writer
//!
//! This module provides functions for writing generated Zig code from WebIDL definitions.

const std = @import("std");
const types = @import("types.zig");
const overload = @import("overload.zig");
const reflect = @import("reflect.zig");
const property_classifier = @import("property_classifier.zig");
const ir = @import("ir.zig");
const argument_unions = @import("argument_unions.zig");
const special_operations = @import("special_operations.zig");
const fresh_results = @import("fresh_results.zig");
const same_object_children = @import("same_object_children.zig");
const stubs_mod = @import("stubs.zig");

/// Whether `union_types` is a (TrustedType or DOMString/USVString) pattern -
/// a Trusted Types sink's type. Its arguments and attribute setters take a
/// named union (argument_unions.zig); what is left - an attribute's getter -
/// returns the string member's type (`trustedUnionStringType`).
///
/// Matches patterns like:
/// - (TrustedType or DOMString)
/// - (TrustedHTML or DOMString)
/// - (TrustedScript or DOMString)
/// - (TrustedScriptURL or USVString)
fn isTrustedTypeOrStringUnion(union_types: []const types.IDLType) bool {
    if (union_types.len != 2) return false;

    var has_trusted_type = false;
    var has_string = false;

    for (union_types) |ut| {
        const t = ut.type;
        // Check for TrustedTypes (not yet implemented, treat as string)
        if (std.mem.eql(u8, t, "TrustedType")) has_trusted_type = true;
        if (std.mem.eql(u8, t, "TrustedHTML")) has_trusted_type = true;
        if (std.mem.eql(u8, t, "TrustedScript")) has_trusted_type = true;
        if (std.mem.eql(u8, t, "TrustedScriptURL")) has_trusted_type = true;
        // Check for string types
        if (std.mem.eql(u8, t, "DOMString")) has_string = true;
        if (std.mem.eql(u8, t, "USVString")) has_string = true;
    }

    return has_trusted_type and has_string;
}

/// The string member of a Trusted Types union, as a getter returns it:
/// "USVString" for (TrustedScriptURL or USVString), else "DOMString".
fn trustedUnionStringType(union_types: []const types.IDLType, usv: []const u8, dom: []const u8) []const u8 {
    for (union_types) |ut| {
        if (std.mem.eql(u8, ut.type, "USVString")) return usv;
    }
    return dom;
}

/// Check if a union type is the (Node or DOMString) pattern used by DOM mutation methods
/// This pattern is used by ParentNode.prepend/append/replaceChildren and ChildNode.before/after/replaceWith
fn isNodeOrDOMStringUnion(union_types: []const types.IDLType) bool {
    if (union_types.len != 2) return false;

    var has_node = false;
    var has_string = false;

    for (union_types) |ut| {
        const t = ut.type;
        if (std.mem.eql(u8, t, "Node")) has_node = true;
        if (std.mem.eql(u8, t, "DOMString")) has_string = true;
        // Also handle TrustedScript variant used in some specs
        if (std.mem.eql(u8, t, "TrustedScript")) has_string = true;
    }

    return has_node and has_string;
}

/// Write a file header comment with source information and timestamp
///
/// Example output:
/// ```zig
/// //! Generated from: dom.json
/// //! Specification: https://dom.spec.whatwg.org/
/// //!
/// //! This file is AUTO-GENERATED. Do not edit manually.
/// ```
pub fn writeHeader(
    writer: anytype,
    source_file: []const u8,
    spec_url: ?[]const u8,
) !void {
    // Write header comment
    try writer.print("//! Generated from: {s}\n", .{source_file});

    if (spec_url) |url| {
        try writer.print("//! Specification: {s}\n", .{url});
    }

    try writer.writeAll("//!\n");
    try writer.writeAll("//! This file is AUTO-GENERATED. Do not edit manually.\n");
    try writer.writeAll("\n");
}

/// Write import statements for a generated interface file
///
/// Example output:
/// ```zig
/// const std = @import("std");
/// const runtime = @import("runtime");
/// const ElementImpl = @import("impls").Element;
/// const Node = @import("interfaces").Node;
/// const GLenum = @import("typedefs").GLenum;
/// const CustomEventInit = @import("dictionaries").CustomEventInit;
/// ```
pub fn writeImports(
    writer: anytype,
    interface_name: []const u8,
    base_type: ?[]const u8,
    mixins: []const []const u8,
    referenced_interfaces: []const []const u8,
    type_registry: ?*const @import("ir.zig").TypeRegistry,
) !void {
    try writer.writeAll("const std = @import(\"std\");\n");
    try writer.writeAll("const runtime = @import(\"runtime\");\n");
    try writer.writeAll("const webidl = @import(\"webidl\");\n");
    // NOTE: v8 import removed - use runtime.JSValue instead of v8.JSValue

    // Import implementation from "impls" module
    try writer.print("const {s}Impl = @import(\"impls\").{s};\n", .{ interface_name, interface_name });

    // Import mixins module (for ParentNode.NodeOrString and other mixin types)
    try writer.writeAll("const mixins = @import(\"mixins\");\n");

    // Import type category modules for State struct field types
    // These are needed because State uses fully-qualified type paths (e.g., typedefs.DOMString)
    try writer.writeAll("const typedefs = @import(\"typedefs\");\n");
    try writer.writeAll("const enums = @import(\"enums\");\n");
    try writer.writeAll("const dictionaries = @import(\"dictionaries\");\n");

    // Track which types we've already imported to avoid duplicates
    var imported = std.StringHashMap(void).init(std.heap.page_allocator);
    defer imported.deinit();

    // JavaScript built-in types (provided by V8, available from runtime)
    const js_builtins = [_][]const u8{
        "ArrayBuffer",
        "SharedArrayBuffer",
        "DataView",
        "Int8Array",
        "Int16Array",
        "Int32Array",
        "Uint8Array",
        "Uint8ClampedArray",
        "Uint16Array",
        "Uint32Array",
        "Float32Array",
        "Float64Array",
        "BigInt64Array",
        "BigUint64Array",
    };

    // WebIDL primitives that should NOT be imported
    // These are mapped to Zig types directly (u32, i32, bool, etc.)
    // NOTE: DOMString, USVString, ByteString are typedefs and SHOULD be imported
    const primitive_types = [_][]const u8{
        // WebIDL primitives (with and without spaces - parser may collapse them)
        "void",
        "undefined",
        "boolean",
        "byte",
        "octet",
        "short",
        "long",
        "float",
        "double",
        "any",
        "object",
        "symbol",
        // Compound primitives without spaces (parser may collapse spaces)
        "unsignedshort",
        "unsignedlong",
        "longlong",
        "unsignedlonglong",
        "unrestrictedfloat",
        "unrestricteddouble",
    };

    // Helper to check if a type is a JS built-in
    const isJsBuiltin = struct {
        fn call(type_name: []const u8) bool {
            for (js_builtins) |builtin| {
                if (std.mem.eql(u8, type_name, builtin)) return true;
            }
            return false;
        }
    }.call;

    // Helper to check if a type is a WebIDL primitive or string type
    const isPrimitiveOrString = struct {
        fn call(type_name: []const u8) bool {
            for (primitive_types) |prim| {
                if (std.mem.eql(u8, type_name, prim)) return true;
            }
            return false;
        }
    }.call;

    // Helper to get the import module for a type name
    // Returns null if the type should be skipped (not in registry and not a known type)
    const getImportModule = struct {
        fn call(type_name: []const u8, reg: ?*const @import("ir.zig").TypeRegistry) ?[]const u8 {
            // Special case: DOMString, USVString, ByteString are registered as primitives
            // but they have typedef files that re-export runtime types.
            // These should be imported from typedefs when used in signatures.
            if (std.mem.eql(u8, type_name, "DOMString") or
                std.mem.eql(u8, type_name, "USVString") or
                std.mem.eql(u8, type_name, "ByteString"))
            {
                return "typedefs";
            }

            if (reg) |r| {
                if (r.lookup(type_name)) |kind| {
                    return switch (kind) {
                        .interface => "interfaces",
                        .callback_interface => "interfaces", // Callback interfaces are still interfaces
                        .typedef => "typedefs",
                        .dictionary => "dictionaries",
                        .enum_type => "enums",
                        .callback => "callbacks",
                        .namespace => "namespaces",
                        .mixin => "mixins",
                        .primitive => null, // Skip primitives - they're Zig native types
                    };
                }
            }
            // Type not in registry - return null only if registry was provided
            // If no registry, we can't determine the module
            return null;
        }
    }.call;

    // Helper to get import module with fallback for tests (when registry is null)
    // Base types and mixins default to "interfaces" when no registry is provided
    const getImportModuleWithFallback = struct {
        fn call(type_name: []const u8, reg: ?*const @import("ir.zig").TypeRegistry, default_module: []const u8) ?[]const u8 {
            if (getImportModule(type_name, reg)) |module| {
                return module;
            }
            // If no registry provided, use the default module
            if (reg == null) {
                return default_module;
            }
            return null;
        }
    }.call;

    // Import base type if present
    if (base_type) |base| {
        if (getImportModuleWithFallback(base, type_registry, "interfaces")) |module| {
            try writer.print("const {s} = @import(\"{s}\").{s};\n", .{ base, module, base });
            try imported.put(base, {});
        }
    }

    // Import mixin types
    for (mixins) |mixin| {
        if (!imported.contains(mixin)) {
            if (getImportModuleWithFallback(mixin, type_registry, "interfaces")) |module| {
                try writer.print("const {s} = @import(\"{s}\").{s};\n", .{ mixin, module, mixin });
                try imported.put(mixin, {});
            }
        }
    }

    // Import all other referenced types
    for (referenced_interfaces) |ref| {
        // Skip if already imported (base type or mixin) or if it's the interface itself
        if (!imported.contains(ref) and !std.mem.eql(u8, ref, interface_name)) {
            // Skip malformed type names that contain generic syntax (e.g., "sequence<T>")
            // These indicate a parser bug where generic types weren't properly decomposed
            if (std.mem.indexOfScalar(u8, ref, '<')) |_| {
                continue; // Skip this import - it's invalid Zig syntax
            }

            // Skip primitive types with spaces (invalid Zig identifiers)
            // e.g., "unsigned short", "unsigned long", "unrestricted double"
            if (std.mem.indexOfScalar(u8, ref, ' ')) |_| {
                continue; // Skip this import - it's a primitive type
            }

            // Skip union type syntax (e.g., "(DOMString or long)")
            // These start with '(' and indicate union types
            if (std.mem.startsWith(u8, ref, "(")) {
                continue; // Skip this import - it's a union type
            }

            // Skip namespace syntax (e.g., "stylesheets::MediaList")
            // These contain '::' which is invalid in Zig
            if (std.mem.indexOf(u8, ref, "::")) |_| {
                continue; // Skip this import - it's namespace syntax
            }

            // Skip JavaScript built-in types (ArrayBuffer, TypedArrays, etc.)
            // These are available from runtime module, not interfaces
            if (isJsBuiltin(ref)) {
                continue; // Skip - available from runtime
            }

            // Skip WebIDL primitive and string types (mapped to Zig native types)
            // e.g., "unsignedlong", "DOMString", "USVString", etc.
            if (isPrimitiveOrString(ref)) {
                continue; // Skip - these are Zig native types or runtime types
            }

            // Try to get the import module - skip if type is not registered
            if (getImportModuleWithFallback(ref, type_registry, "interfaces")) |module| {
                try writer.print("const {s} = @import(\"{s}\").{s};\n", .{ ref, module, ref });
                try imported.put(ref, {});
            }
            // If module is null, the type is not in the registry - skip it silently
            // This handles missing interfaces like AbstractView, CSSMarginDescriptors
        }
    }

    try writer.writeAll("\n");
}

/// Write the interface struct declaration
///
/// Example output:
/// ```zig
/// pub const EventTarget = struct {
///     // ...
/// };
/// ```
pub fn writeInterfaceStruct(
    writer: anytype,
    interface_name: []const u8,
) !void {
    try writer.print("pub const {s} = struct {{\n", .{interface_name});
}

/// Write struct closing brace
pub fn writeStructEnd(writer: anytype) !void {
    try writer.writeAll("};\n");
}

/// Write metadata struct
///
/// Example output:
/// ```zig
/// pub const Meta = struct {
///     pub const name = "EventTarget";
///     pub const spec_url = "https://dom.spec.whatwg.org/#interface-eventtarget";
///     pub const BaseType = ?*anyopaque;
///     pub const MixinTypes = .{};
///     pub const extended_attributes = .{
///         .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
///     };
/// };
/// ```
/// The generated names are the map the binding finds an impl by: a regular
/// attribute's accessors are `get_<name>` / `set_<name>`, a static one's
/// (WebIDL §3.7.6: a property of the interface object) `get_static_<name>` /
/// `set_static_<name>` - as a static operation's is `call_static_<name>`.
pub fn getterPrefix(attr: types.Attribute) []const u8 {
    return if (attr.static) "get_static_" else "get_";
}

/// See `getterPrefix`.
pub fn setterPrefix(attr: types.Attribute) []const u8 {
    return if (attr.static) "set_static_" else "set_";
}

/// The types of the event handler IDL attributes (HTML 8.1.8.1).
const event_handler_types = [_][]const u8{ "EventHandler", "OnErrorEventHandler", "OnBeforeUnloadEventHandler" };

/// Whether `attr` is an event handler IDL attribute (HTML 8.1.8.1): a regular,
/// writable attribute of type EventHandler, OnErrorEventHandler or
/// OnBeforeUnloadEventHandler, named "on" and its event handler event type.
/// HTML gives every one the same getter and setter steps, so the generated
/// interface supplies them (`dom.event_handlers.value` / `setValue`) wherever
/// the impl does not: WebKit's generator does the same (CodeGeneratorJS.pm,
/// the IsEventHandlerType branch).
/// An attribute whose value is a callback function - non-nullable, of a
/// `callback` type (Streams' `readonly attribute Function size`) - returns
/// that function's object to script as a `runtime.JSValue`: WebIDL 3.2.20
/// converts an IDL callback function value to "the ECMAScript object it
/// represents". The callback type itself (`callbacks.X`) is a Zig function
/// pointer, a form only an ARGUMENT has (the binding hands its handle
/// over); as a getter result the V8 binding had no conversion for it and
/// gave script a fresh `undefined` it never released - one handle per read
/// of a queuing strategy's `size` (lane leaks2). A JSValue result is the
/// binding's to release (docs/lessons/architecture-a-getter-s-result-is-the-
/// binding-s-like-an-operation-s.md), so the impl returns a hold of the
/// function (`engine.Owned.take()`). A nullable one (AutofillEvent's
/// `RefillCallback? refill`) and the event handlers (dom.event_handlers)
/// keep their own forms.
pub fn isCallbackFunctionValueAttribute(attr: types.Attribute, kind: ?ir.TypeKind) bool {
    const t = attr.idlType;
    if (t.nullable or t.generic != null or t.unionTypes != null or t.sequence != null or t.record != null) return false;
    if (isEventHandlerAttribute(attr)) return false;
    return kind != null and kind.? == .callback;
}

pub fn isEventHandlerAttribute(attr: types.Attribute) bool {
    if (attr.static or attr.readonly) return false;
    const t = attr.idlType;
    if (t.nullable or t.generic != null or t.unionTypes != null or t.sequence != null or t.record != null) return false;
    if (!std.mem.startsWith(u8, attr.name, "on") or attr.name.len == 2) return false;
    for (event_handler_types) |handler_type| {
        if (std.mem.eql(u8, t.type, handler_type)) return true;
    }
    return false;
}

/// Write `Meta.secure_context_members` (and `secure_context_static_members`):
/// the JS names of the interface's own attributes and operations that carry
/// [SecureContext] - their own, their partial interface's or their interface
/// mixin's (the IR scopes those to the members, ir.withMemberScopedExtAttrs).
/// WebIDL 3.3.13 and "exposed": such a member is exposed only where the
/// realm's settings object is a secure context, so the binding hides it in
/// any other realm. Nothing when there are none.
pub fn writeSecureContextMembers(writer: anytype, attributes: []const types.Attribute, operations: []const types.Operation) !void {
    inline for (.{ false, true }) |static| {
        var names = std.ArrayList([]const u8).empty;
        defer names.deinit(std.heap.page_allocator);
        for (attributes) |attr| {
            if (attr.static != static or !hasExtendedAttribute(attr.extAttrs, "SecureContext")) continue;
            try appendUniqueName(&names, attr.name);
        }
        for (operations) |op| {
            const name = op.name orelse continue;
            if (op.static != static or !hasExtendedAttribute(op.extAttrs, "SecureContext")) continue;
            try appendUniqueName(&names, name);
        }
        if (names.items.len != 0) {
            try writer.writeAll("        \n");
            if (static) {
                try writer.writeAll("        /// [SecureContext] static members: hidden from the interface object\n");
                try writer.writeAll("        /// of a realm that is not a secure context (WebIDL 3.3.13).\n");
                try writer.writeAll("        pub const secure_context_static_members = .{\n");
            } else {
                try writer.writeAll("        /// [SecureContext] members - their own, their partial interface's or\n");
                try writer.writeAll("        /// their mixin's: hidden in a realm that is not a secure context\n");
                try writer.writeAll("        /// (WebIDL 3.3.13).\n");
                try writer.writeAll("        pub const secure_context_members = .{\n");
            }
            for (names.items) |name| try writer.print("            \"{s}\",\n", .{name});
            try writer.writeAll("        };\n");
        }
    }
}

fn appendUniqueName(names: *std.ArrayList([]const u8), name: []const u8) !void {
    for (names.items) |existing| {
        if (std.mem.eql(u8, existing, name)) return;
    }
    try names.append(std.heap.page_allocator, name);
}

/// WebIDL [Exposed]: an override belongs to this member, including an
/// override inherited from its partial or mixin in the IR. An unlisted
/// member has its host interface's exposure; a mixin's is intersected with
/// that host by the binding. Tables use JS names, not delegate names.
pub fn writeExposedMembers(writer: anytype, attributes: []const types.Attribute, operations: []const types.Operation, constants: []const types.Constant) !void {
    inline for (.{ false, true }) |static| {
        var names = std.ArrayList([]const u8).empty;
        defer names.deinit(std.heap.page_allocator);
        var entries: std.Io.Writer.Allocating = .init(std.heap.page_allocator);
        defer entries.deinit();
        for (attributes) |attr| {
            if (attr.static != static) continue;
            try writeMemberExposure(&entries.writer, &names, attr.name, attr.extAttrs);
            // A `stringifier attribute`'s toString (below) shares its exposure.
            if (hasExtendedAttribute(attr.extAttrs, "Stringifier")) try writeMemberExposure(&entries.writer, &names, "toString", attr.extAttrs);
        }
        for (operations) |op| {
            if (op.static != static) continue;
            if (op.name) |name| try writeMemberExposure(&entries.writer, &names, name, op.extAttrs);
            // WebIDL 3.7.8: "If the interface has an exposed stringifier",
            // there is a "toString" property - so a stringifier's [Exposed]
            // is toString's, with or without an identifier of its own
            // (Geometry 1's `[Exposed=Window] stringifier;` in a Window and
            // Worker interface: no toString in a worker).
            if (op.special == .stringifier) try writeMemberExposure(&entries.writer, &names, "toString", op.extAttrs);
        }
        // Constants occur on both the interface object and its prototype.
        for (constants) |constant| try writeMemberExposure(&entries.writer, &names, constant.name, constant.extAttrs);
        if (entries.written().len != 0) {
            try writer.print("        /// Member-level [Exposed] overrides; unlisted members inherit the interface.\n        pub const {s} = .{{\n", .{if (static) "exposed_static_members" else "exposed_members"});
            try writer.writeAll(entries.written());
            try writer.writeAll("        };\n");
        }
    }
}

fn writeMemberExposure(writer: anytype, names: *std.ArrayList([]const u8), name: []const u8, attrs: []const types.ExtendedAttribute) !void {
    for (names.items) |existing| if (std.mem.eql(u8, existing, name)) return;
    for (attrs) |attr| {
        if (!std.mem.eql(u8, attr.name, "Exposed")) continue;
        const rhs = attr.rhs orelse continue;
        try appendUniqueName(names, name);
        try writer.print("            .{{ \"{s}\", .{{", .{name});
        switch (rhs) {
            .identifier => |identifier| try writer.print(" \"{s}\" ", .{identifier}),
            .identifierList => |identifiers| for (identifiers, 0..) |identifier, i| {
                if (i != 0) try writer.writeAll(",");
                try writer.print(" \"{s}\"", .{identifier});
            },
            else => unreachable, // [Exposed] is an identifier or identifier list.
        }
        try writer.writeAll(" } },\n");
        return;
    }
}

/// Whether `op` is a regular operation - a method of the interface prototype.
/// WebIDL 2.5.3: "If an operation has an identifier, then it is a regular
/// operation" - a special one (getter, setter, deleter, stringifier) declared
/// with an identifier is both. Storage's `deleter undefined
/// removeItem(DOMString key)` is `Storage.prototype.removeItem`.
fn isRegularOperation(op: types.Operation) bool {
    return op.name != null;
}

pub fn writeMetadata(
    writer: anytype,
    interface_name: []const u8,
    spec_url: ?[]const u8,
    base_type: ?[]const u8,
    base_is_interface: bool,
    mixins: []const []const u8,
    extended_attrs: []const types.ExtendedAttribute,
    attributes: []const types.Attribute,
    all_operations: []const types.Operation,
    own_operations: []const types.Operation,
    constants: []const types.Constant,
    has_constructor: bool,
    is_mixin: bool,
    is_callback: bool,
    iterable: ?types.Iterable,
    /// Regular and static alike; see `own_attributes` below.
    own_attributes_and_statics: []const types.Attribute,
    async_iterable: ?types.AsyncIterable,
    /// Every overload of every own operation (see `writeOverloadDelegates`);
    /// only each method's `length` is taken from it here.
    overload_ops: []const types.Operation,
    /// The interface's special operations (special_operations.zig), for
    /// Meta's `special_operations` table; null writes none.
    special_ops: ?*const special_operations.Model,
    /// The interface's setlike declaration, for `Meta.setlike`
    /// (setlike.zig); null writes none.
    setlike: ?types.Setlike,
    /// The interface's maplike declaration, for `Meta.maplike`
    /// (maplike.zig); null writes none.
    maplike: ?types.Maplike,
    /// The IR's types, for `Meta.same_object_attributes` (which getters
    /// return an engine value); null writes none.
    type_registry: ?*const @import("ir.zig").TypeRegistry,
) !void {
    _ = attributes; // Unused - we now use own_attributes for properties/lazy_properties

    // WebIDL §3.7.6: a regular attribute is a property of the interface
    // prototype object, a static one of the interface object. Every instance
    // table below is built from the regular attributes; `static_properties`
    // from the rest.
    var regular_attributes = std.ArrayList(types.Attribute).empty;
    defer regular_attributes.deinit(std.heap.page_allocator);
    for (own_attributes_and_statics) |attr| {
        if (!attr.static) try regular_attributes.append(std.heap.page_allocator, attr);
    }
    const own_attributes: []const types.Attribute = regular_attributes.items;

    try writer.writeAll("    pub const Meta = struct {\n");
    try writer.print("        pub const name = \"{s}\";\n", .{interface_name});
    try writer.print("        pub const is_mixin = {};\n", .{is_mixin});
    try writer.print("        pub const is_callback_interface = {};\n", .{is_callback});

    if (spec_url) |url| {
        try writer.print("        pub const spec_url = \"{s}\";\n", .{url});
    } else {
        try writer.writeAll("        pub const spec_url: ?[]const u8 = null;\n");
    }

    if (base_type) |base| {
        if (base_is_interface) {
            // Use Parent.State so FlattenedState embeds the parent's state struct,
            // enabling proper inheritance of internal state (_internal field accessible
            // via state.base.own._internal from subclasses)
            try writer.print("        pub const BaseType = {s}.State;\n", .{base});
            // Also provide ParentInterface for V8 prototype chain setup
            try writer.print("        pub const ParentInterface = {s};\n", .{base});
        } else {
            // For non-interface base types (dictionaries, etc.), use pointer
            try writer.print("        pub const BaseType = *{s};\n", .{base});
        }
    } else {
        // Root interfaces have no base type - use null so FlattenedState produces void
        try writer.writeAll("        pub const BaseType = null;\n");
    }

    if (mixins.len > 0) {
        try writer.writeAll("        pub const MixinTypes = &.{\n");
        for (mixins) |mixin| {
            try writer.print("            {s},\n", .{mixin});
        }
        try writer.writeAll("        };\n");
    } else {
        try writer.writeAll("        pub const MixinTypes = &.{};\n");
    }

    // Write extended attributes
    if (extended_attrs.len > 0) {
        try writer.writeAll("        pub const extended_attributes = .{\n");
        for (extended_attrs) |attr| {
            try writer.print("            .{{ .name = \"{s}\"", .{attr.name});
            if (attr.rhs) |rhs| {
                try writer.writeAll(", .value = ");
                try writeExtendedAttributeValue(writer, rhs);
            }
            try writer.writeAll(" },\n");
        }
        try writer.writeAll("        };\n");
    } else {
        try writer.writeAll("        pub const extended_attributes = .{};\n");
    }

    // Extract [Exposed] context information
    var exposed_attr: ?types.ExtendedAttribute = null;
    for (extended_attrs) |attr| {
        if (std.mem.eql(u8, attr.name, "Exposed")) {
            exposed_attr = attr;
            break;
        }
    }

    if (exposed_attr) |exposed| {
        try writer.writeAll("        \n");
        try writer.writeAll("        /// Global contexts where this interface is exposed\n");
        if (exposed.rhs) |rhs| {
            switch (rhs) {
                .identifier => |id| {
                    if (std.mem.eql(u8, id, "*")) {
                        try writer.writeAll("        pub const exposed_in_all_contexts = true;\n");
                    } else {
                        try writer.print("        pub const exposed_in = .{{ .{s} = true }};\n", .{id});
                    }
                },
                .identifierList => |list| {
                    try writer.writeAll("        pub const exposed_in = .{\n");
                    for (list) |id| {
                        try writer.print("            .{s} = true,\n", .{id});
                    }
                    try writer.writeAll("        };\n");
                },
                else => {},
            }
        }
    }

    // Golden rule 2: the globals with no property for this interface's
    // interface object (interface_object_removals.zig). The bindings
    // subtract them; the interface stays exposed, its members with it.
    if (@import("interface_object_removals.zig").find(&@import("interface_object_removals.zig").table, interface_name)) |removal| {
        try writer.writeAll("\n        /// Globals with no interface object for this interface (golden rule 2:\n");
        try writer.writeAll("        /// src/webidl/codegen/interface_object_removals.zig); \"*\" is every global.\n");
        if (removal.globals) |globals| {
            try writer.writeAll("        pub const no_interface_object_in = .{");
            for (globals, 0..) |global, i| try writer.print("{s}\"{s}\"", .{ if (i == 0) " " else ", ", global });
            try writer.writeAll(" };\n");
        } else {
            try writer.writeAll("        pub const no_interface_object_in = .{\"*\"};\n");
        }
    }

    // Generate property hints for V8 bindings (avoids comptime reflection loops) - ONLY own properties
    try writer.writeAll("        \n");
    try writer.writeAll("        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,\n");
    try writer.writeAll("        /// and only those implemented (GH #216: webidl.exposure)\n");
    try writer.print("        pub const properties = webidl.exposure.attributes(\"{s}\", implemented, .{{\n", .{interface_name});
    {
        const extattr_mod = @import("extattr.zig");
        for (own_attributes) |attr| {
            // Write JS property name (original with hyphens)
            try writer.print("            .{{ \"{s}\", \"get_", .{attr.name});
            // Write sanitized getter name (hyphens -> underscores)
            try writeSanitizedName(writer, attr.name);
            // Check if this needs a setter: non-readonly OR [Replaceable] OR [PutForwards] OR [LegacyLenientSetter]
            const is_replaceable = extattr_mod.isReplaceable(attr.extAttrs);
            const has_put_forwards = extattr_mod.getPutForwards(attr.extAttrs) != null;
            const is_legacy_lenient_setter = extattr_mod.isLegacyLenientSetter(attr.extAttrs);
            if (!attr.readonly or is_replaceable or has_put_forwards or is_legacy_lenient_setter) {
                try writer.writeAll("\", \"set_");
                try writeSanitizedName(writer, attr.name);
                try writer.writeAll("\" },\n");
            } else {
                try writer.writeAll("\", null },\n");
            }
        }
    }
    try writer.writeAll("        });\n");

    // [SameObject]: the binding ties these children to their owner.
    if (!is_mixin) try writeSameObjectAttributes(writer, own_attributes, type_registry);
    // FrozenArray<T>: the binding knows the getter's array as one.
    if (!is_mixin) try writeFrozenArrayAttributes(writer, own_attributes, type_registry);
    // Fresh results: the binding frees what such a getter made when it
    // cannot wrap it.
    if (!is_mixin) try writeFreshResultAttributes(writer, interface_name, own_attributes, type_registry, &fresh_results.entries);
    // [SameObject] children declared made per miss: each entry this
    // interface or mixin declares must name one of its own attributes.
    try checkSameObjectChildren(interface_name, own_attributes, type_registry);

    // Generate [PutForwards] metadata for attributes with setter forwarding
    // Per WebIDL spec §4.3.10: [PutForwards=X] means setting the attribute
    // actually sets property X on the current value of the attribute
    {
        const extattr_mod = @import("extattr.zig");
        var has_put_forwards = false;

        // Check if any attributes have [PutForwards]
        for (own_attributes) |attr| {
            if (extattr_mod.getPutForwards(attr.extAttrs)) |_| {
                has_put_forwards = true;
                break;
            }
        }

        if (has_put_forwards) {
            try writer.writeAll("        \n");
            try writer.writeAll("        /// [PutForwards] attributes: setting the attribute forwards to a property on the value\n");
            try writer.writeAll("        /// Format: { \"attrName\", \"forwardedProperty\" }\n");
            // GH #216: only an exposed attribute's (its getter implemented).
            try writer.writeAll("        pub const put_forwards_attributes = webidl.exposure.rows(.{\n");
            for (own_attributes) |attr| {
                if (extattr_mod.getPutForwards(attr.extAttrs)) |forwarded| {
                    const getter = try sanitizeFunctionName(std.heap.page_allocator, attr.name);
                    defer if (getter.ptr != attr.name.ptr) std.heap.page_allocator.free(getter);
                    try writer.print("            .{{ implemented.get_{s}, .{{ \"{s}\", \"{s}\" }} }},\n", .{ getter, attr.name, forwarded });
                }
            }
            try writer.writeAll("        });\n");
        }
    }

    // Generate [LegacyLenientThis] metadata for attributes that should NOT throw on invalid this
    // Per WebIDL §4.3.10: [LegacyLenientThis] attributes return undefined (getter) or
    // silently return (setter) when called with invalid `this` values instead of throwing.
    {
        const extattr_mod = @import("extattr.zig");
        var has_lenient_this = false;

        // Check if any attributes have [LegacyLenientThis]
        for (own_attributes) |attr| {
            if (extattr_mod.isLegacyLenientThis(attr.extAttrs)) {
                has_lenient_this = true;
                break;
            }
        }

        if (has_lenient_this) {
            try writer.writeAll("        \n");
            try writer.writeAll("        /// [LegacyLenientThis] attributes: do NOT throw TypeError on invalid this\n");
            try writer.writeAll("        /// Getters return undefined, setters silently return\n");
            try writer.writeAll("        pub const lenient_this_attributes = .{\n");
            for (own_attributes) |attr| {
                if (extattr_mod.isLegacyLenientThis(attr.extAttrs)) {
                    try writer.print("            \"{s}\",\n", .{attr.name});
                }
            }
            try writer.writeAll("        };\n");
        }
    }

    // Generate [LegacyLenientSetter] metadata for readonly attributes with no-op setters
    // Per WebIDL §4.3.10: [LegacyLenientSetter] readonly attributes have setters that
    // silently do nothing - the setter steps are to return.
    {
        const extattr_mod = @import("extattr.zig");
        var has_lenient_setter = false;

        // Check if any attributes have [LegacyLenientSetter]
        for (own_attributes) |attr| {
            if (extattr_mod.isLegacyLenientSetter(attr.extAttrs)) {
                has_lenient_setter = true;
                break;
            }
        }

        if (has_lenient_setter) {
            try writer.writeAll("        \n");
            try writer.writeAll("        /// [LegacyLenientSetter] attributes: readonly with no-op setters\n");
            try writer.writeAll("        /// Setters silently do nothing (don't throw, don't modify)\n");
            try writer.writeAll("        pub const lenient_setter_attributes = .{\n");
            for (own_attributes) |attr| {
                if (extattr_mod.isLegacyLenientSetter(attr.extAttrs)) {
                    try writer.print("            \"{s}\",\n", .{attr.name});
                }
            }
            try writer.writeAll("        };\n");
        }
    }

    // Generate method hints - ONLY for own operations (not inherited)
    // Separate static methods from instance methods
    try writer.writeAll("        \n");
    try writer.writeAll("        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,\n");
    try writer.writeAll("        /// and only those implemented (GH #216: webidl.exposure)\n");
    try writer.writeAll("        pub const methods = webidl.exposure.operations(implemented, .{\n");
    for (own_operations) |op| {
        if (op.name) |name| {
            // Skip static methods - they go in static_methods
            if (op.static) continue;

            // Every named operation is a regular one, special or not
            // (isRegularOperation): getter item(), deleter removeItem().
            if (isRegularOperation(op)) {
                // WebIDL's `length`: the fewest required arguments of any
                // overload - "the length of the shortest argument list in the
                // effective overload set". For a single operation that is its
                // own count of required arguments.
                const arity = overloadArity(overload_ops, op);

                try writer.print("            .{{ \"{s}\", \"call_", .{name});
                try writeSanitizedName(writer, name);
                try writer.print("\", {d} }},\n", .{arity});
            }
        }
    }

    // Add toString method for stringifier interfaces (per WebIDL spec)
    // Bare stringifier declarations generate a toString() method that calls serialize
    // Stringifier attribute declarations generate a toString() method that returns the attribute
    var has_stringifier = false;
    for (own_operations) |op| {
        if (op.special) |special| {
            if (special == .stringifier and op.name == null) {
                try writer.writeAll("            .{ \"toString\", \"serialize\", 0 },\n");
                has_stringifier = true;
                break;
            }
        }
    }
    // Check for stringifier attribute (e.g., stringifier attribute USVString href)
    if (!has_stringifier) {
        for (own_attributes) |attr| {
            for (attr.extAttrs) |ext_attr| {
                if (std.mem.eql(u8, ext_attr.name, "Stringifier")) {
                    // toString() returns the stringifier attribute's getter
                    try writer.print("            .{{ \"toString\", \"get_{s}\", 0 }},\n", .{attr.name});
                    has_stringifier = true;
                    break;
                }
            }
            if (has_stringifier) break;
        }
    }

    try writer.writeAll("        });\n");

    // Generate static methods hints
    var has_static_methods = false;
    for (own_operations) |op| {
        if (op.static and op.name != null) {
            has_static_methods = true;
            break;
        }
    }

    if (has_static_methods) {
        try writer.writeAll("        \n");
        try writer.writeAll("        /// Static method binding hints for V8Interface (JS name, Zig function name, arity)\n");
        try writer.writeAll("        pub const static_methods = webidl.exposure.operations(implemented, .{\n");
        for (own_operations) |op| {
            if (op.static) {
                if (op.name) |name| {
                    // Count required (non-optional) parameters for arity
                    var arity: usize = 0;
                    for (op.arguments) |arg| {
                        if (!arg.optional) {
                            arity += 1;
                        }
                    }

                    // Static methods always use call_static_<name> convention
                    // This avoids collision with instance methods of the same name
                    try writer.print("            .{{ \"{s}\", \"call_static_", .{name});
                    try writeSanitizedName(writer, name);
                    try writer.print("\", {d} }},\n", .{arity});
                }
            }
        }
        try writer.writeAll("        });\n");
    }

    // Static attributes: accessor properties of the interface object, bound
    // through `get_static_<name>` / `set_static_<name>`.
    var has_static_attributes = false;
    for (own_attributes_and_statics) |attr| {
        if (attr.static) has_static_attributes = true;
    }
    if (has_static_attributes) {
        try writer.writeAll("        \n");
        try writer.writeAll("        /// Static attribute binding hints for V8Interface (JS name, getter fn name, setter fn name or null)\n");
        try writer.print("        pub const static_properties = webidl.exposure.attributes(\"{s}\", implemented, .{{\n", .{interface_name});
        for (own_attributes_and_statics) |attr| {
            if (!attr.static) continue;
            try writer.print("            .{{ \"{s}\", \"get_static_", .{attr.name});
            try writeSanitizedName(writer, attr.name);
            if (attr.readonly) {
                try writer.writeAll("\", null },\n");
            } else {
                try writer.writeAll("\", \"set_static_");
                try writeSanitizedName(writer, attr.name);
                try writer.writeAll("\" },\n");
            }
        }
        try writer.writeAll("        });\n");
    }

    // Generate constants metadata for V8 bindings
    // Filter out _skipped constants (these are placeholders for unsupported types)
    var has_real_constants = false;
    for (constants) |constant| {
        if (!std.mem.eql(u8, constant.name, "_skipped")) {
            has_real_constants = true;
            break;
        }
    }

    if (has_real_constants) {
        try writer.writeAll("        \n");
        try writer.writeAll("        /// Constants binding hints for V8Interface (JS name, getter fn name)\n");
        try writer.writeAll("        pub const constants = .{\n");
        for (constants) |constant| {
            if (!std.mem.eql(u8, constant.name, "_skipped")) {
                try writer.print("            .{{ \"{s}\", \"get_{s}\" }},\n", .{ constant.name, constant.name });
            }
        }
        try writer.writeAll("        };\n");
    }

    // Generate method override tracking for prototype chain optimization
    try writer.writeAll("        \n");
    try writer.writeAll("        /// Methods defined/overridden by this interface\n");
    try writer.writeAll("        pub const own_methods = .{\n");
    for (own_operations) |op| {
        if (op.name) |name| {
            // Every named operation is a regular one (isRegularOperation).
            if (isRegularOperation(op)) {
                try writer.print("            \"{s}\",\n", .{name});
            }
        }
    }

    // Add toString for stringifier interfaces (both bare stringifier and stringifier attribute)
    var has_tostring = false;
    for (own_operations) |op| {
        if (op.special) |special| {
            if (special == .stringifier and op.name == null) {
                try writer.writeAll("            \"toString\",\n");
                has_tostring = true;
                break;
            }
        }
    }
    // Check for stringifier attribute
    if (!has_tostring) {
        for (own_attributes) |attr| {
            for (attr.extAttrs) |ext_attr| {
                if (std.mem.eql(u8, ext_attr.name, "Stringifier")) {
                    try writer.writeAll("            \"toString\",\n");
                    has_tostring = true;
                    break;
                }
            }
            if (has_tostring) break;
        }
    }

    try writer.writeAll("        };\n");

    try writer.writeAll("        \n");
    try writer.writeAll("        /// Methods inherited from parent/mixins (rely on V8 prototype chain)\n");
    try writer.writeAll("        pub const inherited_methods = .{\n");
    // Inherited methods = all_operations - own_operations
    for (all_operations) |all_op| {
        if (all_op.name) |all_name| {
            if (isRegularOperation(all_op)) {
                // Check if this method is NOT in own_operations
                var is_own = false;
                for (own_operations) |own_op| {
                    if (own_op.name) |own_name| {
                        if (std.mem.eql(u8, all_name, own_name)) {
                            is_own = true;
                            break;
                        }
                    }
                }
                if (!is_own) {
                    try writer.print("            \"{s}\",\n", .{all_name});
                }
            }
        }
    }
    try writer.writeAll("        };\n");

    // Generate property classification for lazy loading optimization - ONLY own properties
    // Split properties into eager (frequently accessed) and lazy (rarely accessed)
    try writer.writeAll("        \n");
    try writer.writeAll("        /// Properties to define eagerly (frequently accessed) - ONLY own properties\n");
    try writer.print("        pub const eager_properties = webidl.exposure.attributes(\"{s}\", implemented, .{{\n", .{interface_name});
    {
        const extattr_mod_eager = @import("extattr.zig");
        for (own_attributes) |attr| {
            // Classify based on property name and extended attributes
            // For now, just use empty slice for ext attrs - classifier checks attr names internally
            const classification = property_classifier.classifyProperty(attr.name, &.{});
            if (classification == .eager) {
                try writer.print("            .{{ \"{s}\", \"get_", .{attr.name});
                try writeSanitizedName(writer, attr.name);
                // Check if this needs a setter: non-readonly OR [Replaceable] OR [PutForwards] OR [LegacyLenientSetter]
                const is_replaceable_eager = extattr_mod_eager.isReplaceable(attr.extAttrs);
                const has_put_forwards_eager = extattr_mod_eager.getPutForwards(attr.extAttrs) != null;
                const is_legacy_lenient_setter_eager = extattr_mod_eager.isLegacyLenientSetter(attr.extAttrs);
                if (!attr.readonly or is_replaceable_eager or has_put_forwards_eager or is_legacy_lenient_setter_eager) {
                    try writer.writeAll("\", \"set_");
                    try writeSanitizedName(writer, attr.name);
                    try writer.writeAll("\" },\n");
                } else {
                    try writer.writeAll("\", null },\n");
                }
            }
        }
    }
    try writer.writeAll("        });\n");

    try writer.writeAll("        \n");
    try writer.writeAll("        /// Properties to define lazily (rarely accessed) - ONLY own properties\n");
    try writer.print("        pub const lazy_properties = webidl.exposure.attributes(\"{s}\", implemented, .{{\n", .{interface_name});
    {
        const extattr_mod_lazy = @import("extattr.zig");
        for (own_attributes) |attr| {
            // Classify based on property name and extended attributes
            const classification = property_classifier.classifyProperty(attr.name, &.{});
            if (classification == .lazy) {
                try writer.print("            .{{ \"{s}\", \"get_", .{attr.name});
                try writeSanitizedName(writer, attr.name);
                // Check if this needs a setter: non-readonly OR [Replaceable] OR [PutForwards] OR [LegacyLenientSetter]
                const is_replaceable_lazy = extattr_mod_lazy.isReplaceable(attr.extAttrs);
                const has_put_forwards_lazy = extattr_mod_lazy.getPutForwards(attr.extAttrs) != null;
                const is_legacy_lenient_setter_lazy = extattr_mod_lazy.isLegacyLenientSetter(attr.extAttrs);
                if (!attr.readonly or is_replaceable_lazy or has_put_forwards_lazy or is_legacy_lenient_setter_lazy) {
                    try writer.writeAll("\", \"set_");
                    try writeSanitizedName(writer, attr.name);
                    try writer.writeAll("\" },\n");
                } else {
                    try writer.writeAll("\", null },\n");
                }
            }
        }
    }
    try writer.writeAll("        });\n");

    // Generate constructor hint: GH #216, an interface whose impl has no
    // constructor is not constructible ("Illegal constructor").
    try writer.writeAll("        \n");
    if (has_constructor) {
        try writer.writeAll("        pub const has_constructor = implemented.call_constructor;\n");
    } else {
        try writer.writeAll("        pub const has_constructor = false;\n");
    }

    // WebIDL 3.7.6/3.7.7: only annotated members are own,
    // non-configurable properties. A stringifier attribute's toString
    // operation shares its unforgeability (WebIDL stringifiers).
    // GH #216: each with the function whose `implemented` answer decides
    // whether it is exposed at all - a hidden member is no unforgeable own
    // property, so no instance is born with it (wrapper_cache's born-changed
    // rule reads this list).
    const Unforgeable = struct { name: []const u8, function: []const u8 };
    var unforgeable: std.ArrayList(Unforgeable) = .empty;
    defer {
        for (unforgeable.items) |u| std.heap.page_allocator.free(u.function);
        unforgeable.deinit(std.heap.page_allocator);
    }
    for (own_attributes) |attr| {
        if (!hasExtendedAttribute(attr.extAttrs, "LegacyUnforgeable")) continue;
        const getter = try sanitizeFunctionName(std.heap.page_allocator, attr.name);
        defer if (getter.ptr != attr.name.ptr) std.heap.page_allocator.free(getter);
        try unforgeable.append(std.heap.page_allocator, .{ .name = attr.name, .function = try std.fmt.allocPrint(std.heap.page_allocator, "get_{s}", .{getter}) });
        if (hasExtendedAttribute(attr.extAttrs, "Stringifier")) try unforgeable.append(std.heap.page_allocator, .{ .name = "toString", .function = try std.fmt.allocPrint(std.heap.page_allocator, "get_{s}", .{getter}) });
    }
    for (own_operations) |op| {
        if (op.static or !hasExtendedAttribute(op.extAttrs, "LegacyUnforgeable")) continue;
        const name = op.name orelse if (op.special == .stringifier) "toString" else continue;
        const function = if (op.name) |n| try std.fmt.allocPrint(std.heap.page_allocator, "call_{s}", .{n}) else try std.heap.page_allocator.dupe(u8, "serialize");
        try unforgeable.append(std.heap.page_allocator, .{ .name = name, .function = function });
    }
    if (unforgeable.items.len != 0) {
        try writer.writeAll("        pub const unforgeable_members = webidl.exposure.rows(.{");
        for (unforgeable.items, 0..) |u, i| {
            if (i != 0) try writer.writeAll(", ");
            try writer.print(".{{ implemented.{s}, \"{s}\" }}", .{ u.function, u.name });
        }
        try writer.writeAll("});\n");
    }

    // WebIDL 2.5.6: which function runs each special operation - an
    // anonymous one's delegate is gated, and the table says whether its impl
    // implements it.
    if (!is_mixin and !is_callback) if (special_ops) |model| try special_operations.writeMeta(writer, model, interface_name);

    // Its [SecureContext] members, which a non-secure realm hides.
    try writeSecureContextMembers(writer, own_attributes_and_statics, own_operations);
    try writeExposedMembers(writer, own_attributes_and_statics, own_operations, constants);

    // Generate iterable metadata if present
    if (iterable) |iter| {
        try writer.writeAll("        \n");
        try writer.writeAll("        /// Iterable declaration (for Symbol.iterator support)\n");
        try writer.writeAll("        pub const iterable = .{\n");

        // Value type (always present)
        try writer.writeAll("            .value_type = \"");
        try writeIDLType(writer, iter.valueType orelse iter.keyType);
        try writer.writeAll("\",\n");

        // Key type (only for pair iterables)
        if (iter.valueType != null) {
            try writer.writeAll("            .key_type = \"");
            try writeIDLType(writer, iter.keyType);
            try writer.writeAll("\",\n");
        } else {
            try writer.writeAll("            .key_type = null,\n");
        }

        try writer.writeAll("        };\n");
    }

    if (setlike) |set| try @import("setlike.zig").writeMeta(writer, set);
    if (maplike) |map| try @import("maplike.zig").writeMeta(writer, map);

    // Generate async_iterable metadata if present
    if (async_iterable) |async_iter| {
        try writer.writeAll("        \n");
        try writer.writeAll("        /// Async iterable declaration (for Symbol.asyncIterator support)\n");
        try writer.writeAll("        pub const async_iterable = .{\n");

        // Value type (always present)
        try writer.writeAll("            .value_type = \"");
        try writeIDLType(writer, async_iter.valueType orelse async_iter.keyType);
        try writer.writeAll("\",\n");

        // Key type (only for pair async iterables)
        if (async_iter.valueType != null) {
            try writer.writeAll("            .key_type = \"");
            try writeIDLType(writer, async_iter.keyType);
            try writer.writeAll("\",\n");
        } else {
            try writer.writeAll("            .key_type = null,\n");
        }

        // Options type (if arguments present)
        if (async_iter.arguments.len > 0) {
            // For ReadableStream: async_iterable<any>(optional ReadableStreamIteratorOptions options = {});
            // Extract the type from the first argument
            const first_arg = async_iter.arguments[0];
            try writer.writeAll("            .options_type = \"");
            try writeIDLType(writer, first_arg.idlType);
            try writer.writeAll("\",\n");
        } else {
            try writer.writeAll("            .options_type = null,\n");
        }

        try writer.writeAll("        };\n");
    }

    // Generate unscopables list for [Unscopable] extended attribute
    // Check attributes and operations for [Unscopable] and collect their names
    const extattr = @import("extattr.zig");
    var has_unscopables = false;

    // Check own_attributes for [Unscopable]
    for (own_attributes) |attr| {
        if (extattr.isUnscopable(attr.extAttrs)) {
            has_unscopables = true;
            break;
        }
    }

    // Check own_operations for [Unscopable]
    if (!has_unscopables) {
        for (own_operations) |op| {
            if (extattr.isUnscopable(op.extAttrs)) {
                has_unscopables = true;
                break;
            }
        }
    }

    if (has_unscopables) {
        try writer.writeAll("        \n");
        try writer.writeAll("        /// Members marked with [Unscopable] extended attribute\n");
        try writer.writeAll("        pub const unscopables = .{\n");

        // Output unscopable attribute names
        for (own_attributes) |attr| {
            if (extattr.isUnscopable(attr.extAttrs)) {
                try writer.print("            \"{s}\",\n", .{attr.name});
            }
        }

        // Output unscopable operation names
        for (own_operations) |op| {
            if (op.name) |name| {
                if (extattr.isUnscopable(op.extAttrs)) {
                    try writer.print("            \"{s}\",\n", .{name});
                }
            }
        }

        try writer.writeAll("        };\n");
    }

    try writer.writeAll("    };\n\n");
}

/// Write extended attribute value (RHS)
pub fn writeExtendedAttributeValue(writer: anytype, rhs: types.ExtAttrRHS) !void {
    switch (rhs) {
        .identifier => |id| {
            try writer.print(".{{ .identifier = \"{s}\" }}", .{id});
        },
        .identifierList => |list| {
            try writer.writeAll(".{ .identifier_list = &.{ ");
            for (list, 0..) |id, i| {
                if (i > 0) try writer.writeAll(", ");
                try writer.print("\"{s}\"", .{id});
            }
            try writer.writeAll(" } }");
        },
        .string => |s| {
            try writer.print(".{{ .string = \"{s}\" }}", .{s});
        },
        .integer => |n| {
            try writer.print(".{{ .integer = {d} }}", .{n});
        },
    }
}

/// Write a sanitized name (hyphens replaced with underscores for Zig identifiers)
fn writeSanitizedName(writer: anytype, name: []const u8) !void {
    for (name) |c| {
        if (c == '-') {
            try writer.writeByte('_');
        } else {
            try writer.writeByte(c);
        }
    }
}

/// Parse a union type string like "(Type1 or Type2 or Type3)" into member types
/// Returns a slice of type name strings (caller must free)
fn parseUnionTypeString(allocator: std.mem.Allocator, union_str: []const u8) ![][]const u8 {
    // Strip leading '(' and trailing ')'
    if (!std.mem.startsWith(u8, union_str, "(") or !std.mem.endsWith(u8, union_str, ")")) {
        // Not a union type string
        return &[_][]const u8{};
    }

    const inner = union_str[1 .. union_str.len - 1];

    // Split by " or "
    var members = std.ArrayList([]const u8).empty;
    defer members.deinit(allocator);

    var it = std.mem.splitSequence(u8, inner, " or ");
    while (it.next()) |member| {
        const trimmed = std.mem.trim(u8, member, " \t");
        if (trimmed.len > 0) {
            try members.append(allocator, try allocator.dupe(u8, trimmed));
        }
    }

    return members.toOwnedSlice(allocator);
}

/// Write a WebIDL union type as a Zig tagged union (from type name strings)
fn writeUnionTypeFromStrings(writer: anytype, member_types: [][]const u8) !void {
    try writer.writeAll("union(enum) {\n");

    for (member_types) |type_name| {
        // Check if nullable (ends with ?)
        var base_type = type_name;
        var is_nullable = false;

        if (type_name.len > 0 and type_name[type_name.len - 1] == '?') {
            base_type = type_name[0 .. type_name.len - 1];
            is_nullable = true;
        }

        // Generate variant name from type name
        const variant_name = try sanitizeVariantName(base_type);

        try writer.writeAll("                ");
        try writer.print("{s}: ", .{variant_name});

        // Add nullable prefix if needed
        if (is_nullable) {
            try writer.writeAll("?");
        }

        // Write the member type
        try writeZigType(writer, base_type);
        try writer.writeAll(",\n");
    }

    try writer.writeAll("            }");
}

/// Write a WebIDL union type as a Zig tagged union
///
/// Generates: union(enum) { TypeName: Type, ... }
/// Each member type becomes a variant with a sanitized name
fn writeUnionType(writer: anytype, union_types: []const types.IDLType) !void {
    try writer.writeAll("union(enum) {\n");

    for (union_types) |member_type| {
        // Get the base type name (strip nullable marker)
        var type_name = member_type.type;
        var is_nullable = member_type.nullable;

        // Strip trailing '?' if present
        if (type_name.len > 0 and type_name[type_name.len - 1] == '?') {
            type_name = type_name[0 .. type_name.len - 1];
            is_nullable = true;
        }

        // Generate variant name from type name
        // Use the type name as variant name (sanitized for Zig)
        const variant_name = try sanitizeVariantName(type_name);

        try writer.writeAll("                ");
        try writer.print("{s}: ", .{variant_name});

        // Add nullable prefix if needed
        if (is_nullable) {
            try writer.writeAll("?");
        }

        // Write the member type
        try writeZigType(writer, type_name);
        try writer.writeAll(",\n");
    }

    try writer.writeAll("            }");
}

/// Sanitize a type name for use as a union variant name
/// Converts "DOMString" → "DOMString", "unsigned long" → "unsigned_long", etc.
/// Escapes Zig keywords like "undefined" → "@\"undefined\""
fn sanitizeVariantName(type_name: []const u8) ![]const u8 {
    // Escape Zig keywords
    if (std.mem.eql(u8, type_name, "undefined")) {
        return "@\"undefined\"";
    }

    // For primitive types with spaces, replace spaces with underscores
    // For interface types, use as-is
    if (std.mem.indexOfScalar(u8, type_name, ' ')) |_| {
        // Has spaces - create sanitized version
        const allocator = std.heap.page_allocator;
        var result = try allocator.alloc(u8, type_name.len);
        for (type_name, 0..) |c, i| {
            result[i] = if (c == ' ') '_' else c;
        }
        return result;
    }
    return type_name;
}

/// Write a Zig type from a structured IDLType
///
/// This function correctly handles all WebIDL type constructs by inspecting
/// the structured IDLType representation from the parser, rather than trying
/// to parse type strings.
///
/// Handles:
/// - Primitives: boolean → bool, long → i32, double → f64, etc.
/// - Strings: DOMString → runtime.DOMString, etc.
/// - Interfaces: Node, Element, etc. (preserved as-is)
/// - Sequences: sequence<T> → runtime.sequence(T)
/// - FrozenArray: FrozenArray<T> → runtime.FrozenArray(T)
/// - ObservableArray: ObservableArray<T> → runtime.ObservableArray(T)
/// - Promise: Promise<T> → runtime.Promise(T)
/// - Record: record<K,V> → runtime.record(K, V)
/// - Union types: (A or B) → union(enum) { A: A, B: B }
/// - Nullable types: T? → ?T
///
/// This is the canonical way to generate Zig types from WebIDL.
fn writeIDLType(writer: anytype, idl_type: types.IDLType) !void {
    // Handle sequence<T> - check both structured and generic forms
    if (idl_type.sequence) |inner| {
        // Structured form: sequence pointer to inner IDLType
        try writer.writeAll("runtime.sequence(");
        try writeIDLType(writer, inner.*);
        try writer.writeAll(")");
        return;
    } else if (std.mem.eql(u8, idl_type.type, "sequence")) {
        // Generic form: type="sequence", generic="T"
        if (idl_type.generic) |generic_param| {
            try writer.writeAll("runtime.sequence(");
            // Recursively handle the generic parameter - might contain nested generics
            // Use writeZigType to handle "FrozenArray<T>" syntax
            try writeZigType(writer, generic_param);
            try writer.writeAll(")");
            return;
        }
        // Malformed: sequence without parameter - shouldn't happen
        try writer.writeAll("runtime.JSValue /* malformed sequence */");
        return;
    }

    // Handle Promise<T>
    if (std.mem.eql(u8, idl_type.type, "Promise")) {
        if (idl_type.generic) |generic_param| {
            try writer.writeAll("runtime.Promise(");
            // Recursively handle the generic parameter
            try writeZigType(writer, generic_param);
            try writer.writeAll(")");
            return;
        }
        // Malformed: Promise without parameter
        try writer.writeAll("runtime.JSValue /* malformed Promise */");
        return;
    }

    // Handle FrozenArray<T>
    if (std.mem.eql(u8, idl_type.type, "FrozenArray")) {
        if (idl_type.generic) |generic_param| {
            try writer.writeAll("runtime.FrozenArray(");
            // Recursively handle the generic parameter
            try writeZigType(writer, generic_param);
            try writer.writeAll(")");
            return;
        }
        // Malformed: FrozenArray without parameter
        try writer.writeAll("runtime.JSValue /* malformed FrozenArray */");
        return;
    }

    // Handle ObservableArray<T>
    if (std.mem.eql(u8, idl_type.type, "ObservableArray")) {
        if (idl_type.generic) |generic_param| {
            try writer.writeAll("runtime.ObservableArray(");
            // Recursively handle the generic parameter
            try writeZigType(writer, generic_param);
            try writer.writeAll(")");
            return;
        }
        // Malformed: ObservableArray without parameter
        try writer.writeAll("runtime.JSValue /* malformed ObservableArray */");
        return;
    }

    // Handle record<K, V>
    if (idl_type.record) |rec| {
        // Structured form: record with key/value pointers
        try writer.writeAll("runtime.record(");
        try writeIDLType(writer, rec.key.*);
        try writer.writeAll(", ");
        try writeIDLType(writer, rec.value.*);
        try writer.writeAll(")");
        return;
    } else if (std.mem.eql(u8, idl_type.type, "record")) {
        // Generic form would have comma-separated generics
        // This is complex - fall back to string handler
        if (idl_type.generic) |_| {
            // Reconstruct the string form
            const full_type = try std.fmt.allocPrint(std.heap.page_allocator, "{s}<{s}>", .{ idl_type.type, idl_type.generic.? });
            defer std.heap.page_allocator.free(full_type);
            try writeZigType(writer, full_type);
            return;
        }
    }

    // Handle union types
    if (idl_type.unionTypes) |union_types| {
        // Check for (TrustedType or DOMString/USVString) pattern
        // TrustedTypes are not yet implemented, so we treat these as plain strings
        if (isTrustedTypeOrStringUnion(union_types)) {
            try writer.writeAll(trustedUnionStringType(union_types, "runtime.USVString", "DOMString"));
            return;
        }
        // Check for (Node or DOMString) pattern used by DOM mutation methods
        if (isNodeOrDOMStringUnion(union_types)) {
            try writer.writeAll("mixins.ParentNode.NodeOrString");
            return;
        }
        // Other union types use runtime.JSValue for type safety
        // The JSValue tagged union preserves type information at runtime
        // and allows proper JavaScript value handling
        try writer.writeAll("runtime.JSValue");
        return;
    }

    // Check if type string has parameterized syntax (e.g., "FrozenArray<T>")
    // This handles cases where parser stored string form
    if (std.mem.indexOfScalar(u8, idl_type.type, '<')) |_| {
        // Delegate to string-based handler
        try writeZigType(writer, idl_type.type);
        return;
    }

    // Base type - use simple mapping
    const zig_type = idlTypeToZig(idl_type.type);
    try writer.writeAll(zig_type);
}

/// Map WebIDL type to Zig type (string-based, deprecated)
///
/// Converts WebIDL type names to their Zig equivalents.
/// Preserves exact casing from WebIDL for interface types.
/// Returns either a primitive type or the interface name as-is.
/// Write a Zig type to the writer, handling parameterized generic types
///
/// NOTE: This function is deprecated in favor of writeIDLType() which works
/// with structured IDLType. This is kept for backward compatibility with
/// code that needs to handle pre-concatenated type strings.
fn writeZigType(writer: anytype, idl_type_name: []const u8) !void {
    // Check if this is a parameterized generic type (e.g., FrozenArray<DOMString>)
    if (std.mem.indexOfScalar(u8, idl_type_name, '<')) |open_bracket| {
        const wrapper_type = idl_type_name[0..open_bracket];

        // Find the closing bracket
        if (std.mem.lastIndexOfScalar(u8, idl_type_name, '>')) |close_bracket| {
            const inner_type = idl_type_name[open_bracket + 1 .. close_bracket];

            // Map WebIDL parameterized types to Zig types
            if (std.mem.eql(u8, wrapper_type, "FrozenArray")) {
                // FrozenArray<T> -> runtime.FrozenArray(T)
                try writer.writeAll("runtime.FrozenArray(");
                try writeZigType(writer, inner_type);
                try writer.writeAll(")");
                return;
            } else if (std.mem.eql(u8, wrapper_type, "sequence")) {
                // sequence<T> -> runtime.sequence(T)
                try writer.writeAll("runtime.sequence(");
                try writeZigType(writer, inner_type);
                try writer.writeAll(")");
                return;
            } else if (std.mem.eql(u8, wrapper_type, "ObservableArray")) {
                // ObservableArray<T> -> runtime.ObservableArray(T)
                try writer.writeAll("runtime.ObservableArray(");
                try writeZigType(writer, inner_type);
                try writer.writeAll(")");
                return;
            } else if (std.mem.eql(u8, wrapper_type, "Promise")) {
                // Promise<T> -> runtime.Promise(T)
                try writer.writeAll("runtime.Promise(");
                try writeZigType(writer, inner_type);
                try writer.writeAll(")");
                return;
            } else if (std.mem.eql(u8, wrapper_type, "record")) {
                // record<K,V> -> runtime.record(K, V)
                // Note: Per WebIDL spec, "Records must not be used as the type of an
                // attribute or constant." So this should never appear in State structs.
                // This handles the case of malformed IDL or future spec changes.
                // Records are used in: operation params, return types, and dictionary members.

                // Parse out K and V from "K, V"
                if (std.mem.indexOfScalar(u8, inner_type, ',')) |comma_pos| {
                    const key_type = std.mem.trim(u8, inner_type[0..comma_pos], " \t");
                    const value_type = std.mem.trim(u8, inner_type[comma_pos + 1 ..], " \t");

                    try writer.writeAll("runtime.record(");
                    try writeZigType(writer, key_type);
                    try writer.writeAll(", ");
                    try writeZigType(writer, value_type);
                    try writer.writeAll(")");
                    return;
                }

                // Malformed record type, fall back to runtime.JSValue for type safety
                try writer.writeAll("runtime.JSValue");
                return;
            }
        }

        // Unknown or malformed parameterized type - use runtime.JSValue for type safety
        try writer.writeAll("runtime.JSValue");
        return;
    }

    // Non-parameterized type - use the simple mapping
    const zig_type = idlTypeToZig(idl_type_name);
    try writer.writeAll(zig_type);
}

fn idlTypeToZig(idl_type_name: []const u8) []const u8 {
    // Map primitive types - both with spaces and collapsed forms
    // The parser sometimes produces collapsed forms like "unsignedlong" instead of "unsigned long"
    if (std.mem.eql(u8, idl_type_name, "boolean")) {
        return "bool";
    } else if (std.mem.eql(u8, idl_type_name, "byte")) {
        return "i8";
    } else if (std.mem.eql(u8, idl_type_name, "octet")) {
        return "u8";
    } else if (std.mem.eql(u8, idl_type_name, "short")) {
        return "i16";
    } else if (std.mem.eql(u8, idl_type_name, "unsigned short") or std.mem.eql(u8, idl_type_name, "unsignedshort")) {
        return "u16";
    } else if (std.mem.eql(u8, idl_type_name, "long")) {
        return "i32";
    } else if (std.mem.eql(u8, idl_type_name, "unsigned long") or std.mem.eql(u8, idl_type_name, "unsignedlong")) {
        return "u32";
    } else if (std.mem.eql(u8, idl_type_name, "long long") or std.mem.eql(u8, idl_type_name, "longlong")) {
        return "i64";
    } else if (std.mem.eql(u8, idl_type_name, "unsigned long long") or std.mem.eql(u8, idl_type_name, "unsignedlonglong")) {
        return "u64";
    } else if (std.mem.eql(u8, idl_type_name, "float")) {
        return "f32";
    } else if (std.mem.eql(u8, idl_type_name, "unrestricted float") or std.mem.eql(u8, idl_type_name, "unrestrictedfloat")) {
        return "f32";
    } else if (std.mem.eql(u8, idl_type_name, "double")) {
        return "f64";
    } else if (std.mem.eql(u8, idl_type_name, "unrestricted double") or std.mem.eql(u8, idl_type_name, "unrestricteddouble")) {
        return "f64";
    } else if (std.mem.eql(u8, idl_type_name, "DOMString")) {
        return "runtime.DOMString";
    } else if (std.mem.eql(u8, idl_type_name, "ByteString")) {
        return "runtime.ByteString";
    } else if (std.mem.eql(u8, idl_type_name, "USVString")) {
        return "runtime.USVString";
    } else if (std.mem.eql(u8, idl_type_name, "object")) {
        return "runtime.JSValue";
    } else if (std.mem.eql(u8, idl_type_name, "any")) {
        return "runtime.JSValue";
    } else if (std.mem.eql(u8, idl_type_name, "void")) {
        return "void";
    } else if (std.mem.eql(u8, idl_type_name, "undefined")) {
        return "void";
        // JavaScript built-in types (provided by V8, not WebIDL interfaces)
    } else if (std.mem.eql(u8, idl_type_name, "ArrayBuffer")) {
        return "runtime.ArrayBuffer";
    } else if (std.mem.eql(u8, idl_type_name, "SharedArrayBuffer")) {
        return "runtime.SharedArrayBuffer";
    } else if (std.mem.eql(u8, idl_type_name, "DataView")) {
        return "runtime.DataView";
    } else if (std.mem.eql(u8, idl_type_name, "Int8Array")) {
        return "runtime.Int8Array";
    } else if (std.mem.eql(u8, idl_type_name, "Int16Array")) {
        return "runtime.Int16Array";
    } else if (std.mem.eql(u8, idl_type_name, "Int32Array")) {
        return "runtime.Int32Array";
    } else if (std.mem.eql(u8, idl_type_name, "Uint8Array")) {
        return "runtime.Uint8Array";
    } else if (std.mem.eql(u8, idl_type_name, "Uint8ClampedArray")) {
        return "runtime.Uint8ClampedArray";
    } else if (std.mem.eql(u8, idl_type_name, "Uint16Array")) {
        return "runtime.Uint16Array";
    } else if (std.mem.eql(u8, idl_type_name, "Uint32Array")) {
        return "runtime.Uint32Array";
    } else if (std.mem.eql(u8, idl_type_name, "Float32Array")) {
        return "runtime.Float32Array";
    } else if (std.mem.eql(u8, idl_type_name, "Float64Array")) {
        return "runtime.Float64Array";
    } else if (std.mem.eql(u8, idl_type_name, "BigInt64Array")) {
        return "runtime.BigInt64Array";
    } else if (std.mem.eql(u8, idl_type_name, "BigUint64Array")) {
        return "runtime.BigUint64Array";
        // FrozenArray<T> - immutable array type in WebIDL
        // For toJSON, these serialize as JavaScript arrays
    } else if (std.mem.eql(u8, idl_type_name, "FrozenArray")) {
        return "runtime.JSValue";
        // sequence<T> - also maps to array
    } else if (std.mem.eql(u8, idl_type_name, "sequence")) {
        return "runtime.JSValue";
    } else {
        // Interface types - preserve exact casing from WebIDL
        // These will be forward references (e.g., Node, Element, etc.)
        // Note: Parameterized types are handled by writeZigType()
        return idl_type_name;
    }
}

/// Write State struct with fields from attributes
///
/// Generates a struct with fields for each attribute, using:
/// - Exact attribute names from WebIDL (preserving casing)
/// - Mapped Zig types for the attribute types
/// - Optional types (?) for nullable attributes
///
/// Example output:
/// ```zig
/// pub const State = struct {
///     namespaceURI: ?runtime.DOMString = null,
///     prefix: ?runtime.DOMString = null,
///     localName: runtime.DOMString,
///     tagName: runtime.DOMString,
///     id: runtime.DOMString = runtime.DOMString.initEmpty(),
/// };
/// ```
pub fn writeStateStruct(
    writer: anytype,
    attributes: []const types.Attribute,
) !void {
    try writer.writeAll("    pub const State = struct {");

    // Check if we have any non-static attributes
    var has_fields = false;
    for (attributes) |attr| {
        if (!attr.static) {
            has_fields = true;
            break;
        }
    }

    if (!has_fields) {
        // Empty struct for interfaces with no own instance attributes
        try writer.writeAll(" };\n\n");
        return;
    }

    try writer.writeAll("\n");

    // Write a field for each attribute
    for (attributes) |attr| {
        // Skip static attributes - they're not stored in instance state
        if (attr.static) continue;

        // Check if type name ends with '?' (parser includes it in type string)
        var type_name = attr.idlType.type;
        var is_nullable = attr.idlType.nullable;

        // WORKAROUND: Parser includes '?' in type name, strip it
        if (type_name.len > 0 and type_name[type_name.len - 1] == '?') {
            type_name = type_name[0 .. type_name.len - 1];
            is_nullable = true;
        }

        const zig_type = idlTypeToZig(type_name);

        // Preserve exact casing from WebIDL for field name
        const field_name = attr.name;

        // Write field with proper escaping if needed
        try writer.writeAll("        ");
        try writeEscapedIdentifier(writer, field_name);

        // Add nullability if the IDL type is nullable
        if (is_nullable) {
            // Nullable: ?T with null default
            try writer.print(": ?{s} = null,\n", .{zig_type});
        } else {
            // Non-nullable: use undefined default (impl will initialize properly)
            try writer.print(": {s} = undefined,\n", .{zig_type});
        }
    }

    try writer.writeAll("    };\n\n");
}

/// Where a State's IDL attributes live.
pub const AttributeStorage = enum {
    /// A slot per attribute in the generated State (the default).
    state,
    /// The impl keeps every attribute's storage itself: the State holds only
    /// `_internal` and the `cached_*` [SameObject] caches.
    impl,
};

pub const StateOptions = struct {
    attribute_storage: AttributeStorage = .state,
    /// With `.attribute_storage = .state`: the only attributes that get a
    /// slot (`stateSlotsOf`); null gives every attribute one.
    slots: ?[]const []const u8 = null,
    /// Whose State it is: an element's family-wide [SameObject] caches live
    /// in its rare data, not here (`sameObjectPlace`).
    owner: SameObjectOwner = .{},
};

/// The roots of the families whose impls keep every attribute's storage
/// themselves (lane perf2, batch 3: Z1). An IDL attribute is an accessor
/// (WebIDL 3.7.6), and every Node-family impl reads its attributes from its
/// InternalState, ElementData or NodeBase - as Blink's Element::id() reads
/// its ElementData and WebKit's the same; none reads a State field of the
/// attribute's name (grep `.own.` over src/ and tests/, 2026-11-06: the 52
/// files that use State slots as storage are Events, geometry, Request,
/// WebSocket and the like, none a Node). A slot per attribute was memory every
/// node paid and nothing read: a div's State was 1,376 B in a 2,048-byte
/// block, 104 B without them. Add a root only after checking every impl of
/// its family; a remaining reader is a compile error.
const attribute_storage_family_roots = [_][]const u8{"Node"};

/// The attribute slots impls store attributes in (lane cg1 batch 1, step 2):
/// a generated State keeps these and no other. The compile proof - every
/// slot of every interface dropped, then the runners, every test binary,
/// test-browser, gc_bench and the console compiled, again until no error was
/// left (Zig reports one error per function body) - named 223 slots read or
/// written, in 47 impls and one test, on these 44 interfaces' own levels. The
/// other 3,380 of the 3,603 generated slots (829 States, mixin modules
/// included: 44,954 bytes of own levels) were memory each object paid and
/// nothing read - CSSStyleProperties' cssText 24 + length 4 + parentRule 8 +
/// cssFloat 24 of its 72 bytes, Event's srcElement, currentTarget,
/// eventPhase and isTrusted. An IDL attribute is an accessor (WebIDL 3.7.6):
/// its getter runs the impl's steps, which compute the value or read the
/// impl's own storage. A read of a slot not listed here is a compile error;
/// an impl that stores a new attribute in its State adds it here. A listed
/// slot only written (Event's cancelBubble, written by its descendants'
/// inits) is the impl owners' to remove with its writes.
pub const StateSlots = struct { interface: []const u8, attributes: []const []const u8 };
const state_storage_slots = [_]StateSlots{
    .{ .interface = "AnimationEvent", .attributes = &.{ "animationName", "elapsedTime", "pseudoElement", "animation" } },
    .{ .interface = "AnimationPlaybackEvent", .attributes = &.{ "currentTime", "timelineTime" } },
    .{ .interface = "BeforeUnloadEvent", .attributes = &.{"returnValue"} },
    .{ .interface = "CloseEvent", .attributes = &.{ "wasClean", "code", "reason" } },
    .{ .interface = "DOMMatrixReadOnly", .attributes = &.{ "m11", "m12", "m13", "m14", "m21", "m22", "m23", "m24", "m31", "m32", "m33", "m34", "m41", "m42", "m43", "m44", "is2D" } },
    .{ .interface = "DOMPointReadOnly", .attributes = &.{ "x", "y", "z", "w" } },
    .{ .interface = "DOMQuad", .attributes = &.{ "p1", "p2", "p3", "p4" } },
    .{ .interface = "DOMRectList", .attributes = &.{"length"} },
    .{ .interface = "DOMRectReadOnly", .attributes = &.{ "x", "y", "width", "height" } },
    .{ .interface = "DOMTokenList", .attributes = &.{ "length", "value" } },
    .{ .interface = "ElementInternals", .attributes = &.{ "role", "ariaAtomic", "ariaAutoComplete", "ariaBrailleLabel", "ariaBrailleRoleDescription", "ariaBusy", "ariaChecked", "ariaColCount", "ariaColIndex", "ariaColIndexText", "ariaColSpan", "ariaCurrent", "ariaDescription", "ariaDisabled", "ariaExpanded", "ariaHasPopup", "ariaHidden", "ariaInvalid", "ariaKeyShortcuts", "ariaLabel", "ariaLevel", "ariaLive", "ariaModal", "ariaMultiLine", "ariaMultiSelectable", "ariaOrientation", "ariaPlaceholder", "ariaPosInSet", "ariaPressed", "ariaReadOnly", "ariaRelevant", "ariaRequired", "ariaRoleDescription", "ariaRowCount", "ariaRowIndex", "ariaRowIndexText", "ariaRowSpan", "ariaSelected", "ariaSetSize", "ariaSort", "ariaValueMax", "ariaValueMin", "ariaValueNow", "ariaValueText" } },
    .{ .interface = "Event", .attributes = &.{ "type", "cancelBubble", "bubbles", "cancelable", "returnValue", "defaultPrevented", "composed", "timeStamp" } },
    .{ .interface = "FetchLaterResult", .attributes = &.{"activated"} },
    .{ .interface = "HTMLCollection", .attributes = &.{"length"} },
    .{ .interface = "HashChangeEvent", .attributes = &.{ "oldURL", "newURL" } },
    .{ .interface = "IntersectionObserver", .attributes = &.{ "rootMargin", "scrollMargin", "delay", "trackVisibility" } },
    .{ .interface = "IntersectionObserverEntry", .attributes = &.{ "time", "rootBounds", "boundingClientRect", "intersectionRect", "isIntersecting", "isVisible", "intersectionRatio", "target" } },
    .{ .interface = "MediaError", .attributes = &.{ "code", "message" } },
    .{ .interface = "MediaQueryListEvent", .attributes = &.{ "media", "matches" } },
    .{ .interface = "MessageChannel", .attributes = &.{ "port1", "port2" } },
    .{ .interface = "MessageEvent", .attributes = &.{ "data", "origin", "lastEventId", "source", "ports" } },
    .{ .interface = "MouseEvent", .attributes = &.{ "screenX", "screenY", "clientX", "clientY", "layerX", "layerY", "ctrlKey", "shiftKey", "altKey", "metaKey", "button", "buttons", "pageX", "pageY", "x", "y", "offsetX", "offsetY", "movementX", "movementY" } },
    .{ .interface = "NamedNodeMap", .attributes = &.{"length"} },
    .{ .interface = "NavigateEvent", .attributes = &.{ "navigationType", "destination", "canIntercept", "userInitiated", "hashChange", "signal", "formData", "downloadRequest", "info", "hasUAVisualTransition", "sourceElement" } },
    .{ .interface = "NavigationCurrentEntryChangeEvent", .attributes = &.{ "navigationType", "from" } },
    .{ .interface = "NavigationTransition", .attributes = &.{ "navigationType", "from", "to", "committed", "finished" } },
    .{ .interface = "NodeList", .attributes = &.{"length"} },
    .{ .interface = "PageRevealEvent", .attributes = &.{"viewTransition"} },
    .{ .interface = "PageSwapEvent", .attributes = &.{ "activation", "viewTransition" } },
    .{ .interface = "PageTransitionEvent", .attributes = &.{"persisted"} },
    .{ .interface = "PointerEvent", .attributes = &.{ "pointerId", "width", "height", "pressure", "tangentialPressure", "tiltX", "tiltY", "twist", "altitudeAngle", "azimuthAngle", "pointerType", "isPrimary", "persistentDeviceId" } },
    .{ .interface = "PopStateEvent", .attributes = &.{ "state", "hasUAVisualTransition" } },
    .{ .interface = "ProgressEvent", .attributes = &.{ "lengthComputable", "loaded", "total" } },
    .{ .interface = "QuotaExceededError", .attributes = &.{ "quota", "requested" } },
    .{ .interface = "Request", .attributes = &.{ "signal", "body" } },
    .{ .interface = "Response", .attributes = &.{"body"} },
    .{ .interface = "SecurityPolicyViolationEvent", .attributes = &.{ "documentURI", "referrer", "blockedURI", "effectiveDirective", "violatedDirective", "originalPolicy", "sourceFile", "sample", "disposition", "statusCode", "lineNumber", "columnNumber" } },
    .{ .interface = "TextDecoder", .attributes = &.{ "encoding", "fatal", "ignoreBOM" } },
    .{ .interface = "TextEncoder", .attributes = &.{"encoding"} },
    .{ .interface = "TimeRanges", .attributes = &.{"length"} },
    .{ .interface = "TransitionEvent", .attributes = &.{ "propertyName", "elapsedTime", "pseudoElement", "animation" } },
    .{ .interface = "UIEvent", .attributes = &.{ "view", "detail", "sourceCapabilities", "which" } },
    .{ .interface = "WebSocket", .attributes = &.{ "url", "readyState", "bufferedAmount", "extensions", "protocol", "binaryType" } },
    .{ .interface = "WheelEvent", .attributes = &.{ "deltaX", "deltaY", "deltaZ", "deltaMode" } },
};

/// The slots `interface_name`'s State keeps, or null when its impl keeps
/// every attribute's storage itself.
pub fn stateSlotsOf(interface_name: []const u8) ?[]const []const u8 {
    for (state_storage_slots) |entry| {
        if (std.mem.eql(u8, entry.interface, interface_name)) return entry.attributes;
    }
    return null;
}

/// Whether `interface_name`'s impl keeps every attribute's storage itself,
/// so its generated State keeps no attribute slots (`AttributeStorage.impl`):
/// a Node-family interface (a family root above, or one inheriting from it,
/// along the IR's inheritance chain - the one Meta.ParentInterface encodes),
/// and every interface `state_storage_slots` does not list.
pub fn implKeepsAttributeStorage(model: *const ir.IR, interface_name: []const u8) bool {
    var name = interface_name;
    // A chain is a handful deep; the bound only stops a malformed cycle.
    for (0..64) |_| {
        for (attribute_storage_family_roots) |root| {
            if (std.mem.eql(u8, name, root)) return true;
        }
        const iface = model.interfaces.get(name) orelse break;
        name = iface.inheritance orelse break;
    }
    return stateSlotsOf(interface_name) == null;
}

/// Does this interface's impl own its event handlers, rather than storing them in
/// the generated State?
///
/// Window keeps its handlers out of State the way HTMLElement does (in
/// `event_handlers` on its InternalState, because V8 GlobalHandle pointers carry tag
/// bits in the low 2 bits that a function-pointer type would strip), and so does
/// ServiceWorkerGlobalScope. The Node family's entries (HTMLElement, Document,
/// SVGElement, MathMLElement, HTMLBodyElement, SVGSVGElement, HTMLFrameSetElement)
/// went with `implKeepsAttributeStorage`, which drops every attribute slot of theirs.
///
/// This is an allow-list on purpose. 71 `own.on*` accesses elsewhere are REAL -
/// SharedWorker, WorkerGlobalScope, DedicatedWorkerGlobalScope, WebSocket and
/// XMLHttpRequestUpload genuinely store handlers in State - so a blanket rule would
/// silently break them. Add an interface here only after checking its impl.
fn implOwnsEventHandlers(impl_name: []const u8) bool {
    // Each verified the same way as HTMLElement: zero `own.on*` accesses in the
    // impl AND in the generated interface (whose accessors delegate to the impl).
    const owners = [_][]const u8{
        "WindowImpl", // 130
        "ServiceWorkerGlobalScopeImpl", // 19
    };
    for (owners) |o| {
        if (std.mem.eql(u8, impl_name, o)) return true;
    }
    return false;
}

/// Whether a State made from `attributes` caches a [SameObject] attribute:
/// a `cached_<name>` field, which writeStateStruct adds for every non-static
/// [SameObject] attribute (writeLifecycleFunctions' `same_object_caches`).
/// `owner` says whose State it is: an element's family-wide caches are not
/// in its State (`sameObjectPlace`).
pub fn cachesSameObject(attributes: []const types.Attribute, owner: SameObjectOwner) bool {
    for (attributes) |attr| {
        if (!attr.static and hasExtendedAttribute(attr.extAttrs, "SameObject") and sameObjectPlace(owner, attr) == .state) return true;
    }
    return false;
}

/// The interface whose generated file caches a [SameObject] attribute, and
/// whether it is an element interface (Element or one inheriting from it).
pub const SameObjectOwner = struct {
    interface_name: []const u8 = "",
    element: bool = false,
};

/// Where an interface's [SameObject] cache lives (N1 for elements: lane cg1,
/// batch 1; node-memory plan v2, tmp/redesign/node-memory-plan-v2.md).
pub const SameObjectPlace = union(enum) {
    /// `cached_<name>` in the generated State: every instance pays 8 bytes.
    state,
    /// The element's sparse rare block (dom.node_rare_data, lane rare1),
    /// in this field, through dom.same_object_cache's element accessors: an
    /// element pays for it only once it is read (16 bytes for the first
    /// field), as Blink keeps these objects in its ElementRareDataVector.
    element_rare: []const u8,
    /// The NODE's sparse rare block, in this field, through
    /// dom.same_object_cache's node accessors (lane nm2): Node's childNodes,
    /// which every node's State carried 8 bytes for. The block is the same
    /// one an element's caches are in - its word is the node's NodeBase's -
    /// so any node pays for the list only once it is read. Blink keeps the
    /// childNodes list in the node's rare data too (NodeListsNodeData's
    /// child_node_list_, Node::childNodes() -> EnsureRareData()), WebKit in
    /// NodeRareData's NodeListsNodeData (ensureChildNodeList).
    node_rare: []const u8,
    /// The impl keeps the object itself, and its edge from the owner: no
    /// generated cache, the getter calls the impl.
    impl,
};

/// The [SameObject] caches of a node of ANY kind that go to the node's rare
/// block: `interface` declares the attribute, `field` is its
/// dom.node_rare_data.Field.
const node_rare_caches = [_]struct { interface: []const u8, attribute: []const u8, field: []const u8 }{
    .{ .interface = "Node", .attribute = "childNodes", .field = "child_nodes" },
};

/// The [SameObject] caches every element of a family carries, which go to
/// the element's rare data: `definer` is the interface or mixin that declares
/// the attribute, `field` its dom.node_rare_data.Field. On the framework
/// pages (tmp/redesign/nodedata/framework-pages.md, table E) only style and,
/// in the grid, classList (58,137 reads in 20 screens) are read at all;
/// classList is bit 0 and HTMLElement's style bit 1, so neither read needs
/// a popcount. Blink: ElementRareDataVector's kClassList, kPart, kDataset,
/// kCssomWrapper and kCssomMapWrapper, and NodeListsNodeData's children
/// collection; Ladybird's Node::RareData and Servo's ElementRareData the same.
/// A leaf element's own [SameObject] attribute (an anchor's relList, an SVG
/// shape's animated lengths) stays in its State: few elements carry it.
const element_rare_caches = [_]struct { definer: []const u8, attribute: []const u8, field: []const u8 }{
    .{ .definer = "Element", .attribute = "classList", .field = "class_list" },
    .{ .definer = "Element", .attribute = "part", .field = "part" },
    .{ .definer = "ParentNode", .attribute = "children", .field = "children" },
    .{ .definer = "HTMLOrSVGOrMathMLElement", .attribute = "dataset", .field = "dataset" },
    .{ .definer = "ElementCSSInlineStyle", .attribute = "attributeStyleMap", .field = "attribute_style_map" },
    // SVGElement's and MathMLElement's style: their impls make the object
    // per call and the generated cache keeps it, owned by its wrapper - not
    // HTMLElement's kept `style`, which the element owns and frees whole.
    .{ .definer = "ElementCSSInlineStyle", .attribute = "style", .field = "inline_style" },
    .{ .definer = "SVGElement", .attribute = "className", .field = "svg_class_name" },
};

/// The [SameObject] objects an element's impl keeps itself, in its rare
/// data, with their edges: a generated copy would cache the same pointer a
/// second time. Element's NamedNodeMap (rare data's `named_node_map`, traced
/// by its getter) and HTMLElement's inline style object (`style`, traced on
/// hand-out and freed whole with the element), and the live collections an
/// element's impl keeps in its own state.
const impl_kept_same_object = [_]struct { interface: []const u8, attribute: []const u8 }{
    .{ .interface = "Element", .attribute = "attributes" },
    .{ .interface = "HTMLElement", .attribute = "style" },
    // Live collections an element's impl keeps itself, weakly - with their
    // generation, read through forms.liveChild, kept by
    // dom.same_object_cache.keepCollection (lane keptchild1, GitHub #83;
    // [ruling keptchild1-5]): a second, raw copy in the generated State
    // named a collection freed before its owner (one a native read made for
    // an owner no script wrapped, which its own weak wrapper owned).
    .{ .interface = "HTMLFormElement", .attribute = "elements" },
    .{ .interface = "HTMLFieldSetElement", .attribute = "elements" },
    .{ .interface = "HTMLSelectElement", .attribute = "options" },
    .{ .interface = "HTMLSelectElement", .attribute = "selectedOptions" },
    .{ .interface = "HTMLTableElement", .attribute = "rows" },
    .{ .interface = "HTMLTableElement", .attribute = "tBodies" },
    .{ .interface = "HTMLTableSectionElement", .attribute = "rows" },
    .{ .interface = "HTMLTableRowElement", .attribute = "cells" },
};

/// Where `owner`'s [SameObject] attribute `attr` is cached.
pub fn sameObjectPlace(owner: SameObjectOwner, attr: types.Attribute) SameObjectPlace {
    if (attr.mixin == null) for (node_rare_caches) |cache| {
        if (std.mem.eql(u8, cache.interface, owner.interface_name) and std.mem.eql(u8, cache.attribute, attr.name)) return .{ .node_rare = cache.field };
    };
    if (!owner.element) return .state;
    for (impl_kept_same_object) |kept| {
        if (std.mem.eql(u8, kept.interface, owner.interface_name) and std.mem.eql(u8, kept.attribute, attr.name)) return .impl;
    }
    const definer = attr.mixin orelse owner.interface_name;
    for (element_rare_caches) |cache| {
        if (std.mem.eql(u8, cache.definer, definer) and std.mem.eql(u8, cache.attribute, attr.name)) return .{ .element_rare = cache.field };
    }
    return .state;
}

/// One rare-block cache of a level, for its destruction chain
/// (dom.same_object_cache.endElement, or endNode for a node-level one).
pub const ElementRareCache = struct {
    field: []const u8,
    attribute: []const u8,
    /// A node-level cache (`SameObjectPlace.node_rare`): ended through the
    /// node's own holder, not the element's hook.
    node: bool = false,
};

/// The rare-block caches among `attributes` of `owner`, in order. The caller
/// frees the slice.
pub fn elementRareCaches(allocator: std.mem.Allocator, attributes: []const types.Attribute, owner: SameObjectOwner) ![]ElementRareCache {
    var list: std.ArrayList(ElementRareCache) = .empty;
    errdefer list.deinit(allocator);
    for (attributes) |attr| {
        if (attr.static or !hasExtendedAttribute(attr.extAttrs, "SameObject")) continue;
        switch (sameObjectPlace(owner, attr)) {
            .element_rare => |field| try list.append(allocator, .{ .field = field, .attribute = attr.name }),
            .node_rare => |field| try list.append(allocator, .{ .field = field, .attribute = attr.name, .node = true }),
            .state, .impl => {},
        }
    }
    return list.toOwnedSlice(allocator);
}

/// Write consolidated State declaration
///
/// Generates State as a FlattenedState with the own-fields struct inlined.
/// This eliminates the need for separate State/FullState declarations.
///
/// Example output:
/// ```zig
/// pub const State = runtime.FlattenedState(
///     Meta.BaseType,
///     Meta.MixinTypes,
///     struct {
///         id: runtime.DOMString = undefined,
///         className: runtime.DOMString = undefined,
///     },
/// );
/// ```
/// With `.attribute_storage = .impl` (implKeepsAttributeStorage) the struct
/// holds only the `cached_*` caches and `_internal`.
pub fn writeGeneratedState(
    writer: anytype,
    attributes: []const types.Attribute,
    impl_name: []const u8,
    type_registry: ?*const @import("ir.zig").TypeRegistry,
    options: StateOptions,
) !void {
    // Check if we have any non-static attributes
    var has_fields = false;
    for (attributes) |attr| {
        if (!attr.static) {
            has_fields = true;
            break;
        }
    }

    // Start the FlattenedState declaration with correct parameter order:
    // FlattenedState(BaseType: ?type, MixinTypes: []const type, OwnFields: type)
    try writer.writeAll("    pub const State = runtime.FlattenedState(\n");
    try writer.writeAll("        Meta.BaseType,\n");
    try writer.writeAll("        Meta.MixinTypes,\n");

    // Write the own-fields struct inline as third parameter
    // Always generate a struct with _internal field for impl-specific state,
    // even if there are no WebIDL attributes
    try writer.writeAll("        struct {\n");

    if (has_fields) {

        // Write a field for each attribute
        for (attributes) |attr| {
            // Skip static attributes - they're not stored in instance state
            if (attr.static) continue;

            // The impl keeps every attribute's storage; see implKeepsAttributeStorage.
            if (options.attribute_storage == .impl) continue;
            // Or that of every attribute but these (stateSlotsOf).
            if (options.slots) |slots| {
                const kept = for (slots) |name| {
                    if (std.mem.eql(u8, name, attr.name)) break true;
                } else false;
                if (!kept) continue;
            }

            // Skip event-handler slots the impl owns; see implOwnsEventHandlers.
            if (implOwnsEventHandlers(impl_name) and
                std.mem.eql(u8, attr.idlType.type, "EventHandler")) continue;

            // Check if type name ends with '?' (parser includes it in type string)
            var type_name = attr.idlType.type;
            var is_nullable = attr.idlType.nullable;

            // WORKAROUND: Parser includes '?' in type name, strip it
            if (type_name.len > 0 and type_name[type_name.len - 1] == '?') {
                type_name = type_name[0 .. type_name.len - 1];
                is_nullable = true;
            }

            // Preserve exact casing from WebIDL for field name
            const field_name = attr.name;

            // Write the field with proper type handling and escaping
            try writer.writeAll("            ");
            try writeEscapedIdentifier(writer, field_name);
            try writer.writeAll(": ");

            // Add nullability prefix if needed
            if (is_nullable) {
                try writer.writeAll("?");
            }

            // Check for union types - generate tagged union
            // Union types have unionTypes field set OR type string starts with '('
            if (attr.idlType.unionTypes) |union_types| {
                // Generate inline tagged union: union(enum) { variant_name: Type, ... }
                try writeUnionType(writer, union_types);
            } else if (std.mem.startsWith(u8, type_name, "(")) {
                // Parser didn't populate unionTypes but type string has union syntax
                // Parse the union from the string: "(Type1 or Type2 or Type3)"
                const allocator = std.heap.page_allocator;
                const union_members = try parseUnionTypeString(allocator, type_name);
                defer allocator.free(union_members);

                try writeUnionTypeFromStrings(writer, union_members);
            } else {
                // Check the type kind in the registry
                const type_kind = if (type_registry) |reg| reg.lookup(attr.idlType.type) else null;

                if (type_kind) |kind| {
                    switch (kind) {
                        .callback_interface => {
                            // A callback interface attribute is the object
                            // that was given (NodeIterator.filter): a value.
                            try writer.writeAll("runtime.JSValue");
                        },
                        .interface, .mixin => {
                            // Interface/mixin types use *runtime.Instance
                            try writer.writeAll("*runtime.Instance");
                        },
                        .enum_type => {
                            // Enum types must be prefixed with enums module
                            try writer.writeAll("enums.");
                            try writer.writeAll(attr.idlType.type);
                        },
                        .dictionary => {
                            // Dictionary types are prefixed with dictionaries module
                            try writer.writeAll("dictionaries.");
                            try writer.writeAll(attr.idlType.type);
                        },
                        .typedef => {
                            // Typedef types are prefixed with typedefs module
                            try writer.writeAll("typedefs.");
                            try writer.writeAll(attr.idlType.type);
                        },
                        .callback => {
                            // Callback types use runtime.JSValue (function values)
                            try writer.writeAll("runtime.JSValue");
                        },
                        .namespace => {
                            // Namespace types shouldn't appear in State, use JSValue as fallback
                            try writer.writeAll("runtime.JSValue");
                        },
                        .primitive => {
                            // Primitive types get mapped via idlTypeToZig
                            const zig_type = idlTypeToZig(attr.idlType.type);
                            try writer.writeAll(zig_type);
                        },
                    }
                } else {
                    // Type not found in registry - check if it's a primitive
                    const zig_type = idlTypeToZig(attr.idlType.type);
                    if (std.mem.eql(u8, zig_type, attr.idlType.type)) {
                        // idlTypeToZig returned the type unchanged - it's not a known primitive
                        // Use runtime.JSValue for missing/unknown types
                        try writer.writeAll("runtime.JSValue");
                    } else {
                        // It's a mapped primitive type
                        try writer.writeAll(zig_type);
                    }
                }
            }

            // Add default value
            if (is_nullable) {
                try writer.writeAll(" = null,\n");
            } else {
                try writer.writeAll(" = undefined,\n");
            }
        }

        // Add cached fields for [SameObject] attributes
        const allocator = std.heap.page_allocator;
        for (attributes) |attr| {
            // Skip static attributes
            if (attr.static) continue;

            // Check if this attribute has [SameObject]
            const has_same_object = hasExtendedAttribute(attr.extAttrs, "SameObject");
            if (!has_same_object) continue;

            // An element's family-wide cache is in its rare data, and one
            // its impl keeps is nowhere here (sameObjectPlace).
            if (sameObjectPlace(options.owner, attr) != .state) continue;

            // Sanitize attribute name for field name (convert hyphens to underscores)
            const sanitized_name = try sanitizeFunctionName(allocator, attr.name);
            const name_was_sanitized = !std.mem.eql(u8, sanitized_name, attr.name);
            defer if (name_was_sanitized) allocator.free(sanitized_name);

            // Write cached field (always optional)
            // Build the full cached field name first, then escape if needed
            const cached_field_name = try std.fmt.allocPrint(allocator, "cached_{s}", .{sanitized_name});
            defer allocator.free(cached_field_name);

            try writer.writeAll("            ");
            try writeEscapedIdentifier(writer, cached_field_name);
            try writer.writeAll(": ?");

            // Write the type - must match getter return type exactly
            const cached_type_name = attr.idlType.type;

            // Check for union types - these always return runtime.JSValue from getters
            // because union types are mapped to anyopaque which becomes JSValue
            if (attr.idlType.unionTypes != null or std.mem.startsWith(u8, cached_type_name, "(")) {
                // Union types: getter returns runtime.JSValue, so cache must store JSValue
                try writer.writeAll("runtime.JSValue");
            } else {
                // Regular type - use same type mapping as getter to ensure consistency
                // This is critical: cached field type MUST match getter return type
                const type_kind = if (type_registry) |reg| reg.lookup(attr.idlType.type) else null;
                const is_interface_type = type_kind != null and type_kind.? == .interface;
                const is_callback_interface_type = type_kind != null and type_kind.? == .callback_interface;

                if (is_callback_interface_type) {
                    // A callback interface attribute's value: the object.
                    try writer.writeAll("runtime.JSValue");
                } else if (is_interface_type) {
                    // Interface types use *runtime.Instance
                    try writer.writeAll("*runtime.Instance");
                } else {
                    // Non-interface types - use mapWebIDLTypeWithRegistry to match getter
                    // This ensures cached value type matches what the getter returns
                    var return_type = if (type_registry) |reg|
                        mapWebIDLTypeWithRegistry(attr.idlType, reg).type_name
                    else
                        mapWebIDLType(attr.idlType);

                    // Convert bare anyopaque to JSValue (same as getter does)
                    if (std.mem.eql(u8, return_type, "anyopaque")) {
                        return_type = "runtime.JSValue";
                    }

                    try writer.writeAll(return_type);
                }
            }

            try writer.writeAll(" = null,\n");
            // A live collection's cache is weak (codegen same_object_children.zig,
            // dom.same_object_cache.liveChild): the child's generation.
            if (same_object_children.lookup(attr.mixin orelse options.owner.interface_name, attr.name)) |entry| if (entry.collection) {
                try writer.writeAll("            ");
                try writeEscapedIdentifier(writer, cached_field_name);
                try writer.writeAll("_generation: u64 = 0,\n");
            };
        }
    }

    // Add _internal field for impl-specific state
    // This allows implementations to store custom state (like URLRecord)
    // while keeping the codegen automated
    // Always added, even for interfaces with no WebIDL attributes
    try writer.print("            _internal: ?*{s}.InternalState = null,\n", .{impl_name});

    try writer.writeAll("        },\n");

    // Complete the FlattenedState call
    try writer.writeAll("    );\n\n");
}

/// Write state type alias (references impl file)
///
/// For interfaces with manual impl files, we use the impl's State definition
/// and flatten it with inheritance/mixins.
///
/// Example output:
/// ```zig
/// pub const State = runtime.FlattenedState(Meta.BaseType, Meta.MixinTypes, EventTargetImpl.State);
/// ```
pub fn writeStateTypeAlias(
    writer: anytype,
    impl_name: []const u8,
) !void {
    try writer.print("    pub const State = runtime.FlattenedState(Meta.BaseType, Meta.MixinTypes, {s}.State);\n\n", .{impl_name});
}

/// Write constant getter functions
///
/// WebIDL constants become static getter functions that return const values.
///
/// Example output:
/// ```zig
/// /// WebIDL constant: const unsigned short ELEMENT_NODE = 1;
/// pub fn get_ELEMENT_NODE() u16 {
///     return 1;
/// }
/// ```
pub fn writeConstants(
    writer: anytype,
    constants: []const types.Constant,
) !void {
    if (constants.len == 0) return;

    try writer.writeAll("    // ========================================\n");
    try writer.writeAll("    // Constants (static getters)\n");
    try writer.writeAll("    // ========================================\n\n");

    for (constants) |constant| {
        const zig_type = idlTypeToZig(constant.idlType.type);

        // Skip void constants (these are placeholders and have no meaningful value)
        if (std.mem.eql(u8, zig_type, "void")) {
            continue;
        }

        // Write comment with WebIDL declaration
        try writer.writeAll("    /// WebIDL constant: const ");
        try writer.print("{s} {s} = ", .{ constant.idlType.type, constant.name });

        // Write value in comment
        switch (constant.value) {
            .integer => |val| try writer.print("{d}", .{val}),
            .float => |val| try writer.print("{d}", .{val}),
            .boolean => |val| try writer.print("{}", .{val}),
            .string => |val| try writer.print("\"{s}\"", .{val}),
            .infinity => |inf| {
                if (inf == .positive) {
                    try writer.writeAll("Infinity");
                } else {
                    try writer.writeAll("-Infinity");
                }
            },
            .nan => try writer.writeAll("NaN"),
            .null => try writer.writeAll("null"),
            .emptySequence => try writer.writeAll("[]"),
            .emptyDictionary => try writer.writeAll("{}"),
        }
        try writer.writeAll(";\n");

        // Write static getter function
        try writer.print("    pub fn get_{s}() {s} {{\n", .{ constant.name, zig_type });
        try writer.writeAll("        return ");

        // Write constant value
        switch (constant.value) {
            .integer => |val| try writer.print("{d}", .{val}),
            .float => |val| try writer.print("{d}", .{val}),
            .boolean => |val| try writer.print("{}", .{val}),
            .string => |val| try writer.print("\"{s}\"", .{val}),
            .infinity => |inf| {
                if (inf == .positive) {
                    try writer.writeAll("std.math.inf(");
                    try writer.print("{s}", .{zig_type});
                    try writer.writeAll(")");
                } else {
                    try writer.writeAll("-std.math.inf(");
                    try writer.print("{s}", .{zig_type});
                    try writer.writeAll(")");
                }
            },
            .nan => {
                try writer.writeAll("std.math.nan(");
                try writer.print("{s}", .{zig_type});
                try writer.writeAll(")");
            },
            .null => try writer.writeAll("null"),
            .emptySequence => try writer.writeAll("&.{}"), // Empty slice literal
            .emptyDictionary => try writer.writeAll(".{}"), // Empty struct literal
        }

        try writer.writeAll(";\n");
        try writer.writeAll("    }\n\n");
    }
}

/// Write `default_to_json` for an interface that declares a [Default]
/// toJSON: the attributes WebIDL 3.7.7.1.1's default toJSON steps read, in
/// their order (`ir.collectToJSONAttributes`), each as its identifier, the
/// generated interface whose getter runs its getter steps, and that getter.
/// The binding runs the steps over it - each value read through the
/// attribute's own getter path, as `obj.attr` reads it, when the attribute
/// is exposed in the object's realm - so the operation has no delegate and
/// no impl function (lane codegen1, ruling codegen1-1; WebKit's
/// GenerateDefaultToJSONOperationDefinition and Gecko's
/// CGCollectJSONAttributesMethod read each through the getter too).
///
/// Example output for DOMRectReadOnly:
/// ```zig
/// pub const default_to_json = .{
///     .{ "x", @import("interfaces").DOMRectReadOnly, "get_x" },
///     ...
/// };
/// ```
pub fn writeDefaultToJSON(writer: anytype, attrs: []const ir.ToJSONAttribute) !void {
    try writer.writeAll("    /// WebIDL 3.7.7.1.1, the default toJSON steps: the attributes they read, in order -\n");
    try writer.writeAll("    /// identifier, the interface whose getter runs, its getter. The binding runs them.\n");
    if (attrs.len == 0) {
        // An interface with no JSON-typed attribute: the steps return an
        // object with no member.
        try writer.writeAll("    pub const default_to_json = .{};\n\n");
        return;
    }
    // GH #216: only the attributes that are exposed - their getter's
    // `implemented` answer, on the interface that has the getter.
    try writer.writeAll("    pub const default_to_json = webidl.exposure.rows(.{\n");
    for (attrs) |attr| {
        const getter = try sanitizeFunctionName(std.heap.page_allocator, attr.name);
        defer if (getter.ptr != attr.name.ptr) std.heap.page_allocator.free(getter);
        try writer.print("        .{{ @import(\"interfaces\").{s}.implemented.get_{s}, .{{ \"{s}\", @import(\"interfaces\").{s}, \"get_{s}\" }} }},\n", .{ attr.owner, getter, attr.name, attr.owner, getter });
    }
    try writer.writeAll("    });\n\n");
}

/// Write VTable constant
///
/// Example output:
/// ```zig
/// pub const vtable = runtime.buildVTable(.{
///     .deinit = &deinit,
///     .get_ELEMENT_NODE = &Node.get_ELEMENT_NODE,
///     .get_id = &get_id,
///     .get_title = &get_title,
///
///     .set_id = &set_id,
///     .set_title = &set_title,
///
///     .call_addEventListener = &call_addEventListener,
///     .call_remove = &call_remove,
/// });
/// ```
pub fn writeVTable(
    writer: anytype,
    all_constants: []const types.Constant,
    own_constants: []const types.Constant,
    own_attributes: []const types.Attribute,
    own_operations: []const types.Operation,
    interface_name: []const u8,
) !void {
    const allocator = std.heap.page_allocator;

    // Generate delegates struct first, then create vtable from it
    try writer.writeAll("    const delegates = .{\n");
    // Note: deinit is now passed as second parameter at the end

    // Collect all getters (attributes + constants) with their references
    var getters = std.ArrayList(VTableEntry).empty;
    defer getters.deinit(allocator);

    // Add attribute getters - ONLY for own attributes (not inherited). A
    // static attribute has no instance to dispatch on.
    for (own_attributes) |attr| {
        if (attr.static) continue;
        const sanitized_name = try sanitizeFunctionName(allocator, attr.name);
        const name_was_sanitized = !std.mem.eql(u8, sanitized_name, attr.name);

        // Store sanitized name - keep allocated if sanitized, duplicate if not
        const stored_name = if (name_was_sanitized)
            sanitized_name
        else
            try allocator.dupe(u8, sanitized_name);

        // GH #216: an absent getter is named nowhere (ImplementedTable).
        try getters.append(allocator, .{
            .name = stored_name,
            .reference = try std.fmt.allocPrint(allocator, "if (implemented.get_{s}) &get_{s} else null", .{ stored_name, stored_name }),
            .is_allocated = true,
        });
    }

    // Add constant getters - constants are exposed as readonly properties on instances
    for (own_constants) |constant| {
        const zig_type = idlTypeToZig(constant.idlType.type);

        // Skip void constants (these are placeholders and have no getter)
        if (std.mem.eql(u8, zig_type, "void")) {
            continue;
        }

        const sanitized_name = try sanitizeFunctionName(allocator, constant.name);
        const name_was_sanitized = !std.mem.eql(u8, sanitized_name, constant.name);

        const stored_name = if (name_was_sanitized)
            sanitized_name
        else
            try allocator.dupe(u8, sanitized_name);

        try getters.append(allocator, .{
            .name = stored_name,
            .reference = try std.fmt.allocPrint(allocator, "&get_{s}", .{stored_name}),
            .is_allocated = true,
        });
    }

    _ = all_constants; // Suppress unused warning (own_constants is used above)

    // Sort getters alphabetically by name
    std.mem.sort(VTableEntry, getters.items, {}, vtableEntryLessThan);

    // Deduplicate getters (keep first occurrence, free duplicates)
    try deduplicateVTableEntries(allocator, &getters);

    // Collect setters - ONLY for own attributes (not inherited)
    // Include non-readonly attributes AND [Replaceable] OR [PutForwards] OR [LegacyLenientSetter] readonly attributes
    const extattr_mod = @import("extattr.zig");
    var setters = std.ArrayList(VTableEntry).empty;
    defer setters.deinit(allocator);

    for (own_attributes) |attr| {
        if (attr.static) continue;
        // Generate setter for non-readonly OR [Replaceable] OR [PutForwards] OR [LegacyLenientSetter] readonly attributes
        const is_replaceable = extattr_mod.isReplaceable(attr.extAttrs);
        const has_put_forwards = extattr_mod.getPutForwards(attr.extAttrs) != null;
        const is_legacy_lenient_setter = extattr_mod.isLegacyLenientSetter(attr.extAttrs);
        if (!attr.readonly or is_replaceable or has_put_forwards or is_legacy_lenient_setter) {
            const sanitized_name = try sanitizeFunctionName(allocator, attr.name);
            const name_was_sanitized = !std.mem.eql(u8, sanitized_name, attr.name);

            // Store sanitized name - keep allocated if sanitized, duplicate if not
            const stored_name = if (name_was_sanitized)
                sanitized_name
            else
                try allocator.dupe(u8, sanitized_name);

            try setters.append(allocator, .{
                .name = stored_name,
                .reference = try std.fmt.allocPrint(allocator, "if (implemented.set_{s}) &set_{s} else null", .{ stored_name, stored_name }),
                .is_allocated = true,
            });
        }
    }

    // Sort setters alphabetically by name
    std.mem.sort(VTableEntry, setters.items, {}, vtableEntryLessThan);

    // Deduplicate setters (keep first occurrence, free duplicates)
    try deduplicateVTableEntries(allocator, &setters);

    // Group operations by name to handle overloads - ONLY for own operations (not inherited)
    const overload_sets = try overload.groupOperationsByName(allocator, own_operations);
    defer overload.freeOverloadSets(allocator, overload_sets);

    // Collect operations (one vtable entry per operation name, regardless of overloads)
    var calls = std.ArrayList(VTableEntry).empty;
    defer calls.deinit(allocator);

    for (overload_sets) |set| {
        // Each overload set has one operation name
        if (set.operations.len > 0) {
            // Skip static operations - they are bound to the constructor, not vtable
            if (set.operations[0].static) continue;
            // A [Default] toJSON has no delegate (writeDefaultToJSON).
            if (std.mem.eql(u8, set.name, "toJSON") and types.hasDefaultExtAttr(set.operations[0])) continue;

            if (set.operations[0].name) |name| {
                const sanitized_name = try sanitizeFunctionName(allocator, name);
                const name_was_sanitized = !std.mem.eql(u8, sanitized_name, name);

                // Store sanitized name - keep allocated if sanitized, duplicate if not
                const stored_name = if (name_was_sanitized)
                    sanitized_name
                else
                    try allocator.dupe(u8, sanitized_name);

                try calls.append(allocator, .{
                    .name = stored_name,
                    .reference = try std.fmt.allocPrint(allocator, "if (implemented.call_{s}) &call_{s} else null", .{ stored_name, stored_name }),
                    .is_allocated = true,
                });
            }
        }
    }

    // Sort operations alphabetically by name
    std.mem.sort(VTableEntry, calls.items, {}, vtableEntryLessThan);

    // Deduplicate operations (keep first occurrence, free duplicates)
    try deduplicateVTableEntries(allocator, &calls);

    // Emit getters (blank line before)
    if (getters.items.len > 0) {
        try writer.writeAll("\n");
        for (getters.items) |entry| {
            try writer.print("        .get_{s} = {s},\n", .{ entry.name, entry.reference });
            if (entry.is_allocated) {
                allocator.free(entry.name);
                allocator.free(entry.reference);
            }
        }
    }

    // Emit setters (blank line before)
    if (setters.items.len > 0) {
        try writer.writeAll("\n");
        for (setters.items) |entry| {
            try writer.print("        .set_{s} = {s},\n", .{ entry.name, entry.reference });
            if (entry.is_allocated) {
                allocator.free(entry.name);
                allocator.free(entry.reference);
            }
        }
    }

    // Emit operations (blank line before, but no blank line after - it's the last group)
    if (calls.items.len > 0) {
        try writer.writeAll("\n");
        for (calls.items) |entry| {
            try writer.print("        .call_{s} = {s},\n", .{ entry.name, entry.reference });
            if (entry.is_allocated) {
                allocator.free(entry.name);
                allocator.free(entry.reference);
            }
        }
    }

    // Add CSS property named handlers for CSSStyleDeclaration and related interfaces
    // These enable named property access for CSS properties (style.color, style.backgroundColor)
    if (isCSSDeclarationInterface(interface_name)) {
        try writer.writeAll("\n        .call_namedItem = &call_namedItem,\n");
        try writer.writeAll("        .call_setNamedItem = &call_setNamedItem,\n");
    }

    // Add deinit for cleanup when V8 GC collects the wrapper object
    try writer.writeAll("\n        .deinit = &deinit,\n");

    try writer.writeAll("    };\n");
    // buildVTable auto-extracts .deinit from delegates struct
    try writer.writeAll("    pub const vtable = runtime.buildVTable(&delegates, Meta.name, State);\n\n");
}

/// VTable entry for sorting
const VTableEntry = struct {
    name: []const u8,
    reference: []const u8,
    is_allocated: bool,
};

/// Compare VTable entries for alphabetical sorting
fn vtableEntryLessThan(_: void, a: VTableEntry, b: VTableEntry) bool {
    return std.mem.lessThan(u8, a.name, b.name);
}

/// Deduplicate VTable entries by name (keep first, remove subsequent duplicates)
/// Assumes the list is already sorted by name
fn deduplicateVTableEntries(allocator: std.mem.Allocator, entries: *std.ArrayList(VTableEntry)) !void {
    if (entries.items.len <= 1) return;

    var write_idx: usize = 0;
    var read_idx: usize = 1;

    while (read_idx < entries.items.len) {
        // If current name differs from previous, keep it
        if (!std.mem.eql(u8, entries.items[read_idx].name, entries.items[write_idx].name)) {
            write_idx += 1;
            entries.items[write_idx] = entries.items[read_idx];
        } else {
            // Duplicate - free both name and reference if allocated
            if (entries.items[read_idx].is_allocated) {
                allocator.free(entries.items[read_idx].name);
                allocator.free(entries.items[read_idx].reference);
            }
        }
        read_idx += 1;
    }

    // Truncate the list to remove duplicates
    try entries.resize(allocator, write_idx + 1);
}

/// Check if a constant is in the list (by name comparison)
fn isConstantInList(needle: types.Constant, haystack: []const types.Constant) bool {
    for (haystack) |item| {
        if (std.mem.eql(u8, needle.name, item.name)) {
            return true;
        }
    }
    return false;
}

/// What the lifecycle of one interface's generated file is made of.
pub const LifecycleOptions = struct {
    /// The interface: the struct its generated file declares.
    interface_name: []const u8,
    /// It inherits from an interface (`Meta.ParentInterface`); a root does not.
    has_parent: bool,
    /// A mixin is never instantiated: it gets no lifecycle (and no vtable),
    /// only its impl's hooks.
    is_mixin: bool = false,
    /// Its State caches a [SameObject] attribute (`cached_<name>`): the
    /// destruction chain ends the edges its cached children may still wait
    /// on (dom.same_object_cache.end).
    same_object_caches: bool = false,
    /// The level's [SameObject] caches in the element's rare data
    /// (`sameObjectPlace`): the destruction chain ends their edges too
    /// (dom.same_object_cache.endElement), before Element's teardown frees
    /// the block.
    element_rare_caches: []const ElementRareCache = &.{},
};

/// Write the construction and destruction chain
/// (tmp/plans/impls-boundary-design.md 3.2.3; the user's decision Q1).
///
/// The generated interface is the class. C++ chains constructors and
/// destructors by the language - `HTMLDivElement(...) : HTMLElement(tagName,
/// document)` - and a derived class never names its base's private parts. So:
///
/// - `initChain` runs the parent interface's chain, then the impl's own steps
///   (`initOwn(instance, allocator, StateType, args)`). Their failure unwinds
///   the parent's part (`deinitChain`) and frees the slot. A root makes the
///   instance itself (`runtime.Instance.init`).
/// - `deinitChain` runs the impl's `deinitOwn`, then the parent's chain: the
///   reverse order. `deinit` (the vtable's destructor, so not inline) runs it.
/// - Both are `inline`: the chain costs no frame per level, in any mode.
/// - An impl that still defines `init` / `deinit` chains by hand, and the chain
///   honours it - impls convert one by one. One defining both ways is a
///   compile error.
/// - `initWith(allocator, ctx, args)`: construction arguments, facts given at
///   construction (WebKit's `Text::create(document, data)` -> `Node(document,
///   ...)`). Each field of `args` must be taken by an impl on the chain - one
///   listing it in its `construction_args` - or it is a compile error. A level
///   that chains by hand passes nothing on.
///
/// Example output (an interface `Text` whose parent is CharacterData):
/// ```zig
/// pub fn init(allocator: std.mem.Allocator, ctx: runtime.Context) !*runtime.Instance {
///     return initChain(allocator, State, &vtable, ctx, .{});
/// }
/// pub inline fn initChain(allocator, comptime StateType: type, vtable_ptr, ctx, args: anytype) !*runtime.Instance {
///     if (comptime @hasDecl(TextImpl, "init")) return TextImpl.init(allocator, StateType, vtable_ptr, ctx);
///     const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
///     if (comptime @hasDecl(TextImpl, "initOwn")) {
///         errdefer { Meta.ParentInterface.deinitChain(instance); runtime.gc.releaseStorage(instance); }
///         try TextImpl.initOwn(instance, allocator, StateType, args);
///     }
///     return instance;
/// }
/// pub fn deinit(instance: *runtime.Instance) void {
///     deinitChain(instance);
/// }
/// pub inline fn deinitChain(instance: *runtime.Instance) void {
///     if (comptime @hasDecl(TextImpl, "deinit")) return TextImpl.deinit(instance);
///     if (comptime @hasDecl(TextImpl, "deinitOwn")) TextImpl.deinitOwn(instance);
///     Meta.ParentInterface.deinitChain(instance);
/// }
/// ```
pub fn writeLifecycleFunctions(
    writer: anytype,
    impl_name: []const u8,
    options: LifecycleOptions,
) !void {
    // "NodeImpl" -> "Node": the impls root's name for it.
    const impl_decl = if (std.mem.endsWith(u8, impl_name, "Impl")) impl_name[0 .. impl_name.len - 4] else impl_name;
    if (options.is_mixin) return writeInstallHooks(writer, impl_decl, "    ");

    const name = options.interface_name;

    try writer.writeAll("    /// Make a new instance: the construction chain, this interface's State\n");
    try writer.writeAll("    /// and vtable.\n");
    try writer.writeAll("    pub fn init(allocator: std.mem.Allocator, ctx: runtime.Context) !*runtime.Instance {\n");
    try writer.writeAll("        return initChain(allocator, State, &vtable, ctx, .{});\n");
    try writer.writeAll("    }\n\n");

    try writer.writeAll("    /// Make a new instance with construction arguments: facts given at\n");
    try writer.writeAll("    /// construction, as a C++ constructor's parameters. Each field of `args`\n");
    try writer.writeAll("    /// must be taken by an impl on the chain (its `construction_args`).\n");
    try writer.writeAll("    pub fn initWith(allocator: std.mem.Allocator, ctx: runtime.Context, args: anytype) !*runtime.Instance {\n");
    try writer.writeAll("        inline for (@typeInfo(@TypeOf(args)).@\"struct\".field_names) |field_name| {\n");
    try writer.print("            if (comptime !takesConstructionArg(field_name)) @compileError(\"{s} has no construction argument '\" ++ field_name ++ \"'\");\n", .{name});
    try writer.writeAll("        }\n");
    try writer.writeAll("        return initChain(allocator, State, &vtable, ctx, args);\n");
    try writer.writeAll("    }\n\n");

    try writer.writeAll("    /// The construction chain for a descendant's State and vtable, for an\n");
    try writer.writeAll("    /// impl that still chains by hand.\n");
    try writer.writeAll("    pub fn initWithState(\n");
    try writer.writeAll("        allocator: std.mem.Allocator,\n");
    try writer.writeAll("        comptime StateType: type,\n");
    try writer.writeAll("        vtable_ptr: *const runtime.VTable,\n");
    try writer.writeAll("        ctx: runtime.Context,\n");
    try writer.writeAll("    ) !*runtime.Instance {\n");
    try writer.writeAll("        return initChain(allocator, StateType, vtable_ptr, ctx, .{});\n");
    try writer.writeAll("    }\n\n");

    try writer.writeAll("    /// The construction chain: the parent interface's, then the impl's own\n");
    try writer.writeAll("    /// steps (`initOwn`), whose failure unwinds the parent's part and frees\n");
    try writer.writeAll("    /// the slot. An impl that still defines `init` chains by hand.\n");
    try writer.writeAll("    pub inline fn initChain(\n");
    try writer.writeAll("        allocator: std.mem.Allocator,\n");
    try writer.writeAll("        comptime StateType: type,\n");
    try writer.writeAll("        vtable_ptr: *const runtime.VTable,\n");
    try writer.writeAll("        ctx: runtime.Context,\n");
    try writer.writeAll("        args: anytype,\n");
    try writer.writeAll("    ) !*runtime.Instance {\n");
    try writer.print("        if (comptime @hasDecl({s}, \"init\") and @hasDecl({s}, \"initOwn\")) @compileError(\"{s} defines both init and initOwn\");\n", .{ impl_name, impl_name, impl_name });
    try writer.print("        if (comptime @hasDecl({s}, \"init\")) return {s}.init(allocator, StateType, vtable_ptr, ctx);\n", .{ impl_name, impl_name });
    if (options.has_parent) {
        try writer.writeAll("        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);\n");
    } else {
        try writer.writeAll("        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);\n");
    }
    try writer.print("        if (comptime @hasDecl({s}, \"initOwn\")) {{\n", .{impl_name});
    try writer.writeAll("            errdefer {\n");
    if (options.has_parent) try writer.writeAll("                Meta.ParentInterface.deinitChain(instance);\n");
    try writer.writeAll("                runtime.gc.releaseStorage(instance);\n");
    try writer.writeAll("            }\n");
    try writer.print("            try {s}.initOwn(instance, allocator, StateType, args);\n", .{impl_name});
    try writer.writeAll("        }\n");
    try writer.writeAll("        return instance;\n");
    try writer.writeAll("    }\n\n");

    try writer.writeAll("    /// Whether an impl on the construction chain takes the construction\n");
    try writer.writeAll("    /// argument `name`. A level that chains by hand passes nothing on.\n");
    try writer.writeAll("    pub fn takesConstructionArg(comptime name: []const u8) bool {\n");
    try writer.print("        if (comptime @hasDecl({s}, \"init\")) return false;\n", .{impl_name});
    try writer.print("        if (comptime @hasDecl({s}, \"construction_args\")) {{\n", .{impl_name});
    try writer.print("            inline for ({s}.construction_args) |arg| {{\n", .{impl_name});
    try writer.writeAll("                if (comptime std.mem.eql(u8, arg, name)) return true;\n");
    try writer.writeAll("            }\n");
    try writer.writeAll("        }\n");
    if (options.has_parent) {
        try writer.writeAll("        return Meta.ParentInterface.takesConstructionArg(name);\n");
    } else {
        try writer.writeAll("        return false;\n");
    }
    try writer.writeAll("    }\n\n");

    try writer.writeAll("    /// The vtable's destructor: the destruction chain.\n");
    try writer.writeAll("    pub fn deinit(instance: *runtime.Instance) void {\n");
    try writer.writeAll("        deinitChain(instance);\n");
    try writer.writeAll("    }\n\n");

    try writer.writeAll("    /// The destruction chain: the impl's own part (`deinitOwn`), then the\n");
    try writer.writeAll("    /// parent interface's - construction in reverse. An impl that still\n");
    try writer.writeAll("    /// defines `deinit` chains by hand.\n");
    try writer.writeAll("    pub inline fn deinitChain(instance: *runtime.Instance) void {\n");
    try writer.print("        if (comptime @hasDecl({s}, \"deinit\") and @hasDecl({s}, \"deinitOwn\")) @compileError(\"{s} defines both deinit and deinitOwn\");\n", .{ impl_name, impl_name, impl_name });
    // First, before an impl that chains by hand returns: this level's
    // [SameObject] children are the generated layer's.
    if (options.same_object_caches) try writer.writeAll("        @import(\"dom\").same_object_cache.end(State, instance);\n");
    // An element's caches through the element's hook, a node's own through
    // its NodeBase: one call for each kind the level has.
    for ([_]bool{ false, true }) |node_level| {
        var wrote: usize = 0;
        for (options.element_rare_caches) |cache| {
            if (cache.node != node_level) continue;
            if (wrote == 0) {
                try writer.print("        @import(\"dom\").same_object_cache.{s}(instance, &.{{", .{if (node_level) "endNode" else "endElement"});
            } else {
                try writer.writeAll(",");
            }
            try writer.print(" .{{ .field = .{s}, .attribute = \"{s}\" }}", .{ cache.field, cache.attribute });
            wrote += 1;
        }
        if (wrote > 0) try writer.writeAll(" });\n");
    }
    try writer.print("        if (comptime @hasDecl({s}, \"deinit\")) return {s}.deinit(instance);\n", .{ impl_name, impl_name });
    try writer.print("        if (comptime @hasDecl({s}, \"deinitOwn\")) {s}.deinitOwn(instance);\n", .{ impl_name, impl_name });
    if (options.has_parent) try writer.writeAll("        Meta.ParentInterface.deinitChain(instance);\n");
    try writer.writeAll("    }\n\n");

    try writeInstallHooks(writer, impl_decl, "    ");
}

/// The impl's process-wide hooks (src/dom), reached through its generated
/// file - the one place allowed to name the impl (AGENTS.md, "The impls
/// boundary"). crane.Process calls every one once, at start-up, through the
/// root's `process_hooks` (docs/instances.md). A no-op for an impl that owns
/// no hook, and for a definition with no impl yet (the impl is looked up, not
/// named, so a missing one is not analysed).
pub fn writeInstallHooks(writer: anytype, impl_name: []const u8, indent: []const u8) !void {
    try writer.print("{s}/// The impl's process-wide hooks, installed once at process start\n", .{indent});
    try writer.print("{s}/// (crane.Process, through the root's process_hooks).\n", .{indent});
    try writer.print("{s}pub fn installHooks() void {{\n", .{indent});
    try writer.print("{s}    const impls = @import(\"impls\");\n", .{indent});
    try writer.print("{s}    if (comptime @hasDecl(impls, \"{s}\")) {{\n", .{ indent, impl_name });
    try writer.print("{s}        if (comptime @hasDecl(impls.{s}, \"installHooks\")) impls.{s}.installHooks();\n", .{ indent, impl_name, impl_name });
    try writer.print("{s}    }}\n", .{indent});
    try writer.print("{s}}}\n\n", .{indent});
}

/// HTML 2.7.1 serializable objects, for an interface the IDL marks
/// [Serializable]: its serialization and deserialization steps, reached
/// through its generated file - the one place allowed to name the impl - and
/// published as `serializable_steps`, which an engine adapter finds by the
/// interface's identifier (engine-protocol.md 4.11). Null while the impl
/// defines no steps; the impl is looked up, not named, so an interface with
/// no impl yet, or no steps, still compiles. `deserializeNew` is
/// StructuredDeserialize steps 22.3 and 24.4: a new instance created in the
/// target realm, then its deserialization steps.
pub fn writeSerializableSteps(writer: anytype, impl_name: []const u8, indent: []const u8) !void {
    try writer.print("{s}// HTML 2.7.1 serializable objects: {s} is [Serializable].\n\n", .{ indent, impl_name });
    try writer.print("{s}/// {s}'s serialization steps, given `value` and `serialized`: its impl's.\n", .{ indent, impl_name });
    try writer.print("{s}pub fn serializationSteps(value: *runtime.Instance, serialized: *runtime.SerializationRecord) anyerror!void {{\n", .{indent});
    try writer.print("{s}    return @import(\"impls\").{s}.serializationSteps(value, serialized);\n", .{ indent, impl_name });
    try writer.print("{s}}}\n\n", .{indent});
    try writer.print("{s}/// {s}'s deserialization steps, given `serialized`, `value` and\n", .{ indent, impl_name });
    try writer.print("{s}/// `target_realm`: its impl's.\n", .{indent});
    try writer.print("{s}pub fn deserializationSteps(serialized: *runtime.DeserializationRecord, value: *runtime.Instance, target_realm: runtime.Context) anyerror!void {{\n", .{indent});
    try writer.print("{s}    return @import(\"impls\").{s}.deserializationSteps(serialized, value, target_realm);\n", .{ indent, impl_name });
    try writer.print("{s}}}\n\n", .{indent});
    try writer.print("{s}/// HTML StructuredDeserialize steps 22.3 and 24.4: a new instance of\n", .{indent});
    try writer.print("{s}/// {s}, created in `target_realm`, set up by its deserialization steps.\n", .{ indent, impl_name });
    try writer.print("{s}/// Unwrapped: the engine wraps it in `target_realm`.\n", .{indent});
    try writer.print("{s}fn deserializeNew(serialized: *runtime.DeserializationRecord, target_realm: runtime.Context) anyerror!*runtime.Instance {{\n", .{indent});
    try writer.print("{s}    const value = try init(target_realm.allocator, target_realm);\n", .{indent});
    try writer.print("{s}    const generation = runtime.SlabAllocator.generationOf(value);\n", .{indent});
    try writer.print("{s}    errdefer value.releaseIfUnwrapped(generation);\n", .{indent});
    try writer.print("{s}    try deserializationSteps(serialized, value, target_realm);\n", .{indent});
    try writer.print("{s}    return value;\n", .{indent});
    try writer.print("{s}}}\n\n", .{indent});
    try writer.print("{s}/// {s}'s serialization and deserialization steps, as an engine finds\n", .{ indent, impl_name });
    try writer.print("{s}/// them by interface identifier; null while its impl defines none.\n", .{indent});
    try writer.print("{s}pub const serializable_steps: ?runtime.SerializableSteps = if (has_serializable_steps) .{{\n", .{indent});
    try writer.print("{s}    .serialize = &serializationSteps,\n", .{indent});
    try writer.print("{s}    .deserialize = &deserializeNew,\n", .{indent});
    try writer.print("{s}}} else null;\n\n", .{indent});
    try writer.print("{s}const has_serializable_steps = blk: {{\n", .{indent});
    try writer.print("{s}    const impls = @import(\"impls\");\n", .{indent});
    try writer.print("{s}    if (!@hasDecl(impls, \"{s}\")) break :blk false;\n", .{ indent, impl_name });
    try writer.print("{s}    break :blk @hasDecl(impls.{s}, \"serializationSteps\") and @hasDecl(impls.{s}, \"deserializationSteps\");\n", .{ indent, impl_name, impl_name });
    try writer.print("{s}}};\n\n", .{indent});
}

/// A root file's `process_hooks.install()`: every member's installHooks,
/// through a comptime loop over the root's declarations. A struct, not a
/// function, so code that walks the root's declarations as types (the
/// engine adapter's binding loops) passes over it: it has no Meta.
pub fn writeRootInstallHooks(writer: anytype, kind: []const u8) !void {
    try writer.writeAll("\n");
    try writer.print("/// Every {s}'s process-wide hooks (src/dom), installed once by crane.Process\n", .{kind});
    try writer.writeAll("/// while the process starts, before any Browser exists (docs/instances.md).\n");
    try writer.writeAll("pub const process_hooks = struct {\n");
    try writer.writeAll("    pub fn install() void {\n");
    try writer.writeAll("        @setEvalBranchQuota(100_000);\n");
    try writer.writeAll("        inline for (@typeInfo(members).@\"struct\".decl_names) |decl_name| {\n");
    try writer.writeAll("            const member = @field(members, decl_name);\n");
    try writer.writeAll("            if (@TypeOf(member) == type and @hasDecl(member, \"installHooks\")) member.installHooks();\n");
    try writer.writeAll("        }\n");
    try writer.writeAll("    }\n");
    try writer.writeAll("\n");
    try writer.writeAll("    /// For a unit test that makes platform objects with no Browser: installs\n");
    try writer.writeAll("    /// these hooks only - not the engine, not the browser layer's - through\n");
    try writer.writeAll("    /// the sanctioned test start (dom.process_start.installForTest), the one\n");
    try writer.writeAll("    /// way a test installs a hook. Production starts through crane.Process.\n");
    try writer.writeAll("    /// Installing again adds nothing.\n");
    try writer.writeAll("    pub fn startHooksForTest() void {\n");
    try writer.writeAll("        if (!@import(\"builtin\").is_test) @compileError(\"startHooksForTest is for tests; a host starts crane.Process\");\n");
    try writer.writeAll("        @import(\"dom\").process_start.installForTest(install);\n");
    try writer.writeAll("    }\n");
    try writer.writeAll("};\n");
    try writer.writeAll("const members = @This();\n");
}

/// The element type of a SEQUENCE ARGUMENT (GitHub #505, lane seq1): a
/// non-variadic argument whose type is `sequence<T>` or a typedef of one.
/// The binding converts it as ONE argument, in its place in the argument list
/// (WebIDL 3.7.x overload resolution step 16, 3.2.21 "create a sequence from
/// an iterable"), to the slice of its converted elements, `[]const T`; the
/// binding tells it from a variadic `T...` - a slice in Zig too - by the
/// `sequence_arguments` table, as Blink, Gecko and WebKit read the difference
/// from the IDL. Null for every other argument: a variadic is the binding's
/// own; a FrozenArray or ObservableArray stays a value the impl converts; and
/// a `sequence<octet>` stays one too, because `[]const u8` is a string to the
/// binding.
pub fn sequenceArgumentElement(arg: types.Argument, type_registry: ?*const ir.TypeRegistry) ?types.IDLType {
    if (arg.variadic) return null;
    const element = sequenceElementOf(arg.idlType, type_registry, 0) orelse return null;
    if (std.mem.eql(u8, element.type, "octet") and !element.nullable) return null;
    return element;
}

/// `t`'s element type when `t` is a sequence - itself, or through a typedef.
fn sequenceElementOf(t: types.IDLType, type_registry: ?*const ir.TypeRegistry, depth: u8) ?types.IDLType {
    if (depth >= 8) return null;
    if (t.unionTypes != null or t.record != null) return null;
    if (t.sequence) |element| return element.*;
    if (std.mem.eql(u8, t.type, "sequence")) return sequenceElementOfText(t.generic orelse return null);
    if (t.generic != null) return null;
    const reg = type_registry orelse return null;
    const info = reg.resolve(t.type) orelse return null;
    if (info.kind != .typedef) return null;
    return sequenceElementOf(info.underlying_type orelse return null, type_registry, depth + 1);
}

/// A sequence's element type from the text the parser keeps for it ("Node",
/// "Node?", "sequence<Node>", "[EnforceRange] unsigned long"). The element's
/// own extended attributes are not carried: [EnforceRange] and [Clamp] on a
/// sequence's elements convert by wrapping, as they did when the impl
/// converted the sequence.
fn sequenceElementOfText(text: []const u8) types.IDLType {
    var name = std.mem.trim(u8, text, " \t\n");
    if (name.len > 0 and name[0] == '[') {
        if (std.mem.indexOfScalar(u8, name, ']')) |end| name = std.mem.trim(u8, name[end + 1 ..], " \t\n");
    }
    var nullable = false;
    if (std.mem.endsWith(u8, name, "?")) {
        nullable = true;
        name = std.mem.trimEnd(u8, name[0 .. name.len - 1], " \t\n");
    }
    if (std.mem.startsWith(u8, name, "sequence<") and std.mem.endsWith(u8, name, ">")) {
        return .{ .type = "sequence", .generic = name["sequence<".len .. name.len - 1], .nullable = nullable };
    }
    return .{ .type = name, .nullable = nullable };
}

/// The Zig type of a sequence argument's element, as the binding's element
/// conversion makes it (conversions.zig, a slice's elements): a nested
/// sequence is a slice in turn, an interface type `*runtime.Instance`, a
/// callback interface `runtime.BorrowedCallbackInterface`, and anything else
/// what an argument of its type is. An inline union or another generic
/// element is kept as its value (runtime.JSValue): no such element is in
/// Crane's IDL.
fn writeSequenceElementType(writer: anytype, element: types.IDLType, type_registry: ?*const ir.TypeRegistry, depth: u8) !void {
    if (element.nullable) try writer.writeAll("?");
    if (std.mem.eql(u8, element.type, "sequence") and depth < 8) {
        if (sequenceElementOf(.{ .type = element.type, .generic = element.generic, .sequence = element.sequence }, type_registry, 0)) |inner| {
            try writer.writeAll("[]const ");
            return writeSequenceElementType(writer, inner, type_registry, depth + 1);
        }
    }
    if (element.unionTypes != null or element.type.len == 0 or element.type[0] == '(' or element.generic != null or std.mem.indexOfScalar(u8, element.type, '<') != null) {
        return writer.writeAll("runtime.JSValue");
    }
    const kind = if (type_registry) |reg| reg.lookup(element.type) else null;
    if (kind != null and kind.? == .interface) return writer.writeAll("*runtime.Instance");
    if (kind != null and kind.? == .callback_interface) return writer.writeAll("runtime.BorrowedCallbackInterface");
    const plain: types.IDLType = .{ .type = element.type };
    var mapped = if (type_registry) |reg| mapWebIDLTypeWithRegistry(plain, reg).type_name else mapWebIDLType(plain);
    if (std.mem.eql(u8, mapped, "anyopaque")) mapped = "runtime.JSValue";
    try writer.writeAll(mapped);
}

/// A sequence argument's whole type after any `webidl.Opt(` (the caller's):
/// `?` for a nullable one, then the slice of its elements.
fn writeSequenceArgType(writer: anytype, arg: types.Argument, element: types.IDLType, type_registry: ?*const ir.TypeRegistry) !void {
    if (arg.idlType.nullable) try writer.writeAll("?");
    try writer.writeAll("[]const ");
    try writeSequenceElementType(writer, element, type_registry, 0);
}

/// Bit i set when argument i is a sequence argument (`sequenceArgumentElement`).
fn sequenceArgumentBits(arguments: []const types.Argument, type_registry: ?*const ir.TypeRegistry) u32 {
    var mask: u32 = 0;
    for (arguments, 0..) |arg, i| {
        if (i >= 32) break;
        if (sequenceArgumentElement(arg, type_registry) != null) mask |= @as(u32, 1) << @intCast(i);
    }
    return mask;
}

/// The Zig type of one constructor argument, as the binding converts it:
/// `optional T` is `webidl.Opt(T)`, `T...` a slice, an interface type
/// `*runtime.Instance`, a callback interface `runtime.BorrowedCallbackInterface`.
/// Shared by a single constructor's parameters and an overloaded
/// constructor's ConstructorArgs variants - which typed an interface by its
/// generated struct (`KeyframeEffect: KeyframeEffect`), a type no
/// conversion produces.
fn writeConstructorArgType(
    writer: anytype,
    arg: types.Argument,
    type_registry: ?*const @import("ir.zig").TypeRegistry,
) !void {
    // Handle optional parameters: optional T becomes Opt(T)
    if (arg.optional) {
        try writer.writeAll("webidl.Opt(");
    }

    // A sequence argument: the slice of its converted elements, which the
    // binding converts in argument order (`sequenceArgumentElement`).
    if (sequenceArgumentElement(arg, type_registry)) |element| {
        try writeSequenceArgType(writer, arg, element, type_registry);
        if (arg.optional) try writer.writeAll(")");
        return;
    }

    // Handle variadic parameters: T... becomes []const T
    if (arg.variadic) {
        try writer.writeAll("[]const ");
    }

    // Check for union types FIRST (before anyopaque fallback)
    if (arg.idlType.unionTypes) |union_types| {
        if (isNodeOrDOMStringUnion(union_types)) {
            // Handle nullable union types
            if (arg.idlType.nullable and !arg.variadic) {
                try writer.writeAll("?");
            }
            try writer.writeAll("mixins.ParentNode.NodeOrString");

            // Close optional wrapper if needed
            if (arg.optional) {
                try writer.writeAll(")");
            }
            return; // Skip rest of type processing
        }
    }

    const type_mapping = if (type_registry) |reg|
        mapWebIDLTypeWithRegistry(arg.idlType, reg)
    else
        TypeMapping{ .type_name = mapWebIDLType(arg.idlType), .needs_import = false };

    var arg_type = type_mapping.type_name;

    // Check if this is an interface type - if so, use *runtime.Instance
    // Callback interfaces use runtime.BorrowedCallbackInterface
    const type_kind = if (type_registry) |reg| reg.lookup(arg.idlType.type) else null;
    const is_interface = type_kind != null and type_kind.? == .interface;
    const is_callback_interface = type_kind != null and type_kind.? == .callback_interface;

    // If we got anyopaque (union type or unknown), use JSValue for type safety
    if (std.mem.eql(u8, arg_type, "anyopaque")) {
        arg_type = "runtime.JSValue";
    }

    // A callback interface type's value is the engine protocol's borrowed
    // callback interface (WebIDL 3.2.16), BORROWED for the call and kept with
    // `keep()`; a regular interface type's is *runtime.Instance.
    // Handle nullable parameters: T? becomes ?T (but not for variadic - slice handles null)
    if (is_callback_interface) {
        if (arg.idlType.nullable and !arg.variadic) {
            try writer.writeAll("?");
        }
        try writer.writeAll("runtime.BorrowedCallbackInterface");
    } else if (is_interface) {
        if (arg.idlType.nullable and !arg.variadic) {
            try writer.writeAll("?");
        }
        try writer.writeAll("*runtime.Instance");
    } else {
        if (arg.idlType.nullable and !arg.variadic) {
            try writer.writeAll("?");
        }
        try writer.print("{s}", .{arg_type});
    }

    // Close optional wrapper if needed
    if (arg.optional) {
        try writer.writeAll(")");
    }
}

/// Write WebIDL constructor function
///
/// Example output (`writeConstructorSteps` writes the body):
/// ```zig
/// pub fn call_constructor(ctx: runtime.Context, @"type": runtime.DOMString) !*runtime.Instance {
///     if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(EventImpl.call_constructor)), "0") == *runtime.Instance) {
///         const instance = try init(ctx.allocator, ctx);
///         errdefer runtime.gc.releaseFailedConstruction(instance);
///         try EventImpl.call_constructor(instance, @"type");
///         return instance;
///     } else {
///         return try EventImpl.call_constructor(ctx, @"type");
///     }
/// }
/// ```
pub fn writeConstructor(
    writer: anytype,
    impl_name: []const u8,
    constructor: types.Constructor,
    type_registry: ?*const @import("ir.zig").TypeRegistry,
) !void {
    // WebIDL 3.7.1 steps 1.6–1.7 and 9: arity is IDL optionality,
    // independent of the Zig representation of nullable and sequence types.
    try writer.print("    pub const constructor_required_arguments: usize = {d};\n\n", .{constructorRequiredArgumentCount(constructor)});
    // Which slice parameters are one sequence argument, not a variadic
    // (`writeSequenceArguments`, for the constructor path).
    const sequence_bits = sequenceArgumentBits(constructor.arguments, type_registry);
    if (sequence_bits != 0) {
        try writer.writeAll("    /// WebIDL sequence constructor arguments, converted in their place, never a\n");
        try writer.writeAll("    /// variadic (bit i = argument i).\n");
        try writer.print("    pub const constructor_sequence_arguments: u32 = 0b{b};\n\n", .{sequence_bits});
    }
    try writer.writeAll("    /// WebIDL constructor\n");
    try writer.writeAll("    /// Note: Uses ctx.allocator internally for all allocations to ensure\n");
    try writer.writeAll("    /// consistency with deinit which uses instance.ctx.allocator\n");
    try writer.writeAll("    pub fn call_constructor(ctx: runtime.Context");

    // Write constructor parameters
    for (constructor.arguments) |arg| {
        try writer.writeAll(", ");
        try writeEscapedInterfaceParamName(writer, arg.name, arg.idlType);
        try writer.writeAll(": ");
        try writeConstructorArgType(writer, arg, type_registry);
    }

    try writer.writeAll(") !*runtime.Instance {\n");

    // The arguments, passed on as given: a webidl.Opt() parameter is not
    // unwrapped - the impl checks .wasPassed() and applies the default.
    var args_buffer: std.Io.Writer.Allocating = .init(std.heap.page_allocator);
    defer args_buffer.deinit();
    for (constructor.arguments) |arg| {
        try args_buffer.writer.writeAll(", ");
        try writeEscapedInterfaceParamName(&args_buffer.writer, arg.name, arg.idlType);
    }
    try writeConstructorSteps(writer, impl_name, args_buffer.written());
    try writer.writeAll("    }\n\n");
}

/// The body of a generated `call_constructor`: WebIDL 3.7.1, the interface
/// object's steps 1.8-1.9. When the impl's constructor steps take the object
/// (`call_constructor(instance: *runtime.Instance, ...) !void`, the THIS
/// FORM), the generated constructor makes it with the interface's own
/// construction chain (`init`), holds it until the steps return, and frees
/// it whole when they fail (`runtime.gc.releaseFailedConstruction`): the
/// construction is its only owner until it is returned (lane ctor1). An
/// impl whose steps take `ctx` makes its own object (the FACTORY form: a
/// node made with its node document, an object a shared factory makes) and
/// frees it itself; tools/lint_constructors.zig keeps that list from
/// growing. `args` is the argument list after the first, each with its
/// leading ", ".
fn writeConstructorSteps(writer: anytype, impl_name: []const u8, args: []const u8) !void {
    // GH #216: with no impl constructor the interface is not constructible
    // (Meta.has_constructor is its `implemented` answer), and this delegate
    // refuses to compile.
    try writer.print("        if (comptime !implemented.call_constructor) @compileError(\"{s} declares no call_constructor: {s}'s constructor is not implemented\");\n", .{ impl_name, interfaceOfImpl(impl_name) });
    try writer.print("        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf({s}.call_constructor)), \"0\") == *runtime.Instance) {{\n", .{impl_name});
    try writer.writeAll("            // WebIDL 3.7.1 step 1.8: internally create a new object implementing\n");
    try writer.writeAll("            // the interface. Until it is returned, the construction is its only\n");
    try writer.writeAll("            // owner: a failed step frees it whole.\n");
    try writer.writeAll("            const instance = try init(ctx.allocator, ctx);\n");
    try writer.writeAll("            errdefer runtime.gc.releaseFailedConstruction(instance);\n");
    try writer.writeAll("            // Step 1.9: perform the constructor steps with object as this.\n");
    try writer.print("            try {s}.call_constructor(instance{s});\n", .{ impl_name, args });
    try writer.writeAll("            return instance;\n");
    try writer.writeAll("        } else {\n");
    try writer.writeAll("            // A factory: the impl makes the object, and frees it whole when a\n");
    try writer.writeAll("            // step fails (tools/lint_constructors.zig).\n");
    try writer.print("            return try {s}.call_constructor(ctx{s});\n", .{ impl_name, args });
    try writer.writeAll("        }\n");
}

/// Write overloaded constructor with tagged union dispatch
///
/// Example output:
/// ```zig
/// pub const ConstructorArgs = union(enum) {
///     no_params: void,
///     angle: CSSNumericValue,
///     x_y_z_angle: struct { x: CSSNumberish, y: CSSNumberish, z: CSSNumberish, angle: CSSNumericValue },
/// };
///
/// pub fn call_constructor(allocator: std.mem.Allocator, args: ConstructorArgs) !*runtime.Instance {
///     switch (args) {
///         .no_params => ...,
///         .angle => |angle_val| ...,
///         .x_y_z_angle => |a| ...,
///     }
/// }
/// ```
pub fn writeOverloadedConstructor(
    writer: anytype,
    impl_name: []const u8,
    set: overload.ConstructorSet,
    type_registry: ?*const @import("ir.zig").TypeRegistry,
) !void {
    const allocator = std.heap.page_allocator;

    var required = constructorRequiredArgumentCount(set.constructors[0]);
    for (set.constructors[1..]) |constructor| {
        required = @min(required, constructorRequiredArgumentCount(constructor));
    }
    try writer.print("    pub const constructor_required_arguments: usize = {d};\n\n", .{required});

    // Generate ConstructorArgs union type
    try writer.writeAll("    /// Arguments for constructor (WebIDL overloading)\n");
    try writer.writeAll("    pub const ConstructorArgs = union(enum) {\n");

    // Generate variant for each overload
    for (set.constructors) |ctor| {
        const variant_name = try overload.generateConstructorVariantName(allocator, ctor);
        defer allocator.free(variant_name);

        if (ctor.arguments.len == 0) {
            try writer.writeAll("        /// constructor()\n");
            try writer.print("        {s}: void,\n", .{variant_name});
        } else if (ctor.arguments.len == 1) {
            // One argument is the variant itself.
            try writer.print("        /// constructor({s})\n", .{ctor.arguments[0].name});
            try writer.print("        {s}: ", .{variant_name});
            try writeConstructorArgType(writer, ctor.arguments[0], type_registry);
            try writer.writeAll(",\n");
        } else {
            try writer.writeAll("        /// constructor(");
            for (ctor.arguments, 0..) |arg, i| {
                if (i > 0) try writer.writeAll(", ");
                try writer.print("{s}", .{arg.name});
            }
            try writer.writeAll(")\n");

            try writer.print("        {s}: struct {{\n", .{variant_name});
            // An overload's argument list (positive marker: the binding walks
            // its members as arguments, never takes it for a dictionary).
            try writer.writeAll("            pub const webidl_arguments = true;\n");
            for (ctor.arguments) |arg| {
                // Escape Zig keywords using @"..." syntax
                if (isKeyword(arg.name)) {
                    try writer.print("            @\"{s}\": ", .{arg.name});
                } else {
                    try writer.print("            {s}: ", .{arg.name});
                }
                try writeConstructorArgType(writer, arg, type_registry);
                try writer.writeAll(",\n");
            }
            try writer.writeAll("        },\n");
        }
    }

    try writer.writeAll("    };\n\n");

    // The constructors' overload set, for the overload resolution
    // algorithm (WebIDL 3.6) - the same table an overloaded operation has
    // (writeOverloadDelegates). Entry k is ConstructorArgs' variant k, and
    // its `args` say how many arguments that variant holds: one argument is
    // the variant itself, even a dictionary, which is a struct too.
    try writer.writeAll("    /// WebIDL overload set of the constructor: one entry per variant of\n");
    try writer.writeAll("    /// ConstructorArgs, in its order, for the overload resolution algorithm\n");
    try writer.writeAll("    /// (webidl.overload_resolution) the binding runs to pick the variant.\n");
    try writer.writeAll("    pub const constructor_overloads = &[_]webidl.overload_resolution.Overload{\n");
    for (set.constructors) |ctor| {
        const variant_name = try overload.generateConstructorVariantName(allocator, ctor);
        defer allocator.free(variant_name);
        try writer.print("        .{{ .function = \"{s}\", .args = &.{{", .{variant_name});
        for (ctor.arguments, 0..) |arg, i| {
            if (i > 0) try writer.writeAll(",");
            try writer.writeAll(" ");
            try writeOverloadArg(writer, arg, type_registry);
        }
        try writer.writeAll(" } },\n");
    }
    try writer.writeAll("    };\n\n");

    // Generate dispatch function
    try writer.writeAll("    /// WebIDL constructor (overloaded)\n");
    try writer.writeAll("    /// Note: Uses ctx.allocator internally for all allocations to ensure\n");
    try writer.writeAll("    /// consistency with deinit which uses instance.ctx.allocator\n");
    try writer.writeAll("    pub fn call_constructor(ctx: runtime.Context, args: ConstructorArgs) !*runtime.Instance {\n");
    // The overload resolution's variant goes to the impl as one union.
    try writeConstructorSteps(writer, impl_name, ", args");
    try writer.writeAll("    }\n\n");
}

/// Write delegate functions for attributes and operations
///
/// Example output:
/// ```zig
/// pub fn get_eventPhase(instance: *runtime.Instance) u16 {
///     const state = instance.getState(State);
///     return EventTargetImpl.get_eventPhase(state);
/// }
///
/// pub fn set_id(instance: *runtime.Instance, value: runtime.DOMString) void {
///     const state = instance.getState(State);
///     EventTargetImpl.set_id(state, value);
/// }
/// ```
/// Check if extended attributes contain a specific attribute by name
fn hasExtendedAttribute(ext_attrs: []const types.ExtendedAttribute, name: []const u8) bool {
    for (ext_attrs) |attr| {
        if (std.mem.eql(u8, attr.name, name)) return true;
    }
    return false;
}

/// Write extended attributes as doc comments
fn writeExtendedAttributesComment(writer: anytype, ext_attrs: []const types.ExtendedAttribute) !void {
    if (ext_attrs.len == 0) return;

    try writer.writeAll("    /// Extended attributes: ");
    for (ext_attrs, 0..) |attr, i| {
        if (i > 0) try writer.writeAll(", ");
        try writer.print("[{s}", .{attr.name});
        if (attr.rhs) |rhs| {
            switch (rhs) {
                .identifier => |id| try writer.print("={s}", .{id}),
                .identifierList => |list| {
                    try writer.writeAll("=(");
                    for (list, 0..) |id, j| {
                        if (j > 0) try writer.writeAll(",");
                        try writer.print("{s}", .{id});
                    }
                    try writer.writeAll(")");
                },
                .string => |s| try writer.print("=\"{s}\"", .{s}),
                .integer => |n| try writer.print("={d}", .{n}),
            }
        }
        try writer.writeAll("]");
    }
    try writer.writeAll("\n");
}

/// Write a single non-overloaded operation
fn writeSingleOperation(
    writer: anytype,
    impl_name: []const u8,
    op: types.Operation,
    type_registry: ?*const @import("ir.zig").TypeRegistry,
    ce_functions: *CEReactionsFunctions,
) !void {
    // (An anonymous getter, setter or deleter has its own gated delegate:
    // writeDelegateFunctions.)
    return writeOperationDelegate(writer, impl_name, op, type_registry, "", false, ce_functions);
}

/// HTML 3.2.3 "HTML element constructors": an interface whose constructor
/// carries [HTMLConstructor] has HTML's overridden constructor steps, which
/// the binding runs across the engine seam (engine.HostHooks.htmlConstructor):
///
///     pub const html_constructor = true;
///
/// Written beside the binding's other tables; nothing for any other
/// interface.
pub fn writeHTMLConstructor(writer: anytype, constructors: []const types.Constructor) !void {
    for (constructors) |constructor| {
        if (!hasExtendedAttribute(constructor.extAttrs, "HTMLConstructor")) continue;
        try writer.writeAll("    /// HTML 3.2.3 [HTMLConstructor]: the constructor's steps are HTML's \"HTML\n");
        try writer.writeAll("    /// element constructors\" - the binding runs them with\n");
        try writer.writeAll("    /// engine.HostHooks.htmlConstructor.\n");
        try writer.writeAll("    pub const html_constructor = true;\n\n");
        return;
    }
}

/// Whether an operation's delegate runs a [CEReactions] bracket. The one test
/// both the bracket and the `ce_reactions` table use.
fn operationRunsCEReactions(op: types.Operation) bool {
    return hasExtendedAttribute(op.extAttrs, "CEReactions");
}

/// Whether an attribute's setter delegate runs a [CEReactions] bracket: a
/// [CEReactions] attribute's [PutForwards] setter or regular setter - not a
/// [Replaceable] or [LegacyLenientSetter] one, whose setter steps are the
/// binding's own. The one test both the bracket and the `ce_reactions` table
/// use; the setter delegates are chosen in this order.
fn setterRunsCEReactions(attr: types.Attribute) bool {
    if (!hasExtendedAttribute(attr.extAttrs, "CEReactions")) return false;
    const extattr_mod = @import("extattr.zig");
    if (extattr_mod.getPutForwards(attr.extAttrs) != null) return true;
    if (extattr_mod.isReplaceable(attr.extAttrs) or extattr_mod.isLegacyLenientSetter(attr.extAttrs)) return false;
    return !attr.readonly;
}

/// The generated functions of one file that run a [CEReactions] bracket -
/// recorded where each bracket is written, and where an inherited mixin
/// member's alias of one is - for the `ce_reactions` table.
pub const CEReactionsFunctions = struct {
    names: std.ArrayList([]const u8) = .empty,

    fn add(self: *CEReactionsFunctions, comptime fmt: []const u8, args: anytype) !void {
        const allocator = std.heap.page_allocator;
        try self.names.append(allocator, try std.fmt.allocPrint(allocator, fmt, args));
    }

    fn deinit(self: *CEReactionsFunctions) void {
        const allocator = std.heap.page_allocator;
        for (self.names.items) |name| allocator.free(name);
        self.names.deinit(allocator);
    }
};

/// HTML 4.13.6 [CEReactions]: the table of the functions that run a bracket,
/// keyed like `promise_returning`. The binding dispatches each in a catch
/// scope, so `engine.withPendingExceptionSetAside` can set aside what the
/// member leaves pending (V8 hands an exception only to a TryCatch made
/// before the throw - Blink's CEReactionsScope holds one the same way):
///
///     pub const ce_reactions = .{ "call_setter", "set_id" };
fn writeCEReactionsTable(writer: anytype, functions: *const CEReactionsFunctions) !void {
    if (functions.names.items.len == 0) return;
    try writer.writeAll("    /// HTML [CEReactions]: the functions that run a custom element reactions\n");
    try writer.writeAll("    /// bracket - the binding dispatches each in a catch scope, where\n");
    try writer.writeAll("    /// engine.withPendingExceptionSetAside sets aside what the member leaves\n");
    try writer.writeAll("    /// pending.\n");
    try writer.writeAll("    pub const ce_reactions = .{\n");
    for (functions.names.items) |name| try writer.print("        \"{s}\",\n", .{name});
    try writer.writeAll("    };\n\n");
}

/// HTML 4.13.6 [CEReactions]: "Push a new element queue onto this object's
/// relevant agent's custom element reactions stack", run the member's steps,
/// then pop it and invoke its reactions - so `begin` is handed "this object",
/// the member's `instance` (a static member has none and passes null: the
/// reactions side resolves the agent through the current realm). `end` is
/// handed what `begin` captured, never the receiver: the member's steps run
/// script, which can end the receiver's realm and free its Instance
/// (codex-ce Q21).
fn writeCEReactionsBracket(writer: anytype, is_static: bool) !void {
    try writeCEReactionsBegin(writer, is_static);
    try writer.writeAll("        defer runtime.CEReactions.end(ce_scope);\n");
    try writer.writeAll("        \n");
}

fn writeCEReactionsBegin(writer: anytype, is_static: bool) !void {
    const this_object = if (is_static) "null" else "instance";
    try writer.writeAll("        // [CEReactions] - Trigger Custom Element lifecycle callbacks\n");
    try writer.print("        const ce_scope = runtime.CEReactions.begin({s});\n", .{this_object});
}

/// A [CEReactions] operation whose result is a platform object (codex-ce
/// Q28): the member computes it, then `end` runs reactions - script - and
/// only then does the binding convert it, reading its vtable and its realm.
/// A reaction that ends the result's realm frees it (a detached clone, a
/// createElement result), and the wrapper an Owned roots does not keep the
/// Instance. So `end` runs here, explicitly, between reading the result's
/// slab generation and reading it again: a result freed meanwhile is an
/// InvalidStateError, never a stale pointer. Stated deviation: Blink returns
/// the now browsing-context-less object, which Crane cannot until a realm's
/// teardown waits for the binding calls into it.
fn writeCEReactionsGuardedCall(writer: anytype, call_prefix: []const u8, impl_name: []const u8, name: []const u8, suffix: []const u8, arguments: []const types.Argument, nullable: bool) !void {
    try writer.print("        const result = {s}.{s}{s}{s}(instance", .{ impl_name, call_prefix, name, suffix });
    for (arguments) |arg| {
        try writer.writeAll(", ");
        try writeEscapedInterfaceParamName(writer, arg.name, arg.idlType);
    }
    try writer.writeAll(") catch |err| {\n");
    try writer.writeAll("            runtime.CEReactions.end(ce_scope);\n");
    try writer.writeAll("            return err;\n");
    try writer.writeAll("        };\n");
    try writer.writeAll("        // A result the reactions freed (its realm ended) is not returned.\n");
    if (nullable) {
        try writer.writeAll("        const result_generation = if (result) |r| runtime.SlabAllocator.generationOf(r) else 0;\n");
        try writer.writeAll("        runtime.CEReactions.end(ce_scope);\n");
        try writer.writeAll("        if (result) |r| if (runtime.SlabAllocator.generationOf(r) != result_generation) return error.InvalidStateError;\n");
    } else {
        try writer.writeAll("        const result_generation = runtime.SlabAllocator.generationOf(result);\n");
        try writer.writeAll("        runtime.CEReactions.end(ce_scope);\n");
        try writer.writeAll("        if (runtime.SlabAllocator.generationOf(result) != result_generation) return error.InvalidStateError;\n");
    }
    try writer.writeAll("        return result;\n");
}

/// Write one operation's delegate, named `call_<name><suffix>`.
///
/// `gated`: the impl may not provide this function yet - true for the
/// overloads after the first, which impls grow into one at a time. The
/// delegate then compiles either way and answers `error.NotImplemented` until
/// the impl declares it; the `overloads` table records which is which, so the
/// binding never picks an overload the impl lacks.
fn writeOperationDelegate(
    writer: anytype,
    impl_name: []const u8,
    op: types.Operation,
    type_registry: ?*const @import("ir.zig").TypeRegistry,
    suffix: []const u8,
    gated: bool,
    ce_functions: *CEReactionsFunctions,
) !void {
    const name = op.name orelse if (op.special) |special| @tagName(special) else return; // Skip unnamed operations without special type

    // Static methods always use call_static_<name> convention
    // Instance methods use call_<name> convention
    const is_static = op.static;

    // A [Default] toJSON has no delegate: the binding runs WebIDL 3.7.7.1.1's
    // default toJSON steps over the interface's `default_to_json`
    // (writeDefaultToJSON), and no impl writes one.
    if (std.mem.eql(u8, name, "toJSON") and types.hasDefaultExtAttr(op)) return;

    var return_type: []const u8 = undefined;

    {
        // Check if return type is an interface - if so, use *runtime.Instance
        // A callback interface value an operation returns is the object
        // (WebIDL 3.2.16: "a reference to the same object"), a value the
        // binding releases, as a callback interface attribute's is.
        const return_type_kind = if (type_registry) |reg| reg.lookup(op.idlType.type) else null;
        const is_interface_return = return_type_kind != null and return_type_kind.? == .interface;
        const is_callback_interface_return = return_type_kind != null and return_type_kind.? == .callback_interface;

        return_type = if (is_callback_interface_return)
            "runtime.JSValue"
        else if (is_interface_return)
            "*runtime.Instance"
        else if (type_registry) |reg|
            mapWebIDLTypeWithRegistry(op.idlType, reg).type_name
        else
            mapWebIDLType(op.idlType);

        // Convert bare anyopaque to JSValue (for sequences, promises, union types, etc.)
        // These are truly unknown/dynamic types that need runtime handling
        if (std.mem.eql(u8, return_type, "anyopaque")) {
            return_type = "runtime.JSValue";
        }
        // A typedef of a sequence (or a FrozenArray/ObservableArray) returns what the direct
        // type returns: a runtime.JSValue the impl makes. The typedef's own Zig type is a slice
        // the binding's return conversion has no case for (`typedef sequence<PerformanceEntry>
        // PerformanceEntryList` reached script as undefined, 2026-10-04).
        if (return_type_kind != null and return_type_kind.? == .typedef) {
            if (type_registry) |reg| if (reg.resolve(op.idlType.type)) |info| {
                if (info.aliases_array) return_type = "runtime.JSValue";
            };
        }
    }

    // Check if return type is nullable (WebIDL T? type)
    const is_nullable_return = op.idlType.nullable;

    const has_ce_reactions = operationRunsCEReactions(op);
    const has_new_object = hasExtendedAttribute(op.extAttrs, "NewObject");

    // Write extended attributes as comment
    try writeExtendedAttributesComment(writer, op.extAttrs);

    // Generate function name: call_static_<name> for static, call_<name> for instance
    if (is_static) {
        try writer.print("    pub fn call_static_{s}{s}(instance: *runtime.Instance", .{ name, suffix });
    } else {
        try writer.print("    pub fn call_{s}{s}(instance: *runtime.Instance", .{ name, suffix });
    }

    // Write parameters
    for (op.arguments) |arg| {
        try writer.writeAll(", ");
        try writeEscapedInterfaceParamName(writer, arg.name, arg.idlType);
        try writer.writeAll(": ");

        // Handle optional parameters: optional T becomes Opt(T)
        if (arg.optional) {
            try writer.writeAll("webidl.Opt(");
        }

        // A sequence argument: the slice of its converted elements, which the
        // binding converts in argument order and the `sequence_arguments`
        // table tells from a variadic (`sequenceArgumentElement`).
        if (sequenceArgumentElement(arg, type_registry)) |element| {
            try writeSequenceArgType(writer, arg, element, type_registry);
            if (arg.optional) try writer.writeAll(")");
            continue;
        }

        // Handle variadic parameters: T... becomes []const T
        if (arg.variadic) {
            try writer.writeAll("[]const ");
        }

        // Check for union types FIRST (before anyopaque fallback)
        // This handles both variadic and non-variadic union parameters
        if (arg.idlType.unionTypes) |union_types| {
            if (isNodeOrDOMStringUnion(union_types)) {
                // Use tagged union for (Node or DOMString) pattern
                // Handle nullable: (Node or DOMString)? is unusual but possible
                if (arg.idlType.nullable and !arg.variadic) {
                    try writer.writeAll("?");
                }
                try writer.writeAll("mixins.ParentNode.NodeOrString");

                // Close optional wrapper if needed
                if (arg.optional) {
                    try writer.writeAll(")");
                }
                continue; // Skip rest of type processing
            }
            // All other inline unions (including Trusted Types) are named as
            // typedefs by argument_unions.nameTrustedTypeUnions / nameEveryUnion
            // before writer.zig runs; direct writer unit tests without those
            // passes fall through to mapWebIDLTypeWithRegistry -> runtime.JSValue.
        }

        // Check if parameter type is an interface - if so, use *runtime.Instance
        // Callback interfaces use runtime.BorrowedCallbackInterface: the
        // object, BORROWED for the call (kept with `keep()`,
        // engine.keepCallbackInterface)
        const type_kind = if (type_registry) |reg| reg.lookup(arg.idlType.type) else null;
        const is_interface_param = type_kind != null and type_kind.? == .interface;
        const is_callback_interface_param = type_kind != null and type_kind.? == .callback_interface;

        var arg_type = if (is_callback_interface_param)
            "runtime.BorrowedCallbackInterface"
        else if (is_interface_param)
            "*runtime.Instance"
        else if (type_registry) |reg|
            mapWebIDLTypeWithRegistry(arg.idlType, reg).type_name
        else
            mapWebIDLType(arg.idlType);

        // Convert bare anyopaque to JSValue (for unknown types, sequences, promises, etc.)
        // These are truly dynamic types that need runtime handling
        if (std.mem.eql(u8, arg_type, "anyopaque")) {
            arg_type = "runtime.JSValue";
        }
        // A typedef of a sequence (or a FrozenArray/ObservableArray) passes what the direct
        // type passes: a runtime.JSValue the impl converts, as the return side does above. The
        // typedef's own Zig type is a slice, which the binding reads as a variadic
        // (engines/v8/interface.zig isVariadicParam): `write(ClipboardItems data)` converted
        // its Array as one ClipboardItem and rejected every call (lane clip1, 2026-12-05).
        if (!arg.variadic and type_kind != null and type_kind.? == .typedef) {
            if (type_registry) |reg| if (reg.resolve(arg.idlType.type)) |info| {
                if (info.aliases_array) arg_type = "runtime.JSValue";
            };
        }

        // Handle nullable parameters: T? becomes ?T (but not for variadic - slice handles null)
        if (arg.idlType.nullable and !arg.variadic) {
            try writer.print("?{s}", .{arg_type});
        } else {
            try writer.print("{s}", .{arg_type});
        }

        // Close optional wrapper if needed
        if (arg.optional) {
            try writer.writeAll(")");
        }
    }

    // For nullable return types, return ?T instead of T (allows returning null instead of error)
    if (is_nullable_return) {
        try writer.print(") anyerror!?{s} {{\n", .{return_type});
    } else {
        try writer.print(") anyerror!{s} {{\n", .{return_type});
    }

    if (gated) {
        if (is_static) {
            try writer.print("        if (comptime @hasDecl({s}, \"call_static_{s}{s}\")) {{\n", .{ impl_name, name, suffix });
        } else {
            try writer.print("        if (comptime @hasDecl({s}, \"call_{s}{s}\")) {{\n", .{ impl_name, name, suffix });
        }
    } else {
        // GH #216: with no impl function the operation is not exposed, and
        // this delegate refuses to compile (ImplementedTable).
        var function_buf: [256]u8 = undefined;
        const function = try std.fmt.bufPrint(&function_buf, "{s}{s}", .{ name, suffix });
        try writeImplementedGate(writer, impl_name, if (is_static) "call_static_" else "call_", function, name);
    }

    // A [CEReactions] operation returning a platform object runs `end`
    // explicitly, around a check of its result (writeCEReactionsGuardedCall).
    const guards_result = has_ce_reactions and std.mem.eql(u8, return_type, "*runtime.Instance");
    if (has_ce_reactions) {
        if (guards_result) try writeCEReactionsBegin(writer, is_static) else try writeCEReactionsBracket(writer, is_static);
        try ce_functions.add("{s}{s}{s}", .{ if (is_static) "call_static_" else "call_", name, suffix });
    }

    if (has_new_object) {
        try writer.writeAll("        // [NewObject] - Caller owns the returned object\n");
    }

    // [EnforceRange] and [Clamp] are steps of the argument's conversion, which
    // the binding runs (the `enforce_range` and `clamp` tables): on the number
    // itself, before it wraps, and not at all for an optional argument left
    // out. Checked here, on the already-converted value, every value was in
    // range and every omitted optional failed.
    if (op.arguments.len > 0) {
        try writer.writeAll("        \n");
    }

    // Call impl with matching convention: call_static_<name> for static, call_<name> for instance
    if (guards_result) {
        try writeCEReactionsGuardedCall(writer, if (is_static) "call_static_" else "call_", impl_name, name, suffix, op.arguments, is_nullable_return);
    } else {
        if (is_static) {
            try writer.print("        return try {s}.call_static_{s}{s}(instance", .{ impl_name, name, suffix });
        } else {
            try writer.print("        return try {s}.call_{s}{s}(instance", .{ impl_name, name, suffix });
        }

        // Pass arguments
        // Note: webidl.Opt() parameters are passed directly (not unwrapped)
        // The impl is responsible for checking .wasPassed() and handling defaults
        for (op.arguments) |arg| {
            try writer.writeAll(", ");
            try writeEscapedInterfaceParamName(writer, arg.name, arg.idlType);
        }

        try writer.writeAll(");\n");
    }
    if (gated) {
        try writer.writeAll("        } else {\n");
        try writer.writeAll("            return error.NotImplemented;\n");
        try writer.writeAll("        }\n");
    }
    try writer.writeAll("    }\n\n");
}

/// WebIDL's `length` for `op`'s function object: the fewest required
/// arguments of any overload with its name (instance and static kept apart).
/// Spec: https://webidl.spec.whatwg.org/#dfn-create-operation-function
fn overloadArity(overload_ops: []const types.Operation, op: types.Operation) usize {
    var arity = requiredArgumentCount(op);
    const name = op.name orelse return arity;
    for (overload_ops) |other| {
        const other_name = other.name orelse continue;
        if (other.static != op.static or !std.mem.eql(u8, other_name, name)) continue;
        arity = @min(arity, requiredArgumentCount(other));
    }
    return arity;
}

pub fn requiredArgumentCount(op: types.Operation) usize {
    var count: usize = 0;
    for (op.arguments) |arg| {
        if (arg.optional or arg.variadic) break;
        count += 1;
    }
    return count;
}

fn constructorRequiredArgumentCount(constructor: types.Constructor) usize {
    // WebIDL effective overload set 5.8–5.9 removes only TRAILING optionals.
    // A required argument can follow an optional one (GPUPipelineError).
    // C/F/S split 1/2/0 for that constructor's length; with no majority,
    // follow the spec and Firefox's overloadLength (2026-10-21):
    // https://github.com/mozilla-firefox/firefox/blob/main/dom/bindings/Codegen.py
    var count = constructor.arguments.len;
    while (count > 0) {
        const arg = constructor.arguments[count - 1];
        if (!arg.optional and !arg.variadic) break;
        count -= 1;
    }
    return count;
}

/// The overloads of each overloaded regular operation, after the first.
///
/// For `open` on XMLHttpRequest - `open(method, url)` and
/// `open(method, url, async, username, password)` - this writes
/// `call_open__1` with the second overload's arguments, delegating to
/// `XMLHttpRequestImpl.call_open__1` once the impl declares it, and an entry in
/// `overloads`:
///
///     pub const overloads = .{
///         .{ "open", &[_]webidl.overload_resolution.Overload{
///             .{ .function = "call_open", .args = &.{ ... } },
///             .{ .function = "call_open__1", .implemented = @hasDecl(..), .args = &.{ ... } },
///         } },
///     };
///
/// The binding (`MethodCallback` in engines/v8/interface.zig) is installed for
/// the FIRST overload, as it always was; when that function is called it runs
/// the overload resolution algorithm over this table and forwards to the chosen
/// overload. Each argument carries the categories step 12 of the algorithm
/// distinguishes on - see `writeOverloadKinds`.
///
/// Static and special operations are not overloaded here: the whole IDL corpus
/// has one static overload set (SubtleCrypto.supports) and the special ones
/// are named-property handlers with their own binding.
fn writeOverloadDelegates(
    writer: anytype,
    impl_name: []const u8,
    type_registry: ?*const @import("ir.zig").TypeRegistry,
    overload_ops: []const types.Operation,
    options: DelegateOptions,
    ce_functions: *CEReactionsFunctions,
) !void {
    const allocator = std.heap.page_allocator;
    const overload_sets = try overload.groupOperationsByName(allocator, overload_ops);
    defer overload.freeOverloadSets(allocator, overload_sets);

    var any = false;
    for (overload_sets) |set| {
        if (!isResolvableOverloadSet(set)) continue;
        any = true;
        for (set.operations[1..], 1..) |op, k| {
            if (inheritedFrom(options, op.mixin)) |mixin| {
                try writer.print("    pub const call_{s}__{d} = mixins.{s}.call_{s}__{d};\n\n", .{ set.name, k, mixin, set.name, k });
                // The mixin module's delegate runs the bracket.
                if (operationRunsCEReactions(op)) try ce_functions.add("call_{s}__{d}", .{ set.name, k });
                continue;
            }
            var suffix_buf: [16]u8 = undefined;
            const suffix = try std.fmt.bufPrint(&suffix_buf, "__{d}", .{k});
            try writeOperationDelegate(writer, impl_name, op, type_registry, suffix, true, ce_functions);
        }
    }
    if (!any) return;

    try writer.writeAll("    /// WebIDL overload sets: every overload of each overloaded operation,\n");
    try writer.writeAll("    /// in IDL order, for the overload resolution algorithm\n");
    try writer.writeAll("    /// (webidl.overload_resolution). The binding is installed for the first\n");
    try writer.writeAll("    /// overload and forwards to the one the arguments select.\n");
    try writer.writeAll("    pub const overloads = .{\n");
    for (overload_sets) |set| {
        if (!isResolvableOverloadSet(set)) continue;
        try writer.print("        .{{ \"{s}\", &[_]webidl.overload_resolution.Overload{{\n", .{set.name});
        for (set.operations, 0..) |op, k| {
            if (k == 0) {
                try writer.print("            .{{ .function = \"call_{s}\", .args = &.{{", .{set.name});
            } else {
                // An inherited overload is implemented when the mixin's impl
                // has it; the mixin module's gated delegate answers either way.
                // GH #216: a whole-body NotImplemented stub is not implemented.
                var stub_buf: [256]u8 = undefined;
                const overload_function = try std.fmt.bufPrint(&stub_buf, "call_{s}__{d}", .{ set.name, k });
                if (try modelStub(options.model, if (inheritedFrom(options, op.mixin)) |mixin| mixin else impl_name, overload_function)) {
                    try writer.print("            .{{ .function = \"call_{s}__{d}\", .implemented = false, .args = &.{{", .{ set.name, k });
                } else if (inheritedFrom(options, op.mixin)) |mixin| {
                    try writer.print("            .{{ .function = \"call_{s}__{d}\", .implemented = @hasDecl(@import(\"impls\").{s}, \"call_{s}__{d}\"), .args = &.{{", .{ set.name, k, mixin, set.name, k });
                } else {
                    try writer.print("            .{{ .function = \"call_{s}__{d}\", .implemented = @hasDecl({s}, \"call_{s}__{d}\"), .args = &.{{", .{ set.name, k, impl_name, set.name, k });
                }
            }
            for (op.arguments, 0..) |arg, i| {
                if (i > 0) try writer.writeAll(",");
                try writer.writeAll(" ");
                try writeOverloadArg(writer, arg, type_registry);
            }
            try writer.writeAll(" } },\n");
        }
        try writer.writeAll("        } },\n");
    }
    try writer.writeAll("    };\n\n");
}

/// WebIDL [LegacyNullToEmptyString] (3.3.23): a DOMString annotated with it
/// converts JavaScript null to "" rather than to "null". The binding converts
/// by Zig type alone, so it needs to be told which values carry it:
///
///     pub const legacy_null_to_empty = .{
///         .{ "call_createDocument", 0b10 },   // bit i = argument i
///         .{ "set_data", 0b1 },               // an attribute's value
///     };
///
/// Keyed by the Zig function the binding installs - own members only, since an
/// inherited one binds through its own interface's template.
fn writeLegacyNullToEmpty(
    writer: anytype,
    own_attributes: []const types.Attribute,
    overload_ops: []const types.Operation,
) !void {
    const allocator = std.heap.page_allocator;

    var any = false;
    for (own_attributes) |attr| {
        if (!attr.readonly and nullToEmpty(attr.extAttrs, attr.idlType)) any = true;
    }
    for (overload_ops) |op| {
        if (legacyNullToEmptyMask(op) != 0) any = true;
    }
    if (!any) return;

    try writer.writeAll("    /// WebIDL [LegacyNullToEmptyString]: the values null converts to \"\" for\n");
    try writer.writeAll("    /// (bit i = argument i; an attribute setter's value is bit 0).\n");
    try writer.writeAll("    pub const legacy_null_to_empty = .{\n");
    for (own_attributes) |attr| {
        if (attr.readonly or !nullToEmpty(attr.extAttrs, attr.idlType)) continue;
        const sanitized_name = try sanitizeFunctionName(allocator, attr.name);
        defer if (!std.mem.eql(u8, sanitized_name, attr.name)) allocator.free(sanitized_name);
        try writer.print("        .{{ \"{s}{s}\", 0b1 }},\n", .{ setterPrefix(attr), sanitized_name });
    }
    const overload_sets = try overload.groupOperationsByName(allocator, overload_ops);
    defer overload.freeOverloadSets(allocator, overload_sets);
    for (overload_sets) |set| {
        // An unresolvable overload set binds one function taking a union of
        // argument lists; nothing there converts argument by argument.
        if (set.isOverloaded() and !isResolvableOverloadSet(set)) continue;
        for (set.operations, 0..) |op, k| {
            const mask = legacyNullToEmptyMask(op);
            if (mask == 0) continue;
            const name = op.name orelse continue;
            const prefix = if (op.static) "call_static_" else "call_";
            if (k == 0) {
                try writer.print("        .{{ \"{s}{s}\", 0b{b} }},\n", .{ prefix, name, mask });
            } else {
                try writer.print("        .{{ \"{s}{s}__{d}\", 0b{b} }},\n", .{ prefix, name, k, mask });
            }
        }
    }
    try writer.writeAll("    };\n\n");
}

/// WebIDL 3.2.7 `float` and 3.2.9 `double`, not their `unrestricted` forms:
/// "Let x be ? ToNumber(V). If x is NaN, +Infinity, or -Infinity, then throw a
/// TypeError." Codegen maps all four to f32/f64, so the binding learns which
/// values are restricted from this table - keyed like `legacy_null_to_empty`,
/// bit i for argument i and bit 0 for an attribute setter's value - and checks
/// each one at its own conversion step:
///
///     pub const restricted_floats = .{ .{ "set_max", 0b1 }, .{ "call_seek", 0b101 } };
///
/// A namespace writes the same table for its operations (generator.zig,
/// generateNamespace): the namespace binding reads it as an interface's
/// operation binding does.
pub fn writeRestrictedFloats(
    writer: anytype,
    own_attributes: []const types.Attribute,
    overload_ops: []const types.Operation,
    model: ?*const ir.IR,
) !void {
    const allocator = std.heap.page_allocator;

    var any = false;
    for (own_attributes) |attr| {
        if (restrictedSetter(attr, model)) any = true;
    }
    for (overload_ops) |op| {
        if (restrictedFloatMask(op, model) != 0) any = true;
    }
    if (!any) return;

    try writer.writeAll("    /// WebIDL `double` and `float` (not `unrestricted`): the values NaN and\n");
    try writer.writeAll("    /// the infinities throw a TypeError for (bit i = argument i; an attribute\n");
    try writer.writeAll("    /// setter's value is bit 0).\n");
    try writer.writeAll("    pub const restricted_floats = .{\n");
    for (own_attributes) |attr| {
        if (!restrictedSetter(attr, model)) continue;
        const sanitized_name = try sanitizeFunctionName(allocator, attr.name);
        defer if (!std.mem.eql(u8, sanitized_name, attr.name)) allocator.free(sanitized_name);
        try writer.print("        .{{ \"set_{s}\", 0b1 }},\n", .{sanitized_name});
    }
    const overload_sets = try overload.groupOperationsByName(allocator, overload_ops);
    defer overload.freeOverloadSets(allocator, overload_sets);
    for (overload_sets) |set| {
        // An unresolvable overload set binds one function taking a union of
        // argument lists; nothing there converts argument by argument.
        if (set.isOverloaded() and !isResolvableOverloadSet(set)) continue;
        for (set.operations, 0..) |op, k| {
            const mask = restrictedFloatMask(op, model);
            if (mask == 0) continue;
            const name = op.name orelse continue;
            const prefix = if (op.static) "call_static_" else "call_";
            if (k == 0) {
                try writer.print("        .{{ \"{s}{s}\", 0b{b} }},\n", .{ prefix, name, mask });
            } else {
                try writer.print("        .{{ \"{s}{s}__{d}\", 0b{b} }},\n", .{ prefix, name, k, mask });
            }
        }
    }
    try writer.writeAll("    };\n\n");
}

/// WebIDL [EnforceRange] (3.3.6) and [Clamp] (3.3.3) change an integer
/// conversion's steps (ConvertToInt steps 6 and 7), so the binding runs them
/// itself, on the number before it wraps. It learns which values carry them
/// from these tables - keyed like `restricted_floats`, bit i for argument i
/// and bit 0 for an attribute setter's value:
///
///     pub const enforce_range = .{ .{ "call_open", 0b10 } };
///     pub const clamp = .{ .{ "call_slice", 0b11 } };
fn writeIntegerConversions(
    writer: anytype,
    own_attributes: []const types.Attribute,
    overload_ops: []const types.Operation,
) !void {
    inline for (.{ .{ "EnforceRange", "enforce_range" }, .{ "Clamp", "clamp" } }) |kind| {
        try writeIntegerConversionTable(writer, own_attributes, overload_ops, kind[0], kind[1]);
    }
}

fn writeIntegerConversionTable(
    writer: anytype,
    own_attributes: []const types.Attribute,
    overload_ops: []const types.Operation,
    comptime attribute: []const u8,
    comptime table: []const u8,
) !void {
    const allocator = std.heap.page_allocator;
    var any = false;
    for (own_attributes) |attr| {
        if (integerSetter(attr, attribute)) any = true;
    }
    for (overload_ops) |op| {
        if (argumentMask(op.arguments, attribute) != 0) any = true;
    }
    if (!any) return;

    try writer.writeAll("    /// WebIDL [" ++ attribute ++ "]: the integer arguments and attribute values\n");
    try writer.writeAll("    /// whose conversion takes that branch of ConvertToInt (bit i = argument i;\n");
    try writer.writeAll("    /// an attribute setter's value is bit 0).\n");
    try writer.writeAll("    pub const " ++ table ++ " = .{\n");
    for (own_attributes) |attr| {
        if (!integerSetter(attr, attribute)) continue;
        const sanitized_name = try sanitizeFunctionName(allocator, attr.name);
        defer if (!std.mem.eql(u8, sanitized_name, attr.name)) allocator.free(sanitized_name);
        try writer.print("        .{{ \"set_{s}\", 0b1 }},\n", .{sanitized_name});
    }
    const overload_sets = try overload.groupOperationsByName(allocator, overload_ops);
    defer overload.freeOverloadSets(allocator, overload_sets);
    for (overload_sets) |set| {
        // An unresolvable overload set binds one function taking a union of
        // argument lists; nothing there converts argument by argument.
        if (set.isOverloaded() and !isResolvableOverloadSet(set)) continue;
        for (set.operations, 0..) |op, k| {
            const mask = argumentMask(op.arguments, attribute);
            if (mask == 0) continue;
            const name = op.name orelse continue;
            const prefix = if (op.static) "call_static_" else "call_";
            if (k == 0) {
                try writer.print("        .{{ \"{s}{s}\", 0b{b} }},\n", .{ prefix, name, mask });
            } else {
                try writer.print("        .{{ \"{s}{s}__{d}\", 0b{b} }},\n", .{ prefix, name, k, mask });
            }
        }
    }
    try writer.writeAll("    };\n\n");
}

/// A writable, non-static attribute whose type carries `attribute`
/// ([EnforceRange] or [Clamp]).
fn integerSetter(attr: types.Attribute, comptime attribute: []const u8) bool {
    return !attr.readonly and !attr.static and hasExtendedAttribute(attr.extAttrs, attribute);
}

/// Bit i set when argument i carries `attribute`.
fn argumentMask(arguments: []const types.Argument, comptime attribute: []const u8) u32 {
    var mask: u32 = 0;
    for (arguments, 0..) |arg, i| {
        if (i >= 32) break;
        if (hasExtendedAttribute(arg.extAttrs, attribute)) mask |= @as(u32, 1) << @intCast(i);
    }
    return mask;
}

/// A constructor's [EnforceRange] and [Clamp] arguments, as masks (bit i =
/// argument i) the binding's constructor path reads:
///
///     pub const constructor_enforce_range = 0b11;
pub fn writeConstructorIntegerConversions(writer: anytype, constructor: types.Constructor) !void {
    inline for (.{ .{ "EnforceRange", "constructor_enforce_range" }, .{ "Clamp", "constructor_clamp" } }) |kind| {
        const mask = argumentMask(constructor.arguments, kind[0]);
        if (mask != 0) {
            try writer.writeAll("    /// WebIDL [" ++ kind[0] ++ "] constructor arguments (bit i = argument i).\n");
            try writer.print("    pub const " ++ kind[1] ++ ": u32 = 0b{b};\n\n", .{mask});
        }
    }
}

/// A constructor's restricted `double` and `float` arguments (WebIDL 3.2.5,
/// 3.2.7: NaN and the infinities are a TypeError), for the binding's
/// constructor path - keyed by the ConstructorArgs variant for an overloaded
/// constructor ("" for a sole one), bit i for argument i, as
/// `restricted_floats` is for an operation:
///
///     pub const constructor_restricted_floats = .{ .{ "", 0b1 } };
///
/// Every constructor of the interface is listed, each overload under its
/// own variant (overload.generateConstructorVariantName). Without the table
/// `new CSSUnitValue(NaN, "px")` made a value Chrome and Safari refuse.
pub fn writeConstructorRestrictedFloats(
    writer: anytype,
    constructors: []const types.Constructor,
    model: ?*const ir.IR,
) !void {
    const allocator = std.heap.page_allocator;
    var any = false;
    for (constructors) |ctor| {
        if (argumentsRestrictedFloatMask(ctor.arguments, model) != 0) any = true;
    }
    if (!any) return;

    try writer.writeAll("    /// WebIDL `double` and `float` constructor arguments (not `unrestricted`):\n");
    try writer.writeAll("    /// NaN and the infinities throw a TypeError for (ConstructorArgs variant -\n");
    try writer.writeAll("    /// \"\" for a sole constructor -, bit i = argument i).\n");
    try writer.writeAll("    pub const constructor_restricted_floats = .{\n");
    for (constructors) |ctor| {
        const mask = argumentsRestrictedFloatMask(ctor.arguments, model);
        if (mask == 0) continue;
        const variant = if (constructors.len == 1) try allocator.dupe(u8, "") else try overload.generateConstructorVariantName(allocator, ctor);
        defer allocator.free(variant);
        try writer.print("        .{{ \"{s}\", 0b{b} }},\n", .{ variant, mask });
    }
    try writer.writeAll("    };\n\n");
}

/// A dictionary's [EnforceRange] and [Clamp] members, for the dictionary
/// converter:
///
///     pub const enforce_range_members = .{ "count" };
///
/// Written inside the dictionary's struct; nothing when it has none.
pub fn writeIntegerMembers(writer: anytype, members: []const types.DictionaryMember) !void {
    inline for (.{ .{ "EnforceRange", "enforce_range_members" }, .{ "Clamp", "clamp_members" } }) |kind| {
        var any = false;
        for (members) |member| {
            if (hasExtendedAttribute(member.extAttrs, kind[0])) any = true;
        }
        if (any) {
            try writer.writeAll("\n    /// [" ++ kind[0] ++ "] members: converted with that branch of ConvertToInt.\n");
            try writer.writeAll("    pub const " ++ kind[1] ++ " = .{");
            var first = true;
            for (members) |member| {
                if (!hasExtendedAttribute(member.extAttrs, kind[0])) continue;
                try writer.print("{s}\"{s}\"", .{ if (first) " " else ", ", member.name });
                first = false;
            }
            try writer.writeAll(" };\n");
        }
    }
}

/// A writable, non-static attribute whose setter converts a restricted float.
/// (A static setter binds through a path that reads no table, as for
/// `legacy_null_to_empty`.)
fn restrictedSetter(attr: types.Attribute, model: ?*const ir.IR) bool {
    return !attr.readonly and !attr.static and isRestrictedFloat(attr.idlType, model);
}

fn restrictedFloatMask(op: types.Operation, model: ?*const ir.IR) u32 {
    return argumentsRestrictedFloatMask(op.arguments, model);
}

/// Bit i set when argument i converts as a restricted float (`isRestrictedFloat`).
fn argumentsRestrictedFloatMask(arguments: []const types.Argument, model: ?*const ir.IR) u32 {
    var mask: u32 = 0;
    for (arguments, 0..) |arg, i| {
        if (i >= 32) break;
        if (isRestrictedFloat(arg.idlType, model)) mask |= @as(u32, 1) << @intCast(i);
    }
    return mask;
}

/// Whether converting to `idl_type` is a restricted `double` or `float`
/// conversion: the type itself, a typedef of one (DOMHighResTimeStamp), its
/// nullable form, or a sequence or FrozenArray of one (each element is such a
/// conversion). Not a union: a union's conversion picks the member type
/// itself, and the union carries its own restricted arms
/// (`restricted_arms`, written with the union: generator.zig's typedef
/// writer). Not a record.
pub fn isRestrictedFloat(idl_type: types.IDLType, model: ?*const ir.IR) bool {
    if (idl_type.unionTypes != null or idl_type.record != null) return false;
    // The parser's sequence-element shape: check before `.generic`, because a
    // parsed sequence<T> has `.type == "sequence"` with `.generic == null` and
    // `.sequence != null`.
    if (idl_type.sequence) |element| return isRestrictedFloat(element.*, model);
    if (std.mem.eql(u8, idl_type.type, "sequence") or std.mem.eql(u8, idl_type.type, "FrozenArray")) {
        const inner = idl_type.generic orelse return false;
        return isRestrictedFloatName(std.mem.trim(u8, inner, " \t?"), model);
    }
    if (idl_type.generic != null) return false;
    return isRestrictedFloatName(idl_type.type, model);
}

fn isRestrictedFloatName(type_name: []const u8, model: ?*const ir.IR) bool {
    var name = type_name;
    // A typedef of a typedef, a few deep at most.
    var depth: usize = 0;
    while (depth < 8) : (depth += 1) {
        if (std.mem.eql(u8, name, "double") or std.mem.eql(u8, name, "float")) return true;
        const m = model orelse return false;
        const typedef = m.typedefs.get(name) orelse return false;
        const target = typedef.idlType;
        if (target.unionTypes != null or target.generic != null) return false;
        name = target.type;
    }
    return false;
}

/// WebIDL 3.2.19: only assignment to an attribute whose nullable callback
/// has [LegacyTreatNonObjectAsNull] preserves non-callable objects and maps
/// other values to null. Operations and unannotated callbacks stay strict.
fn writeLegacyCallbackAttributes(writer: anytype, attributes: []const types.Attribute, model: ?*const ir.IR) !void {
    var first = true;
    for (attributes) |attr| {
        if (attr.readonly or !isLegacyCallbackAttribute(attr.idlType, model)) continue;
        if (first) {
            try writer.writeAll("    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].\n");
            try writer.writeAll("    pub const legacy_treat_non_object_as_null = .{");
        }
        try writer.print("{s}\"set_{s}{s}\"", .{ if (first) "" else ", ", if (attr.static) "static_" else "", attr.name });
        first = false;
    }
    if (!first) try writer.writeAll("};\n\n");
}

fn isLegacyCallbackAttribute(idl_type: types.IDLType, model: ?*const ir.IR) bool {
    const m = model orelse return false;
    var target = idl_type;
    var nullable = false;
    for (0..16) |_| {
        if (target.unionTypes != null or target.generic != null or target.sequence != null or target.record != null) return false;
        nullable = nullable or target.nullable;
        if (m.callbacks.get(target.type)) |callback| {
            if (!nullable) return false;
            for (callback.extAttrs) |attr| {
                if (std.mem.eql(u8, attr.name, "LegacyTreatNonObjectAsNull")) return true;
            }
            return false;
        }
        const alias = m.typedefs.get(target.type) orelse return false;
        target = alias.idlType;
    }
    return false;
}

/// WebIDL 3.2.11 ByteString: "Let x be ? ToString(V). If the value of any
/// element of x is greater than 255, then throw a TypeError." Codegen maps
/// ByteString, USVString and DOMString's bytes all to `[]const u8`, so the
/// binding learns which values are ByteStrings from this table - keyed like
/// `restricted_floats`, bit i for argument i and bit 0 for an attribute
/// setter's value - and checks each one at its own conversion step:
///
///     pub const byte_string_arguments = .{ .{ "call_append", 0b11 }, .{ "call_open", 0b1 } };
fn writeByteStringArguments(
    writer: anytype,
    own_attributes: []const types.Attribute,
    overload_ops: []const types.Operation,
    model: ?*const ir.IR,
) !void {
    const allocator = std.heap.page_allocator;

    var any = false;
    for (own_attributes) |attr| {
        if (byteStringSetter(attr, model)) any = true;
    }
    for (overload_ops) |op| {
        if (byteStringMask(op, model) != 0) any = true;
    }
    if (!any) return;

    try writer.writeAll("    /// WebIDL ByteString values: a code unit above 0xFF throws a TypeError\n");
    try writer.writeAll("    /// for (bit i = argument i; an attribute setter's value is bit 0).\n");
    try writer.writeAll("    pub const byte_string_arguments = .{\n");
    for (own_attributes) |attr| {
        if (!byteStringSetter(attr, model)) continue;
        const sanitized_name = try sanitizeFunctionName(allocator, attr.name);
        defer if (!std.mem.eql(u8, sanitized_name, attr.name)) allocator.free(sanitized_name);
        try writer.print("        .{{ \"set_{s}\", 0b1 }},\n", .{sanitized_name});
    }
    const overload_sets = try overload.groupOperationsByName(allocator, overload_ops);
    defer overload.freeOverloadSets(allocator, overload_sets);
    for (overload_sets) |set| {
        // An unresolvable overload set binds one function taking a union of
        // argument lists; nothing there converts argument by argument.
        if (set.isOverloaded() and !isResolvableOverloadSet(set)) continue;
        for (set.operations, 0..) |op, k| {
            const mask = byteStringMask(op, model);
            if (mask == 0) continue;
            const name = op.name orelse continue;
            const prefix = if (op.static) "call_static_" else "call_";
            if (k == 0) {
                try writer.print("        .{{ \"{s}{s}\", 0b{b} }},\n", .{ prefix, name, mask });
            } else {
                try writer.print("        .{{ \"{s}{s}__{d}\", 0b{b} }},\n", .{ prefix, name, k, mask });
            }
        }
    }
    try writer.writeAll("    };\n\n");
}

/// A scalar ByteString result is a byte sequence, not UTF-8. Other string
/// types share its Zig representation, so the IDL model names the delegates
/// whose results need the byte-to-code-unit conversion. Sequence/record
/// results are already JavaScript values made by the implementation.
fn writeByteStringReturns(writer: anytype, attributes: []const types.Attribute, operations: []const types.Operation, model: ?*const ir.IR) !void {
    const allocator = std.heap.page_allocator;
    var names: std.ArrayList([]const u8) = .empty;
    defer {
        for (names.items) |name| allocator.free(name);
        names.deinit(allocator);
    }
    for (attributes) |attr| {
        if (!isScalarByteString(attr.idlType, model)) continue;
        const sanitized = try sanitizeFunctionName(allocator, attr.name);
        defer if (!std.mem.eql(u8, sanitized, attr.name)) allocator.free(sanitized);
        const name = try std.fmt.allocPrint(allocator, "get_{s}{s}", .{ if (attr.static) "static_" else "", sanitized });
        errdefer allocator.free(name);
        try names.append(allocator, name);
    }
    const anonymous = try special_operations.anonymousFunctions(allocator, operations);
    defer special_operations.freeAnonymous(allocator, anonymous);
    for (anonymous) |entry| {
        if (!isScalarByteString(entry.op.idlType, model)) continue;
        const name = try allocator.dupe(u8, entry.function);
        errdefer allocator.free(name);
        try names.append(allocator, name);
    }
    const sets = try overload.groupOperationsByName(allocator, operations);
    defer overload.freeOverloadSets(allocator, sets);
    for (sets) |set| {
        for (set.operations, 0..) |op, k| {
            if (!isScalarByteString(op.idlType, model)) continue;
            const op_name = op.name orelse continue;
            const prefix = if (op.static) "call_static_" else "call_";
            const name = if (k == 0)
                try std.fmt.allocPrint(allocator, "{s}{s}", .{ prefix, op_name })
            else
                try std.fmt.allocPrint(allocator, "{s}{s}__{d}", .{ prefix, op_name, k });
            errdefer allocator.free(name);
            try names.append(allocator, name);
        }
    }
    if (names.items.len == 0) return;
    try writer.writeAll("    /// WebIDL ByteString results: each byte becomes the code unit of its value.\n    pub const byte_string_returns = .{\n");
    for (names.items) |name| try writer.print("        \"{s}\",\n", .{name});
    try writer.writeAll("    };\n\n");
}

fn isScalarByteString(idl_type: types.IDLType, model: ?*const ir.IR) bool {
    var target = idl_type;
    for (0..16) |_| {
        if (target.unionTypes != null or target.generic != null or target.sequence != null or target.record != null) return false;
        if (std.mem.eql(u8, target.type, "ByteString")) return true;
        const m = model orelse return false;
        target = (m.typedefs.get(target.type) orelse return false).idlType;
    }
    return false;
}

/// WebIDL 3.2.14 object: "If V is not an Object, throw a TypeError." Codegen
/// types `object` as runtime.JSValue, as it types `any`, so the binding learns
/// which arguments are `object` - or a sequence of `object` - from this
/// table, keyed like `byte_string_arguments` (bit i for argument i):
///
///     pub const object_arguments = .{ .{ "call_postMessage", 0b10 } };
///
/// Without it any value converted: `port.postMessage(m, [1])` and
/// `structuredClone(0, {transfer: [1]})` reached the serializer (a
/// DataCloneError) where WebIDL - and Chrome - throw a TypeError in
/// conversion.
fn writeObjectArguments(
    writer: anytype,
    overload_ops: []const types.Operation,
    model: ?*const ir.IR,
) !void {
    const allocator = std.heap.page_allocator;
    var any = false;
    for (overload_ops) |op| {
        if (objectMask(op, model) != 0) any = true;
    }
    if (!any) return;
    try writer.writeAll("    /// WebIDL `object` arguments (or sequences of `object`): a value that is\n");
    try writer.writeAll("    /// not an Object throws a TypeError (bit i = argument i).\n");
    try writer.writeAll("    pub const object_arguments = .{\n");
    const overload_sets = try overload.groupOperationsByName(allocator, overload_ops);
    defer overload.freeOverloadSets(allocator, overload_sets);
    for (overload_sets) |set| {
        if (set.isOverloaded() and !isResolvableOverloadSet(set)) continue;
        for (set.operations, 0..) |op, k| {
            const mask = objectMask(op, model);
            if (mask == 0) continue;
            const name = op.name orelse continue;
            const prefix = if (op.static) "call_static_" else "call_";
            if (k == 0) {
                try writer.print("        .{{ \"{s}{s}\", 0b{b} }},\n", .{ prefix, name, mask });
            } else {
                try writer.print("        .{{ \"{s}{s}__{d}\", 0b{b} }},\n", .{ prefix, name, k, mask });
            }
        }
    }
    try writer.writeAll("    };\n\n");
}

/// WebIDL sequence types (3.2.21): which slice parameters are ONE sequence
/// argument (`sequenceArgumentElement`) rather than a variadic `T...`, keyed
/// like `byte_string_arguments` (bit i for argument i). The binding converts
/// a sequence argument in its place in the argument list (lane seq1, GitHub
/// #505); a slice parameter with no bit is a variadic:
///
///     pub const sequence_arguments = .{ .{ "call_any", 0b1 }, .{ "call_postMessage", 0b100 } };
fn writeSequenceArguments(
    writer: anytype,
    overload_ops: []const types.Operation,
    type_registry: ?*const ir.TypeRegistry,
) !void {
    const allocator = std.heap.page_allocator;
    var any = false;
    for (overload_ops) |op| {
        if (sequenceArgumentBits(op.arguments, type_registry) != 0) any = true;
    }
    if (!any) return;
    try writer.writeAll("    /// WebIDL sequence arguments: the slice parameters that are one sequence\n");
    try writer.writeAll("    /// argument, converted in their place, never a variadic (bit i = argument i).\n");
    try writer.writeAll("    pub const sequence_arguments = .{\n");
    const overload_sets = try overload.groupOperationsByName(allocator, overload_ops);
    defer overload.freeOverloadSets(allocator, overload_sets);
    for (overload_sets) |set| {
        // An unresolvable overload set binds one function taking a union of
        // argument lists; nothing there converts argument by argument.
        if (set.isOverloaded() and !isResolvableOverloadSet(set)) continue;
        for (set.operations, 0..) |op, k| {
            const mask = sequenceArgumentBits(op.arguments, type_registry);
            if (mask == 0) continue;
            const name = op.name orelse continue;
            const prefix = if (op.static) "call_static_" else "call_";
            if (k == 0) {
                try writer.print("        .{{ \"{s}{s}\", 0b{b} }},\n", .{ prefix, name, mask });
            } else {
                try writer.print("        .{{ \"{s}{s}__{d}\", 0b{b} }},\n", .{ prefix, name, k, mask });
            }
        }
    }
    try writer.writeAll("    };\n\n");
}

fn objectMask(op: types.Operation, model: ?*const ir.IR) u32 {
    var mask: u32 = 0;
    for (op.arguments, 0..) |arg, i| {
        if (i >= 32) break;
        if (arg.variadic) continue;
        if (isObjectType(arg.idlType, model)) mask |= @as(u32, 1) << @intCast(i);
    }
    return mask;
}

/// Whether `idl_type` is `object` (or `object?`, or a typedef of it), or a
/// sequence or FrozenArray of `object`.
pub fn isObjectType(idl_type: types.IDLType, model: ?*const ir.IR) bool {
    if (idl_type.unionTypes != null or idl_type.record != null) return false;
    if (idl_type.sequence) |inner| return !inner.nullable and inner.sequence == null and isObjectType(inner.*, model);
    if (std.mem.eql(u8, idl_type.type, "sequence") or std.mem.eql(u8, idl_type.type, "FrozenArray")) {
        const inner = idl_type.generic orelse return false;
        return isObjectName(std.mem.trim(u8, inner, " \t"), model);
    }
    if (idl_type.generic != null) return false;
    return isObjectName(idl_type.type, model);
}

fn isObjectName(type_name: []const u8, model: ?*const ir.IR) bool {
    var name = type_name;
    var depth: usize = 0;
    while (depth < 8) : (depth += 1) {
        if (std.mem.eql(u8, name, "object")) return true;
        const m = model orelse return false;
        const typedef = m.typedefs.get(name) orelse return false;
        const target = typedef.idlType;
        if (target.unionTypes != null or target.generic != null or target.sequence != null) return false;
        name = target.type;
    }
    return false;
}

/// A dictionary's `object` members (or sequences of `object`), for the
/// dictionary converter - `object_arguments`' rule for a member:
///
///     pub const object_members = .{ "transfer" };
pub fn writeObjectMembers(w: anytype, members: []const types.DictionaryMember, model: ?*const ir.IR) !void {
    var any = false;
    for (members) |member| {
        if (isObjectType(member.idlType, model)) any = true;
    }
    if (!any) return;
    try w.writeAll("\n    /// WebIDL `object` members (or sequences of `object`): a value that is\n");
    try w.writeAll("    /// not an Object throws a TypeError when the dictionary is converted.\n");
    try w.writeAll("    pub const object_members = .{");
    var first = true;
    for (members) |member| {
        if (!isObjectType(member.idlType, model)) continue;
        try w.print("{s}\"{s}\"", .{ if (first) " " else ", ", member.name });
        first = false;
    }
    try w.writeAll(" };\n");
}

fn byteStringSetter(attr: types.Attribute, model: ?*const ir.IR) bool {
    return !attr.readonly and !attr.static and isByteString(attr.idlType, model);
}

fn byteStringMask(op: types.Operation, model: ?*const ir.IR) u32 {
    var mask: u32 = 0;
    for (op.arguments, 0..) |arg, i| {
        if (i >= 32) break;
        if (isByteString(arg.idlType, model)) mask |= @as(u32, 1) << @intCast(i);
    }
    return mask;
}

/// Whether converting to `idl_type` is a ByteString conversion: ByteString
/// itself, a typedef of it, its nullable form, or a sequence or FrozenArray
/// of one (each element is such a conversion). Not a union - its conversion
/// picks the member type itself - and not a record.
pub fn isByteString(idl_type: types.IDLType, model: ?*const ir.IR) bool {
    if (idl_type.unionTypes != null or idl_type.record != null) return false;
    if (std.mem.eql(u8, idl_type.type, "sequence") or std.mem.eql(u8, idl_type.type, "FrozenArray")) {
        const inner = idl_type.generic orelse return false;
        return isByteStringName(std.mem.trimEnd(u8, std.mem.trim(u8, inner, " \t"), "?"), model);
    }
    if (idl_type.generic != null or idl_type.sequence != null) return false;
    return isByteStringName(idl_type.type, model);
}

fn isByteStringName(type_name: []const u8, model: ?*const ir.IR) bool {
    var name = type_name;
    // A typedef of a typedef, a few deep at most.
    var depth: usize = 0;
    while (depth < 8) : (depth += 1) {
        if (std.mem.eql(u8, name, "ByteString")) return true;
        const m = model orelse return false;
        const typedef = m.typedefs.get(name) orelse return false;
        const target = typedef.idlType;
        if (target.unionTypes != null or target.generic != null) return false;
        name = target.type;
    }
    return false;
}

// =============================================================================
// Interface types (WebIDL 3.2.15)
// =============================================================================

/// The interface a value of `idl_type` converts to, when converting it is an
/// interface type conversion - WebIDL 3.2.15: "If V implements I, then return
/// the IDL interface type value that represents a reference to that platform
/// object. Throw a TypeError." - or a list of them: the interface itself, a
/// typedef of one (WindowProxy is Window), its nullable form, or a sequence,
/// FrozenArray or record whose elements are such conversions (each element
/// is converted by that algorithm), however deep. Null for every other type:
/// a union - its conversion picks the arm itself, by the arm's name - a
/// callback interface, a promise, an observable array.
///
/// Codegen maps every interface type to `*runtime.Instance`, so this is how
/// the binding learns which interface a value must implement
/// (`interface_arguments`, `constructor_interface_arguments`,
/// `interface_members`).
pub fn interfaceTypeName(idl_type: types.IDLType, type_registry: ?*const ir.TypeRegistry) ?[]const u8 {
    return interfaceTypeNameAt(idl_type, type_registry, 0);
}

fn interfaceTypeNameAt(t: types.IDLType, type_registry: ?*const ir.TypeRegistry, depth: u8) ?[]const u8 {
    if (depth >= 16) return null;
    if (t.unionTypes != null) return null;
    if (t.sequence) |element| return interfaceTypeNameAt(element.*, type_registry, depth + 1);
    if (t.record) |record| return interfaceTypeNameAt(record.value.*, type_registry, depth + 1);
    const eql = std.mem.eql;
    if (eql(u8, t.type, "sequence") or eql(u8, t.type, "FrozenArray")) {
        return interfaceTypeNameOfText(t.generic orelse return null, type_registry, depth + 1);
    }
    if (eql(u8, t.type, "record")) {
        return interfaceTypeNameOfText(recordValueText(t.generic orelse return null) orelse return null, type_registry, depth + 1);
    }
    // Promise<T>, ObservableArray<T>: no interface type conversion.
    if (t.generic != null) return null;
    return interfaceNamed(t.type, type_registry, depth);
}

/// `interfaceTypeName` for a type the parser left as text - a generic's
/// argument: "Node", "Node?", "sequence<Node>", "DOMString, Blob" is a
/// record's (see `recordValueText`).
fn interfaceTypeNameOfText(text: []const u8, type_registry: ?*const ir.TypeRegistry, depth: u8) ?[]const u8 {
    if (depth >= 16) return null;
    var name = std.mem.trim(u8, text, " \t\n");
    if (std.mem.endsWith(u8, name, "?")) name = std.mem.trimEnd(u8, name[0 .. name.len - 1], " \t\n");
    if (name.len == 0 or name[0] == '(') return null;
    inline for (.{ "sequence<", "FrozenArray<" }) |prefix| {
        if (std.mem.startsWith(u8, name, prefix) and std.mem.endsWith(u8, name, ">")) {
            return interfaceTypeNameOfText(name[prefix.len .. name.len - 1], type_registry, depth + 1);
        }
    }
    if (std.mem.startsWith(u8, name, "record<") and std.mem.endsWith(u8, name, ">")) {
        const value = recordValueText(name["record<".len .. name.len - 1]) orelse return null;
        return interfaceTypeNameOfText(value, type_registry, depth + 1);
    }
    if (std.mem.indexOfAny(u8, name, "<> ,") != null) return null;
    return interfaceNamed(name, type_registry, depth);
}

/// A record's value type, from the text of its type arguments ("K, V"): what
/// follows the comma outside any nested `<...>` or `(...)`.
fn recordValueText(arguments: []const u8) ?[]const u8 {
    var depth: usize = 0;
    for (arguments, 0..) |c, i| {
        switch (c) {
            '<', '(' => depth += 1,
            '>', ')' => depth -|= 1,
            ',' => if (depth == 0) return arguments[i + 1 ..],
            else => {},
        }
    }
    return null;
}

/// `name` itself when it names an interface (not a callback interface), the
/// interface its typedef resolves to, or null.
fn interfaceNamed(name: []const u8, type_registry: ?*const ir.TypeRegistry, depth: u8) ?[]const u8 {
    const reg = type_registry orelse return null;
    const info = reg.resolve(name) orelse return null;
    return switch (info.kind) {
        .interface => name,
        .typedef => interfaceTypeNameAt(info.underlying_type orelse return null, type_registry, depth + 1),
        else => null,
    };
}

/// One `interface_arguments` entry per interface-typed argument of `op`,
/// keyed by its delegate `function`.
fn writeInterfaceArgumentEntries(
    writer: anytype,
    function: []const u8,
    arguments: []const types.Argument,
    type_registry: ?*const ir.TypeRegistry,
) !void {
    for (arguments, 0..) |arg, i| {
        const name = interfaceTypeName(arg.idlType, type_registry) orelse continue;
        try writer.print("        .{{ \"{s}\", {d}, \"{s}\" }},\n", .{ function, i, name });
    }
}

fn hasInterfaceArgument(arguments: []const types.Argument, type_registry: ?*const ir.TypeRegistry) bool {
    for (arguments) |arg| {
        if (interfaceTypeName(arg.idlType, type_registry) != null) return true;
    }
    return false;
}

/// A writable attribute whose value converts to an interface type.
fn interfaceSetter(attr: types.Attribute, type_registry: ?*const ir.TypeRegistry) ?[]const u8 {
    if (attr.readonly) return null;
    return interfaceTypeName(attr.idlType, type_registry);
}

/// WebIDL 3.2.15: converting to an interface type I is a TypeError unless
/// the value implements I. Codegen maps every interface type to
/// `*runtime.Instance`, so the binding learns which interface each value
/// must implement from this table - one entry per interface-typed value: the
/// Zig function, the argument's index (0 for an attribute setter's value)
/// and the interface (`interfaceTypeName`: through typedefs, nullable and
/// the elements of a sequence, FrozenArray or record):
///
///     pub const interface_arguments = .{
///         .{ "set_relatedTarget", 0, "EventTarget" },
///         .{ "call_append__1", 1, "Blob" },
///     };
///
/// The anonymous getters, setters and deleters are keyed by their delegates
/// (`call_setter`, special_operations.anonymousFunctions).
fn writeInterfaceArguments(
    writer: anytype,
    own_attributes: []const types.Attribute,
    own_operations: []const types.Operation,
    overload_ops: []const types.Operation,
    type_registry: ?*const ir.TypeRegistry,
) !void {
    const allocator = std.heap.page_allocator;

    const anonymous = try special_operations.anonymousFunctions(allocator, own_operations);
    defer special_operations.freeAnonymous(allocator, anonymous);

    var any = false;
    for (own_attributes) |attr| {
        if (interfaceSetter(attr, type_registry) != null) any = true;
    }
    for (overload_ops) |op| {
        if (hasInterfaceArgument(op.arguments, type_registry)) any = true;
    }
    for (anonymous) |a| {
        if (hasInterfaceArgument(a.op.arguments, type_registry)) any = true;
    }
    if (!any) return;

    try writer.writeAll("    /// WebIDL interface types: the interface each interface-typed argument\n");
    try writer.writeAll("    /// and attribute value converts to - a TypeError unless the value implements\n");
    try writer.writeAll("    /// it (function, argument index - an attribute setter's value is 0 -,\n");
    try writer.writeAll("    /// interface; a nullable, sequence or record value by its elements').\n");
    try writer.writeAll("    pub const interface_arguments = .{\n");
    for (own_attributes) |attr| {
        const name = interfaceSetter(attr, type_registry) orelse continue;
        const sanitized_name = try sanitizeFunctionName(allocator, attr.name);
        defer if (!std.mem.eql(u8, sanitized_name, attr.name)) allocator.free(sanitized_name);
        try writer.print("        .{{ \"{s}{s}\", 0, \"{s}\" }},\n", .{ setterPrefix(attr), sanitized_name, name });
    }
    for (anonymous) |a| try writeInterfaceArgumentEntries(writer, a.function, a.op.arguments, type_registry);
    const overload_sets = try overload.groupOperationsByName(allocator, overload_ops);
    defer overload.freeOverloadSets(allocator, overload_sets);
    for (overload_sets) |set| {
        // An unresolvable overload set binds one function taking a union of
        // argument lists; nothing there converts argument by argument.
        if (set.isOverloaded() and !isResolvableOverloadSet(set)) continue;
        for (set.operations, 0..) |op, k| {
            const name = op.name orelse continue;
            const prefix = if (op.static) "call_static_" else "call_";
            const function = if (k == 0)
                try std.fmt.allocPrint(allocator, "{s}{s}", .{ prefix, name })
            else
                try std.fmt.allocPrint(allocator, "{s}{s}__{d}", .{ prefix, name, k });
            defer allocator.free(function);
            try writeInterfaceArgumentEntries(writer, function, op.arguments, type_registry);
        }
    }
    try writer.writeAll("    };\n\n");
}

/// A constructor's interface-typed arguments (see `writeInterfaceArguments`),
/// for the binding's constructor path - keyed by the ConstructorArgs variant
/// for an overloaded constructor ("" for a sole one) and the argument's index
/// within it:
///
///     pub const constructor_interface_arguments = .{
///         .{ "", 0, "HTMLFormElement" },
///         .{ "XRRigidTransform", 0, "XRRigidTransform" },
///     };
pub fn writeConstructorInterfaceArguments(
    writer: anytype,
    constructors: []const types.Constructor,
    type_registry: ?*const ir.TypeRegistry,
) !void {
    const allocator = std.heap.page_allocator;
    var any = false;
    for (constructors) |ctor| {
        if (hasInterfaceArgument(ctor.arguments, type_registry)) any = true;
    }
    if (!any) return;

    try writer.writeAll("    /// WebIDL interface types: the interface each interface-typed constructor\n");
    try writer.writeAll("    /// argument converts to (ConstructorArgs variant - \"\" for a sole\n");
    try writer.writeAll("    /// constructor -, argument index, interface).\n");
    try writer.writeAll("    pub const constructor_interface_arguments = .{\n");
    for (constructors) |ctor| {
        const variant = if (constructors.len == 1) try allocator.dupe(u8, "") else try overload.generateConstructorVariantName(allocator, ctor);
        defer allocator.free(variant);
        try writeInterfaceArgumentEntries(writer, variant, ctor.arguments, type_registry);
    }
    try writer.writeAll("    };\n\n");
}

/// A dictionary's interface-typed members (see `writeInterfaceArguments`),
/// for the dictionary converter:
///
///     pub const interface_members = .{
///         .{ "startContainer", "Node" },
///     };
///
/// Written inside the dictionary's struct; nothing when it has none.
pub fn writeInterfaceMembers(writer: anytype, members: []const types.DictionaryMember, type_registry: ?*const ir.TypeRegistry) !void {
    var any = false;
    for (members) |member| {
        if (interfaceTypeName(member.idlType, type_registry) != null) any = true;
    }
    if (!any) return;
    try writer.writeAll("\n    /// WebIDL interface types: the interface each interface-typed member\n");
    try writer.writeAll("    /// converts to - a TypeError unless the value implements it.\n");
    try writer.writeAll("    pub const interface_members = .{\n");
    for (members) |member| {
        const name = interfaceTypeName(member.idlType, type_registry) orelse continue;
        try writer.print("        .{{ \"{s}\", \"{s}\" }},\n", .{ member.name, name });
    }
    try writer.writeAll("    };\n");
}

/// A dictionary's ByteString members, for the dictionary converter:
///
///     pub const byte_string_members = .{ "method" };
///
/// Written inside the dictionary's struct; nothing when it has none.
pub fn writeByteStringMembers(writer: anytype, members: []const types.DictionaryMember, model: ?*const ir.IR) !void {
    var any = false;
    for (members) |member| {
        if (isByteString(member.idlType, model)) any = true;
    }
    if (!any) return;
    try writer.writeAll("\n    /// WebIDL ByteString members: a code unit above 0xFF throws a TypeError\n");
    try writer.writeAll("    /// when the dictionary is converted.\n");
    try writer.writeAll("    pub const byte_string_members = .{");
    var first = true;
    for (members) |member| {
        if (!isByteString(member.idlType, model)) continue;
        try writer.print("{s}\"{s}\"", .{ if (first) " " else ", ", member.name });
        first = false;
    }
    try writer.writeAll(" };\n");
}

/// A dictionary's restricted float members, for the dictionary converter:
///
///     pub const restricted_members = .{ "deltaX", "startTime" };
///
/// Written inside the dictionary's struct; nothing when it has none.
pub fn writeRestrictedMembers(writer: anytype, members: []const types.DictionaryMember, model: ?*const ir.IR) !void {
    var any = false;
    for (members) |member| {
        if (isRestrictedFloat(member.idlType, model)) any = true;
    }
    if (!any) return;
    try writer.writeAll("\n    /// WebIDL `double` and `float` members (not `unrestricted`): NaN and the\n");
    try writer.writeAll("    /// infinities throw a TypeError when the dictionary is converted.\n");
    try writer.writeAll("    pub const restricted_members = .{");
    var first = true;
    for (members) |member| {
        if (!isRestrictedFloat(member.idlType, model)) continue;
        try writer.print("{s}\"{s}\"", .{ if (first) " " else ", ", member.name });
        first = false;
    }
    try writer.writeAll(" };\n");
}

/// A dictionary's optional members whose type is nullable, for the
/// dictionary converter:
///
///     pub const nullable_members = .{ "body", "signal" };
///
/// WebIDL 3.2.18: a member is present unless its value is undefined, and a
/// present member converts by its type - a present null to null for a
/// nullable type, and through the type otherwise: ToString(null) is "null",
/// an enumeration's "null" or an interface's null a TypeError
/// (web-locks/acquire.https.any.js, `{mode: null}`). Every optional member is
/// `?T = null` - Zig's null for "not present" - whatever its IDL type, so the
/// converter needs to be told which members' null is a value. A nullable
/// type is `T?`, a typedef of one, or a union that includes one (WebIDL
/// 2.13.29 "includes a nullable type"). `any` members have their own table
/// (any_members). Written inside the dictionary's struct; nothing when it has
/// none.
pub fn writeNullableMembers(writer: anytype, members: []const types.DictionaryMember, model: ?*const ir.IR) !void {
    var any = false;
    for (members) |member| {
        if (isNullableMember(member, model)) any = true;
    }
    if (!any) return;
    try writer.writeAll("\n    /// Optional members whose IDL type is nullable: a present null is the\n");
    try writer.writeAll("    /// value null. Any other member's present null converts by its type.\n");
    try writer.writeAll("    pub const nullable_members = .{");
    var first = true;
    for (members) |member| {
        if (!isNullableMember(member, model)) continue;
        try writer.print("{s}\"{s}\"", .{ if (first) " " else ", ", member.name });
        first = false;
    }
    try writer.writeAll(" };\n");
}

/// Whether an optional dictionary member's type is nullable (see
/// writeNullableMembers). A required member is never listed: it converts a
/// present null by its type already.
pub fn isNullableMember(member: types.DictionaryMember, model: ?*const ir.IR) bool {
    if (member.required) return false;
    return isNullableIDLType(member.idlType, model, 0);
}

fn isNullableIDLType(t: types.IDLType, model: ?*const ir.IR, depth: usize) bool {
    if (t.nullable) return true;
    if (depth >= 8) return false;
    if (t.unionTypes) |union_members| {
        for (union_members) |union_member| {
            if (isNullableIDLType(union_member, model, depth + 1)) return true;
        }
        return false;
    }
    if (t.generic != null or t.sequence != null or t.record != null) return false;
    const m = model orelse return false;
    const typedef = m.typedefs.get(t.type) orelse return false;
    return isNullableIDLType(typedef.idlType, model, depth + 1);
}

/// A dictionary's `any` members, for the dictionary converter:
///
///     pub const any_members = .{ "detail" };
///
/// WebIDL 3.2.18: a member is present unless its value is undefined, so a
/// member whose value is null is present, with the value null. A member the
/// IDL types as `any` is a `?runtime.JSValue` whose Zig null means "not
/// present"; the converter gives a present null `.null` instead - only for
/// `any`, whose null is a JavaScript value to keep. (`object?` and nullable
/// unions keep reading a present null as Zig null, which their impls expect.)
/// Written inside the dictionary's struct; nothing when it has none.
pub fn writeAnyMembers(writer: anytype, members: []const types.DictionaryMember) !void {
    var has_any = false;
    for (members) |member| {
        if (isAnyMember(member)) has_any = true;
    }
    if (!has_any) return;
    try writer.writeAll("\n    /// `any` members: one present with the value null converts to `.null`,\n");
    try writer.writeAll("    /// not to \"not present\".\n");
    try writer.writeAll("    pub const any_members = .{");
    var first = true;
    for (members) |member| {
        if (!isAnyMember(member)) continue;
        try writer.print("{s}\"{s}\"", .{ if (first) " " else ", ", member.name });
        first = false;
    }
    try writer.writeAll(" };\n");
}

/// Whether a dictionary member's type is `any` (not required: a required
/// member is never absent).
fn isAnyMember(member: types.DictionaryMember) bool {
    const t = member.idlType;
    return !member.required and t.unionTypes == null and t.generic == null and t.sequence == null and t.record == null and std.mem.eql(u8, t.type, "any");
}

/// A dictionary's optional members that have an IDL default value, each with
/// its default, for converting the dictionary to an ECMAScript value:
///
///     pub const member_defaults = .{
///         .{ "bubbles", .{ .boolean = false } },
///         .{ "namespace", .null },
///     };
///
/// WebIDL 2.7: a default is "the value used by default when author code or
/// specification text does not provide a value for that member", so a member
/// with one always exists, and 3.2.18 writes every member that exists. Every
/// optional member is `?T = null` (or a webidl.Opt) and keeps no default, so
/// a member an impl leaves unset - or sets to null, for a nullable member
/// whose default is null - would be written as nothing. Each default is a
/// tag literal the converter reads at comptime: `.null`, `.{ .boolean = b }`,
/// `.{ .number = n }`, `.{ .string = "s" }` (an enumeration's value too),
/// `.positive_infinity`, `.negative_infinity`, `.nan`, `.empty_sequence`,
/// `.empty_dictionary`. Members in declaration order; the inherited
/// dictionary's are its own. Nothing when the dictionary has none.
pub fn writeMemberDefaults(w: anytype, members: []const types.DictionaryMember, model: ?*const ir.IR) !void {
    _ = model;
    var any = false;
    for (members) |member| {
        if (!member.required and member.default != null) any = true;
    }
    if (!any) return;
    try w.writeAll("\n    /// Optional members' IDL default values: a member the value leaves\n");
    try w.writeAll("    /// unset is written with its default when converted to script.\n");
    try w.writeAll("    pub const member_defaults = .{\n");
    for (members) |member| {
        if (member.required) continue;
        const default = member.default orelse continue;
        try w.print("        .{{ \"{s}\", ", .{member.name});
        switch (default) {
            .null => try w.writeAll(".null"),
            .boolean => |b| try w.print(".{{ .boolean = {} }}", .{b}),
            .integer => |i| try w.print(".{{ .number = {d} }}", .{i}),
            .float => |f| try w.print(".{{ .number = {d} }}", .{f}),
            .string => |token| {
                // The token's text, without its quotes (the lexeme keeps them).
                const s = if (token.len >= 2 and token[0] == '"' and token[token.len - 1] == '"') token[1 .. token.len - 1] else token;
                try w.writeAll(".{ .string = \"");
                for (s) |c| switch (c) {
                    '"' => try w.writeAll("\\\""),
                    '\\' => try w.writeAll("\\\\"),
                    '\n' => try w.writeAll("\\n"),
                    else => try w.writeByte(c),
                };
                try w.writeAll("\" }");
            },
            .infinity => |sign| try w.writeAll(if (sign == .positive) ".positive_infinity" else ".negative_infinity"),
            .nan => try w.writeAll(".nan"),
            .emptySequence => try w.writeAll(".empty_sequence"),
            .emptyDictionary => try w.writeAll(".empty_dictionary"),
        }
        try w.writeAll(" },\n");
    }
    try w.writeAll("    };\n");
}

/// WebIDL (3.7.6, "create an operation function"): an operation whose return
/// type is a promise runs its steps - the brand check, argument conversion and
/// the operation - with an exception handler, and an exception becomes a
/// promise rejected with it. The attribute getter does the same for an
/// attribute whose type is a promise (3.7.6, "attribute getter": "If
/// attribute's type is a promise type, then return ! Call(%Promise.reject%,
/// %Promise%, «E»)"): a read on a wrong receiver rejects. The binding needs to
/// know which operations and getters:
///
///     pub const promise_returning = .{ "get_closed", "call_json", "call_static_any" };
///
/// Keyed like `legacy_null_to_empty`, by the Zig function the binding installs.
pub fn writePromiseReturning(writer: anytype, attributes: []const types.Attribute, overload_ops: []const types.Operation) !void {
    const allocator = std.heap.page_allocator;
    var any = false;
    var any_attribute = false;
    for (attributes) |attr| {
        if (isPromiseType(attr.idlType)) any_attribute = true;
    }
    for (overload_ops) |op| {
        if (isPromiseType(op.idlType)) any = true;
    }
    if (!any and !any_attribute) return;

    try writer.writeAll("    /// WebIDL: operations whose return type is a promise - an exception in\n");
    try writer.writeAll("    /// their steps becomes a rejected promise.\n");
    // The getters of promise-typed attributes, likewise (3.7.6 "attribute
    // getter"): said only where there are some, so the other tables read
    // as they did.
    if (any_attribute) try writer.writeAll("    /// So does a promise-typed attribute's getter.\n");
    try writer.writeAll("    pub const promise_returning = .{\n");
    for (attributes) |attr| {
        if (!isPromiseType(attr.idlType)) continue;
        const sanitized = try sanitizeFunctionName(allocator, attr.name);
        defer if (!std.mem.eql(u8, sanitized, attr.name)) allocator.free(sanitized);
        try writer.print("        \"{s}{s}\",\n", .{ getterPrefix(attr), sanitized });
    }
    const overload_sets = try overload.groupOperationsByName(allocator, overload_ops);
    defer overload.freeOverloadSets(allocator, overload_sets);
    for (overload_sets) |set| {
        for (set.operations, 0..) |op, k| {
            if (!isPromiseType(op.idlType)) continue;
            const name = op.name orelse continue;
            const prefix = if (op.static) "call_static_" else "call_";
            if (k == 0) {
                try writer.print("        \"{s}{s}\",\n", .{ prefix, name });
            } else {
                try writer.print("        \"{s}{s}__{d}\",\n", .{ prefix, name, k });
            }
        }
    }
    try writer.writeAll("    };\n\n");
}

fn isPromiseType(idl_type: types.IDLType) bool {
    return std.mem.eql(u8, idl_type.type, "Promise");
}

/// [LegacyNullToEmptyString] on the member itself or on one of its union's
/// member types.
fn nullToEmpty(ext_attrs: []const types.ExtendedAttribute, idl_type: types.IDLType) bool {
    if (@import("extattr.zig").isLegacyNullToEmptyString(ext_attrs)) return true;
    const members = idl_type.unionTypes orelse return false;
    for (members) |m| {
        if (m.legacy_null_to_empty) return true;
    }
    return false;
}

fn legacyNullToEmptyMask(op: types.Operation) u32 {
    var mask: u32 = 0;
    for (op.arguments, 0..) |arg, i| {
        if (i >= 32) break;
        if (nullToEmpty(arg.extAttrs, arg.idlType)) mask |= @as(u32, 1) << @intCast(i);
    }
    return mask;
}

fn isResolvableOverloadSet(set: overload.OverloadSet) bool {
    if (!set.isOverloaded()) return false;
    for (set.operations) |op| {
        if (op.static or op.special != null or op.name == null) return false;
    }
    return true;
}

/// `.{ .kinds = &.{ ... }, .nullable = .., .optionality = .. }` for one argument.
pub fn writeOverloadArg(
    writer: anytype,
    arg: types.Argument,
    type_registry: ?*const @import("ir.zig").TypeRegistry,
) !void {
    try writer.writeAll(".{ .kinds = &.{");
    var first = true;
    const nullable = try writeOverloadKinds(writer, arg.idlType, type_registry, &first, 0);
    try writer.writeAll(" }");
    if (nullable) try writer.writeAll(", .nullable = true");
    if (arg.variadic) {
        try writer.writeAll(", .optionality = .variadic");
    } else if (arg.optional) {
        try writer.writeAll(", .optionality = .optional");
    }
    try writer.writeAll(" }");
}

const typed_array_names = [_][]const u8{
    "Int8Array",      "Int16Array",   "Int32Array",        "Uint8Array",
    "Uint16Array",    "Uint32Array",  "Uint8ClampedArray", "BigInt64Array",
    "BigUint64Array", "Float16Array", "Float32Array",      "Float64Array",
};

const numeric_type_names = [_][]const u8{
    "byte",  "octet",              "short",     "unsigned short",
    "long",  "unsigned long",      "long long", "unsigned long long",
    "float", "unrestricted float", "double",    "unrestricted double",
};

fn writeKind(writer: anytype, first: *bool, comptime fmt: []const u8, args: anytype) !void {
    if (!first.*) try writer.writeAll(",");
    first.* = false;
    try writer.writeAll(" ");
    try writer.print(fmt, args);
}

/// The step-12 categories of one IDL type: a union's flattened member types,
/// a typedef's target, an interface's identity. Returns whether the type is,
/// or includes, a nullable type.
fn writeOverloadKinds(
    writer: anytype,
    t: types.IDLType,
    type_registry: ?*const @import("ir.zig").TypeRegistry,
    first: *bool,
    depth: u8,
) !bool {
    var nullable = t.nullable;
    if (t.unionTypes) |members| {
        for (members) |member| {
            if (try writeOverloadKinds(writer, member, type_registry, first, depth + 1)) nullable = true;
        }
        return nullable;
    }

    const name = t.type;
    const eql = std.mem.eql;
    for (numeric_type_names) |n| {
        if (eql(u8, name, n)) {
            try writeKind(writer, first, ".numeric", .{});
            return nullable;
        }
    }
    for (typed_array_names) |n| {
        if (eql(u8, name, n)) {
            try writeKind(writer, first, ".{{ .typed_array = \"{s}\" }}", .{n});
            return nullable;
        }
    }
    if (eql(u8, name, "DOMString") or eql(u8, name, "USVString") or eql(u8, name, "ByteString") or eql(u8, name, "CSSOMString")) {
        try writeKind(writer, first, ".string", .{});
    } else if (eql(u8, name, "boolean")) {
        try writeKind(writer, first, ".boolean", .{});
    } else if (eql(u8, name, "bigint")) {
        try writeKind(writer, first, ".bigint", .{});
    } else if (eql(u8, name, "object")) {
        try writeKind(writer, first, ".object", .{});
    } else if (eql(u8, name, "any")) {
        try writeKind(writer, first, ".any", .{});
    } else if (eql(u8, name, "sequence") or eql(u8, name, "FrozenArray") or eql(u8, name, "ObservableArray")) {
        try writeKind(writer, first, ".sequence", .{});
    } else if (eql(u8, name, "record")) {
        try writeKind(writer, first, ".record", .{});
    } else if (eql(u8, name, "ArrayBuffer") or eql(u8, name, "SharedArrayBuffer")) {
        try writeKind(writer, first, ".array_buffer", .{});
    } else if (eql(u8, name, "DataView")) {
        try writeKind(writer, first, ".data_view", .{});
    } else if (eql(u8, name, "ArrayBufferView") or eql(u8, name, "BufferSource") or eql(u8, name, "AllowSharedBufferSource")) {
        if (!eql(u8, name, "ArrayBufferView")) try writeKind(writer, first, ".array_buffer", .{});
        for (typed_array_names) |n| try writeKind(writer, first, ".{{ .typed_array = \"{s}\" }}", .{n});
        try writeKind(writer, first, ".data_view", .{});
    } else if (type_registry) |reg| {
        const info = reg.resolve(name);
        const kind = if (info) |i| i.kind else null;
        if (kind == null) {
            try writeKind(writer, first, ".other", .{});
        } else switch (kind.?) {
            .interface => try writeKind(writer, first, "(if (@hasDecl(@import(\"interfaces\"), \"{s}\")) webidl.overload_resolution.Kind{{ .interface = runtime.typeId(@import(\"interfaces\").{s}.State) }} else .other)", .{ name, name }),
            .callback_interface => try writeKind(writer, first, ".callback_interface", .{}),
            .dictionary => try writeKind(writer, first, ".dictionary", .{}),
            .enum_type => try writeKind(writer, first, ".string", .{}),
            .callback => try writeKind(writer, first, ".callback_function", .{}),
            .typedef => {
                const underlying = info.?.underlying_type;
                if (underlying != null and depth < 8) {
                    if (try writeOverloadKinds(writer, underlying.?, type_registry, first, depth + 1)) nullable = true;
                } else {
                    try writeKind(writer, first, ".other", .{});
                }
            },
            else => try writeKind(writer, first, ".other", .{}),
        }
    } else {
        try writeKind(writer, first, ".other", .{});
    }
    return nullable;
}

/// Write an overloaded operation with tagged union dispatch
fn writeOverloadedOperation(
    writer: anytype,
    impl_name: []const u8,
    set: overload.OverloadSet,
    type_registry: ?*const @import("ir.zig").TypeRegistry,
) !void {
    const allocator = std.heap.page_allocator;
    const name = set.name;

    // Determine the common return type (should be same for all overloads)
    const return_type = if (type_registry) |reg|
        mapWebIDLTypeWithRegistry(set.operations[0].idlType, reg).type_name
    else
        mapWebIDLType(set.operations[0].idlType);

    // Check if return type is nullable (WebIDL T? type)
    const is_nullable_return = set.operations[0].idlType.nullable;

    // Generate Args union type
    try writer.print("    /// Arguments for {s} (WebIDL overloading)\n", .{name});
    const cap_name = try capitalize(allocator, name);
    defer allocator.free(cap_name);
    try writer.print("    pub const {s}Args = union(enum) {{\n", .{cap_name});

    // Generate variant for each overload
    for (set.operations) |op| {
        const variant_name = try overload.generateVariantName(allocator, op);
        defer allocator.free(variant_name);

        if (op.arguments.len == 0) {
            try writer.print("        /// {s}()\n", .{name});
            try writer.print("        {s}: void,\n", .{variant_name});
        } else if (op.arguments.len == 1) {
            // Build type with optional, variadic, nullable, and union handling
            var buffer: [512]u8 = undefined;
            var fbs: std.Io.Writer = .fixed(&buffer);
            const arg = op.arguments[0];

            // Optional: optional T -> webidl.Opt(T)
            if (arg.optional) {
                try fbs.writeAll("webidl.Opt(");
            }

            // Variadic: T... -> []const T
            if (arg.variadic) {
                try fbs.writeAll("[]const ");
            }

            // Check for union types FIRST
            if (arg.idlType.unionTypes) |union_types| {
                if (isNodeOrDOMStringUnion(union_types)) {
                    if (arg.idlType.nullable and !arg.variadic) {
                        try fbs.writeByte('?');
                    }
                    try fbs.writeAll("mixins.ParentNode.NodeOrString");
                    if (arg.optional) {
                        try fbs.writeByte(')');
                    }
                    try writer.print("        /// {s}({s})\n", .{ name, arg.name });
                    try writer.print("        {s}: {s},\n", .{ variant_name, fbs.buffered() });
                    continue;
                }
            }

            // Nullable: T? -> ?T (but not for variadic)
            if (arg.idlType.nullable and !arg.variadic) {
                try fbs.writeByte('?');
            }

            const base_type = if (type_registry) |reg|
                mapWebIDLTypeWithRegistry(arg.idlType, reg).type_name
            else
                mapWebIDLType(arg.idlType);
            try fbs.writeAll(base_type);

            // Close optional wrapper
            if (arg.optional) {
                try fbs.writeByte(')');
            }

            try writer.print("        /// {s}({s})\n", .{ name, arg.name });
            try writer.print("        {s}: {s},\n", .{ variant_name, fbs.buffered() });
        } else {
            try writer.print("        /// {s}(", .{name});
            for (op.arguments, 0..) |arg, i| {
                if (i > 0) try writer.writeAll(", ");
                try writer.print("{s}", .{arg.name});
            }
            try writer.writeAll(")\n");

            try writer.print("        {s}: struct {{\n", .{variant_name});
            // An overload's argument list (positive marker: the binding walks
            // its members as arguments, never takes it for a dictionary).
            try writer.writeAll("            pub const webidl_arguments = true;\n");
            for (op.arguments) |arg| {
                // Build type with optional, variadic, nullable, and union handling
                var buffer: [512]u8 = undefined;
                var fbs: std.Io.Writer = .fixed(&buffer);

                // Optional: optional T -> webidl.Opt(T)
                if (arg.optional) {
                    try fbs.writeAll("webidl.Opt(");
                }

                // Variadic: T... -> []const T
                if (arg.variadic) {
                    try fbs.writeAll("[]const ");
                }

                // Check for union types FIRST
                var is_union = false;
                if (arg.idlType.unionTypes) |union_types| {
                    if (isNodeOrDOMStringUnion(union_types)) {
                        if (arg.idlType.nullable and !arg.variadic) {
                            try fbs.writeByte('?');
                        }
                        try fbs.writeAll("mixins.ParentNode.NodeOrString");
                        if (arg.optional) {
                            try fbs.writeByte(')');
                        }
                        is_union = true;
                    }
                }

                if (!is_union) {
                    // Nullable: T? -> ?T (but not for variadic)
                    if (arg.idlType.nullable and !arg.variadic) {
                        try fbs.writeByte('?');
                    }

                    const base_type = if (type_registry) |reg|
                        mapWebIDLTypeWithRegistry(arg.idlType, reg).type_name
                    else
                        mapWebIDLType(arg.idlType);
                    try fbs.writeAll(base_type);

                    // Close optional wrapper
                    if (arg.optional) {
                        try fbs.writeByte(')');
                    }
                }

                // Escape Zig keywords using @"..." syntax
                if (isKeyword(arg.name)) {
                    try writer.print("            @\"{s}\": {s},\n", .{ arg.name, fbs.buffered() });
                } else {
                    try writer.print("            {s}: {s},\n", .{ arg.name, fbs.buffered() });
                }
            }
            try writer.writeAll("        },\n");
        }
    }

    try writer.writeAll("    };\n\n");

    // Generate dispatch function
    const cap_name2 = try capitalize(allocator, name);
    defer allocator.free(cap_name2);
    // For nullable return types, return ?T instead of T
    if (is_nullable_return) {
        try writer.print("    pub fn call_{s}(instance: *runtime.Instance, args: {s}Args) anyerror!?{s} {{\n", .{ name, cap_name2, return_type });
    } else {
        try writer.print("    pub fn call_{s}(instance: *runtime.Instance, args: {s}Args) anyerror!{s} {{\n", .{ name, cap_name2, return_type });
    }
    try writer.print("        switch (args) {{\n", .{});

    // Generate case for each variant
    for (set.operations) |op| {
        const variant_name = try overload.generateVariantName(allocator, op);
        defer allocator.free(variant_name);

        if (op.arguments.len == 0) {
            try writer.print("            .{s} => return try {s}.{s}(instance),\n", .{ variant_name, impl_name, variant_name });
        } else if (op.arguments.len == 1) {
            try writer.print("            .{s} => |arg| return try {s}.{s}(instance, arg),\n", .{ variant_name, impl_name, variant_name });
        } else {
            try writer.print("            .{s} => |a| return try {s}.{s}(instance", .{ variant_name, impl_name, variant_name });
            for (op.arguments) |arg| {
                // Use @"..." syntax for keywords
                if (isKeyword(arg.name)) {
                    try writer.print(", a.@\"{s}\"", .{arg.name});
                } else {
                    try writer.print(", a.{s}", .{arg.name});
                }
            }
            try writer.writeAll("),\n");
        }
    }

    try writer.writeAll("        }\n");
    try writer.writeAll("    }\n\n");
}

/// Capitalize first letter of a string
fn capitalize(allocator: std.mem.Allocator, s: []const u8) ![]const u8 {
    if (s.len == 0) return try allocator.dupe(u8, s);

    var result = try allocator.alloc(u8, s.len);
    result[0] = std.ascii.toUpper(s[0]);
    @memcpy(result[1..], s[1..]);
    return result;
}

/// The Zig type an attribute's generated getter returns (less its `?`).
pub fn getterReturnType(attr: types.Attribute, type_registry: ?*const @import("ir.zig").TypeRegistry) []const u8 {
    // Check if this is an interface type - if so, use *runtime.Instance
    // A callback interface attribute returns the object that was given
    // (NodeIterator.filter): a runtime.JSValue. Only a value the binding
    // CONVERTS - an argument, a member - is a runtime.BorrowedCallbackInterface.
    const attr_type_kind = if (type_registry) |reg| reg.lookup(attr.idlType.type) else null;
    const is_interface_type = attr_type_kind != null and attr_type_kind.? == .interface;
    const is_callback_interface_type = attr_type_kind != null and attr_type_kind.? == .callback_interface;
    const is_callback_function_value = isCallbackFunctionValueAttribute(attr, attr_type_kind);

    const return_type = if (is_callback_interface_type or is_callback_function_value)
        "runtime.JSValue"
    else if (is_interface_type)
        "*runtime.Instance"
    else if (type_registry) |reg|
        mapWebIDLTypeWithRegistry(attr.idlType, reg).type_name
    else
        mapWebIDLType(attr.idlType);

    // Convert bare anyopaque to JSValue (for unresolved types)
    if (std.mem.eql(u8, return_type, "anyopaque")) return "runtime.JSValue";
    return return_type;
}

/// Whether the generated getter of `attr` keeps its [SameObject] value - in
/// the State, an element's rare data, or (`SameObjectPlace.impl`) its impl:
/// a non-static [SameObject] attribute whose value is not an engine value
/// (an impl keeps a JSValue and returns a hold of it). The binding ties the
/// child's wrapper to its owner's for exactly these (`Meta.same_object_attributes`).
pub fn sameObjectCacheable(attr: types.Attribute, type_registry: ?*const @import("ir.zig").TypeRegistry) bool {
    return !attr.static and hasExtendedAttribute(attr.extAttrs, "SameObject") and
        !std.mem.eql(u8, getterReturnType(attr, type_registry), "runtime.JSValue");
}

/// `Meta.same_object_attributes`: the attributes whose child the binding
/// ties to its owner (engines/v8 interface.zig `stateCachesSameObject`,
/// binding_plumbing.recordSameObjectEdge - the per-realm edge and the edge
/// back to the owner that keeps `el.attributes` from outliving `el`). It was
/// read from the State's `cached_<name>` field until N1 moved an element's
/// caches out of the State (lane cg1); the [SameObject] attribute is the
/// source, wherever its cache lives.
pub fn writeSameObjectAttributes(writer: anytype, own_attributes: []const types.Attribute, type_registry: ?*const @import("ir.zig").TypeRegistry) !void {
    var any = false;
    for (own_attributes) |attr| {
        if (sameObjectCacheable(attr, type_registry)) {
            any = true;
            break;
        }
    }
    if (!any) return;
    try writer.writeAll("        \n");
    try writer.writeAll("        /// [SameObject] attributes whose child the owner keeps (in its State, its rare\n");
    try writer.writeAll("        /// data or its impl): the binding ties the child's wrapper to the owner's.\n");
    try writer.writeAll("        pub const same_object_attributes = .{\n");
    for (own_attributes) |attr| {
        if (!sameObjectCacheable(attr, type_registry)) continue;
        // The getter's name less `get_`, as the binding derives it.
        try writer.writeAll("            \"");
        try writeSanitizedName(writer, attr.name);
        try writer.writeAll("\",\n");
    }
    try writer.writeAll("        };\n");
}

/// Whether `attr`'s IDL type is a FrozenArray<T> (nullable or not), named
/// directly or through typedefs (`isFrozenArrayType`): its generated getter
/// returns a runtime.JSValue like an `any` attribute's, so the binding
/// learns the type from `Meta.frozen_array_attributes`.
pub fn isFrozenArrayAttribute(attr: types.Attribute, type_registry: ?*const @import("ir.zig").TypeRegistry) bool {
    return isFrozenArrayType(attr.idlType, type_registry, 0);
}

/// Whether `idl_type` is a FrozenArray<T>: itself, or a typedef the registry
/// resolves to one - through typedefs of typedefs, as `interfaceNamed`
/// resolves them (bounded: a cycle the IR would refuse cannot loop here).
fn isFrozenArrayType(idl_type: types.IDLType, type_registry: ?*const @import("ir.zig").TypeRegistry, depth: u8) bool {
    if (std.mem.eql(u8, idl_type.type, "FrozenArray")) return true;
    if (depth >= 8) return false;
    const reg = type_registry orelse return false;
    const info = reg.resolve(idl_type.type) orelse return false;
    if (info.kind != .typedef) return false;
    return isFrozenArrayType(info.underlying_type orelse return false, type_registry, depth + 1);
}

/// `Meta.frozen_array_attributes`: the instance attributes typed
/// FrozenArray<T>, by their getter's name less `get_`. The getter returns
/// the array as a runtime.JSValue, as an `any` attribute's value; the
/// binding (engines/v8 interface.zig `frozenArrayAttribute`,
/// binding_plumbing.finishGetter) reads this list at compile time so that
/// an isolated world gets a frozen array of its own for it (engine section
/// 4.2a; Blink's FrozenArray, a JS array per world) - a type it would
/// otherwise have to guess at run time.
pub fn writeFrozenArrayAttributes(writer: anytype, own_attributes: []const types.Attribute, type_registry: ?*const @import("ir.zig").TypeRegistry) !void {
    var any = false;
    for (own_attributes) |attr| {
        if (!attr.static and isFrozenArrayAttribute(attr, type_registry)) {
            any = true;
            break;
        }
    }
    if (!any) return;
    try writer.writeAll("        \n");
    try writer.writeAll("        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and\n");
    try writer.writeAll("        /// the binding gives each isolated world a frozen array of its own.\n");
    try writer.writeAll("        pub const frozen_array_attributes = .{\n");
    for (own_attributes) |attr| {
        if (attr.static or !isFrozenArrayAttribute(attr, type_registry)) continue;
        try writer.writeAll("            \"");
        try writeSanitizedName(writer, attr.name);
        try writer.writeAll("\",\n");
    }
    try writer.writeAll("        };\n");
}

/// The entries of codegen's same_object_children.zig that `definer` (an
/// interface or a mixin) declares, checked against its own attributes: an
/// entry a spec update leaves naming no [SameObject] platform-object
/// attribute of it fails the generation (same_object_children.check).
pub fn checkSameObjectChildren(definer: []const u8, own_attributes: []const types.Attribute, type_registry: ?*const @import("ir.zig").TypeRegistry) !void {
    const ReturnTypes = struct {
        registry: ?*const @import("ir.zig").TypeRegistry,

        pub fn returnType(self: @This(), attr: types.Attribute) []const u8 {
            return getterReturnType(attr, self.registry);
        }
    };
    try same_object_children.check(definer, own_attributes, &same_object_children.entries, ReturnTypes{ .registry = type_registry });
}

/// What a [SameObject] getter's child is to its owner when its keep fails
/// (dom.same_object_cache.Made), as the generated call's argument: made
/// per miss when codegen's same_object_children.zig declares it, or when a
/// reflected token list's impl has no getter of its own (dom.reflection
/// makes one per call); the impl's to keep otherwise - the safe default.
///
/// THE DEFAULT IS A PROMISE THE IMPL MUST KEEP: an impl whose getter keeps a
/// copy of the child must also free it - its owner's teardown frees an
/// unwrapped one, or it draws its own edge before naming the child and frees
/// what it made when that fails. An impl that makes the child per call and
/// keeps no copy is declared in same_object_children.zig; a copy only its
/// getter reads is a second cache to drop (same_object_children.zig, "THE
/// RULE FOR A NEW [SameObject] MEMBER"; lane keptchild1).
fn writeSameObjectHow(writer: anytype, entry: ?same_object_children.Entry, reflect_getter: bool, member_impl: []const u8, sanitized_name: []const u8) !void {
    if (entry != null) return writer.writeAll(".per_miss");
    if (reflect_getter) return writer.print("@as(@import(\"dom\").same_object_cache.Made, if (comptime @hasDecl({s}, \"get_{s}\")) .impl_keeps else .per_miss)", .{ member_impl, sanitized_name });
    try writer.writeAll(".impl_keeps");
}

/// `Meta.fresh_result_attributes`: this interface's attributes in codegen's
/// fresh-results list (fresh_results.zig) - each getter makes a new platform
/// object per read, which the binding frees itself when it cannot wrap it
/// (engines/v8 interface.zig `freshResultAttribute`,
/// binding_plumbing.releaseFailedFreshResult; lane leak2). IDL cannot mark
/// an attribute [NewObject], so the list is the declaration, and its
/// default is "not fresh": a child its owner keeps is as unwrapped on its
/// first read. An entry that is not one of `own_attributes`, or one
/// fresh_results.refusal refuses, fails the generation.
pub fn writeFreshResultAttributes(
    writer: anytype,
    interface_name: []const u8,
    own_attributes: []const types.Attribute,
    type_registry: ?*const @import("ir.zig").TypeRegistry,
    list: []const fresh_results.Entry,
) !void {
    const ReturnTypes = struct {
        registry: ?*const @import("ir.zig").TypeRegistry,

        pub fn returnType(self: @This(), attr: types.Attribute) []const u8 {
            return getterReturnType(attr, self.registry);
        }
    };
    try fresh_results.check(interface_name, own_attributes, list, ReturnTypes{ .registry = type_registry });
    var any = false;
    for (list) |entry| {
        if (std.mem.eql(u8, entry.interface, interface_name)) any = true;
    }
    if (!any) return;
    try writer.writeAll("        \n");
    try writer.writeAll("        /// Attributes whose getter makes a new platform object per read\n");
    try writer.writeAll("        /// (codegen fresh_results.zig): one the binding cannot wrap is freed.\n");
    try writer.writeAll("        pub const fresh_result_attributes = .{\n");
    for (list) |entry| {
        if (!std.mem.eql(u8, entry.interface, interface_name)) continue;
        try writer.writeAll("            \"");
        try writeSanitizedName(writer, entry.attribute);
        try writer.writeAll("\",\n");
    }
    try writer.writeAll("        };\n");
}

/// WebIDL 3.3.13 [NewObject]: "a reference to a newly created object must
/// always be returned" by the operation. The binding learns which
/// operations from this table, keyed like `promise_returning` by the Zig
/// function it installs:
///
///     pub const new_object_operations = .{ "call_multiply", "call_static_fromMatrix" };
///
/// A platform object such an operation returns whose wrap fails is the
/// binding's to free (engines/v8 interface.zig `returnsNewObject`,
/// binding_plumbing.releaseFailedFreshResult; lane leak2). A promise-typed
/// [NewObject] operation returns a promise, not a platform object: not
/// listed.
pub fn writeNewObjectOperations(writer: anytype, overload_ops: []const types.Operation) !void {
    const allocator = std.heap.page_allocator;
    var any = false;
    for (overload_ops) |op| {
        if (hasExtendedAttribute(op.extAttrs, "NewObject") and !isPromiseType(op.idlType) and op.name != null) any = true;
    }
    if (!any) return;
    try writer.writeAll("    /// WebIDL [NewObject] operations: a new platform object per call, which\n");
    try writer.writeAll("    /// the binding frees itself when it cannot wrap it.\n");
    try writer.writeAll("    pub const new_object_operations = .{\n");
    const overload_sets = try overload.groupOperationsByName(allocator, overload_ops);
    defer overload.freeOverloadSets(allocator, overload_sets);
    for (overload_sets) |set| {
        for (set.operations, 0..) |op, k| {
            if (!hasExtendedAttribute(op.extAttrs, "NewObject") or isPromiseType(op.idlType)) continue;
            const name = op.name orelse continue;
            const prefix = if (op.static) "call_static_" else "call_";
            if (k == 0) {
                try writer.print("        \"{s}{s}\",\n", .{ prefix, name });
            } else {
                try writer.print("        \"{s}{s}__{d}\",\n", .{ prefix, name, k });
            }
        }
    }
    try writer.writeAll("    };\n\n");
}

/// How `writeDelegateFunctions` writes one file's delegates.
pub const DelegateOptions = struct {
    /// Cache a [SameObject] attribute's value in the file's own `State`. False
    /// for a mixin's module: a mixin has no instances and so no State - each
    /// includer caches in its own, around the inherited getter.
    same_object_cache: bool = true,
    /// The file's instances are elements - the reflected target of HTML 2.6.1
    /// - so a [Reflect*] attribute the impl does not implement is reflected
    /// by `src/dom/reflection.zig` (see `reflect.zig`). False for
    /// anything else, ElementInternals included: its reflected target is its
    /// element's internal content attribute map, not the element's attributes.
    reflect_on_element: bool = false,
    /// The IR the file is generated from, to see through typedefs
    /// (`restricted_floats`: DOMHighResTimeStamp is a restricted double).
    /// Null only in tests that need no typedef.
    model: ?*const ir.IR = null,
    /// Whose file it is: an element's family-wide [SameObject] caches are
    /// read and written in its rare data (`sameObjectPlace`).
    owner: SameObjectOwner = .{},
    /// The interface has a constructor (its `call_constructor` delegate is
    /// written by writeConstructor or writeOverloadedConstructor), so its
    /// `implemented` table answers `call_constructor` too.
    constructor: bool = false,
};

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): a member is
/// exposed if and only if its impl function exists. A generated module -
/// an interface, a mixin's module - says so for each member function it
/// binds, in its `implemented` table:
///
///     pub const implemented = .{
///         .get_label = @hasDecl(GadgetImpl, "get_label"),
///         .get_onping = true,
///         .get_depth = mixins.Pocket.implemented.get_depth,
///         .call_twist = webidl.exposure.overloadSet("Gadget", "twist", .{ @hasDecl(GadgetImpl, "call_twist"), @hasDecl(GadgetImpl, "call_twist__1") }),
///     };
///
/// Its Meta tables keep only the implemented rows (webidl.exposure), its
/// vtable names an absent function as null, and each delegate the impl
/// backs refuses to compile without it (writeImplementedGate).
const ImplementedTable = struct {
    impl_name: []const u8,
    /// Which of the impl's functions are whole-body NotImplemented stubs
    /// (stubs.zig): not implemented. Null when the model was built without
    /// the impls.
    stubs: ?*stubs_mod.Index = null,
    entries: std.ArrayList(Entry) = .empty,

    const Entry = struct { function: []const u8, expression: []const u8, comment: ?[]const u8 = null };

    /// Where a member function's steps are.
    pub const Steps = union(enum) {
        /// The impl's function of the same name - absent until it is
        /// implemented.
        impl,
        /// This file writes them itself (HTML's reflection or event handler
        /// steps, a [PutForwards], [Replaceable] or [LegacyLenientSetter]
        /// setter, the [Default] toJSON steps): always there.
        written,
        /// The included mixin's module, which answers for them.
        mixin: []const u8,
    };

    fn deinit(self: *ImplementedTable) void {
        const allocator = std.heap.page_allocator;
        for (self.entries.items) |entry| {
            allocator.free(entry.function);
            allocator.free(entry.expression);
            if (entry.comment) |comment| allocator.free(comment);
        }
        self.entries.deinit(allocator);
    }

    fn append(self: *ImplementedTable, function: []u8, expression: []u8) !void {
        try self.entries.append(std.heap.page_allocator, .{ .function = function, .expression = expression });
    }

    /// Whether the impl's function `<prefix><name>` is a whole-body
    /// NotImplemented stub (GH #216, stubs.zig).
    fn isStub(self: *const ImplementedTable, prefix: []const u8, name: []const u8) !bool {
        const index = self.stubs orelse return false;
        var buf: [512]u8 = undefined;
        const function = try std.fmt.bufPrint(&buf, "{s}{s}", .{ prefix, name });
        return index.isStub(self.impl_name, function);
    }

    /// The function `<prefix><name>`, not implemented: the impl's function
    /// is a whole-body NotImplemented stub - or, when `hidden_by` names the
    /// other half of a writable attribute, that half is (a writable
    /// attribute is exposed only whole: [ruling expose1-6]).
    fn addStub(self: *ImplementedTable, prefix: []const u8, name: []const u8, hidden_by: ?[]const u8) !void {
        const allocator = std.heap.page_allocator;
        const function = try std.fmt.allocPrint(allocator, "{s}{s}", .{ prefix, name });
        const comment = if (hidden_by) |other|
            try std.fmt.allocPrint(allocator, "hidden: {s}.{s}{s} is a NotImplemented stub", .{ self.impl_name, other, name })
        else
            try std.fmt.allocPrint(allocator, "{s}.{s} is a NotImplemented stub", .{ self.impl_name, function });
        try self.entries.append(allocator, .{ .function = function, .expression = try allocator.dupe(u8, "false"), .comment = comment });
    }

    /// The function `<prefix><name>`, whose steps are `steps`.
    fn add(self: *ImplementedTable, prefix: []const u8, name: []const u8, steps: Steps) !void {
        const allocator = std.heap.page_allocator;
        const function = try std.fmt.allocPrint(allocator, "{s}{s}", .{ prefix, name });
        const expression = switch (steps) {
            .impl => try std.fmt.allocPrint(allocator, "@hasDecl({s}, \"{s}\")", .{ self.impl_name, function }),
            .written => try allocator.dupe(u8, "true"),
            .mixin => |mixin| try std.fmt.allocPrint(allocator, "mixins.{s}.implemented.{s}", .{ mixin, function }),
        };
        try self.append(function, expression);
    }

    /// The function `<prefix><name>`, whose steps this file writes and which
    /// exists exactly when the function `<like_prefix><name>` does (a
    /// [PutForwards], [Replaceable] or [LegacyLenientSetter] setter is there
    /// with its getter): its answer is the getter's.
    fn addLike(self: *ImplementedTable, prefix: []const u8, name: []const u8, like_prefix: []const u8, like: Steps) !void {
        const allocator = std.heap.page_allocator;
        const function = try std.fmt.allocPrint(allocator, "{s}{s}", .{ prefix, name });
        const like_function = try std.fmt.allocPrint(allocator, "{s}{s}", .{ like_prefix, name });
        defer allocator.free(like_function);
        const expression = switch (like) {
            .impl => try std.fmt.allocPrint(allocator, "@hasDecl({s}, \"{s}\")", .{ self.impl_name, like_function }),
            .written => try allocator.dupe(u8, "true"),
            .mixin => |mixin| try std.fmt.allocPrint(allocator, "mixins.{s}.implemented.{s}", .{ mixin, like_function }),
        };
        try self.append(function, expression);
    }

    /// The function `<prefix><name>` an included mixin's module answers for.
    fn addMixin(self: *ImplementedTable, prefix: []const u8, name: []const u8, mixin: []const u8) !void {
        return self.add(prefix, name, .{ .mixin = mixin });
    }

    /// An own operation, bound as `call_<name>` (`call_static_<name>`). An
    /// overload set the binding resolves (`isResolvableOverloadSet`) is
    /// exposed by its first overload; webidl.exposure.overloadSet refuses a
    /// set whose later overload exists without its first. A [Default] toJSON
    /// is the binding's own steps.
    fn addOperation(self: *ImplementedTable, op: types.Operation, all: ?overload.OverloadSet) !void {
        const allocator = std.heap.page_allocator;
        const name = op.name orelse return;
        const prefix = if (op.static) "call_static_" else "call_";
        if (std.mem.eql(u8, name, "toJSON") and types.hasDefaultExtAttr(op)) return self.add(prefix, name, .written);
        const single = if (all) |set| !isResolvableOverloadSet(set) else true;
        if (single) {
            if (try self.isStub(prefix, name)) return self.addStub(prefix, name, null);
            return self.add(prefix, name, .impl);
        }
        const set = all.?;
        var expression: std.Io.Writer.Allocating = .init(allocator);
        defer expression.deinit();
        const interface = self.interfaceName();
        try expression.writer.print("webidl.exposure.overloadSet(\"{s}\", \"{s}\", .{{ ", .{ interface, name });
        for (0..set.operations.len) |k| {
            var buf: [256]u8 = undefined;
            const overload_name = if (k == 0) name else try std.fmt.bufPrint(&buf, "{s}__{d}", .{ name, k });
            if (k != 0) try expression.writer.writeAll(", ");
            // A stub overload is absent (stubs.zig).
            if (try self.isStub("call_", overload_name)) {
                try expression.writer.writeAll("false");
            } else {
                try expression.writer.print("@hasDecl({s}, \"call_{s}\")", .{ self.impl_name, overload_name });
            }
        }
        try expression.writer.writeAll(" })");
        const function = try std.fmt.allocPrint(allocator, "{s}{s}", .{ prefix, name });
        try self.append(function, try expression.toOwnedSlice());
    }

    /// The interface or mixin `impl_name` implements: `GadgetImpl` -> `Gadget`.
    fn interfaceName(self: *const ImplementedTable) []const u8 {
        return interfaceOfImpl(self.impl_name);
    }

    /// Write the table: `pub const implemented = .{ ... };`.
    fn write(self: *const ImplementedTable, writer: anytype) !void {
        try writer.writeAll("    /// GH #216 (src/webidl/AGENTS.md, \"Names are the binding map\"): whether\n");
        try writer.writeAll("    /// each member function has steps - the impl's function, or steps this file\n");
        try writer.writeAll("    /// writes itself. A member is exposed if and only if it does: the Meta\n");
        try writer.writeAll("    /// tables keep only these rows (webidl.exposure).\n");
        if (self.entries.items.len == 0) {
            try writer.writeAll("    pub const implemented = .{};\n\n");
            return;
        }
        try writer.writeAll("    pub const implemented = .{\n");
        for (self.entries.items) |entry| {
            if (entry.comment) |comment| {
                try writer.print("        .{s} = {s}, // {s}\n", .{ entry.function, entry.expression, comment });
            } else {
                try writer.print("        .{s} = {s},\n", .{ entry.function, entry.expression });
            }
        }
        try writer.writeAll("    };\n\n");
    }
};

/// The interface (or mixin, or namespace) whose impl is `impl_name`:
/// `GadgetImpl` -> `Gadget`, `Toolbox_impl` -> `Toolbox`.
fn interfaceOfImpl(impl_name: []const u8) []const u8 {
    if (std.mem.endsWith(u8, impl_name, "_impl")) return impl_name[0 .. impl_name.len - "_impl".len];
    if (std.mem.endsWith(u8, impl_name, "Impl")) return impl_name[0 .. impl_name.len - "Impl".len];
    return impl_name;
}

/// The first line of a delegate whose steps are its impl's function
/// `<prefix><name>` (GH #216): with no such function the member is not
/// exposed, and the delegate refuses to compile, so no Zig caller can reach
/// a member script cannot. `member` is the IDL member's name.
pub fn writeImplementedGate(writer: anytype, impl_name: []const u8, prefix: []const u8, name: []const u8, member: []const u8) !void {
    try writer.print("        if (comptime !implemented.{s}{s}) @compileError(\"{s} declares no {s}{s}: {s}.{s} is not implemented\");\n", .{ prefix, name, impl_name, prefix, name, interfaceOfImpl(impl_name), member });
}

/// The first line of an accessor whose steps are HTML's own (reflection, an
/// event handler) while its impl declares the function as a whole-body
/// NotImplemented stub (GH #216): the stub is not implemented, so it is not
/// called - and a stub deleted without a regeneration fails the build here.
pub fn writeStubGate(writer: anytype, impl_name: []const u8, prefix: []const u8, name: []const u8) !void {
    try writer.print("        if (comptime !@hasDecl({s}, \"{s}{s}\")) @compileError(\"{s}.{s}{s} was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)\");\n", .{ impl_name, prefix, name, impl_name, prefix, name });
}

/// Whether `alias`'s function `function` is a whole-body NotImplemented stub
/// in the model's impls (GH #216, stubs.zig).
fn modelStub(model: ?*const ir.IR, alias: []const u8, function: []const u8) !bool {
    const m = model orelse return false;
    const index = m.stubs orelse return false;
    return index.isStub(alias, function);
}

/// The overload set of `name` (static or not) among every overload.
fn findOverloadSet(sets: []const overload.OverloadSet, name: []const u8, static: bool) ?overload.OverloadSet {
    for (sets) |set| {
        if (set.operations.len == 0 or set.operations[0].static != static) continue;
        if (std.mem.eql(u8, set.name, name)) return set;
    }
    return null;
}

/// Whether a delegate file has a setter for `attr`: the conditions
/// `writeDelegateFunctions` writes one under - [PutForwards], [Replaceable],
/// [LegacyLenientSetter], or a writable attribute.
fn mixinModuleHasSetter(attr: types.Attribute) bool {
    const extattr_mod = @import("extattr.zig");
    return extattr_mod.getPutForwards(attr.extAttrs) != null or
        extattr_mod.isReplaceable(attr.extAttrs) or
        extattr_mod.isLegacyLenientSetter(attr.extAttrs) or
        !attr.readonly;
}

/// `mixin`, when the member came from an included mixin (every mixin is
/// inherited unconditionally).
fn inheritedFrom(_: DelegateOptions, mixin: ?[]const u8) ?[]const u8 {
    return mixin;
}

pub fn writeDelegateFunctions(
    writer: anytype,
    impl_name: []const u8,
    type_registry: ?*const @import("ir.zig").TypeRegistry,
    own_attributes: []const types.Attribute,
    own_operations: []const types.Operation,
    /// Every overload of every own operation - `own_operations` has only the
    /// first of each name. See `writeOverloadDelegates`.
    overload_ops: []const types.Operation,
    options: DelegateOptions,
) !void {
    const allocator = std.heap.page_allocator;

    // `reflection` is declared once, before the first accessor that uses it.
    var reflection_declared = false;
    // So is `event_handlers` (src/dom/event_handlers.zig).
    var event_handlers_declared = false;

    // Every function written below that runs a [CEReactions] bracket, for
    // the `ce_reactions` table at the end.
    var ce_functions: CEReactionsFunctions = .{};
    defer ce_functions.deinit();

    // GH #216: whether each member function written below has steps, for
    // the `implemented` table at the end (writeImplementedTable).
    var implemented: ImplementedTable = .{ .impl_name = impl_name, .stubs = if (options.model) |m| m.stubs else null };
    defer implemented.deinit();

    // Write attribute getters - ONLY for own attributes (not inherited)
    for (own_attributes) |attr| {
        const return_type = getterReturnType(attr, type_registry);

        // Check if this attribute is nullable (WebIDL T? type)
        const is_nullable = attr.idlType.nullable;

        const has_same_object = hasExtendedAttribute(attr.extAttrs, "SameObject");

        // Sanitize attribute name for function names (convert hyphens to underscores)
        const sanitized_name = try sanitizeFunctionName(allocator, attr.name);
        const name_was_sanitized = !std.mem.eql(u8, sanitized_name, attr.name);
        defer if (name_was_sanitized) allocator.free(sanitized_name);

        // An inherited mixin member is the includer's by inheritance (WebIDL
        // `includes`): it takes the mixin module's function, the one place the
        // member reaches the mixin's impl. Only a [SameObject] one is written
        // out below, to cache in this interface's own State around the
        // inherited getter.
        const inherited = inheritedFrom(options, attr.mixin);

        // HTML 2.6: a [Reflect*] attribute reflects its content attribute
        // unless the impl implements it. An inherited member reflects in its
        // mixin's own module, which this one calls.
        const reflection: ?reflect.Reflection = if (options.reflect_on_element and inherited == null)
            try reflect.of(allocator, attr)
        else
            null;
        defer if (reflection) |r| r.deinit(allocator);
        if (reflection != null and !reflection_declared) {
            try writer.writeAll("    const reflection = @import(\"dom\").reflection;\n\n");
            reflection_declared = true;
        }

        // HTML 8.1.8.1: an event handler IDL attribute's getter and setter
        // are HTML's unless the impl implements them. An inherited one is the
        // mixin module's, which supplies them in turn.
        const event_handler = inherited == null and isEventHandlerAttribute(attr);
        if (event_handler and !event_handlers_declared) {
            try writer.writeAll("    const event_handlers = @import(\"dom\").event_handlers;\n\n");
            event_handlers_declared = true;
        }

        // Write extended attributes as comment
        try writeExtendedAttributesComment(writer, attr.extAttrs);

        const get_prefix = getterPrefix(attr);
        const set_prefix = setterPrefix(attr);

        // A [SameObject] value that is an engine value (runtime.JSValue) is
        // not cached here: the binding releases what a getter returns, and
        // generated code cannot take a hold of its own (it never calls the
        // engine). Such an impl keeps its value and returns a hold of it
        // (engine.retainValue(...).take()) - the same object every read.
        const cacheable = has_same_object and !attr.static and options.same_object_cache and
            !std.mem.eql(u8, return_type, "runtime.JSValue");
        // Where the cache lives (sameObjectPlace): an element's family-wide
        // caches in its rare data; none where the impl keeps the object.
        const place: SameObjectPlace = if (cacheable) sameObjectPlace(options.owner, attr) else .state;
        const caches = cacheable and place != .impl;
        const rare_field: ?[]const u8 = if (caches) switch (place) {
            .element_rare, .node_rare => |field| field,
            .state, .impl => null,
        } else null;
        // The accessors' prefix: the element's hook, or the node's own holder.
        const rare_prefix: []const u8 = if (place == .node_rare) "node" else "element";
        // A rare-block slot holds one non-null object: the cached value of a
        // readonly attribute (a [PutForwards] setter forwards through the getter).
        if (rare_field != null and (is_nullable or !std.mem.eql(u8, return_type, "*runtime.Instance") or !attr.readonly)) {
            std.debug.print("codegen: {s}.{s} cannot be cached in a node's rare data (nullable, not an interface, or writable)\n", .{ options.owner.interface_name, attr.name });
            return error.ElementRareCacheShape;
        }
        if (inherited) |mixin| if (!caches) {
            try writer.print("    pub const {s}{s} = mixins.{s}.{s}{s};\n", .{ get_prefix, sanitized_name, mixin, get_prefix, sanitized_name });
            try implemented.addMixin(get_prefix, sanitized_name, mixin);
            if (mixinModuleHasSetter(attr)) {
                try writer.print("    pub const {s}{s} = mixins.{s}.{s}{s};\n", .{ set_prefix, sanitized_name, mixin, set_prefix, sanitized_name });
                try implemented.addMixin(set_prefix, sanitized_name, mixin);
                // The mixin module's setter runs the bracket.
                if (setterRunsCEReactions(attr)) try ce_functions.add("{s}{s}", .{ set_prefix, sanitized_name });
            }
            try writer.writeAll("\n");
            continue;
        };
        const member_impl = if (inherited) |mixin| try std.fmt.allocPrint(allocator, "mixins.{s}", .{mixin}) else impl_name;
        defer if (inherited != null) allocator.free(member_impl);
        // The Zig type the getter returns and the setter takes.
        const value_type = if (is_nullable)
            try std.fmt.allocPrint(allocator, "?{s}", .{return_type})
        else
            try allocator.dupe(u8, return_type);
        defer allocator.free(value_type);
        const reflect_getter = if (reflection) |r| r.reflectsGetter() else false;

        // GH #216: the getter has steps when this file writes them (HTML's
        // reflection or event handler steps), when an included mixin's module
        // has them, or when the impl declares the function. Only the last
        // can be absent here, so only it is gated.
        const getter_steps: ImplementedTable.Steps = if (reflect_getter or event_handler)
            .written
        else if (inherited) |mixin|
            .{ .mixin = mixin }
        else
            .impl;
        // GH #216: an impl function that is a whole-body NotImplemented stub
        // is not implemented (stubs.zig); a writable attribute with a stub
        // half is hidden whole ([ruling expose1-6]). A setter's steps come
        // from the impl unless this file writes them ([PutForwards],
        // [Replaceable], [LegacyLenientSetter], reflection, an event handler)
        // or the mixin's module does.
        const writes_setter = @import("extattr.zig").getPutForwards(attr.extAttrs) != null or
            @import("extattr.zig").isReplaceable(attr.extAttrs) or
            @import("extattr.zig").isLegacyLenientSetter(attr.extAttrs);
        const getter_stub = getter_steps == .impl and try implemented.isStub(get_prefix, sanitized_name);
        const setter_stub = !attr.readonly and !writes_setter and reflection == null and !event_handler and
            inherited == null and try implemented.isStub(set_prefix, sanitized_name);
        // HTML's own steps, with the impl's function a stub beside them: the
        // stub is not called.
        const getter_steps_over_stub = getter_steps == .written and inherited == null and try implemented.isStub(get_prefix, sanitized_name);
        if (getter_stub) {
            try implemented.addStub(get_prefix, sanitized_name, null);
        } else if (setter_stub) {
            try implemented.addStub(get_prefix, sanitized_name, set_prefix);
        } else {
            try implemented.add(get_prefix, sanitized_name, getter_steps);
        }

        // For nullable types, return ?T instead of T (allows returning null instead of error)
        if (is_nullable) {
            try writer.print("    pub fn {s}{s}(instance: *runtime.Instance) anyerror!?{s} {{\n", .{ get_prefix, sanitized_name, return_type });
        } else {
            try writer.print("    pub fn {s}{s}(instance: *runtime.Instance) anyerror!{s} {{\n", .{ get_prefix, sanitized_name, return_type });
        }
        if (getter_steps == .impl) try writeImplementedGate(writer, impl_name, get_prefix, sanitized_name, attr.name);
        if (getter_steps_over_stub) try writeStubGate(writer, impl_name, get_prefix, sanitized_name);

        // Use caching for [SameObject] attributes (all attributes here are own)
        // NOTE: Static attributes cannot use instance caching - they don't have instance state
        if (rare_field) |field| {
            // [SameObject] in the element's rare data (dom.same_object_cache):
            // its bit is given before the object is made, so that keeping it
            // after cannot fail, and the object is kept and traced from its
            // owner, whoever reads it first - as a State cache is.
            try writer.print("        // [SameObject] - Return the instance the {s}'s rare data keeps\n", .{rare_prefix});
            try writer.print("        if (@import(\"dom\").same_object_cache.{s}Get(instance, .{s})) |cached| {{\n", .{ rare_prefix, field });
            try writer.writeAll("            return cached;\n");
            try writer.writeAll("        }\n");
            try writer.print("        try @import(\"dom\").same_object_cache.{s}Reserve(instance, .{s});\n", .{ rare_prefix, field });
            if (reflect_getter and getter_steps_over_stub) {
                try writer.print("        const value = try reflection.get({s}, instance, ", .{value_type});
                try reflect.writeSpec(writer, reflection.?);
                try writer.writeAll(");\n");
            } else if (reflect_getter) {
                try writer.print("        const value = if (comptime @hasDecl({s}, \"get_{s}\")) try {s}.get_{s}(instance) else try reflection.get({s}, instance, ", .{ member_impl, sanitized_name, member_impl, sanitized_name, value_type });
                try reflect.writeSpec(writer, reflection.?);
                try writer.writeAll(");\n");
            } else {
                try writer.print("        const value = try {s}.get_{s}(instance);\n", .{ member_impl, sanitized_name });
            }
            // Kept - the edge first - and only then named in the rare data; a
            // failed keep gives the child back by what it is to its owner
            // (dom.same_object_cache.Made; codegen same_object_children.zig).
            try writer.print("        try @import(\"dom\").same_object_cache.{s}Made(instance, .{s}, value, \"{s}\", ", .{ rare_prefix, field, sanitized_name });
            try writeSameObjectHow(writer, same_object_children.lookup(attr.mixin orelse options.owner.interface_name, attr.name), reflect_getter and !getter_steps_over_stub, member_impl, sanitized_name);
            try writer.writeAll(");\n");
            try writer.writeAll("        return value;\n");
        } else if (caches) {
            // [SameObject] - Cache the result and return same instance every time
            const child_entry = same_object_children.lookup(attr.mixin orelse options.owner.interface_name, attr.name);
            const collection = if (child_entry) |entry| entry.collection else false;
            if (collection and is_nullable) {
                std.debug.print("codegen: {s}.{s}: a live collection's [SameObject] cache is never nullable\n", .{ options.owner.interface_name, attr.name });
                return error.SameObjectChild;
            }
            try writer.writeAll("        const state = instance.getState(State);\n");
            try writer.print("        // [SameObject] - Return cached instance\n", .{});
            try writer.print("        if (state.own.cached_{s}) |cached| {{\n", .{sanitized_name});
            if (collection) {
                // A live collection's cache is weak: a collection freed before
                // its owner is made again, never read freed.
                try writer.print("            if (@import(\"dom\").same_object_cache.liveChild(cached, state.own.cached_{s}_generation)) return cached;\n", .{sanitized_name});
            } else {
                try writer.writeAll("            return cached;\n");
            }
            try writer.writeAll("        }\n");
            if (reflect_getter and getter_steps_over_stub) {
                try writer.print("        const value = try reflection.get({s}, instance, ", .{value_type});
                try reflect.writeSpec(writer, reflection.?);
                try writer.writeAll(");\n");
            } else if (reflect_getter) {
                try writer.print("        const value = if (comptime @hasDecl({s}, \"get_{s}\")) try {s}.get_{s}(instance) else try reflection.get({s}, instance, ", .{ member_impl, sanitized_name, member_impl, sanitized_name, value_type });
                try reflect.writeSpec(writer, reflection.?);
                try writer.writeAll(");\n");
            } else {
                try writer.print("        const value = try {s}.get_{s}(instance);\n", .{ member_impl, sanitized_name });
            }
            // The child its owner keeps, whoever read it first - a native read
            // leaves what a script read does - kept FIRST and named in the
            // cache only once kept; a failed keep gives it back by what it is
            // to its owner (dom.same_object_cache.made, Made; codegen
            // same_object_children.zig).
            if (std.mem.eql(u8, return_type, "*runtime.Instance")) {
                const keep = if (collection) "madeCollection" else "made";
                if (is_nullable) {
                    try writer.print("        if (value) |child| try @import(\"dom\").same_object_cache.{s}(instance, child, \"{s}\", ", .{ keep, sanitized_name });
                } else {
                    try writer.print("        try @import(\"dom\").same_object_cache.{s}(instance, value, \"{s}\", ", .{ keep, sanitized_name });
                }
                try writeSameObjectHow(writer, child_entry, reflect_getter and !getter_steps_over_stub, member_impl, sanitized_name);
                try writer.writeAll(");\n");
            }
            try writer.print("        state.own.cached_{s} = value;\n", .{sanitized_name});
            if (collection) try writer.print("        state.own.cached_{s}_generation = runtime.SlabAllocator.generationOf(value);\n", .{sanitized_name});
            try writer.writeAll("        return value;\n");
        } else if (reflect_getter) {
            if (!getter_steps_over_stub) try writer.print("        if (comptime @hasDecl({s}, \"{s}{s}\")) return try {s}.{s}{s}(instance);\n", .{ member_impl, get_prefix, sanitized_name, member_impl, get_prefix, sanitized_name });
            try writer.print("        return try reflection.get({s}, instance, ", .{value_type});
            try reflect.writeSpec(writer, reflection.?);
            try writer.writeAll(");\n");
        } else if (event_handler) {
            if (!getter_steps_over_stub) try writer.print("        if (comptime @hasDecl({s}, \"{s}{s}\")) return try {s}.{s}{s}(instance);\n", .{ member_impl, get_prefix, sanitized_name, member_impl, get_prefix, sanitized_name });
            try writer.print("        return event_handlers.value({s}, instance, \"{s}\");\n", .{ value_type, attr.name });
        } else {
            // Static attributes or non-[SameObject] - delegate directly to impl
            try writer.print("        return try {s}.{s}{s}(instance);\n", .{ member_impl, get_prefix, sanitized_name });
        }

        try writer.writeAll("    }\n\n");

        // Check for [PutForwards], [Replaceable], and [LegacyLenientSetter] extended attributes
        // Per WebIDL §4.3.10: [PutForwards=X] creates a setter that forwards to property X
        // on the current value of the attribute, even if the attribute is readonly
        // Per WebIDL §4.3.10: [Replaceable] creates a setter that uses [[DefineOwnProperty]]
        // to create an own property on the object, shadowing the inherited getter
        // Per WebIDL §4.3.10: [LegacyLenientSetter] readonly attributes have setters that
        // silently do nothing (no-op) - the setter steps are to return.
        const extattr_mod = @import("extattr.zig");
        const put_forwards = extattr_mod.getPutForwards(attr.extAttrs);
        const is_replaceable = extattr_mod.isReplaceable(attr.extAttrs);
        const is_legacy_lenient_setter = extattr_mod.isLegacyLenientSetter(attr.extAttrs);

        // GH #216: a [PutForwards], [Replaceable] or [LegacyLenientSetter]
        // setter's steps are this file's own, and exist with the getter's.
        if (put_forwards != null or is_replaceable or is_legacy_lenient_setter) {
            if (getter_stub) {
                try implemented.addStub(set_prefix, sanitized_name, get_prefix);
            } else {
                try implemented.addLike(set_prefix, sanitized_name, get_prefix, getter_steps);
            }
        }

        // Write setter: [PutForwards] > [Replaceable] > regular non-readonly
        if (put_forwards) |forwarded_property| {
            // [PutForwards] setter - forwards assignment to property on the attribute's value
            const has_ce_reactions = setterRunsCEReactions(attr);

            try writeExtendedAttributesComment(writer, attr.extAttrs);

            // The setter takes a string value (per WebIDL spec, the forwarded property is typically a DOMString)
            try writer.print("    pub fn set_{s}(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {{\n", .{sanitized_name});

            if (has_ce_reactions) {
                try writeCEReactionsBracket(writer, attr.static);
                try ce_functions.add("set_{s}", .{sanitized_name});
            }

            try writer.writeAll("        // [PutForwards] - Get target object and set the forwarded property\n");
            try writer.print("        // Per WebIDL spec: setting '{s}' forwards to '{s}' on the attribute's value\n", .{ attr.name, forwarded_property });
            // Only handle nullable unwrap if the attribute type is nullable
            if (is_nullable) {
                try writer.print("        const target_opt = try get_{s}(instance);\n", .{sanitized_name});
                try writer.writeAll("        // Per WebIDL spec: if the target is null, throw TypeError\n");
                try writer.writeAll("        const target = target_opt orelse return error.TypeError;\n");
            } else {
                try writer.print("        const target = try get_{s}(instance);\n", .{sanitized_name});
            }
            try writer.writeAll("        \n");
            try writer.writeAll("        // Use JavaScript [[Set]] semantics to set the forwarded property\n");
            try writer.writeAll("        // This respects prototype chain and user-defined setters\n");
            // Check if getter returns JSValue (which wraps V8 objects directly) vs Instance
            // If JSValue, use setPropertyOnJSValue which handles V8 handles
            // If Instance, use setPropertyOnInstance which wraps the instance first
            if (std.mem.eql(u8, return_type, "runtime.JSValue")) {
                try writer.print("        try runtime.setPropertyOnJSValue(instance, target, \"{s}\", value);\n", .{forwarded_property});
            } else {
                try writer.print("        try runtime.setPropertyOnInstance(target, \"{s}\", value);\n", .{forwarded_property});
            }
            try writer.writeAll("    }\n\n");
        } else if (is_replaceable) {
            // [Replaceable] setter - creates an own property on the object
            // Per WebIDL §4.3.10: The setter steps are to perform ? [[DefineOwnProperty]]
            // on this with the attribute's identifier as the property name and
            // PropertyDescriptor{[[Value]]: V, [[Writable]]: true, [[Enumerable]]: true, [[Configurable]]: true}.
            try writeExtendedAttributesComment(writer, attr.extAttrs);

            // [Replaceable] setter takes runtime.JSValue to accept any JavaScript value
            try writer.print("    pub fn set_{s}(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {{\n", .{sanitized_name});
            try writer.writeAll("        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]\n");
            try writer.writeAll("        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,\n");
            try writer.writeAll("        //                                     [[Enumerable]]: true, [[Configurable]]: true}\n");
            try writer.print("        try runtime.defineOwnProperty(instance, \"{s}\", value);\n", .{attr.name});
            try writer.writeAll("    }\n\n");
        } else if (is_legacy_lenient_setter) {
            // [LegacyLenientSetter] setter - silently does nothing (no-op)
            // Per WebIDL §4.3.10: If the attribute is declared with the [LegacyLenientSetter]
            // extended attribute, then the setter steps are to return.
            // This is used for readonly attributes that should not throw when assigned to.
            try writeExtendedAttributesComment(writer, attr.extAttrs);

            // [LegacyLenientSetter] setter takes runtime.JSValue to accept any value
            // but ignores it completely
            try writer.print("    pub fn set_{s}(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {{\n", .{sanitized_name});
            try writer.writeAll("        // [LegacyLenientSetter] - Silently do nothing (no-op setter)\n");
            try writer.writeAll("        // Per WebIDL §4.3.10: The setter steps are to return.\n");
            try writer.writeAll("        _ = instance;\n");
            try writer.writeAll("        _ = value;\n");
            try writer.writeAll("    }\n\n");
        } else if (!attr.readonly) {
            // Regular setter for non-readonly attributes (no [PutForwards])
            const has_ce_reactions = setterRunsCEReactions(attr);

            // Extended attributes apply to setter too
            try writeExtendedAttributesComment(writer, attr.extAttrs);

            // A Trusted Types sink's setter takes the named union of its
            // attribute's type (argument_unions.zig): the getter returns the
            // string arm's type, the setter must see which arm it got.
            const trusted_union = try argument_unions.trustedTypeSetterUnion(allocator, attr.idlType);
            defer if (trusted_union) |n| allocator.free(n);
            const setter_type = if (trusted_union) |n| try std.fmt.allocPrint(allocator, "typedefs.{s}", .{n}) else try allocator.dupe(u8, return_type);
            defer allocator.free(setter_type);

            // For nullable types, the setter parameter must also be nullable
            // Per WebIDL spec: undefined/null JS values convert to null for nullable types
            if (is_nullable) {
                try writer.print("    pub fn {s}{s}(instance: *runtime.Instance, value: ?{s}) anyerror!void {{\n", .{ set_prefix, sanitized_name, setter_type });
            } else {
                try writer.print("    pub fn {s}{s}(instance: *runtime.Instance, value: {s}) anyerror!void {{\n", .{ set_prefix, sanitized_name, setter_type });
            }

            // GH #216: as the getter's (above), for the setter.
            const setter_steps: ImplementedTable.Steps = if (reflection != null or event_handler)
                .written
            else if (inherited) |mixin|
                .{ .mixin = mixin }
            else
                .impl;
            if (setter_stub) {
                try implemented.addStub(set_prefix, sanitized_name, null);
            } else if (getter_stub) {
                try implemented.addStub(set_prefix, sanitized_name, get_prefix);
            } else {
                try implemented.add(set_prefix, sanitized_name, setter_steps);
            }
            if (setter_steps == .impl) try writeImplementedGate(writer, impl_name, set_prefix, sanitized_name, attr.name);
            // HTML's own steps, with the impl's setter a stub beside them.
            const setter_steps_over_stub = setter_steps == .written and inherited == null and try implemented.isStub(set_prefix, sanitized_name);
            if (setter_steps_over_stub) try writeStubGate(writer, impl_name, set_prefix, sanitized_name);

            if (has_ce_reactions) {
                try writeCEReactionsBracket(writer, attr.static);
                try ce_functions.add("{s}{s}", .{ set_prefix, sanitized_name });
            }

            // (A rare-block cache is never of a writable attribute: see `rare_field`.)
            if (caches and rare_field == null) {
                // If [SameObject], invalidate cache on set (all attributes here are own)
                try writer.writeAll("        const state = instance.getState(State);\n");
                try writer.print("        state.own.cached_{s} = null; // Invalidate [SameObject] cache\n", .{sanitized_name});
            }

            if (reflection) |r| {
                // Every primary reflection extended attribute, [ReflectSetter]
                // included, reflects on setting.
                if (!setter_steps_over_stub) try writer.print("        if (comptime @hasDecl({s}, \"{s}{s}\")) return try {s}.{s}{s}(instance, value);\n", .{ member_impl, set_prefix, sanitized_name, member_impl, set_prefix, sanitized_name });
                try writer.print("        try reflection.set({s}, instance, ", .{value_type});
                try reflect.writeSpec(writer, r);
                try writer.writeAll(", value);\n");
            } else if (event_handler) {
                if (!setter_steps_over_stub) try writer.print("        if (comptime @hasDecl({s}, \"{s}{s}\")) return try {s}.{s}{s}(instance, value);\n", .{ member_impl, set_prefix, sanitized_name, member_impl, set_prefix, sanitized_name });
                try writer.print("        try event_handlers.setValue({s}, instance, \"{s}\", value);\n", .{ value_type, attr.name });
            } else {
                try writer.print("        try {s}.{s}{s}(instance, value);\n", .{ member_impl, set_prefix, sanitized_name });
            }
            try writer.writeAll("    }\n\n");
        }
    }

    // Group operations by name to detect overloads - ONLY for own operations (not inherited)
    const overload_sets = try overload.groupOperationsByName(allocator, own_operations);
    defer overload.freeOverloadSets(allocator, overload_sets);

    // An anonymous getter, setter or deleter is no regular operation and so
    // never overloaded (WebIDL 2.5.8 overloads regular and static operations
    // by identifier): each has a delegate of its own, named after its keyword
    // and numbered within it (special_operations.anonymousFunctions) -
    // HTMLFormElement's indexed getter `call_getter`, its named getter
    // `call_getter__1`. Each is gated: it answers error.NotImplemented until
    // the impl declares it, and Meta.special_operations says whether it has.
    const anonymous = try special_operations.anonymousFunctions(allocator, own_operations);
    defer special_operations.freeAnonymous(allocator, anonymous);
    for (anonymous) |a| {
        const suffix = a.function["call_".len + @tagName(a.op.special.?).len ..];
        try writeOperationDelegate(writer, impl_name, a.op, type_registry, suffix, true, &ce_functions);
    }

    // Every overload of each operation, for its `implemented` answer: an
    // overload set is exposed by its first overload (webidl.exposure.overloadSet).
    const all_overload_sets = try overload.groupOperationsByName(allocator, overload_ops);
    defer overload.freeOverloadSets(allocator, all_overload_sets);

    // Write operation delegates (with overload support) - ONLY for own operations
    for (overload_sets) |set| {
        // The anonymous getters, setters and deleters are written above.
        if (special_operations.isAnonymous(set.operations[0])) continue;
        // An inherited mixin operation is the includer's by inheritance.
        if (inheritedFrom(options, set.operations[0].mixin)) |mixin| {
            try implemented.addMixin("call_", set.name, mixin);
            try writer.print("    pub const call_{s} = mixins.{s}.call_{s};\n\n", .{ set.name, mixin, set.name });
            // The mixin module's delegate runs the bracket.
            if (operationRunsCEReactions(set.operations[0])) try ce_functions.add("call_{s}", .{set.name});
            continue;
        }
        try implemented.addOperation(set.operations[0], findOverloadSet(all_overload_sets, set.name, set.operations[0].static));
        if (set.isOverloaded()) {
            // Multiple overloads - generate tagged union and dispatch function
            try writeOverloadedOperation(writer, impl_name, set, type_registry);
        } else {
            // Single operation - generate normal function
            const op = set.operations[0];
            // Static methods use call_static_<name>, instance methods use call_<name>
            // No collision detection needed - convention handles it
            try writeSingleOperation(writer, impl_name, op, type_registry, &ce_functions);
        }
    }

    // The other overloads of each overloaded operation, and the table the
    // binding resolves among them with.
    try writeOverloadDelegates(writer, impl_name, type_registry, overload_ops, options, &ce_functions);

    // Which string arguments and attribute values null converts to "" for.
    try writeLegacyNullToEmpty(writer, own_attributes, overload_ops);
    try writeLegacyCallbackAttributes(writer, own_attributes, options.model);
    // Which float arguments and attribute values NaN and the infinities throw
    // for.
    try writeRestrictedFloats(writer, own_attributes, overload_ops, options.model);
    // Which string arguments and attribute values are ByteStrings: a code
    // unit above 0xFF throws for them.
    try writeByteStringArguments(writer, own_attributes, overload_ops, options.model);
    try writeByteStringReturns(writer, own_attributes, overload_ops, options.model);
    // Which arguments are `object`: a value that is not an Object throws.
    try writeObjectArguments(writer, overload_ops, options.model);
    // Which slice parameters are one sequence argument, not a variadic.
    try writeSequenceArguments(writer, overload_ops, type_registry orelse if (options.model) |m| &m.type_registry else null);
    // Which arguments and attribute values convert to an interface type, and
    // the interface each must implement.
    try writeInterfaceArguments(writer, own_attributes, own_operations, overload_ops, type_registry orelse if (options.model) |m| &m.type_registry else null);
    // Which integer arguments and attribute values take [EnforceRange]'s or
    // [Clamp]'s conversion.
    try writeIntegerConversions(writer, own_attributes, overload_ops);
    try writePromiseReturning(writer, own_attributes, overload_ops);
    // Which operations are [NewObject]: the binding frees a result it
    // cannot wrap.
    try writeNewObjectOperations(writer, overload_ops);
    // Which functions run a [CEReactions] bracket: the binding dispatches
    // them in a catch scope.
    try writeCEReactionsTable(writer, &ce_functions);

    // Write serialize delegate for stringifier interfaces
    // Per WebIDL spec, bare stringifier declarations generate a toString() method
    // that returns the result of the stringification behavior
    for (own_operations) |op| {
        if (op.special) |special| {
            if (special == .stringifier and op.name == null) {
                try writer.writeAll("    /// Stringifier delegate - toString() implementation\n");
                try writer.writeAll("    /// Per WebIDL spec: https://webidl.spec.whatwg.org/#es-stringifier\n");
                try writer.print("    pub fn serialize(instance: *runtime.Instance) anyerror!runtime.USVString {{\n", .{});
                try implemented.add("", "serialize", .impl);
                try writeImplementedGate(writer, impl_name, "", "serialize", "toString");
                try writer.print("        return try {s}.serialize(instance);\n", .{impl_name});
                try writer.writeAll("    }\n\n");
                break;
            }
        }
    }

    // The constructor's delegate is written beside the lifecycle
    // (writeConstructor); its answer goes in the same table.
    if (options.constructor) {
        if (try implemented.isStub("call_", "constructor")) {
            try implemented.addStub("call_", "constructor", null);
        } else {
            try implemented.add("call_", "constructor", .impl);
        }
    }
    try implemented.write(writer);
}

/// Write the getEntriesForIterable function for pair iterable interfaces
///
/// This function is used by V8Interface to get entries for iteration.
/// It delegates to the Impl's getEntriesInternal function.
///
/// Example output:
/// ```zig
/// /// Get entries for pair iterable support (used by V8 for iteration)
/// pub fn getEntriesForIterable(instance: *runtime.Instance) ?[]const @import("fetch").internal.header_list.Header {
///     return HeadersImpl.getEntriesInternal(instance);
/// }
/// ```
pub fn writeIterableSupport(
    writer: anytype,
    impl_name: []const u8,
    iterable: types.Iterable,
) !void {
    // Only generate for pair iterables (have both key and value types)
    if (iterable.valueType == null) {
        // Value-only iterable - different pattern needed
        return;
    }

    // For pair iterables, generate getEntriesForIterable that delegates to Impl.getEntriesInternal
    try writer.writeAll("    /// Get entries for pair iterable support (used by V8 for iteration)\n");
    try writer.writeAll("    /// Returns slice of entries with .name and .value fields\n");
    try writer.print("    pub fn getEntriesForIterable(instance: *runtime.Instance) ?[]const {s}.IterableEntry {{\n", .{impl_name});
    try writer.print("        return {s}.getEntriesInternal(instance);\n", .{impl_name});
    try writer.writeAll("    }\n\n");
    // An impl whose value pairs are made when asked (CSS Typed OM's
    // StylePropertyMapReadOnly reifies each declaration) takes them once,
    // when an iterator or forEach starts, as Blink's PairSyncIterable
    // iteration source and WebKit's StylePropertyMapReadOnly::Iterator do.
    // (No member names in the doc comment: an iterable declaration's
    // generated file never mentions its iteration methods -
    // tests/codegen/iterable_members_test.zig.)
    try writer.writeAll("    /// The impl's snapshot of the value pairs to iterate over, taken once\n");
    try writer.writeAll("    /// when iteration starts (`iterableSnapshot`), or null when the\n");
    try writer.writeAll("    /// impl's live list (`getEntriesInternal`) is read at each step.\n");
    try writer.print("    pub const iterable_snapshot = if (@hasDecl({s}, \"iterableSnapshot\")) {s}.iterableSnapshot else null;\n\n", .{ impl_name, impl_name });
}

/// Write getSupportedPropertyNames delegate for named property support
///
/// This function is used by V8Interface to enumerate named properties for
/// legacy platform objects (e.g., NamedNodeMap, HTMLCollection, DOMStringMap).
/// It delegates to the Impl's getSupportedPropertyNames function.
///
/// Example output:
/// ```zig
/// /// Get supported property names for named property enumeration (Reflect.ownKeys, etc.)
/// pub fn getSupportedPropertyNames(instance: *runtime.Instance, allocator: std.mem.Allocator) ![]runtime.DOMString {
///     return NamedNodeMapImpl.getSupportedPropertyNames(instance, allocator);
/// }
/// ```
pub fn writeNamedPropertySupport(
    writer: anytype,
    impl_name: []const u8,
) !void {
    try writer.writeAll("    /// Get supported property names for named property enumeration (Reflect.ownKeys, etc.)\n");
    try writer.writeAll("    /// Per WebIDL spec §3.9.3, returns names in list order for proper enumeration\n");
    try writer.writeAll("    pub fn getSupportedPropertyNames(instance: *runtime.Instance, allocator: std.mem.Allocator) ![]runtime.DOMString {\n");
    try writer.print("        return {s}.getSupportedPropertyNames(instance, allocator);\n", .{impl_name});
    try writer.writeAll("    }\n\n");
    try writer.writeAll("    /// Whether `name` is one of the supported property names (WebIDL 3.9.7\n");
    try writer.writeAll("    /// step 1, asked for one name), answered without building the list. Gated:\n");
    try writer.writeAll("    /// error.NotImplemented until the impl declares it, and\n");
    try writer.writeAll("    /// Meta.special_operations.supported_property_name says whether it does -\n");
    try writer.writeAll("    /// without it the binding searches getSupportedPropertyNames' list.\n");
    try writer.writeAll("    pub fn isSupportedPropertyName(instance: *runtime.Instance, name: runtime.DOMString) anyerror!bool {\n");
    try writer.print("        if (comptime @hasDecl({s}, \"isSupportedPropertyName\")) {{\n", .{impl_name});
    try writer.print("            return try {s}.isSupportedPropertyName(instance, name);\n", .{impl_name});
    try writer.writeAll("        } else {\n");
    try writer.writeAll("            return error.NotImplemented;\n");
    try writer.writeAll("        }\n");
    try writer.writeAll("    }\n\n");
}

/// Write CSS property named handlers for CSSStyleDeclaration and CSSStyleProperties
///
/// Per CSS OM spec §6.6.1, CSSStyleDeclaration supports named property access for
/// CSS properties (e.g., style.color, style.backgroundColor). This is NOT defined
/// in WebIDL but is browser-specific behavior that we need to support.
///
/// Generates:
/// - call_namedItem: Gets CSS property value by name (camelCase or kebab-case)
/// - call_setNamedItem: Sets CSS property value by name
/// - getSupportedPropertyNames: Returns list of set property names
pub fn writeCSSPropertyNamedHandlers(
    writer: anytype,
    impl_name: []const u8,
) !void {
    // call_namedItem - Named property getter for CSS properties
    try writer.writeAll("    /// Named property getter for CSS property access\n");
    try writer.writeAll("    /// Maps style.color, style.backgroundColor to getPropertyValue()\n");
    try writer.writeAll("    /// Per CSS OM spec §6.6.1\n");
    try writer.writeAll("    pub fn call_namedItem(instance: *runtime.Instance, name: runtime.DOMString) anyerror!?runtime.DOMString {\n");
    try writer.print("        return {s}.call_namedItem(instance, name);\n", .{impl_name});
    try writer.writeAll("    }\n\n");

    // call_setNamedItem - Named property setter for CSS properties
    try writer.writeAll("    /// Named property setter for CSS property access\n");
    try writer.writeAll("    /// Maps style.color = \"red\" to setProperty()\n");
    try writer.writeAll("    /// Per CSS OM spec §6.6.1\n");
    try writer.writeAll("    pub fn call_setNamedItem(instance: *runtime.Instance, name: runtime.DOMString, value: runtime.DOMString) anyerror!void {\n");
    try writer.print("        return {s}.call_setNamedItem(instance, name, value);\n", .{impl_name});
    try writer.writeAll("    }\n\n");

    // getSupportedPropertyNames - For enumeration
    try writer.writeAll("    /// Get supported property names for CSS property enumeration\n");
    try writer.writeAll("    /// Returns CSS property names that have been set on this declaration\n");
    try writer.writeAll("    pub fn getSupportedPropertyNames(instance: *runtime.Instance, allocator: std.mem.Allocator) ![]runtime.DOMString {\n");
    try writer.print("        return {s}.getSupportedPropertyNames(instance, allocator);\n", .{impl_name});
    try writer.writeAll("    }\n\n");
}

/// Check if an interface should have CSS property named handlers
/// These interfaces need special handling for CSS property access (style.color, etc.)
pub fn isCSSDeclarationInterface(name: []const u8) bool {
    return std.mem.eql(u8, name, "CSSStyleDeclaration") or
        std.mem.eql(u8, name, "CSSPageDescriptors") or
        std.mem.eql(u8, name, "CSSMarginDescriptors");
}

/// CSSOM 6.6.2: CSSStyleProperties' camel-cased, webkit-cased and dashed
/// attributes are attributes, not named properties: the binding defines one
/// accessor per name on the prototype (Firefox's CSS2Properties, WebKit's
/// generated CSSStyleProperties attributes) from the impl's
/// `css_property_attributes`, and runs each through these delegates by the
/// attribute's index.
pub fn isCSSPropertyAttributesInterface(name: []const u8) bool {
    return std.mem.eql(u8, name, "CSSStyleProperties");
}

/// The CSS property attributes' table and delegates (isCSSPropertyAttributesInterface).
pub fn writeCSSPropertyAttributes(writer: anytype, impl_name: []const u8) !void {
    try writer.writeAll("    /// CSSOM 6.6.2: the CSS property attributes (camel-cased, webkit-cased,\n");
    try writer.writeAll("    /// dashed), in the order the binding defines them on the prototype.\n");
    try writer.print("    pub const css_property_attributes = {s}.css_property_attributes;\n\n", .{impl_name});
    try writer.writeAll("    /// The getter of the CSS property attribute at `index`.\n");
    try writer.writeAll("    pub fn getCssPropertyAttribute(instance: *runtime.Instance, index: usize) anyerror!runtime.DOMString {\n");
    try writer.print("        return {s}.getCssPropertyAttribute(instance, index);\n", .{impl_name});
    try writer.writeAll("    }\n\n");
    try writer.writeAll("    /// The setter of the CSS property attribute at `index` ([CEReactions],\n");
    try writer.writeAll("    /// [LegacyNullToEmptyString]: the binding converted the value).\n");
    try writer.writeAll("    pub fn setCssPropertyAttribute(instance: *runtime.Instance, index: usize, value: runtime.DOMString) anyerror!void {\n");
    try writer.print("        return {s}.setCssPropertyAttribute(instance, index, value);\n", .{impl_name});
    try writer.writeAll("    }\n\n");
}

/// Escape Zig reserved keywords by appending underscore
fn escapeKeyword(name: []const u8) []const u8 {
    // List of Zig reserved keywords that might appear as WebIDL parameter names
    const keywords = [_][]const u8{
        "type", // Most common (addEventListener)
        "error", // Common in error handling
        "defer",
        "return",
        "var",
        "const",
        "fn",
        "struct",
        "enum",
        "union",
        "opaque",
        "try",
        "catch",
        "async",
        "await",
        "suspend",
        "resume",
        "export",
        "extern",
        "pub",
        "inline",
        "comptime",
        "callconv",
        "test",
        "and",
        "or",
        "switch",
        "if",
        "else",
        "while",
        "for",
        "break",
        "continue",
        "unreachable",
        "anytype",
        "anyframe",
        "anyerror",
        "anyopaque", // Not a keyword but avoid conflicts
    };

    for (keywords) |keyword| {
        if (std.mem.eql(u8, name, keyword)) {
            // For Zig keywords, we append underscore
            // This is a common pattern: type -> type_
            return name; // Will be appended with _ at call site
        }
    }

    return name;
}

/// Check if a name is a Zig reserved keyword
fn isKeyword(name: []const u8) bool {
    const keywords = [_][]const u8{
        "type",     "error",       "defer",   "return",   "var",      "const",     "fn",       "struct",
        "enum",     "union",       "opaque",  "try",      "catch",    "async",     "await",    "suspend",
        "resume",   "export",      "extern",  "pub",      "inline",   "comptime",  "callconv", "test",
        "and",      "or",          "switch",  "if",       "else",     "while",     "for",      "break",
        "continue", "unreachable", "anytype", "anyframe", "anyerror", "anyopaque", "align",
    };

    for (keywords) |keyword| {
        if (std.mem.eql(u8, name, keyword)) {
            return true;
        }
    }

    return false;
}

/// Check if an identifier needs escaping in Zig
/// Returns true for keywords or identifiers with hyphens
fn needsEscaping(name: []const u8) bool {
    if (isKeyword(name)) return true;

    // Check for hyphen (invalid in Zig identifiers)
    if (std.mem.indexOfScalar(u8, name, '-')) |_| {
        return true;
    }

    return false;
}

/// Write an identifier, escaping it with @"..." if needed
/// Used for struct fields, which can be escaped
fn writeEscapedIdentifier(writer: anytype, name: []const u8) !void {
    if (needsEscaping(name)) {
        try writer.print("@\"{s}\"", .{name});
    } else {
        try writer.print("{s}", .{name});
    }
}

/// Sanitize a name for use in a function name (cannot use @"..." for functions)
/// Converts hyphens to underscores
fn sanitizeFunctionName(allocator: std.mem.Allocator, name: []const u8) ![]const u8 {
    // Check if name contains hyphens
    if (std.mem.indexOfScalar(u8, name, '-')) |_| {
        // Replace hyphens with underscores
        var result = try allocator.alloc(u8, name.len);
        for (name, 0..) |c, i| {
            result[i] = if (c == '-') '_' else c;
        }
        return result;
    }
    // No hyphens, return as-is (no allocation needed)
    return name;
}

/// Check if a name conflicts with interface-reserved function names (init, deinit)
/// These are functions generated in every interface file
fn isInterfaceReservedName(name: []const u8) bool {
    const reserved = [_][]const u8{
        "init", // Instance allocation function
        "deinit", // Instance deallocation function
    };

    for (reserved) |r| {
        if (std.mem.eql(u8, name, r)) {
            return true;
        }
    }

    return false;
}

/// Check if parameter name shadows a type name from its IDL type
/// Example: parameter "RestrictionTarget" with type "RestrictionTarget?" shadows the type
fn parameterShadowsType(param_name: []const u8, idl_type: types.IDLType) bool {
    // Strip trailing '?' from type name if present (nullable types)
    var type_name = idl_type.type;
    if (type_name.len > 0 and type_name[type_name.len - 1] == '?') {
        type_name = type_name[0 .. type_name.len - 1];
    }

    // Check if parameter name matches the base type name
    if (std.mem.eql(u8, param_name, type_name)) {
        return true;
    }

    // Check union types
    if (idl_type.unionTypes) |union_types| {
        for (union_types) |union_type| {
            if (parameterShadowsType(param_name, union_type)) {
                return true;
            }
        }
    }

    return false;
}

/// Write escaped parameter name for interface constructors
/// Renames reserved names to avoid shadowing: init → init_data
/// Renames type-shadowing names: RestrictionTarget → restrictiontarget_param
fn writeEscapedInterfaceParamName(writer: anytype, name: []const u8, idl_type: types.IDLType) !void {
    if (isInterfaceReservedName(name)) {
        try writer.print("{s}_data", .{name});
    } else if (parameterShadowsType(name, idl_type)) {
        // Convert to snake_case and append _param suffix
        // For now, simple approach: lowercase first char + _param
        var buf: [256]u8 = undefined;
        const lower_name = std.ascii.lowerString(&buf, name);
        try writer.print("{s}_param", .{lower_name});
    } else if (isKeyword(name)) {
        try writer.print("@\"{s}\"", .{name});
    } else {
        try writer.print("{s}", .{name});
    }
}

/// Result of type mapping with import information
pub const TypeMapping = struct {
    /// The Zig type name to use in generated code
    type_name: []const u8,
    /// Whether this type needs to be imported
    needs_import: bool,
    /// Which module to import from (if needs_import is true)
    import_module: ?[]const u8 = null,
};

/// Map WebIDL type to Zig type with TypeRegistry support
///
/// This is the new type mapper that uses TypeRegistry to resolve custom types.
/// Falls back to mapWebIDLType for primitives and unknown types.
fn mapWebIDLTypeWithRegistry(idl_type: types.IDLType, type_registry: *const @import("ir.zig").TypeRegistry) TypeMapping {
    // Handle union types first (before registry lookup, since unions have special .type values)
    if (idl_type.unionTypes) |union_types| {
        // Check for (Node or DOMString) pattern used by DOM mutation methods
        if (isNodeOrDOMStringUnion(union_types)) {
            return .{
                .type_name = "mixins.ParentNode.NodeOrString",
                .needs_import = false, // Already using mixins prefix
            };
        }
        // Check for (TrustedType or DOMString/USVString) pattern
        // TrustedTypes are not yet implemented, so treat as plain string
        if (isTrustedTypeOrStringUnion(union_types)) {
            return .{
                .type_name = trustedUnionStringType(union_types, "runtime.USVString", "DOMString"),
                .needs_import = false,
            };
        }
        // Other union types fall back to runtime.JSValue for type safety
        return .{
            .type_name = "runtime.JSValue",
            .needs_import = false,
        };
    }

    // Check if it's a registered custom type first
    if (type_registry.lookup(idl_type.type)) |kind| {
        const import_module = switch (kind) {
            .interface => "interfaces",
            .callback_interface => "interfaces", // Callback interfaces are still in interfaces/
            .typedef => "typedefs",
            .dictionary => "dictionaries",
            .enum_type => "enums",
            .callback => "callbacks",
            .namespace => "namespaces",
            .mixin => "mixins",
            .primitive => null, // Primitives don't need imports
        };

        // For primitives that are in the registry, use the mapped Zig type
        if (kind == .primitive) {
            return .{
                .type_name = mapWebIDLType(idl_type),
                .needs_import = false,
            };
        }

        // Custom types use their WebIDL name and need imports
        return .{
            .type_name = idl_type.type,
            .needs_import = true,
            .import_module = import_module,
        };
    }

    // Not in registry - use legacy mapper
    const legacy_type = mapWebIDLType(idl_type);
    return .{
        .type_name = legacy_type,
        .needs_import = false,
    };
}

/// Map WebIDL type to Zig type (legacy version)
/// Map WebIDL types to Zig types
///
/// Maps WebIDL type names to their Zig equivalents:
/// - void/undefined -> void (no return value)
/// - boolean -> bool
/// - numeric types -> i8, u8, i16, u16, i32, u32, i64, u64, f32, f64
/// - string types -> runtime.DOMString, runtime.ByteString, runtime.USVString
/// - unknown types -> runtime.JSValue
fn mapWebIDLType(idl_type: types.IDLType) []const u8 {
    // Handle union types first
    if (idl_type.unionTypes) |union_types| {
        // Check for (TrustedType or DOMString/USVString) pattern
        // TrustedTypes are not yet implemented, so treat as plain string
        if (isTrustedTypeOrStringUnion(union_types)) {
            return trustedUnionStringType(union_types, "runtime.USVString", "DOMString");
        }
        // Other union types fall back to runtime.JSValue for type safety
        return "runtime.JSValue";
    }

    // WebIDL "undefined" is the modern replacement for "void"
    // Both represent operations that return no meaningful value
    // In Zig, both map to the `void` type
    const base_type = if (std.mem.eql(u8, idl_type.type, "void"))
        "void"
    else if (std.mem.eql(u8, idl_type.type, "undefined"))
        "void" // WebIDL undefined (return type) -> Zig void
    else if (std.mem.eql(u8, idl_type.type, "boolean"))
        "bool"
    else if (std.mem.eql(u8, idl_type.type, "byte"))
        "i8"
    else if (std.mem.eql(u8, idl_type.type, "octet"))
        "u8"
    else if (std.mem.eql(u8, idl_type.type, "short"))
        "i16"
    else if (std.mem.eql(u8, idl_type.type, "unsigned short"))
        "u16"
    else if (std.mem.eql(u8, idl_type.type, "long"))
        "i32"
    else if (std.mem.eql(u8, idl_type.type, "unsigned long"))
        "u32"
    else if (std.mem.eql(u8, idl_type.type, "long long"))
        "i64"
    else if (std.mem.eql(u8, idl_type.type, "unsigned long long"))
        "u64"
    else if (std.mem.eql(u8, idl_type.type, "float"))
        "f32"
    else if (std.mem.eql(u8, idl_type.type, "unrestricted float"))
        "f32"
    else if (std.mem.eql(u8, idl_type.type, "double"))
        "f64"
    else if (std.mem.eql(u8, idl_type.type, "unrestricted double"))
        "f64"
    else if (std.mem.eql(u8, idl_type.type, "DOMString"))
        "runtime.DOMString"
    else if (std.mem.eql(u8, idl_type.type, "ByteString"))
        "runtime.ByteString"
    else if (std.mem.eql(u8, idl_type.type, "USVString"))
        "runtime.USVString"
    else if (std.mem.eql(u8, idl_type.type, "any"))
        "runtime.JSValue"
    else if (std.mem.eql(u8, idl_type.type, "object"))
        "runtime.JSValue"
    else
        "runtime.JSValue"; // Unknown types use JSValue for type safety

    // For now, ignore nullable - we'll improve this later
    _ = idl_type.nullable;

    return base_type;
}

// Unit tests
const testing = std.testing;

test "mapWebIDLType maps undefined to void" {
    const undefined_type = types.IDLType{ .type = "undefined" };
    const result = mapWebIDLType(undefined_type);
    try testing.expectEqualStrings("void", result);
}

test "mapWebIDLType maps void to void" {
    const void_type = types.IDLType{ .type = "void" };
    const result = mapWebIDLType(void_type);
    try testing.expectEqualStrings("void", result);
}

test "mapWebIDLType maps primitives correctly" {
    try testing.expectEqualStrings("bool", mapWebIDLType(.{ .type = "boolean" }));
    try testing.expectEqualStrings("i8", mapWebIDLType(.{ .type = "byte" }));
    try testing.expectEqualStrings("u8", mapWebIDLType(.{ .type = "octet" }));
    try testing.expectEqualStrings("i32", mapWebIDLType(.{ .type = "long" }));
    try testing.expectEqualStrings("u32", mapWebIDLType(.{ .type = "unsigned long" }));
    try testing.expectEqualStrings("f64", mapWebIDLType(.{ .type = "double" }));
}

test "mapWebIDLType maps string types to runtime types" {
    try testing.expectEqualStrings("runtime.DOMString", mapWebIDLType(.{ .type = "DOMString" }));
    try testing.expectEqualStrings("runtime.ByteString", mapWebIDLType(.{ .type = "ByteString" }));
    try testing.expectEqualStrings("runtime.USVString", mapWebIDLType(.{ .type = "USVString" }));
}

test "writeIterableSupport publishes a pair iterable's live entries and its impl's snapshot, if any" {
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();
    try writeIterableSupport(&buffer.writer, "MapImpl", .{ .keyType = .{ .type = "USVString" }, .valueType = .{ .type = "sequence" } });
    const output = buffer.written();
    try testing.expect(std.mem.indexOf(u8, output, "pub fn getEntriesForIterable(instance: *runtime.Instance) ?[]const MapImpl.IterableEntry {") != null);
    try testing.expect(std.mem.indexOf(u8, output, "pub const iterable_snapshot = if (@hasDecl(MapImpl, \"iterableSnapshot\")) MapImpl.iterableSnapshot else null;") != null);

    // A value iterable has neither.
    var value_only: std.Io.Writer.Allocating = .init(testing.allocator);
    defer value_only.deinit();
    try writeIterableSupport(&value_only.writer, "ListImpl", .{ .keyType = .{ .type = "Node" } });
    try testing.expectEqualStrings("", value_only.written());
}

test "writeFrozenArrayAttributes lists the instance attributes typed FrozenArray<T>, nullable too, and nothing else" {
    const attributes = [_]types.Attribute{
        .{ .name = "languages", .idlType = .{ .type = "FrozenArray", .generic = "DOMString" }, .readonly = true },
        .{ .name = "ariaLabelledByElements", .idlType = .{ .type = "FrozenArray", .generic = "Element", .nullable = true } },
        .{ .name = "data", .idlType = .{ .type = "any" }, .readonly = true },
        .{ .name = "knownSources", .idlType = .{ .type = "FrozenArray", .generic = "DOMString" }, .readonly = true, .static = true },
    };
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();
    try writeFrozenArrayAttributes(&buffer.writer, &attributes, null);
    const output = buffer.written();
    try testing.expect(std.mem.indexOf(u8, output, "pub const frozen_array_attributes = .{") != null);
    try testing.expect(std.mem.indexOf(u8, output, "\"languages\",") != null);
    try testing.expect(std.mem.indexOf(u8, output, "\"ariaLabelledByElements\",") != null);
    try testing.expect(std.mem.indexOf(u8, output, "\"data\"") == null);
    try testing.expect(std.mem.indexOf(u8, output, "\"knownSources\"") == null);

    // An interface with none writes nothing.
    var none: std.Io.Writer.Allocating = .init(testing.allocator);
    defer none.deinit();
    try writeFrozenArrayAttributes(&none.writer, attributes[2..3], null);
    try testing.expectEqualStrings("", none.written());
}

test "writeFrozenArrayAttributes resolves typedefs: an alias of a FrozenArray<T>, through another typedef too, is one" {
    var reg = ir.TypeRegistry.init(testing.allocator);
    defer reg.deinit();
    // `typedef FrozenArray<DOMString> LanguageList;` and an alias of it.
    try reg.registerTypedef("LanguageList", "test.idl", .{ .type = "FrozenArray", .generic = "DOMString" });
    try reg.registerTypedef("PreferredLanguages", "test.idl", .{ .type = "LanguageList" });
    // A typedef of something else is not one.
    try reg.registerTypedef("Names", "test.idl", .{ .type = "sequence", .generic = "DOMString" });
    const attributes = [_]types.Attribute{
        .{ .name = "languages", .idlType = .{ .type = "LanguageList" }, .readonly = true },
        .{ .name = "preferred", .idlType = .{ .type = "PreferredLanguages", .nullable = true }, .readonly = true },
        .{ .name = "names", .idlType = .{ .type = "Names" }, .readonly = true },
    };
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();
    try writeFrozenArrayAttributes(&buffer.writer, &attributes, &reg);
    const output = buffer.written();
    try testing.expect(std.mem.indexOf(u8, output, "\"languages\",") != null);
    try testing.expect(std.mem.indexOf(u8, output, "\"preferred\",") != null);
    try testing.expect(std.mem.indexOf(u8, output, "\"names\"") == null);
    // Without the registry the aliases cannot be told.
    var unresolved: std.Io.Writer.Allocating = .init(testing.allocator);
    defer unresolved.deinit();
    try writeFrozenArrayAttributes(&unresolved.writer, &attributes, null);
    try testing.expectEqualStrings("", unresolved.written());
}

test {
    _ = fresh_results;
    _ = same_object_children;
}

test "writeNewObjectOperations lists the [NewObject] operations that return no promise, static and overloaded ones by their delegate's name" {
    var new_object = [_]types.ExtendedAttribute{.{ .name = "NewObject" }};
    const ops = [_]types.Operation{
        .{ .name = "multiply", .idlType = .{ .type = "DOMMatrix" }, .extAttrs = &new_object },
        .{ .name = "fromMatrix", .idlType = .{ .type = "DOMMatrix" }, .static = true, .extAttrs = &new_object },
        .{ .name = "fetchLike", .idlType = .{ .type = "Promise", .generic = "Response" }, .extAttrs = &new_object },
        .{ .name = "kept", .idlType = .{ .type = "DOMMatrix" } },
        .{ .name = "make", .idlType = .{ .type = "DOMPoint" } },
        .{ .name = "make", .idlType = .{ .type = "DOMPoint" }, .extAttrs = &new_object },
    };
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();
    try writeNewObjectOperations(&buffer.writer, &ops);
    const output = buffer.written();
    try testing.expect(std.mem.indexOf(u8, output, "pub const new_object_operations = .{") != null);
    try testing.expect(std.mem.indexOf(u8, output, "\"call_multiply\",") != null);
    try testing.expect(std.mem.indexOf(u8, output, "\"call_static_fromMatrix\",") != null);
    // A promise is no platform object; an operation without [NewObject] may
    // return what its owner keeps.
    try testing.expect(std.mem.indexOf(u8, output, "fetchLike") == null);
    try testing.expect(std.mem.indexOf(u8, output, "\"call_kept\"") == null);
    // Only the overload that is [NewObject], by its delegate's name.
    try testing.expect(std.mem.indexOf(u8, output, "\"call_make\",") == null);
    try testing.expect(std.mem.indexOf(u8, output, "\"call_make__1\",") != null);

    // An interface with none writes nothing.
    var none: std.Io.Writer.Allocating = .init(testing.allocator);
    defer none.deinit();
    try writeNewObjectOperations(&none.writer, ops[3..4]);
    try testing.expectEqualStrings("", none.written());
}

test "writeFreshResultAttributes writes the interface's entries and refuses one that is not a fresh platform object of its own" {
    var reg = ir.TypeRegistry.init(testing.allocator);
    defer reg.deinit();
    try reg.registerInterface("DOMRect", "geometry.idl", null);
    var same_object = [_]types.ExtendedAttribute{.{ .name = "SameObject" }};
    const attributes = [_]types.Attribute{
        .{ .name = "bounds", .idlType = .{ .type = "DOMRect" }, .readonly = true },
        .{ .name = "frame", .idlType = .{ .type = "DOMRect" }, .readonly = true, .extAttrs = &same_object },
        .{ .name = "label", .idlType = .{ .type = "DOMString" }, .readonly = true },
    };
    const list = [_]fresh_results.Entry{
        .{ .interface = "Box", .attribute = "bounds", .spec = "returns a new DOMRect on every read" },
        .{ .interface = "Other", .attribute = "bounds", .spec = "another interface's" },
    };
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();
    try writeFreshResultAttributes(&buffer.writer, "Box", &attributes, &reg, &list);
    const output = buffer.written();
    try testing.expect(std.mem.indexOf(u8, output, "pub const fresh_result_attributes = .{") != null);
    try testing.expect(std.mem.indexOf(u8, output, "\"bounds\",") != null);

    // Not listed for it: nothing written.
    var none: std.Io.Writer.Allocating = .init(testing.allocator);
    defer none.deinit();
    try writeFreshResultAttributes(&none.writer, "Unlisted", &attributes, &reg, &list);
    try testing.expectEqualStrings("", none.written());

    // A [SameObject] child, a string, a name the interface lacks: refused.
    var refused: std.Io.Writer.Allocating = .init(testing.allocator);
    defer refused.deinit();
    for ([_][]const u8{ "frame", "label", "missing" }) |name| {
        const bad = [_]fresh_results.Entry{.{ .interface = "Box", .attribute = name, .spec = "x" }};
        try testing.expectError(error.FreshResultAttribute, writeFreshResultAttributes(&refused.writer, "Box", &attributes, &reg, &bad));
    }
}

test "writeHeader writes basic header" {
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();

    const writer = &buffer.writer;

    try writeHeader(writer, "test.json", null);

    const output = buffer.written();

    // Should contain source file
    try testing.expect(std.mem.indexOf(u8, output, "Generated from: test.json") != null);

    // Should contain auto-generated warning
    try testing.expect(std.mem.indexOf(u8, output, "AUTO-GENERATED") != null);

    // Should NOT contain timestamp (removed to avoid unnecessary git diffs)
    try testing.expect(std.mem.indexOf(u8, output, "Generated at:") == null);
}

test "writeHeader includes spec URL" {
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();

    const writer = &buffer.writer;

    try writeHeader(writer, "dom.json", "https://dom.spec.whatwg.org/");

    const output = buffer.written();

    // Should contain spec URL
    try testing.expect(std.mem.indexOf(u8, output, "Specification: https://dom.spec.whatwg.org/") != null);
}

test "writeHeader does not include timestamp" {
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();

    const writer = &buffer.writer;

    try writeHeader(writer, "test.json", null);

    const output = buffer.written();

    // Timestamp should NOT be present (removed to avoid unnecessary git diffs)
    try testing.expect(std.mem.indexOf(u8, output, "Generated at:") == null);
    // Should still have the AUTO-GENERATED notice
    try testing.expect(std.mem.indexOf(u8, output, "AUTO-GENERATED") != null);
}

test "writeImports writes standard imports" {
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();

    const writer = &buffer.writer;

    try writeImports(writer, "TestInterface", null, &.{}, &.{}, null);

    const output = buffer.written();

    // Should import std
    try testing.expect(std.mem.indexOf(u8, output, "const std = @import(\"std\");") != null);
    // Should import runtime
    try testing.expect(std.mem.indexOf(u8, output, "const runtime = @import(\"runtime\");") != null);
    // Should import impl from "impls" module
    try testing.expect(std.mem.indexOf(u8, output, "const TestInterfaceImpl = @import(\"impls\").TestInterface;") != null);
}

test "writeImports includes base type" {
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();

    const writer = &buffer.writer;

    try writeImports(writer, "Node", "EventTarget", &.{}, &.{}, null);

    const output = buffer.written();

    // Should import impl from "impls" module
    try testing.expect(std.mem.indexOf(u8, output, "const NodeImpl = @import(\"impls\").Node;") != null);
    // Should import base type from "interfaces" module
    try testing.expect(std.mem.indexOf(u8, output, "const EventTarget = @import(\"interfaces\").EventTarget;") != null);
}

test "writeImports includes mixins" {
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();

    const writer = &buffer.writer;

    const mixins = [_][]const u8{ "ParentNode", "ChildNode" };
    try writeImports(writer, "Element", null, &mixins, &.{}, null);

    const output = buffer.written();

    // Should import impl from "impls" module
    try testing.expect(std.mem.indexOf(u8, output, "const ElementImpl = @import(\"impls\").Element;") != null);
    // Should import both mixins from "interfaces" module
    try testing.expect(std.mem.indexOf(u8, output, "const ParentNode = @import(\"interfaces\").ParentNode;") != null);
    try testing.expect(std.mem.indexOf(u8, output, "const ChildNode = @import(\"interfaces\").ChildNode;") != null);
}

test "writeImports includes both base and mixins" {
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();

    const writer = &buffer.writer;

    const mixins = [_][]const u8{"ParentNode"};
    try writeImports(writer, "Element", "EventTarget", &mixins, &.{}, null);

    const output = buffer.written();

    // Should have all imports
    try testing.expect(std.mem.indexOf(u8, output, "const std") != null);
    try testing.expect(std.mem.indexOf(u8, output, "const runtime") != null);
    try testing.expect(std.mem.indexOf(u8, output, "const ElementImpl = @import(\"impls\").Element;") != null);
    try testing.expect(std.mem.indexOf(u8, output, "const EventTarget") != null);
    try testing.expect(std.mem.indexOf(u8, output, "const ParentNode") != null);
}

test "writeImports includes referenced interfaces" {
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();

    const writer = &buffer.writer;

    const refs = [_][]const u8{ "Node", "Document" };
    try writeImports(writer, "AbstractRange", null, &.{}, &refs, null);

    const output = buffer.written();

    // Should import referenced interfaces from "interfaces" module
    try testing.expect(std.mem.indexOf(u8, output, "const Node = @import(\"interfaces\").Node;") != null);
    try testing.expect(std.mem.indexOf(u8, output, "const Document = @import(\"interfaces\").Document;") != null);
}

test "writeImports avoids duplicate imports" {
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();

    const writer = &buffer.writer;

    const mixins = [_][]const u8{"ParentNode"};
    const refs = [_][]const u8{ "EventTarget", "ParentNode", "Node" }; // Duplicates base and mixin
    try writeImports(writer, "Element", "EventTarget", &mixins, &refs, null);

    const output = buffer.written();

    // Count occurrences of each import
    var count_eventtarget: usize = 0;
    var count_parentnode: usize = 0;
    var pos: usize = 0;

    while (std.mem.indexOf(u8, output[pos..], "const EventTarget")) |idx| {
        count_eventtarget += 1;
        pos += idx + 1;
    }

    pos = 0;
    while (std.mem.indexOf(u8, output[pos..], "const ParentNode")) |idx| {
        count_parentnode += 1;
        pos += idx + 1;
    }

    // Should only import each once
    try testing.expectEqual(@as(usize, 1), count_eventtarget);
    try testing.expectEqual(@as(usize, 1), count_parentnode);

    // Node should be imported (not duplicate)
    try testing.expect(std.mem.indexOf(u8, output, "const Node = @import(\"interfaces\").Node;") != null);
}

test "writeInterfaceStruct generates struct declaration" {
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();

    const writer = &buffer.writer;

    try writeInterfaceStruct(writer, "TestInterface");

    const output = buffer.written();
    try testing.expect(std.mem.indexOf(u8, output, "pub const TestInterface = struct {") != null);
}

test "writeMetadata generates Meta struct" {
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();

    const writer = &buffer.writer;

    try writeMetadata(writer, "Node", "https://dom.spec.whatwg.org/#interface-node", "EventTarget", true, &.{}, &.{}, &.{}, &.{}, &.{}, &.{}, false, false, false, null, &.{}, null, &.{}, null, null, null, null);

    const output = buffer.written();
    try testing.expect(std.mem.indexOf(u8, output, "pub const Meta = struct {") != null);
    try testing.expect(std.mem.indexOf(u8, output, "pub const name = \"Node\";") != null);
    try testing.expect(std.mem.indexOf(u8, output, "pub const BaseType = EventTarget.State;") != null);
}

test "writeMetadata handles no base type" {
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();

    const writer = &buffer.writer;

    try writeMetadata(writer, "EventTarget", null, null, false, &.{}, &.{}, &.{}, &.{}, &.{}, &.{}, false, false, false, null, &.{}, null, &.{}, null, null, null, null);

    const output = buffer.written();
    try testing.expect(std.mem.indexOf(u8, output, "pub const BaseType = null;") != null);
}

test "writeMetadata includes mixins" {
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();

    const writer = &buffer.writer;

    const mixins = [_][]const u8{"ParentNode"};
    try writeMetadata(writer, "Node", null, null, false, &mixins, &.{}, &.{}, &.{}, &.{}, &.{}, false, false, false, null, &.{}, null, &.{}, null, null, null, null);

    const output = buffer.written();
    try testing.expect(std.mem.indexOf(u8, output, "pub const MixinTypes = &.{") != null);
    try testing.expect(std.mem.indexOf(u8, output, "ParentNode,") != null);
}

test "writeMetadata includes extended attributes" {
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();

    const writer = &buffer.writer;

    const ext_attrs = [_]types.ExtendedAttribute{
        .{ .name = "Exposed", .rhs = .{ .identifier = "Window" } },
        .{ .name = "LegacyUnforgeable", .rhs = null },
    };
    try writeMetadata(writer, "Event", null, null, false, &.{}, &ext_attrs, &.{}, &.{}, &.{}, &.{}, false, false, false, null, &.{}, null, &.{}, null, null, null, null);

    const output = buffer.written();
    try testing.expect(std.mem.indexOf(u8, output, "pub const extended_attributes = .{") != null);
    try testing.expect(std.mem.indexOf(u8, output, ".name = \"Exposed\"") != null);
    try testing.expect(std.mem.indexOf(u8, output, ".identifier = \"Window\"") != null);
    try testing.expect(std.mem.indexOf(u8, output, ".name = \"LegacyUnforgeable\"") != null);
}

test "writeMetadata includes legacy unforgeable properties" {
    // LegacyUnforgeable attributes appear in the properties list like any other attribute
    // The LegacyUnforgeable extended attribute appears in extended_attributes
    // This test verifies that attributes with LegacyUnforgeable are included in properties

    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();

    const writer = &buffer.writer;

    var ext_attrs = [_]types.ExtendedAttribute{
        .{ .name = "LegacyUnforgeable", .rhs = null },
    };

    var attrs = [_]types.Attribute{
        .{
            .name = "isTrusted",
            .idlType = .{ .type = "boolean" },
            .readonly = true,
            .extAttrs = &ext_attrs,
        },
    };

    try writeMetadata(writer, "Event", null, null, false, &.{}, &.{}, &attrs, &.{}, &.{}, &.{}, false, false, false, null, &attrs, null, &.{}, null, null, null, null);

    const output = buffer.written();

    // LegacyUnforgeable attributes should appear in the properties list
    try testing.expect(std.mem.indexOf(u8, output, "pub const properties = webidl.exposure.attributes(\"Event\", implemented, .{") != null);
    try testing.expect(std.mem.indexOf(u8, output, "\"isTrusted\"") != null);
    try testing.expect(std.mem.indexOf(u8, output, "\"get_isTrusted\"") != null);
}

test "writeStateTypeAlias generates type alias" {
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();

    const writer = &buffer.writer;

    try writeStateTypeAlias(writer, "NodeImpl");

    const output = buffer.written();
    // Check that parameters are in correct order: BaseType, MixinTypes, OwnFields
    try testing.expect(std.mem.indexOf(u8, output, "pub const State = runtime.FlattenedState(Meta.BaseType, Meta.MixinTypes, NodeImpl.State)") != null);
}

test "writeVTable generates vtable constant" {
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();

    const writer = &buffer.writer;

    const attrs: []const types.Attribute = &.{};
    const ops: []const types.Operation = &.{};
    const all_consts: []const types.Constant = &.{};
    const own_consts: []const types.Constant = &.{};
    try writeVTable(writer, all_consts, own_consts, attrs, ops, "TestInterface");

    const output = buffer.written();
    try testing.expect(std.mem.indexOf(u8, output, "const delegates = .{") != null);
    try testing.expect(std.mem.indexOf(u8, output, ".deinit = &deinit,") != null);
    try testing.expect(std.mem.indexOf(u8, output, "pub const vtable = runtime.buildVTable(&delegates, Meta.name, State);") != null);
}

test "writeLifecycleFunctions generates the construction and destruction chain" {
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();

    const writer = &buffer.writer;

    try writeLifecycleFunctions(writer, "NodeImpl", .{ .interface_name = "Node", .has_parent = true });

    const output = buffer.written();
    try testing.expect(std.mem.indexOf(u8, output, "pub fn init(") != null);
    try testing.expect(std.mem.indexOf(u8, output, "pub fn deinit(") != null);
    // init() runs the chain with State and vtable; the chain honours a legacy Impl.init.
    try testing.expect(std.mem.indexOf(u8, output, "return initChain(allocator, State, &vtable, ctx, .{});") != null);
    try testing.expect(std.mem.indexOf(u8, output, "NodeImpl.init(allocator, StateType, vtable_ptr, ctx)") != null);
    try testing.expect(std.mem.indexOf(u8, output, "Meta.ParentInterface.initChain(") != null);
}

test "a mixin's lifecycle is its hooks alone" {
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();
    try writeLifecycleFunctions(&buffer.writer, "ParentNodeImpl", .{ .interface_name = "ParentNode", .has_parent = false, .is_mixin = true });
    const output = buffer.written();
    try testing.expect(std.mem.indexOf(u8, output, "pub fn installHooks() void {") != null);
    try testing.expect(std.mem.indexOf(u8, output, "pub fn init(") == null);
    try testing.expect(std.mem.indexOf(u8, output, "pub fn deinit(") == null);
}

test "every interface exposes its impl's installHooks, a no-op when the impl declares none" {
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();
    try writeLifecycleFunctions(&buffer.writer, "NodeImpl", .{ .interface_name = "Node", .has_parent = true });
    const output = buffer.written();
    try testing.expect(std.mem.indexOf(u8, output, "    pub fn installHooks() void {\n") != null);
    // Looked up, so an interface with no impl yet still compiles.
    try testing.expect(std.mem.indexOf(u8, output, "if (comptime @hasDecl(impls, \"Node\")) {") != null);
    try testing.expect(std.mem.indexOf(u8, output, "if (comptime @hasDecl(impls.Node, \"installHooks\")) impls.Node.installHooks();") != null);
}

test "a [Serializable] interface publishes its impl's steps, looked up so a missing one is null" {
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();
    try writeSerializableSteps(&buffer.writer, "DOMPoint", "    ");
    const output = buffer.written();
    try testing.expect(std.mem.indexOf(u8, output, "    pub fn serializationSteps(value: *runtime.Instance, serialized: *runtime.SerializationRecord) anyerror!void {\n") != null);
    try testing.expect(std.mem.indexOf(u8, output, "return @import(\"impls\").DOMPoint.deserializationSteps(serialized, value, target_realm);") != null);
    // StructuredDeserialize 22.3 then 24.4: a new instance in the target realm, then the steps.
    try testing.expect(std.mem.indexOf(u8, output, "const value = try init(target_realm.allocator, target_realm);") != null);
    try testing.expect(std.mem.indexOf(u8, output, "pub const serializable_steps: ?runtime.SerializableSteps = if (has_serializable_steps) .{") != null);
    // Looked up, never named outright: no impl, or no steps, is null.
    try testing.expect(std.mem.indexOf(u8, output, "if (!@hasDecl(impls, \"DOMPoint\")) break :blk false;") != null);
}

test "a root's installHooks calls every member's, once, through a comptime loop" {
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();
    try writeRootInstallHooks(&buffer.writer, "interface");
    const output = buffer.written();
    // A struct, so loops that take every root declaration for a type pass it by.
    try testing.expect(std.mem.indexOf(u8, output, "pub const process_hooks = struct {\n") != null);
    try testing.expect(std.mem.indexOf(u8, output, "inline for (@typeInfo(members).@\"struct\".decl_names) |decl_name| {") != null);
    // One helper for unit tests with no Browser, refused outside tests.
    try testing.expect(std.mem.indexOf(u8, output, "    pub fn startHooksForTest() void {\n") != null);
    try testing.expect(std.mem.indexOf(u8, output, "@compileError(\"startHooksForTest is for tests") != null);
    // ...installing through the sanctioned test start, which a hook slot
    // (dom.Hook) lets write whatever the process's phase.
    try testing.expect(std.mem.indexOf(u8, output, "        @import(\"dom\").process_start.installForTest(install);\n") != null);
    try testing.expect(std.mem.indexOf(u8, output, "if (@TypeOf(member) == type and @hasDecl(member, \"installHooks\")) member.installHooks();") != null);
}

test "writeDelegateFunctions generates attribute getters" {
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();

    const writer = &buffer.writer;

    const attrs = [_]types.Attribute{
        .{
            .name = "nodeType",
            .idlType = .{ .type = "unsigned short" },
            .readonly = true,
        },
    };

    try writeDelegateFunctions(writer, "NodeImpl", null, &attrs, &.{}, &.{}, .{});

    const output = buffer.written();
    try testing.expect(std.mem.indexOf(u8, output, "pub fn get_nodeType(") != null);
    try testing.expect(std.mem.indexOf(u8, output, "u16") != null);
}

test "a callback-function-typed attribute's getter returns a runtime.JSValue, the binding's to release" {
    var reg = ir.TypeRegistry.init(testing.allocator);
    defer reg.deinit();
    try reg.register("Function", .callback);
    try reg.register("RefillCallback", .callback);

    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();
    const attrs = [_]types.Attribute{
        // Streams 7.2.1/7.3.1: `readonly attribute Function size`.
        .{ .name = "size", .idlType = .{ .type = "Function" }, .readonly = true },
        // A nullable one keeps the callback type (AutofillEvent.refill).
        .{ .name = "refill", .idlType = .{ .type = "RefillCallback", .nullable = true }, .readonly = true },
    };
    try writeDelegateFunctions(&buffer.writer, "CountQueuingStrategyImpl", &reg, &attrs, &.{}, &.{}, .{});
    const output = buffer.written();
    try testing.expect(std.mem.indexOf(u8, output, "pub fn get_size(instance: *runtime.Instance) anyerror!runtime.JSValue {") != null);
    try testing.expect(std.mem.indexOf(u8, output, "anyerror!Function") == null);
    try testing.expect(std.mem.indexOf(u8, output, "pub fn get_refill(instance: *runtime.Instance) anyerror!?RefillCallback {") != null);
}

test "isCallbackFunctionValueAttribute - a non-nullable callback type only" {
    const function_attr: types.Attribute = .{ .name = "size", .idlType = .{ .type = "Function" }, .readonly = true };
    try testing.expect(isCallbackFunctionValueAttribute(function_attr, .callback));
    // The default: anything not known to be a callback keeps its mapping.
    try testing.expect(!isCallbackFunctionValueAttribute(function_attr, null));
    try testing.expect(!isCallbackFunctionValueAttribute(function_attr, .callback_interface));
    try testing.expect(!isCallbackFunctionValueAttribute(function_attr, .typedef));
    const nullable: types.Attribute = .{ .name = "refill", .idlType = .{ .type = "RefillCallback", .nullable = true }, .readonly = true };
    try testing.expect(!isCallbackFunctionValueAttribute(nullable, .callback));
    // An event handler IDL attribute is dom.event_handlers', whatever its
    // type resolves to.
    const handler: types.Attribute = .{ .name = "onclick", .idlType = .{ .type = "EventHandler" } };
    try testing.expect(!isCallbackFunctionValueAttribute(handler, .callback));
}

test "writeDelegateFunctions generates setters for non-readonly attributes" {
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();

    const writer = &buffer.writer;

    const attrs = [_]types.Attribute{
        .{
            .name = "textContent",
            .idlType = .{ .type = "DOMString" },
            .readonly = false,
        },
    };

    try writeDelegateFunctions(writer, "NodeImpl", null, &attrs, &.{}, &.{}, .{});

    const output = buffer.written();
    try testing.expect(std.mem.indexOf(u8, output, "pub fn get_textContent(") != null);
    try testing.expect(std.mem.indexOf(u8, output, "pub fn set_textContent(") != null);
}

test "writeDelegateFunctions generates operation delegates" {
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();

    const writer = &buffer.writer;

    const args = [_]types.Argument{
        .{
            .name = "node",
            .idlType = .{ .type = "Node" },
        },
    };

    const ops = [_]types.Operation{
        .{
            .name = "appendChild",
            .idlType = .{ .type = "Node" },
            .arguments = @constCast(&args),
        },
    };

    try writeDelegateFunctions(writer, "NodeImpl", null, &.{}, &ops, &ops, .{});

    const output = buffer.written();
    try testing.expect(std.mem.indexOf(u8, output, "pub fn call_appendChild(") != null);
    // Without type registry, unknown types map to runtime.JSValue
    try testing.expect(std.mem.indexOf(u8, output, "node: runtime.JSValue") != null);
}

test "mapWebIDLType maps primitive types" {
    try testing.expectEqualStrings("void", mapWebIDLType(.{ .type = "void" }));
    try testing.expectEqualStrings("void", mapWebIDLType(.{ .type = "undefined" })); // undefined -> void
    try testing.expectEqualStrings("bool", mapWebIDLType(.{ .type = "boolean" }));
    try testing.expectEqualStrings("u16", mapWebIDLType(.{ .type = "unsigned short" }));
    try testing.expectEqualStrings("i32", mapWebIDLType(.{ .type = "long" }));
    try testing.expectEqualStrings("runtime.DOMString", mapWebIDLType(.{ .type = "DOMString" }));
}

test "writeConstructor generates constructor function" {
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();

    const writer = &buffer.writer;

    var args_list = std.ArrayList(types.Argument).empty;
    defer args_list.deinit(testing.allocator);
    try args_list.append(testing.allocator, .{
        .name = "type",
        .idlType = .{ .type = "DOMString" },
    });

    const ctor = types.Constructor{
        .arguments = args_list.items,
    };

    try writeConstructor(writer, "EventImpl", ctor, null);

    const output = buffer.written();
    // Note: allocator parameter was removed - constructors now use ctx.allocator
    try testing.expect(std.mem.indexOf(u8, output, "pub fn call_constructor(ctx: runtime.Context") != null);
    try testing.expect(std.mem.indexOf(u8, output, "@\"type\": runtime.DOMString") != null);
    try testing.expect(std.mem.indexOf(u8, output, "return try EventImpl.call_constructor(ctx, @\"type\");") != null);
    // The this form: the generated constructor makes the object and frees it
    // whole when the steps fail (lane ctor1).
    try testing.expect(std.mem.indexOf(u8, output, "const instance = try init(ctx.allocator, ctx);") != null);
    try testing.expect(std.mem.indexOf(u8, output, "errdefer runtime.gc.releaseFailedConstruction(instance);") != null);
    try testing.expect(std.mem.indexOf(u8, output, "try EventImpl.call_constructor(instance, @\"type\");") != null);
}

test "writeConstructor handles no-argument constructor" {
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();

    const writer = &buffer.writer;

    const ctor = types.Constructor{
        .arguments = &.{},
    };

    try writeConstructor(writer, "EventTargetImpl", ctor, null);

    const output = buffer.written();
    // Note: allocator parameter was removed - constructors now use ctx.allocator
    try testing.expect(std.mem.indexOf(u8, output, "pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance") != null);
    try testing.expect(std.mem.indexOf(u8, output, "return try EventTargetImpl.call_constructor(ctx);") != null);
    try testing.expect(std.mem.indexOf(u8, output, "try EventTargetImpl.call_constructor(instance);") != null);
}
