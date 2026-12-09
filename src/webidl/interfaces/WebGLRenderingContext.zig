//! Generated from: webgl1.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const WebGLRenderingContextImpl = @import("impls").WebGLRenderingContext;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const WebGLRenderingContextBase = @import("mixins").WebGLRenderingContextBase;
const WebGLRenderingContextOverloads = @import("mixins").WebGLRenderingContextOverloads;
const WebGLActiveInfo = @import("interfaces").WebGLActiveInfo;
const GLboolean = @import("typedefs").GLboolean;
const GLint = @import("typedefs").GLint;
const ArrayBufferView = @import("typedefs").ArrayBufferView;
const GLenum = @import("typedefs").GLenum;
const WebGLFramebuffer = @import("interfaces").WebGLFramebuffer;
const GLsizeiptr = @import("typedefs").GLsizeiptr;
const GLintptr = @import("typedefs").GLintptr;
const WebGLProgram = @import("interfaces").WebGLProgram;
const WebGLBuffer = @import("interfaces").WebGLBuffer;
const PredefinedColorSpace = @import("enums").PredefinedColorSpace;
const WebGLTexture = @import("interfaces").WebGLTexture;
const AllowSharedBufferSource = @import("typedefs").AllowSharedBufferSource;
const Int32List = @import("typedefs").Int32List;
const WebGLShaderPrecisionFormat = @import("interfaces").WebGLShaderPrecisionFormat;
const GLfloat = @import("typedefs").GLfloat;
const HTMLCanvasElementOrOffscreenCanvas = @import("typedefs").HTMLCanvasElementOrOffscreenCanvas;
const WebGLRenderbuffer = @import("interfaces").WebGLRenderbuffer;
const WebGLContextAttributes = @import("dictionaries").WebGLContextAttributes;
const GLbitfield = @import("typedefs").GLbitfield;
const Float32List = @import("typedefs").Float32List;
const TexImageSource = @import("typedefs").TexImageSource;
const GLuint = @import("typedefs").GLuint;
const WebGLShader = @import("interfaces").WebGLShader;
const GLclampf = @import("typedefs").GLclampf;
const GLsizei = @import("typedefs").GLsizei;
const WebGLUniformLocation = @import("interfaces").WebGLUniformLocation;
const DOMString = @import("typedefs").DOMString;

pub const WebGLRenderingContext = struct {
    pub const Meta = struct {
        pub const name = "WebGLRenderingContext";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{
            WebGLRenderingContextBase,
            WebGLRenderingContextOverloads,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("WebGLRenderingContext", implemented, .{
            .{ "canvas", "get_canvas", null },
            .{ "drawingBufferWidth", "get_drawingBufferWidth", null },
            .{ "drawingBufferHeight", "get_drawingBufferHeight", null },
            .{ "drawingBufferFormat", "get_drawingBufferFormat", null },
            .{ "drawingBufferColorSpace", "get_drawingBufferColorSpace", "set_drawingBufferColorSpace" },
            .{ "unpackColorSpace", "get_unpackColorSpace", "set_unpackColorSpace" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getContextAttributes", "call_getContextAttributes", 0 },
            .{ "isContextLost", "call_isContextLost", 0 },
            .{ "getSupportedExtensions", "call_getSupportedExtensions", 0 },
            .{ "getExtension", "call_getExtension", 1 },
            .{ "drawingBufferStorage", "call_drawingBufferStorage", 3 },
            .{ "activeTexture", "call_activeTexture", 1 },
            .{ "attachShader", "call_attachShader", 2 },
            .{ "bindAttribLocation", "call_bindAttribLocation", 3 },
            .{ "bindBuffer", "call_bindBuffer", 2 },
            .{ "bindFramebuffer", "call_bindFramebuffer", 2 },
            .{ "bindRenderbuffer", "call_bindRenderbuffer", 2 },
            .{ "bindTexture", "call_bindTexture", 2 },
            .{ "blendColor", "call_blendColor", 4 },
            .{ "blendEquation", "call_blendEquation", 1 },
            .{ "blendEquationSeparate", "call_blendEquationSeparate", 2 },
            .{ "blendFunc", "call_blendFunc", 2 },
            .{ "blendFuncSeparate", "call_blendFuncSeparate", 4 },
            .{ "checkFramebufferStatus", "call_checkFramebufferStatus", 1 },
            .{ "clear", "call_clear", 1 },
            .{ "clearColor", "call_clearColor", 4 },
            .{ "clearDepth", "call_clearDepth", 1 },
            .{ "clearStencil", "call_clearStencil", 1 },
            .{ "colorMask", "call_colorMask", 4 },
            .{ "compileShader", "call_compileShader", 1 },
            .{ "copyTexImage2D", "call_copyTexImage2D", 8 },
            .{ "copyTexSubImage2D", "call_copyTexSubImage2D", 8 },
            .{ "createBuffer", "call_createBuffer", 0 },
            .{ "createFramebuffer", "call_createFramebuffer", 0 },
            .{ "createProgram", "call_createProgram", 0 },
            .{ "createRenderbuffer", "call_createRenderbuffer", 0 },
            .{ "createShader", "call_createShader", 1 },
            .{ "createTexture", "call_createTexture", 0 },
            .{ "cullFace", "call_cullFace", 1 },
            .{ "deleteBuffer", "call_deleteBuffer", 1 },
            .{ "deleteFramebuffer", "call_deleteFramebuffer", 1 },
            .{ "deleteProgram", "call_deleteProgram", 1 },
            .{ "deleteRenderbuffer", "call_deleteRenderbuffer", 1 },
            .{ "deleteShader", "call_deleteShader", 1 },
            .{ "deleteTexture", "call_deleteTexture", 1 },
            .{ "depthFunc", "call_depthFunc", 1 },
            .{ "depthMask", "call_depthMask", 1 },
            .{ "depthRange", "call_depthRange", 2 },
            .{ "detachShader", "call_detachShader", 2 },
            .{ "disable", "call_disable", 1 },
            .{ "disableVertexAttribArray", "call_disableVertexAttribArray", 1 },
            .{ "drawArrays", "call_drawArrays", 3 },
            .{ "drawElements", "call_drawElements", 4 },
            .{ "enable", "call_enable", 1 },
            .{ "enableVertexAttribArray", "call_enableVertexAttribArray", 1 },
            .{ "finish", "call_finish", 0 },
            .{ "flush", "call_flush", 0 },
            .{ "framebufferRenderbuffer", "call_framebufferRenderbuffer", 4 },
            .{ "framebufferTexture2D", "call_framebufferTexture2D", 5 },
            .{ "frontFace", "call_frontFace", 1 },
            .{ "generateMipmap", "call_generateMipmap", 1 },
            .{ "getActiveAttrib", "call_getActiveAttrib", 2 },
            .{ "getActiveUniform", "call_getActiveUniform", 2 },
            .{ "getAttachedShaders", "call_getAttachedShaders", 1 },
            .{ "getAttribLocation", "call_getAttribLocation", 2 },
            .{ "getBufferParameter", "call_getBufferParameter", 2 },
            .{ "getParameter", "call_getParameter", 1 },
            .{ "getError", "call_getError", 0 },
            .{ "getFramebufferAttachmentParameter", "call_getFramebufferAttachmentParameter", 3 },
            .{ "getProgramParameter", "call_getProgramParameter", 2 },
            .{ "getProgramInfoLog", "call_getProgramInfoLog", 1 },
            .{ "getRenderbufferParameter", "call_getRenderbufferParameter", 2 },
            .{ "getShaderParameter", "call_getShaderParameter", 2 },
            .{ "getShaderPrecisionFormat", "call_getShaderPrecisionFormat", 2 },
            .{ "getShaderInfoLog", "call_getShaderInfoLog", 1 },
            .{ "getShaderSource", "call_getShaderSource", 1 },
            .{ "getTexParameter", "call_getTexParameter", 2 },
            .{ "getUniform", "call_getUniform", 2 },
            .{ "getUniformLocation", "call_getUniformLocation", 2 },
            .{ "getVertexAttrib", "call_getVertexAttrib", 2 },
            .{ "getVertexAttribOffset", "call_getVertexAttribOffset", 2 },
            .{ "hint", "call_hint", 2 },
            .{ "isBuffer", "call_isBuffer", 1 },
            .{ "isEnabled", "call_isEnabled", 1 },
            .{ "isFramebuffer", "call_isFramebuffer", 1 },
            .{ "isProgram", "call_isProgram", 1 },
            .{ "isRenderbuffer", "call_isRenderbuffer", 1 },
            .{ "isShader", "call_isShader", 1 },
            .{ "isTexture", "call_isTexture", 1 },
            .{ "lineWidth", "call_lineWidth", 1 },
            .{ "linkProgram", "call_linkProgram", 1 },
            .{ "pixelStorei", "call_pixelStorei", 2 },
            .{ "polygonOffset", "call_polygonOffset", 2 },
            .{ "renderbufferStorage", "call_renderbufferStorage", 4 },
            .{ "sampleCoverage", "call_sampleCoverage", 2 },
            .{ "scissor", "call_scissor", 4 },
            .{ "shaderSource", "call_shaderSource", 2 },
            .{ "stencilFunc", "call_stencilFunc", 3 },
            .{ "stencilFuncSeparate", "call_stencilFuncSeparate", 4 },
            .{ "stencilMask", "call_stencilMask", 1 },
            .{ "stencilMaskSeparate", "call_stencilMaskSeparate", 2 },
            .{ "stencilOp", "call_stencilOp", 3 },
            .{ "stencilOpSeparate", "call_stencilOpSeparate", 4 },
            .{ "texParameterf", "call_texParameterf", 3 },
            .{ "texParameteri", "call_texParameteri", 3 },
            .{ "uniform1f", "call_uniform1f", 2 },
            .{ "uniform2f", "call_uniform2f", 3 },
            .{ "uniform3f", "call_uniform3f", 4 },
            .{ "uniform4f", "call_uniform4f", 5 },
            .{ "uniform1i", "call_uniform1i", 2 },
            .{ "uniform2i", "call_uniform2i", 3 },
            .{ "uniform3i", "call_uniform3i", 4 },
            .{ "uniform4i", "call_uniform4i", 5 },
            .{ "useProgram", "call_useProgram", 1 },
            .{ "validateProgram", "call_validateProgram", 1 },
            .{ "vertexAttrib1f", "call_vertexAttrib1f", 2 },
            .{ "vertexAttrib2f", "call_vertexAttrib2f", 3 },
            .{ "vertexAttrib3f", "call_vertexAttrib3f", 4 },
            .{ "vertexAttrib4f", "call_vertexAttrib4f", 5 },
            .{ "vertexAttrib1fv", "call_vertexAttrib1fv", 2 },
            .{ "vertexAttrib2fv", "call_vertexAttrib2fv", 2 },
            .{ "vertexAttrib3fv", "call_vertexAttrib3fv", 2 },
            .{ "vertexAttrib4fv", "call_vertexAttrib4fv", 2 },
            .{ "vertexAttribPointer", "call_vertexAttribPointer", 6 },
            .{ "viewport", "call_viewport", 4 },
            .{ "makeXRCompatible", "call_makeXRCompatible", 0 },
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

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "DEPTH_BUFFER_BIT", "get_DEPTH_BUFFER_BIT" },
            .{ "STENCIL_BUFFER_BIT", "get_STENCIL_BUFFER_BIT" },
            .{ "COLOR_BUFFER_BIT", "get_COLOR_BUFFER_BIT" },
            .{ "POINTS", "get_POINTS" },
            .{ "LINES", "get_LINES" },
            .{ "LINE_LOOP", "get_LINE_LOOP" },
            .{ "LINE_STRIP", "get_LINE_STRIP" },
            .{ "TRIANGLES", "get_TRIANGLES" },
            .{ "TRIANGLE_STRIP", "get_TRIANGLE_STRIP" },
            .{ "TRIANGLE_FAN", "get_TRIANGLE_FAN" },
            .{ "ZERO", "get_ZERO" },
            .{ "ONE", "get_ONE" },
            .{ "SRC_COLOR", "get_SRC_COLOR" },
            .{ "ONE_MINUS_SRC_COLOR", "get_ONE_MINUS_SRC_COLOR" },
            .{ "SRC_ALPHA", "get_SRC_ALPHA" },
            .{ "ONE_MINUS_SRC_ALPHA", "get_ONE_MINUS_SRC_ALPHA" },
            .{ "DST_ALPHA", "get_DST_ALPHA" },
            .{ "ONE_MINUS_DST_ALPHA", "get_ONE_MINUS_DST_ALPHA" },
            .{ "DST_COLOR", "get_DST_COLOR" },
            .{ "ONE_MINUS_DST_COLOR", "get_ONE_MINUS_DST_COLOR" },
            .{ "SRC_ALPHA_SATURATE", "get_SRC_ALPHA_SATURATE" },
            .{ "FUNC_ADD", "get_FUNC_ADD" },
            .{ "BLEND_EQUATION", "get_BLEND_EQUATION" },
            .{ "BLEND_EQUATION_RGB", "get_BLEND_EQUATION_RGB" },
            .{ "BLEND_EQUATION_ALPHA", "get_BLEND_EQUATION_ALPHA" },
            .{ "FUNC_SUBTRACT", "get_FUNC_SUBTRACT" },
            .{ "FUNC_REVERSE_SUBTRACT", "get_FUNC_REVERSE_SUBTRACT" },
            .{ "BLEND_DST_RGB", "get_BLEND_DST_RGB" },
            .{ "BLEND_SRC_RGB", "get_BLEND_SRC_RGB" },
            .{ "BLEND_DST_ALPHA", "get_BLEND_DST_ALPHA" },
            .{ "BLEND_SRC_ALPHA", "get_BLEND_SRC_ALPHA" },
            .{ "CONSTANT_COLOR", "get_CONSTANT_COLOR" },
            .{ "ONE_MINUS_CONSTANT_COLOR", "get_ONE_MINUS_CONSTANT_COLOR" },
            .{ "CONSTANT_ALPHA", "get_CONSTANT_ALPHA" },
            .{ "ONE_MINUS_CONSTANT_ALPHA", "get_ONE_MINUS_CONSTANT_ALPHA" },
            .{ "BLEND_COLOR", "get_BLEND_COLOR" },
            .{ "ARRAY_BUFFER", "get_ARRAY_BUFFER" },
            .{ "ELEMENT_ARRAY_BUFFER", "get_ELEMENT_ARRAY_BUFFER" },
            .{ "ARRAY_BUFFER_BINDING", "get_ARRAY_BUFFER_BINDING" },
            .{ "ELEMENT_ARRAY_BUFFER_BINDING", "get_ELEMENT_ARRAY_BUFFER_BINDING" },
            .{ "STREAM_DRAW", "get_STREAM_DRAW" },
            .{ "STATIC_DRAW", "get_STATIC_DRAW" },
            .{ "DYNAMIC_DRAW", "get_DYNAMIC_DRAW" },
            .{ "BUFFER_SIZE", "get_BUFFER_SIZE" },
            .{ "BUFFER_USAGE", "get_BUFFER_USAGE" },
            .{ "CURRENT_VERTEX_ATTRIB", "get_CURRENT_VERTEX_ATTRIB" },
            .{ "FRONT", "get_FRONT" },
            .{ "BACK", "get_BACK" },
            .{ "FRONT_AND_BACK", "get_FRONT_AND_BACK" },
            .{ "CULL_FACE", "get_CULL_FACE" },
            .{ "BLEND", "get_BLEND" },
            .{ "DITHER", "get_DITHER" },
            .{ "STENCIL_TEST", "get_STENCIL_TEST" },
            .{ "DEPTH_TEST", "get_DEPTH_TEST" },
            .{ "SCISSOR_TEST", "get_SCISSOR_TEST" },
            .{ "POLYGON_OFFSET_FILL", "get_POLYGON_OFFSET_FILL" },
            .{ "SAMPLE_ALPHA_TO_COVERAGE", "get_SAMPLE_ALPHA_TO_COVERAGE" },
            .{ "SAMPLE_COVERAGE", "get_SAMPLE_COVERAGE" },
            .{ "NO_ERROR", "get_NO_ERROR" },
            .{ "INVALID_ENUM", "get_INVALID_ENUM" },
            .{ "INVALID_VALUE", "get_INVALID_VALUE" },
            .{ "INVALID_OPERATION", "get_INVALID_OPERATION" },
            .{ "OUT_OF_MEMORY", "get_OUT_OF_MEMORY" },
            .{ "CW", "get_CW" },
            .{ "CCW", "get_CCW" },
            .{ "LINE_WIDTH", "get_LINE_WIDTH" },
            .{ "ALIASED_POINT_SIZE_RANGE", "get_ALIASED_POINT_SIZE_RANGE" },
            .{ "ALIASED_LINE_WIDTH_RANGE", "get_ALIASED_LINE_WIDTH_RANGE" },
            .{ "CULL_FACE_MODE", "get_CULL_FACE_MODE" },
            .{ "FRONT_FACE", "get_FRONT_FACE" },
            .{ "DEPTH_RANGE", "get_DEPTH_RANGE" },
            .{ "DEPTH_WRITEMASK", "get_DEPTH_WRITEMASK" },
            .{ "DEPTH_CLEAR_VALUE", "get_DEPTH_CLEAR_VALUE" },
            .{ "DEPTH_FUNC", "get_DEPTH_FUNC" },
            .{ "STENCIL_CLEAR_VALUE", "get_STENCIL_CLEAR_VALUE" },
            .{ "STENCIL_FUNC", "get_STENCIL_FUNC" },
            .{ "STENCIL_FAIL", "get_STENCIL_FAIL" },
            .{ "STENCIL_PASS_DEPTH_FAIL", "get_STENCIL_PASS_DEPTH_FAIL" },
            .{ "STENCIL_PASS_DEPTH_PASS", "get_STENCIL_PASS_DEPTH_PASS" },
            .{ "STENCIL_REF", "get_STENCIL_REF" },
            .{ "STENCIL_VALUE_MASK", "get_STENCIL_VALUE_MASK" },
            .{ "STENCIL_WRITEMASK", "get_STENCIL_WRITEMASK" },
            .{ "STENCIL_BACK_FUNC", "get_STENCIL_BACK_FUNC" },
            .{ "STENCIL_BACK_FAIL", "get_STENCIL_BACK_FAIL" },
            .{ "STENCIL_BACK_PASS_DEPTH_FAIL", "get_STENCIL_BACK_PASS_DEPTH_FAIL" },
            .{ "STENCIL_BACK_PASS_DEPTH_PASS", "get_STENCIL_BACK_PASS_DEPTH_PASS" },
            .{ "STENCIL_BACK_REF", "get_STENCIL_BACK_REF" },
            .{ "STENCIL_BACK_VALUE_MASK", "get_STENCIL_BACK_VALUE_MASK" },
            .{ "STENCIL_BACK_WRITEMASK", "get_STENCIL_BACK_WRITEMASK" },
            .{ "VIEWPORT", "get_VIEWPORT" },
            .{ "SCISSOR_BOX", "get_SCISSOR_BOX" },
            .{ "COLOR_CLEAR_VALUE", "get_COLOR_CLEAR_VALUE" },
            .{ "COLOR_WRITEMASK", "get_COLOR_WRITEMASK" },
            .{ "UNPACK_ALIGNMENT", "get_UNPACK_ALIGNMENT" },
            .{ "PACK_ALIGNMENT", "get_PACK_ALIGNMENT" },
            .{ "MAX_TEXTURE_SIZE", "get_MAX_TEXTURE_SIZE" },
            .{ "MAX_VIEWPORT_DIMS", "get_MAX_VIEWPORT_DIMS" },
            .{ "SUBPIXEL_BITS", "get_SUBPIXEL_BITS" },
            .{ "RED_BITS", "get_RED_BITS" },
            .{ "GREEN_BITS", "get_GREEN_BITS" },
            .{ "BLUE_BITS", "get_BLUE_BITS" },
            .{ "ALPHA_BITS", "get_ALPHA_BITS" },
            .{ "DEPTH_BITS", "get_DEPTH_BITS" },
            .{ "STENCIL_BITS", "get_STENCIL_BITS" },
            .{ "POLYGON_OFFSET_UNITS", "get_POLYGON_OFFSET_UNITS" },
            .{ "POLYGON_OFFSET_FACTOR", "get_POLYGON_OFFSET_FACTOR" },
            .{ "TEXTURE_BINDING_2D", "get_TEXTURE_BINDING_2D" },
            .{ "SAMPLE_BUFFERS", "get_SAMPLE_BUFFERS" },
            .{ "SAMPLES", "get_SAMPLES" },
            .{ "SAMPLE_COVERAGE_VALUE", "get_SAMPLE_COVERAGE_VALUE" },
            .{ "SAMPLE_COVERAGE_INVERT", "get_SAMPLE_COVERAGE_INVERT" },
            .{ "COMPRESSED_TEXTURE_FORMATS", "get_COMPRESSED_TEXTURE_FORMATS" },
            .{ "DONT_CARE", "get_DONT_CARE" },
            .{ "FASTEST", "get_FASTEST" },
            .{ "NICEST", "get_NICEST" },
            .{ "GENERATE_MIPMAP_HINT", "get_GENERATE_MIPMAP_HINT" },
            .{ "BYTE", "get_BYTE" },
            .{ "UNSIGNED_BYTE", "get_UNSIGNED_BYTE" },
            .{ "SHORT", "get_SHORT" },
            .{ "UNSIGNED_SHORT", "get_UNSIGNED_SHORT" },
            .{ "INT", "get_INT" },
            .{ "UNSIGNED_INT", "get_UNSIGNED_INT" },
            .{ "FLOAT", "get_FLOAT" },
            .{ "DEPTH_COMPONENT", "get_DEPTH_COMPONENT" },
            .{ "ALPHA", "get_ALPHA" },
            .{ "RGB", "get_RGB" },
            .{ "RGBA", "get_RGBA" },
            .{ "LUMINANCE", "get_LUMINANCE" },
            .{ "LUMINANCE_ALPHA", "get_LUMINANCE_ALPHA" },
            .{ "UNSIGNED_SHORT_4_4_4_4", "get_UNSIGNED_SHORT_4_4_4_4" },
            .{ "UNSIGNED_SHORT_5_5_5_1", "get_UNSIGNED_SHORT_5_5_5_1" },
            .{ "UNSIGNED_SHORT_5_6_5", "get_UNSIGNED_SHORT_5_6_5" },
            .{ "FRAGMENT_SHADER", "get_FRAGMENT_SHADER" },
            .{ "VERTEX_SHADER", "get_VERTEX_SHADER" },
            .{ "MAX_VERTEX_ATTRIBS", "get_MAX_VERTEX_ATTRIBS" },
            .{ "MAX_VERTEX_UNIFORM_VECTORS", "get_MAX_VERTEX_UNIFORM_VECTORS" },
            .{ "MAX_VARYING_VECTORS", "get_MAX_VARYING_VECTORS" },
            .{ "MAX_COMBINED_TEXTURE_IMAGE_UNITS", "get_MAX_COMBINED_TEXTURE_IMAGE_UNITS" },
            .{ "MAX_VERTEX_TEXTURE_IMAGE_UNITS", "get_MAX_VERTEX_TEXTURE_IMAGE_UNITS" },
            .{ "MAX_TEXTURE_IMAGE_UNITS", "get_MAX_TEXTURE_IMAGE_UNITS" },
            .{ "MAX_FRAGMENT_UNIFORM_VECTORS", "get_MAX_FRAGMENT_UNIFORM_VECTORS" },
            .{ "SHADER_TYPE", "get_SHADER_TYPE" },
            .{ "DELETE_STATUS", "get_DELETE_STATUS" },
            .{ "LINK_STATUS", "get_LINK_STATUS" },
            .{ "VALIDATE_STATUS", "get_VALIDATE_STATUS" },
            .{ "ATTACHED_SHADERS", "get_ATTACHED_SHADERS" },
            .{ "ACTIVE_UNIFORMS", "get_ACTIVE_UNIFORMS" },
            .{ "ACTIVE_ATTRIBUTES", "get_ACTIVE_ATTRIBUTES" },
            .{ "SHADING_LANGUAGE_VERSION", "get_SHADING_LANGUAGE_VERSION" },
            .{ "CURRENT_PROGRAM", "get_CURRENT_PROGRAM" },
            .{ "NEVER", "get_NEVER" },
            .{ "LESS", "get_LESS" },
            .{ "EQUAL", "get_EQUAL" },
            .{ "LEQUAL", "get_LEQUAL" },
            .{ "GREATER", "get_GREATER" },
            .{ "NOTEQUAL", "get_NOTEQUAL" },
            .{ "GEQUAL", "get_GEQUAL" },
            .{ "ALWAYS", "get_ALWAYS" },
            .{ "KEEP", "get_KEEP" },
            .{ "REPLACE", "get_REPLACE" },
            .{ "INCR", "get_INCR" },
            .{ "DECR", "get_DECR" },
            .{ "INVERT", "get_INVERT" },
            .{ "INCR_WRAP", "get_INCR_WRAP" },
            .{ "DECR_WRAP", "get_DECR_WRAP" },
            .{ "VENDOR", "get_VENDOR" },
            .{ "RENDERER", "get_RENDERER" },
            .{ "VERSION", "get_VERSION" },
            .{ "NEAREST", "get_NEAREST" },
            .{ "LINEAR", "get_LINEAR" },
            .{ "NEAREST_MIPMAP_NEAREST", "get_NEAREST_MIPMAP_NEAREST" },
            .{ "LINEAR_MIPMAP_NEAREST", "get_LINEAR_MIPMAP_NEAREST" },
            .{ "NEAREST_MIPMAP_LINEAR", "get_NEAREST_MIPMAP_LINEAR" },
            .{ "LINEAR_MIPMAP_LINEAR", "get_LINEAR_MIPMAP_LINEAR" },
            .{ "TEXTURE_MAG_FILTER", "get_TEXTURE_MAG_FILTER" },
            .{ "TEXTURE_MIN_FILTER", "get_TEXTURE_MIN_FILTER" },
            .{ "TEXTURE_WRAP_S", "get_TEXTURE_WRAP_S" },
            .{ "TEXTURE_WRAP_T", "get_TEXTURE_WRAP_T" },
            .{ "TEXTURE_2D", "get_TEXTURE_2D" },
            .{ "TEXTURE", "get_TEXTURE" },
            .{ "TEXTURE_CUBE_MAP", "get_TEXTURE_CUBE_MAP" },
            .{ "TEXTURE_BINDING_CUBE_MAP", "get_TEXTURE_BINDING_CUBE_MAP" },
            .{ "TEXTURE_CUBE_MAP_POSITIVE_X", "get_TEXTURE_CUBE_MAP_POSITIVE_X" },
            .{ "TEXTURE_CUBE_MAP_NEGATIVE_X", "get_TEXTURE_CUBE_MAP_NEGATIVE_X" },
            .{ "TEXTURE_CUBE_MAP_POSITIVE_Y", "get_TEXTURE_CUBE_MAP_POSITIVE_Y" },
            .{ "TEXTURE_CUBE_MAP_NEGATIVE_Y", "get_TEXTURE_CUBE_MAP_NEGATIVE_Y" },
            .{ "TEXTURE_CUBE_MAP_POSITIVE_Z", "get_TEXTURE_CUBE_MAP_POSITIVE_Z" },
            .{ "TEXTURE_CUBE_MAP_NEGATIVE_Z", "get_TEXTURE_CUBE_MAP_NEGATIVE_Z" },
            .{ "MAX_CUBE_MAP_TEXTURE_SIZE", "get_MAX_CUBE_MAP_TEXTURE_SIZE" },
            .{ "TEXTURE0", "get_TEXTURE0" },
            .{ "TEXTURE1", "get_TEXTURE1" },
            .{ "TEXTURE2", "get_TEXTURE2" },
            .{ "TEXTURE3", "get_TEXTURE3" },
            .{ "TEXTURE4", "get_TEXTURE4" },
            .{ "TEXTURE5", "get_TEXTURE5" },
            .{ "TEXTURE6", "get_TEXTURE6" },
            .{ "TEXTURE7", "get_TEXTURE7" },
            .{ "TEXTURE8", "get_TEXTURE8" },
            .{ "TEXTURE9", "get_TEXTURE9" },
            .{ "TEXTURE10", "get_TEXTURE10" },
            .{ "TEXTURE11", "get_TEXTURE11" },
            .{ "TEXTURE12", "get_TEXTURE12" },
            .{ "TEXTURE13", "get_TEXTURE13" },
            .{ "TEXTURE14", "get_TEXTURE14" },
            .{ "TEXTURE15", "get_TEXTURE15" },
            .{ "TEXTURE16", "get_TEXTURE16" },
            .{ "TEXTURE17", "get_TEXTURE17" },
            .{ "TEXTURE18", "get_TEXTURE18" },
            .{ "TEXTURE19", "get_TEXTURE19" },
            .{ "TEXTURE20", "get_TEXTURE20" },
            .{ "TEXTURE21", "get_TEXTURE21" },
            .{ "TEXTURE22", "get_TEXTURE22" },
            .{ "TEXTURE23", "get_TEXTURE23" },
            .{ "TEXTURE24", "get_TEXTURE24" },
            .{ "TEXTURE25", "get_TEXTURE25" },
            .{ "TEXTURE26", "get_TEXTURE26" },
            .{ "TEXTURE27", "get_TEXTURE27" },
            .{ "TEXTURE28", "get_TEXTURE28" },
            .{ "TEXTURE29", "get_TEXTURE29" },
            .{ "TEXTURE30", "get_TEXTURE30" },
            .{ "TEXTURE31", "get_TEXTURE31" },
            .{ "ACTIVE_TEXTURE", "get_ACTIVE_TEXTURE" },
            .{ "REPEAT", "get_REPEAT" },
            .{ "CLAMP_TO_EDGE", "get_CLAMP_TO_EDGE" },
            .{ "MIRRORED_REPEAT", "get_MIRRORED_REPEAT" },
            .{ "FLOAT_VEC2", "get_FLOAT_VEC2" },
            .{ "FLOAT_VEC3", "get_FLOAT_VEC3" },
            .{ "FLOAT_VEC4", "get_FLOAT_VEC4" },
            .{ "INT_VEC2", "get_INT_VEC2" },
            .{ "INT_VEC3", "get_INT_VEC3" },
            .{ "INT_VEC4", "get_INT_VEC4" },
            .{ "BOOL", "get_BOOL" },
            .{ "BOOL_VEC2", "get_BOOL_VEC2" },
            .{ "BOOL_VEC3", "get_BOOL_VEC3" },
            .{ "BOOL_VEC4", "get_BOOL_VEC4" },
            .{ "FLOAT_MAT2", "get_FLOAT_MAT2" },
            .{ "FLOAT_MAT3", "get_FLOAT_MAT3" },
            .{ "FLOAT_MAT4", "get_FLOAT_MAT4" },
            .{ "SAMPLER_2D", "get_SAMPLER_2D" },
            .{ "SAMPLER_CUBE", "get_SAMPLER_CUBE" },
            .{ "VERTEX_ATTRIB_ARRAY_ENABLED", "get_VERTEX_ATTRIB_ARRAY_ENABLED" },
            .{ "VERTEX_ATTRIB_ARRAY_SIZE", "get_VERTEX_ATTRIB_ARRAY_SIZE" },
            .{ "VERTEX_ATTRIB_ARRAY_STRIDE", "get_VERTEX_ATTRIB_ARRAY_STRIDE" },
            .{ "VERTEX_ATTRIB_ARRAY_TYPE", "get_VERTEX_ATTRIB_ARRAY_TYPE" },
            .{ "VERTEX_ATTRIB_ARRAY_NORMALIZED", "get_VERTEX_ATTRIB_ARRAY_NORMALIZED" },
            .{ "VERTEX_ATTRIB_ARRAY_POINTER", "get_VERTEX_ATTRIB_ARRAY_POINTER" },
            .{ "VERTEX_ATTRIB_ARRAY_BUFFER_BINDING", "get_VERTEX_ATTRIB_ARRAY_BUFFER_BINDING" },
            .{ "IMPLEMENTATION_COLOR_READ_TYPE", "get_IMPLEMENTATION_COLOR_READ_TYPE" },
            .{ "IMPLEMENTATION_COLOR_READ_FORMAT", "get_IMPLEMENTATION_COLOR_READ_FORMAT" },
            .{ "COMPILE_STATUS", "get_COMPILE_STATUS" },
            .{ "LOW_FLOAT", "get_LOW_FLOAT" },
            .{ "MEDIUM_FLOAT", "get_MEDIUM_FLOAT" },
            .{ "HIGH_FLOAT", "get_HIGH_FLOAT" },
            .{ "LOW_INT", "get_LOW_INT" },
            .{ "MEDIUM_INT", "get_MEDIUM_INT" },
            .{ "HIGH_INT", "get_HIGH_INT" },
            .{ "FRAMEBUFFER", "get_FRAMEBUFFER" },
            .{ "RENDERBUFFER", "get_RENDERBUFFER" },
            .{ "RGBA4", "get_RGBA4" },
            .{ "RGB5_A1", "get_RGB5_A1" },
            .{ "RGBA8", "get_RGBA8" },
            .{ "RGB565", "get_RGB565" },
            .{ "DEPTH_COMPONENT16", "get_DEPTH_COMPONENT16" },
            .{ "STENCIL_INDEX8", "get_STENCIL_INDEX8" },
            .{ "DEPTH_STENCIL", "get_DEPTH_STENCIL" },
            .{ "RENDERBUFFER_WIDTH", "get_RENDERBUFFER_WIDTH" },
            .{ "RENDERBUFFER_HEIGHT", "get_RENDERBUFFER_HEIGHT" },
            .{ "RENDERBUFFER_INTERNAL_FORMAT", "get_RENDERBUFFER_INTERNAL_FORMAT" },
            .{ "RENDERBUFFER_RED_SIZE", "get_RENDERBUFFER_RED_SIZE" },
            .{ "RENDERBUFFER_GREEN_SIZE", "get_RENDERBUFFER_GREEN_SIZE" },
            .{ "RENDERBUFFER_BLUE_SIZE", "get_RENDERBUFFER_BLUE_SIZE" },
            .{ "RENDERBUFFER_ALPHA_SIZE", "get_RENDERBUFFER_ALPHA_SIZE" },
            .{ "RENDERBUFFER_DEPTH_SIZE", "get_RENDERBUFFER_DEPTH_SIZE" },
            .{ "RENDERBUFFER_STENCIL_SIZE", "get_RENDERBUFFER_STENCIL_SIZE" },
            .{ "FRAMEBUFFER_ATTACHMENT_OBJECT_TYPE", "get_FRAMEBUFFER_ATTACHMENT_OBJECT_TYPE" },
            .{ "FRAMEBUFFER_ATTACHMENT_OBJECT_NAME", "get_FRAMEBUFFER_ATTACHMENT_OBJECT_NAME" },
            .{ "FRAMEBUFFER_ATTACHMENT_TEXTURE_LEVEL", "get_FRAMEBUFFER_ATTACHMENT_TEXTURE_LEVEL" },
            .{ "FRAMEBUFFER_ATTACHMENT_TEXTURE_CUBE_MAP_FACE", "get_FRAMEBUFFER_ATTACHMENT_TEXTURE_CUBE_MAP_FACE" },
            .{ "COLOR_ATTACHMENT0", "get_COLOR_ATTACHMENT0" },
            .{ "DEPTH_ATTACHMENT", "get_DEPTH_ATTACHMENT" },
            .{ "STENCIL_ATTACHMENT", "get_STENCIL_ATTACHMENT" },
            .{ "DEPTH_STENCIL_ATTACHMENT", "get_DEPTH_STENCIL_ATTACHMENT" },
            .{ "NONE", "get_NONE" },
            .{ "FRAMEBUFFER_COMPLETE", "get_FRAMEBUFFER_COMPLETE" },
            .{ "FRAMEBUFFER_INCOMPLETE_ATTACHMENT", "get_FRAMEBUFFER_INCOMPLETE_ATTACHMENT" },
            .{ "FRAMEBUFFER_INCOMPLETE_MISSING_ATTACHMENT", "get_FRAMEBUFFER_INCOMPLETE_MISSING_ATTACHMENT" },
            .{ "FRAMEBUFFER_INCOMPLETE_DIMENSIONS", "get_FRAMEBUFFER_INCOMPLETE_DIMENSIONS" },
            .{ "FRAMEBUFFER_UNSUPPORTED", "get_FRAMEBUFFER_UNSUPPORTED" },
            .{ "FRAMEBUFFER_BINDING", "get_FRAMEBUFFER_BINDING" },
            .{ "RENDERBUFFER_BINDING", "get_RENDERBUFFER_BINDING" },
            .{ "MAX_RENDERBUFFER_SIZE", "get_MAX_RENDERBUFFER_SIZE" },
            .{ "INVALID_FRAMEBUFFER_OPERATION", "get_INVALID_FRAMEBUFFER_OPERATION" },
            .{ "UNPACK_FLIP_Y_WEBGL", "get_UNPACK_FLIP_Y_WEBGL" },
            .{ "UNPACK_PREMULTIPLY_ALPHA_WEBGL", "get_UNPACK_PREMULTIPLY_ALPHA_WEBGL" },
            .{ "CONTEXT_LOST_WEBGL", "get_CONTEXT_LOST_WEBGL" },
            .{ "UNPACK_COLORSPACE_CONVERSION_WEBGL", "get_UNPACK_COLORSPACE_CONVERSION_WEBGL" },
            .{ "BROWSER_DEFAULT_WEBGL", "get_BROWSER_DEFAULT_WEBGL" },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getContextAttributes",
            "isContextLost",
            "getSupportedExtensions",
            "getExtension",
            "drawingBufferStorage",
            "activeTexture",
            "attachShader",
            "bindAttribLocation",
            "bindBuffer",
            "bindFramebuffer",
            "bindRenderbuffer",
            "bindTexture",
            "blendColor",
            "blendEquation",
            "blendEquationSeparate",
            "blendFunc",
            "blendFuncSeparate",
            "checkFramebufferStatus",
            "clear",
            "clearColor",
            "clearDepth",
            "clearStencil",
            "colorMask",
            "compileShader",
            "copyTexImage2D",
            "copyTexSubImage2D",
            "createBuffer",
            "createFramebuffer",
            "createProgram",
            "createRenderbuffer",
            "createShader",
            "createTexture",
            "cullFace",
            "deleteBuffer",
            "deleteFramebuffer",
            "deleteProgram",
            "deleteRenderbuffer",
            "deleteShader",
            "deleteTexture",
            "depthFunc",
            "depthMask",
            "depthRange",
            "detachShader",
            "disable",
            "disableVertexAttribArray",
            "drawArrays",
            "drawElements",
            "enable",
            "enableVertexAttribArray",
            "finish",
            "flush",
            "framebufferRenderbuffer",
            "framebufferTexture2D",
            "frontFace",
            "generateMipmap",
            "getActiveAttrib",
            "getActiveUniform",
            "getAttachedShaders",
            "getAttribLocation",
            "getBufferParameter",
            "getParameter",
            "getError",
            "getFramebufferAttachmentParameter",
            "getProgramParameter",
            "getProgramInfoLog",
            "getRenderbufferParameter",
            "getShaderParameter",
            "getShaderPrecisionFormat",
            "getShaderInfoLog",
            "getShaderSource",
            "getTexParameter",
            "getUniform",
            "getUniformLocation",
            "getVertexAttrib",
            "getVertexAttribOffset",
            "hint",
            "isBuffer",
            "isEnabled",
            "isFramebuffer",
            "isProgram",
            "isRenderbuffer",
            "isShader",
            "isTexture",
            "lineWidth",
            "linkProgram",
            "pixelStorei",
            "polygonOffset",
            "renderbufferStorage",
            "sampleCoverage",
            "scissor",
            "shaderSource",
            "stencilFunc",
            "stencilFuncSeparate",
            "stencilMask",
            "stencilMaskSeparate",
            "stencilOp",
            "stencilOpSeparate",
            "texParameterf",
            "texParameteri",
            "uniform1f",
            "uniform2f",
            "uniform3f",
            "uniform4f",
            "uniform1i",
            "uniform2i",
            "uniform3i",
            "uniform4i",
            "useProgram",
            "validateProgram",
            "vertexAttrib1f",
            "vertexAttrib2f",
            "vertexAttrib3f",
            "vertexAttrib4f",
            "vertexAttrib1fv",
            "vertexAttrib2fv",
            "vertexAttrib3fv",
            "vertexAttrib4fv",
            "vertexAttribPointer",
            "viewport",
            "makeXRCompatible",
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
        pub const eager_properties = webidl.exposure.attributes("WebGLRenderingContext", implemented, .{
            .{ "canvas", "get_canvas", null },
            .{ "drawingBufferWidth", "get_drawingBufferWidth", null },
            .{ "drawingBufferHeight", "get_drawingBufferHeight", null },
            .{ "drawingBufferFormat", "get_drawingBufferFormat", null },
            .{ "drawingBufferColorSpace", "get_drawingBufferColorSpace", "set_drawingBufferColorSpace" },
            .{ "unpackColorSpace", "get_unpackColorSpace", "set_unpackColorSpace" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("WebGLRenderingContext", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*WebGLRenderingContextImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const GLenum DEPTH_BUFFER_BIT = 256;
    pub fn get_DEPTH_BUFFER_BIT() GLenum {
        return 256;
    }

    /// WebIDL constant: const GLenum STENCIL_BUFFER_BIT = 1024;
    pub fn get_STENCIL_BUFFER_BIT() GLenum {
        return 1024;
    }

    /// WebIDL constant: const GLenum COLOR_BUFFER_BIT = 16384;
    pub fn get_COLOR_BUFFER_BIT() GLenum {
        return 16384;
    }

    /// WebIDL constant: const GLenum POINTS = 0;
    pub fn get_POINTS() GLenum {
        return 0;
    }

    /// WebIDL constant: const GLenum LINES = 1;
    pub fn get_LINES() GLenum {
        return 1;
    }

    /// WebIDL constant: const GLenum LINE_LOOP = 2;
    pub fn get_LINE_LOOP() GLenum {
        return 2;
    }

    /// WebIDL constant: const GLenum LINE_STRIP = 3;
    pub fn get_LINE_STRIP() GLenum {
        return 3;
    }

    /// WebIDL constant: const GLenum TRIANGLES = 4;
    pub fn get_TRIANGLES() GLenum {
        return 4;
    }

    /// WebIDL constant: const GLenum TRIANGLE_STRIP = 5;
    pub fn get_TRIANGLE_STRIP() GLenum {
        return 5;
    }

    /// WebIDL constant: const GLenum TRIANGLE_FAN = 6;
    pub fn get_TRIANGLE_FAN() GLenum {
        return 6;
    }

    /// WebIDL constant: const GLenum ZERO = 0;
    pub fn get_ZERO() GLenum {
        return 0;
    }

    /// WebIDL constant: const GLenum ONE = 1;
    pub fn get_ONE() GLenum {
        return 1;
    }

    /// WebIDL constant: const GLenum SRC_COLOR = 768;
    pub fn get_SRC_COLOR() GLenum {
        return 768;
    }

    /// WebIDL constant: const GLenum ONE_MINUS_SRC_COLOR = 769;
    pub fn get_ONE_MINUS_SRC_COLOR() GLenum {
        return 769;
    }

    /// WebIDL constant: const GLenum SRC_ALPHA = 770;
    pub fn get_SRC_ALPHA() GLenum {
        return 770;
    }

    /// WebIDL constant: const GLenum ONE_MINUS_SRC_ALPHA = 771;
    pub fn get_ONE_MINUS_SRC_ALPHA() GLenum {
        return 771;
    }

    /// WebIDL constant: const GLenum DST_ALPHA = 772;
    pub fn get_DST_ALPHA() GLenum {
        return 772;
    }

    /// WebIDL constant: const GLenum ONE_MINUS_DST_ALPHA = 773;
    pub fn get_ONE_MINUS_DST_ALPHA() GLenum {
        return 773;
    }

    /// WebIDL constant: const GLenum DST_COLOR = 774;
    pub fn get_DST_COLOR() GLenum {
        return 774;
    }

    /// WebIDL constant: const GLenum ONE_MINUS_DST_COLOR = 775;
    pub fn get_ONE_MINUS_DST_COLOR() GLenum {
        return 775;
    }

    /// WebIDL constant: const GLenum SRC_ALPHA_SATURATE = 776;
    pub fn get_SRC_ALPHA_SATURATE() GLenum {
        return 776;
    }

    /// WebIDL constant: const GLenum FUNC_ADD = 32774;
    pub fn get_FUNC_ADD() GLenum {
        return 32774;
    }

    /// WebIDL constant: const GLenum BLEND_EQUATION = 32777;
    pub fn get_BLEND_EQUATION() GLenum {
        return 32777;
    }

    /// WebIDL constant: const GLenum BLEND_EQUATION_RGB = 32777;
    pub fn get_BLEND_EQUATION_RGB() GLenum {
        return 32777;
    }

    /// WebIDL constant: const GLenum BLEND_EQUATION_ALPHA = 34877;
    pub fn get_BLEND_EQUATION_ALPHA() GLenum {
        return 34877;
    }

    /// WebIDL constant: const GLenum FUNC_SUBTRACT = 32778;
    pub fn get_FUNC_SUBTRACT() GLenum {
        return 32778;
    }

    /// WebIDL constant: const GLenum FUNC_REVERSE_SUBTRACT = 32779;
    pub fn get_FUNC_REVERSE_SUBTRACT() GLenum {
        return 32779;
    }

    /// WebIDL constant: const GLenum BLEND_DST_RGB = 32968;
    pub fn get_BLEND_DST_RGB() GLenum {
        return 32968;
    }

    /// WebIDL constant: const GLenum BLEND_SRC_RGB = 32969;
    pub fn get_BLEND_SRC_RGB() GLenum {
        return 32969;
    }

    /// WebIDL constant: const GLenum BLEND_DST_ALPHA = 32970;
    pub fn get_BLEND_DST_ALPHA() GLenum {
        return 32970;
    }

    /// WebIDL constant: const GLenum BLEND_SRC_ALPHA = 32971;
    pub fn get_BLEND_SRC_ALPHA() GLenum {
        return 32971;
    }

    /// WebIDL constant: const GLenum CONSTANT_COLOR = 32769;
    pub fn get_CONSTANT_COLOR() GLenum {
        return 32769;
    }

    /// WebIDL constant: const GLenum ONE_MINUS_CONSTANT_COLOR = 32770;
    pub fn get_ONE_MINUS_CONSTANT_COLOR() GLenum {
        return 32770;
    }

    /// WebIDL constant: const GLenum CONSTANT_ALPHA = 32771;
    pub fn get_CONSTANT_ALPHA() GLenum {
        return 32771;
    }

    /// WebIDL constant: const GLenum ONE_MINUS_CONSTANT_ALPHA = 32772;
    pub fn get_ONE_MINUS_CONSTANT_ALPHA() GLenum {
        return 32772;
    }

    /// WebIDL constant: const GLenum BLEND_COLOR = 32773;
    pub fn get_BLEND_COLOR() GLenum {
        return 32773;
    }

    /// WebIDL constant: const GLenum ARRAY_BUFFER = 34962;
    pub fn get_ARRAY_BUFFER() GLenum {
        return 34962;
    }

    /// WebIDL constant: const GLenum ELEMENT_ARRAY_BUFFER = 34963;
    pub fn get_ELEMENT_ARRAY_BUFFER() GLenum {
        return 34963;
    }

    /// WebIDL constant: const GLenum ARRAY_BUFFER_BINDING = 34964;
    pub fn get_ARRAY_BUFFER_BINDING() GLenum {
        return 34964;
    }

    /// WebIDL constant: const GLenum ELEMENT_ARRAY_BUFFER_BINDING = 34965;
    pub fn get_ELEMENT_ARRAY_BUFFER_BINDING() GLenum {
        return 34965;
    }

    /// WebIDL constant: const GLenum STREAM_DRAW = 35040;
    pub fn get_STREAM_DRAW() GLenum {
        return 35040;
    }

    /// WebIDL constant: const GLenum STATIC_DRAW = 35044;
    pub fn get_STATIC_DRAW() GLenum {
        return 35044;
    }

    /// WebIDL constant: const GLenum DYNAMIC_DRAW = 35048;
    pub fn get_DYNAMIC_DRAW() GLenum {
        return 35048;
    }

    /// WebIDL constant: const GLenum BUFFER_SIZE = 34660;
    pub fn get_BUFFER_SIZE() GLenum {
        return 34660;
    }

    /// WebIDL constant: const GLenum BUFFER_USAGE = 34661;
    pub fn get_BUFFER_USAGE() GLenum {
        return 34661;
    }

    /// WebIDL constant: const GLenum CURRENT_VERTEX_ATTRIB = 34342;
    pub fn get_CURRENT_VERTEX_ATTRIB() GLenum {
        return 34342;
    }

    /// WebIDL constant: const GLenum FRONT = 1028;
    pub fn get_FRONT() GLenum {
        return 1028;
    }

    /// WebIDL constant: const GLenum BACK = 1029;
    pub fn get_BACK() GLenum {
        return 1029;
    }

    /// WebIDL constant: const GLenum FRONT_AND_BACK = 1032;
    pub fn get_FRONT_AND_BACK() GLenum {
        return 1032;
    }

    /// WebIDL constant: const GLenum CULL_FACE = 2884;
    pub fn get_CULL_FACE() GLenum {
        return 2884;
    }

    /// WebIDL constant: const GLenum BLEND = 3042;
    pub fn get_BLEND() GLenum {
        return 3042;
    }

    /// WebIDL constant: const GLenum DITHER = 3024;
    pub fn get_DITHER() GLenum {
        return 3024;
    }

    /// WebIDL constant: const GLenum STENCIL_TEST = 2960;
    pub fn get_STENCIL_TEST() GLenum {
        return 2960;
    }

    /// WebIDL constant: const GLenum DEPTH_TEST = 2929;
    pub fn get_DEPTH_TEST() GLenum {
        return 2929;
    }

    /// WebIDL constant: const GLenum SCISSOR_TEST = 3089;
    pub fn get_SCISSOR_TEST() GLenum {
        return 3089;
    }

    /// WebIDL constant: const GLenum POLYGON_OFFSET_FILL = 32823;
    pub fn get_POLYGON_OFFSET_FILL() GLenum {
        return 32823;
    }

    /// WebIDL constant: const GLenum SAMPLE_ALPHA_TO_COVERAGE = 32926;
    pub fn get_SAMPLE_ALPHA_TO_COVERAGE() GLenum {
        return 32926;
    }

    /// WebIDL constant: const GLenum SAMPLE_COVERAGE = 32928;
    pub fn get_SAMPLE_COVERAGE() GLenum {
        return 32928;
    }

    /// WebIDL constant: const GLenum NO_ERROR = 0;
    pub fn get_NO_ERROR() GLenum {
        return 0;
    }

    /// WebIDL constant: const GLenum INVALID_ENUM = 1280;
    pub fn get_INVALID_ENUM() GLenum {
        return 1280;
    }

    /// WebIDL constant: const GLenum INVALID_VALUE = 1281;
    pub fn get_INVALID_VALUE() GLenum {
        return 1281;
    }

    /// WebIDL constant: const GLenum INVALID_OPERATION = 1282;
    pub fn get_INVALID_OPERATION() GLenum {
        return 1282;
    }

    /// WebIDL constant: const GLenum OUT_OF_MEMORY = 1285;
    pub fn get_OUT_OF_MEMORY() GLenum {
        return 1285;
    }

    /// WebIDL constant: const GLenum CW = 2304;
    pub fn get_CW() GLenum {
        return 2304;
    }

    /// WebIDL constant: const GLenum CCW = 2305;
    pub fn get_CCW() GLenum {
        return 2305;
    }

    /// WebIDL constant: const GLenum LINE_WIDTH = 2849;
    pub fn get_LINE_WIDTH() GLenum {
        return 2849;
    }

    /// WebIDL constant: const GLenum ALIASED_POINT_SIZE_RANGE = 33901;
    pub fn get_ALIASED_POINT_SIZE_RANGE() GLenum {
        return 33901;
    }

    /// WebIDL constant: const GLenum ALIASED_LINE_WIDTH_RANGE = 33902;
    pub fn get_ALIASED_LINE_WIDTH_RANGE() GLenum {
        return 33902;
    }

    /// WebIDL constant: const GLenum CULL_FACE_MODE = 2885;
    pub fn get_CULL_FACE_MODE() GLenum {
        return 2885;
    }

    /// WebIDL constant: const GLenum FRONT_FACE = 2886;
    pub fn get_FRONT_FACE() GLenum {
        return 2886;
    }

    /// WebIDL constant: const GLenum DEPTH_RANGE = 2928;
    pub fn get_DEPTH_RANGE() GLenum {
        return 2928;
    }

    /// WebIDL constant: const GLenum DEPTH_WRITEMASK = 2930;
    pub fn get_DEPTH_WRITEMASK() GLenum {
        return 2930;
    }

    /// WebIDL constant: const GLenum DEPTH_CLEAR_VALUE = 2931;
    pub fn get_DEPTH_CLEAR_VALUE() GLenum {
        return 2931;
    }

    /// WebIDL constant: const GLenum DEPTH_FUNC = 2932;
    pub fn get_DEPTH_FUNC() GLenum {
        return 2932;
    }

    /// WebIDL constant: const GLenum STENCIL_CLEAR_VALUE = 2961;
    pub fn get_STENCIL_CLEAR_VALUE() GLenum {
        return 2961;
    }

    /// WebIDL constant: const GLenum STENCIL_FUNC = 2962;
    pub fn get_STENCIL_FUNC() GLenum {
        return 2962;
    }

    /// WebIDL constant: const GLenum STENCIL_FAIL = 2964;
    pub fn get_STENCIL_FAIL() GLenum {
        return 2964;
    }

    /// WebIDL constant: const GLenum STENCIL_PASS_DEPTH_FAIL = 2965;
    pub fn get_STENCIL_PASS_DEPTH_FAIL() GLenum {
        return 2965;
    }

    /// WebIDL constant: const GLenum STENCIL_PASS_DEPTH_PASS = 2966;
    pub fn get_STENCIL_PASS_DEPTH_PASS() GLenum {
        return 2966;
    }

    /// WebIDL constant: const GLenum STENCIL_REF = 2967;
    pub fn get_STENCIL_REF() GLenum {
        return 2967;
    }

    /// WebIDL constant: const GLenum STENCIL_VALUE_MASK = 2963;
    pub fn get_STENCIL_VALUE_MASK() GLenum {
        return 2963;
    }

    /// WebIDL constant: const GLenum STENCIL_WRITEMASK = 2968;
    pub fn get_STENCIL_WRITEMASK() GLenum {
        return 2968;
    }

    /// WebIDL constant: const GLenum STENCIL_BACK_FUNC = 34816;
    pub fn get_STENCIL_BACK_FUNC() GLenum {
        return 34816;
    }

    /// WebIDL constant: const GLenum STENCIL_BACK_FAIL = 34817;
    pub fn get_STENCIL_BACK_FAIL() GLenum {
        return 34817;
    }

    /// WebIDL constant: const GLenum STENCIL_BACK_PASS_DEPTH_FAIL = 34818;
    pub fn get_STENCIL_BACK_PASS_DEPTH_FAIL() GLenum {
        return 34818;
    }

    /// WebIDL constant: const GLenum STENCIL_BACK_PASS_DEPTH_PASS = 34819;
    pub fn get_STENCIL_BACK_PASS_DEPTH_PASS() GLenum {
        return 34819;
    }

    /// WebIDL constant: const GLenum STENCIL_BACK_REF = 36003;
    pub fn get_STENCIL_BACK_REF() GLenum {
        return 36003;
    }

    /// WebIDL constant: const GLenum STENCIL_BACK_VALUE_MASK = 36004;
    pub fn get_STENCIL_BACK_VALUE_MASK() GLenum {
        return 36004;
    }

    /// WebIDL constant: const GLenum STENCIL_BACK_WRITEMASK = 36005;
    pub fn get_STENCIL_BACK_WRITEMASK() GLenum {
        return 36005;
    }

    /// WebIDL constant: const GLenum VIEWPORT = 2978;
    pub fn get_VIEWPORT() GLenum {
        return 2978;
    }

    /// WebIDL constant: const GLenum SCISSOR_BOX = 3088;
    pub fn get_SCISSOR_BOX() GLenum {
        return 3088;
    }

    /// WebIDL constant: const GLenum COLOR_CLEAR_VALUE = 3106;
    pub fn get_COLOR_CLEAR_VALUE() GLenum {
        return 3106;
    }

    /// WebIDL constant: const GLenum COLOR_WRITEMASK = 3107;
    pub fn get_COLOR_WRITEMASK() GLenum {
        return 3107;
    }

    /// WebIDL constant: const GLenum UNPACK_ALIGNMENT = 3317;
    pub fn get_UNPACK_ALIGNMENT() GLenum {
        return 3317;
    }

    /// WebIDL constant: const GLenum PACK_ALIGNMENT = 3333;
    pub fn get_PACK_ALIGNMENT() GLenum {
        return 3333;
    }

    /// WebIDL constant: const GLenum MAX_TEXTURE_SIZE = 3379;
    pub fn get_MAX_TEXTURE_SIZE() GLenum {
        return 3379;
    }

    /// WebIDL constant: const GLenum MAX_VIEWPORT_DIMS = 3386;
    pub fn get_MAX_VIEWPORT_DIMS() GLenum {
        return 3386;
    }

    /// WebIDL constant: const GLenum SUBPIXEL_BITS = 3408;
    pub fn get_SUBPIXEL_BITS() GLenum {
        return 3408;
    }

    /// WebIDL constant: const GLenum RED_BITS = 3410;
    pub fn get_RED_BITS() GLenum {
        return 3410;
    }

    /// WebIDL constant: const GLenum GREEN_BITS = 3411;
    pub fn get_GREEN_BITS() GLenum {
        return 3411;
    }

    /// WebIDL constant: const GLenum BLUE_BITS = 3412;
    pub fn get_BLUE_BITS() GLenum {
        return 3412;
    }

    /// WebIDL constant: const GLenum ALPHA_BITS = 3413;
    pub fn get_ALPHA_BITS() GLenum {
        return 3413;
    }

    /// WebIDL constant: const GLenum DEPTH_BITS = 3414;
    pub fn get_DEPTH_BITS() GLenum {
        return 3414;
    }

    /// WebIDL constant: const GLenum STENCIL_BITS = 3415;
    pub fn get_STENCIL_BITS() GLenum {
        return 3415;
    }

    /// WebIDL constant: const GLenum POLYGON_OFFSET_UNITS = 10752;
    pub fn get_POLYGON_OFFSET_UNITS() GLenum {
        return 10752;
    }

    /// WebIDL constant: const GLenum POLYGON_OFFSET_FACTOR = 32824;
    pub fn get_POLYGON_OFFSET_FACTOR() GLenum {
        return 32824;
    }

    /// WebIDL constant: const GLenum TEXTURE_BINDING_2D = 32873;
    pub fn get_TEXTURE_BINDING_2D() GLenum {
        return 32873;
    }

    /// WebIDL constant: const GLenum SAMPLE_BUFFERS = 32936;
    pub fn get_SAMPLE_BUFFERS() GLenum {
        return 32936;
    }

    /// WebIDL constant: const GLenum SAMPLES = 32937;
    pub fn get_SAMPLES() GLenum {
        return 32937;
    }

    /// WebIDL constant: const GLenum SAMPLE_COVERAGE_VALUE = 32938;
    pub fn get_SAMPLE_COVERAGE_VALUE() GLenum {
        return 32938;
    }

    /// WebIDL constant: const GLenum SAMPLE_COVERAGE_INVERT = 32939;
    pub fn get_SAMPLE_COVERAGE_INVERT() GLenum {
        return 32939;
    }

    /// WebIDL constant: const GLenum COMPRESSED_TEXTURE_FORMATS = 34467;
    pub fn get_COMPRESSED_TEXTURE_FORMATS() GLenum {
        return 34467;
    }

    /// WebIDL constant: const GLenum DONT_CARE = 4352;
    pub fn get_DONT_CARE() GLenum {
        return 4352;
    }

    /// WebIDL constant: const GLenum FASTEST = 4353;
    pub fn get_FASTEST() GLenum {
        return 4353;
    }

    /// WebIDL constant: const GLenum NICEST = 4354;
    pub fn get_NICEST() GLenum {
        return 4354;
    }

    /// WebIDL constant: const GLenum GENERATE_MIPMAP_HINT = 33170;
    pub fn get_GENERATE_MIPMAP_HINT() GLenum {
        return 33170;
    }

    /// WebIDL constant: const GLenum BYTE = 5120;
    pub fn get_BYTE() GLenum {
        return 5120;
    }

    /// WebIDL constant: const GLenum UNSIGNED_BYTE = 5121;
    pub fn get_UNSIGNED_BYTE() GLenum {
        return 5121;
    }

    /// WebIDL constant: const GLenum SHORT = 5122;
    pub fn get_SHORT() GLenum {
        return 5122;
    }

    /// WebIDL constant: const GLenum UNSIGNED_SHORT = 5123;
    pub fn get_UNSIGNED_SHORT() GLenum {
        return 5123;
    }

    /// WebIDL constant: const GLenum INT = 5124;
    pub fn get_INT() GLenum {
        return 5124;
    }

    /// WebIDL constant: const GLenum UNSIGNED_INT = 5125;
    pub fn get_UNSIGNED_INT() GLenum {
        return 5125;
    }

    /// WebIDL constant: const GLenum FLOAT = 5126;
    pub fn get_FLOAT() GLenum {
        return 5126;
    }

    /// WebIDL constant: const GLenum DEPTH_COMPONENT = 6402;
    pub fn get_DEPTH_COMPONENT() GLenum {
        return 6402;
    }

    /// WebIDL constant: const GLenum ALPHA = 6406;
    pub fn get_ALPHA() GLenum {
        return 6406;
    }

    /// WebIDL constant: const GLenum RGB = 6407;
    pub fn get_RGB() GLenum {
        return 6407;
    }

    /// WebIDL constant: const GLenum RGBA = 6408;
    pub fn get_RGBA() GLenum {
        return 6408;
    }

    /// WebIDL constant: const GLenum LUMINANCE = 6409;
    pub fn get_LUMINANCE() GLenum {
        return 6409;
    }

    /// WebIDL constant: const GLenum LUMINANCE_ALPHA = 6410;
    pub fn get_LUMINANCE_ALPHA() GLenum {
        return 6410;
    }

    /// WebIDL constant: const GLenum UNSIGNED_SHORT_4_4_4_4 = 32819;
    pub fn get_UNSIGNED_SHORT_4_4_4_4() GLenum {
        return 32819;
    }

    /// WebIDL constant: const GLenum UNSIGNED_SHORT_5_5_5_1 = 32820;
    pub fn get_UNSIGNED_SHORT_5_5_5_1() GLenum {
        return 32820;
    }

    /// WebIDL constant: const GLenum UNSIGNED_SHORT_5_6_5 = 33635;
    pub fn get_UNSIGNED_SHORT_5_6_5() GLenum {
        return 33635;
    }

    /// WebIDL constant: const GLenum FRAGMENT_SHADER = 35632;
    pub fn get_FRAGMENT_SHADER() GLenum {
        return 35632;
    }

    /// WebIDL constant: const GLenum VERTEX_SHADER = 35633;
    pub fn get_VERTEX_SHADER() GLenum {
        return 35633;
    }

    /// WebIDL constant: const GLenum MAX_VERTEX_ATTRIBS = 34921;
    pub fn get_MAX_VERTEX_ATTRIBS() GLenum {
        return 34921;
    }

    /// WebIDL constant: const GLenum MAX_VERTEX_UNIFORM_VECTORS = 36347;
    pub fn get_MAX_VERTEX_UNIFORM_VECTORS() GLenum {
        return 36347;
    }

    /// WebIDL constant: const GLenum MAX_VARYING_VECTORS = 36348;
    pub fn get_MAX_VARYING_VECTORS() GLenum {
        return 36348;
    }

    /// WebIDL constant: const GLenum MAX_COMBINED_TEXTURE_IMAGE_UNITS = 35661;
    pub fn get_MAX_COMBINED_TEXTURE_IMAGE_UNITS() GLenum {
        return 35661;
    }

    /// WebIDL constant: const GLenum MAX_VERTEX_TEXTURE_IMAGE_UNITS = 35660;
    pub fn get_MAX_VERTEX_TEXTURE_IMAGE_UNITS() GLenum {
        return 35660;
    }

    /// WebIDL constant: const GLenum MAX_TEXTURE_IMAGE_UNITS = 34930;
    pub fn get_MAX_TEXTURE_IMAGE_UNITS() GLenum {
        return 34930;
    }

    /// WebIDL constant: const GLenum MAX_FRAGMENT_UNIFORM_VECTORS = 36349;
    pub fn get_MAX_FRAGMENT_UNIFORM_VECTORS() GLenum {
        return 36349;
    }

    /// WebIDL constant: const GLenum SHADER_TYPE = 35663;
    pub fn get_SHADER_TYPE() GLenum {
        return 35663;
    }

    /// WebIDL constant: const GLenum DELETE_STATUS = 35712;
    pub fn get_DELETE_STATUS() GLenum {
        return 35712;
    }

    /// WebIDL constant: const GLenum LINK_STATUS = 35714;
    pub fn get_LINK_STATUS() GLenum {
        return 35714;
    }

    /// WebIDL constant: const GLenum VALIDATE_STATUS = 35715;
    pub fn get_VALIDATE_STATUS() GLenum {
        return 35715;
    }

    /// WebIDL constant: const GLenum ATTACHED_SHADERS = 35717;
    pub fn get_ATTACHED_SHADERS() GLenum {
        return 35717;
    }

    /// WebIDL constant: const GLenum ACTIVE_UNIFORMS = 35718;
    pub fn get_ACTIVE_UNIFORMS() GLenum {
        return 35718;
    }

    /// WebIDL constant: const GLenum ACTIVE_ATTRIBUTES = 35721;
    pub fn get_ACTIVE_ATTRIBUTES() GLenum {
        return 35721;
    }

    /// WebIDL constant: const GLenum SHADING_LANGUAGE_VERSION = 35724;
    pub fn get_SHADING_LANGUAGE_VERSION() GLenum {
        return 35724;
    }

    /// WebIDL constant: const GLenum CURRENT_PROGRAM = 35725;
    pub fn get_CURRENT_PROGRAM() GLenum {
        return 35725;
    }

    /// WebIDL constant: const GLenum NEVER = 512;
    pub fn get_NEVER() GLenum {
        return 512;
    }

    /// WebIDL constant: const GLenum LESS = 513;
    pub fn get_LESS() GLenum {
        return 513;
    }

    /// WebIDL constant: const GLenum EQUAL = 514;
    pub fn get_EQUAL() GLenum {
        return 514;
    }

    /// WebIDL constant: const GLenum LEQUAL = 515;
    pub fn get_LEQUAL() GLenum {
        return 515;
    }

    /// WebIDL constant: const GLenum GREATER = 516;
    pub fn get_GREATER() GLenum {
        return 516;
    }

    /// WebIDL constant: const GLenum NOTEQUAL = 517;
    pub fn get_NOTEQUAL() GLenum {
        return 517;
    }

    /// WebIDL constant: const GLenum GEQUAL = 518;
    pub fn get_GEQUAL() GLenum {
        return 518;
    }

    /// WebIDL constant: const GLenum ALWAYS = 519;
    pub fn get_ALWAYS() GLenum {
        return 519;
    }

    /// WebIDL constant: const GLenum KEEP = 7680;
    pub fn get_KEEP() GLenum {
        return 7680;
    }

    /// WebIDL constant: const GLenum REPLACE = 7681;
    pub fn get_REPLACE() GLenum {
        return 7681;
    }

    /// WebIDL constant: const GLenum INCR = 7682;
    pub fn get_INCR() GLenum {
        return 7682;
    }

    /// WebIDL constant: const GLenum DECR = 7683;
    pub fn get_DECR() GLenum {
        return 7683;
    }

    /// WebIDL constant: const GLenum INVERT = 5386;
    pub fn get_INVERT() GLenum {
        return 5386;
    }

    /// WebIDL constant: const GLenum INCR_WRAP = 34055;
    pub fn get_INCR_WRAP() GLenum {
        return 34055;
    }

    /// WebIDL constant: const GLenum DECR_WRAP = 34056;
    pub fn get_DECR_WRAP() GLenum {
        return 34056;
    }

    /// WebIDL constant: const GLenum VENDOR = 7936;
    pub fn get_VENDOR() GLenum {
        return 7936;
    }

    /// WebIDL constant: const GLenum RENDERER = 7937;
    pub fn get_RENDERER() GLenum {
        return 7937;
    }

    /// WebIDL constant: const GLenum VERSION = 7938;
    pub fn get_VERSION() GLenum {
        return 7938;
    }

    /// WebIDL constant: const GLenum NEAREST = 9728;
    pub fn get_NEAREST() GLenum {
        return 9728;
    }

    /// WebIDL constant: const GLenum LINEAR = 9729;
    pub fn get_LINEAR() GLenum {
        return 9729;
    }

    /// WebIDL constant: const GLenum NEAREST_MIPMAP_NEAREST = 9984;
    pub fn get_NEAREST_MIPMAP_NEAREST() GLenum {
        return 9984;
    }

    /// WebIDL constant: const GLenum LINEAR_MIPMAP_NEAREST = 9985;
    pub fn get_LINEAR_MIPMAP_NEAREST() GLenum {
        return 9985;
    }

    /// WebIDL constant: const GLenum NEAREST_MIPMAP_LINEAR = 9986;
    pub fn get_NEAREST_MIPMAP_LINEAR() GLenum {
        return 9986;
    }

    /// WebIDL constant: const GLenum LINEAR_MIPMAP_LINEAR = 9987;
    pub fn get_LINEAR_MIPMAP_LINEAR() GLenum {
        return 9987;
    }

    /// WebIDL constant: const GLenum TEXTURE_MAG_FILTER = 10240;
    pub fn get_TEXTURE_MAG_FILTER() GLenum {
        return 10240;
    }

    /// WebIDL constant: const GLenum TEXTURE_MIN_FILTER = 10241;
    pub fn get_TEXTURE_MIN_FILTER() GLenum {
        return 10241;
    }

    /// WebIDL constant: const GLenum TEXTURE_WRAP_S = 10242;
    pub fn get_TEXTURE_WRAP_S() GLenum {
        return 10242;
    }

    /// WebIDL constant: const GLenum TEXTURE_WRAP_T = 10243;
    pub fn get_TEXTURE_WRAP_T() GLenum {
        return 10243;
    }

    /// WebIDL constant: const GLenum TEXTURE_2D = 3553;
    pub fn get_TEXTURE_2D() GLenum {
        return 3553;
    }

    /// WebIDL constant: const GLenum TEXTURE = 5890;
    pub fn get_TEXTURE() GLenum {
        return 5890;
    }

    /// WebIDL constant: const GLenum TEXTURE_CUBE_MAP = 34067;
    pub fn get_TEXTURE_CUBE_MAP() GLenum {
        return 34067;
    }

    /// WebIDL constant: const GLenum TEXTURE_BINDING_CUBE_MAP = 34068;
    pub fn get_TEXTURE_BINDING_CUBE_MAP() GLenum {
        return 34068;
    }

    /// WebIDL constant: const GLenum TEXTURE_CUBE_MAP_POSITIVE_X = 34069;
    pub fn get_TEXTURE_CUBE_MAP_POSITIVE_X() GLenum {
        return 34069;
    }

    /// WebIDL constant: const GLenum TEXTURE_CUBE_MAP_NEGATIVE_X = 34070;
    pub fn get_TEXTURE_CUBE_MAP_NEGATIVE_X() GLenum {
        return 34070;
    }

    /// WebIDL constant: const GLenum TEXTURE_CUBE_MAP_POSITIVE_Y = 34071;
    pub fn get_TEXTURE_CUBE_MAP_POSITIVE_Y() GLenum {
        return 34071;
    }

    /// WebIDL constant: const GLenum TEXTURE_CUBE_MAP_NEGATIVE_Y = 34072;
    pub fn get_TEXTURE_CUBE_MAP_NEGATIVE_Y() GLenum {
        return 34072;
    }

    /// WebIDL constant: const GLenum TEXTURE_CUBE_MAP_POSITIVE_Z = 34073;
    pub fn get_TEXTURE_CUBE_MAP_POSITIVE_Z() GLenum {
        return 34073;
    }

    /// WebIDL constant: const GLenum TEXTURE_CUBE_MAP_NEGATIVE_Z = 34074;
    pub fn get_TEXTURE_CUBE_MAP_NEGATIVE_Z() GLenum {
        return 34074;
    }

    /// WebIDL constant: const GLenum MAX_CUBE_MAP_TEXTURE_SIZE = 34076;
    pub fn get_MAX_CUBE_MAP_TEXTURE_SIZE() GLenum {
        return 34076;
    }

    /// WebIDL constant: const GLenum TEXTURE0 = 33984;
    pub fn get_TEXTURE0() GLenum {
        return 33984;
    }

    /// WebIDL constant: const GLenum TEXTURE1 = 33985;
    pub fn get_TEXTURE1() GLenum {
        return 33985;
    }

    /// WebIDL constant: const GLenum TEXTURE2 = 33986;
    pub fn get_TEXTURE2() GLenum {
        return 33986;
    }

    /// WebIDL constant: const GLenum TEXTURE3 = 33987;
    pub fn get_TEXTURE3() GLenum {
        return 33987;
    }

    /// WebIDL constant: const GLenum TEXTURE4 = 33988;
    pub fn get_TEXTURE4() GLenum {
        return 33988;
    }

    /// WebIDL constant: const GLenum TEXTURE5 = 33989;
    pub fn get_TEXTURE5() GLenum {
        return 33989;
    }

    /// WebIDL constant: const GLenum TEXTURE6 = 33990;
    pub fn get_TEXTURE6() GLenum {
        return 33990;
    }

    /// WebIDL constant: const GLenum TEXTURE7 = 33991;
    pub fn get_TEXTURE7() GLenum {
        return 33991;
    }

    /// WebIDL constant: const GLenum TEXTURE8 = 33992;
    pub fn get_TEXTURE8() GLenum {
        return 33992;
    }

    /// WebIDL constant: const GLenum TEXTURE9 = 33993;
    pub fn get_TEXTURE9() GLenum {
        return 33993;
    }

    /// WebIDL constant: const GLenum TEXTURE10 = 33994;
    pub fn get_TEXTURE10() GLenum {
        return 33994;
    }

    /// WebIDL constant: const GLenum TEXTURE11 = 33995;
    pub fn get_TEXTURE11() GLenum {
        return 33995;
    }

    /// WebIDL constant: const GLenum TEXTURE12 = 33996;
    pub fn get_TEXTURE12() GLenum {
        return 33996;
    }

    /// WebIDL constant: const GLenum TEXTURE13 = 33997;
    pub fn get_TEXTURE13() GLenum {
        return 33997;
    }

    /// WebIDL constant: const GLenum TEXTURE14 = 33998;
    pub fn get_TEXTURE14() GLenum {
        return 33998;
    }

    /// WebIDL constant: const GLenum TEXTURE15 = 33999;
    pub fn get_TEXTURE15() GLenum {
        return 33999;
    }

    /// WebIDL constant: const GLenum TEXTURE16 = 34000;
    pub fn get_TEXTURE16() GLenum {
        return 34000;
    }

    /// WebIDL constant: const GLenum TEXTURE17 = 34001;
    pub fn get_TEXTURE17() GLenum {
        return 34001;
    }

    /// WebIDL constant: const GLenum TEXTURE18 = 34002;
    pub fn get_TEXTURE18() GLenum {
        return 34002;
    }

    /// WebIDL constant: const GLenum TEXTURE19 = 34003;
    pub fn get_TEXTURE19() GLenum {
        return 34003;
    }

    /// WebIDL constant: const GLenum TEXTURE20 = 34004;
    pub fn get_TEXTURE20() GLenum {
        return 34004;
    }

    /// WebIDL constant: const GLenum TEXTURE21 = 34005;
    pub fn get_TEXTURE21() GLenum {
        return 34005;
    }

    /// WebIDL constant: const GLenum TEXTURE22 = 34006;
    pub fn get_TEXTURE22() GLenum {
        return 34006;
    }

    /// WebIDL constant: const GLenum TEXTURE23 = 34007;
    pub fn get_TEXTURE23() GLenum {
        return 34007;
    }

    /// WebIDL constant: const GLenum TEXTURE24 = 34008;
    pub fn get_TEXTURE24() GLenum {
        return 34008;
    }

    /// WebIDL constant: const GLenum TEXTURE25 = 34009;
    pub fn get_TEXTURE25() GLenum {
        return 34009;
    }

    /// WebIDL constant: const GLenum TEXTURE26 = 34010;
    pub fn get_TEXTURE26() GLenum {
        return 34010;
    }

    /// WebIDL constant: const GLenum TEXTURE27 = 34011;
    pub fn get_TEXTURE27() GLenum {
        return 34011;
    }

    /// WebIDL constant: const GLenum TEXTURE28 = 34012;
    pub fn get_TEXTURE28() GLenum {
        return 34012;
    }

    /// WebIDL constant: const GLenum TEXTURE29 = 34013;
    pub fn get_TEXTURE29() GLenum {
        return 34013;
    }

    /// WebIDL constant: const GLenum TEXTURE30 = 34014;
    pub fn get_TEXTURE30() GLenum {
        return 34014;
    }

    /// WebIDL constant: const GLenum TEXTURE31 = 34015;
    pub fn get_TEXTURE31() GLenum {
        return 34015;
    }

    /// WebIDL constant: const GLenum ACTIVE_TEXTURE = 34016;
    pub fn get_ACTIVE_TEXTURE() GLenum {
        return 34016;
    }

    /// WebIDL constant: const GLenum REPEAT = 10497;
    pub fn get_REPEAT() GLenum {
        return 10497;
    }

    /// WebIDL constant: const GLenum CLAMP_TO_EDGE = 33071;
    pub fn get_CLAMP_TO_EDGE() GLenum {
        return 33071;
    }

    /// WebIDL constant: const GLenum MIRRORED_REPEAT = 33648;
    pub fn get_MIRRORED_REPEAT() GLenum {
        return 33648;
    }

    /// WebIDL constant: const GLenum FLOAT_VEC2 = 35664;
    pub fn get_FLOAT_VEC2() GLenum {
        return 35664;
    }

    /// WebIDL constant: const GLenum FLOAT_VEC3 = 35665;
    pub fn get_FLOAT_VEC3() GLenum {
        return 35665;
    }

    /// WebIDL constant: const GLenum FLOAT_VEC4 = 35666;
    pub fn get_FLOAT_VEC4() GLenum {
        return 35666;
    }

    /// WebIDL constant: const GLenum INT_VEC2 = 35667;
    pub fn get_INT_VEC2() GLenum {
        return 35667;
    }

    /// WebIDL constant: const GLenum INT_VEC3 = 35668;
    pub fn get_INT_VEC3() GLenum {
        return 35668;
    }

    /// WebIDL constant: const GLenum INT_VEC4 = 35669;
    pub fn get_INT_VEC4() GLenum {
        return 35669;
    }

    /// WebIDL constant: const GLenum BOOL = 35670;
    pub fn get_BOOL() GLenum {
        return 35670;
    }

    /// WebIDL constant: const GLenum BOOL_VEC2 = 35671;
    pub fn get_BOOL_VEC2() GLenum {
        return 35671;
    }

    /// WebIDL constant: const GLenum BOOL_VEC3 = 35672;
    pub fn get_BOOL_VEC3() GLenum {
        return 35672;
    }

    /// WebIDL constant: const GLenum BOOL_VEC4 = 35673;
    pub fn get_BOOL_VEC4() GLenum {
        return 35673;
    }

    /// WebIDL constant: const GLenum FLOAT_MAT2 = 35674;
    pub fn get_FLOAT_MAT2() GLenum {
        return 35674;
    }

    /// WebIDL constant: const GLenum FLOAT_MAT3 = 35675;
    pub fn get_FLOAT_MAT3() GLenum {
        return 35675;
    }

    /// WebIDL constant: const GLenum FLOAT_MAT4 = 35676;
    pub fn get_FLOAT_MAT4() GLenum {
        return 35676;
    }

    /// WebIDL constant: const GLenum SAMPLER_2D = 35678;
    pub fn get_SAMPLER_2D() GLenum {
        return 35678;
    }

    /// WebIDL constant: const GLenum SAMPLER_CUBE = 35680;
    pub fn get_SAMPLER_CUBE() GLenum {
        return 35680;
    }

    /// WebIDL constant: const GLenum VERTEX_ATTRIB_ARRAY_ENABLED = 34338;
    pub fn get_VERTEX_ATTRIB_ARRAY_ENABLED() GLenum {
        return 34338;
    }

    /// WebIDL constant: const GLenum VERTEX_ATTRIB_ARRAY_SIZE = 34339;
    pub fn get_VERTEX_ATTRIB_ARRAY_SIZE() GLenum {
        return 34339;
    }

    /// WebIDL constant: const GLenum VERTEX_ATTRIB_ARRAY_STRIDE = 34340;
    pub fn get_VERTEX_ATTRIB_ARRAY_STRIDE() GLenum {
        return 34340;
    }

    /// WebIDL constant: const GLenum VERTEX_ATTRIB_ARRAY_TYPE = 34341;
    pub fn get_VERTEX_ATTRIB_ARRAY_TYPE() GLenum {
        return 34341;
    }

    /// WebIDL constant: const GLenum VERTEX_ATTRIB_ARRAY_NORMALIZED = 34922;
    pub fn get_VERTEX_ATTRIB_ARRAY_NORMALIZED() GLenum {
        return 34922;
    }

    /// WebIDL constant: const GLenum VERTEX_ATTRIB_ARRAY_POINTER = 34373;
    pub fn get_VERTEX_ATTRIB_ARRAY_POINTER() GLenum {
        return 34373;
    }

    /// WebIDL constant: const GLenum VERTEX_ATTRIB_ARRAY_BUFFER_BINDING = 34975;
    pub fn get_VERTEX_ATTRIB_ARRAY_BUFFER_BINDING() GLenum {
        return 34975;
    }

    /// WebIDL constant: const GLenum IMPLEMENTATION_COLOR_READ_TYPE = 35738;
    pub fn get_IMPLEMENTATION_COLOR_READ_TYPE() GLenum {
        return 35738;
    }

    /// WebIDL constant: const GLenum IMPLEMENTATION_COLOR_READ_FORMAT = 35739;
    pub fn get_IMPLEMENTATION_COLOR_READ_FORMAT() GLenum {
        return 35739;
    }

    /// WebIDL constant: const GLenum COMPILE_STATUS = 35713;
    pub fn get_COMPILE_STATUS() GLenum {
        return 35713;
    }

    /// WebIDL constant: const GLenum LOW_FLOAT = 36336;
    pub fn get_LOW_FLOAT() GLenum {
        return 36336;
    }

    /// WebIDL constant: const GLenum MEDIUM_FLOAT = 36337;
    pub fn get_MEDIUM_FLOAT() GLenum {
        return 36337;
    }

    /// WebIDL constant: const GLenum HIGH_FLOAT = 36338;
    pub fn get_HIGH_FLOAT() GLenum {
        return 36338;
    }

    /// WebIDL constant: const GLenum LOW_INT = 36339;
    pub fn get_LOW_INT() GLenum {
        return 36339;
    }

    /// WebIDL constant: const GLenum MEDIUM_INT = 36340;
    pub fn get_MEDIUM_INT() GLenum {
        return 36340;
    }

    /// WebIDL constant: const GLenum HIGH_INT = 36341;
    pub fn get_HIGH_INT() GLenum {
        return 36341;
    }

    /// WebIDL constant: const GLenum FRAMEBUFFER = 36160;
    pub fn get_FRAMEBUFFER() GLenum {
        return 36160;
    }

    /// WebIDL constant: const GLenum RENDERBUFFER = 36161;
    pub fn get_RENDERBUFFER() GLenum {
        return 36161;
    }

    /// WebIDL constant: const GLenum RGBA4 = 32854;
    pub fn get_RGBA4() GLenum {
        return 32854;
    }

    /// WebIDL constant: const GLenum RGB5_A1 = 32855;
    pub fn get_RGB5_A1() GLenum {
        return 32855;
    }

    /// WebIDL constant: const GLenum RGBA8 = 32856;
    pub fn get_RGBA8() GLenum {
        return 32856;
    }

    /// WebIDL constant: const GLenum RGB565 = 36194;
    pub fn get_RGB565() GLenum {
        return 36194;
    }

    /// WebIDL constant: const GLenum DEPTH_COMPONENT16 = 33189;
    pub fn get_DEPTH_COMPONENT16() GLenum {
        return 33189;
    }

    /// WebIDL constant: const GLenum STENCIL_INDEX8 = 36168;
    pub fn get_STENCIL_INDEX8() GLenum {
        return 36168;
    }

    /// WebIDL constant: const GLenum DEPTH_STENCIL = 34041;
    pub fn get_DEPTH_STENCIL() GLenum {
        return 34041;
    }

    /// WebIDL constant: const GLenum RENDERBUFFER_WIDTH = 36162;
    pub fn get_RENDERBUFFER_WIDTH() GLenum {
        return 36162;
    }

    /// WebIDL constant: const GLenum RENDERBUFFER_HEIGHT = 36163;
    pub fn get_RENDERBUFFER_HEIGHT() GLenum {
        return 36163;
    }

    /// WebIDL constant: const GLenum RENDERBUFFER_INTERNAL_FORMAT = 36164;
    pub fn get_RENDERBUFFER_INTERNAL_FORMAT() GLenum {
        return 36164;
    }

    /// WebIDL constant: const GLenum RENDERBUFFER_RED_SIZE = 36176;
    pub fn get_RENDERBUFFER_RED_SIZE() GLenum {
        return 36176;
    }

    /// WebIDL constant: const GLenum RENDERBUFFER_GREEN_SIZE = 36177;
    pub fn get_RENDERBUFFER_GREEN_SIZE() GLenum {
        return 36177;
    }

    /// WebIDL constant: const GLenum RENDERBUFFER_BLUE_SIZE = 36178;
    pub fn get_RENDERBUFFER_BLUE_SIZE() GLenum {
        return 36178;
    }

    /// WebIDL constant: const GLenum RENDERBUFFER_ALPHA_SIZE = 36179;
    pub fn get_RENDERBUFFER_ALPHA_SIZE() GLenum {
        return 36179;
    }

    /// WebIDL constant: const GLenum RENDERBUFFER_DEPTH_SIZE = 36180;
    pub fn get_RENDERBUFFER_DEPTH_SIZE() GLenum {
        return 36180;
    }

    /// WebIDL constant: const GLenum RENDERBUFFER_STENCIL_SIZE = 36181;
    pub fn get_RENDERBUFFER_STENCIL_SIZE() GLenum {
        return 36181;
    }

    /// WebIDL constant: const GLenum FRAMEBUFFER_ATTACHMENT_OBJECT_TYPE = 36048;
    pub fn get_FRAMEBUFFER_ATTACHMENT_OBJECT_TYPE() GLenum {
        return 36048;
    }

    /// WebIDL constant: const GLenum FRAMEBUFFER_ATTACHMENT_OBJECT_NAME = 36049;
    pub fn get_FRAMEBUFFER_ATTACHMENT_OBJECT_NAME() GLenum {
        return 36049;
    }

    /// WebIDL constant: const GLenum FRAMEBUFFER_ATTACHMENT_TEXTURE_LEVEL = 36050;
    pub fn get_FRAMEBUFFER_ATTACHMENT_TEXTURE_LEVEL() GLenum {
        return 36050;
    }

    /// WebIDL constant: const GLenum FRAMEBUFFER_ATTACHMENT_TEXTURE_CUBE_MAP_FACE = 36051;
    pub fn get_FRAMEBUFFER_ATTACHMENT_TEXTURE_CUBE_MAP_FACE() GLenum {
        return 36051;
    }

    /// WebIDL constant: const GLenum COLOR_ATTACHMENT0 = 36064;
    pub fn get_COLOR_ATTACHMENT0() GLenum {
        return 36064;
    }

    /// WebIDL constant: const GLenum DEPTH_ATTACHMENT = 36096;
    pub fn get_DEPTH_ATTACHMENT() GLenum {
        return 36096;
    }

    /// WebIDL constant: const GLenum STENCIL_ATTACHMENT = 36128;
    pub fn get_STENCIL_ATTACHMENT() GLenum {
        return 36128;
    }

    /// WebIDL constant: const GLenum DEPTH_STENCIL_ATTACHMENT = 33306;
    pub fn get_DEPTH_STENCIL_ATTACHMENT() GLenum {
        return 33306;
    }

    /// WebIDL constant: const GLenum NONE = 0;
    pub fn get_NONE() GLenum {
        return 0;
    }

    /// WebIDL constant: const GLenum FRAMEBUFFER_COMPLETE = 36053;
    pub fn get_FRAMEBUFFER_COMPLETE() GLenum {
        return 36053;
    }

    /// WebIDL constant: const GLenum FRAMEBUFFER_INCOMPLETE_ATTACHMENT = 36054;
    pub fn get_FRAMEBUFFER_INCOMPLETE_ATTACHMENT() GLenum {
        return 36054;
    }

    /// WebIDL constant: const GLenum FRAMEBUFFER_INCOMPLETE_MISSING_ATTACHMENT = 36055;
    pub fn get_FRAMEBUFFER_INCOMPLETE_MISSING_ATTACHMENT() GLenum {
        return 36055;
    }

    /// WebIDL constant: const GLenum FRAMEBUFFER_INCOMPLETE_DIMENSIONS = 36057;
    pub fn get_FRAMEBUFFER_INCOMPLETE_DIMENSIONS() GLenum {
        return 36057;
    }

    /// WebIDL constant: const GLenum FRAMEBUFFER_UNSUPPORTED = 36061;
    pub fn get_FRAMEBUFFER_UNSUPPORTED() GLenum {
        return 36061;
    }

    /// WebIDL constant: const GLenum FRAMEBUFFER_BINDING = 36006;
    pub fn get_FRAMEBUFFER_BINDING() GLenum {
        return 36006;
    }

    /// WebIDL constant: const GLenum RENDERBUFFER_BINDING = 36007;
    pub fn get_RENDERBUFFER_BINDING() GLenum {
        return 36007;
    }

    /// WebIDL constant: const GLenum MAX_RENDERBUFFER_SIZE = 34024;
    pub fn get_MAX_RENDERBUFFER_SIZE() GLenum {
        return 34024;
    }

    /// WebIDL constant: const GLenum INVALID_FRAMEBUFFER_OPERATION = 1286;
    pub fn get_INVALID_FRAMEBUFFER_OPERATION() GLenum {
        return 1286;
    }

    /// WebIDL constant: const GLenum UNPACK_FLIP_Y_WEBGL = 37440;
    pub fn get_UNPACK_FLIP_Y_WEBGL() GLenum {
        return 37440;
    }

    /// WebIDL constant: const GLenum UNPACK_PREMULTIPLY_ALPHA_WEBGL = 37441;
    pub fn get_UNPACK_PREMULTIPLY_ALPHA_WEBGL() GLenum {
        return 37441;
    }

    /// WebIDL constant: const GLenum CONTEXT_LOST_WEBGL = 37442;
    pub fn get_CONTEXT_LOST_WEBGL() GLenum {
        return 37442;
    }

    /// WebIDL constant: const GLenum UNPACK_COLORSPACE_CONVERSION_WEBGL = 37443;
    pub fn get_UNPACK_COLORSPACE_CONVERSION_WEBGL() GLenum {
        return 37443;
    }

    /// WebIDL constant: const GLenum BROWSER_DEFAULT_WEBGL = 37444;
    pub fn get_BROWSER_DEFAULT_WEBGL() GLenum {
        return 37444;
    }

    const delegates = .{
        .get_ACTIVE_ATTRIBUTES = &get_ACTIVE_ATTRIBUTES,
        .get_ACTIVE_TEXTURE = &get_ACTIVE_TEXTURE,
        .get_ACTIVE_UNIFORMS = &get_ACTIVE_UNIFORMS,
        .get_ALIASED_LINE_WIDTH_RANGE = &get_ALIASED_LINE_WIDTH_RANGE,
        .get_ALIASED_POINT_SIZE_RANGE = &get_ALIASED_POINT_SIZE_RANGE,
        .get_ALPHA = &get_ALPHA,
        .get_ALPHA_BITS = &get_ALPHA_BITS,
        .get_ALWAYS = &get_ALWAYS,
        .get_ARRAY_BUFFER = &get_ARRAY_BUFFER,
        .get_ARRAY_BUFFER_BINDING = &get_ARRAY_BUFFER_BINDING,
        .get_ATTACHED_SHADERS = &get_ATTACHED_SHADERS,
        .get_BACK = &get_BACK,
        .get_BLEND = &get_BLEND,
        .get_BLEND_COLOR = &get_BLEND_COLOR,
        .get_BLEND_DST_ALPHA = &get_BLEND_DST_ALPHA,
        .get_BLEND_DST_RGB = &get_BLEND_DST_RGB,
        .get_BLEND_EQUATION = &get_BLEND_EQUATION,
        .get_BLEND_EQUATION_ALPHA = &get_BLEND_EQUATION_ALPHA,
        .get_BLEND_EQUATION_RGB = &get_BLEND_EQUATION_RGB,
        .get_BLEND_SRC_ALPHA = &get_BLEND_SRC_ALPHA,
        .get_BLEND_SRC_RGB = &get_BLEND_SRC_RGB,
        .get_BLUE_BITS = &get_BLUE_BITS,
        .get_BOOL = &get_BOOL,
        .get_BOOL_VEC2 = &get_BOOL_VEC2,
        .get_BOOL_VEC3 = &get_BOOL_VEC3,
        .get_BOOL_VEC4 = &get_BOOL_VEC4,
        .get_BROWSER_DEFAULT_WEBGL = &get_BROWSER_DEFAULT_WEBGL,
        .get_BUFFER_SIZE = &get_BUFFER_SIZE,
        .get_BUFFER_USAGE = &get_BUFFER_USAGE,
        .get_BYTE = &get_BYTE,
        .get_CCW = &get_CCW,
        .get_CLAMP_TO_EDGE = &get_CLAMP_TO_EDGE,
        .get_COLOR_ATTACHMENT0 = &get_COLOR_ATTACHMENT0,
        .get_COLOR_BUFFER_BIT = &get_COLOR_BUFFER_BIT,
        .get_COLOR_CLEAR_VALUE = &get_COLOR_CLEAR_VALUE,
        .get_COLOR_WRITEMASK = &get_COLOR_WRITEMASK,
        .get_COMPILE_STATUS = &get_COMPILE_STATUS,
        .get_COMPRESSED_TEXTURE_FORMATS = &get_COMPRESSED_TEXTURE_FORMATS,
        .get_CONSTANT_ALPHA = &get_CONSTANT_ALPHA,
        .get_CONSTANT_COLOR = &get_CONSTANT_COLOR,
        .get_CONTEXT_LOST_WEBGL = &get_CONTEXT_LOST_WEBGL,
        .get_CULL_FACE = &get_CULL_FACE,
        .get_CULL_FACE_MODE = &get_CULL_FACE_MODE,
        .get_CURRENT_PROGRAM = &get_CURRENT_PROGRAM,
        .get_CURRENT_VERTEX_ATTRIB = &get_CURRENT_VERTEX_ATTRIB,
        .get_CW = &get_CW,
        .get_DECR = &get_DECR,
        .get_DECR_WRAP = &get_DECR_WRAP,
        .get_DELETE_STATUS = &get_DELETE_STATUS,
        .get_DEPTH_ATTACHMENT = &get_DEPTH_ATTACHMENT,
        .get_DEPTH_BITS = &get_DEPTH_BITS,
        .get_DEPTH_BUFFER_BIT = &get_DEPTH_BUFFER_BIT,
        .get_DEPTH_CLEAR_VALUE = &get_DEPTH_CLEAR_VALUE,
        .get_DEPTH_COMPONENT = &get_DEPTH_COMPONENT,
        .get_DEPTH_COMPONENT16 = &get_DEPTH_COMPONENT16,
        .get_DEPTH_FUNC = &get_DEPTH_FUNC,
        .get_DEPTH_RANGE = &get_DEPTH_RANGE,
        .get_DEPTH_STENCIL = &get_DEPTH_STENCIL,
        .get_DEPTH_STENCIL_ATTACHMENT = &get_DEPTH_STENCIL_ATTACHMENT,
        .get_DEPTH_TEST = &get_DEPTH_TEST,
        .get_DEPTH_WRITEMASK = &get_DEPTH_WRITEMASK,
        .get_DITHER = &get_DITHER,
        .get_DONT_CARE = &get_DONT_CARE,
        .get_DST_ALPHA = &get_DST_ALPHA,
        .get_DST_COLOR = &get_DST_COLOR,
        .get_DYNAMIC_DRAW = &get_DYNAMIC_DRAW,
        .get_ELEMENT_ARRAY_BUFFER = &get_ELEMENT_ARRAY_BUFFER,
        .get_ELEMENT_ARRAY_BUFFER_BINDING = &get_ELEMENT_ARRAY_BUFFER_BINDING,
        .get_EQUAL = &get_EQUAL,
        .get_FASTEST = &get_FASTEST,
        .get_FLOAT = &get_FLOAT,
        .get_FLOAT_MAT2 = &get_FLOAT_MAT2,
        .get_FLOAT_MAT3 = &get_FLOAT_MAT3,
        .get_FLOAT_MAT4 = &get_FLOAT_MAT4,
        .get_FLOAT_VEC2 = &get_FLOAT_VEC2,
        .get_FLOAT_VEC3 = &get_FLOAT_VEC3,
        .get_FLOAT_VEC4 = &get_FLOAT_VEC4,
        .get_FRAGMENT_SHADER = &get_FRAGMENT_SHADER,
        .get_FRAMEBUFFER = &get_FRAMEBUFFER,
        .get_FRAMEBUFFER_ATTACHMENT_OBJECT_NAME = &get_FRAMEBUFFER_ATTACHMENT_OBJECT_NAME,
        .get_FRAMEBUFFER_ATTACHMENT_OBJECT_TYPE = &get_FRAMEBUFFER_ATTACHMENT_OBJECT_TYPE,
        .get_FRAMEBUFFER_ATTACHMENT_TEXTURE_CUBE_MAP_FACE = &get_FRAMEBUFFER_ATTACHMENT_TEXTURE_CUBE_MAP_FACE,
        .get_FRAMEBUFFER_ATTACHMENT_TEXTURE_LEVEL = &get_FRAMEBUFFER_ATTACHMENT_TEXTURE_LEVEL,
        .get_FRAMEBUFFER_BINDING = &get_FRAMEBUFFER_BINDING,
        .get_FRAMEBUFFER_COMPLETE = &get_FRAMEBUFFER_COMPLETE,
        .get_FRAMEBUFFER_INCOMPLETE_ATTACHMENT = &get_FRAMEBUFFER_INCOMPLETE_ATTACHMENT,
        .get_FRAMEBUFFER_INCOMPLETE_DIMENSIONS = &get_FRAMEBUFFER_INCOMPLETE_DIMENSIONS,
        .get_FRAMEBUFFER_INCOMPLETE_MISSING_ATTACHMENT = &get_FRAMEBUFFER_INCOMPLETE_MISSING_ATTACHMENT,
        .get_FRAMEBUFFER_UNSUPPORTED = &get_FRAMEBUFFER_UNSUPPORTED,
        .get_FRONT = &get_FRONT,
        .get_FRONT_AND_BACK = &get_FRONT_AND_BACK,
        .get_FRONT_FACE = &get_FRONT_FACE,
        .get_FUNC_ADD = &get_FUNC_ADD,
        .get_FUNC_REVERSE_SUBTRACT = &get_FUNC_REVERSE_SUBTRACT,
        .get_FUNC_SUBTRACT = &get_FUNC_SUBTRACT,
        .get_GENERATE_MIPMAP_HINT = &get_GENERATE_MIPMAP_HINT,
        .get_GEQUAL = &get_GEQUAL,
        .get_GREATER = &get_GREATER,
        .get_GREEN_BITS = &get_GREEN_BITS,
        .get_HIGH_FLOAT = &get_HIGH_FLOAT,
        .get_HIGH_INT = &get_HIGH_INT,
        .get_IMPLEMENTATION_COLOR_READ_FORMAT = &get_IMPLEMENTATION_COLOR_READ_FORMAT,
        .get_IMPLEMENTATION_COLOR_READ_TYPE = &get_IMPLEMENTATION_COLOR_READ_TYPE,
        .get_INCR = &get_INCR,
        .get_INCR_WRAP = &get_INCR_WRAP,
        .get_INT = &get_INT,
        .get_INT_VEC2 = &get_INT_VEC2,
        .get_INT_VEC3 = &get_INT_VEC3,
        .get_INT_VEC4 = &get_INT_VEC4,
        .get_INVALID_ENUM = &get_INVALID_ENUM,
        .get_INVALID_FRAMEBUFFER_OPERATION = &get_INVALID_FRAMEBUFFER_OPERATION,
        .get_INVALID_OPERATION = &get_INVALID_OPERATION,
        .get_INVALID_VALUE = &get_INVALID_VALUE,
        .get_INVERT = &get_INVERT,
        .get_KEEP = &get_KEEP,
        .get_LEQUAL = &get_LEQUAL,
        .get_LESS = &get_LESS,
        .get_LINEAR = &get_LINEAR,
        .get_LINEAR_MIPMAP_LINEAR = &get_LINEAR_MIPMAP_LINEAR,
        .get_LINEAR_MIPMAP_NEAREST = &get_LINEAR_MIPMAP_NEAREST,
        .get_LINES = &get_LINES,
        .get_LINE_LOOP = &get_LINE_LOOP,
        .get_LINE_STRIP = &get_LINE_STRIP,
        .get_LINE_WIDTH = &get_LINE_WIDTH,
        .get_LINK_STATUS = &get_LINK_STATUS,
        .get_LOW_FLOAT = &get_LOW_FLOAT,
        .get_LOW_INT = &get_LOW_INT,
        .get_LUMINANCE = &get_LUMINANCE,
        .get_LUMINANCE_ALPHA = &get_LUMINANCE_ALPHA,
        .get_MAX_COMBINED_TEXTURE_IMAGE_UNITS = &get_MAX_COMBINED_TEXTURE_IMAGE_UNITS,
        .get_MAX_CUBE_MAP_TEXTURE_SIZE = &get_MAX_CUBE_MAP_TEXTURE_SIZE,
        .get_MAX_FRAGMENT_UNIFORM_VECTORS = &get_MAX_FRAGMENT_UNIFORM_VECTORS,
        .get_MAX_RENDERBUFFER_SIZE = &get_MAX_RENDERBUFFER_SIZE,
        .get_MAX_TEXTURE_IMAGE_UNITS = &get_MAX_TEXTURE_IMAGE_UNITS,
        .get_MAX_TEXTURE_SIZE = &get_MAX_TEXTURE_SIZE,
        .get_MAX_VARYING_VECTORS = &get_MAX_VARYING_VECTORS,
        .get_MAX_VERTEX_ATTRIBS = &get_MAX_VERTEX_ATTRIBS,
        .get_MAX_VERTEX_TEXTURE_IMAGE_UNITS = &get_MAX_VERTEX_TEXTURE_IMAGE_UNITS,
        .get_MAX_VERTEX_UNIFORM_VECTORS = &get_MAX_VERTEX_UNIFORM_VECTORS,
        .get_MAX_VIEWPORT_DIMS = &get_MAX_VIEWPORT_DIMS,
        .get_MEDIUM_FLOAT = &get_MEDIUM_FLOAT,
        .get_MEDIUM_INT = &get_MEDIUM_INT,
        .get_MIRRORED_REPEAT = &get_MIRRORED_REPEAT,
        .get_NEAREST = &get_NEAREST,
        .get_NEAREST_MIPMAP_LINEAR = &get_NEAREST_MIPMAP_LINEAR,
        .get_NEAREST_MIPMAP_NEAREST = &get_NEAREST_MIPMAP_NEAREST,
        .get_NEVER = &get_NEVER,
        .get_NICEST = &get_NICEST,
        .get_NONE = &get_NONE,
        .get_NOTEQUAL = &get_NOTEQUAL,
        .get_NO_ERROR = &get_NO_ERROR,
        .get_ONE = &get_ONE,
        .get_ONE_MINUS_CONSTANT_ALPHA = &get_ONE_MINUS_CONSTANT_ALPHA,
        .get_ONE_MINUS_CONSTANT_COLOR = &get_ONE_MINUS_CONSTANT_COLOR,
        .get_ONE_MINUS_DST_ALPHA = &get_ONE_MINUS_DST_ALPHA,
        .get_ONE_MINUS_DST_COLOR = &get_ONE_MINUS_DST_COLOR,
        .get_ONE_MINUS_SRC_ALPHA = &get_ONE_MINUS_SRC_ALPHA,
        .get_ONE_MINUS_SRC_COLOR = &get_ONE_MINUS_SRC_COLOR,
        .get_OUT_OF_MEMORY = &get_OUT_OF_MEMORY,
        .get_PACK_ALIGNMENT = &get_PACK_ALIGNMENT,
        .get_POINTS = &get_POINTS,
        .get_POLYGON_OFFSET_FACTOR = &get_POLYGON_OFFSET_FACTOR,
        .get_POLYGON_OFFSET_FILL = &get_POLYGON_OFFSET_FILL,
        .get_POLYGON_OFFSET_UNITS = &get_POLYGON_OFFSET_UNITS,
        .get_RED_BITS = &get_RED_BITS,
        .get_RENDERBUFFER = &get_RENDERBUFFER,
        .get_RENDERBUFFER_ALPHA_SIZE = &get_RENDERBUFFER_ALPHA_SIZE,
        .get_RENDERBUFFER_BINDING = &get_RENDERBUFFER_BINDING,
        .get_RENDERBUFFER_BLUE_SIZE = &get_RENDERBUFFER_BLUE_SIZE,
        .get_RENDERBUFFER_DEPTH_SIZE = &get_RENDERBUFFER_DEPTH_SIZE,
        .get_RENDERBUFFER_GREEN_SIZE = &get_RENDERBUFFER_GREEN_SIZE,
        .get_RENDERBUFFER_HEIGHT = &get_RENDERBUFFER_HEIGHT,
        .get_RENDERBUFFER_INTERNAL_FORMAT = &get_RENDERBUFFER_INTERNAL_FORMAT,
        .get_RENDERBUFFER_RED_SIZE = &get_RENDERBUFFER_RED_SIZE,
        .get_RENDERBUFFER_STENCIL_SIZE = &get_RENDERBUFFER_STENCIL_SIZE,
        .get_RENDERBUFFER_WIDTH = &get_RENDERBUFFER_WIDTH,
        .get_RENDERER = &get_RENDERER,
        .get_REPEAT = &get_REPEAT,
        .get_REPLACE = &get_REPLACE,
        .get_RGB = &get_RGB,
        .get_RGB565 = &get_RGB565,
        .get_RGB5_A1 = &get_RGB5_A1,
        .get_RGBA = &get_RGBA,
        .get_RGBA4 = &get_RGBA4,
        .get_RGBA8 = &get_RGBA8,
        .get_SAMPLER_2D = &get_SAMPLER_2D,
        .get_SAMPLER_CUBE = &get_SAMPLER_CUBE,
        .get_SAMPLES = &get_SAMPLES,
        .get_SAMPLE_ALPHA_TO_COVERAGE = &get_SAMPLE_ALPHA_TO_COVERAGE,
        .get_SAMPLE_BUFFERS = &get_SAMPLE_BUFFERS,
        .get_SAMPLE_COVERAGE = &get_SAMPLE_COVERAGE,
        .get_SAMPLE_COVERAGE_INVERT = &get_SAMPLE_COVERAGE_INVERT,
        .get_SAMPLE_COVERAGE_VALUE = &get_SAMPLE_COVERAGE_VALUE,
        .get_SCISSOR_BOX = &get_SCISSOR_BOX,
        .get_SCISSOR_TEST = &get_SCISSOR_TEST,
        .get_SHADER_TYPE = &get_SHADER_TYPE,
        .get_SHADING_LANGUAGE_VERSION = &get_SHADING_LANGUAGE_VERSION,
        .get_SHORT = &get_SHORT,
        .get_SRC_ALPHA = &get_SRC_ALPHA,
        .get_SRC_ALPHA_SATURATE = &get_SRC_ALPHA_SATURATE,
        .get_SRC_COLOR = &get_SRC_COLOR,
        .get_STATIC_DRAW = &get_STATIC_DRAW,
        .get_STENCIL_ATTACHMENT = &get_STENCIL_ATTACHMENT,
        .get_STENCIL_BACK_FAIL = &get_STENCIL_BACK_FAIL,
        .get_STENCIL_BACK_FUNC = &get_STENCIL_BACK_FUNC,
        .get_STENCIL_BACK_PASS_DEPTH_FAIL = &get_STENCIL_BACK_PASS_DEPTH_FAIL,
        .get_STENCIL_BACK_PASS_DEPTH_PASS = &get_STENCIL_BACK_PASS_DEPTH_PASS,
        .get_STENCIL_BACK_REF = &get_STENCIL_BACK_REF,
        .get_STENCIL_BACK_VALUE_MASK = &get_STENCIL_BACK_VALUE_MASK,
        .get_STENCIL_BACK_WRITEMASK = &get_STENCIL_BACK_WRITEMASK,
        .get_STENCIL_BITS = &get_STENCIL_BITS,
        .get_STENCIL_BUFFER_BIT = &get_STENCIL_BUFFER_BIT,
        .get_STENCIL_CLEAR_VALUE = &get_STENCIL_CLEAR_VALUE,
        .get_STENCIL_FAIL = &get_STENCIL_FAIL,
        .get_STENCIL_FUNC = &get_STENCIL_FUNC,
        .get_STENCIL_INDEX8 = &get_STENCIL_INDEX8,
        .get_STENCIL_PASS_DEPTH_FAIL = &get_STENCIL_PASS_DEPTH_FAIL,
        .get_STENCIL_PASS_DEPTH_PASS = &get_STENCIL_PASS_DEPTH_PASS,
        .get_STENCIL_REF = &get_STENCIL_REF,
        .get_STENCIL_TEST = &get_STENCIL_TEST,
        .get_STENCIL_VALUE_MASK = &get_STENCIL_VALUE_MASK,
        .get_STENCIL_WRITEMASK = &get_STENCIL_WRITEMASK,
        .get_STREAM_DRAW = &get_STREAM_DRAW,
        .get_SUBPIXEL_BITS = &get_SUBPIXEL_BITS,
        .get_TEXTURE = &get_TEXTURE,
        .get_TEXTURE0 = &get_TEXTURE0,
        .get_TEXTURE1 = &get_TEXTURE1,
        .get_TEXTURE10 = &get_TEXTURE10,
        .get_TEXTURE11 = &get_TEXTURE11,
        .get_TEXTURE12 = &get_TEXTURE12,
        .get_TEXTURE13 = &get_TEXTURE13,
        .get_TEXTURE14 = &get_TEXTURE14,
        .get_TEXTURE15 = &get_TEXTURE15,
        .get_TEXTURE16 = &get_TEXTURE16,
        .get_TEXTURE17 = &get_TEXTURE17,
        .get_TEXTURE18 = &get_TEXTURE18,
        .get_TEXTURE19 = &get_TEXTURE19,
        .get_TEXTURE2 = &get_TEXTURE2,
        .get_TEXTURE20 = &get_TEXTURE20,
        .get_TEXTURE21 = &get_TEXTURE21,
        .get_TEXTURE22 = &get_TEXTURE22,
        .get_TEXTURE23 = &get_TEXTURE23,
        .get_TEXTURE24 = &get_TEXTURE24,
        .get_TEXTURE25 = &get_TEXTURE25,
        .get_TEXTURE26 = &get_TEXTURE26,
        .get_TEXTURE27 = &get_TEXTURE27,
        .get_TEXTURE28 = &get_TEXTURE28,
        .get_TEXTURE29 = &get_TEXTURE29,
        .get_TEXTURE3 = &get_TEXTURE3,
        .get_TEXTURE30 = &get_TEXTURE30,
        .get_TEXTURE31 = &get_TEXTURE31,
        .get_TEXTURE4 = &get_TEXTURE4,
        .get_TEXTURE5 = &get_TEXTURE5,
        .get_TEXTURE6 = &get_TEXTURE6,
        .get_TEXTURE7 = &get_TEXTURE7,
        .get_TEXTURE8 = &get_TEXTURE8,
        .get_TEXTURE9 = &get_TEXTURE9,
        .get_TEXTURE_2D = &get_TEXTURE_2D,
        .get_TEXTURE_BINDING_2D = &get_TEXTURE_BINDING_2D,
        .get_TEXTURE_BINDING_CUBE_MAP = &get_TEXTURE_BINDING_CUBE_MAP,
        .get_TEXTURE_CUBE_MAP = &get_TEXTURE_CUBE_MAP,
        .get_TEXTURE_CUBE_MAP_NEGATIVE_X = &get_TEXTURE_CUBE_MAP_NEGATIVE_X,
        .get_TEXTURE_CUBE_MAP_NEGATIVE_Y = &get_TEXTURE_CUBE_MAP_NEGATIVE_Y,
        .get_TEXTURE_CUBE_MAP_NEGATIVE_Z = &get_TEXTURE_CUBE_MAP_NEGATIVE_Z,
        .get_TEXTURE_CUBE_MAP_POSITIVE_X = &get_TEXTURE_CUBE_MAP_POSITIVE_X,
        .get_TEXTURE_CUBE_MAP_POSITIVE_Y = &get_TEXTURE_CUBE_MAP_POSITIVE_Y,
        .get_TEXTURE_CUBE_MAP_POSITIVE_Z = &get_TEXTURE_CUBE_MAP_POSITIVE_Z,
        .get_TEXTURE_MAG_FILTER = &get_TEXTURE_MAG_FILTER,
        .get_TEXTURE_MIN_FILTER = &get_TEXTURE_MIN_FILTER,
        .get_TEXTURE_WRAP_S = &get_TEXTURE_WRAP_S,
        .get_TEXTURE_WRAP_T = &get_TEXTURE_WRAP_T,
        .get_TRIANGLES = &get_TRIANGLES,
        .get_TRIANGLE_FAN = &get_TRIANGLE_FAN,
        .get_TRIANGLE_STRIP = &get_TRIANGLE_STRIP,
        .get_UNPACK_ALIGNMENT = &get_UNPACK_ALIGNMENT,
        .get_UNPACK_COLORSPACE_CONVERSION_WEBGL = &get_UNPACK_COLORSPACE_CONVERSION_WEBGL,
        .get_UNPACK_FLIP_Y_WEBGL = &get_UNPACK_FLIP_Y_WEBGL,
        .get_UNPACK_PREMULTIPLY_ALPHA_WEBGL = &get_UNPACK_PREMULTIPLY_ALPHA_WEBGL,
        .get_UNSIGNED_BYTE = &get_UNSIGNED_BYTE,
        .get_UNSIGNED_INT = &get_UNSIGNED_INT,
        .get_UNSIGNED_SHORT = &get_UNSIGNED_SHORT,
        .get_UNSIGNED_SHORT_4_4_4_4 = &get_UNSIGNED_SHORT_4_4_4_4,
        .get_UNSIGNED_SHORT_5_5_5_1 = &get_UNSIGNED_SHORT_5_5_5_1,
        .get_UNSIGNED_SHORT_5_6_5 = &get_UNSIGNED_SHORT_5_6_5,
        .get_VALIDATE_STATUS = &get_VALIDATE_STATUS,
        .get_VENDOR = &get_VENDOR,
        .get_VERSION = &get_VERSION,
        .get_VERTEX_ATTRIB_ARRAY_BUFFER_BINDING = &get_VERTEX_ATTRIB_ARRAY_BUFFER_BINDING,
        .get_VERTEX_ATTRIB_ARRAY_ENABLED = &get_VERTEX_ATTRIB_ARRAY_ENABLED,
        .get_VERTEX_ATTRIB_ARRAY_NORMALIZED = &get_VERTEX_ATTRIB_ARRAY_NORMALIZED,
        .get_VERTEX_ATTRIB_ARRAY_POINTER = &get_VERTEX_ATTRIB_ARRAY_POINTER,
        .get_VERTEX_ATTRIB_ARRAY_SIZE = &get_VERTEX_ATTRIB_ARRAY_SIZE,
        .get_VERTEX_ATTRIB_ARRAY_STRIDE = &get_VERTEX_ATTRIB_ARRAY_STRIDE,
        .get_VERTEX_ATTRIB_ARRAY_TYPE = &get_VERTEX_ATTRIB_ARRAY_TYPE,
        .get_VERTEX_SHADER = &get_VERTEX_SHADER,
        .get_VIEWPORT = &get_VIEWPORT,
        .get_ZERO = &get_ZERO,
        .get_canvas = if (implemented.get_canvas) &get_canvas else null,
        .get_drawingBufferColorSpace = if (implemented.get_drawingBufferColorSpace) &get_drawingBufferColorSpace else null,
        .get_drawingBufferFormat = if (implemented.get_drawingBufferFormat) &get_drawingBufferFormat else null,
        .get_drawingBufferHeight = if (implemented.get_drawingBufferHeight) &get_drawingBufferHeight else null,
        .get_drawingBufferWidth = if (implemented.get_drawingBufferWidth) &get_drawingBufferWidth else null,
        .get_unpackColorSpace = if (implemented.get_unpackColorSpace) &get_unpackColorSpace else null,

        .set_drawingBufferColorSpace = if (implemented.set_drawingBufferColorSpace) &set_drawingBufferColorSpace else null,
        .set_unpackColorSpace = if (implemented.set_unpackColorSpace) &set_unpackColorSpace else null,

        .call_activeTexture = if (implemented.call_activeTexture) &call_activeTexture else null,
        .call_attachShader = if (implemented.call_attachShader) &call_attachShader else null,
        .call_bindAttribLocation = if (implemented.call_bindAttribLocation) &call_bindAttribLocation else null,
        .call_bindBuffer = if (implemented.call_bindBuffer) &call_bindBuffer else null,
        .call_bindFramebuffer = if (implemented.call_bindFramebuffer) &call_bindFramebuffer else null,
        .call_bindRenderbuffer = if (implemented.call_bindRenderbuffer) &call_bindRenderbuffer else null,
        .call_bindTexture = if (implemented.call_bindTexture) &call_bindTexture else null,
        .call_blendColor = if (implemented.call_blendColor) &call_blendColor else null,
        .call_blendEquation = if (implemented.call_blendEquation) &call_blendEquation else null,
        .call_blendEquationSeparate = if (implemented.call_blendEquationSeparate) &call_blendEquationSeparate else null,
        .call_blendFunc = if (implemented.call_blendFunc) &call_blendFunc else null,
        .call_blendFuncSeparate = if (implemented.call_blendFuncSeparate) &call_blendFuncSeparate else null,
        .call_bufferData = if (implemented.call_bufferData) &call_bufferData else null,
        .call_bufferSubData = if (implemented.call_bufferSubData) &call_bufferSubData else null,
        .call_checkFramebufferStatus = if (implemented.call_checkFramebufferStatus) &call_checkFramebufferStatus else null,
        .call_clear = if (implemented.call_clear) &call_clear else null,
        .call_clearColor = if (implemented.call_clearColor) &call_clearColor else null,
        .call_clearDepth = if (implemented.call_clearDepth) &call_clearDepth else null,
        .call_clearStencil = if (implemented.call_clearStencil) &call_clearStencil else null,
        .call_colorMask = if (implemented.call_colorMask) &call_colorMask else null,
        .call_compileShader = if (implemented.call_compileShader) &call_compileShader else null,
        .call_compressedTexImage2D = if (implemented.call_compressedTexImage2D) &call_compressedTexImage2D else null,
        .call_compressedTexSubImage2D = if (implemented.call_compressedTexSubImage2D) &call_compressedTexSubImage2D else null,
        .call_copyTexImage2D = if (implemented.call_copyTexImage2D) &call_copyTexImage2D else null,
        .call_copyTexSubImage2D = if (implemented.call_copyTexSubImage2D) &call_copyTexSubImage2D else null,
        .call_createBuffer = if (implemented.call_createBuffer) &call_createBuffer else null,
        .call_createFramebuffer = if (implemented.call_createFramebuffer) &call_createFramebuffer else null,
        .call_createProgram = if (implemented.call_createProgram) &call_createProgram else null,
        .call_createRenderbuffer = if (implemented.call_createRenderbuffer) &call_createRenderbuffer else null,
        .call_createShader = if (implemented.call_createShader) &call_createShader else null,
        .call_createTexture = if (implemented.call_createTexture) &call_createTexture else null,
        .call_cullFace = if (implemented.call_cullFace) &call_cullFace else null,
        .call_deleteBuffer = if (implemented.call_deleteBuffer) &call_deleteBuffer else null,
        .call_deleteFramebuffer = if (implemented.call_deleteFramebuffer) &call_deleteFramebuffer else null,
        .call_deleteProgram = if (implemented.call_deleteProgram) &call_deleteProgram else null,
        .call_deleteRenderbuffer = if (implemented.call_deleteRenderbuffer) &call_deleteRenderbuffer else null,
        .call_deleteShader = if (implemented.call_deleteShader) &call_deleteShader else null,
        .call_deleteTexture = if (implemented.call_deleteTexture) &call_deleteTexture else null,
        .call_depthFunc = if (implemented.call_depthFunc) &call_depthFunc else null,
        .call_depthMask = if (implemented.call_depthMask) &call_depthMask else null,
        .call_depthRange = if (implemented.call_depthRange) &call_depthRange else null,
        .call_detachShader = if (implemented.call_detachShader) &call_detachShader else null,
        .call_disable = if (implemented.call_disable) &call_disable else null,
        .call_disableVertexAttribArray = if (implemented.call_disableVertexAttribArray) &call_disableVertexAttribArray else null,
        .call_drawArrays = if (implemented.call_drawArrays) &call_drawArrays else null,
        .call_drawElements = if (implemented.call_drawElements) &call_drawElements else null,
        .call_drawingBufferStorage = if (implemented.call_drawingBufferStorage) &call_drawingBufferStorage else null,
        .call_enable = if (implemented.call_enable) &call_enable else null,
        .call_enableVertexAttribArray = if (implemented.call_enableVertexAttribArray) &call_enableVertexAttribArray else null,
        .call_finish = if (implemented.call_finish) &call_finish else null,
        .call_flush = if (implemented.call_flush) &call_flush else null,
        .call_framebufferRenderbuffer = if (implemented.call_framebufferRenderbuffer) &call_framebufferRenderbuffer else null,
        .call_framebufferTexture2D = if (implemented.call_framebufferTexture2D) &call_framebufferTexture2D else null,
        .call_frontFace = if (implemented.call_frontFace) &call_frontFace else null,
        .call_generateMipmap = if (implemented.call_generateMipmap) &call_generateMipmap else null,
        .call_getActiveAttrib = if (implemented.call_getActiveAttrib) &call_getActiveAttrib else null,
        .call_getActiveUniform = if (implemented.call_getActiveUniform) &call_getActiveUniform else null,
        .call_getAttachedShaders = if (implemented.call_getAttachedShaders) &call_getAttachedShaders else null,
        .call_getAttribLocation = if (implemented.call_getAttribLocation) &call_getAttribLocation else null,
        .call_getBufferParameter = if (implemented.call_getBufferParameter) &call_getBufferParameter else null,
        .call_getContextAttributes = if (implemented.call_getContextAttributes) &call_getContextAttributes else null,
        .call_getError = if (implemented.call_getError) &call_getError else null,
        .call_getExtension = if (implemented.call_getExtension) &call_getExtension else null,
        .call_getFramebufferAttachmentParameter = if (implemented.call_getFramebufferAttachmentParameter) &call_getFramebufferAttachmentParameter else null,
        .call_getParameter = if (implemented.call_getParameter) &call_getParameter else null,
        .call_getProgramInfoLog = if (implemented.call_getProgramInfoLog) &call_getProgramInfoLog else null,
        .call_getProgramParameter = if (implemented.call_getProgramParameter) &call_getProgramParameter else null,
        .call_getRenderbufferParameter = if (implemented.call_getRenderbufferParameter) &call_getRenderbufferParameter else null,
        .call_getShaderInfoLog = if (implemented.call_getShaderInfoLog) &call_getShaderInfoLog else null,
        .call_getShaderParameter = if (implemented.call_getShaderParameter) &call_getShaderParameter else null,
        .call_getShaderPrecisionFormat = if (implemented.call_getShaderPrecisionFormat) &call_getShaderPrecisionFormat else null,
        .call_getShaderSource = if (implemented.call_getShaderSource) &call_getShaderSource else null,
        .call_getSupportedExtensions = if (implemented.call_getSupportedExtensions) &call_getSupportedExtensions else null,
        .call_getTexParameter = if (implemented.call_getTexParameter) &call_getTexParameter else null,
        .call_getUniform = if (implemented.call_getUniform) &call_getUniform else null,
        .call_getUniformLocation = if (implemented.call_getUniformLocation) &call_getUniformLocation else null,
        .call_getVertexAttrib = if (implemented.call_getVertexAttrib) &call_getVertexAttrib else null,
        .call_getVertexAttribOffset = if (implemented.call_getVertexAttribOffset) &call_getVertexAttribOffset else null,
        .call_hint = if (implemented.call_hint) &call_hint else null,
        .call_isBuffer = if (implemented.call_isBuffer) &call_isBuffer else null,
        .call_isContextLost = if (implemented.call_isContextLost) &call_isContextLost else null,
        .call_isEnabled = if (implemented.call_isEnabled) &call_isEnabled else null,
        .call_isFramebuffer = if (implemented.call_isFramebuffer) &call_isFramebuffer else null,
        .call_isProgram = if (implemented.call_isProgram) &call_isProgram else null,
        .call_isRenderbuffer = if (implemented.call_isRenderbuffer) &call_isRenderbuffer else null,
        .call_isShader = if (implemented.call_isShader) &call_isShader else null,
        .call_isTexture = if (implemented.call_isTexture) &call_isTexture else null,
        .call_lineWidth = if (implemented.call_lineWidth) &call_lineWidth else null,
        .call_linkProgram = if (implemented.call_linkProgram) &call_linkProgram else null,
        .call_makeXRCompatible = if (implemented.call_makeXRCompatible) &call_makeXRCompatible else null,
        .call_pixelStorei = if (implemented.call_pixelStorei) &call_pixelStorei else null,
        .call_polygonOffset = if (implemented.call_polygonOffset) &call_polygonOffset else null,
        .call_readPixels = if (implemented.call_readPixels) &call_readPixels else null,
        .call_renderbufferStorage = if (implemented.call_renderbufferStorage) &call_renderbufferStorage else null,
        .call_sampleCoverage = if (implemented.call_sampleCoverage) &call_sampleCoverage else null,
        .call_scissor = if (implemented.call_scissor) &call_scissor else null,
        .call_shaderSource = if (implemented.call_shaderSource) &call_shaderSource else null,
        .call_stencilFunc = if (implemented.call_stencilFunc) &call_stencilFunc else null,
        .call_stencilFuncSeparate = if (implemented.call_stencilFuncSeparate) &call_stencilFuncSeparate else null,
        .call_stencilMask = if (implemented.call_stencilMask) &call_stencilMask else null,
        .call_stencilMaskSeparate = if (implemented.call_stencilMaskSeparate) &call_stencilMaskSeparate else null,
        .call_stencilOp = if (implemented.call_stencilOp) &call_stencilOp else null,
        .call_stencilOpSeparate = if (implemented.call_stencilOpSeparate) &call_stencilOpSeparate else null,
        .call_texImage2D = if (implemented.call_texImage2D) &call_texImage2D else null,
        .call_texParameterf = if (implemented.call_texParameterf) &call_texParameterf else null,
        .call_texParameteri = if (implemented.call_texParameteri) &call_texParameteri else null,
        .call_texSubImage2D = if (implemented.call_texSubImage2D) &call_texSubImage2D else null,
        .call_uniform1f = if (implemented.call_uniform1f) &call_uniform1f else null,
        .call_uniform1fv = if (implemented.call_uniform1fv) &call_uniform1fv else null,
        .call_uniform1i = if (implemented.call_uniform1i) &call_uniform1i else null,
        .call_uniform1iv = if (implemented.call_uniform1iv) &call_uniform1iv else null,
        .call_uniform2f = if (implemented.call_uniform2f) &call_uniform2f else null,
        .call_uniform2fv = if (implemented.call_uniform2fv) &call_uniform2fv else null,
        .call_uniform2i = if (implemented.call_uniform2i) &call_uniform2i else null,
        .call_uniform2iv = if (implemented.call_uniform2iv) &call_uniform2iv else null,
        .call_uniform3f = if (implemented.call_uniform3f) &call_uniform3f else null,
        .call_uniform3fv = if (implemented.call_uniform3fv) &call_uniform3fv else null,
        .call_uniform3i = if (implemented.call_uniform3i) &call_uniform3i else null,
        .call_uniform3iv = if (implemented.call_uniform3iv) &call_uniform3iv else null,
        .call_uniform4f = if (implemented.call_uniform4f) &call_uniform4f else null,
        .call_uniform4fv = if (implemented.call_uniform4fv) &call_uniform4fv else null,
        .call_uniform4i = if (implemented.call_uniform4i) &call_uniform4i else null,
        .call_uniform4iv = if (implemented.call_uniform4iv) &call_uniform4iv else null,
        .call_uniformMatrix2fv = if (implemented.call_uniformMatrix2fv) &call_uniformMatrix2fv else null,
        .call_uniformMatrix3fv = if (implemented.call_uniformMatrix3fv) &call_uniformMatrix3fv else null,
        .call_uniformMatrix4fv = if (implemented.call_uniformMatrix4fv) &call_uniformMatrix4fv else null,
        .call_useProgram = if (implemented.call_useProgram) &call_useProgram else null,
        .call_validateProgram = if (implemented.call_validateProgram) &call_validateProgram else null,
        .call_vertexAttrib1f = if (implemented.call_vertexAttrib1f) &call_vertexAttrib1f else null,
        .call_vertexAttrib1fv = if (implemented.call_vertexAttrib1fv) &call_vertexAttrib1fv else null,
        .call_vertexAttrib2f = if (implemented.call_vertexAttrib2f) &call_vertexAttrib2f else null,
        .call_vertexAttrib2fv = if (implemented.call_vertexAttrib2fv) &call_vertexAttrib2fv else null,
        .call_vertexAttrib3f = if (implemented.call_vertexAttrib3f) &call_vertexAttrib3f else null,
        .call_vertexAttrib3fv = if (implemented.call_vertexAttrib3fv) &call_vertexAttrib3fv else null,
        .call_vertexAttrib4f = if (implemented.call_vertexAttrib4f) &call_vertexAttrib4f else null,
        .call_vertexAttrib4fv = if (implemented.call_vertexAttrib4fv) &call_vertexAttrib4fv else null,
        .call_vertexAttribPointer = if (implemented.call_vertexAttribPointer) &call_vertexAttribPointer else null,
        .call_viewport = if (implemented.call_viewport) &call_viewport else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("WebGLRenderingContext has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(WebGLRenderingContextImpl, "init") and @hasDecl(WebGLRenderingContextImpl, "initOwn")) @compileError("WebGLRenderingContextImpl defines both init and initOwn");
        if (comptime @hasDecl(WebGLRenderingContextImpl, "init")) return WebGLRenderingContextImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(WebGLRenderingContextImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try WebGLRenderingContextImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(WebGLRenderingContextImpl, "init")) return false;
        if (comptime @hasDecl(WebGLRenderingContextImpl, "construction_args")) {
            inline for (WebGLRenderingContextImpl.construction_args) |arg| {
                if (comptime std.mem.eql(u8, arg, name)) return true;
            }
        }
        return false;
    }

    /// The vtable's destructor: the destruction chain.
    pub fn deinit(instance: *runtime.Instance) void {
        deinitChain(instance);
    }

    /// The destruction chain: the impl's own part (`deinitOwn`), then the
    /// parent interface's - construction in reverse. An impl that still
    /// defines `deinit` chains by hand.
    pub inline fn deinitChain(instance: *runtime.Instance) void {
        if (comptime @hasDecl(WebGLRenderingContextImpl, "deinit") and @hasDecl(WebGLRenderingContextImpl, "deinitOwn")) @compileError("WebGLRenderingContextImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(WebGLRenderingContextImpl, "deinit")) return WebGLRenderingContextImpl.deinit(instance);
        if (comptime @hasDecl(WebGLRenderingContextImpl, "deinitOwn")) WebGLRenderingContextImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "WebGLRenderingContext")) {
            if (comptime @hasDecl(impls.WebGLRenderingContext, "installHooks")) impls.WebGLRenderingContext.installHooks();
        }
    }

    pub const get_canvas = mixins.WebGLRenderingContextBase.get_canvas;

    pub const get_drawingBufferWidth = mixins.WebGLRenderingContextBase.get_drawingBufferWidth;

    pub const get_drawingBufferHeight = mixins.WebGLRenderingContextBase.get_drawingBufferHeight;

    pub const get_drawingBufferFormat = mixins.WebGLRenderingContextBase.get_drawingBufferFormat;

    pub const get_drawingBufferColorSpace = mixins.WebGLRenderingContextBase.get_drawingBufferColorSpace;
    pub const set_drawingBufferColorSpace = mixins.WebGLRenderingContextBase.set_drawingBufferColorSpace;

    pub const get_unpackColorSpace = mixins.WebGLRenderingContextBase.get_unpackColorSpace;
    pub const set_unpackColorSpace = mixins.WebGLRenderingContextBase.set_unpackColorSpace;

    pub const call_generateMipmap = mixins.WebGLRenderingContextBase.call_generateMipmap;

    pub const call_viewport = mixins.WebGLRenderingContextBase.call_viewport;

    pub const call_uniformMatrix4fv = mixins.WebGLRenderingContextOverloads.call_uniformMatrix4fv;

    pub const call_drawElements = mixins.WebGLRenderingContextBase.call_drawElements;

    pub const call_vertexAttrib4f = mixins.WebGLRenderingContextBase.call_vertexAttrib4f;

    pub const call_renderbufferStorage = mixins.WebGLRenderingContextBase.call_renderbufferStorage;

    pub const call_uniformMatrix3fv = mixins.WebGLRenderingContextOverloads.call_uniformMatrix3fv;

    pub const call_bindAttribLocation = mixins.WebGLRenderingContextBase.call_bindAttribLocation;

    pub const call_getVertexAttribOffset = mixins.WebGLRenderingContextBase.call_getVertexAttribOffset;

    pub const call_lineWidth = mixins.WebGLRenderingContextBase.call_lineWidth;

    pub const call_colorMask = mixins.WebGLRenderingContextBase.call_colorMask;

    pub const call_isTexture = mixins.WebGLRenderingContextBase.call_isTexture;

    pub const call_createBuffer = mixins.WebGLRenderingContextBase.call_createBuffer;

    pub const call_getTexParameter = mixins.WebGLRenderingContextBase.call_getTexParameter;

    pub const call_getAttachedShaders = mixins.WebGLRenderingContextBase.call_getAttachedShaders;

    pub const call_stencilOpSeparate = mixins.WebGLRenderingContextBase.call_stencilOpSeparate;

    pub const call_compressedTexImage2D = mixins.WebGLRenderingContextOverloads.call_compressedTexImage2D;

    pub const call_deleteShader = mixins.WebGLRenderingContextBase.call_deleteShader;

    pub const call_getProgramInfoLog = mixins.WebGLRenderingContextBase.call_getProgramInfoLog;

    pub const call_pixelStorei = mixins.WebGLRenderingContextBase.call_pixelStorei;

    pub const call_copyTexSubImage2D = mixins.WebGLRenderingContextBase.call_copyTexSubImage2D;

    pub const call_texParameterf = mixins.WebGLRenderingContextBase.call_texParameterf;

    pub const call_blendFuncSeparate = mixins.WebGLRenderingContextBase.call_blendFuncSeparate;

    pub const call_bufferData = mixins.WebGLRenderingContextOverloads.call_bufferData;

    pub const call_isEnabled = mixins.WebGLRenderingContextBase.call_isEnabled;

    pub const call_drawArrays = mixins.WebGLRenderingContextBase.call_drawArrays;

    pub const call_createRenderbuffer = mixins.WebGLRenderingContextBase.call_createRenderbuffer;

    pub const call_depthMask = mixins.WebGLRenderingContextBase.call_depthMask;

    pub const call_uniform4i = mixins.WebGLRenderingContextBase.call_uniform4i;

    pub const call_blendEquation = mixins.WebGLRenderingContextBase.call_blendEquation;

    pub const call_stencilOp = mixins.WebGLRenderingContextBase.call_stencilOp;

    pub const call_getUniform = mixins.WebGLRenderingContextBase.call_getUniform;

    pub const call_clearStencil = mixins.WebGLRenderingContextBase.call_clearStencil;

    pub const call_disable = mixins.WebGLRenderingContextBase.call_disable;

    pub const call_vertexAttrib1fv = mixins.WebGLRenderingContextBase.call_vertexAttrib1fv;

    pub const call_getBufferParameter = mixins.WebGLRenderingContextBase.call_getBufferParameter;

    pub const call_vertexAttrib2fv = mixins.WebGLRenderingContextBase.call_vertexAttrib2fv;

    pub const call_makeXRCompatible = mixins.WebGLRenderingContextBase.call_makeXRCompatible;

    pub const call_uniform3iv = mixins.WebGLRenderingContextOverloads.call_uniform3iv;

    pub const call_isShader = mixins.WebGLRenderingContextBase.call_isShader;

    pub const call_deleteRenderbuffer = mixins.WebGLRenderingContextBase.call_deleteRenderbuffer;

    pub const call_vertexAttrib1f = mixins.WebGLRenderingContextBase.call_vertexAttrib1f;

    pub const call_compileShader = mixins.WebGLRenderingContextBase.call_compileShader;

    pub const call_getVertexAttrib = mixins.WebGLRenderingContextBase.call_getVertexAttrib;

    pub const call_isBuffer = mixins.WebGLRenderingContextBase.call_isBuffer;

    pub const call_createTexture = mixins.WebGLRenderingContextBase.call_createTexture;

    pub const call_blendFunc = mixins.WebGLRenderingContextBase.call_blendFunc;

    pub const call_uniform1f = mixins.WebGLRenderingContextBase.call_uniform1f;

    pub const call_isContextLost = mixins.WebGLRenderingContextBase.call_isContextLost;

    pub const call_getContextAttributes = mixins.WebGLRenderingContextBase.call_getContextAttributes;

    pub const call_getParameter = mixins.WebGLRenderingContextBase.call_getParameter;

    pub const call_sampleCoverage = mixins.WebGLRenderingContextBase.call_sampleCoverage;

    pub const call_texParameteri = mixins.WebGLRenderingContextBase.call_texParameteri;

    pub const call_framebufferTexture2D = mixins.WebGLRenderingContextBase.call_framebufferTexture2D;

    pub const call_polygonOffset = mixins.WebGLRenderingContextBase.call_polygonOffset;

    pub const call_cullFace = mixins.WebGLRenderingContextBase.call_cullFace;

    pub const call_stencilMask = mixins.WebGLRenderingContextBase.call_stencilMask;

    pub const call_clearColor = mixins.WebGLRenderingContextBase.call_clearColor;

    pub const call_enableVertexAttribArray = mixins.WebGLRenderingContextBase.call_enableVertexAttribArray;

    pub const call_flush = mixins.WebGLRenderingContextBase.call_flush;

    pub const call_getSupportedExtensions = mixins.WebGLRenderingContextBase.call_getSupportedExtensions;

    pub const call_attachShader = mixins.WebGLRenderingContextBase.call_attachShader;

    pub const call_deleteFramebuffer = mixins.WebGLRenderingContextBase.call_deleteFramebuffer;

    pub const call_getShaderInfoLog = mixins.WebGLRenderingContextBase.call_getShaderInfoLog;

    pub const call_hint = mixins.WebGLRenderingContextBase.call_hint;

    pub const call_vertexAttrib4fv = mixins.WebGLRenderingContextBase.call_vertexAttrib4fv;

    pub const call_bindTexture = mixins.WebGLRenderingContextBase.call_bindTexture;

    pub const call_copyTexImage2D = mixins.WebGLRenderingContextBase.call_copyTexImage2D;

    pub const call_getProgramParameter = mixins.WebGLRenderingContextBase.call_getProgramParameter;

    pub const call_stencilFuncSeparate = mixins.WebGLRenderingContextBase.call_stencilFuncSeparate;

    pub const call_uniform2i = mixins.WebGLRenderingContextBase.call_uniform2i;

    pub const call_activeTexture = mixins.WebGLRenderingContextBase.call_activeTexture;

    pub const call_deleteBuffer = mixins.WebGLRenderingContextBase.call_deleteBuffer;

    pub const call_shaderSource = mixins.WebGLRenderingContextBase.call_shaderSource;

    pub const call_bufferSubData = mixins.WebGLRenderingContextOverloads.call_bufferSubData;

    pub const call_scissor = mixins.WebGLRenderingContextBase.call_scissor;

    pub const call_uniform4f = mixins.WebGLRenderingContextBase.call_uniform4f;

    pub const call_depthRange = mixins.WebGLRenderingContextBase.call_depthRange;

    pub const call_clear = mixins.WebGLRenderingContextBase.call_clear;

    pub const call_deleteTexture = mixins.WebGLRenderingContextBase.call_deleteTexture;

    pub const call_linkProgram = mixins.WebGLRenderingContextBase.call_linkProgram;

    pub const call_framebufferRenderbuffer = mixins.WebGLRenderingContextBase.call_framebufferRenderbuffer;

    pub const call_frontFace = mixins.WebGLRenderingContextBase.call_frontFace;

    pub const call_uniform3f = mixins.WebGLRenderingContextBase.call_uniform3f;

    pub const call_validateProgram = mixins.WebGLRenderingContextBase.call_validateProgram;

    pub const call_vertexAttribPointer = mixins.WebGLRenderingContextBase.call_vertexAttribPointer;

    pub const call_compressedTexSubImage2D = mixins.WebGLRenderingContextOverloads.call_compressedTexSubImage2D;

    pub const call_createProgram = mixins.WebGLRenderingContextBase.call_createProgram;

    pub const call_uniformMatrix2fv = mixins.WebGLRenderingContextOverloads.call_uniformMatrix2fv;

    pub const call_disableVertexAttribArray = mixins.WebGLRenderingContextBase.call_disableVertexAttribArray;

    pub const call_blendEquationSeparate = mixins.WebGLRenderingContextBase.call_blendEquationSeparate;

    pub const call_uniform3i = mixins.WebGLRenderingContextBase.call_uniform3i;

    pub const call_vertexAttrib3f = mixins.WebGLRenderingContextBase.call_vertexAttrib3f;

    pub const call_getActiveAttrib = mixins.WebGLRenderingContextBase.call_getActiveAttrib;

    pub const call_getShaderSource = mixins.WebGLRenderingContextBase.call_getShaderSource;

    pub const call_blendColor = mixins.WebGLRenderingContextBase.call_blendColor;

    pub const call_uniform1fv = mixins.WebGLRenderingContextOverloads.call_uniform1fv;

    pub const call_texSubImage2D = mixins.WebGLRenderingContextOverloads.call_texSubImage2D;

    pub const call_stencilFunc = mixins.WebGLRenderingContextBase.call_stencilFunc;

    pub const call_checkFramebufferStatus = mixins.WebGLRenderingContextBase.call_checkFramebufferStatus;

    pub const call_uniform4iv = mixins.WebGLRenderingContextOverloads.call_uniform4iv;

    pub const call_bindBuffer = mixins.WebGLRenderingContextBase.call_bindBuffer;

    pub const call_readPixels = mixins.WebGLRenderingContextOverloads.call_readPixels;

    pub const call_getExtension = mixins.WebGLRenderingContextBase.call_getExtension;

    pub const call_getShaderPrecisionFormat = mixins.WebGLRenderingContextBase.call_getShaderPrecisionFormat;

    pub const call_isProgram = mixins.WebGLRenderingContextBase.call_isProgram;

    pub const call_uniform3fv = mixins.WebGLRenderingContextOverloads.call_uniform3fv;

    pub const call_uniform2f = mixins.WebGLRenderingContextBase.call_uniform2f;

    pub const call_isFramebuffer = mixins.WebGLRenderingContextBase.call_isFramebuffer;

    pub const call_finish = mixins.WebGLRenderingContextBase.call_finish;

    pub const call_getAttribLocation = mixins.WebGLRenderingContextBase.call_getAttribLocation;

    pub const call_texImage2D = mixins.WebGLRenderingContextOverloads.call_texImage2D;

    pub const call_isRenderbuffer = mixins.WebGLRenderingContextBase.call_isRenderbuffer;

    pub const call_getActiveUniform = mixins.WebGLRenderingContextBase.call_getActiveUniform;

    pub const call_vertexAttrib3fv = mixins.WebGLRenderingContextBase.call_vertexAttrib3fv;

    pub const call_getShaderParameter = mixins.WebGLRenderingContextBase.call_getShaderParameter;

    pub const call_uniform4fv = mixins.WebGLRenderingContextOverloads.call_uniform4fv;

    pub const call_uniform1iv = mixins.WebGLRenderingContextOverloads.call_uniform1iv;

    pub const call_bindRenderbuffer = mixins.WebGLRenderingContextBase.call_bindRenderbuffer;

    pub const call_uniform2iv = mixins.WebGLRenderingContextOverloads.call_uniform2iv;

    pub const call_deleteProgram = mixins.WebGLRenderingContextBase.call_deleteProgram;

    pub const call_createShader = mixins.WebGLRenderingContextBase.call_createShader;

    pub const call_uniform2fv = mixins.WebGLRenderingContextOverloads.call_uniform2fv;

    pub const call_enable = mixins.WebGLRenderingContextBase.call_enable;

    pub const call_uniform1i = mixins.WebGLRenderingContextBase.call_uniform1i;

    pub const call_bindFramebuffer = mixins.WebGLRenderingContextBase.call_bindFramebuffer;

    pub const call_createFramebuffer = mixins.WebGLRenderingContextBase.call_createFramebuffer;

    pub const call_depthFunc = mixins.WebGLRenderingContextBase.call_depthFunc;

    pub const call_getUniformLocation = mixins.WebGLRenderingContextBase.call_getUniformLocation;

    pub const call_stencilMaskSeparate = mixins.WebGLRenderingContextBase.call_stencilMaskSeparate;

    pub const call_useProgram = mixins.WebGLRenderingContextBase.call_useProgram;

    pub const call_vertexAttrib2f = mixins.WebGLRenderingContextBase.call_vertexAttrib2f;

    pub const call_drawingBufferStorage = mixins.WebGLRenderingContextBase.call_drawingBufferStorage;

    pub const call_getRenderbufferParameter = mixins.WebGLRenderingContextBase.call_getRenderbufferParameter;

    pub const call_detachShader = mixins.WebGLRenderingContextBase.call_detachShader;

    pub const call_clearDepth = mixins.WebGLRenderingContextBase.call_clearDepth;

    pub const call_getError = mixins.WebGLRenderingContextBase.call_getError;

    pub const call_getFramebufferAttachmentParameter = mixins.WebGLRenderingContextBase.call_getFramebufferAttachmentParameter;

    pub const call_bufferData__1 = mixins.WebGLRenderingContextOverloads.call_bufferData__1;

    pub const call_texSubImage2D__1 = mixins.WebGLRenderingContextOverloads.call_texSubImage2D__1;

    pub const call_texImage2D__1 = mixins.WebGLRenderingContextOverloads.call_texImage2D__1;

    /// WebIDL overload sets: every overload of each overloaded operation,
    /// in IDL order, for the overload resolution algorithm
    /// (webidl.overload_resolution). The binding is installed for the first
    /// overload and forwards to the one the arguments select.
    pub const overloads = .{
        .{ "bufferData", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_bufferData", .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} } } },
            .{ .function = "call_bufferData__1", .implemented = @hasDecl(@import("impls").WebGLRenderingContextOverloads, "call_bufferData__1"), .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{ .array_buffer, .{ .typed_array = "Int8Array" }, .{ .typed_array = "Int16Array" }, .{ .typed_array = "Int32Array" }, .{ .typed_array = "Uint8Array" }, .{ .typed_array = "Uint16Array" }, .{ .typed_array = "Uint32Array" }, .{ .typed_array = "Uint8ClampedArray" }, .{ .typed_array = "BigInt64Array" }, .{ .typed_array = "BigUint64Array" }, .{ .typed_array = "Float16Array" }, .{ .typed_array = "Float32Array" }, .{ .typed_array = "Float64Array" }, .data_view }, .nullable = true }, .{ .kinds = &.{.numeric} } } },
        } },
        .{ "texSubImage2D", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_texSubImage2D", .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{ .{ .typed_array = "Int8Array" }, .{ .typed_array = "Int16Array" }, .{ .typed_array = "Int32Array" }, .{ .typed_array = "Uint8Array" }, .{ .typed_array = "Uint16Array" }, .{ .typed_array = "Uint32Array" }, .{ .typed_array = "Uint8ClampedArray" }, .{ .typed_array = "BigInt64Array" }, .{ .typed_array = "BigUint64Array" }, .{ .typed_array = "Float16Array" }, .{ .typed_array = "Float32Array" }, .{ .typed_array = "Float64Array" }, .data_view }, .nullable = true } } },
            .{ .function = "call_texSubImage2D__1", .implemented = @hasDecl(@import("impls").WebGLRenderingContextOverloads, "call_texSubImage2D__1"), .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{ (if (@hasDecl(@import("interfaces"), "ImageBitmap")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageBitmap.State) } else .other), (if (@hasDecl(@import("interfaces"), "ImageData")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageData.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLImageElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLImageElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLCanvasElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLCanvasElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLVideoElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLVideoElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "OffscreenCanvas")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").OffscreenCanvas.State) } else .other), (if (@hasDecl(@import("interfaces"), "VideoFrame")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").VideoFrame.State) } else .other) } } } },
        } },
        .{ "texImage2D", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_texImage2D", .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{ .{ .typed_array = "Int8Array" }, .{ .typed_array = "Int16Array" }, .{ .typed_array = "Int32Array" }, .{ .typed_array = "Uint8Array" }, .{ .typed_array = "Uint16Array" }, .{ .typed_array = "Uint32Array" }, .{ .typed_array = "Uint8ClampedArray" }, .{ .typed_array = "BigInt64Array" }, .{ .typed_array = "BigUint64Array" }, .{ .typed_array = "Float16Array" }, .{ .typed_array = "Float32Array" }, .{ .typed_array = "Float64Array" }, .data_view }, .nullable = true } } },
            .{ .function = "call_texImage2D__1", .implemented = @hasDecl(@import("impls").WebGLRenderingContextOverloads, "call_texImage2D__1"), .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{ (if (@hasDecl(@import("interfaces"), "ImageBitmap")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageBitmap.State) } else .other), (if (@hasDecl(@import("interfaces"), "ImageData")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageData.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLImageElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLImageElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLCanvasElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLCanvasElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLVideoElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLVideoElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "OffscreenCanvas")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").OffscreenCanvas.State) } else .other), (if (@hasDecl(@import("interfaces"), "VideoFrame")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").VideoFrame.State) } else .other) } } } },
        } },
    };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_uniformMatrix4fv", 0, "WebGLUniformLocation" },
        .{ "call_uniformMatrix3fv", 0, "WebGLUniformLocation" },
        .{ "call_bindAttribLocation", 0, "WebGLProgram" },
        .{ "call_isTexture", 0, "WebGLTexture" },
        .{ "call_getAttachedShaders", 0, "WebGLProgram" },
        .{ "call_deleteShader", 0, "WebGLShader" },
        .{ "call_getProgramInfoLog", 0, "WebGLProgram" },
        .{ "call_uniform4i", 0, "WebGLUniformLocation" },
        .{ "call_getUniform", 0, "WebGLProgram" },
        .{ "call_getUniform", 1, "WebGLUniformLocation" },
        .{ "call_uniform3iv", 0, "WebGLUniformLocation" },
        .{ "call_isShader", 0, "WebGLShader" },
        .{ "call_deleteRenderbuffer", 0, "WebGLRenderbuffer" },
        .{ "call_compileShader", 0, "WebGLShader" },
        .{ "call_isBuffer", 0, "WebGLBuffer" },
        .{ "call_uniform1f", 0, "WebGLUniformLocation" },
        .{ "call_framebufferTexture2D", 3, "WebGLTexture" },
        .{ "call_attachShader", 0, "WebGLProgram" },
        .{ "call_attachShader", 1, "WebGLShader" },
        .{ "call_deleteFramebuffer", 0, "WebGLFramebuffer" },
        .{ "call_getShaderInfoLog", 0, "WebGLShader" },
        .{ "call_bindTexture", 1, "WebGLTexture" },
        .{ "call_getProgramParameter", 0, "WebGLProgram" },
        .{ "call_uniform2i", 0, "WebGLUniformLocation" },
        .{ "call_deleteBuffer", 0, "WebGLBuffer" },
        .{ "call_shaderSource", 0, "WebGLShader" },
        .{ "call_uniform4f", 0, "WebGLUniformLocation" },
        .{ "call_deleteTexture", 0, "WebGLTexture" },
        .{ "call_linkProgram", 0, "WebGLProgram" },
        .{ "call_framebufferRenderbuffer", 3, "WebGLRenderbuffer" },
        .{ "call_uniform3f", 0, "WebGLUniformLocation" },
        .{ "call_validateProgram", 0, "WebGLProgram" },
        .{ "call_uniformMatrix2fv", 0, "WebGLUniformLocation" },
        .{ "call_uniform3i", 0, "WebGLUniformLocation" },
        .{ "call_getActiveAttrib", 0, "WebGLProgram" },
        .{ "call_getShaderSource", 0, "WebGLShader" },
        .{ "call_uniform1fv", 0, "WebGLUniformLocation" },
        .{ "call_uniform4iv", 0, "WebGLUniformLocation" },
        .{ "call_bindBuffer", 1, "WebGLBuffer" },
        .{ "call_isProgram", 0, "WebGLProgram" },
        .{ "call_uniform3fv", 0, "WebGLUniformLocation" },
        .{ "call_uniform2f", 0, "WebGLUniformLocation" },
        .{ "call_isFramebuffer", 0, "WebGLFramebuffer" },
        .{ "call_getAttribLocation", 0, "WebGLProgram" },
        .{ "call_isRenderbuffer", 0, "WebGLRenderbuffer" },
        .{ "call_getActiveUniform", 0, "WebGLProgram" },
        .{ "call_getShaderParameter", 0, "WebGLShader" },
        .{ "call_uniform4fv", 0, "WebGLUniformLocation" },
        .{ "call_uniform1iv", 0, "WebGLUniformLocation" },
        .{ "call_bindRenderbuffer", 1, "WebGLRenderbuffer" },
        .{ "call_uniform2iv", 0, "WebGLUniformLocation" },
        .{ "call_deleteProgram", 0, "WebGLProgram" },
        .{ "call_uniform2fv", 0, "WebGLUniformLocation" },
        .{ "call_uniform1i", 0, "WebGLUniformLocation" },
        .{ "call_bindFramebuffer", 1, "WebGLFramebuffer" },
        .{ "call_getUniformLocation", 0, "WebGLProgram" },
        .{ "call_useProgram", 0, "WebGLProgram" },
        .{ "call_detachShader", 0, "WebGLProgram" },
        .{ "call_detachShader", 1, "WebGLShader" },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_makeXRCompatible",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_canvas = mixins.WebGLRenderingContextBase.implemented.get_canvas,
        .get_drawingBufferWidth = mixins.WebGLRenderingContextBase.implemented.get_drawingBufferWidth,
        .get_drawingBufferHeight = mixins.WebGLRenderingContextBase.implemented.get_drawingBufferHeight,
        .get_drawingBufferFormat = mixins.WebGLRenderingContextBase.implemented.get_drawingBufferFormat,
        .get_drawingBufferColorSpace = mixins.WebGLRenderingContextBase.implemented.get_drawingBufferColorSpace,
        .set_drawingBufferColorSpace = mixins.WebGLRenderingContextBase.implemented.set_drawingBufferColorSpace,
        .get_unpackColorSpace = mixins.WebGLRenderingContextBase.implemented.get_unpackColorSpace,
        .set_unpackColorSpace = mixins.WebGLRenderingContextBase.implemented.set_unpackColorSpace,
        .call_generateMipmap = mixins.WebGLRenderingContextBase.implemented.call_generateMipmap,
        .call_viewport = mixins.WebGLRenderingContextBase.implemented.call_viewport,
        .call_uniformMatrix4fv = mixins.WebGLRenderingContextOverloads.implemented.call_uniformMatrix4fv,
        .call_drawElements = mixins.WebGLRenderingContextBase.implemented.call_drawElements,
        .call_vertexAttrib4f = mixins.WebGLRenderingContextBase.implemented.call_vertexAttrib4f,
        .call_renderbufferStorage = mixins.WebGLRenderingContextBase.implemented.call_renderbufferStorage,
        .call_uniformMatrix3fv = mixins.WebGLRenderingContextOverloads.implemented.call_uniformMatrix3fv,
        .call_bindAttribLocation = mixins.WebGLRenderingContextBase.implemented.call_bindAttribLocation,
        .call_getVertexAttribOffset = mixins.WebGLRenderingContextBase.implemented.call_getVertexAttribOffset,
        .call_lineWidth = mixins.WebGLRenderingContextBase.implemented.call_lineWidth,
        .call_colorMask = mixins.WebGLRenderingContextBase.implemented.call_colorMask,
        .call_isTexture = mixins.WebGLRenderingContextBase.implemented.call_isTexture,
        .call_createBuffer = mixins.WebGLRenderingContextBase.implemented.call_createBuffer,
        .call_getTexParameter = mixins.WebGLRenderingContextBase.implemented.call_getTexParameter,
        .call_getAttachedShaders = mixins.WebGLRenderingContextBase.implemented.call_getAttachedShaders,
        .call_stencilOpSeparate = mixins.WebGLRenderingContextBase.implemented.call_stencilOpSeparate,
        .call_compressedTexImage2D = mixins.WebGLRenderingContextOverloads.implemented.call_compressedTexImage2D,
        .call_deleteShader = mixins.WebGLRenderingContextBase.implemented.call_deleteShader,
        .call_getProgramInfoLog = mixins.WebGLRenderingContextBase.implemented.call_getProgramInfoLog,
        .call_pixelStorei = mixins.WebGLRenderingContextBase.implemented.call_pixelStorei,
        .call_copyTexSubImage2D = mixins.WebGLRenderingContextBase.implemented.call_copyTexSubImage2D,
        .call_texParameterf = mixins.WebGLRenderingContextBase.implemented.call_texParameterf,
        .call_blendFuncSeparate = mixins.WebGLRenderingContextBase.implemented.call_blendFuncSeparate,
        .call_bufferData = mixins.WebGLRenderingContextOverloads.implemented.call_bufferData,
        .call_isEnabled = mixins.WebGLRenderingContextBase.implemented.call_isEnabled,
        .call_drawArrays = mixins.WebGLRenderingContextBase.implemented.call_drawArrays,
        .call_createRenderbuffer = mixins.WebGLRenderingContextBase.implemented.call_createRenderbuffer,
        .call_depthMask = mixins.WebGLRenderingContextBase.implemented.call_depthMask,
        .call_uniform4i = mixins.WebGLRenderingContextBase.implemented.call_uniform4i,
        .call_blendEquation = mixins.WebGLRenderingContextBase.implemented.call_blendEquation,
        .call_stencilOp = mixins.WebGLRenderingContextBase.implemented.call_stencilOp,
        .call_getUniform = mixins.WebGLRenderingContextBase.implemented.call_getUniform,
        .call_clearStencil = mixins.WebGLRenderingContextBase.implemented.call_clearStencil,
        .call_disable = mixins.WebGLRenderingContextBase.implemented.call_disable,
        .call_vertexAttrib1fv = mixins.WebGLRenderingContextBase.implemented.call_vertexAttrib1fv,
        .call_getBufferParameter = mixins.WebGLRenderingContextBase.implemented.call_getBufferParameter,
        .call_vertexAttrib2fv = mixins.WebGLRenderingContextBase.implemented.call_vertexAttrib2fv,
        .call_makeXRCompatible = mixins.WebGLRenderingContextBase.implemented.call_makeXRCompatible,
        .call_uniform3iv = mixins.WebGLRenderingContextOverloads.implemented.call_uniform3iv,
        .call_isShader = mixins.WebGLRenderingContextBase.implemented.call_isShader,
        .call_deleteRenderbuffer = mixins.WebGLRenderingContextBase.implemented.call_deleteRenderbuffer,
        .call_vertexAttrib1f = mixins.WebGLRenderingContextBase.implemented.call_vertexAttrib1f,
        .call_compileShader = mixins.WebGLRenderingContextBase.implemented.call_compileShader,
        .call_getVertexAttrib = mixins.WebGLRenderingContextBase.implemented.call_getVertexAttrib,
        .call_isBuffer = mixins.WebGLRenderingContextBase.implemented.call_isBuffer,
        .call_createTexture = mixins.WebGLRenderingContextBase.implemented.call_createTexture,
        .call_blendFunc = mixins.WebGLRenderingContextBase.implemented.call_blendFunc,
        .call_uniform1f = mixins.WebGLRenderingContextBase.implemented.call_uniform1f,
        .call_isContextLost = mixins.WebGLRenderingContextBase.implemented.call_isContextLost,
        .call_getContextAttributes = mixins.WebGLRenderingContextBase.implemented.call_getContextAttributes,
        .call_getParameter = mixins.WebGLRenderingContextBase.implemented.call_getParameter,
        .call_sampleCoverage = mixins.WebGLRenderingContextBase.implemented.call_sampleCoverage,
        .call_texParameteri = mixins.WebGLRenderingContextBase.implemented.call_texParameteri,
        .call_framebufferTexture2D = mixins.WebGLRenderingContextBase.implemented.call_framebufferTexture2D,
        .call_polygonOffset = mixins.WebGLRenderingContextBase.implemented.call_polygonOffset,
        .call_cullFace = mixins.WebGLRenderingContextBase.implemented.call_cullFace,
        .call_stencilMask = mixins.WebGLRenderingContextBase.implemented.call_stencilMask,
        .call_clearColor = mixins.WebGLRenderingContextBase.implemented.call_clearColor,
        .call_enableVertexAttribArray = mixins.WebGLRenderingContextBase.implemented.call_enableVertexAttribArray,
        .call_flush = mixins.WebGLRenderingContextBase.implemented.call_flush,
        .call_getSupportedExtensions = mixins.WebGLRenderingContextBase.implemented.call_getSupportedExtensions,
        .call_attachShader = mixins.WebGLRenderingContextBase.implemented.call_attachShader,
        .call_deleteFramebuffer = mixins.WebGLRenderingContextBase.implemented.call_deleteFramebuffer,
        .call_getShaderInfoLog = mixins.WebGLRenderingContextBase.implemented.call_getShaderInfoLog,
        .call_hint = mixins.WebGLRenderingContextBase.implemented.call_hint,
        .call_vertexAttrib4fv = mixins.WebGLRenderingContextBase.implemented.call_vertexAttrib4fv,
        .call_bindTexture = mixins.WebGLRenderingContextBase.implemented.call_bindTexture,
        .call_copyTexImage2D = mixins.WebGLRenderingContextBase.implemented.call_copyTexImage2D,
        .call_getProgramParameter = mixins.WebGLRenderingContextBase.implemented.call_getProgramParameter,
        .call_stencilFuncSeparate = mixins.WebGLRenderingContextBase.implemented.call_stencilFuncSeparate,
        .call_uniform2i = mixins.WebGLRenderingContextBase.implemented.call_uniform2i,
        .call_activeTexture = mixins.WebGLRenderingContextBase.implemented.call_activeTexture,
        .call_deleteBuffer = mixins.WebGLRenderingContextBase.implemented.call_deleteBuffer,
        .call_shaderSource = mixins.WebGLRenderingContextBase.implemented.call_shaderSource,
        .call_bufferSubData = mixins.WebGLRenderingContextOverloads.implemented.call_bufferSubData,
        .call_scissor = mixins.WebGLRenderingContextBase.implemented.call_scissor,
        .call_uniform4f = mixins.WebGLRenderingContextBase.implemented.call_uniform4f,
        .call_depthRange = mixins.WebGLRenderingContextBase.implemented.call_depthRange,
        .call_clear = mixins.WebGLRenderingContextBase.implemented.call_clear,
        .call_deleteTexture = mixins.WebGLRenderingContextBase.implemented.call_deleteTexture,
        .call_linkProgram = mixins.WebGLRenderingContextBase.implemented.call_linkProgram,
        .call_framebufferRenderbuffer = mixins.WebGLRenderingContextBase.implemented.call_framebufferRenderbuffer,
        .call_frontFace = mixins.WebGLRenderingContextBase.implemented.call_frontFace,
        .call_uniform3f = mixins.WebGLRenderingContextBase.implemented.call_uniform3f,
        .call_validateProgram = mixins.WebGLRenderingContextBase.implemented.call_validateProgram,
        .call_vertexAttribPointer = mixins.WebGLRenderingContextBase.implemented.call_vertexAttribPointer,
        .call_compressedTexSubImage2D = mixins.WebGLRenderingContextOverloads.implemented.call_compressedTexSubImage2D,
        .call_createProgram = mixins.WebGLRenderingContextBase.implemented.call_createProgram,
        .call_uniformMatrix2fv = mixins.WebGLRenderingContextOverloads.implemented.call_uniformMatrix2fv,
        .call_disableVertexAttribArray = mixins.WebGLRenderingContextBase.implemented.call_disableVertexAttribArray,
        .call_blendEquationSeparate = mixins.WebGLRenderingContextBase.implemented.call_blendEquationSeparate,
        .call_uniform3i = mixins.WebGLRenderingContextBase.implemented.call_uniform3i,
        .call_vertexAttrib3f = mixins.WebGLRenderingContextBase.implemented.call_vertexAttrib3f,
        .call_getActiveAttrib = mixins.WebGLRenderingContextBase.implemented.call_getActiveAttrib,
        .call_getShaderSource = mixins.WebGLRenderingContextBase.implemented.call_getShaderSource,
        .call_blendColor = mixins.WebGLRenderingContextBase.implemented.call_blendColor,
        .call_uniform1fv = mixins.WebGLRenderingContextOverloads.implemented.call_uniform1fv,
        .call_texSubImage2D = mixins.WebGLRenderingContextOverloads.implemented.call_texSubImage2D,
        .call_stencilFunc = mixins.WebGLRenderingContextBase.implemented.call_stencilFunc,
        .call_checkFramebufferStatus = mixins.WebGLRenderingContextBase.implemented.call_checkFramebufferStatus,
        .call_uniform4iv = mixins.WebGLRenderingContextOverloads.implemented.call_uniform4iv,
        .call_bindBuffer = mixins.WebGLRenderingContextBase.implemented.call_bindBuffer,
        .call_readPixels = mixins.WebGLRenderingContextOverloads.implemented.call_readPixels,
        .call_getExtension = mixins.WebGLRenderingContextBase.implemented.call_getExtension,
        .call_getShaderPrecisionFormat = mixins.WebGLRenderingContextBase.implemented.call_getShaderPrecisionFormat,
        .call_isProgram = mixins.WebGLRenderingContextBase.implemented.call_isProgram,
        .call_uniform3fv = mixins.WebGLRenderingContextOverloads.implemented.call_uniform3fv,
        .call_uniform2f = mixins.WebGLRenderingContextBase.implemented.call_uniform2f,
        .call_isFramebuffer = mixins.WebGLRenderingContextBase.implemented.call_isFramebuffer,
        .call_finish = mixins.WebGLRenderingContextBase.implemented.call_finish,
        .call_getAttribLocation = mixins.WebGLRenderingContextBase.implemented.call_getAttribLocation,
        .call_texImage2D = mixins.WebGLRenderingContextOverloads.implemented.call_texImage2D,
        .call_isRenderbuffer = mixins.WebGLRenderingContextBase.implemented.call_isRenderbuffer,
        .call_getActiveUniform = mixins.WebGLRenderingContextBase.implemented.call_getActiveUniform,
        .call_vertexAttrib3fv = mixins.WebGLRenderingContextBase.implemented.call_vertexAttrib3fv,
        .call_getShaderParameter = mixins.WebGLRenderingContextBase.implemented.call_getShaderParameter,
        .call_uniform4fv = mixins.WebGLRenderingContextOverloads.implemented.call_uniform4fv,
        .call_uniform1iv = mixins.WebGLRenderingContextOverloads.implemented.call_uniform1iv,
        .call_bindRenderbuffer = mixins.WebGLRenderingContextBase.implemented.call_bindRenderbuffer,
        .call_uniform2iv = mixins.WebGLRenderingContextOverloads.implemented.call_uniform2iv,
        .call_deleteProgram = mixins.WebGLRenderingContextBase.implemented.call_deleteProgram,
        .call_createShader = mixins.WebGLRenderingContextBase.implemented.call_createShader,
        .call_uniform2fv = mixins.WebGLRenderingContextOverloads.implemented.call_uniform2fv,
        .call_enable = mixins.WebGLRenderingContextBase.implemented.call_enable,
        .call_uniform1i = mixins.WebGLRenderingContextBase.implemented.call_uniform1i,
        .call_bindFramebuffer = mixins.WebGLRenderingContextBase.implemented.call_bindFramebuffer,
        .call_createFramebuffer = mixins.WebGLRenderingContextBase.implemented.call_createFramebuffer,
        .call_depthFunc = mixins.WebGLRenderingContextBase.implemented.call_depthFunc,
        .call_getUniformLocation = mixins.WebGLRenderingContextBase.implemented.call_getUniformLocation,
        .call_stencilMaskSeparate = mixins.WebGLRenderingContextBase.implemented.call_stencilMaskSeparate,
        .call_useProgram = mixins.WebGLRenderingContextBase.implemented.call_useProgram,
        .call_vertexAttrib2f = mixins.WebGLRenderingContextBase.implemented.call_vertexAttrib2f,
        .call_drawingBufferStorage = mixins.WebGLRenderingContextBase.implemented.call_drawingBufferStorage,
        .call_getRenderbufferParameter = mixins.WebGLRenderingContextBase.implemented.call_getRenderbufferParameter,
        .call_detachShader = mixins.WebGLRenderingContextBase.implemented.call_detachShader,
        .call_clearDepth = mixins.WebGLRenderingContextBase.implemented.call_clearDepth,
        .call_getError = mixins.WebGLRenderingContextBase.implemented.call_getError,
        .call_getFramebufferAttachmentParameter = mixins.WebGLRenderingContextBase.implemented.call_getFramebufferAttachmentParameter,
    };
};
