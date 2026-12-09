//! Generated from: webgl1.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const WebGLRenderingContextOverloadsImpl = @import("impls").WebGLRenderingContextOverloads;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const AllowSharedBufferSource = @import("typedefs").AllowSharedBufferSource;
const Int32List = @import("typedefs").Int32List;
const GLboolean = @import("typedefs").GLboolean;
const GLint = @import("typedefs").GLint;
const ArrayBufferView = @import("typedefs").ArrayBufferView;
const Float32List = @import("typedefs").Float32List;
const TexImageSource = @import("typedefs").TexImageSource;
const GLenum = @import("typedefs").GLenum;
const GLsizeiptr = @import("typedefs").GLsizeiptr;
const GLintptr = @import("typedefs").GLintptr;
const GLsizei = @import("typedefs").GLsizei;
const WebGLUniformLocation = @import("interfaces").WebGLUniformLocation;

pub const WebGLRenderingContextOverloads = struct {
    pub const Meta = struct {
        pub const name = "WebGLRenderingContextOverloads";
        pub const is_mixin = true;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("WebGLRenderingContextOverloads", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "bufferData", "call_bufferData", 3 },
            .{ "bufferSubData", "call_bufferSubData", 3 },
            .{ "compressedTexImage2D", "call_compressedTexImage2D", 7 },
            .{ "compressedTexSubImage2D", "call_compressedTexSubImage2D", 8 },
            .{ "readPixels", "call_readPixels", 7 },
            .{ "texImage2D", "call_texImage2D", 6 },
            .{ "texSubImage2D", "call_texSubImage2D", 7 },
            .{ "uniform1fv", "call_uniform1fv", 2 },
            .{ "uniform2fv", "call_uniform2fv", 2 },
            .{ "uniform3fv", "call_uniform3fv", 2 },
            .{ "uniform4fv", "call_uniform4fv", 2 },
            .{ "uniform1iv", "call_uniform1iv", 2 },
            .{ "uniform2iv", "call_uniform2iv", 2 },
            .{ "uniform3iv", "call_uniform3iv", 2 },
            .{ "uniform4iv", "call_uniform4iv", 2 },
            .{ "uniformMatrix2fv", "call_uniformMatrix2fv", 3 },
            .{ "uniformMatrix3fv", "call_uniformMatrix3fv", 3 },
            .{ "uniformMatrix4fv", "call_uniformMatrix4fv", 3 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "bufferData",
            "bufferSubData",
            "compressedTexImage2D",
            "compressedTexSubImage2D",
            "readPixels",
            "texImage2D",
            "texSubImage2D",
            "uniform1fv",
            "uniform2fv",
            "uniform3fv",
            "uniform4fv",
            "uniform1iv",
            "uniform2iv",
            "uniform3iv",
            "uniform4iv",
            "uniformMatrix2fv",
            "uniformMatrix3fv",
            "uniformMatrix4fv",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("WebGLRenderingContextOverloads", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("WebGLRenderingContextOverloads", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*WebGLRenderingContextOverloadsImpl.InternalState = null,
        },
    );

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "WebGLRenderingContextOverloads")) {
            if (comptime @hasDecl(impls.WebGLRenderingContextOverloads, "installHooks")) impls.WebGLRenderingContextOverloads.installHooks();
        }
    }

    pub fn call_texSubImage2D(instance: *runtime.Instance, target: GLenum, level: GLint, xoffset: GLint, yoffset: GLint, width: GLsizei, height: GLsizei, format: GLenum, @"type": GLenum, pixels: ?ArrayBufferView) anyerror!void {
        if (comptime !implemented.call_texSubImage2D) @compileError("WebGLRenderingContextOverloadsImpl declares no call_texSubImage2D: WebGLRenderingContextOverloads.texSubImage2D is not implemented");

        return try WebGLRenderingContextOverloadsImpl.call_texSubImage2D(instance, target, level, xoffset, yoffset, width, height, format, @"type", pixels);
    }

    pub fn call_uniformMatrix4fv(instance: *runtime.Instance, location: ?*runtime.Instance, transpose: GLboolean, value: Float32List) anyerror!void {
        if (comptime !implemented.call_uniformMatrix4fv) @compileError("WebGLRenderingContextOverloadsImpl declares no call_uniformMatrix4fv: WebGLRenderingContextOverloads.uniformMatrix4fv is not implemented");

        return try WebGLRenderingContextOverloadsImpl.call_uniformMatrix4fv(instance, location, transpose, value);
    }

    pub fn call_compressedTexImage2D(instance: *runtime.Instance, target: GLenum, level: GLint, internalformat: GLenum, width: GLsizei, height: GLsizei, border: GLint, data: ArrayBufferView) anyerror!void {
        if (comptime !implemented.call_compressedTexImage2D) @compileError("WebGLRenderingContextOverloadsImpl declares no call_compressedTexImage2D: WebGLRenderingContextOverloads.compressedTexImage2D is not implemented");

        return try WebGLRenderingContextOverloadsImpl.call_compressedTexImage2D(instance, target, level, internalformat, width, height, border, data);
    }

    pub fn call_uniform4iv(instance: *runtime.Instance, location: ?*runtime.Instance, v: Int32List) anyerror!void {
        if (comptime !implemented.call_uniform4iv) @compileError("WebGLRenderingContextOverloadsImpl declares no call_uniform4iv: WebGLRenderingContextOverloads.uniform4iv is not implemented");

        return try WebGLRenderingContextOverloadsImpl.call_uniform4iv(instance, location, v);
    }

    pub fn call_texImage2D(instance: *runtime.Instance, target: GLenum, level: GLint, internalformat: GLint, width: GLsizei, height: GLsizei, border: GLint, format: GLenum, @"type": GLenum, pixels: ?ArrayBufferView) anyerror!void {
        if (comptime !implemented.call_texImage2D) @compileError("WebGLRenderingContextOverloadsImpl declares no call_texImage2D: WebGLRenderingContextOverloads.texImage2D is not implemented");

        return try WebGLRenderingContextOverloadsImpl.call_texImage2D(instance, target, level, internalformat, width, height, border, format, @"type", pixels);
    }

    pub fn call_uniformMatrix3fv(instance: *runtime.Instance, location: ?*runtime.Instance, transpose: GLboolean, value: Float32List) anyerror!void {
        if (comptime !implemented.call_uniformMatrix3fv) @compileError("WebGLRenderingContextOverloadsImpl declares no call_uniformMatrix3fv: WebGLRenderingContextOverloads.uniformMatrix3fv is not implemented");

        return try WebGLRenderingContextOverloadsImpl.call_uniformMatrix3fv(instance, location, transpose, value);
    }

    pub fn call_bufferData(instance: *runtime.Instance, target: GLenum, size: GLsizeiptr, usage: GLenum) anyerror!void {
        if (comptime !implemented.call_bufferData) @compileError("WebGLRenderingContextOverloadsImpl declares no call_bufferData: WebGLRenderingContextOverloads.bufferData is not implemented");

        return try WebGLRenderingContextOverloadsImpl.call_bufferData(instance, target, size, usage);
    }

    pub fn call_compressedTexSubImage2D(instance: *runtime.Instance, target: GLenum, level: GLint, xoffset: GLint, yoffset: GLint, width: GLsizei, height: GLsizei, format: GLenum, data: ArrayBufferView) anyerror!void {
        if (comptime !implemented.call_compressedTexSubImage2D) @compileError("WebGLRenderingContextOverloadsImpl declares no call_compressedTexSubImage2D: WebGLRenderingContextOverloads.compressedTexSubImage2D is not implemented");

        return try WebGLRenderingContextOverloadsImpl.call_compressedTexSubImage2D(instance, target, level, xoffset, yoffset, width, height, format, data);
    }

    pub fn call_readPixels(instance: *runtime.Instance, x: GLint, y: GLint, width: GLsizei, height: GLsizei, format: GLenum, @"type": GLenum, pixels: ?ArrayBufferView) anyerror!void {
        if (comptime !implemented.call_readPixels) @compileError("WebGLRenderingContextOverloadsImpl declares no call_readPixels: WebGLRenderingContextOverloads.readPixels is not implemented");

        return try WebGLRenderingContextOverloadsImpl.call_readPixels(instance, x, y, width, height, format, @"type", pixels);
    }

    pub fn call_bufferSubData(instance: *runtime.Instance, target: GLenum, offset: GLintptr, data: AllowSharedBufferSource) anyerror!void {
        if (comptime !implemented.call_bufferSubData) @compileError("WebGLRenderingContextOverloadsImpl declares no call_bufferSubData: WebGLRenderingContextOverloads.bufferSubData is not implemented");

        return try WebGLRenderingContextOverloadsImpl.call_bufferSubData(instance, target, offset, data);
    }

    pub fn call_uniform4fv(instance: *runtime.Instance, location: ?*runtime.Instance, v: Float32List) anyerror!void {
        if (comptime !implemented.call_uniform4fv) @compileError("WebGLRenderingContextOverloadsImpl declares no call_uniform4fv: WebGLRenderingContextOverloads.uniform4fv is not implemented");

        return try WebGLRenderingContextOverloadsImpl.call_uniform4fv(instance, location, v);
    }

    pub fn call_uniform3iv(instance: *runtime.Instance, location: ?*runtime.Instance, v: Int32List) anyerror!void {
        if (comptime !implemented.call_uniform3iv) @compileError("WebGLRenderingContextOverloadsImpl declares no call_uniform3iv: WebGLRenderingContextOverloads.uniform3iv is not implemented");

        return try WebGLRenderingContextOverloadsImpl.call_uniform3iv(instance, location, v);
    }

    pub fn call_uniform3fv(instance: *runtime.Instance, location: ?*runtime.Instance, v: Float32List) anyerror!void {
        if (comptime !implemented.call_uniform3fv) @compileError("WebGLRenderingContextOverloadsImpl declares no call_uniform3fv: WebGLRenderingContextOverloads.uniform3fv is not implemented");

        return try WebGLRenderingContextOverloadsImpl.call_uniform3fv(instance, location, v);
    }

    pub fn call_uniform1iv(instance: *runtime.Instance, location: ?*runtime.Instance, v: Int32List) anyerror!void {
        if (comptime !implemented.call_uniform1iv) @compileError("WebGLRenderingContextOverloadsImpl declares no call_uniform1iv: WebGLRenderingContextOverloads.uniform1iv is not implemented");

        return try WebGLRenderingContextOverloadsImpl.call_uniform1iv(instance, location, v);
    }

    pub fn call_uniformMatrix2fv(instance: *runtime.Instance, location: ?*runtime.Instance, transpose: GLboolean, value: Float32List) anyerror!void {
        if (comptime !implemented.call_uniformMatrix2fv) @compileError("WebGLRenderingContextOverloadsImpl declares no call_uniformMatrix2fv: WebGLRenderingContextOverloads.uniformMatrix2fv is not implemented");

        return try WebGLRenderingContextOverloadsImpl.call_uniformMatrix2fv(instance, location, transpose, value);
    }

    pub fn call_uniform2iv(instance: *runtime.Instance, location: ?*runtime.Instance, v: Int32List) anyerror!void {
        if (comptime !implemented.call_uniform2iv) @compileError("WebGLRenderingContextOverloadsImpl declares no call_uniform2iv: WebGLRenderingContextOverloads.uniform2iv is not implemented");

        return try WebGLRenderingContextOverloadsImpl.call_uniform2iv(instance, location, v);
    }

    pub fn call_uniform2fv(instance: *runtime.Instance, location: ?*runtime.Instance, v: Float32List) anyerror!void {
        if (comptime !implemented.call_uniform2fv) @compileError("WebGLRenderingContextOverloadsImpl declares no call_uniform2fv: WebGLRenderingContextOverloads.uniform2fv is not implemented");

        return try WebGLRenderingContextOverloadsImpl.call_uniform2fv(instance, location, v);
    }

    pub fn call_uniform1fv(instance: *runtime.Instance, location: ?*runtime.Instance, v: Float32List) anyerror!void {
        if (comptime !implemented.call_uniform1fv) @compileError("WebGLRenderingContextOverloadsImpl declares no call_uniform1fv: WebGLRenderingContextOverloads.uniform1fv is not implemented");

        return try WebGLRenderingContextOverloadsImpl.call_uniform1fv(instance, location, v);
    }

    pub fn call_texSubImage2D__1(instance: *runtime.Instance, target: GLenum, level: GLint, xoffset: GLint, yoffset: GLint, format: GLenum, @"type": GLenum, source: TexImageSource) anyerror!void {
        if (comptime @hasDecl(WebGLRenderingContextOverloadsImpl, "call_texSubImage2D__1")) {
            return try WebGLRenderingContextOverloadsImpl.call_texSubImage2D__1(instance, target, level, xoffset, yoffset, format, @"type", source);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_texImage2D__1(instance: *runtime.Instance, target: GLenum, level: GLint, internalformat: GLint, format: GLenum, @"type": GLenum, source: TexImageSource) anyerror!void {
        if (comptime @hasDecl(WebGLRenderingContextOverloadsImpl, "call_texImage2D__1")) {
            return try WebGLRenderingContextOverloadsImpl.call_texImage2D__1(instance, target, level, internalformat, format, @"type", source);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_bufferData__1(instance: *runtime.Instance, target: GLenum, data: ?AllowSharedBufferSource, usage: GLenum) anyerror!void {
        if (comptime @hasDecl(WebGLRenderingContextOverloadsImpl, "call_bufferData__1")) {
            return try WebGLRenderingContextOverloadsImpl.call_bufferData__1(instance, target, data, usage);
        } else {
            return error.NotImplemented;
        }
    }

    /// WebIDL overload sets: every overload of each overloaded operation,
    /// in IDL order, for the overload resolution algorithm
    /// (webidl.overload_resolution). The binding is installed for the first
    /// overload and forwards to the one the arguments select.
    pub const overloads = .{
        .{ "texSubImage2D", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_texSubImage2D", .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{ .{ .typed_array = "Int8Array" }, .{ .typed_array = "Int16Array" }, .{ .typed_array = "Int32Array" }, .{ .typed_array = "Uint8Array" }, .{ .typed_array = "Uint16Array" }, .{ .typed_array = "Uint32Array" }, .{ .typed_array = "Uint8ClampedArray" }, .{ .typed_array = "BigInt64Array" }, .{ .typed_array = "BigUint64Array" }, .{ .typed_array = "Float16Array" }, .{ .typed_array = "Float32Array" }, .{ .typed_array = "Float64Array" }, .data_view }, .nullable = true } } },
            .{ .function = "call_texSubImage2D__1", .implemented = @hasDecl(WebGLRenderingContextOverloadsImpl, "call_texSubImage2D__1"), .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{ (if (@hasDecl(@import("interfaces"), "ImageBitmap")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageBitmap.State) } else .other), (if (@hasDecl(@import("interfaces"), "ImageData")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageData.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLImageElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLImageElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLCanvasElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLCanvasElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLVideoElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLVideoElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "OffscreenCanvas")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").OffscreenCanvas.State) } else .other), (if (@hasDecl(@import("interfaces"), "VideoFrame")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").VideoFrame.State) } else .other) } } } },
        } },
        .{ "texImage2D", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_texImage2D", .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{ .{ .typed_array = "Int8Array" }, .{ .typed_array = "Int16Array" }, .{ .typed_array = "Int32Array" }, .{ .typed_array = "Uint8Array" }, .{ .typed_array = "Uint16Array" }, .{ .typed_array = "Uint32Array" }, .{ .typed_array = "Uint8ClampedArray" }, .{ .typed_array = "BigInt64Array" }, .{ .typed_array = "BigUint64Array" }, .{ .typed_array = "Float16Array" }, .{ .typed_array = "Float32Array" }, .{ .typed_array = "Float64Array" }, .data_view }, .nullable = true } } },
            .{ .function = "call_texImage2D__1", .implemented = @hasDecl(WebGLRenderingContextOverloadsImpl, "call_texImage2D__1"), .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{ (if (@hasDecl(@import("interfaces"), "ImageBitmap")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageBitmap.State) } else .other), (if (@hasDecl(@import("interfaces"), "ImageData")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageData.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLImageElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLImageElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLCanvasElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLCanvasElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLVideoElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLVideoElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "OffscreenCanvas")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").OffscreenCanvas.State) } else .other), (if (@hasDecl(@import("interfaces"), "VideoFrame")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").VideoFrame.State) } else .other) } } } },
        } },
        .{ "bufferData", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_bufferData", .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} } } },
            .{ .function = "call_bufferData__1", .implemented = @hasDecl(WebGLRenderingContextOverloadsImpl, "call_bufferData__1"), .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{ .array_buffer, .{ .typed_array = "Int8Array" }, .{ .typed_array = "Int16Array" }, .{ .typed_array = "Int32Array" }, .{ .typed_array = "Uint8Array" }, .{ .typed_array = "Uint16Array" }, .{ .typed_array = "Uint32Array" }, .{ .typed_array = "Uint8ClampedArray" }, .{ .typed_array = "BigInt64Array" }, .{ .typed_array = "BigUint64Array" }, .{ .typed_array = "Float16Array" }, .{ .typed_array = "Float32Array" }, .{ .typed_array = "Float64Array" }, .data_view }, .nullable = true }, .{ .kinds = &.{.numeric} } } },
        } },
    };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_uniformMatrix4fv", 0, "WebGLUniformLocation" },
        .{ "call_uniform4iv", 0, "WebGLUniformLocation" },
        .{ "call_uniformMatrix3fv", 0, "WebGLUniformLocation" },
        .{ "call_uniform4fv", 0, "WebGLUniformLocation" },
        .{ "call_uniform3iv", 0, "WebGLUniformLocation" },
        .{ "call_uniform3fv", 0, "WebGLUniformLocation" },
        .{ "call_uniform1iv", 0, "WebGLUniformLocation" },
        .{ "call_uniformMatrix2fv", 0, "WebGLUniformLocation" },
        .{ "call_uniform2iv", 0, "WebGLUniformLocation" },
        .{ "call_uniform2fv", 0, "WebGLUniformLocation" },
        .{ "call_uniform1fv", 0, "WebGLUniformLocation" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_texSubImage2D = webidl.exposure.overloadSet("WebGLRenderingContextOverloads", "texSubImage2D", .{ false, @hasDecl(WebGLRenderingContextOverloadsImpl, "call_texSubImage2D__1") }),
        .call_uniformMatrix4fv = false, // WebGLRenderingContextOverloadsImpl.call_uniformMatrix4fv is a NotImplemented stub
        .call_compressedTexImage2D = false, // WebGLRenderingContextOverloadsImpl.call_compressedTexImage2D is a NotImplemented stub
        .call_uniform4iv = false, // WebGLRenderingContextOverloadsImpl.call_uniform4iv is a NotImplemented stub
        .call_texImage2D = webidl.exposure.overloadSet("WebGLRenderingContextOverloads", "texImage2D", .{ false, @hasDecl(WebGLRenderingContextOverloadsImpl, "call_texImage2D__1") }),
        .call_uniformMatrix3fv = false, // WebGLRenderingContextOverloadsImpl.call_uniformMatrix3fv is a NotImplemented stub
        .call_bufferData = webidl.exposure.overloadSet("WebGLRenderingContextOverloads", "bufferData", .{ false, @hasDecl(WebGLRenderingContextOverloadsImpl, "call_bufferData__1") }),
        .call_compressedTexSubImage2D = false, // WebGLRenderingContextOverloadsImpl.call_compressedTexSubImage2D is a NotImplemented stub
        .call_readPixels = false, // WebGLRenderingContextOverloadsImpl.call_readPixels is a NotImplemented stub
        .call_bufferSubData = false, // WebGLRenderingContextOverloadsImpl.call_bufferSubData is a NotImplemented stub
        .call_uniform4fv = false, // WebGLRenderingContextOverloadsImpl.call_uniform4fv is a NotImplemented stub
        .call_uniform3iv = false, // WebGLRenderingContextOverloadsImpl.call_uniform3iv is a NotImplemented stub
        .call_uniform3fv = false, // WebGLRenderingContextOverloadsImpl.call_uniform3fv is a NotImplemented stub
        .call_uniform1iv = false, // WebGLRenderingContextOverloadsImpl.call_uniform1iv is a NotImplemented stub
        .call_uniformMatrix2fv = false, // WebGLRenderingContextOverloadsImpl.call_uniformMatrix2fv is a NotImplemented stub
        .call_uniform2iv = false, // WebGLRenderingContextOverloadsImpl.call_uniform2iv is a NotImplemented stub
        .call_uniform2fv = false, // WebGLRenderingContextOverloadsImpl.call_uniform2fv is a NotImplemented stub
        .call_uniform1fv = false, // WebGLRenderingContextOverloadsImpl.call_uniform1fv is a NotImplemented stub
    };
};
