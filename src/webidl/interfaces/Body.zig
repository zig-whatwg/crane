//! Generated from: fetch.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const BodyImpl = @import("impls").Body;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const ReadableStream = @import("interfaces").ReadableStream;
const Blob = @import("interfaces").Blob;
const FormData = @import("interfaces").FormData;
const USVString = @import("typedefs").USVString;

pub const Body = struct {
    pub const Meta = struct {
        pub const name = "Body";
        pub const is_mixin = true;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("Body", implemented, .{
            .{ "body", "get_body", null },
            .{ "bodyUsed", "get_bodyUsed", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "arrayBuffer", "call_arrayBuffer", 0 },
            .{ "blob", "call_blob", 0 },
            .{ "bytes", "call_bytes", 0 },
            .{ "formData", "call_formData", 0 },
            .{ "json", "call_json", 0 },
            .{ "text", "call_text", 0 },
            .{ "textStream", "call_textStream", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "arrayBuffer",
            "blob",
            "bytes",
            "formData",
            "json",
            "text",
            "textStream",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("Body", implemented, .{
            .{ "body", "get_body", null },
            .{ "bodyUsed", "get_bodyUsed", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("Body", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*BodyImpl.InternalState = null,
        },
    );

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "Body")) {
            if (comptime @hasDecl(impls.Body, "installHooks")) impls.Body.installHooks();
        }
    }

    pub fn get_body(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_body) @compileError("BodyImpl declares no get_body: Body.body is not implemented");
        return try BodyImpl.get_body(instance);
    }

    pub fn get_bodyUsed(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_bodyUsed) @compileError("BodyImpl declares no get_bodyUsed: Body.bodyUsed is not implemented");
        return try BodyImpl.get_bodyUsed(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_arrayBuffer(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_arrayBuffer) @compileError("BodyImpl declares no call_arrayBuffer: Body.arrayBuffer is not implemented");
        // [NewObject] - Caller owns the returned object
        return try BodyImpl.call_arrayBuffer(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_json(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_json) @compileError("BodyImpl declares no call_json: Body.json is not implemented");
        // [NewObject] - Caller owns the returned object
        return try BodyImpl.call_json(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_text(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_text) @compileError("BodyImpl declares no call_text: Body.text is not implemented");
        // [NewObject] - Caller owns the returned object
        return try BodyImpl.call_text(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_blob(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_blob) @compileError("BodyImpl declares no call_blob: Body.blob is not implemented");
        // [NewObject] - Caller owns the returned object
        return try BodyImpl.call_blob(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_bytes(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_bytes) @compileError("BodyImpl declares no call_bytes: Body.bytes is not implemented");
        // [NewObject] - Caller owns the returned object
        return try BodyImpl.call_bytes(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_textStream(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_textStream) @compileError("BodyImpl declares no call_textStream: Body.textStream is not implemented");
        // [NewObject] - Caller owns the returned object
        return try BodyImpl.call_textStream(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_formData(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_formData) @compileError("BodyImpl declares no call_formData: Body.formData is not implemented");
        // [NewObject] - Caller owns the returned object
        return try BodyImpl.call_formData(instance);
    }

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_arrayBuffer",
        "call_json",
        "call_text",
        "call_blob",
        "call_bytes",
        "call_formData",
    };

    /// WebIDL [NewObject] operations: a new platform object per call, which
    /// the binding frees itself when it cannot wrap it.
    pub const new_object_operations = .{
        "call_textStream",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_body = @hasDecl(BodyImpl, "get_body"),
        .get_bodyUsed = @hasDecl(BodyImpl, "get_bodyUsed"),
        .call_arrayBuffer = @hasDecl(BodyImpl, "call_arrayBuffer"),
        .call_json = @hasDecl(BodyImpl, "call_json"),
        .call_text = @hasDecl(BodyImpl, "call_text"),
        .call_blob = @hasDecl(BodyImpl, "call_blob"),
        .call_bytes = @hasDecl(BodyImpl, "call_bytes"),
        .call_textStream = @hasDecl(BodyImpl, "call_textStream"),
        .call_formData = @hasDecl(BodyImpl, "call_formData"),
    };
};
