//! WebIDL namespace: WebAssembly
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const runtime = @import("runtime");
const webidl = @import("webidl");
const typedefs = @import("typedefs");
const dictionaries = @import("dictionaries");
const WebAssembly_impl = @import("impls").WebAssembly;

pub const WebAssembly = struct {
    pub const Meta = struct {
        pub const name = "WebAssembly";
        pub const is_namespace = true;
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "*" } },
        };
        /// Member-level [Exposed] overrides; unlisted members inherit the interface.
        pub const exposed_members = .{
            .{ "compileStreaming", .{ "Window", "Worker" } },
            .{ "instantiateStreaming", .{ "Window", "Worker" } },
        };
        pub const BaseType = null;
        pub const MixinTypes = &.{};

        /// Method binding hints (JS name, Zig function name, WebIDL length),
        /// only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "instantiate", "call_instantiate", 1 },
            .{ "compileStreaming", "call_compileStreaming", 1 },
            .{ "instantiateStreaming", "call_instantiateStreaming", 1 },
            .{ "compile", "call_compile", 1 },
            .{ "validate", "call_validate", 1 },
        });

        pub const has_constructor = false;
        pub const properties = .{};

        /// Attribute binding hints (JS name, getter, implemented by the impl)
        pub const attributes = .{
            .{ "JSTag", "get_JSTag", @hasDecl(WebAssembly_impl, "get_JSTag") },
        };
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each operation's impl function exists. An operation is exposed if and
    /// only if it does: Meta.methods keeps only these rows (webidl.exposure).
    pub const implemented = .{
        .call_instantiate = webidl.exposure.overloadSet("WebAssembly", "instantiate", .{ @hasDecl(WebAssembly_impl, "call_instantiate"), @hasDecl(WebAssembly_impl, "call_instantiate__1") }),
        .call_compileStreaming = @hasDecl(WebAssembly_impl, "call_compileStreaming"),
        .call_instantiateStreaming = @hasDecl(WebAssembly_impl, "call_instantiateStreaming"),
        .call_compile = @hasDecl(WebAssembly_impl, "call_compile"),
        .call_validate = @hasDecl(WebAssembly_impl, "call_validate"),
    };

    pub const State = struct {};

    pub fn call_instantiate(ctx: runtime.Context, bytes: typedefs.AllowSharedBufferSource, importObject: webidl.Opt(runtime.JSValue), options: webidl.Opt(dictionaries.WebAssemblyCompileOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_instantiate) @compileError("WebAssembly_impl declares no call_instantiate: WebAssembly.instantiate is not implemented");
        return try WebAssembly_impl.call_instantiate(ctx, bytes, importObject, options);
    }

    pub fn call_instantiate__1(ctx: runtime.Context, moduleObject: *runtime.Instance, importObject: webidl.Opt(runtime.JSValue)) anyerror!runtime.JSValue {
        if (comptime @hasDecl(WebAssembly_impl, "call_instantiate__1")) {
            return try WebAssembly_impl.call_instantiate__1(ctx, moduleObject, importObject);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_compileStreaming(ctx: runtime.Context, source: runtime.JSValue, options: webidl.Opt(dictionaries.WebAssemblyCompileOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_compileStreaming) @compileError("WebAssembly_impl declares no call_compileStreaming: WebAssembly.compileStreaming is not implemented");
        return try WebAssembly_impl.call_compileStreaming(ctx, source, options);
    }

    pub fn call_instantiateStreaming(ctx: runtime.Context, source: runtime.JSValue, importObject: webidl.Opt(runtime.JSValue), options: webidl.Opt(dictionaries.WebAssemblyCompileOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_instantiateStreaming) @compileError("WebAssembly_impl declares no call_instantiateStreaming: WebAssembly.instantiateStreaming is not implemented");
        return try WebAssembly_impl.call_instantiateStreaming(ctx, source, importObject, options);
    }

    pub fn call_compile(ctx: runtime.Context, bytes: typedefs.AllowSharedBufferSource, options: webidl.Opt(dictionaries.WebAssemblyCompileOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_compile) @compileError("WebAssembly_impl declares no call_compile: WebAssembly.compile is not implemented");
        return try WebAssembly_impl.call_compile(ctx, bytes, options);
    }

    pub fn call_validate(ctx: runtime.Context, bytes: typedefs.AllowSharedBufferSource, options: webidl.Opt(dictionaries.WebAssemblyCompileOptions)) anyerror!bool {
        if (comptime !implemented.call_validate) @compileError("WebAssembly_impl declares no call_validate: WebAssembly.validate is not implemented");
        return try WebAssembly_impl.call_validate(ctx, bytes, options);
    }

    /// WebIDL overload sets: every overload of each overloaded operation,
    /// in IDL order, for the overload resolution algorithm
    /// (webidl.overload_resolution). The binding is installed for the first
    /// overload and forwards to the one the arguments select.
    pub const overloads = .{
        .{ "instantiate", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_instantiate", .args = &.{ .{ .kinds = &.{ .array_buffer, .{ .typed_array = "Int8Array" }, .{ .typed_array = "Int16Array" }, .{ .typed_array = "Int32Array" }, .{ .typed_array = "Uint8Array" }, .{ .typed_array = "Uint16Array" }, .{ .typed_array = "Uint32Array" }, .{ .typed_array = "Uint8ClampedArray" }, .{ .typed_array = "BigInt64Array" }, .{ .typed_array = "BigUint64Array" }, .{ .typed_array = "Float16Array" }, .{ .typed_array = "Float32Array" }, .{ .typed_array = "Float64Array" }, .data_view } }, .{ .kinds = &.{.object}, .optionality = .optional }, .{ .kinds = &.{.dictionary}, .optionality = .optional } } },
            .{ .function = "call_instantiate__1", .implemented = @hasDecl(WebAssembly_impl, "call_instantiate__1"), .args = &.{ .{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "Module")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").Module.State) } else .other)} }, .{ .kinds = &.{.object}, .optionality = .optional } } },
        } },
    };

    pub fn get_JSTag(ctx: runtime.Context) anyerror!*runtime.Instance {
        if (comptime @hasDecl(WebAssembly_impl, "get_JSTag")) {
            return try WebAssembly_impl.get_JSTag(ctx);
        } else {
            return error.NotImplemented;
        }
    }
};
