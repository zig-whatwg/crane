//! Generated from: webgl1.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const WebGLRenderingContextBaseImpl = @import("impls").WebGLRenderingContextBase;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const WebGLTexture = @import("interfaces").WebGLTexture;
const WebGLActiveInfo = @import("interfaces").WebGLActiveInfo;
const GLboolean = @import("typedefs").GLboolean;
const GLfloat = @import("typedefs").GLfloat;
const HTMLCanvasElementOrOffscreenCanvas = @import("typedefs").HTMLCanvasElementOrOffscreenCanvas;
const WebGLRenderbuffer = @import("interfaces").WebGLRenderbuffer;
const WebGLContextAttributes = @import("dictionaries").WebGLContextAttributes;
const GLbitfield = @import("typedefs").GLbitfield;
const GLint = @import("typedefs").GLint;
const Float32List = @import("typedefs").Float32List;
const GLuint = @import("typedefs").GLuint;
const WebGLShader = @import("interfaces").WebGLShader;
const GLenum = @import("typedefs").GLenum;
const GLclampf = @import("typedefs").GLclampf;
const WebGLFramebuffer = @import("interfaces").WebGLFramebuffer;
const GLintptr = @import("typedefs").GLintptr;
const GLsizei = @import("typedefs").GLsizei;
const WebGLProgram = @import("interfaces").WebGLProgram;
const WebGLBuffer = @import("interfaces").WebGLBuffer;
const PredefinedColorSpace = @import("enums").PredefinedColorSpace;
const WebGLUniformLocation = @import("interfaces").WebGLUniformLocation;
const DOMString = @import("typedefs").DOMString;
const WebGLShaderPrecisionFormat = @import("interfaces").WebGLShaderPrecisionFormat;

pub const WebGLRenderingContextBase = struct {
    pub const Meta = struct {
        pub const name = "WebGLRenderingContextBase";
        pub const is_mixin = true;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("WebGLRenderingContextBase", implemented, .{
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
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("WebGLRenderingContextBase", implemented, .{
            .{ "canvas", "get_canvas", null },
            .{ "drawingBufferWidth", "get_drawingBufferWidth", null },
            .{ "drawingBufferHeight", "get_drawingBufferHeight", null },
            .{ "drawingBufferFormat", "get_drawingBufferFormat", null },
            .{ "drawingBufferColorSpace", "get_drawingBufferColorSpace", "set_drawingBufferColorSpace" },
            .{ "unpackColorSpace", "get_unpackColorSpace", "set_unpackColorSpace" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("WebGLRenderingContextBase", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*WebGLRenderingContextBaseImpl.InternalState = null,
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

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "WebGLRenderingContextBase")) {
            if (comptime @hasDecl(impls.WebGLRenderingContextBase, "installHooks")) impls.WebGLRenderingContextBase.installHooks();
        }
    }

    pub fn get_canvas(instance: *runtime.Instance) anyerror!HTMLCanvasElementOrOffscreenCanvas {
        if (comptime !implemented.get_canvas) @compileError("WebGLRenderingContextBaseImpl declares no get_canvas: WebGLRenderingContextBase.canvas is not implemented");
        return try WebGLRenderingContextBaseImpl.get_canvas(instance);
    }

    pub fn get_drawingBufferWidth(instance: *runtime.Instance) anyerror!GLsizei {
        if (comptime !implemented.get_drawingBufferWidth) @compileError("WebGLRenderingContextBaseImpl declares no get_drawingBufferWidth: WebGLRenderingContextBase.drawingBufferWidth is not implemented");
        return try WebGLRenderingContextBaseImpl.get_drawingBufferWidth(instance);
    }

    pub fn get_drawingBufferHeight(instance: *runtime.Instance) anyerror!GLsizei {
        if (comptime !implemented.get_drawingBufferHeight) @compileError("WebGLRenderingContextBaseImpl declares no get_drawingBufferHeight: WebGLRenderingContextBase.drawingBufferHeight is not implemented");
        return try WebGLRenderingContextBaseImpl.get_drawingBufferHeight(instance);
    }

    pub fn get_drawingBufferFormat(instance: *runtime.Instance) anyerror!GLenum {
        if (comptime !implemented.get_drawingBufferFormat) @compileError("WebGLRenderingContextBaseImpl declares no get_drawingBufferFormat: WebGLRenderingContextBase.drawingBufferFormat is not implemented");
        return try WebGLRenderingContextBaseImpl.get_drawingBufferFormat(instance);
    }

    pub fn get_drawingBufferColorSpace(instance: *runtime.Instance) anyerror!PredefinedColorSpace {
        if (comptime !implemented.get_drawingBufferColorSpace) @compileError("WebGLRenderingContextBaseImpl declares no get_drawingBufferColorSpace: WebGLRenderingContextBase.drawingBufferColorSpace is not implemented");
        return try WebGLRenderingContextBaseImpl.get_drawingBufferColorSpace(instance);
    }

    pub fn set_drawingBufferColorSpace(instance: *runtime.Instance, value: PredefinedColorSpace) anyerror!void {
        if (comptime !implemented.set_drawingBufferColorSpace) @compileError("WebGLRenderingContextBaseImpl declares no set_drawingBufferColorSpace: WebGLRenderingContextBase.drawingBufferColorSpace is not implemented");
        try WebGLRenderingContextBaseImpl.set_drawingBufferColorSpace(instance, value);
    }

    pub fn get_unpackColorSpace(instance: *runtime.Instance) anyerror!PredefinedColorSpace {
        if (comptime !implemented.get_unpackColorSpace) @compileError("WebGLRenderingContextBaseImpl declares no get_unpackColorSpace: WebGLRenderingContextBase.unpackColorSpace is not implemented");
        return try WebGLRenderingContextBaseImpl.get_unpackColorSpace(instance);
    }

    pub fn set_unpackColorSpace(instance: *runtime.Instance, value: PredefinedColorSpace) anyerror!void {
        if (comptime !implemented.set_unpackColorSpace) @compileError("WebGLRenderingContextBaseImpl declares no set_unpackColorSpace: WebGLRenderingContextBase.unpackColorSpace is not implemented");
        try WebGLRenderingContextBaseImpl.set_unpackColorSpace(instance, value);
    }

    pub fn call_generateMipmap(instance: *runtime.Instance, target: GLenum) anyerror!void {
        if (comptime !implemented.call_generateMipmap) @compileError("WebGLRenderingContextBaseImpl declares no call_generateMipmap: WebGLRenderingContextBase.generateMipmap is not implemented");

        return try WebGLRenderingContextBaseImpl.call_generateMipmap(instance, target);
    }

    pub fn call_viewport(instance: *runtime.Instance, x: GLint, y: GLint, width: GLsizei, height: GLsizei) anyerror!void {
        if (comptime !implemented.call_viewport) @compileError("WebGLRenderingContextBaseImpl declares no call_viewport: WebGLRenderingContextBase.viewport is not implemented");

        return try WebGLRenderingContextBaseImpl.call_viewport(instance, x, y, width, height);
    }

    pub fn call_drawElements(instance: *runtime.Instance, mode: GLenum, count: GLsizei, @"type": GLenum, offset: GLintptr) anyerror!void {
        if (comptime !implemented.call_drawElements) @compileError("WebGLRenderingContextBaseImpl declares no call_drawElements: WebGLRenderingContextBase.drawElements is not implemented");

        return try WebGLRenderingContextBaseImpl.call_drawElements(instance, mode, count, @"type", offset);
    }

    pub fn call_vertexAttrib4f(instance: *runtime.Instance, index: GLuint, x: GLfloat, y: GLfloat, z: GLfloat, w: GLfloat) anyerror!void {
        if (comptime !implemented.call_vertexAttrib4f) @compileError("WebGLRenderingContextBaseImpl declares no call_vertexAttrib4f: WebGLRenderingContextBase.vertexAttrib4f is not implemented");

        return try WebGLRenderingContextBaseImpl.call_vertexAttrib4f(instance, index, x, y, z, w);
    }

    pub fn call_renderbufferStorage(instance: *runtime.Instance, target: GLenum, internalformat: GLenum, width: GLsizei, height: GLsizei) anyerror!void {
        if (comptime !implemented.call_renderbufferStorage) @compileError("WebGLRenderingContextBaseImpl declares no call_renderbufferStorage: WebGLRenderingContextBase.renderbufferStorage is not implemented");

        return try WebGLRenderingContextBaseImpl.call_renderbufferStorage(instance, target, internalformat, width, height);
    }

    pub fn call_bindAttribLocation(instance: *runtime.Instance, program: *runtime.Instance, index: GLuint, name: runtime.DOMString) anyerror!void {
        if (comptime !implemented.call_bindAttribLocation) @compileError("WebGLRenderingContextBaseImpl declares no call_bindAttribLocation: WebGLRenderingContextBase.bindAttribLocation is not implemented");

        return try WebGLRenderingContextBaseImpl.call_bindAttribLocation(instance, program, index, name);
    }

    /// Extended attributes: [WebGLHandlesContextLoss]
    pub fn call_getVertexAttribOffset(instance: *runtime.Instance, index: GLuint, pname: GLenum) anyerror!GLintptr {
        if (comptime !implemented.call_getVertexAttribOffset) @compileError("WebGLRenderingContextBaseImpl declares no call_getVertexAttribOffset: WebGLRenderingContextBase.getVertexAttribOffset is not implemented");

        return try WebGLRenderingContextBaseImpl.call_getVertexAttribOffset(instance, index, pname);
    }

    pub fn call_lineWidth(instance: *runtime.Instance, width: GLfloat) anyerror!void {
        if (comptime !implemented.call_lineWidth) @compileError("WebGLRenderingContextBaseImpl declares no call_lineWidth: WebGLRenderingContextBase.lineWidth is not implemented");

        return try WebGLRenderingContextBaseImpl.call_lineWidth(instance, width);
    }

    pub fn call_colorMask(instance: *runtime.Instance, red: GLboolean, green: GLboolean, blue: GLboolean, alpha: GLboolean) anyerror!void {
        if (comptime !implemented.call_colorMask) @compileError("WebGLRenderingContextBaseImpl declares no call_colorMask: WebGLRenderingContextBase.colorMask is not implemented");

        return try WebGLRenderingContextBaseImpl.call_colorMask(instance, red, green, blue, alpha);
    }

    /// Extended attributes: [WebGLHandlesContextLoss]
    pub fn call_isTexture(instance: *runtime.Instance, texture: ?*runtime.Instance) anyerror!GLboolean {
        if (comptime !implemented.call_isTexture) @compileError("WebGLRenderingContextBaseImpl declares no call_isTexture: WebGLRenderingContextBase.isTexture is not implemented");

        return try WebGLRenderingContextBaseImpl.call_isTexture(instance, texture);
    }

    pub fn call_createBuffer(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createBuffer) @compileError("WebGLRenderingContextBaseImpl declares no call_createBuffer: WebGLRenderingContextBase.createBuffer is not implemented");
        return try WebGLRenderingContextBaseImpl.call_createBuffer(instance);
    }

    pub fn call_getTexParameter(instance: *runtime.Instance, target: GLenum, pname: GLenum) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getTexParameter) @compileError("WebGLRenderingContextBaseImpl declares no call_getTexParameter: WebGLRenderingContextBase.getTexParameter is not implemented");

        return try WebGLRenderingContextBaseImpl.call_getTexParameter(instance, target, pname);
    }

    pub fn call_getAttachedShaders(instance: *runtime.Instance, program: *runtime.Instance) anyerror!?runtime.JSValue {
        if (comptime !implemented.call_getAttachedShaders) @compileError("WebGLRenderingContextBaseImpl declares no call_getAttachedShaders: WebGLRenderingContextBase.getAttachedShaders is not implemented");

        return try WebGLRenderingContextBaseImpl.call_getAttachedShaders(instance, program);
    }

    pub fn call_stencilOpSeparate(instance: *runtime.Instance, face: GLenum, fail: GLenum, zfail: GLenum, zpass: GLenum) anyerror!void {
        if (comptime !implemented.call_stencilOpSeparate) @compileError("WebGLRenderingContextBaseImpl declares no call_stencilOpSeparate: WebGLRenderingContextBase.stencilOpSeparate is not implemented");

        return try WebGLRenderingContextBaseImpl.call_stencilOpSeparate(instance, face, fail, zfail, zpass);
    }

    pub fn call_deleteShader(instance: *runtime.Instance, shader: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.call_deleteShader) @compileError("WebGLRenderingContextBaseImpl declares no call_deleteShader: WebGLRenderingContextBase.deleteShader is not implemented");

        return try WebGLRenderingContextBaseImpl.call_deleteShader(instance, shader);
    }

    pub fn call_getProgramInfoLog(instance: *runtime.Instance, program: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.call_getProgramInfoLog) @compileError("WebGLRenderingContextBaseImpl declares no call_getProgramInfoLog: WebGLRenderingContextBase.getProgramInfoLog is not implemented");

        return try WebGLRenderingContextBaseImpl.call_getProgramInfoLog(instance, program);
    }

    pub fn call_pixelStorei(instance: *runtime.Instance, pname: GLenum, param: GLint) anyerror!void {
        if (comptime !implemented.call_pixelStorei) @compileError("WebGLRenderingContextBaseImpl declares no call_pixelStorei: WebGLRenderingContextBase.pixelStorei is not implemented");

        return try WebGLRenderingContextBaseImpl.call_pixelStorei(instance, pname, param);
    }

    pub fn call_copyTexSubImage2D(instance: *runtime.Instance, target: GLenum, level: GLint, xoffset: GLint, yoffset: GLint, x: GLint, y: GLint, width: GLsizei, height: GLsizei) anyerror!void {
        if (comptime !implemented.call_copyTexSubImage2D) @compileError("WebGLRenderingContextBaseImpl declares no call_copyTexSubImage2D: WebGLRenderingContextBase.copyTexSubImage2D is not implemented");

        return try WebGLRenderingContextBaseImpl.call_copyTexSubImage2D(instance, target, level, xoffset, yoffset, x, y, width, height);
    }

    pub fn call_texParameterf(instance: *runtime.Instance, target: GLenum, pname: GLenum, param: GLfloat) anyerror!void {
        if (comptime !implemented.call_texParameterf) @compileError("WebGLRenderingContextBaseImpl declares no call_texParameterf: WebGLRenderingContextBase.texParameterf is not implemented");

        return try WebGLRenderingContextBaseImpl.call_texParameterf(instance, target, pname, param);
    }

    pub fn call_blendFuncSeparate(instance: *runtime.Instance, srcRGB: GLenum, dstRGB: GLenum, srcAlpha: GLenum, dstAlpha: GLenum) anyerror!void {
        if (comptime !implemented.call_blendFuncSeparate) @compileError("WebGLRenderingContextBaseImpl declares no call_blendFuncSeparate: WebGLRenderingContextBase.blendFuncSeparate is not implemented");

        return try WebGLRenderingContextBaseImpl.call_blendFuncSeparate(instance, srcRGB, dstRGB, srcAlpha, dstAlpha);
    }

    /// Extended attributes: [WebGLHandlesContextLoss]
    pub fn call_isEnabled(instance: *runtime.Instance, cap: GLenum) anyerror!GLboolean {
        if (comptime !implemented.call_isEnabled) @compileError("WebGLRenderingContextBaseImpl declares no call_isEnabled: WebGLRenderingContextBase.isEnabled is not implemented");

        return try WebGLRenderingContextBaseImpl.call_isEnabled(instance, cap);
    }

    pub fn call_drawArrays(instance: *runtime.Instance, mode: GLenum, first: GLint, count: GLsizei) anyerror!void {
        if (comptime !implemented.call_drawArrays) @compileError("WebGLRenderingContextBaseImpl declares no call_drawArrays: WebGLRenderingContextBase.drawArrays is not implemented");

        return try WebGLRenderingContextBaseImpl.call_drawArrays(instance, mode, first, count);
    }

    pub fn call_createRenderbuffer(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createRenderbuffer) @compileError("WebGLRenderingContextBaseImpl declares no call_createRenderbuffer: WebGLRenderingContextBase.createRenderbuffer is not implemented");
        return try WebGLRenderingContextBaseImpl.call_createRenderbuffer(instance);
    }

    pub fn call_depthMask(instance: *runtime.Instance, flag: GLboolean) anyerror!void {
        if (comptime !implemented.call_depthMask) @compileError("WebGLRenderingContextBaseImpl declares no call_depthMask: WebGLRenderingContextBase.depthMask is not implemented");

        return try WebGLRenderingContextBaseImpl.call_depthMask(instance, flag);
    }

    pub fn call_uniform4i(instance: *runtime.Instance, location: ?*runtime.Instance, x: GLint, y: GLint, z: GLint, w: GLint) anyerror!void {
        if (comptime !implemented.call_uniform4i) @compileError("WebGLRenderingContextBaseImpl declares no call_uniform4i: WebGLRenderingContextBase.uniform4i is not implemented");

        return try WebGLRenderingContextBaseImpl.call_uniform4i(instance, location, x, y, z, w);
    }

    pub fn call_blendEquation(instance: *runtime.Instance, mode: GLenum) anyerror!void {
        if (comptime !implemented.call_blendEquation) @compileError("WebGLRenderingContextBaseImpl declares no call_blendEquation: WebGLRenderingContextBase.blendEquation is not implemented");

        return try WebGLRenderingContextBaseImpl.call_blendEquation(instance, mode);
    }

    pub fn call_stencilOp(instance: *runtime.Instance, fail: GLenum, zfail: GLenum, zpass: GLenum) anyerror!void {
        if (comptime !implemented.call_stencilOp) @compileError("WebGLRenderingContextBaseImpl declares no call_stencilOp: WebGLRenderingContextBase.stencilOp is not implemented");

        return try WebGLRenderingContextBaseImpl.call_stencilOp(instance, fail, zfail, zpass);
    }

    pub fn call_getUniform(instance: *runtime.Instance, program: *runtime.Instance, location: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getUniform) @compileError("WebGLRenderingContextBaseImpl declares no call_getUniform: WebGLRenderingContextBase.getUniform is not implemented");

        return try WebGLRenderingContextBaseImpl.call_getUniform(instance, program, location);
    }

    pub fn call_clearStencil(instance: *runtime.Instance, s: GLint) anyerror!void {
        if (comptime !implemented.call_clearStencil) @compileError("WebGLRenderingContextBaseImpl declares no call_clearStencil: WebGLRenderingContextBase.clearStencil is not implemented");

        return try WebGLRenderingContextBaseImpl.call_clearStencil(instance, s);
    }

    pub fn call_disable(instance: *runtime.Instance, cap: GLenum) anyerror!void {
        if (comptime !implemented.call_disable) @compileError("WebGLRenderingContextBaseImpl declares no call_disable: WebGLRenderingContextBase.disable is not implemented");

        return try WebGLRenderingContextBaseImpl.call_disable(instance, cap);
    }

    pub fn call_vertexAttrib1fv(instance: *runtime.Instance, index: GLuint, values: Float32List) anyerror!void {
        if (comptime !implemented.call_vertexAttrib1fv) @compileError("WebGLRenderingContextBaseImpl declares no call_vertexAttrib1fv: WebGLRenderingContextBase.vertexAttrib1fv is not implemented");

        return try WebGLRenderingContextBaseImpl.call_vertexAttrib1fv(instance, index, values);
    }

    pub fn call_getBufferParameter(instance: *runtime.Instance, target: GLenum, pname: GLenum) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getBufferParameter) @compileError("WebGLRenderingContextBaseImpl declares no call_getBufferParameter: WebGLRenderingContextBase.getBufferParameter is not implemented");

        return try WebGLRenderingContextBaseImpl.call_getBufferParameter(instance, target, pname);
    }

    pub fn call_vertexAttrib2fv(instance: *runtime.Instance, index: GLuint, values: Float32List) anyerror!void {
        if (comptime !implemented.call_vertexAttrib2fv) @compileError("WebGLRenderingContextBaseImpl declares no call_vertexAttrib2fv: WebGLRenderingContextBase.vertexAttrib2fv is not implemented");

        return try WebGLRenderingContextBaseImpl.call_vertexAttrib2fv(instance, index, values);
    }

    /// Extended attributes: [NewObject]
    pub fn call_makeXRCompatible(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_makeXRCompatible) @compileError("WebGLRenderingContextBaseImpl declares no call_makeXRCompatible: WebGLRenderingContextBase.makeXRCompatible is not implemented");
        // [NewObject] - Caller owns the returned object
        return try WebGLRenderingContextBaseImpl.call_makeXRCompatible(instance);
    }

    /// Extended attributes: [WebGLHandlesContextLoss]
    pub fn call_isShader(instance: *runtime.Instance, shader: ?*runtime.Instance) anyerror!GLboolean {
        if (comptime !implemented.call_isShader) @compileError("WebGLRenderingContextBaseImpl declares no call_isShader: WebGLRenderingContextBase.isShader is not implemented");

        return try WebGLRenderingContextBaseImpl.call_isShader(instance, shader);
    }

    pub fn call_deleteRenderbuffer(instance: *runtime.Instance, renderbuffer: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.call_deleteRenderbuffer) @compileError("WebGLRenderingContextBaseImpl declares no call_deleteRenderbuffer: WebGLRenderingContextBase.deleteRenderbuffer is not implemented");

        return try WebGLRenderingContextBaseImpl.call_deleteRenderbuffer(instance, renderbuffer);
    }

    pub fn call_vertexAttrib1f(instance: *runtime.Instance, index: GLuint, x: GLfloat) anyerror!void {
        if (comptime !implemented.call_vertexAttrib1f) @compileError("WebGLRenderingContextBaseImpl declares no call_vertexAttrib1f: WebGLRenderingContextBase.vertexAttrib1f is not implemented");

        return try WebGLRenderingContextBaseImpl.call_vertexAttrib1f(instance, index, x);
    }

    pub fn call_compileShader(instance: *runtime.Instance, shader: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_compileShader) @compileError("WebGLRenderingContextBaseImpl declares no call_compileShader: WebGLRenderingContextBase.compileShader is not implemented");

        return try WebGLRenderingContextBaseImpl.call_compileShader(instance, shader);
    }

    pub fn call_getVertexAttrib(instance: *runtime.Instance, index: GLuint, pname: GLenum) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getVertexAttrib) @compileError("WebGLRenderingContextBaseImpl declares no call_getVertexAttrib: WebGLRenderingContextBase.getVertexAttrib is not implemented");

        return try WebGLRenderingContextBaseImpl.call_getVertexAttrib(instance, index, pname);
    }

    /// Extended attributes: [WebGLHandlesContextLoss]
    pub fn call_isBuffer(instance: *runtime.Instance, buffer: ?*runtime.Instance) anyerror!GLboolean {
        if (comptime !implemented.call_isBuffer) @compileError("WebGLRenderingContextBaseImpl declares no call_isBuffer: WebGLRenderingContextBase.isBuffer is not implemented");

        return try WebGLRenderingContextBaseImpl.call_isBuffer(instance, buffer);
    }

    pub fn call_createTexture(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createTexture) @compileError("WebGLRenderingContextBaseImpl declares no call_createTexture: WebGLRenderingContextBase.createTexture is not implemented");
        return try WebGLRenderingContextBaseImpl.call_createTexture(instance);
    }

    pub fn call_blendFunc(instance: *runtime.Instance, sfactor: GLenum, dfactor: GLenum) anyerror!void {
        if (comptime !implemented.call_blendFunc) @compileError("WebGLRenderingContextBaseImpl declares no call_blendFunc: WebGLRenderingContextBase.blendFunc is not implemented");

        return try WebGLRenderingContextBaseImpl.call_blendFunc(instance, sfactor, dfactor);
    }

    pub fn call_uniform1f(instance: *runtime.Instance, location: ?*runtime.Instance, x: GLfloat) anyerror!void {
        if (comptime !implemented.call_uniform1f) @compileError("WebGLRenderingContextBaseImpl declares no call_uniform1f: WebGLRenderingContextBase.uniform1f is not implemented");

        return try WebGLRenderingContextBaseImpl.call_uniform1f(instance, location, x);
    }

    /// Extended attributes: [WebGLHandlesContextLoss]
    pub fn call_isContextLost(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.call_isContextLost) @compileError("WebGLRenderingContextBaseImpl declares no call_isContextLost: WebGLRenderingContextBase.isContextLost is not implemented");
        return try WebGLRenderingContextBaseImpl.call_isContextLost(instance);
    }

    /// Extended attributes: [WebGLHandlesContextLoss]
    pub fn call_getContextAttributes(instance: *runtime.Instance) anyerror!?WebGLContextAttributes {
        if (comptime !implemented.call_getContextAttributes) @compileError("WebGLRenderingContextBaseImpl declares no call_getContextAttributes: WebGLRenderingContextBase.getContextAttributes is not implemented");
        return try WebGLRenderingContextBaseImpl.call_getContextAttributes(instance);
    }

    pub fn call_getParameter(instance: *runtime.Instance, pname: GLenum) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getParameter) @compileError("WebGLRenderingContextBaseImpl declares no call_getParameter: WebGLRenderingContextBase.getParameter is not implemented");

        return try WebGLRenderingContextBaseImpl.call_getParameter(instance, pname);
    }

    pub fn call_sampleCoverage(instance: *runtime.Instance, value: GLclampf, invert: GLboolean) anyerror!void {
        if (comptime !implemented.call_sampleCoverage) @compileError("WebGLRenderingContextBaseImpl declares no call_sampleCoverage: WebGLRenderingContextBase.sampleCoverage is not implemented");

        return try WebGLRenderingContextBaseImpl.call_sampleCoverage(instance, value, invert);
    }

    pub fn call_texParameteri(instance: *runtime.Instance, target: GLenum, pname: GLenum, param: GLint) anyerror!void {
        if (comptime !implemented.call_texParameteri) @compileError("WebGLRenderingContextBaseImpl declares no call_texParameteri: WebGLRenderingContextBase.texParameteri is not implemented");

        return try WebGLRenderingContextBaseImpl.call_texParameteri(instance, target, pname, param);
    }

    pub fn call_framebufferTexture2D(instance: *runtime.Instance, target: GLenum, attachment: GLenum, textarget: GLenum, texture: ?*runtime.Instance, level: GLint) anyerror!void {
        if (comptime !implemented.call_framebufferTexture2D) @compileError("WebGLRenderingContextBaseImpl declares no call_framebufferTexture2D: WebGLRenderingContextBase.framebufferTexture2D is not implemented");

        return try WebGLRenderingContextBaseImpl.call_framebufferTexture2D(instance, target, attachment, textarget, texture, level);
    }

    pub fn call_polygonOffset(instance: *runtime.Instance, factor: GLfloat, units: GLfloat) anyerror!void {
        if (comptime !implemented.call_polygonOffset) @compileError("WebGLRenderingContextBaseImpl declares no call_polygonOffset: WebGLRenderingContextBase.polygonOffset is not implemented");

        return try WebGLRenderingContextBaseImpl.call_polygonOffset(instance, factor, units);
    }

    pub fn call_cullFace(instance: *runtime.Instance, mode: GLenum) anyerror!void {
        if (comptime !implemented.call_cullFace) @compileError("WebGLRenderingContextBaseImpl declares no call_cullFace: WebGLRenderingContextBase.cullFace is not implemented");

        return try WebGLRenderingContextBaseImpl.call_cullFace(instance, mode);
    }

    pub fn call_stencilMask(instance: *runtime.Instance, mask: GLuint) anyerror!void {
        if (comptime !implemented.call_stencilMask) @compileError("WebGLRenderingContextBaseImpl declares no call_stencilMask: WebGLRenderingContextBase.stencilMask is not implemented");

        return try WebGLRenderingContextBaseImpl.call_stencilMask(instance, mask);
    }

    pub fn call_clearColor(instance: *runtime.Instance, red: GLclampf, green: GLclampf, blue: GLclampf, alpha: GLclampf) anyerror!void {
        if (comptime !implemented.call_clearColor) @compileError("WebGLRenderingContextBaseImpl declares no call_clearColor: WebGLRenderingContextBase.clearColor is not implemented");

        return try WebGLRenderingContextBaseImpl.call_clearColor(instance, red, green, blue, alpha);
    }

    pub fn call_enableVertexAttribArray(instance: *runtime.Instance, index: GLuint) anyerror!void {
        if (comptime !implemented.call_enableVertexAttribArray) @compileError("WebGLRenderingContextBaseImpl declares no call_enableVertexAttribArray: WebGLRenderingContextBase.enableVertexAttribArray is not implemented");

        return try WebGLRenderingContextBaseImpl.call_enableVertexAttribArray(instance, index);
    }

    pub fn call_flush(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_flush) @compileError("WebGLRenderingContextBaseImpl declares no call_flush: WebGLRenderingContextBase.flush is not implemented");
        return try WebGLRenderingContextBaseImpl.call_flush(instance);
    }

    pub fn call_getSupportedExtensions(instance: *runtime.Instance) anyerror!?runtime.JSValue {
        if (comptime !implemented.call_getSupportedExtensions) @compileError("WebGLRenderingContextBaseImpl declares no call_getSupportedExtensions: WebGLRenderingContextBase.getSupportedExtensions is not implemented");
        return try WebGLRenderingContextBaseImpl.call_getSupportedExtensions(instance);
    }

    pub fn call_attachShader(instance: *runtime.Instance, program: *runtime.Instance, shader: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_attachShader) @compileError("WebGLRenderingContextBaseImpl declares no call_attachShader: WebGLRenderingContextBase.attachShader is not implemented");

        return try WebGLRenderingContextBaseImpl.call_attachShader(instance, program, shader);
    }

    pub fn call_deleteFramebuffer(instance: *runtime.Instance, framebuffer: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.call_deleteFramebuffer) @compileError("WebGLRenderingContextBaseImpl declares no call_deleteFramebuffer: WebGLRenderingContextBase.deleteFramebuffer is not implemented");

        return try WebGLRenderingContextBaseImpl.call_deleteFramebuffer(instance, framebuffer);
    }

    pub fn call_getShaderInfoLog(instance: *runtime.Instance, shader: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.call_getShaderInfoLog) @compileError("WebGLRenderingContextBaseImpl declares no call_getShaderInfoLog: WebGLRenderingContextBase.getShaderInfoLog is not implemented");

        return try WebGLRenderingContextBaseImpl.call_getShaderInfoLog(instance, shader);
    }

    pub fn call_hint(instance: *runtime.Instance, target: GLenum, mode: GLenum) anyerror!void {
        if (comptime !implemented.call_hint) @compileError("WebGLRenderingContextBaseImpl declares no call_hint: WebGLRenderingContextBase.hint is not implemented");

        return try WebGLRenderingContextBaseImpl.call_hint(instance, target, mode);
    }

    pub fn call_vertexAttrib4fv(instance: *runtime.Instance, index: GLuint, values: Float32List) anyerror!void {
        if (comptime !implemented.call_vertexAttrib4fv) @compileError("WebGLRenderingContextBaseImpl declares no call_vertexAttrib4fv: WebGLRenderingContextBase.vertexAttrib4fv is not implemented");

        return try WebGLRenderingContextBaseImpl.call_vertexAttrib4fv(instance, index, values);
    }

    pub fn call_bindTexture(instance: *runtime.Instance, target: GLenum, texture: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.call_bindTexture) @compileError("WebGLRenderingContextBaseImpl declares no call_bindTexture: WebGLRenderingContextBase.bindTexture is not implemented");

        return try WebGLRenderingContextBaseImpl.call_bindTexture(instance, target, texture);
    }

    pub fn call_copyTexImage2D(instance: *runtime.Instance, target: GLenum, level: GLint, internalformat: GLenum, x: GLint, y: GLint, width: GLsizei, height: GLsizei, border: GLint) anyerror!void {
        if (comptime !implemented.call_copyTexImage2D) @compileError("WebGLRenderingContextBaseImpl declares no call_copyTexImage2D: WebGLRenderingContextBase.copyTexImage2D is not implemented");

        return try WebGLRenderingContextBaseImpl.call_copyTexImage2D(instance, target, level, internalformat, x, y, width, height, border);
    }

    pub fn call_getProgramParameter(instance: *runtime.Instance, program: *runtime.Instance, pname: GLenum) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getProgramParameter) @compileError("WebGLRenderingContextBaseImpl declares no call_getProgramParameter: WebGLRenderingContextBase.getProgramParameter is not implemented");

        return try WebGLRenderingContextBaseImpl.call_getProgramParameter(instance, program, pname);
    }

    pub fn call_stencilFuncSeparate(instance: *runtime.Instance, face: GLenum, func: GLenum, ref: GLint, mask: GLuint) anyerror!void {
        if (comptime !implemented.call_stencilFuncSeparate) @compileError("WebGLRenderingContextBaseImpl declares no call_stencilFuncSeparate: WebGLRenderingContextBase.stencilFuncSeparate is not implemented");

        return try WebGLRenderingContextBaseImpl.call_stencilFuncSeparate(instance, face, func, ref, mask);
    }

    pub fn call_uniform2i(instance: *runtime.Instance, location: ?*runtime.Instance, x: GLint, y: GLint) anyerror!void {
        if (comptime !implemented.call_uniform2i) @compileError("WebGLRenderingContextBaseImpl declares no call_uniform2i: WebGLRenderingContextBase.uniform2i is not implemented");

        return try WebGLRenderingContextBaseImpl.call_uniform2i(instance, location, x, y);
    }

    pub fn call_activeTexture(instance: *runtime.Instance, texture: GLenum) anyerror!void {
        if (comptime !implemented.call_activeTexture) @compileError("WebGLRenderingContextBaseImpl declares no call_activeTexture: WebGLRenderingContextBase.activeTexture is not implemented");

        return try WebGLRenderingContextBaseImpl.call_activeTexture(instance, texture);
    }

    pub fn call_deleteBuffer(instance: *runtime.Instance, buffer: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.call_deleteBuffer) @compileError("WebGLRenderingContextBaseImpl declares no call_deleteBuffer: WebGLRenderingContextBase.deleteBuffer is not implemented");

        return try WebGLRenderingContextBaseImpl.call_deleteBuffer(instance, buffer);
    }

    pub fn call_shaderSource(instance: *runtime.Instance, shader: *runtime.Instance, source: runtime.DOMString) anyerror!void {
        if (comptime !implemented.call_shaderSource) @compileError("WebGLRenderingContextBaseImpl declares no call_shaderSource: WebGLRenderingContextBase.shaderSource is not implemented");

        return try WebGLRenderingContextBaseImpl.call_shaderSource(instance, shader, source);
    }

    pub fn call_scissor(instance: *runtime.Instance, x: GLint, y: GLint, width: GLsizei, height: GLsizei) anyerror!void {
        if (comptime !implemented.call_scissor) @compileError("WebGLRenderingContextBaseImpl declares no call_scissor: WebGLRenderingContextBase.scissor is not implemented");

        return try WebGLRenderingContextBaseImpl.call_scissor(instance, x, y, width, height);
    }

    pub fn call_uniform4f(instance: *runtime.Instance, location: ?*runtime.Instance, x: GLfloat, y: GLfloat, z: GLfloat, w: GLfloat) anyerror!void {
        if (comptime !implemented.call_uniform4f) @compileError("WebGLRenderingContextBaseImpl declares no call_uniform4f: WebGLRenderingContextBase.uniform4f is not implemented");

        return try WebGLRenderingContextBaseImpl.call_uniform4f(instance, location, x, y, z, w);
    }

    pub fn call_depthRange(instance: *runtime.Instance, zNear: GLclampf, zFar: GLclampf) anyerror!void {
        if (comptime !implemented.call_depthRange) @compileError("WebGLRenderingContextBaseImpl declares no call_depthRange: WebGLRenderingContextBase.depthRange is not implemented");

        return try WebGLRenderingContextBaseImpl.call_depthRange(instance, zNear, zFar);
    }

    pub fn call_clear(instance: *runtime.Instance, mask: GLbitfield) anyerror!void {
        if (comptime !implemented.call_clear) @compileError("WebGLRenderingContextBaseImpl declares no call_clear: WebGLRenderingContextBase.clear is not implemented");

        return try WebGLRenderingContextBaseImpl.call_clear(instance, mask);
    }

    pub fn call_deleteTexture(instance: *runtime.Instance, texture: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.call_deleteTexture) @compileError("WebGLRenderingContextBaseImpl declares no call_deleteTexture: WebGLRenderingContextBase.deleteTexture is not implemented");

        return try WebGLRenderingContextBaseImpl.call_deleteTexture(instance, texture);
    }

    pub fn call_linkProgram(instance: *runtime.Instance, program: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_linkProgram) @compileError("WebGLRenderingContextBaseImpl declares no call_linkProgram: WebGLRenderingContextBase.linkProgram is not implemented");

        return try WebGLRenderingContextBaseImpl.call_linkProgram(instance, program);
    }

    pub fn call_framebufferRenderbuffer(instance: *runtime.Instance, target: GLenum, attachment: GLenum, renderbuffertarget: GLenum, renderbuffer: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.call_framebufferRenderbuffer) @compileError("WebGLRenderingContextBaseImpl declares no call_framebufferRenderbuffer: WebGLRenderingContextBase.framebufferRenderbuffer is not implemented");

        return try WebGLRenderingContextBaseImpl.call_framebufferRenderbuffer(instance, target, attachment, renderbuffertarget, renderbuffer);
    }

    pub fn call_frontFace(instance: *runtime.Instance, mode: GLenum) anyerror!void {
        if (comptime !implemented.call_frontFace) @compileError("WebGLRenderingContextBaseImpl declares no call_frontFace: WebGLRenderingContextBase.frontFace is not implemented");

        return try WebGLRenderingContextBaseImpl.call_frontFace(instance, mode);
    }

    pub fn call_uniform3f(instance: *runtime.Instance, location: ?*runtime.Instance, x: GLfloat, y: GLfloat, z: GLfloat) anyerror!void {
        if (comptime !implemented.call_uniform3f) @compileError("WebGLRenderingContextBaseImpl declares no call_uniform3f: WebGLRenderingContextBase.uniform3f is not implemented");

        return try WebGLRenderingContextBaseImpl.call_uniform3f(instance, location, x, y, z);
    }

    pub fn call_validateProgram(instance: *runtime.Instance, program: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_validateProgram) @compileError("WebGLRenderingContextBaseImpl declares no call_validateProgram: WebGLRenderingContextBase.validateProgram is not implemented");

        return try WebGLRenderingContextBaseImpl.call_validateProgram(instance, program);
    }

    pub fn call_vertexAttribPointer(instance: *runtime.Instance, index: GLuint, size: GLint, @"type": GLenum, normalized: GLboolean, stride: GLsizei, offset: GLintptr) anyerror!void {
        if (comptime !implemented.call_vertexAttribPointer) @compileError("WebGLRenderingContextBaseImpl declares no call_vertexAttribPointer: WebGLRenderingContextBase.vertexAttribPointer is not implemented");

        return try WebGLRenderingContextBaseImpl.call_vertexAttribPointer(instance, index, size, @"type", normalized, stride, offset);
    }

    pub fn call_createProgram(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createProgram) @compileError("WebGLRenderingContextBaseImpl declares no call_createProgram: WebGLRenderingContextBase.createProgram is not implemented");
        return try WebGLRenderingContextBaseImpl.call_createProgram(instance);
    }

    pub fn call_disableVertexAttribArray(instance: *runtime.Instance, index: GLuint) anyerror!void {
        if (comptime !implemented.call_disableVertexAttribArray) @compileError("WebGLRenderingContextBaseImpl declares no call_disableVertexAttribArray: WebGLRenderingContextBase.disableVertexAttribArray is not implemented");

        return try WebGLRenderingContextBaseImpl.call_disableVertexAttribArray(instance, index);
    }

    pub fn call_blendEquationSeparate(instance: *runtime.Instance, modeRGB: GLenum, modeAlpha: GLenum) anyerror!void {
        if (comptime !implemented.call_blendEquationSeparate) @compileError("WebGLRenderingContextBaseImpl declares no call_blendEquationSeparate: WebGLRenderingContextBase.blendEquationSeparate is not implemented");

        return try WebGLRenderingContextBaseImpl.call_blendEquationSeparate(instance, modeRGB, modeAlpha);
    }

    pub fn call_uniform3i(instance: *runtime.Instance, location: ?*runtime.Instance, x: GLint, y: GLint, z: GLint) anyerror!void {
        if (comptime !implemented.call_uniform3i) @compileError("WebGLRenderingContextBaseImpl declares no call_uniform3i: WebGLRenderingContextBase.uniform3i is not implemented");

        return try WebGLRenderingContextBaseImpl.call_uniform3i(instance, location, x, y, z);
    }

    pub fn call_vertexAttrib3f(instance: *runtime.Instance, index: GLuint, x: GLfloat, y: GLfloat, z: GLfloat) anyerror!void {
        if (comptime !implemented.call_vertexAttrib3f) @compileError("WebGLRenderingContextBaseImpl declares no call_vertexAttrib3f: WebGLRenderingContextBase.vertexAttrib3f is not implemented");

        return try WebGLRenderingContextBaseImpl.call_vertexAttrib3f(instance, index, x, y, z);
    }

    pub fn call_getActiveAttrib(instance: *runtime.Instance, program: *runtime.Instance, index: GLuint) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_getActiveAttrib) @compileError("WebGLRenderingContextBaseImpl declares no call_getActiveAttrib: WebGLRenderingContextBase.getActiveAttrib is not implemented");

        return try WebGLRenderingContextBaseImpl.call_getActiveAttrib(instance, program, index);
    }

    pub fn call_getShaderSource(instance: *runtime.Instance, shader: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.call_getShaderSource) @compileError("WebGLRenderingContextBaseImpl declares no call_getShaderSource: WebGLRenderingContextBase.getShaderSource is not implemented");

        return try WebGLRenderingContextBaseImpl.call_getShaderSource(instance, shader);
    }

    pub fn call_blendColor(instance: *runtime.Instance, red: GLclampf, green: GLclampf, blue: GLclampf, alpha: GLclampf) anyerror!void {
        if (comptime !implemented.call_blendColor) @compileError("WebGLRenderingContextBaseImpl declares no call_blendColor: WebGLRenderingContextBase.blendColor is not implemented");

        return try WebGLRenderingContextBaseImpl.call_blendColor(instance, red, green, blue, alpha);
    }

    pub fn call_stencilFunc(instance: *runtime.Instance, func: GLenum, ref: GLint, mask: GLuint) anyerror!void {
        if (comptime !implemented.call_stencilFunc) @compileError("WebGLRenderingContextBaseImpl declares no call_stencilFunc: WebGLRenderingContextBase.stencilFunc is not implemented");

        return try WebGLRenderingContextBaseImpl.call_stencilFunc(instance, func, ref, mask);
    }

    /// Extended attributes: [WebGLHandlesContextLoss]
    pub fn call_checkFramebufferStatus(instance: *runtime.Instance, target: GLenum) anyerror!GLenum {
        if (comptime !implemented.call_checkFramebufferStatus) @compileError("WebGLRenderingContextBaseImpl declares no call_checkFramebufferStatus: WebGLRenderingContextBase.checkFramebufferStatus is not implemented");

        return try WebGLRenderingContextBaseImpl.call_checkFramebufferStatus(instance, target);
    }

    pub fn call_bindBuffer(instance: *runtime.Instance, target: GLenum, buffer: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.call_bindBuffer) @compileError("WebGLRenderingContextBaseImpl declares no call_bindBuffer: WebGLRenderingContextBase.bindBuffer is not implemented");

        return try WebGLRenderingContextBaseImpl.call_bindBuffer(instance, target, buffer);
    }

    pub fn call_getExtension(instance: *runtime.Instance, name: runtime.DOMString) anyerror!?runtime.JSValue {
        if (comptime !implemented.call_getExtension) @compileError("WebGLRenderingContextBaseImpl declares no call_getExtension: WebGLRenderingContextBase.getExtension is not implemented");

        return try WebGLRenderingContextBaseImpl.call_getExtension(instance, name);
    }

    pub fn call_getShaderPrecisionFormat(instance: *runtime.Instance, shadertype: GLenum, precisiontype: GLenum) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_getShaderPrecisionFormat) @compileError("WebGLRenderingContextBaseImpl declares no call_getShaderPrecisionFormat: WebGLRenderingContextBase.getShaderPrecisionFormat is not implemented");

        return try WebGLRenderingContextBaseImpl.call_getShaderPrecisionFormat(instance, shadertype, precisiontype);
    }

    /// Extended attributes: [WebGLHandlesContextLoss]
    pub fn call_isProgram(instance: *runtime.Instance, program: ?*runtime.Instance) anyerror!GLboolean {
        if (comptime !implemented.call_isProgram) @compileError("WebGLRenderingContextBaseImpl declares no call_isProgram: WebGLRenderingContextBase.isProgram is not implemented");

        return try WebGLRenderingContextBaseImpl.call_isProgram(instance, program);
    }

    pub fn call_uniform2f(instance: *runtime.Instance, location: ?*runtime.Instance, x: GLfloat, y: GLfloat) anyerror!void {
        if (comptime !implemented.call_uniform2f) @compileError("WebGLRenderingContextBaseImpl declares no call_uniform2f: WebGLRenderingContextBase.uniform2f is not implemented");

        return try WebGLRenderingContextBaseImpl.call_uniform2f(instance, location, x, y);
    }

    /// Extended attributes: [WebGLHandlesContextLoss]
    pub fn call_isFramebuffer(instance: *runtime.Instance, framebuffer: ?*runtime.Instance) anyerror!GLboolean {
        if (comptime !implemented.call_isFramebuffer) @compileError("WebGLRenderingContextBaseImpl declares no call_isFramebuffer: WebGLRenderingContextBase.isFramebuffer is not implemented");

        return try WebGLRenderingContextBaseImpl.call_isFramebuffer(instance, framebuffer);
    }

    pub fn call_finish(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_finish) @compileError("WebGLRenderingContextBaseImpl declares no call_finish: WebGLRenderingContextBase.finish is not implemented");
        return try WebGLRenderingContextBaseImpl.call_finish(instance);
    }

    /// Extended attributes: [WebGLHandlesContextLoss]
    pub fn call_getAttribLocation(instance: *runtime.Instance, program: *runtime.Instance, name: runtime.DOMString) anyerror!GLint {
        if (comptime !implemented.call_getAttribLocation) @compileError("WebGLRenderingContextBaseImpl declares no call_getAttribLocation: WebGLRenderingContextBase.getAttribLocation is not implemented");

        return try WebGLRenderingContextBaseImpl.call_getAttribLocation(instance, program, name);
    }

    /// Extended attributes: [WebGLHandlesContextLoss]
    pub fn call_isRenderbuffer(instance: *runtime.Instance, renderbuffer: ?*runtime.Instance) anyerror!GLboolean {
        if (comptime !implemented.call_isRenderbuffer) @compileError("WebGLRenderingContextBaseImpl declares no call_isRenderbuffer: WebGLRenderingContextBase.isRenderbuffer is not implemented");

        return try WebGLRenderingContextBaseImpl.call_isRenderbuffer(instance, renderbuffer);
    }

    pub fn call_getActiveUniform(instance: *runtime.Instance, program: *runtime.Instance, index: GLuint) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_getActiveUniform) @compileError("WebGLRenderingContextBaseImpl declares no call_getActiveUniform: WebGLRenderingContextBase.getActiveUniform is not implemented");

        return try WebGLRenderingContextBaseImpl.call_getActiveUniform(instance, program, index);
    }

    pub fn call_vertexAttrib3fv(instance: *runtime.Instance, index: GLuint, values: Float32List) anyerror!void {
        if (comptime !implemented.call_vertexAttrib3fv) @compileError("WebGLRenderingContextBaseImpl declares no call_vertexAttrib3fv: WebGLRenderingContextBase.vertexAttrib3fv is not implemented");

        return try WebGLRenderingContextBaseImpl.call_vertexAttrib3fv(instance, index, values);
    }

    pub fn call_getShaderParameter(instance: *runtime.Instance, shader: *runtime.Instance, pname: GLenum) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getShaderParameter) @compileError("WebGLRenderingContextBaseImpl declares no call_getShaderParameter: WebGLRenderingContextBase.getShaderParameter is not implemented");

        return try WebGLRenderingContextBaseImpl.call_getShaderParameter(instance, shader, pname);
    }

    pub fn call_bindRenderbuffer(instance: *runtime.Instance, target: GLenum, renderbuffer: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.call_bindRenderbuffer) @compileError("WebGLRenderingContextBaseImpl declares no call_bindRenderbuffer: WebGLRenderingContextBase.bindRenderbuffer is not implemented");

        return try WebGLRenderingContextBaseImpl.call_bindRenderbuffer(instance, target, renderbuffer);
    }

    pub fn call_deleteProgram(instance: *runtime.Instance, program: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.call_deleteProgram) @compileError("WebGLRenderingContextBaseImpl declares no call_deleteProgram: WebGLRenderingContextBase.deleteProgram is not implemented");

        return try WebGLRenderingContextBaseImpl.call_deleteProgram(instance, program);
    }

    pub fn call_createShader(instance: *runtime.Instance, @"type": GLenum) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_createShader) @compileError("WebGLRenderingContextBaseImpl declares no call_createShader: WebGLRenderingContextBase.createShader is not implemented");

        return try WebGLRenderingContextBaseImpl.call_createShader(instance, @"type");
    }

    pub fn call_enable(instance: *runtime.Instance, cap: GLenum) anyerror!void {
        if (comptime !implemented.call_enable) @compileError("WebGLRenderingContextBaseImpl declares no call_enable: WebGLRenderingContextBase.enable is not implemented");

        return try WebGLRenderingContextBaseImpl.call_enable(instance, cap);
    }

    pub fn call_uniform1i(instance: *runtime.Instance, location: ?*runtime.Instance, x: GLint) anyerror!void {
        if (comptime !implemented.call_uniform1i) @compileError("WebGLRenderingContextBaseImpl declares no call_uniform1i: WebGLRenderingContextBase.uniform1i is not implemented");

        return try WebGLRenderingContextBaseImpl.call_uniform1i(instance, location, x);
    }

    pub fn call_bindFramebuffer(instance: *runtime.Instance, target: GLenum, framebuffer: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.call_bindFramebuffer) @compileError("WebGLRenderingContextBaseImpl declares no call_bindFramebuffer: WebGLRenderingContextBase.bindFramebuffer is not implemented");

        return try WebGLRenderingContextBaseImpl.call_bindFramebuffer(instance, target, framebuffer);
    }

    pub fn call_createFramebuffer(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createFramebuffer) @compileError("WebGLRenderingContextBaseImpl declares no call_createFramebuffer: WebGLRenderingContextBase.createFramebuffer is not implemented");
        return try WebGLRenderingContextBaseImpl.call_createFramebuffer(instance);
    }

    pub fn call_depthFunc(instance: *runtime.Instance, func: GLenum) anyerror!void {
        if (comptime !implemented.call_depthFunc) @compileError("WebGLRenderingContextBaseImpl declares no call_depthFunc: WebGLRenderingContextBase.depthFunc is not implemented");

        return try WebGLRenderingContextBaseImpl.call_depthFunc(instance, func);
    }

    pub fn call_getUniformLocation(instance: *runtime.Instance, program: *runtime.Instance, name: runtime.DOMString) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_getUniformLocation) @compileError("WebGLRenderingContextBaseImpl declares no call_getUniformLocation: WebGLRenderingContextBase.getUniformLocation is not implemented");

        return try WebGLRenderingContextBaseImpl.call_getUniformLocation(instance, program, name);
    }

    pub fn call_stencilMaskSeparate(instance: *runtime.Instance, face: GLenum, mask: GLuint) anyerror!void {
        if (comptime !implemented.call_stencilMaskSeparate) @compileError("WebGLRenderingContextBaseImpl declares no call_stencilMaskSeparate: WebGLRenderingContextBase.stencilMaskSeparate is not implemented");

        return try WebGLRenderingContextBaseImpl.call_stencilMaskSeparate(instance, face, mask);
    }

    pub fn call_useProgram(instance: *runtime.Instance, program: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.call_useProgram) @compileError("WebGLRenderingContextBaseImpl declares no call_useProgram: WebGLRenderingContextBase.useProgram is not implemented");

        return try WebGLRenderingContextBaseImpl.call_useProgram(instance, program);
    }

    pub fn call_vertexAttrib2f(instance: *runtime.Instance, index: GLuint, x: GLfloat, y: GLfloat) anyerror!void {
        if (comptime !implemented.call_vertexAttrib2f) @compileError("WebGLRenderingContextBaseImpl declares no call_vertexAttrib2f: WebGLRenderingContextBase.vertexAttrib2f is not implemented");

        return try WebGLRenderingContextBaseImpl.call_vertexAttrib2f(instance, index, x, y);
    }

    pub fn call_drawingBufferStorage(instance: *runtime.Instance, sizedFormat: GLenum, width: u32, height: u32) anyerror!void {
        if (comptime !implemented.call_drawingBufferStorage) @compileError("WebGLRenderingContextBaseImpl declares no call_drawingBufferStorage: WebGLRenderingContextBase.drawingBufferStorage is not implemented");

        return try WebGLRenderingContextBaseImpl.call_drawingBufferStorage(instance, sizedFormat, width, height);
    }

    pub fn call_getRenderbufferParameter(instance: *runtime.Instance, target: GLenum, pname: GLenum) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getRenderbufferParameter) @compileError("WebGLRenderingContextBaseImpl declares no call_getRenderbufferParameter: WebGLRenderingContextBase.getRenderbufferParameter is not implemented");

        return try WebGLRenderingContextBaseImpl.call_getRenderbufferParameter(instance, target, pname);
    }

    pub fn call_detachShader(instance: *runtime.Instance, program: *runtime.Instance, shader: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_detachShader) @compileError("WebGLRenderingContextBaseImpl declares no call_detachShader: WebGLRenderingContextBase.detachShader is not implemented");

        return try WebGLRenderingContextBaseImpl.call_detachShader(instance, program, shader);
    }

    pub fn call_clearDepth(instance: *runtime.Instance, depth: GLclampf) anyerror!void {
        if (comptime !implemented.call_clearDepth) @compileError("WebGLRenderingContextBaseImpl declares no call_clearDepth: WebGLRenderingContextBase.clearDepth is not implemented");

        return try WebGLRenderingContextBaseImpl.call_clearDepth(instance, depth);
    }

    /// Extended attributes: [WebGLHandlesContextLoss]
    pub fn call_getError(instance: *runtime.Instance) anyerror!GLenum {
        if (comptime !implemented.call_getError) @compileError("WebGLRenderingContextBaseImpl declares no call_getError: WebGLRenderingContextBase.getError is not implemented");
        return try WebGLRenderingContextBaseImpl.call_getError(instance);
    }

    pub fn call_getFramebufferAttachmentParameter(instance: *runtime.Instance, target: GLenum, attachment: GLenum, pname: GLenum) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getFramebufferAttachmentParameter) @compileError("WebGLRenderingContextBaseImpl declares no call_getFramebufferAttachmentParameter: WebGLRenderingContextBase.getFramebufferAttachmentParameter is not implemented");

        return try WebGLRenderingContextBaseImpl.call_getFramebufferAttachmentParameter(instance, target, attachment, pname);
    }

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_bindAttribLocation", 0, "WebGLProgram" },
        .{ "call_isTexture", 0, "WebGLTexture" },
        .{ "call_getAttachedShaders", 0, "WebGLProgram" },
        .{ "call_deleteShader", 0, "WebGLShader" },
        .{ "call_getProgramInfoLog", 0, "WebGLProgram" },
        .{ "call_uniform4i", 0, "WebGLUniformLocation" },
        .{ "call_getUniform", 0, "WebGLProgram" },
        .{ "call_getUniform", 1, "WebGLUniformLocation" },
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
        .{ "call_uniform3i", 0, "WebGLUniformLocation" },
        .{ "call_getActiveAttrib", 0, "WebGLProgram" },
        .{ "call_getShaderSource", 0, "WebGLShader" },
        .{ "call_bindBuffer", 1, "WebGLBuffer" },
        .{ "call_isProgram", 0, "WebGLProgram" },
        .{ "call_uniform2f", 0, "WebGLUniformLocation" },
        .{ "call_isFramebuffer", 0, "WebGLFramebuffer" },
        .{ "call_getAttribLocation", 0, "WebGLProgram" },
        .{ "call_isRenderbuffer", 0, "WebGLRenderbuffer" },
        .{ "call_getActiveUniform", 0, "WebGLProgram" },
        .{ "call_getShaderParameter", 0, "WebGLShader" },
        .{ "call_bindRenderbuffer", 1, "WebGLRenderbuffer" },
        .{ "call_deleteProgram", 0, "WebGLProgram" },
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
        .get_canvas = false, // WebGLRenderingContextBaseImpl.get_canvas is a NotImplemented stub
        .get_drawingBufferWidth = false, // WebGLRenderingContextBaseImpl.get_drawingBufferWidth is a NotImplemented stub
        .get_drawingBufferHeight = false, // WebGLRenderingContextBaseImpl.get_drawingBufferHeight is a NotImplemented stub
        .get_drawingBufferFormat = false, // WebGLRenderingContextBaseImpl.get_drawingBufferFormat is a NotImplemented stub
        .get_drawingBufferColorSpace = false, // WebGLRenderingContextBaseImpl.get_drawingBufferColorSpace is a NotImplemented stub
        .set_drawingBufferColorSpace = false, // WebGLRenderingContextBaseImpl.set_drawingBufferColorSpace is a NotImplemented stub
        .get_unpackColorSpace = false, // WebGLRenderingContextBaseImpl.get_unpackColorSpace is a NotImplemented stub
        .set_unpackColorSpace = false, // WebGLRenderingContextBaseImpl.set_unpackColorSpace is a NotImplemented stub
        .call_generateMipmap = false, // WebGLRenderingContextBaseImpl.call_generateMipmap is a NotImplemented stub
        .call_viewport = false, // WebGLRenderingContextBaseImpl.call_viewport is a NotImplemented stub
        .call_drawElements = false, // WebGLRenderingContextBaseImpl.call_drawElements is a NotImplemented stub
        .call_vertexAttrib4f = false, // WebGLRenderingContextBaseImpl.call_vertexAttrib4f is a NotImplemented stub
        .call_renderbufferStorage = false, // WebGLRenderingContextBaseImpl.call_renderbufferStorage is a NotImplemented stub
        .call_bindAttribLocation = false, // WebGLRenderingContextBaseImpl.call_bindAttribLocation is a NotImplemented stub
        .call_getVertexAttribOffset = false, // WebGLRenderingContextBaseImpl.call_getVertexAttribOffset is a NotImplemented stub
        .call_lineWidth = false, // WebGLRenderingContextBaseImpl.call_lineWidth is a NotImplemented stub
        .call_colorMask = false, // WebGLRenderingContextBaseImpl.call_colorMask is a NotImplemented stub
        .call_isTexture = false, // WebGLRenderingContextBaseImpl.call_isTexture is a NotImplemented stub
        .call_createBuffer = false, // WebGLRenderingContextBaseImpl.call_createBuffer is a NotImplemented stub
        .call_getTexParameter = false, // WebGLRenderingContextBaseImpl.call_getTexParameter is a NotImplemented stub
        .call_getAttachedShaders = @hasDecl(WebGLRenderingContextBaseImpl, "call_getAttachedShaders"),
        .call_stencilOpSeparate = false, // WebGLRenderingContextBaseImpl.call_stencilOpSeparate is a NotImplemented stub
        .call_deleteShader = false, // WebGLRenderingContextBaseImpl.call_deleteShader is a NotImplemented stub
        .call_getProgramInfoLog = @hasDecl(WebGLRenderingContextBaseImpl, "call_getProgramInfoLog"),
        .call_pixelStorei = false, // WebGLRenderingContextBaseImpl.call_pixelStorei is a NotImplemented stub
        .call_copyTexSubImage2D = false, // WebGLRenderingContextBaseImpl.call_copyTexSubImage2D is a NotImplemented stub
        .call_texParameterf = false, // WebGLRenderingContextBaseImpl.call_texParameterf is a NotImplemented stub
        .call_blendFuncSeparate = false, // WebGLRenderingContextBaseImpl.call_blendFuncSeparate is a NotImplemented stub
        .call_isEnabled = false, // WebGLRenderingContextBaseImpl.call_isEnabled is a NotImplemented stub
        .call_drawArrays = false, // WebGLRenderingContextBaseImpl.call_drawArrays is a NotImplemented stub
        .call_createRenderbuffer = false, // WebGLRenderingContextBaseImpl.call_createRenderbuffer is a NotImplemented stub
        .call_depthMask = false, // WebGLRenderingContextBaseImpl.call_depthMask is a NotImplemented stub
        .call_uniform4i = false, // WebGLRenderingContextBaseImpl.call_uniform4i is a NotImplemented stub
        .call_blendEquation = false, // WebGLRenderingContextBaseImpl.call_blendEquation is a NotImplemented stub
        .call_stencilOp = false, // WebGLRenderingContextBaseImpl.call_stencilOp is a NotImplemented stub
        .call_getUniform = false, // WebGLRenderingContextBaseImpl.call_getUniform is a NotImplemented stub
        .call_clearStencil = false, // WebGLRenderingContextBaseImpl.call_clearStencil is a NotImplemented stub
        .call_disable = false, // WebGLRenderingContextBaseImpl.call_disable is a NotImplemented stub
        .call_vertexAttrib1fv = false, // WebGLRenderingContextBaseImpl.call_vertexAttrib1fv is a NotImplemented stub
        .call_getBufferParameter = false, // WebGLRenderingContextBaseImpl.call_getBufferParameter is a NotImplemented stub
        .call_vertexAttrib2fv = false, // WebGLRenderingContextBaseImpl.call_vertexAttrib2fv is a NotImplemented stub
        .call_makeXRCompatible = false, // WebGLRenderingContextBaseImpl.call_makeXRCompatible is a NotImplemented stub
        .call_isShader = false, // WebGLRenderingContextBaseImpl.call_isShader is a NotImplemented stub
        .call_deleteRenderbuffer = false, // WebGLRenderingContextBaseImpl.call_deleteRenderbuffer is a NotImplemented stub
        .call_vertexAttrib1f = false, // WebGLRenderingContextBaseImpl.call_vertexAttrib1f is a NotImplemented stub
        .call_compileShader = false, // WebGLRenderingContextBaseImpl.call_compileShader is a NotImplemented stub
        .call_getVertexAttrib = false, // WebGLRenderingContextBaseImpl.call_getVertexAttrib is a NotImplemented stub
        .call_isBuffer = false, // WebGLRenderingContextBaseImpl.call_isBuffer is a NotImplemented stub
        .call_createTexture = false, // WebGLRenderingContextBaseImpl.call_createTexture is a NotImplemented stub
        .call_blendFunc = false, // WebGLRenderingContextBaseImpl.call_blendFunc is a NotImplemented stub
        .call_uniform1f = false, // WebGLRenderingContextBaseImpl.call_uniform1f is a NotImplemented stub
        .call_isContextLost = false, // WebGLRenderingContextBaseImpl.call_isContextLost is a NotImplemented stub
        .call_getContextAttributes = @hasDecl(WebGLRenderingContextBaseImpl, "call_getContextAttributes"),
        .call_getParameter = false, // WebGLRenderingContextBaseImpl.call_getParameter is a NotImplemented stub
        .call_sampleCoverage = false, // WebGLRenderingContextBaseImpl.call_sampleCoverage is a NotImplemented stub
        .call_texParameteri = false, // WebGLRenderingContextBaseImpl.call_texParameteri is a NotImplemented stub
        .call_framebufferTexture2D = false, // WebGLRenderingContextBaseImpl.call_framebufferTexture2D is a NotImplemented stub
        .call_polygonOffset = false, // WebGLRenderingContextBaseImpl.call_polygonOffset is a NotImplemented stub
        .call_cullFace = false, // WebGLRenderingContextBaseImpl.call_cullFace is a NotImplemented stub
        .call_stencilMask = false, // WebGLRenderingContextBaseImpl.call_stencilMask is a NotImplemented stub
        .call_clearColor = false, // WebGLRenderingContextBaseImpl.call_clearColor is a NotImplemented stub
        .call_enableVertexAttribArray = false, // WebGLRenderingContextBaseImpl.call_enableVertexAttribArray is a NotImplemented stub
        .call_flush = false, // WebGLRenderingContextBaseImpl.call_flush is a NotImplemented stub
        .call_getSupportedExtensions = @hasDecl(WebGLRenderingContextBaseImpl, "call_getSupportedExtensions"),
        .call_attachShader = false, // WebGLRenderingContextBaseImpl.call_attachShader is a NotImplemented stub
        .call_deleteFramebuffer = false, // WebGLRenderingContextBaseImpl.call_deleteFramebuffer is a NotImplemented stub
        .call_getShaderInfoLog = @hasDecl(WebGLRenderingContextBaseImpl, "call_getShaderInfoLog"),
        .call_hint = false, // WebGLRenderingContextBaseImpl.call_hint is a NotImplemented stub
        .call_vertexAttrib4fv = false, // WebGLRenderingContextBaseImpl.call_vertexAttrib4fv is a NotImplemented stub
        .call_bindTexture = false, // WebGLRenderingContextBaseImpl.call_bindTexture is a NotImplemented stub
        .call_copyTexImage2D = false, // WebGLRenderingContextBaseImpl.call_copyTexImage2D is a NotImplemented stub
        .call_getProgramParameter = false, // WebGLRenderingContextBaseImpl.call_getProgramParameter is a NotImplemented stub
        .call_stencilFuncSeparate = false, // WebGLRenderingContextBaseImpl.call_stencilFuncSeparate is a NotImplemented stub
        .call_uniform2i = false, // WebGLRenderingContextBaseImpl.call_uniform2i is a NotImplemented stub
        .call_activeTexture = false, // WebGLRenderingContextBaseImpl.call_activeTexture is a NotImplemented stub
        .call_deleteBuffer = false, // WebGLRenderingContextBaseImpl.call_deleteBuffer is a NotImplemented stub
        .call_shaderSource = false, // WebGLRenderingContextBaseImpl.call_shaderSource is a NotImplemented stub
        .call_scissor = false, // WebGLRenderingContextBaseImpl.call_scissor is a NotImplemented stub
        .call_uniform4f = false, // WebGLRenderingContextBaseImpl.call_uniform4f is a NotImplemented stub
        .call_depthRange = false, // WebGLRenderingContextBaseImpl.call_depthRange is a NotImplemented stub
        .call_clear = false, // WebGLRenderingContextBaseImpl.call_clear is a NotImplemented stub
        .call_deleteTexture = false, // WebGLRenderingContextBaseImpl.call_deleteTexture is a NotImplemented stub
        .call_linkProgram = false, // WebGLRenderingContextBaseImpl.call_linkProgram is a NotImplemented stub
        .call_framebufferRenderbuffer = false, // WebGLRenderingContextBaseImpl.call_framebufferRenderbuffer is a NotImplemented stub
        .call_frontFace = false, // WebGLRenderingContextBaseImpl.call_frontFace is a NotImplemented stub
        .call_uniform3f = false, // WebGLRenderingContextBaseImpl.call_uniform3f is a NotImplemented stub
        .call_validateProgram = false, // WebGLRenderingContextBaseImpl.call_validateProgram is a NotImplemented stub
        .call_vertexAttribPointer = false, // WebGLRenderingContextBaseImpl.call_vertexAttribPointer is a NotImplemented stub
        .call_createProgram = false, // WebGLRenderingContextBaseImpl.call_createProgram is a NotImplemented stub
        .call_disableVertexAttribArray = false, // WebGLRenderingContextBaseImpl.call_disableVertexAttribArray is a NotImplemented stub
        .call_blendEquationSeparate = false, // WebGLRenderingContextBaseImpl.call_blendEquationSeparate is a NotImplemented stub
        .call_uniform3i = false, // WebGLRenderingContextBaseImpl.call_uniform3i is a NotImplemented stub
        .call_vertexAttrib3f = false, // WebGLRenderingContextBaseImpl.call_vertexAttrib3f is a NotImplemented stub
        .call_getActiveAttrib = @hasDecl(WebGLRenderingContextBaseImpl, "call_getActiveAttrib"),
        .call_getShaderSource = @hasDecl(WebGLRenderingContextBaseImpl, "call_getShaderSource"),
        .call_blendColor = false, // WebGLRenderingContextBaseImpl.call_blendColor is a NotImplemented stub
        .call_stencilFunc = false, // WebGLRenderingContextBaseImpl.call_stencilFunc is a NotImplemented stub
        .call_checkFramebufferStatus = false, // WebGLRenderingContextBaseImpl.call_checkFramebufferStatus is a NotImplemented stub
        .call_bindBuffer = false, // WebGLRenderingContextBaseImpl.call_bindBuffer is a NotImplemented stub
        .call_getExtension = @hasDecl(WebGLRenderingContextBaseImpl, "call_getExtension"),
        .call_getShaderPrecisionFormat = @hasDecl(WebGLRenderingContextBaseImpl, "call_getShaderPrecisionFormat"),
        .call_isProgram = false, // WebGLRenderingContextBaseImpl.call_isProgram is a NotImplemented stub
        .call_uniform2f = false, // WebGLRenderingContextBaseImpl.call_uniform2f is a NotImplemented stub
        .call_isFramebuffer = false, // WebGLRenderingContextBaseImpl.call_isFramebuffer is a NotImplemented stub
        .call_finish = false, // WebGLRenderingContextBaseImpl.call_finish is a NotImplemented stub
        .call_getAttribLocation = false, // WebGLRenderingContextBaseImpl.call_getAttribLocation is a NotImplemented stub
        .call_isRenderbuffer = false, // WebGLRenderingContextBaseImpl.call_isRenderbuffer is a NotImplemented stub
        .call_getActiveUniform = @hasDecl(WebGLRenderingContextBaseImpl, "call_getActiveUniform"),
        .call_vertexAttrib3fv = false, // WebGLRenderingContextBaseImpl.call_vertexAttrib3fv is a NotImplemented stub
        .call_getShaderParameter = false, // WebGLRenderingContextBaseImpl.call_getShaderParameter is a NotImplemented stub
        .call_bindRenderbuffer = false, // WebGLRenderingContextBaseImpl.call_bindRenderbuffer is a NotImplemented stub
        .call_deleteProgram = false, // WebGLRenderingContextBaseImpl.call_deleteProgram is a NotImplemented stub
        .call_createShader = @hasDecl(WebGLRenderingContextBaseImpl, "call_createShader"),
        .call_enable = false, // WebGLRenderingContextBaseImpl.call_enable is a NotImplemented stub
        .call_uniform1i = false, // WebGLRenderingContextBaseImpl.call_uniform1i is a NotImplemented stub
        .call_bindFramebuffer = false, // WebGLRenderingContextBaseImpl.call_bindFramebuffer is a NotImplemented stub
        .call_createFramebuffer = false, // WebGLRenderingContextBaseImpl.call_createFramebuffer is a NotImplemented stub
        .call_depthFunc = false, // WebGLRenderingContextBaseImpl.call_depthFunc is a NotImplemented stub
        .call_getUniformLocation = @hasDecl(WebGLRenderingContextBaseImpl, "call_getUniformLocation"),
        .call_stencilMaskSeparate = false, // WebGLRenderingContextBaseImpl.call_stencilMaskSeparate is a NotImplemented stub
        .call_useProgram = false, // WebGLRenderingContextBaseImpl.call_useProgram is a NotImplemented stub
        .call_vertexAttrib2f = false, // WebGLRenderingContextBaseImpl.call_vertexAttrib2f is a NotImplemented stub
        .call_drawingBufferStorage = false, // WebGLRenderingContextBaseImpl.call_drawingBufferStorage is a NotImplemented stub
        .call_getRenderbufferParameter = false, // WebGLRenderingContextBaseImpl.call_getRenderbufferParameter is a NotImplemented stub
        .call_detachShader = false, // WebGLRenderingContextBaseImpl.call_detachShader is a NotImplemented stub
        .call_clearDepth = false, // WebGLRenderingContextBaseImpl.call_clearDepth is a NotImplemented stub
        .call_getError = false, // WebGLRenderingContextBaseImpl.call_getError is a NotImplemented stub
        .call_getFramebufferAttachmentParameter = false, // WebGLRenderingContextBaseImpl.call_getFramebufferAttachmentParameter is a NotImplemented stub
    };
};
