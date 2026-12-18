//! Generated from: webgl2.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const WebGL2RenderingContextBaseImpl = @import("impls").WebGL2RenderingContextBase;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const WebGLActiveInfo = @import("interfaces").WebGLActiveInfo;
const GLboolean = @import("typedefs").GLboolean;
const WebGLSampler = @import("interfaces").WebGLSampler;
const WebGLVertexArrayObject = @import("interfaces").WebGLVertexArrayObject;
const GLint = @import("typedefs").GLint;
const ArrayBufferView = @import("typedefs").ArrayBufferView;
const WebGLTransformFeedback = @import("interfaces").WebGLTransformFeedback;
const WebGLSync = @import("interfaces").WebGLSync;
const GLenum = @import("typedefs").GLenum;
const GLsizeiptr = @import("typedefs").GLsizeiptr;
const GLintptr = @import("typedefs").GLintptr;
const WebGLProgram = @import("interfaces").WebGLProgram;
const WebGLBuffer = @import("interfaces").WebGLBuffer;
const WebGLTexture = @import("interfaces").WebGLTexture;
const Int32List = @import("typedefs").Int32List;
const GLfloat = @import("typedefs").GLfloat;
const GLint64 = @import("typedefs").GLint64;
const GLuint64 = @import("typedefs").GLuint64;
const GLbitfield = @import("typedefs").GLbitfield;
const Float32List = @import("typedefs").Float32List;
const TexImageSource = @import("typedefs").TexImageSource;
const GLuint = @import("typedefs").GLuint;
const GLsizei = @import("typedefs").GLsizei;
const WebGLUniformLocation = @import("interfaces").WebGLUniformLocation;
const Uint32List = @import("typedefs").Uint32List;
const WebGLQuery = @import("interfaces").WebGLQuery;
const DOMString = @import("typedefs").DOMString;

pub const WebGL2RenderingContextBase = struct {
    pub const Meta = struct {
        pub const name = "WebGL2RenderingContextBase";
        pub const is_mixin = true;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("WebGL2RenderingContextBase", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "copyBufferSubData", "call_copyBufferSubData", 5 },
            .{ "getBufferSubData", "call_getBufferSubData", 3 },
            .{ "blitFramebuffer", "call_blitFramebuffer", 10 },
            .{ "framebufferTextureLayer", "call_framebufferTextureLayer", 5 },
            .{ "invalidateFramebuffer", "call_invalidateFramebuffer", 2 },
            .{ "invalidateSubFramebuffer", "call_invalidateSubFramebuffer", 6 },
            .{ "readBuffer", "call_readBuffer", 1 },
            .{ "getInternalformatParameter", "call_getInternalformatParameter", 3 },
            .{ "renderbufferStorageMultisample", "call_renderbufferStorageMultisample", 5 },
            .{ "texStorage2D", "call_texStorage2D", 5 },
            .{ "texStorage3D", "call_texStorage3D", 6 },
            .{ "texImage3D", "call_texImage3D", 10 },
            .{ "texSubImage3D", "call_texSubImage3D", 11 },
            .{ "copyTexSubImage3D", "call_copyTexSubImage3D", 9 },
            .{ "compressedTexImage3D", "call_compressedTexImage3D", 8 },
            .{ "compressedTexSubImage3D", "call_compressedTexSubImage3D", 10 },
            .{ "getFragDataLocation", "call_getFragDataLocation", 2 },
            .{ "uniform1ui", "call_uniform1ui", 2 },
            .{ "uniform2ui", "call_uniform2ui", 3 },
            .{ "uniform3ui", "call_uniform3ui", 4 },
            .{ "uniform4ui", "call_uniform4ui", 5 },
            .{ "uniform1uiv", "call_uniform1uiv", 2 },
            .{ "uniform2uiv", "call_uniform2uiv", 2 },
            .{ "uniform3uiv", "call_uniform3uiv", 2 },
            .{ "uniform4uiv", "call_uniform4uiv", 2 },
            .{ "uniformMatrix3x2fv", "call_uniformMatrix3x2fv", 3 },
            .{ "uniformMatrix4x2fv", "call_uniformMatrix4x2fv", 3 },
            .{ "uniformMatrix2x3fv", "call_uniformMatrix2x3fv", 3 },
            .{ "uniformMatrix4x3fv", "call_uniformMatrix4x3fv", 3 },
            .{ "uniformMatrix2x4fv", "call_uniformMatrix2x4fv", 3 },
            .{ "uniformMatrix3x4fv", "call_uniformMatrix3x4fv", 3 },
            .{ "vertexAttribI4i", "call_vertexAttribI4i", 5 },
            .{ "vertexAttribI4iv", "call_vertexAttribI4iv", 2 },
            .{ "vertexAttribI4ui", "call_vertexAttribI4ui", 5 },
            .{ "vertexAttribI4uiv", "call_vertexAttribI4uiv", 2 },
            .{ "vertexAttribIPointer", "call_vertexAttribIPointer", 5 },
            .{ "vertexAttribDivisor", "call_vertexAttribDivisor", 2 },
            .{ "drawArraysInstanced", "call_drawArraysInstanced", 4 },
            .{ "drawElementsInstanced", "call_drawElementsInstanced", 5 },
            .{ "drawRangeElements", "call_drawRangeElements", 6 },
            .{ "drawBuffers", "call_drawBuffers", 1 },
            .{ "clearBufferfv", "call_clearBufferfv", 3 },
            .{ "clearBufferiv", "call_clearBufferiv", 3 },
            .{ "clearBufferuiv", "call_clearBufferuiv", 3 },
            .{ "clearBufferfi", "call_clearBufferfi", 4 },
            .{ "createQuery", "call_createQuery", 0 },
            .{ "deleteQuery", "call_deleteQuery", 1 },
            .{ "isQuery", "call_isQuery", 1 },
            .{ "beginQuery", "call_beginQuery", 2 },
            .{ "endQuery", "call_endQuery", 1 },
            .{ "getQuery", "call_getQuery", 2 },
            .{ "getQueryParameter", "call_getQueryParameter", 2 },
            .{ "createSampler", "call_createSampler", 0 },
            .{ "deleteSampler", "call_deleteSampler", 1 },
            .{ "isSampler", "call_isSampler", 1 },
            .{ "bindSampler", "call_bindSampler", 2 },
            .{ "samplerParameteri", "call_samplerParameteri", 3 },
            .{ "samplerParameterf", "call_samplerParameterf", 3 },
            .{ "getSamplerParameter", "call_getSamplerParameter", 2 },
            .{ "fenceSync", "call_fenceSync", 2 },
            .{ "isSync", "call_isSync", 1 },
            .{ "deleteSync", "call_deleteSync", 1 },
            .{ "clientWaitSync", "call_clientWaitSync", 3 },
            .{ "waitSync", "call_waitSync", 3 },
            .{ "getSyncParameter", "call_getSyncParameter", 2 },
            .{ "createTransformFeedback", "call_createTransformFeedback", 0 },
            .{ "deleteTransformFeedback", "call_deleteTransformFeedback", 1 },
            .{ "isTransformFeedback", "call_isTransformFeedback", 1 },
            .{ "bindTransformFeedback", "call_bindTransformFeedback", 2 },
            .{ "beginTransformFeedback", "call_beginTransformFeedback", 1 },
            .{ "endTransformFeedback", "call_endTransformFeedback", 0 },
            .{ "transformFeedbackVaryings", "call_transformFeedbackVaryings", 3 },
            .{ "getTransformFeedbackVarying", "call_getTransformFeedbackVarying", 2 },
            .{ "pauseTransformFeedback", "call_pauseTransformFeedback", 0 },
            .{ "resumeTransformFeedback", "call_resumeTransformFeedback", 0 },
            .{ "bindBufferBase", "call_bindBufferBase", 3 },
            .{ "bindBufferRange", "call_bindBufferRange", 5 },
            .{ "getIndexedParameter", "call_getIndexedParameter", 2 },
            .{ "getUniformIndices", "call_getUniformIndices", 2 },
            .{ "getActiveUniforms", "call_getActiveUniforms", 3 },
            .{ "getUniformBlockIndex", "call_getUniformBlockIndex", 2 },
            .{ "getActiveUniformBlockParameter", "call_getActiveUniformBlockParameter", 3 },
            .{ "getActiveUniformBlockName", "call_getActiveUniformBlockName", 2 },
            .{ "uniformBlockBinding", "call_uniformBlockBinding", 3 },
            .{ "createVertexArray", "call_createVertexArray", 0 },
            .{ "deleteVertexArray", "call_deleteVertexArray", 1 },
            .{ "isVertexArray", "call_isVertexArray", 1 },
            .{ "bindVertexArray", "call_bindVertexArray", 1 },
        });

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "READ_BUFFER", "get_READ_BUFFER" },
            .{ "UNPACK_ROW_LENGTH", "get_UNPACK_ROW_LENGTH" },
            .{ "UNPACK_SKIP_ROWS", "get_UNPACK_SKIP_ROWS" },
            .{ "UNPACK_SKIP_PIXELS", "get_UNPACK_SKIP_PIXELS" },
            .{ "PACK_ROW_LENGTH", "get_PACK_ROW_LENGTH" },
            .{ "PACK_SKIP_ROWS", "get_PACK_SKIP_ROWS" },
            .{ "PACK_SKIP_PIXELS", "get_PACK_SKIP_PIXELS" },
            .{ "COLOR", "get_COLOR" },
            .{ "DEPTH", "get_DEPTH" },
            .{ "STENCIL", "get_STENCIL" },
            .{ "RED", "get_RED" },
            .{ "RGB8", "get_RGB8" },
            .{ "RGB10_A2", "get_RGB10_A2" },
            .{ "TEXTURE_BINDING_3D", "get_TEXTURE_BINDING_3D" },
            .{ "UNPACK_SKIP_IMAGES", "get_UNPACK_SKIP_IMAGES" },
            .{ "UNPACK_IMAGE_HEIGHT", "get_UNPACK_IMAGE_HEIGHT" },
            .{ "TEXTURE_3D", "get_TEXTURE_3D" },
            .{ "TEXTURE_WRAP_R", "get_TEXTURE_WRAP_R" },
            .{ "MAX_3D_TEXTURE_SIZE", "get_MAX_3D_TEXTURE_SIZE" },
            .{ "UNSIGNED_INT_2_10_10_10_REV", "get_UNSIGNED_INT_2_10_10_10_REV" },
            .{ "MAX_ELEMENTS_VERTICES", "get_MAX_ELEMENTS_VERTICES" },
            .{ "MAX_ELEMENTS_INDICES", "get_MAX_ELEMENTS_INDICES" },
            .{ "TEXTURE_MIN_LOD", "get_TEXTURE_MIN_LOD" },
            .{ "TEXTURE_MAX_LOD", "get_TEXTURE_MAX_LOD" },
            .{ "TEXTURE_BASE_LEVEL", "get_TEXTURE_BASE_LEVEL" },
            .{ "TEXTURE_MAX_LEVEL", "get_TEXTURE_MAX_LEVEL" },
            .{ "MIN", "get_MIN" },
            .{ "MAX", "get_MAX" },
            .{ "DEPTH_COMPONENT24", "get_DEPTH_COMPONENT24" },
            .{ "MAX_TEXTURE_LOD_BIAS", "get_MAX_TEXTURE_LOD_BIAS" },
            .{ "TEXTURE_COMPARE_MODE", "get_TEXTURE_COMPARE_MODE" },
            .{ "TEXTURE_COMPARE_FUNC", "get_TEXTURE_COMPARE_FUNC" },
            .{ "CURRENT_QUERY", "get_CURRENT_QUERY" },
            .{ "QUERY_RESULT", "get_QUERY_RESULT" },
            .{ "QUERY_RESULT_AVAILABLE", "get_QUERY_RESULT_AVAILABLE" },
            .{ "STREAM_READ", "get_STREAM_READ" },
            .{ "STREAM_COPY", "get_STREAM_COPY" },
            .{ "STATIC_READ", "get_STATIC_READ" },
            .{ "STATIC_COPY", "get_STATIC_COPY" },
            .{ "DYNAMIC_READ", "get_DYNAMIC_READ" },
            .{ "DYNAMIC_COPY", "get_DYNAMIC_COPY" },
            .{ "MAX_DRAW_BUFFERS", "get_MAX_DRAW_BUFFERS" },
            .{ "DRAW_BUFFER0", "get_DRAW_BUFFER0" },
            .{ "DRAW_BUFFER1", "get_DRAW_BUFFER1" },
            .{ "DRAW_BUFFER2", "get_DRAW_BUFFER2" },
            .{ "DRAW_BUFFER3", "get_DRAW_BUFFER3" },
            .{ "DRAW_BUFFER4", "get_DRAW_BUFFER4" },
            .{ "DRAW_BUFFER5", "get_DRAW_BUFFER5" },
            .{ "DRAW_BUFFER6", "get_DRAW_BUFFER6" },
            .{ "DRAW_BUFFER7", "get_DRAW_BUFFER7" },
            .{ "DRAW_BUFFER8", "get_DRAW_BUFFER8" },
            .{ "DRAW_BUFFER9", "get_DRAW_BUFFER9" },
            .{ "DRAW_BUFFER10", "get_DRAW_BUFFER10" },
            .{ "DRAW_BUFFER11", "get_DRAW_BUFFER11" },
            .{ "DRAW_BUFFER12", "get_DRAW_BUFFER12" },
            .{ "DRAW_BUFFER13", "get_DRAW_BUFFER13" },
            .{ "DRAW_BUFFER14", "get_DRAW_BUFFER14" },
            .{ "DRAW_BUFFER15", "get_DRAW_BUFFER15" },
            .{ "MAX_FRAGMENT_UNIFORM_COMPONENTS", "get_MAX_FRAGMENT_UNIFORM_COMPONENTS" },
            .{ "MAX_VERTEX_UNIFORM_COMPONENTS", "get_MAX_VERTEX_UNIFORM_COMPONENTS" },
            .{ "SAMPLER_3D", "get_SAMPLER_3D" },
            .{ "SAMPLER_2D_SHADOW", "get_SAMPLER_2D_SHADOW" },
            .{ "FRAGMENT_SHADER_DERIVATIVE_HINT", "get_FRAGMENT_SHADER_DERIVATIVE_HINT" },
            .{ "PIXEL_PACK_BUFFER", "get_PIXEL_PACK_BUFFER" },
            .{ "PIXEL_UNPACK_BUFFER", "get_PIXEL_UNPACK_BUFFER" },
            .{ "PIXEL_PACK_BUFFER_BINDING", "get_PIXEL_PACK_BUFFER_BINDING" },
            .{ "PIXEL_UNPACK_BUFFER_BINDING", "get_PIXEL_UNPACK_BUFFER_BINDING" },
            .{ "FLOAT_MAT2x3", "get_FLOAT_MAT2x3" },
            .{ "FLOAT_MAT2x4", "get_FLOAT_MAT2x4" },
            .{ "FLOAT_MAT3x2", "get_FLOAT_MAT3x2" },
            .{ "FLOAT_MAT3x4", "get_FLOAT_MAT3x4" },
            .{ "FLOAT_MAT4x2", "get_FLOAT_MAT4x2" },
            .{ "FLOAT_MAT4x3", "get_FLOAT_MAT4x3" },
            .{ "SRGB", "get_SRGB" },
            .{ "SRGB8", "get_SRGB8" },
            .{ "SRGB8_ALPHA8", "get_SRGB8_ALPHA8" },
            .{ "COMPARE_REF_TO_TEXTURE", "get_COMPARE_REF_TO_TEXTURE" },
            .{ "RGBA32F", "get_RGBA32F" },
            .{ "RGB32F", "get_RGB32F" },
            .{ "RGBA16F", "get_RGBA16F" },
            .{ "RGB16F", "get_RGB16F" },
            .{ "VERTEX_ATTRIB_ARRAY_INTEGER", "get_VERTEX_ATTRIB_ARRAY_INTEGER" },
            .{ "MAX_ARRAY_TEXTURE_LAYERS", "get_MAX_ARRAY_TEXTURE_LAYERS" },
            .{ "MIN_PROGRAM_TEXEL_OFFSET", "get_MIN_PROGRAM_TEXEL_OFFSET" },
            .{ "MAX_PROGRAM_TEXEL_OFFSET", "get_MAX_PROGRAM_TEXEL_OFFSET" },
            .{ "MAX_VARYING_COMPONENTS", "get_MAX_VARYING_COMPONENTS" },
            .{ "TEXTURE_2D_ARRAY", "get_TEXTURE_2D_ARRAY" },
            .{ "TEXTURE_BINDING_2D_ARRAY", "get_TEXTURE_BINDING_2D_ARRAY" },
            .{ "R11F_G11F_B10F", "get_R11F_G11F_B10F" },
            .{ "UNSIGNED_INT_10F_11F_11F_REV", "get_UNSIGNED_INT_10F_11F_11F_REV" },
            .{ "RGB9_E5", "get_RGB9_E5" },
            .{ "UNSIGNED_INT_5_9_9_9_REV", "get_UNSIGNED_INT_5_9_9_9_REV" },
            .{ "TRANSFORM_FEEDBACK_BUFFER_MODE", "get_TRANSFORM_FEEDBACK_BUFFER_MODE" },
            .{ "MAX_TRANSFORM_FEEDBACK_SEPARATE_COMPONENTS", "get_MAX_TRANSFORM_FEEDBACK_SEPARATE_COMPONENTS" },
            .{ "TRANSFORM_FEEDBACK_VARYINGS", "get_TRANSFORM_FEEDBACK_VARYINGS" },
            .{ "TRANSFORM_FEEDBACK_BUFFER_START", "get_TRANSFORM_FEEDBACK_BUFFER_START" },
            .{ "TRANSFORM_FEEDBACK_BUFFER_SIZE", "get_TRANSFORM_FEEDBACK_BUFFER_SIZE" },
            .{ "TRANSFORM_FEEDBACK_PRIMITIVES_WRITTEN", "get_TRANSFORM_FEEDBACK_PRIMITIVES_WRITTEN" },
            .{ "RASTERIZER_DISCARD", "get_RASTERIZER_DISCARD" },
            .{ "MAX_TRANSFORM_FEEDBACK_INTERLEAVED_COMPONENTS", "get_MAX_TRANSFORM_FEEDBACK_INTERLEAVED_COMPONENTS" },
            .{ "MAX_TRANSFORM_FEEDBACK_SEPARATE_ATTRIBS", "get_MAX_TRANSFORM_FEEDBACK_SEPARATE_ATTRIBS" },
            .{ "INTERLEAVED_ATTRIBS", "get_INTERLEAVED_ATTRIBS" },
            .{ "SEPARATE_ATTRIBS", "get_SEPARATE_ATTRIBS" },
            .{ "TRANSFORM_FEEDBACK_BUFFER", "get_TRANSFORM_FEEDBACK_BUFFER" },
            .{ "TRANSFORM_FEEDBACK_BUFFER_BINDING", "get_TRANSFORM_FEEDBACK_BUFFER_BINDING" },
            .{ "RGBA32UI", "get_RGBA32UI" },
            .{ "RGB32UI", "get_RGB32UI" },
            .{ "RGBA16UI", "get_RGBA16UI" },
            .{ "RGB16UI", "get_RGB16UI" },
            .{ "RGBA8UI", "get_RGBA8UI" },
            .{ "RGB8UI", "get_RGB8UI" },
            .{ "RGBA32I", "get_RGBA32I" },
            .{ "RGB32I", "get_RGB32I" },
            .{ "RGBA16I", "get_RGBA16I" },
            .{ "RGB16I", "get_RGB16I" },
            .{ "RGBA8I", "get_RGBA8I" },
            .{ "RGB8I", "get_RGB8I" },
            .{ "RED_INTEGER", "get_RED_INTEGER" },
            .{ "RGB_INTEGER", "get_RGB_INTEGER" },
            .{ "RGBA_INTEGER", "get_RGBA_INTEGER" },
            .{ "SAMPLER_2D_ARRAY", "get_SAMPLER_2D_ARRAY" },
            .{ "SAMPLER_2D_ARRAY_SHADOW", "get_SAMPLER_2D_ARRAY_SHADOW" },
            .{ "SAMPLER_CUBE_SHADOW", "get_SAMPLER_CUBE_SHADOW" },
            .{ "UNSIGNED_INT_VEC2", "get_UNSIGNED_INT_VEC2" },
            .{ "UNSIGNED_INT_VEC3", "get_UNSIGNED_INT_VEC3" },
            .{ "UNSIGNED_INT_VEC4", "get_UNSIGNED_INT_VEC4" },
            .{ "INT_SAMPLER_2D", "get_INT_SAMPLER_2D" },
            .{ "INT_SAMPLER_3D", "get_INT_SAMPLER_3D" },
            .{ "INT_SAMPLER_CUBE", "get_INT_SAMPLER_CUBE" },
            .{ "INT_SAMPLER_2D_ARRAY", "get_INT_SAMPLER_2D_ARRAY" },
            .{ "UNSIGNED_INT_SAMPLER_2D", "get_UNSIGNED_INT_SAMPLER_2D" },
            .{ "UNSIGNED_INT_SAMPLER_3D", "get_UNSIGNED_INT_SAMPLER_3D" },
            .{ "UNSIGNED_INT_SAMPLER_CUBE", "get_UNSIGNED_INT_SAMPLER_CUBE" },
            .{ "UNSIGNED_INT_SAMPLER_2D_ARRAY", "get_UNSIGNED_INT_SAMPLER_2D_ARRAY" },
            .{ "DEPTH_COMPONENT32F", "get_DEPTH_COMPONENT32F" },
            .{ "DEPTH32F_STENCIL8", "get_DEPTH32F_STENCIL8" },
            .{ "FLOAT_32_UNSIGNED_INT_24_8_REV", "get_FLOAT_32_UNSIGNED_INT_24_8_REV" },
            .{ "FRAMEBUFFER_ATTACHMENT_COLOR_ENCODING", "get_FRAMEBUFFER_ATTACHMENT_COLOR_ENCODING" },
            .{ "FRAMEBUFFER_ATTACHMENT_COMPONENT_TYPE", "get_FRAMEBUFFER_ATTACHMENT_COMPONENT_TYPE" },
            .{ "FRAMEBUFFER_ATTACHMENT_RED_SIZE", "get_FRAMEBUFFER_ATTACHMENT_RED_SIZE" },
            .{ "FRAMEBUFFER_ATTACHMENT_GREEN_SIZE", "get_FRAMEBUFFER_ATTACHMENT_GREEN_SIZE" },
            .{ "FRAMEBUFFER_ATTACHMENT_BLUE_SIZE", "get_FRAMEBUFFER_ATTACHMENT_BLUE_SIZE" },
            .{ "FRAMEBUFFER_ATTACHMENT_ALPHA_SIZE", "get_FRAMEBUFFER_ATTACHMENT_ALPHA_SIZE" },
            .{ "FRAMEBUFFER_ATTACHMENT_DEPTH_SIZE", "get_FRAMEBUFFER_ATTACHMENT_DEPTH_SIZE" },
            .{ "FRAMEBUFFER_ATTACHMENT_STENCIL_SIZE", "get_FRAMEBUFFER_ATTACHMENT_STENCIL_SIZE" },
            .{ "FRAMEBUFFER_DEFAULT", "get_FRAMEBUFFER_DEFAULT" },
            .{ "UNSIGNED_INT_24_8", "get_UNSIGNED_INT_24_8" },
            .{ "DEPTH24_STENCIL8", "get_DEPTH24_STENCIL8" },
            .{ "UNSIGNED_NORMALIZED", "get_UNSIGNED_NORMALIZED" },
            .{ "DRAW_FRAMEBUFFER_BINDING", "get_DRAW_FRAMEBUFFER_BINDING" },
            .{ "READ_FRAMEBUFFER", "get_READ_FRAMEBUFFER" },
            .{ "DRAW_FRAMEBUFFER", "get_DRAW_FRAMEBUFFER" },
            .{ "READ_FRAMEBUFFER_BINDING", "get_READ_FRAMEBUFFER_BINDING" },
            .{ "RENDERBUFFER_SAMPLES", "get_RENDERBUFFER_SAMPLES" },
            .{ "FRAMEBUFFER_ATTACHMENT_TEXTURE_LAYER", "get_FRAMEBUFFER_ATTACHMENT_TEXTURE_LAYER" },
            .{ "MAX_COLOR_ATTACHMENTS", "get_MAX_COLOR_ATTACHMENTS" },
            .{ "COLOR_ATTACHMENT1", "get_COLOR_ATTACHMENT1" },
            .{ "COLOR_ATTACHMENT2", "get_COLOR_ATTACHMENT2" },
            .{ "COLOR_ATTACHMENT3", "get_COLOR_ATTACHMENT3" },
            .{ "COLOR_ATTACHMENT4", "get_COLOR_ATTACHMENT4" },
            .{ "COLOR_ATTACHMENT5", "get_COLOR_ATTACHMENT5" },
            .{ "COLOR_ATTACHMENT6", "get_COLOR_ATTACHMENT6" },
            .{ "COLOR_ATTACHMENT7", "get_COLOR_ATTACHMENT7" },
            .{ "COLOR_ATTACHMENT8", "get_COLOR_ATTACHMENT8" },
            .{ "COLOR_ATTACHMENT9", "get_COLOR_ATTACHMENT9" },
            .{ "COLOR_ATTACHMENT10", "get_COLOR_ATTACHMENT10" },
            .{ "COLOR_ATTACHMENT11", "get_COLOR_ATTACHMENT11" },
            .{ "COLOR_ATTACHMENT12", "get_COLOR_ATTACHMENT12" },
            .{ "COLOR_ATTACHMENT13", "get_COLOR_ATTACHMENT13" },
            .{ "COLOR_ATTACHMENT14", "get_COLOR_ATTACHMENT14" },
            .{ "COLOR_ATTACHMENT15", "get_COLOR_ATTACHMENT15" },
            .{ "FRAMEBUFFER_INCOMPLETE_MULTISAMPLE", "get_FRAMEBUFFER_INCOMPLETE_MULTISAMPLE" },
            .{ "MAX_SAMPLES", "get_MAX_SAMPLES" },
            .{ "HALF_FLOAT", "get_HALF_FLOAT" },
            .{ "RG", "get_RG" },
            .{ "RG_INTEGER", "get_RG_INTEGER" },
            .{ "R8", "get_R8" },
            .{ "RG8", "get_RG8" },
            .{ "R16F", "get_R16F" },
            .{ "R32F", "get_R32F" },
            .{ "RG16F", "get_RG16F" },
            .{ "RG32F", "get_RG32F" },
            .{ "R8I", "get_R8I" },
            .{ "R8UI", "get_R8UI" },
            .{ "R16I", "get_R16I" },
            .{ "R16UI", "get_R16UI" },
            .{ "R32I", "get_R32I" },
            .{ "R32UI", "get_R32UI" },
            .{ "RG8I", "get_RG8I" },
            .{ "RG8UI", "get_RG8UI" },
            .{ "RG16I", "get_RG16I" },
            .{ "RG16UI", "get_RG16UI" },
            .{ "RG32I", "get_RG32I" },
            .{ "RG32UI", "get_RG32UI" },
            .{ "VERTEX_ARRAY_BINDING", "get_VERTEX_ARRAY_BINDING" },
            .{ "R8_SNORM", "get_R8_SNORM" },
            .{ "RG8_SNORM", "get_RG8_SNORM" },
            .{ "RGB8_SNORM", "get_RGB8_SNORM" },
            .{ "RGBA8_SNORM", "get_RGBA8_SNORM" },
            .{ "SIGNED_NORMALIZED", "get_SIGNED_NORMALIZED" },
            .{ "COPY_READ_BUFFER", "get_COPY_READ_BUFFER" },
            .{ "COPY_WRITE_BUFFER", "get_COPY_WRITE_BUFFER" },
            .{ "COPY_READ_BUFFER_BINDING", "get_COPY_READ_BUFFER_BINDING" },
            .{ "COPY_WRITE_BUFFER_BINDING", "get_COPY_WRITE_BUFFER_BINDING" },
            .{ "UNIFORM_BUFFER", "get_UNIFORM_BUFFER" },
            .{ "UNIFORM_BUFFER_BINDING", "get_UNIFORM_BUFFER_BINDING" },
            .{ "UNIFORM_BUFFER_START", "get_UNIFORM_BUFFER_START" },
            .{ "UNIFORM_BUFFER_SIZE", "get_UNIFORM_BUFFER_SIZE" },
            .{ "MAX_VERTEX_UNIFORM_BLOCKS", "get_MAX_VERTEX_UNIFORM_BLOCKS" },
            .{ "MAX_FRAGMENT_UNIFORM_BLOCKS", "get_MAX_FRAGMENT_UNIFORM_BLOCKS" },
            .{ "MAX_COMBINED_UNIFORM_BLOCKS", "get_MAX_COMBINED_UNIFORM_BLOCKS" },
            .{ "MAX_UNIFORM_BUFFER_BINDINGS", "get_MAX_UNIFORM_BUFFER_BINDINGS" },
            .{ "MAX_UNIFORM_BLOCK_SIZE", "get_MAX_UNIFORM_BLOCK_SIZE" },
            .{ "MAX_COMBINED_VERTEX_UNIFORM_COMPONENTS", "get_MAX_COMBINED_VERTEX_UNIFORM_COMPONENTS" },
            .{ "MAX_COMBINED_FRAGMENT_UNIFORM_COMPONENTS", "get_MAX_COMBINED_FRAGMENT_UNIFORM_COMPONENTS" },
            .{ "UNIFORM_BUFFER_OFFSET_ALIGNMENT", "get_UNIFORM_BUFFER_OFFSET_ALIGNMENT" },
            .{ "ACTIVE_UNIFORM_BLOCKS", "get_ACTIVE_UNIFORM_BLOCKS" },
            .{ "UNIFORM_TYPE", "get_UNIFORM_TYPE" },
            .{ "UNIFORM_SIZE", "get_UNIFORM_SIZE" },
            .{ "UNIFORM_BLOCK_INDEX", "get_UNIFORM_BLOCK_INDEX" },
            .{ "UNIFORM_OFFSET", "get_UNIFORM_OFFSET" },
            .{ "UNIFORM_ARRAY_STRIDE", "get_UNIFORM_ARRAY_STRIDE" },
            .{ "UNIFORM_MATRIX_STRIDE", "get_UNIFORM_MATRIX_STRIDE" },
            .{ "UNIFORM_IS_ROW_MAJOR", "get_UNIFORM_IS_ROW_MAJOR" },
            .{ "UNIFORM_BLOCK_BINDING", "get_UNIFORM_BLOCK_BINDING" },
            .{ "UNIFORM_BLOCK_DATA_SIZE", "get_UNIFORM_BLOCK_DATA_SIZE" },
            .{ "UNIFORM_BLOCK_ACTIVE_UNIFORMS", "get_UNIFORM_BLOCK_ACTIVE_UNIFORMS" },
            .{ "UNIFORM_BLOCK_ACTIVE_UNIFORM_INDICES", "get_UNIFORM_BLOCK_ACTIVE_UNIFORM_INDICES" },
            .{ "UNIFORM_BLOCK_REFERENCED_BY_VERTEX_SHADER", "get_UNIFORM_BLOCK_REFERENCED_BY_VERTEX_SHADER" },
            .{ "UNIFORM_BLOCK_REFERENCED_BY_FRAGMENT_SHADER", "get_UNIFORM_BLOCK_REFERENCED_BY_FRAGMENT_SHADER" },
            .{ "INVALID_INDEX", "get_INVALID_INDEX" },
            .{ "MAX_VERTEX_OUTPUT_COMPONENTS", "get_MAX_VERTEX_OUTPUT_COMPONENTS" },
            .{ "MAX_FRAGMENT_INPUT_COMPONENTS", "get_MAX_FRAGMENT_INPUT_COMPONENTS" },
            .{ "MAX_SERVER_WAIT_TIMEOUT", "get_MAX_SERVER_WAIT_TIMEOUT" },
            .{ "OBJECT_TYPE", "get_OBJECT_TYPE" },
            .{ "SYNC_CONDITION", "get_SYNC_CONDITION" },
            .{ "SYNC_STATUS", "get_SYNC_STATUS" },
            .{ "SYNC_FLAGS", "get_SYNC_FLAGS" },
            .{ "SYNC_FENCE", "get_SYNC_FENCE" },
            .{ "SYNC_GPU_COMMANDS_COMPLETE", "get_SYNC_GPU_COMMANDS_COMPLETE" },
            .{ "UNSIGNALED", "get_UNSIGNALED" },
            .{ "SIGNALED", "get_SIGNALED" },
            .{ "ALREADY_SIGNALED", "get_ALREADY_SIGNALED" },
            .{ "TIMEOUT_EXPIRED", "get_TIMEOUT_EXPIRED" },
            .{ "CONDITION_SATISFIED", "get_CONDITION_SATISFIED" },
            .{ "WAIT_FAILED", "get_WAIT_FAILED" },
            .{ "SYNC_FLUSH_COMMANDS_BIT", "get_SYNC_FLUSH_COMMANDS_BIT" },
            .{ "VERTEX_ATTRIB_ARRAY_DIVISOR", "get_VERTEX_ATTRIB_ARRAY_DIVISOR" },
            .{ "ANY_SAMPLES_PASSED", "get_ANY_SAMPLES_PASSED" },
            .{ "ANY_SAMPLES_PASSED_CONSERVATIVE", "get_ANY_SAMPLES_PASSED_CONSERVATIVE" },
            .{ "SAMPLER_BINDING", "get_SAMPLER_BINDING" },
            .{ "RGB10_A2UI", "get_RGB10_A2UI" },
            .{ "INT_2_10_10_10_REV", "get_INT_2_10_10_10_REV" },
            .{ "TRANSFORM_FEEDBACK", "get_TRANSFORM_FEEDBACK" },
            .{ "TRANSFORM_FEEDBACK_PAUSED", "get_TRANSFORM_FEEDBACK_PAUSED" },
            .{ "TRANSFORM_FEEDBACK_ACTIVE", "get_TRANSFORM_FEEDBACK_ACTIVE" },
            .{ "TRANSFORM_FEEDBACK_BINDING", "get_TRANSFORM_FEEDBACK_BINDING" },
            .{ "TEXTURE_IMMUTABLE_FORMAT", "get_TEXTURE_IMMUTABLE_FORMAT" },
            .{ "MAX_ELEMENT_INDEX", "get_MAX_ELEMENT_INDEX" },
            .{ "TEXTURE_IMMUTABLE_LEVELS", "get_TEXTURE_IMMUTABLE_LEVELS" },
            .{ "TIMEOUT_IGNORED", "get_TIMEOUT_IGNORED" },
            .{ "MAX_CLIENT_WAIT_TIMEOUT_WEBGL", "get_MAX_CLIENT_WAIT_TIMEOUT_WEBGL" },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "copyBufferSubData",
            "getBufferSubData",
            "blitFramebuffer",
            "framebufferTextureLayer",
            "invalidateFramebuffer",
            "invalidateSubFramebuffer",
            "readBuffer",
            "getInternalformatParameter",
            "renderbufferStorageMultisample",
            "texStorage2D",
            "texStorage3D",
            "texImage3D",
            "texSubImage3D",
            "copyTexSubImage3D",
            "compressedTexImage3D",
            "compressedTexSubImage3D",
            "getFragDataLocation",
            "uniform1ui",
            "uniform2ui",
            "uniform3ui",
            "uniform4ui",
            "uniform1uiv",
            "uniform2uiv",
            "uniform3uiv",
            "uniform4uiv",
            "uniformMatrix3x2fv",
            "uniformMatrix4x2fv",
            "uniformMatrix2x3fv",
            "uniformMatrix4x3fv",
            "uniformMatrix2x4fv",
            "uniformMatrix3x4fv",
            "vertexAttribI4i",
            "vertexAttribI4iv",
            "vertexAttribI4ui",
            "vertexAttribI4uiv",
            "vertexAttribIPointer",
            "vertexAttribDivisor",
            "drawArraysInstanced",
            "drawElementsInstanced",
            "drawRangeElements",
            "drawBuffers",
            "clearBufferfv",
            "clearBufferiv",
            "clearBufferuiv",
            "clearBufferfi",
            "createQuery",
            "deleteQuery",
            "isQuery",
            "beginQuery",
            "endQuery",
            "getQuery",
            "getQueryParameter",
            "createSampler",
            "deleteSampler",
            "isSampler",
            "bindSampler",
            "samplerParameteri",
            "samplerParameterf",
            "getSamplerParameter",
            "fenceSync",
            "isSync",
            "deleteSync",
            "clientWaitSync",
            "waitSync",
            "getSyncParameter",
            "createTransformFeedback",
            "deleteTransformFeedback",
            "isTransformFeedback",
            "bindTransformFeedback",
            "beginTransformFeedback",
            "endTransformFeedback",
            "transformFeedbackVaryings",
            "getTransformFeedbackVarying",
            "pauseTransformFeedback",
            "resumeTransformFeedback",
            "bindBufferBase",
            "bindBufferRange",
            "getIndexedParameter",
            "getUniformIndices",
            "getActiveUniforms",
            "getUniformBlockIndex",
            "getActiveUniformBlockParameter",
            "getActiveUniformBlockName",
            "uniformBlockBinding",
            "createVertexArray",
            "deleteVertexArray",
            "isVertexArray",
            "bindVertexArray",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("WebGL2RenderingContextBase", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("WebGL2RenderingContextBase", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*WebGL2RenderingContextBaseImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const GLenum READ_BUFFER = 3074;
    pub fn get_READ_BUFFER() GLenum {
        return 3074;
    }

    /// WebIDL constant: const GLenum UNPACK_ROW_LENGTH = 3314;
    pub fn get_UNPACK_ROW_LENGTH() GLenum {
        return 3314;
    }

    /// WebIDL constant: const GLenum UNPACK_SKIP_ROWS = 3315;
    pub fn get_UNPACK_SKIP_ROWS() GLenum {
        return 3315;
    }

    /// WebIDL constant: const GLenum UNPACK_SKIP_PIXELS = 3316;
    pub fn get_UNPACK_SKIP_PIXELS() GLenum {
        return 3316;
    }

    /// WebIDL constant: const GLenum PACK_ROW_LENGTH = 3330;
    pub fn get_PACK_ROW_LENGTH() GLenum {
        return 3330;
    }

    /// WebIDL constant: const GLenum PACK_SKIP_ROWS = 3331;
    pub fn get_PACK_SKIP_ROWS() GLenum {
        return 3331;
    }

    /// WebIDL constant: const GLenum PACK_SKIP_PIXELS = 3332;
    pub fn get_PACK_SKIP_PIXELS() GLenum {
        return 3332;
    }

    /// WebIDL constant: const GLenum COLOR = 6144;
    pub fn get_COLOR() GLenum {
        return 6144;
    }

    /// WebIDL constant: const GLenum DEPTH = 6145;
    pub fn get_DEPTH() GLenum {
        return 6145;
    }

    /// WebIDL constant: const GLenum STENCIL = 6146;
    pub fn get_STENCIL() GLenum {
        return 6146;
    }

    /// WebIDL constant: const GLenum RED = 6403;
    pub fn get_RED() GLenum {
        return 6403;
    }

    /// WebIDL constant: const GLenum RGB8 = 32849;
    pub fn get_RGB8() GLenum {
        return 32849;
    }

    /// WebIDL constant: const GLenum RGB10_A2 = 32857;
    pub fn get_RGB10_A2() GLenum {
        return 32857;
    }

    /// WebIDL constant: const GLenum TEXTURE_BINDING_3D = 32874;
    pub fn get_TEXTURE_BINDING_3D() GLenum {
        return 32874;
    }

    /// WebIDL constant: const GLenum UNPACK_SKIP_IMAGES = 32877;
    pub fn get_UNPACK_SKIP_IMAGES() GLenum {
        return 32877;
    }

    /// WebIDL constant: const GLenum UNPACK_IMAGE_HEIGHT = 32878;
    pub fn get_UNPACK_IMAGE_HEIGHT() GLenum {
        return 32878;
    }

    /// WebIDL constant: const GLenum TEXTURE_3D = 32879;
    pub fn get_TEXTURE_3D() GLenum {
        return 32879;
    }

    /// WebIDL constant: const GLenum TEXTURE_WRAP_R = 32882;
    pub fn get_TEXTURE_WRAP_R() GLenum {
        return 32882;
    }

    /// WebIDL constant: const GLenum MAX_3D_TEXTURE_SIZE = 32883;
    pub fn get_MAX_3D_TEXTURE_SIZE() GLenum {
        return 32883;
    }

    /// WebIDL constant: const GLenum UNSIGNED_INT_2_10_10_10_REV = 33640;
    pub fn get_UNSIGNED_INT_2_10_10_10_REV() GLenum {
        return 33640;
    }

    /// WebIDL constant: const GLenum MAX_ELEMENTS_VERTICES = 33000;
    pub fn get_MAX_ELEMENTS_VERTICES() GLenum {
        return 33000;
    }

    /// WebIDL constant: const GLenum MAX_ELEMENTS_INDICES = 33001;
    pub fn get_MAX_ELEMENTS_INDICES() GLenum {
        return 33001;
    }

    /// WebIDL constant: const GLenum TEXTURE_MIN_LOD = 33082;
    pub fn get_TEXTURE_MIN_LOD() GLenum {
        return 33082;
    }

    /// WebIDL constant: const GLenum TEXTURE_MAX_LOD = 33083;
    pub fn get_TEXTURE_MAX_LOD() GLenum {
        return 33083;
    }

    /// WebIDL constant: const GLenum TEXTURE_BASE_LEVEL = 33084;
    pub fn get_TEXTURE_BASE_LEVEL() GLenum {
        return 33084;
    }

    /// WebIDL constant: const GLenum TEXTURE_MAX_LEVEL = 33085;
    pub fn get_TEXTURE_MAX_LEVEL() GLenum {
        return 33085;
    }

    /// WebIDL constant: const GLenum MIN = 32775;
    pub fn get_MIN() GLenum {
        return 32775;
    }

    /// WebIDL constant: const GLenum MAX = 32776;
    pub fn get_MAX() GLenum {
        return 32776;
    }

    /// WebIDL constant: const GLenum DEPTH_COMPONENT24 = 33190;
    pub fn get_DEPTH_COMPONENT24() GLenum {
        return 33190;
    }

    /// WebIDL constant: const GLenum MAX_TEXTURE_LOD_BIAS = 34045;
    pub fn get_MAX_TEXTURE_LOD_BIAS() GLenum {
        return 34045;
    }

    /// WebIDL constant: const GLenum TEXTURE_COMPARE_MODE = 34892;
    pub fn get_TEXTURE_COMPARE_MODE() GLenum {
        return 34892;
    }

    /// WebIDL constant: const GLenum TEXTURE_COMPARE_FUNC = 34893;
    pub fn get_TEXTURE_COMPARE_FUNC() GLenum {
        return 34893;
    }

    /// WebIDL constant: const GLenum CURRENT_QUERY = 34917;
    pub fn get_CURRENT_QUERY() GLenum {
        return 34917;
    }

    /// WebIDL constant: const GLenum QUERY_RESULT = 34918;
    pub fn get_QUERY_RESULT() GLenum {
        return 34918;
    }

    /// WebIDL constant: const GLenum QUERY_RESULT_AVAILABLE = 34919;
    pub fn get_QUERY_RESULT_AVAILABLE() GLenum {
        return 34919;
    }

    /// WebIDL constant: const GLenum STREAM_READ = 35041;
    pub fn get_STREAM_READ() GLenum {
        return 35041;
    }

    /// WebIDL constant: const GLenum STREAM_COPY = 35042;
    pub fn get_STREAM_COPY() GLenum {
        return 35042;
    }

    /// WebIDL constant: const GLenum STATIC_READ = 35045;
    pub fn get_STATIC_READ() GLenum {
        return 35045;
    }

    /// WebIDL constant: const GLenum STATIC_COPY = 35046;
    pub fn get_STATIC_COPY() GLenum {
        return 35046;
    }

    /// WebIDL constant: const GLenum DYNAMIC_READ = 35049;
    pub fn get_DYNAMIC_READ() GLenum {
        return 35049;
    }

    /// WebIDL constant: const GLenum DYNAMIC_COPY = 35050;
    pub fn get_DYNAMIC_COPY() GLenum {
        return 35050;
    }

    /// WebIDL constant: const GLenum MAX_DRAW_BUFFERS = 34852;
    pub fn get_MAX_DRAW_BUFFERS() GLenum {
        return 34852;
    }

    /// WebIDL constant: const GLenum DRAW_BUFFER0 = 34853;
    pub fn get_DRAW_BUFFER0() GLenum {
        return 34853;
    }

    /// WebIDL constant: const GLenum DRAW_BUFFER1 = 34854;
    pub fn get_DRAW_BUFFER1() GLenum {
        return 34854;
    }

    /// WebIDL constant: const GLenum DRAW_BUFFER2 = 34855;
    pub fn get_DRAW_BUFFER2() GLenum {
        return 34855;
    }

    /// WebIDL constant: const GLenum DRAW_BUFFER3 = 34856;
    pub fn get_DRAW_BUFFER3() GLenum {
        return 34856;
    }

    /// WebIDL constant: const GLenum DRAW_BUFFER4 = 34857;
    pub fn get_DRAW_BUFFER4() GLenum {
        return 34857;
    }

    /// WebIDL constant: const GLenum DRAW_BUFFER5 = 34858;
    pub fn get_DRAW_BUFFER5() GLenum {
        return 34858;
    }

    /// WebIDL constant: const GLenum DRAW_BUFFER6 = 34859;
    pub fn get_DRAW_BUFFER6() GLenum {
        return 34859;
    }

    /// WebIDL constant: const GLenum DRAW_BUFFER7 = 34860;
    pub fn get_DRAW_BUFFER7() GLenum {
        return 34860;
    }

    /// WebIDL constant: const GLenum DRAW_BUFFER8 = 34861;
    pub fn get_DRAW_BUFFER8() GLenum {
        return 34861;
    }

    /// WebIDL constant: const GLenum DRAW_BUFFER9 = 34862;
    pub fn get_DRAW_BUFFER9() GLenum {
        return 34862;
    }

    /// WebIDL constant: const GLenum DRAW_BUFFER10 = 34863;
    pub fn get_DRAW_BUFFER10() GLenum {
        return 34863;
    }

    /// WebIDL constant: const GLenum DRAW_BUFFER11 = 34864;
    pub fn get_DRAW_BUFFER11() GLenum {
        return 34864;
    }

    /// WebIDL constant: const GLenum DRAW_BUFFER12 = 34865;
    pub fn get_DRAW_BUFFER12() GLenum {
        return 34865;
    }

    /// WebIDL constant: const GLenum DRAW_BUFFER13 = 34866;
    pub fn get_DRAW_BUFFER13() GLenum {
        return 34866;
    }

    /// WebIDL constant: const GLenum DRAW_BUFFER14 = 34867;
    pub fn get_DRAW_BUFFER14() GLenum {
        return 34867;
    }

    /// WebIDL constant: const GLenum DRAW_BUFFER15 = 34868;
    pub fn get_DRAW_BUFFER15() GLenum {
        return 34868;
    }

    /// WebIDL constant: const GLenum MAX_FRAGMENT_UNIFORM_COMPONENTS = 35657;
    pub fn get_MAX_FRAGMENT_UNIFORM_COMPONENTS() GLenum {
        return 35657;
    }

    /// WebIDL constant: const GLenum MAX_VERTEX_UNIFORM_COMPONENTS = 35658;
    pub fn get_MAX_VERTEX_UNIFORM_COMPONENTS() GLenum {
        return 35658;
    }

    /// WebIDL constant: const GLenum SAMPLER_3D = 35679;
    pub fn get_SAMPLER_3D() GLenum {
        return 35679;
    }

    /// WebIDL constant: const GLenum SAMPLER_2D_SHADOW = 35682;
    pub fn get_SAMPLER_2D_SHADOW() GLenum {
        return 35682;
    }

    /// WebIDL constant: const GLenum FRAGMENT_SHADER_DERIVATIVE_HINT = 35723;
    pub fn get_FRAGMENT_SHADER_DERIVATIVE_HINT() GLenum {
        return 35723;
    }

    /// WebIDL constant: const GLenum PIXEL_PACK_BUFFER = 35051;
    pub fn get_PIXEL_PACK_BUFFER() GLenum {
        return 35051;
    }

    /// WebIDL constant: const GLenum PIXEL_UNPACK_BUFFER = 35052;
    pub fn get_PIXEL_UNPACK_BUFFER() GLenum {
        return 35052;
    }

    /// WebIDL constant: const GLenum PIXEL_PACK_BUFFER_BINDING = 35053;
    pub fn get_PIXEL_PACK_BUFFER_BINDING() GLenum {
        return 35053;
    }

    /// WebIDL constant: const GLenum PIXEL_UNPACK_BUFFER_BINDING = 35055;
    pub fn get_PIXEL_UNPACK_BUFFER_BINDING() GLenum {
        return 35055;
    }

    /// WebIDL constant: const GLenum FLOAT_MAT2x3 = 35685;
    pub fn get_FLOAT_MAT2x3() GLenum {
        return 35685;
    }

    /// WebIDL constant: const GLenum FLOAT_MAT2x4 = 35686;
    pub fn get_FLOAT_MAT2x4() GLenum {
        return 35686;
    }

    /// WebIDL constant: const GLenum FLOAT_MAT3x2 = 35687;
    pub fn get_FLOAT_MAT3x2() GLenum {
        return 35687;
    }

    /// WebIDL constant: const GLenum FLOAT_MAT3x4 = 35688;
    pub fn get_FLOAT_MAT3x4() GLenum {
        return 35688;
    }

    /// WebIDL constant: const GLenum FLOAT_MAT4x2 = 35689;
    pub fn get_FLOAT_MAT4x2() GLenum {
        return 35689;
    }

    /// WebIDL constant: const GLenum FLOAT_MAT4x3 = 35690;
    pub fn get_FLOAT_MAT4x3() GLenum {
        return 35690;
    }

    /// WebIDL constant: const GLenum SRGB = 35904;
    pub fn get_SRGB() GLenum {
        return 35904;
    }

    /// WebIDL constant: const GLenum SRGB8 = 35905;
    pub fn get_SRGB8() GLenum {
        return 35905;
    }

    /// WebIDL constant: const GLenum SRGB8_ALPHA8 = 35907;
    pub fn get_SRGB8_ALPHA8() GLenum {
        return 35907;
    }

    /// WebIDL constant: const GLenum COMPARE_REF_TO_TEXTURE = 34894;
    pub fn get_COMPARE_REF_TO_TEXTURE() GLenum {
        return 34894;
    }

    /// WebIDL constant: const GLenum RGBA32F = 34836;
    pub fn get_RGBA32F() GLenum {
        return 34836;
    }

    /// WebIDL constant: const GLenum RGB32F = 34837;
    pub fn get_RGB32F() GLenum {
        return 34837;
    }

    /// WebIDL constant: const GLenum RGBA16F = 34842;
    pub fn get_RGBA16F() GLenum {
        return 34842;
    }

    /// WebIDL constant: const GLenum RGB16F = 34843;
    pub fn get_RGB16F() GLenum {
        return 34843;
    }

    /// WebIDL constant: const GLenum VERTEX_ATTRIB_ARRAY_INTEGER = 35069;
    pub fn get_VERTEX_ATTRIB_ARRAY_INTEGER() GLenum {
        return 35069;
    }

    /// WebIDL constant: const GLenum MAX_ARRAY_TEXTURE_LAYERS = 35071;
    pub fn get_MAX_ARRAY_TEXTURE_LAYERS() GLenum {
        return 35071;
    }

    /// WebIDL constant: const GLenum MIN_PROGRAM_TEXEL_OFFSET = 35076;
    pub fn get_MIN_PROGRAM_TEXEL_OFFSET() GLenum {
        return 35076;
    }

    /// WebIDL constant: const GLenum MAX_PROGRAM_TEXEL_OFFSET = 35077;
    pub fn get_MAX_PROGRAM_TEXEL_OFFSET() GLenum {
        return 35077;
    }

    /// WebIDL constant: const GLenum MAX_VARYING_COMPONENTS = 35659;
    pub fn get_MAX_VARYING_COMPONENTS() GLenum {
        return 35659;
    }

    /// WebIDL constant: const GLenum TEXTURE_2D_ARRAY = 35866;
    pub fn get_TEXTURE_2D_ARRAY() GLenum {
        return 35866;
    }

    /// WebIDL constant: const GLenum TEXTURE_BINDING_2D_ARRAY = 35869;
    pub fn get_TEXTURE_BINDING_2D_ARRAY() GLenum {
        return 35869;
    }

    /// WebIDL constant: const GLenum R11F_G11F_B10F = 35898;
    pub fn get_R11F_G11F_B10F() GLenum {
        return 35898;
    }

    /// WebIDL constant: const GLenum UNSIGNED_INT_10F_11F_11F_REV = 35899;
    pub fn get_UNSIGNED_INT_10F_11F_11F_REV() GLenum {
        return 35899;
    }

    /// WebIDL constant: const GLenum RGB9_E5 = 35901;
    pub fn get_RGB9_E5() GLenum {
        return 35901;
    }

    /// WebIDL constant: const GLenum UNSIGNED_INT_5_9_9_9_REV = 35902;
    pub fn get_UNSIGNED_INT_5_9_9_9_REV() GLenum {
        return 35902;
    }

    /// WebIDL constant: const GLenum TRANSFORM_FEEDBACK_BUFFER_MODE = 35967;
    pub fn get_TRANSFORM_FEEDBACK_BUFFER_MODE() GLenum {
        return 35967;
    }

    /// WebIDL constant: const GLenum MAX_TRANSFORM_FEEDBACK_SEPARATE_COMPONENTS = 35968;
    pub fn get_MAX_TRANSFORM_FEEDBACK_SEPARATE_COMPONENTS() GLenum {
        return 35968;
    }

    /// WebIDL constant: const GLenum TRANSFORM_FEEDBACK_VARYINGS = 35971;
    pub fn get_TRANSFORM_FEEDBACK_VARYINGS() GLenum {
        return 35971;
    }

    /// WebIDL constant: const GLenum TRANSFORM_FEEDBACK_BUFFER_START = 35972;
    pub fn get_TRANSFORM_FEEDBACK_BUFFER_START() GLenum {
        return 35972;
    }

    /// WebIDL constant: const GLenum TRANSFORM_FEEDBACK_BUFFER_SIZE = 35973;
    pub fn get_TRANSFORM_FEEDBACK_BUFFER_SIZE() GLenum {
        return 35973;
    }

    /// WebIDL constant: const GLenum TRANSFORM_FEEDBACK_PRIMITIVES_WRITTEN = 35976;
    pub fn get_TRANSFORM_FEEDBACK_PRIMITIVES_WRITTEN() GLenum {
        return 35976;
    }

    /// WebIDL constant: const GLenum RASTERIZER_DISCARD = 35977;
    pub fn get_RASTERIZER_DISCARD() GLenum {
        return 35977;
    }

    /// WebIDL constant: const GLenum MAX_TRANSFORM_FEEDBACK_INTERLEAVED_COMPONENTS = 35978;
    pub fn get_MAX_TRANSFORM_FEEDBACK_INTERLEAVED_COMPONENTS() GLenum {
        return 35978;
    }

    /// WebIDL constant: const GLenum MAX_TRANSFORM_FEEDBACK_SEPARATE_ATTRIBS = 35979;
    pub fn get_MAX_TRANSFORM_FEEDBACK_SEPARATE_ATTRIBS() GLenum {
        return 35979;
    }

    /// WebIDL constant: const GLenum INTERLEAVED_ATTRIBS = 35980;
    pub fn get_INTERLEAVED_ATTRIBS() GLenum {
        return 35980;
    }

    /// WebIDL constant: const GLenum SEPARATE_ATTRIBS = 35981;
    pub fn get_SEPARATE_ATTRIBS() GLenum {
        return 35981;
    }

    /// WebIDL constant: const GLenum TRANSFORM_FEEDBACK_BUFFER = 35982;
    pub fn get_TRANSFORM_FEEDBACK_BUFFER() GLenum {
        return 35982;
    }

    /// WebIDL constant: const GLenum TRANSFORM_FEEDBACK_BUFFER_BINDING = 35983;
    pub fn get_TRANSFORM_FEEDBACK_BUFFER_BINDING() GLenum {
        return 35983;
    }

    /// WebIDL constant: const GLenum RGBA32UI = 36208;
    pub fn get_RGBA32UI() GLenum {
        return 36208;
    }

    /// WebIDL constant: const GLenum RGB32UI = 36209;
    pub fn get_RGB32UI() GLenum {
        return 36209;
    }

    /// WebIDL constant: const GLenum RGBA16UI = 36214;
    pub fn get_RGBA16UI() GLenum {
        return 36214;
    }

    /// WebIDL constant: const GLenum RGB16UI = 36215;
    pub fn get_RGB16UI() GLenum {
        return 36215;
    }

    /// WebIDL constant: const GLenum RGBA8UI = 36220;
    pub fn get_RGBA8UI() GLenum {
        return 36220;
    }

    /// WebIDL constant: const GLenum RGB8UI = 36221;
    pub fn get_RGB8UI() GLenum {
        return 36221;
    }

    /// WebIDL constant: const GLenum RGBA32I = 36226;
    pub fn get_RGBA32I() GLenum {
        return 36226;
    }

    /// WebIDL constant: const GLenum RGB32I = 36227;
    pub fn get_RGB32I() GLenum {
        return 36227;
    }

    /// WebIDL constant: const GLenum RGBA16I = 36232;
    pub fn get_RGBA16I() GLenum {
        return 36232;
    }

    /// WebIDL constant: const GLenum RGB16I = 36233;
    pub fn get_RGB16I() GLenum {
        return 36233;
    }

    /// WebIDL constant: const GLenum RGBA8I = 36238;
    pub fn get_RGBA8I() GLenum {
        return 36238;
    }

    /// WebIDL constant: const GLenum RGB8I = 36239;
    pub fn get_RGB8I() GLenum {
        return 36239;
    }

    /// WebIDL constant: const GLenum RED_INTEGER = 36244;
    pub fn get_RED_INTEGER() GLenum {
        return 36244;
    }

    /// WebIDL constant: const GLenum RGB_INTEGER = 36248;
    pub fn get_RGB_INTEGER() GLenum {
        return 36248;
    }

    /// WebIDL constant: const GLenum RGBA_INTEGER = 36249;
    pub fn get_RGBA_INTEGER() GLenum {
        return 36249;
    }

    /// WebIDL constant: const GLenum SAMPLER_2D_ARRAY = 36289;
    pub fn get_SAMPLER_2D_ARRAY() GLenum {
        return 36289;
    }

    /// WebIDL constant: const GLenum SAMPLER_2D_ARRAY_SHADOW = 36292;
    pub fn get_SAMPLER_2D_ARRAY_SHADOW() GLenum {
        return 36292;
    }

    /// WebIDL constant: const GLenum SAMPLER_CUBE_SHADOW = 36293;
    pub fn get_SAMPLER_CUBE_SHADOW() GLenum {
        return 36293;
    }

    /// WebIDL constant: const GLenum UNSIGNED_INT_VEC2 = 36294;
    pub fn get_UNSIGNED_INT_VEC2() GLenum {
        return 36294;
    }

    /// WebIDL constant: const GLenum UNSIGNED_INT_VEC3 = 36295;
    pub fn get_UNSIGNED_INT_VEC3() GLenum {
        return 36295;
    }

    /// WebIDL constant: const GLenum UNSIGNED_INT_VEC4 = 36296;
    pub fn get_UNSIGNED_INT_VEC4() GLenum {
        return 36296;
    }

    /// WebIDL constant: const GLenum INT_SAMPLER_2D = 36298;
    pub fn get_INT_SAMPLER_2D() GLenum {
        return 36298;
    }

    /// WebIDL constant: const GLenum INT_SAMPLER_3D = 36299;
    pub fn get_INT_SAMPLER_3D() GLenum {
        return 36299;
    }

    /// WebIDL constant: const GLenum INT_SAMPLER_CUBE = 36300;
    pub fn get_INT_SAMPLER_CUBE() GLenum {
        return 36300;
    }

    /// WebIDL constant: const GLenum INT_SAMPLER_2D_ARRAY = 36303;
    pub fn get_INT_SAMPLER_2D_ARRAY() GLenum {
        return 36303;
    }

    /// WebIDL constant: const GLenum UNSIGNED_INT_SAMPLER_2D = 36306;
    pub fn get_UNSIGNED_INT_SAMPLER_2D() GLenum {
        return 36306;
    }

    /// WebIDL constant: const GLenum UNSIGNED_INT_SAMPLER_3D = 36307;
    pub fn get_UNSIGNED_INT_SAMPLER_3D() GLenum {
        return 36307;
    }

    /// WebIDL constant: const GLenum UNSIGNED_INT_SAMPLER_CUBE = 36308;
    pub fn get_UNSIGNED_INT_SAMPLER_CUBE() GLenum {
        return 36308;
    }

    /// WebIDL constant: const GLenum UNSIGNED_INT_SAMPLER_2D_ARRAY = 36311;
    pub fn get_UNSIGNED_INT_SAMPLER_2D_ARRAY() GLenum {
        return 36311;
    }

    /// WebIDL constant: const GLenum DEPTH_COMPONENT32F = 36012;
    pub fn get_DEPTH_COMPONENT32F() GLenum {
        return 36012;
    }

    /// WebIDL constant: const GLenum DEPTH32F_STENCIL8 = 36013;
    pub fn get_DEPTH32F_STENCIL8() GLenum {
        return 36013;
    }

    /// WebIDL constant: const GLenum FLOAT_32_UNSIGNED_INT_24_8_REV = 36269;
    pub fn get_FLOAT_32_UNSIGNED_INT_24_8_REV() GLenum {
        return 36269;
    }

    /// WebIDL constant: const GLenum FRAMEBUFFER_ATTACHMENT_COLOR_ENCODING = 33296;
    pub fn get_FRAMEBUFFER_ATTACHMENT_COLOR_ENCODING() GLenum {
        return 33296;
    }

    /// WebIDL constant: const GLenum FRAMEBUFFER_ATTACHMENT_COMPONENT_TYPE = 33297;
    pub fn get_FRAMEBUFFER_ATTACHMENT_COMPONENT_TYPE() GLenum {
        return 33297;
    }

    /// WebIDL constant: const GLenum FRAMEBUFFER_ATTACHMENT_RED_SIZE = 33298;
    pub fn get_FRAMEBUFFER_ATTACHMENT_RED_SIZE() GLenum {
        return 33298;
    }

    /// WebIDL constant: const GLenum FRAMEBUFFER_ATTACHMENT_GREEN_SIZE = 33299;
    pub fn get_FRAMEBUFFER_ATTACHMENT_GREEN_SIZE() GLenum {
        return 33299;
    }

    /// WebIDL constant: const GLenum FRAMEBUFFER_ATTACHMENT_BLUE_SIZE = 33300;
    pub fn get_FRAMEBUFFER_ATTACHMENT_BLUE_SIZE() GLenum {
        return 33300;
    }

    /// WebIDL constant: const GLenum FRAMEBUFFER_ATTACHMENT_ALPHA_SIZE = 33301;
    pub fn get_FRAMEBUFFER_ATTACHMENT_ALPHA_SIZE() GLenum {
        return 33301;
    }

    /// WebIDL constant: const GLenum FRAMEBUFFER_ATTACHMENT_DEPTH_SIZE = 33302;
    pub fn get_FRAMEBUFFER_ATTACHMENT_DEPTH_SIZE() GLenum {
        return 33302;
    }

    /// WebIDL constant: const GLenum FRAMEBUFFER_ATTACHMENT_STENCIL_SIZE = 33303;
    pub fn get_FRAMEBUFFER_ATTACHMENT_STENCIL_SIZE() GLenum {
        return 33303;
    }

    /// WebIDL constant: const GLenum FRAMEBUFFER_DEFAULT = 33304;
    pub fn get_FRAMEBUFFER_DEFAULT() GLenum {
        return 33304;
    }

    /// WebIDL constant: const GLenum UNSIGNED_INT_24_8 = 34042;
    pub fn get_UNSIGNED_INT_24_8() GLenum {
        return 34042;
    }

    /// WebIDL constant: const GLenum DEPTH24_STENCIL8 = 35056;
    pub fn get_DEPTH24_STENCIL8() GLenum {
        return 35056;
    }

    /// WebIDL constant: const GLenum UNSIGNED_NORMALIZED = 35863;
    pub fn get_UNSIGNED_NORMALIZED() GLenum {
        return 35863;
    }

    /// WebIDL constant: const GLenum DRAW_FRAMEBUFFER_BINDING = 36006;
    pub fn get_DRAW_FRAMEBUFFER_BINDING() GLenum {
        return 36006;
    }

    /// WebIDL constant: const GLenum READ_FRAMEBUFFER = 36008;
    pub fn get_READ_FRAMEBUFFER() GLenum {
        return 36008;
    }

    /// WebIDL constant: const GLenum DRAW_FRAMEBUFFER = 36009;
    pub fn get_DRAW_FRAMEBUFFER() GLenum {
        return 36009;
    }

    /// WebIDL constant: const GLenum READ_FRAMEBUFFER_BINDING = 36010;
    pub fn get_READ_FRAMEBUFFER_BINDING() GLenum {
        return 36010;
    }

    /// WebIDL constant: const GLenum RENDERBUFFER_SAMPLES = 36011;
    pub fn get_RENDERBUFFER_SAMPLES() GLenum {
        return 36011;
    }

    /// WebIDL constant: const GLenum FRAMEBUFFER_ATTACHMENT_TEXTURE_LAYER = 36052;
    pub fn get_FRAMEBUFFER_ATTACHMENT_TEXTURE_LAYER() GLenum {
        return 36052;
    }

    /// WebIDL constant: const GLenum MAX_COLOR_ATTACHMENTS = 36063;
    pub fn get_MAX_COLOR_ATTACHMENTS() GLenum {
        return 36063;
    }

    /// WebIDL constant: const GLenum COLOR_ATTACHMENT1 = 36065;
    pub fn get_COLOR_ATTACHMENT1() GLenum {
        return 36065;
    }

    /// WebIDL constant: const GLenum COLOR_ATTACHMENT2 = 36066;
    pub fn get_COLOR_ATTACHMENT2() GLenum {
        return 36066;
    }

    /// WebIDL constant: const GLenum COLOR_ATTACHMENT3 = 36067;
    pub fn get_COLOR_ATTACHMENT3() GLenum {
        return 36067;
    }

    /// WebIDL constant: const GLenum COLOR_ATTACHMENT4 = 36068;
    pub fn get_COLOR_ATTACHMENT4() GLenum {
        return 36068;
    }

    /// WebIDL constant: const GLenum COLOR_ATTACHMENT5 = 36069;
    pub fn get_COLOR_ATTACHMENT5() GLenum {
        return 36069;
    }

    /// WebIDL constant: const GLenum COLOR_ATTACHMENT6 = 36070;
    pub fn get_COLOR_ATTACHMENT6() GLenum {
        return 36070;
    }

    /// WebIDL constant: const GLenum COLOR_ATTACHMENT7 = 36071;
    pub fn get_COLOR_ATTACHMENT7() GLenum {
        return 36071;
    }

    /// WebIDL constant: const GLenum COLOR_ATTACHMENT8 = 36072;
    pub fn get_COLOR_ATTACHMENT8() GLenum {
        return 36072;
    }

    /// WebIDL constant: const GLenum COLOR_ATTACHMENT9 = 36073;
    pub fn get_COLOR_ATTACHMENT9() GLenum {
        return 36073;
    }

    /// WebIDL constant: const GLenum COLOR_ATTACHMENT10 = 36074;
    pub fn get_COLOR_ATTACHMENT10() GLenum {
        return 36074;
    }

    /// WebIDL constant: const GLenum COLOR_ATTACHMENT11 = 36075;
    pub fn get_COLOR_ATTACHMENT11() GLenum {
        return 36075;
    }

    /// WebIDL constant: const GLenum COLOR_ATTACHMENT12 = 36076;
    pub fn get_COLOR_ATTACHMENT12() GLenum {
        return 36076;
    }

    /// WebIDL constant: const GLenum COLOR_ATTACHMENT13 = 36077;
    pub fn get_COLOR_ATTACHMENT13() GLenum {
        return 36077;
    }

    /// WebIDL constant: const GLenum COLOR_ATTACHMENT14 = 36078;
    pub fn get_COLOR_ATTACHMENT14() GLenum {
        return 36078;
    }

    /// WebIDL constant: const GLenum COLOR_ATTACHMENT15 = 36079;
    pub fn get_COLOR_ATTACHMENT15() GLenum {
        return 36079;
    }

    /// WebIDL constant: const GLenum FRAMEBUFFER_INCOMPLETE_MULTISAMPLE = 36182;
    pub fn get_FRAMEBUFFER_INCOMPLETE_MULTISAMPLE() GLenum {
        return 36182;
    }

    /// WebIDL constant: const GLenum MAX_SAMPLES = 36183;
    pub fn get_MAX_SAMPLES() GLenum {
        return 36183;
    }

    /// WebIDL constant: const GLenum HALF_FLOAT = 5131;
    pub fn get_HALF_FLOAT() GLenum {
        return 5131;
    }

    /// WebIDL constant: const GLenum RG = 33319;
    pub fn get_RG() GLenum {
        return 33319;
    }

    /// WebIDL constant: const GLenum RG_INTEGER = 33320;
    pub fn get_RG_INTEGER() GLenum {
        return 33320;
    }

    /// WebIDL constant: const GLenum R8 = 33321;
    pub fn get_R8() GLenum {
        return 33321;
    }

    /// WebIDL constant: const GLenum RG8 = 33323;
    pub fn get_RG8() GLenum {
        return 33323;
    }

    /// WebIDL constant: const GLenum R16F = 33325;
    pub fn get_R16F() GLenum {
        return 33325;
    }

    /// WebIDL constant: const GLenum R32F = 33326;
    pub fn get_R32F() GLenum {
        return 33326;
    }

    /// WebIDL constant: const GLenum RG16F = 33327;
    pub fn get_RG16F() GLenum {
        return 33327;
    }

    /// WebIDL constant: const GLenum RG32F = 33328;
    pub fn get_RG32F() GLenum {
        return 33328;
    }

    /// WebIDL constant: const GLenum R8I = 33329;
    pub fn get_R8I() GLenum {
        return 33329;
    }

    /// WebIDL constant: const GLenum R8UI = 33330;
    pub fn get_R8UI() GLenum {
        return 33330;
    }

    /// WebIDL constant: const GLenum R16I = 33331;
    pub fn get_R16I() GLenum {
        return 33331;
    }

    /// WebIDL constant: const GLenum R16UI = 33332;
    pub fn get_R16UI() GLenum {
        return 33332;
    }

    /// WebIDL constant: const GLenum R32I = 33333;
    pub fn get_R32I() GLenum {
        return 33333;
    }

    /// WebIDL constant: const GLenum R32UI = 33334;
    pub fn get_R32UI() GLenum {
        return 33334;
    }

    /// WebIDL constant: const GLenum RG8I = 33335;
    pub fn get_RG8I() GLenum {
        return 33335;
    }

    /// WebIDL constant: const GLenum RG8UI = 33336;
    pub fn get_RG8UI() GLenum {
        return 33336;
    }

    /// WebIDL constant: const GLenum RG16I = 33337;
    pub fn get_RG16I() GLenum {
        return 33337;
    }

    /// WebIDL constant: const GLenum RG16UI = 33338;
    pub fn get_RG16UI() GLenum {
        return 33338;
    }

    /// WebIDL constant: const GLenum RG32I = 33339;
    pub fn get_RG32I() GLenum {
        return 33339;
    }

    /// WebIDL constant: const GLenum RG32UI = 33340;
    pub fn get_RG32UI() GLenum {
        return 33340;
    }

    /// WebIDL constant: const GLenum VERTEX_ARRAY_BINDING = 34229;
    pub fn get_VERTEX_ARRAY_BINDING() GLenum {
        return 34229;
    }

    /// WebIDL constant: const GLenum R8_SNORM = 36756;
    pub fn get_R8_SNORM() GLenum {
        return 36756;
    }

    /// WebIDL constant: const GLenum RG8_SNORM = 36757;
    pub fn get_RG8_SNORM() GLenum {
        return 36757;
    }

    /// WebIDL constant: const GLenum RGB8_SNORM = 36758;
    pub fn get_RGB8_SNORM() GLenum {
        return 36758;
    }

    /// WebIDL constant: const GLenum RGBA8_SNORM = 36759;
    pub fn get_RGBA8_SNORM() GLenum {
        return 36759;
    }

    /// WebIDL constant: const GLenum SIGNED_NORMALIZED = 36764;
    pub fn get_SIGNED_NORMALIZED() GLenum {
        return 36764;
    }

    /// WebIDL constant: const GLenum COPY_READ_BUFFER = 36662;
    pub fn get_COPY_READ_BUFFER() GLenum {
        return 36662;
    }

    /// WebIDL constant: const GLenum COPY_WRITE_BUFFER = 36663;
    pub fn get_COPY_WRITE_BUFFER() GLenum {
        return 36663;
    }

    /// WebIDL constant: const GLenum COPY_READ_BUFFER_BINDING = 36662;
    pub fn get_COPY_READ_BUFFER_BINDING() GLenum {
        return 36662;
    }

    /// WebIDL constant: const GLenum COPY_WRITE_BUFFER_BINDING = 36663;
    pub fn get_COPY_WRITE_BUFFER_BINDING() GLenum {
        return 36663;
    }

    /// WebIDL constant: const GLenum UNIFORM_BUFFER = 35345;
    pub fn get_UNIFORM_BUFFER() GLenum {
        return 35345;
    }

    /// WebIDL constant: const GLenum UNIFORM_BUFFER_BINDING = 35368;
    pub fn get_UNIFORM_BUFFER_BINDING() GLenum {
        return 35368;
    }

    /// WebIDL constant: const GLenum UNIFORM_BUFFER_START = 35369;
    pub fn get_UNIFORM_BUFFER_START() GLenum {
        return 35369;
    }

    /// WebIDL constant: const GLenum UNIFORM_BUFFER_SIZE = 35370;
    pub fn get_UNIFORM_BUFFER_SIZE() GLenum {
        return 35370;
    }

    /// WebIDL constant: const GLenum MAX_VERTEX_UNIFORM_BLOCKS = 35371;
    pub fn get_MAX_VERTEX_UNIFORM_BLOCKS() GLenum {
        return 35371;
    }

    /// WebIDL constant: const GLenum MAX_FRAGMENT_UNIFORM_BLOCKS = 35373;
    pub fn get_MAX_FRAGMENT_UNIFORM_BLOCKS() GLenum {
        return 35373;
    }

    /// WebIDL constant: const GLenum MAX_COMBINED_UNIFORM_BLOCKS = 35374;
    pub fn get_MAX_COMBINED_UNIFORM_BLOCKS() GLenum {
        return 35374;
    }

    /// WebIDL constant: const GLenum MAX_UNIFORM_BUFFER_BINDINGS = 35375;
    pub fn get_MAX_UNIFORM_BUFFER_BINDINGS() GLenum {
        return 35375;
    }

    /// WebIDL constant: const GLenum MAX_UNIFORM_BLOCK_SIZE = 35376;
    pub fn get_MAX_UNIFORM_BLOCK_SIZE() GLenum {
        return 35376;
    }

    /// WebIDL constant: const GLenum MAX_COMBINED_VERTEX_UNIFORM_COMPONENTS = 35377;
    pub fn get_MAX_COMBINED_VERTEX_UNIFORM_COMPONENTS() GLenum {
        return 35377;
    }

    /// WebIDL constant: const GLenum MAX_COMBINED_FRAGMENT_UNIFORM_COMPONENTS = 35379;
    pub fn get_MAX_COMBINED_FRAGMENT_UNIFORM_COMPONENTS() GLenum {
        return 35379;
    }

    /// WebIDL constant: const GLenum UNIFORM_BUFFER_OFFSET_ALIGNMENT = 35380;
    pub fn get_UNIFORM_BUFFER_OFFSET_ALIGNMENT() GLenum {
        return 35380;
    }

    /// WebIDL constant: const GLenum ACTIVE_UNIFORM_BLOCKS = 35382;
    pub fn get_ACTIVE_UNIFORM_BLOCKS() GLenum {
        return 35382;
    }

    /// WebIDL constant: const GLenum UNIFORM_TYPE = 35383;
    pub fn get_UNIFORM_TYPE() GLenum {
        return 35383;
    }

    /// WebIDL constant: const GLenum UNIFORM_SIZE = 35384;
    pub fn get_UNIFORM_SIZE() GLenum {
        return 35384;
    }

    /// WebIDL constant: const GLenum UNIFORM_BLOCK_INDEX = 35386;
    pub fn get_UNIFORM_BLOCK_INDEX() GLenum {
        return 35386;
    }

    /// WebIDL constant: const GLenum UNIFORM_OFFSET = 35387;
    pub fn get_UNIFORM_OFFSET() GLenum {
        return 35387;
    }

    /// WebIDL constant: const GLenum UNIFORM_ARRAY_STRIDE = 35388;
    pub fn get_UNIFORM_ARRAY_STRIDE() GLenum {
        return 35388;
    }

    /// WebIDL constant: const GLenum UNIFORM_MATRIX_STRIDE = 35389;
    pub fn get_UNIFORM_MATRIX_STRIDE() GLenum {
        return 35389;
    }

    /// WebIDL constant: const GLenum UNIFORM_IS_ROW_MAJOR = 35390;
    pub fn get_UNIFORM_IS_ROW_MAJOR() GLenum {
        return 35390;
    }

    /// WebIDL constant: const GLenum UNIFORM_BLOCK_BINDING = 35391;
    pub fn get_UNIFORM_BLOCK_BINDING() GLenum {
        return 35391;
    }

    /// WebIDL constant: const GLenum UNIFORM_BLOCK_DATA_SIZE = 35392;
    pub fn get_UNIFORM_BLOCK_DATA_SIZE() GLenum {
        return 35392;
    }

    /// WebIDL constant: const GLenum UNIFORM_BLOCK_ACTIVE_UNIFORMS = 35394;
    pub fn get_UNIFORM_BLOCK_ACTIVE_UNIFORMS() GLenum {
        return 35394;
    }

    /// WebIDL constant: const GLenum UNIFORM_BLOCK_ACTIVE_UNIFORM_INDICES = 35395;
    pub fn get_UNIFORM_BLOCK_ACTIVE_UNIFORM_INDICES() GLenum {
        return 35395;
    }

    /// WebIDL constant: const GLenum UNIFORM_BLOCK_REFERENCED_BY_VERTEX_SHADER = 35396;
    pub fn get_UNIFORM_BLOCK_REFERENCED_BY_VERTEX_SHADER() GLenum {
        return 35396;
    }

    /// WebIDL constant: const GLenum UNIFORM_BLOCK_REFERENCED_BY_FRAGMENT_SHADER = 35398;
    pub fn get_UNIFORM_BLOCK_REFERENCED_BY_FRAGMENT_SHADER() GLenum {
        return 35398;
    }

    /// WebIDL constant: const GLenum INVALID_INDEX = 4294967295;
    pub fn get_INVALID_INDEX() GLenum {
        return 4294967295;
    }

    /// WebIDL constant: const GLenum MAX_VERTEX_OUTPUT_COMPONENTS = 37154;
    pub fn get_MAX_VERTEX_OUTPUT_COMPONENTS() GLenum {
        return 37154;
    }

    /// WebIDL constant: const GLenum MAX_FRAGMENT_INPUT_COMPONENTS = 37157;
    pub fn get_MAX_FRAGMENT_INPUT_COMPONENTS() GLenum {
        return 37157;
    }

    /// WebIDL constant: const GLenum MAX_SERVER_WAIT_TIMEOUT = 37137;
    pub fn get_MAX_SERVER_WAIT_TIMEOUT() GLenum {
        return 37137;
    }

    /// WebIDL constant: const GLenum OBJECT_TYPE = 37138;
    pub fn get_OBJECT_TYPE() GLenum {
        return 37138;
    }

    /// WebIDL constant: const GLenum SYNC_CONDITION = 37139;
    pub fn get_SYNC_CONDITION() GLenum {
        return 37139;
    }

    /// WebIDL constant: const GLenum SYNC_STATUS = 37140;
    pub fn get_SYNC_STATUS() GLenum {
        return 37140;
    }

    /// WebIDL constant: const GLenum SYNC_FLAGS = 37141;
    pub fn get_SYNC_FLAGS() GLenum {
        return 37141;
    }

    /// WebIDL constant: const GLenum SYNC_FENCE = 37142;
    pub fn get_SYNC_FENCE() GLenum {
        return 37142;
    }

    /// WebIDL constant: const GLenum SYNC_GPU_COMMANDS_COMPLETE = 37143;
    pub fn get_SYNC_GPU_COMMANDS_COMPLETE() GLenum {
        return 37143;
    }

    /// WebIDL constant: const GLenum UNSIGNALED = 37144;
    pub fn get_UNSIGNALED() GLenum {
        return 37144;
    }

    /// WebIDL constant: const GLenum SIGNALED = 37145;
    pub fn get_SIGNALED() GLenum {
        return 37145;
    }

    /// WebIDL constant: const GLenum ALREADY_SIGNALED = 37146;
    pub fn get_ALREADY_SIGNALED() GLenum {
        return 37146;
    }

    /// WebIDL constant: const GLenum TIMEOUT_EXPIRED = 37147;
    pub fn get_TIMEOUT_EXPIRED() GLenum {
        return 37147;
    }

    /// WebIDL constant: const GLenum CONDITION_SATISFIED = 37148;
    pub fn get_CONDITION_SATISFIED() GLenum {
        return 37148;
    }

    /// WebIDL constant: const GLenum WAIT_FAILED = 37149;
    pub fn get_WAIT_FAILED() GLenum {
        return 37149;
    }

    /// WebIDL constant: const GLenum SYNC_FLUSH_COMMANDS_BIT = 1;
    pub fn get_SYNC_FLUSH_COMMANDS_BIT() GLenum {
        return 1;
    }

    /// WebIDL constant: const GLenum VERTEX_ATTRIB_ARRAY_DIVISOR = 35070;
    pub fn get_VERTEX_ATTRIB_ARRAY_DIVISOR() GLenum {
        return 35070;
    }

    /// WebIDL constant: const GLenum ANY_SAMPLES_PASSED = 35887;
    pub fn get_ANY_SAMPLES_PASSED() GLenum {
        return 35887;
    }

    /// WebIDL constant: const GLenum ANY_SAMPLES_PASSED_CONSERVATIVE = 36202;
    pub fn get_ANY_SAMPLES_PASSED_CONSERVATIVE() GLenum {
        return 36202;
    }

    /// WebIDL constant: const GLenum SAMPLER_BINDING = 35097;
    pub fn get_SAMPLER_BINDING() GLenum {
        return 35097;
    }

    /// WebIDL constant: const GLenum RGB10_A2UI = 36975;
    pub fn get_RGB10_A2UI() GLenum {
        return 36975;
    }

    /// WebIDL constant: const GLenum INT_2_10_10_10_REV = 36255;
    pub fn get_INT_2_10_10_10_REV() GLenum {
        return 36255;
    }

    /// WebIDL constant: const GLenum TRANSFORM_FEEDBACK = 36386;
    pub fn get_TRANSFORM_FEEDBACK() GLenum {
        return 36386;
    }

    /// WebIDL constant: const GLenum TRANSFORM_FEEDBACK_PAUSED = 36387;
    pub fn get_TRANSFORM_FEEDBACK_PAUSED() GLenum {
        return 36387;
    }

    /// WebIDL constant: const GLenum TRANSFORM_FEEDBACK_ACTIVE = 36388;
    pub fn get_TRANSFORM_FEEDBACK_ACTIVE() GLenum {
        return 36388;
    }

    /// WebIDL constant: const GLenum TRANSFORM_FEEDBACK_BINDING = 36389;
    pub fn get_TRANSFORM_FEEDBACK_BINDING() GLenum {
        return 36389;
    }

    /// WebIDL constant: const GLenum TEXTURE_IMMUTABLE_FORMAT = 37167;
    pub fn get_TEXTURE_IMMUTABLE_FORMAT() GLenum {
        return 37167;
    }

    /// WebIDL constant: const GLenum MAX_ELEMENT_INDEX = 36203;
    pub fn get_MAX_ELEMENT_INDEX() GLenum {
        return 36203;
    }

    /// WebIDL constant: const GLenum TEXTURE_IMMUTABLE_LEVELS = 33503;
    pub fn get_TEXTURE_IMMUTABLE_LEVELS() GLenum {
        return 33503;
    }

    /// WebIDL constant: const GLint64 TIMEOUT_IGNORED = -1;
    pub fn get_TIMEOUT_IGNORED() GLint64 {
        return -1;
    }

    /// WebIDL constant: const GLenum MAX_CLIENT_WAIT_TIMEOUT_WEBGL = 37447;
    pub fn get_MAX_CLIENT_WAIT_TIMEOUT_WEBGL() GLenum {
        return 37447;
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "WebGL2RenderingContextBase")) {
            if (comptime @hasDecl(impls.WebGL2RenderingContextBase, "installHooks")) impls.WebGL2RenderingContextBase.installHooks();
        }
    }

    pub fn call_vertexAttribIPointer(instance: *runtime.Instance, index: GLuint, size: GLint, @"type": GLenum, stride: GLsizei, offset: GLintptr) anyerror!void {
        if (comptime !implemented.call_vertexAttribIPointer) @compileError("WebGL2RenderingContextBaseImpl declares no call_vertexAttribIPointer: WebGL2RenderingContextBase.vertexAttribIPointer is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_vertexAttribIPointer(instance, index, size, @"type", stride, offset);
    }

    pub fn call_bindBufferBase(instance: *runtime.Instance, target: GLenum, index: GLuint, buffer: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.call_bindBufferBase) @compileError("WebGL2RenderingContextBaseImpl declares no call_bindBufferBase: WebGL2RenderingContextBase.bindBufferBase is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_bindBufferBase(instance, target, index, buffer);
    }

    pub fn call_uniform2uiv(instance: *runtime.Instance, location: ?*runtime.Instance, data: Uint32List, srcOffset: webidl.Opt(u64), srcLength: webidl.Opt(GLuint)) anyerror!void {
        if (comptime !implemented.call_uniform2uiv) @compileError("WebGL2RenderingContextBaseImpl declares no call_uniform2uiv: WebGL2RenderingContextBase.uniform2uiv is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_uniform2uiv(instance, location, data, srcOffset, srcLength);
    }

    pub fn call_uniformMatrix4x3fv(instance: *runtime.Instance, location: ?*runtime.Instance, transpose: GLboolean, data: Float32List, srcOffset: webidl.Opt(u64), srcLength: webidl.Opt(GLuint)) anyerror!void {
        if (comptime !implemented.call_uniformMatrix4x3fv) @compileError("WebGL2RenderingContextBaseImpl declares no call_uniformMatrix4x3fv: WebGL2RenderingContextBase.uniformMatrix4x3fv is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_uniformMatrix4x3fv(instance, location, transpose, data, srcOffset, srcLength);
    }

    pub fn call_invalidateFramebuffer(instance: *runtime.Instance, target: GLenum, attachments: []const GLenum) anyerror!void {
        if (comptime !implemented.call_invalidateFramebuffer) @compileError("WebGL2RenderingContextBaseImpl declares no call_invalidateFramebuffer: WebGL2RenderingContextBase.invalidateFramebuffer is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_invalidateFramebuffer(instance, target, attachments);
    }

    pub fn call_transformFeedbackVaryings(instance: *runtime.Instance, program: *runtime.Instance, varyings: []const runtime.DOMString, bufferMode: GLenum) anyerror!void {
        if (comptime !implemented.call_transformFeedbackVaryings) @compileError("WebGL2RenderingContextBaseImpl declares no call_transformFeedbackVaryings: WebGL2RenderingContextBase.transformFeedbackVaryings is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_transformFeedbackVaryings(instance, program, varyings, bufferMode);
    }

    pub fn call_getSyncParameter(instance: *runtime.Instance, sync: *runtime.Instance, pname: GLenum) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getSyncParameter) @compileError("WebGL2RenderingContextBaseImpl declares no call_getSyncParameter: WebGL2RenderingContextBase.getSyncParameter is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_getSyncParameter(instance, sync, pname);
    }

    pub fn call_clearBufferfi(instance: *runtime.Instance, buffer: GLenum, drawbuffer: GLint, depth: GLfloat, stencil: GLint) anyerror!void {
        if (comptime !implemented.call_clearBufferfi) @compileError("WebGL2RenderingContextBaseImpl declares no call_clearBufferfi: WebGL2RenderingContextBase.clearBufferfi is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_clearBufferfi(instance, buffer, drawbuffer, depth, stencil);
    }

    pub fn call_deleteQuery(instance: *runtime.Instance, query: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.call_deleteQuery) @compileError("WebGL2RenderingContextBaseImpl declares no call_deleteQuery: WebGL2RenderingContextBase.deleteQuery is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_deleteQuery(instance, query);
    }

    /// Extended attributes: [WebGLHandlesContextLoss]
    pub fn call_getFragDataLocation(instance: *runtime.Instance, program: *runtime.Instance, name: runtime.DOMString) anyerror!GLint {
        if (comptime !implemented.call_getFragDataLocation) @compileError("WebGL2RenderingContextBaseImpl declares no call_getFragDataLocation: WebGL2RenderingContextBase.getFragDataLocation is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_getFragDataLocation(instance, program, name);
    }

    /// Extended attributes: [WebGLHandlesContextLoss]
    pub fn call_isQuery(instance: *runtime.Instance, query: ?*runtime.Instance) anyerror!GLboolean {
        if (comptime !implemented.call_isQuery) @compileError("WebGL2RenderingContextBaseImpl declares no call_isQuery: WebGL2RenderingContextBase.isQuery is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_isQuery(instance, query);
    }

    pub fn call_getQuery(instance: *runtime.Instance, target: GLenum, pname: GLenum) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_getQuery) @compileError("WebGL2RenderingContextBaseImpl declares no call_getQuery: WebGL2RenderingContextBase.getQuery is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_getQuery(instance, target, pname);
    }

    pub fn call_bindSampler(instance: *runtime.Instance, unit: GLuint, sampler: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.call_bindSampler) @compileError("WebGL2RenderingContextBaseImpl declares no call_bindSampler: WebGL2RenderingContextBase.bindSampler is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_bindSampler(instance, unit, sampler);
    }

    pub fn call_bindBufferRange(instance: *runtime.Instance, target: GLenum, index: GLuint, buffer: ?*runtime.Instance, offset: GLintptr, size: GLsizeiptr) anyerror!void {
        if (comptime !implemented.call_bindBufferRange) @compileError("WebGL2RenderingContextBaseImpl declares no call_bindBufferRange: WebGL2RenderingContextBase.bindBufferRange is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_bindBufferRange(instance, target, index, buffer, offset, size);
    }

    pub fn call_bindTransformFeedback(instance: *runtime.Instance, target: GLenum, tf: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.call_bindTransformFeedback) @compileError("WebGL2RenderingContextBaseImpl declares no call_bindTransformFeedback: WebGL2RenderingContextBase.bindTransformFeedback is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_bindTransformFeedback(instance, target, tf);
    }

    pub fn call_uniformBlockBinding(instance: *runtime.Instance, program: *runtime.Instance, uniformBlockIndex: GLuint, uniformBlockBinding: GLuint) anyerror!void {
        if (comptime !implemented.call_uniformBlockBinding) @compileError("WebGL2RenderingContextBaseImpl declares no call_uniformBlockBinding: WebGL2RenderingContextBase.uniformBlockBinding is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_uniformBlockBinding(instance, program, uniformBlockIndex, uniformBlockBinding);
    }

    pub fn call_beginQuery(instance: *runtime.Instance, target: GLenum, query: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_beginQuery) @compileError("WebGL2RenderingContextBaseImpl declares no call_beginQuery: WebGL2RenderingContextBase.beginQuery is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_beginQuery(instance, target, query);
    }

    pub fn call_copyBufferSubData(instance: *runtime.Instance, readTarget: GLenum, writeTarget: GLenum, readOffset: GLintptr, writeOffset: GLintptr, size: GLsizeiptr) anyerror!void {
        if (comptime !implemented.call_copyBufferSubData) @compileError("WebGL2RenderingContextBaseImpl declares no call_copyBufferSubData: WebGL2RenderingContextBase.copyBufferSubData is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_copyBufferSubData(instance, readTarget, writeTarget, readOffset, writeOffset, size);
    }

    pub fn call_resumeTransformFeedback(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_resumeTransformFeedback) @compileError("WebGL2RenderingContextBaseImpl declares no call_resumeTransformFeedback: WebGL2RenderingContextBase.resumeTransformFeedback is not implemented");
        return try WebGL2RenderingContextBaseImpl.call_resumeTransformFeedback(instance);
    }

    pub fn call_drawArraysInstanced(instance: *runtime.Instance, mode: GLenum, first: GLint, count: GLsizei, instanceCount: GLsizei) anyerror!void {
        if (comptime !implemented.call_drawArraysInstanced) @compileError("WebGL2RenderingContextBaseImpl declares no call_drawArraysInstanced: WebGL2RenderingContextBase.drawArraysInstanced is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_drawArraysInstanced(instance, mode, first, count, instanceCount);
    }

    pub fn call_renderbufferStorageMultisample(instance: *runtime.Instance, target: GLenum, samples: GLsizei, internalformat: GLenum, width: GLsizei, height: GLsizei) anyerror!void {
        if (comptime !implemented.call_renderbufferStorageMultisample) @compileError("WebGL2RenderingContextBaseImpl declares no call_renderbufferStorageMultisample: WebGL2RenderingContextBase.renderbufferStorageMultisample is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_renderbufferStorageMultisample(instance, target, samples, internalformat, width, height);
    }

    pub fn call_getUniformBlockIndex(instance: *runtime.Instance, program: *runtime.Instance, uniformBlockName: runtime.DOMString) anyerror!GLuint {
        if (comptime !implemented.call_getUniformBlockIndex) @compileError("WebGL2RenderingContextBaseImpl declares no call_getUniformBlockIndex: WebGL2RenderingContextBase.getUniformBlockIndex is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_getUniformBlockIndex(instance, program, uniformBlockName);
    }

    pub fn call_createVertexArray(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createVertexArray) @compileError("WebGL2RenderingContextBaseImpl declares no call_createVertexArray: WebGL2RenderingContextBase.createVertexArray is not implemented");
        return try WebGL2RenderingContextBaseImpl.call_createVertexArray(instance);
    }

    pub fn call_createTransformFeedback(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createTransformFeedback) @compileError("WebGL2RenderingContextBaseImpl declares no call_createTransformFeedback: WebGL2RenderingContextBase.createTransformFeedback is not implemented");
        return try WebGL2RenderingContextBaseImpl.call_createTransformFeedback(instance);
    }

    pub fn call_framebufferTextureLayer(instance: *runtime.Instance, target: GLenum, attachment: GLenum, texture: ?*runtime.Instance, level: GLint, layer: GLint) anyerror!void {
        if (comptime !implemented.call_framebufferTextureLayer) @compileError("WebGL2RenderingContextBaseImpl declares no call_framebufferTextureLayer: WebGL2RenderingContextBase.framebufferTextureLayer is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_framebufferTextureLayer(instance, target, attachment, texture, level, layer);
    }

    /// Extended attributes: [WebGLHandlesContextLoss]
    pub fn call_isSync(instance: *runtime.Instance, sync: ?*runtime.Instance) anyerror!GLboolean {
        if (comptime !implemented.call_isSync) @compileError("WebGL2RenderingContextBaseImpl declares no call_isSync: WebGL2RenderingContextBase.isSync is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_isSync(instance, sync);
    }

    pub fn call_clientWaitSync(instance: *runtime.Instance, sync: *runtime.Instance, flags: GLbitfield, timeout: GLuint64) anyerror!GLenum {
        if (comptime !implemented.call_clientWaitSync) @compileError("WebGL2RenderingContextBaseImpl declares no call_clientWaitSync: WebGL2RenderingContextBase.clientWaitSync is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_clientWaitSync(instance, sync, flags, timeout);
    }

    pub fn call_compressedTexSubImage3D(instance: *runtime.Instance, target: GLenum, level: GLint, xoffset: GLint, yoffset: GLint, zoffset: GLint, width: GLsizei, height: GLsizei, depth: GLsizei, format: GLenum, imageSize: GLsizei, offset: GLintptr) anyerror!void {
        if (comptime !implemented.call_compressedTexSubImage3D) @compileError("WebGL2RenderingContextBaseImpl declares no call_compressedTexSubImage3D: WebGL2RenderingContextBase.compressedTexSubImage3D is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_compressedTexSubImage3D(instance, target, level, xoffset, yoffset, zoffset, width, height, depth, format, imageSize, offset);
    }

    pub fn call_getBufferSubData(instance: *runtime.Instance, target: GLenum, srcByteOffset: GLintptr, dstBuffer: ArrayBufferView, dstOffset: webidl.Opt(u64), length: webidl.Opt(GLuint)) anyerror!void {
        if (comptime !implemented.call_getBufferSubData) @compileError("WebGL2RenderingContextBaseImpl declares no call_getBufferSubData: WebGL2RenderingContextBase.getBufferSubData is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_getBufferSubData(instance, target, srcByteOffset, dstBuffer, dstOffset, length);
    }

    pub fn call_getInternalformatParameter(instance: *runtime.Instance, target: GLenum, internalformat: GLenum, pname: GLenum) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getInternalformatParameter) @compileError("WebGL2RenderingContextBaseImpl declares no call_getInternalformatParameter: WebGL2RenderingContextBase.getInternalformatParameter is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_getInternalformatParameter(instance, target, internalformat, pname);
    }

    pub fn call_uniform4ui(instance: *runtime.Instance, location: ?*runtime.Instance, v0: GLuint, v1: GLuint, v2: GLuint, v3: GLuint) anyerror!void {
        if (comptime !implemented.call_uniform4ui) @compileError("WebGL2RenderingContextBaseImpl declares no call_uniform4ui: WebGL2RenderingContextBase.uniform4ui is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_uniform4ui(instance, location, v0, v1, v2, v3);
    }

    pub fn call_vertexAttribDivisor(instance: *runtime.Instance, index: GLuint, divisor: GLuint) anyerror!void {
        if (comptime !implemented.call_vertexAttribDivisor) @compileError("WebGL2RenderingContextBaseImpl declares no call_vertexAttribDivisor: WebGL2RenderingContextBase.vertexAttribDivisor is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_vertexAttribDivisor(instance, index, divisor);
    }

    /// Extended attributes: [WebGLHandlesContextLoss]
    pub fn call_isVertexArray(instance: *runtime.Instance, vertexArray: ?*runtime.Instance) anyerror!GLboolean {
        if (comptime !implemented.call_isVertexArray) @compileError("WebGL2RenderingContextBaseImpl declares no call_isVertexArray: WebGL2RenderingContextBase.isVertexArray is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_isVertexArray(instance, vertexArray);
    }

    pub fn call_texStorage3D(instance: *runtime.Instance, target: GLenum, levels: GLsizei, internalformat: GLenum, width: GLsizei, height: GLsizei, depth: GLsizei) anyerror!void {
        if (comptime !implemented.call_texStorage3D) @compileError("WebGL2RenderingContextBaseImpl declares no call_texStorage3D: WebGL2RenderingContextBase.texStorage3D is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_texStorage3D(instance, target, levels, internalformat, width, height, depth);
    }

    pub fn call_fenceSync(instance: *runtime.Instance, condition: GLenum, flags: GLbitfield) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_fenceSync) @compileError("WebGL2RenderingContextBaseImpl declares no call_fenceSync: WebGL2RenderingContextBase.fenceSync is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_fenceSync(instance, condition, flags);
    }

    pub fn call_getActiveUniforms(instance: *runtime.Instance, program: *runtime.Instance, uniformIndices: []const GLuint, pname: GLenum) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getActiveUniforms) @compileError("WebGL2RenderingContextBaseImpl declares no call_getActiveUniforms: WebGL2RenderingContextBase.getActiveUniforms is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_getActiveUniforms(instance, program, uniformIndices, pname);
    }

    pub fn call_deleteVertexArray(instance: *runtime.Instance, vertexArray: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.call_deleteVertexArray) @compileError("WebGL2RenderingContextBaseImpl declares no call_deleteVertexArray: WebGL2RenderingContextBase.deleteVertexArray is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_deleteVertexArray(instance, vertexArray);
    }

    /// Extended attributes: [WebGLHandlesContextLoss]
    pub fn call_isSampler(instance: *runtime.Instance, sampler: ?*runtime.Instance) anyerror!GLboolean {
        if (comptime !implemented.call_isSampler) @compileError("WebGL2RenderingContextBaseImpl declares no call_isSampler: WebGL2RenderingContextBase.isSampler is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_isSampler(instance, sampler);
    }

    pub fn call_getActiveUniformBlockParameter(instance: *runtime.Instance, program: *runtime.Instance, uniformBlockIndex: GLuint, pname: GLenum) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getActiveUniformBlockParameter) @compileError("WebGL2RenderingContextBaseImpl declares no call_getActiveUniformBlockParameter: WebGL2RenderingContextBase.getActiveUniformBlockParameter is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_getActiveUniformBlockParameter(instance, program, uniformBlockIndex, pname);
    }

    pub fn call_uniform1uiv(instance: *runtime.Instance, location: ?*runtime.Instance, data: Uint32List, srcOffset: webidl.Opt(u64), srcLength: webidl.Opt(GLuint)) anyerror!void {
        if (comptime !implemented.call_uniform1uiv) @compileError("WebGL2RenderingContextBaseImpl declares no call_uniform1uiv: WebGL2RenderingContextBase.uniform1uiv is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_uniform1uiv(instance, location, data, srcOffset, srcLength);
    }

    pub fn call_clearBufferiv(instance: *runtime.Instance, buffer: GLenum, drawbuffer: GLint, values: Int32List, srcOffset: webidl.Opt(u64)) anyerror!void {
        if (comptime !implemented.call_clearBufferiv) @compileError("WebGL2RenderingContextBaseImpl declares no call_clearBufferiv: WebGL2RenderingContextBase.clearBufferiv is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_clearBufferiv(instance, buffer, drawbuffer, values, srcOffset);
    }

    pub fn call_getQueryParameter(instance: *runtime.Instance, query: *runtime.Instance, pname: GLenum) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getQueryParameter) @compileError("WebGL2RenderingContextBaseImpl declares no call_getQueryParameter: WebGL2RenderingContextBase.getQueryParameter is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_getQueryParameter(instance, query, pname);
    }

    pub fn call_vertexAttribI4iv(instance: *runtime.Instance, index: GLuint, values: Int32List) anyerror!void {
        if (comptime !implemented.call_vertexAttribI4iv) @compileError("WebGL2RenderingContextBaseImpl declares no call_vertexAttribI4iv: WebGL2RenderingContextBase.vertexAttribI4iv is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_vertexAttribI4iv(instance, index, values);
    }

    pub fn call_texImage3D(instance: *runtime.Instance, target: GLenum, level: GLint, internalformat: GLint, width: GLsizei, height: GLsizei, depth: GLsizei, border: GLint, format: GLenum, @"type": GLenum, pboOffset: GLintptr) anyerror!void {
        if (comptime !implemented.call_texImage3D) @compileError("WebGL2RenderingContextBaseImpl declares no call_texImage3D: WebGL2RenderingContextBase.texImage3D is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_texImage3D(instance, target, level, internalformat, width, height, depth, border, format, @"type", pboOffset);
    }

    pub fn call_drawElementsInstanced(instance: *runtime.Instance, mode: GLenum, count: GLsizei, @"type": GLenum, offset: GLintptr, instanceCount: GLsizei) anyerror!void {
        if (comptime !implemented.call_drawElementsInstanced) @compileError("WebGL2RenderingContextBaseImpl declares no call_drawElementsInstanced: WebGL2RenderingContextBase.drawElementsInstanced is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_drawElementsInstanced(instance, mode, count, @"type", offset, instanceCount);
    }

    pub fn call_deleteSync(instance: *runtime.Instance, sync: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.call_deleteSync) @compileError("WebGL2RenderingContextBaseImpl declares no call_deleteSync: WebGL2RenderingContextBase.deleteSync is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_deleteSync(instance, sync);
    }

    pub fn call_vertexAttribI4uiv(instance: *runtime.Instance, index: GLuint, values: Uint32List) anyerror!void {
        if (comptime !implemented.call_vertexAttribI4uiv) @compileError("WebGL2RenderingContextBaseImpl declares no call_vertexAttribI4uiv: WebGL2RenderingContextBase.vertexAttribI4uiv is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_vertexAttribI4uiv(instance, index, values);
    }

    pub fn call_endTransformFeedback(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_endTransformFeedback) @compileError("WebGL2RenderingContextBaseImpl declares no call_endTransformFeedback: WebGL2RenderingContextBase.endTransformFeedback is not implemented");
        return try WebGL2RenderingContextBaseImpl.call_endTransformFeedback(instance);
    }

    pub fn call_uniformMatrix3x4fv(instance: *runtime.Instance, location: ?*runtime.Instance, transpose: GLboolean, data: Float32List, srcOffset: webidl.Opt(u64), srcLength: webidl.Opt(GLuint)) anyerror!void {
        if (comptime !implemented.call_uniformMatrix3x4fv) @compileError("WebGL2RenderingContextBaseImpl declares no call_uniformMatrix3x4fv: WebGL2RenderingContextBase.uniformMatrix3x4fv is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_uniformMatrix3x4fv(instance, location, transpose, data, srcOffset, srcLength);
    }

    pub fn call_endQuery(instance: *runtime.Instance, target: GLenum) anyerror!void {
        if (comptime !implemented.call_endQuery) @compileError("WebGL2RenderingContextBaseImpl declares no call_endQuery: WebGL2RenderingContextBase.endQuery is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_endQuery(instance, target);
    }

    pub fn call_invalidateSubFramebuffer(instance: *runtime.Instance, target: GLenum, attachments: []const GLenum, x: GLint, y: GLint, width: GLsizei, height: GLsizei) anyerror!void {
        if (comptime !implemented.call_invalidateSubFramebuffer) @compileError("WebGL2RenderingContextBaseImpl declares no call_invalidateSubFramebuffer: WebGL2RenderingContextBase.invalidateSubFramebuffer is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_invalidateSubFramebuffer(instance, target, attachments, x, y, width, height);
    }

    /// Extended attributes: [WebGLHandlesContextLoss]
    pub fn call_isTransformFeedback(instance: *runtime.Instance, tf: ?*runtime.Instance) anyerror!GLboolean {
        if (comptime !implemented.call_isTransformFeedback) @compileError("WebGL2RenderingContextBaseImpl declares no call_isTransformFeedback: WebGL2RenderingContextBase.isTransformFeedback is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_isTransformFeedback(instance, tf);
    }

    pub fn call_compressedTexImage3D(instance: *runtime.Instance, target: GLenum, level: GLint, internalformat: GLenum, width: GLsizei, height: GLsizei, depth: GLsizei, border: GLint, imageSize: GLsizei, offset: GLintptr) anyerror!void {
        if (comptime !implemented.call_compressedTexImage3D) @compileError("WebGL2RenderingContextBaseImpl declares no call_compressedTexImage3D: WebGL2RenderingContextBase.compressedTexImage3D is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_compressedTexImage3D(instance, target, level, internalformat, width, height, depth, border, imageSize, offset);
    }

    pub fn call_uniform1ui(instance: *runtime.Instance, location: ?*runtime.Instance, v0: GLuint) anyerror!void {
        if (comptime !implemented.call_uniform1ui) @compileError("WebGL2RenderingContextBaseImpl declares no call_uniform1ui: WebGL2RenderingContextBase.uniform1ui is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_uniform1ui(instance, location, v0);
    }

    pub fn call_pauseTransformFeedback(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_pauseTransformFeedback) @compileError("WebGL2RenderingContextBaseImpl declares no call_pauseTransformFeedback: WebGL2RenderingContextBase.pauseTransformFeedback is not implemented");
        return try WebGL2RenderingContextBaseImpl.call_pauseTransformFeedback(instance);
    }

    pub fn call_samplerParameteri(instance: *runtime.Instance, sampler: *runtime.Instance, pname: GLenum, param: GLint) anyerror!void {
        if (comptime !implemented.call_samplerParameteri) @compileError("WebGL2RenderingContextBaseImpl declares no call_samplerParameteri: WebGL2RenderingContextBase.samplerParameteri is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_samplerParameteri(instance, sampler, pname, param);
    }

    pub fn call_blitFramebuffer(instance: *runtime.Instance, srcX0: GLint, srcY0: GLint, srcX1: GLint, srcY1: GLint, dstX0: GLint, dstY0: GLint, dstX1: GLint, dstY1: GLint, mask: GLbitfield, filter: GLenum) anyerror!void {
        if (comptime !implemented.call_blitFramebuffer) @compileError("WebGL2RenderingContextBaseImpl declares no call_blitFramebuffer: WebGL2RenderingContextBase.blitFramebuffer is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_blitFramebuffer(instance, srcX0, srcY0, srcX1, srcY1, dstX0, dstY0, dstX1, dstY1, mask, filter);
    }

    pub fn call_clearBufferfv(instance: *runtime.Instance, buffer: GLenum, drawbuffer: GLint, values: Float32List, srcOffset: webidl.Opt(u64)) anyerror!void {
        if (comptime !implemented.call_clearBufferfv) @compileError("WebGL2RenderingContextBaseImpl declares no call_clearBufferfv: WebGL2RenderingContextBase.clearBufferfv is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_clearBufferfv(instance, buffer, drawbuffer, values, srcOffset);
    }

    pub fn call_texSubImage3D(instance: *runtime.Instance, target: GLenum, level: GLint, xoffset: GLint, yoffset: GLint, zoffset: GLint, width: GLsizei, height: GLsizei, depth: GLsizei, format: GLenum, @"type": GLenum, pboOffset: GLintptr) anyerror!void {
        if (comptime !implemented.call_texSubImage3D) @compileError("WebGL2RenderingContextBaseImpl declares no call_texSubImage3D: WebGL2RenderingContextBase.texSubImage3D is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_texSubImage3D(instance, target, level, xoffset, yoffset, zoffset, width, height, depth, format, @"type", pboOffset);
    }

    pub fn call_uniformMatrix2x4fv(instance: *runtime.Instance, location: ?*runtime.Instance, transpose: GLboolean, data: Float32List, srcOffset: webidl.Opt(u64), srcLength: webidl.Opt(GLuint)) anyerror!void {
        if (comptime !implemented.call_uniformMatrix2x4fv) @compileError("WebGL2RenderingContextBaseImpl declares no call_uniformMatrix2x4fv: WebGL2RenderingContextBase.uniformMatrix2x4fv is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_uniformMatrix2x4fv(instance, location, transpose, data, srcOffset, srcLength);
    }

    pub fn call_readBuffer(instance: *runtime.Instance, src: GLenum) anyerror!void {
        if (comptime !implemented.call_readBuffer) @compileError("WebGL2RenderingContextBaseImpl declares no call_readBuffer: WebGL2RenderingContextBase.readBuffer is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_readBuffer(instance, src);
    }

    pub fn call_deleteSampler(instance: *runtime.Instance, sampler: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.call_deleteSampler) @compileError("WebGL2RenderingContextBaseImpl declares no call_deleteSampler: WebGL2RenderingContextBase.deleteSampler is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_deleteSampler(instance, sampler);
    }

    pub fn call_getSamplerParameter(instance: *runtime.Instance, sampler: *runtime.Instance, pname: GLenum) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getSamplerParameter) @compileError("WebGL2RenderingContextBaseImpl declares no call_getSamplerParameter: WebGL2RenderingContextBase.getSamplerParameter is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_getSamplerParameter(instance, sampler, pname);
    }

    pub fn call_drawBuffers(instance: *runtime.Instance, buffers: []const GLenum) anyerror!void {
        if (comptime !implemented.call_drawBuffers) @compileError("WebGL2RenderingContextBaseImpl declares no call_drawBuffers: WebGL2RenderingContextBase.drawBuffers is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_drawBuffers(instance, buffers);
    }

    pub fn call_uniform2ui(instance: *runtime.Instance, location: ?*runtime.Instance, v0: GLuint, v1: GLuint) anyerror!void {
        if (comptime !implemented.call_uniform2ui) @compileError("WebGL2RenderingContextBaseImpl declares no call_uniform2ui: WebGL2RenderingContextBase.uniform2ui is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_uniform2ui(instance, location, v0, v1);
    }

    pub fn call_getTransformFeedbackVarying(instance: *runtime.Instance, program: *runtime.Instance, index: GLuint) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_getTransformFeedbackVarying) @compileError("WebGL2RenderingContextBaseImpl declares no call_getTransformFeedbackVarying: WebGL2RenderingContextBase.getTransformFeedbackVarying is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_getTransformFeedbackVarying(instance, program, index);
    }

    pub fn call_getUniformIndices(instance: *runtime.Instance, program: *runtime.Instance, uniformNames: []const runtime.DOMString) anyerror!?runtime.JSValue {
        if (comptime !implemented.call_getUniformIndices) @compileError("WebGL2RenderingContextBaseImpl declares no call_getUniformIndices: WebGL2RenderingContextBase.getUniformIndices is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_getUniformIndices(instance, program, uniformNames);
    }

    pub fn call_uniformMatrix2x3fv(instance: *runtime.Instance, location: ?*runtime.Instance, transpose: GLboolean, data: Float32List, srcOffset: webidl.Opt(u64), srcLength: webidl.Opt(GLuint)) anyerror!void {
        if (comptime !implemented.call_uniformMatrix2x3fv) @compileError("WebGL2RenderingContextBaseImpl declares no call_uniformMatrix2x3fv: WebGL2RenderingContextBase.uniformMatrix2x3fv is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_uniformMatrix2x3fv(instance, location, transpose, data, srcOffset, srcLength);
    }

    pub fn call_vertexAttribI4i(instance: *runtime.Instance, index: GLuint, x: GLint, y: GLint, z: GLint, w: GLint) anyerror!void {
        if (comptime !implemented.call_vertexAttribI4i) @compileError("WebGL2RenderingContextBaseImpl declares no call_vertexAttribI4i: WebGL2RenderingContextBase.vertexAttribI4i is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_vertexAttribI4i(instance, index, x, y, z, w);
    }

    pub fn call_uniformMatrix3x2fv(instance: *runtime.Instance, location: ?*runtime.Instance, transpose: GLboolean, data: Float32List, srcOffset: webidl.Opt(u64), srcLength: webidl.Opt(GLuint)) anyerror!void {
        if (comptime !implemented.call_uniformMatrix3x2fv) @compileError("WebGL2RenderingContextBaseImpl declares no call_uniformMatrix3x2fv: WebGL2RenderingContextBase.uniformMatrix3x2fv is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_uniformMatrix3x2fv(instance, location, transpose, data, srcOffset, srcLength);
    }

    pub fn call_samplerParameterf(instance: *runtime.Instance, sampler: *runtime.Instance, pname: GLenum, param: GLfloat) anyerror!void {
        if (comptime !implemented.call_samplerParameterf) @compileError("WebGL2RenderingContextBaseImpl declares no call_samplerParameterf: WebGL2RenderingContextBase.samplerParameterf is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_samplerParameterf(instance, sampler, pname, param);
    }

    pub fn call_drawRangeElements(instance: *runtime.Instance, mode: GLenum, start: GLuint, end: GLuint, count: GLsizei, @"type": GLenum, offset: GLintptr) anyerror!void {
        if (comptime !implemented.call_drawRangeElements) @compileError("WebGL2RenderingContextBaseImpl declares no call_drawRangeElements: WebGL2RenderingContextBase.drawRangeElements is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_drawRangeElements(instance, mode, start, end, count, @"type", offset);
    }

    pub fn call_texStorage2D(instance: *runtime.Instance, target: GLenum, levels: GLsizei, internalformat: GLenum, width: GLsizei, height: GLsizei) anyerror!void {
        if (comptime !implemented.call_texStorage2D) @compileError("WebGL2RenderingContextBaseImpl declares no call_texStorage2D: WebGL2RenderingContextBase.texStorage2D is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_texStorage2D(instance, target, levels, internalformat, width, height);
    }

    pub fn call_deleteTransformFeedback(instance: *runtime.Instance, tf: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.call_deleteTransformFeedback) @compileError("WebGL2RenderingContextBaseImpl declares no call_deleteTransformFeedback: WebGL2RenderingContextBase.deleteTransformFeedback is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_deleteTransformFeedback(instance, tf);
    }

    pub fn call_getIndexedParameter(instance: *runtime.Instance, target: GLenum, index: GLuint) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getIndexedParameter) @compileError("WebGL2RenderingContextBaseImpl declares no call_getIndexedParameter: WebGL2RenderingContextBase.getIndexedParameter is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_getIndexedParameter(instance, target, index);
    }

    pub fn call_getActiveUniformBlockName(instance: *runtime.Instance, program: *runtime.Instance, uniformBlockIndex: GLuint) anyerror!?runtime.DOMString {
        if (comptime !implemented.call_getActiveUniformBlockName) @compileError("WebGL2RenderingContextBaseImpl declares no call_getActiveUniformBlockName: WebGL2RenderingContextBase.getActiveUniformBlockName is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_getActiveUniformBlockName(instance, program, uniformBlockIndex);
    }

    pub fn call_bindVertexArray(instance: *runtime.Instance, array: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.call_bindVertexArray) @compileError("WebGL2RenderingContextBaseImpl declares no call_bindVertexArray: WebGL2RenderingContextBase.bindVertexArray is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_bindVertexArray(instance, array);
    }

    pub fn call_uniform4uiv(instance: *runtime.Instance, location: ?*runtime.Instance, data: Uint32List, srcOffset: webidl.Opt(u64), srcLength: webidl.Opt(GLuint)) anyerror!void {
        if (comptime !implemented.call_uniform4uiv) @compileError("WebGL2RenderingContextBaseImpl declares no call_uniform4uiv: WebGL2RenderingContextBase.uniform4uiv is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_uniform4uiv(instance, location, data, srcOffset, srcLength);
    }

    pub fn call_clearBufferuiv(instance: *runtime.Instance, buffer: GLenum, drawbuffer: GLint, values: Uint32List, srcOffset: webidl.Opt(u64)) anyerror!void {
        if (comptime !implemented.call_clearBufferuiv) @compileError("WebGL2RenderingContextBaseImpl declares no call_clearBufferuiv: WebGL2RenderingContextBase.clearBufferuiv is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_clearBufferuiv(instance, buffer, drawbuffer, values, srcOffset);
    }

    pub fn call_uniformMatrix4x2fv(instance: *runtime.Instance, location: ?*runtime.Instance, transpose: GLboolean, data: Float32List, srcOffset: webidl.Opt(u64), srcLength: webidl.Opt(GLuint)) anyerror!void {
        if (comptime !implemented.call_uniformMatrix4x2fv) @compileError("WebGL2RenderingContextBaseImpl declares no call_uniformMatrix4x2fv: WebGL2RenderingContextBase.uniformMatrix4x2fv is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_uniformMatrix4x2fv(instance, location, transpose, data, srcOffset, srcLength);
    }

    pub fn call_createSampler(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createSampler) @compileError("WebGL2RenderingContextBaseImpl declares no call_createSampler: WebGL2RenderingContextBase.createSampler is not implemented");
        return try WebGL2RenderingContextBaseImpl.call_createSampler(instance);
    }

    pub fn call_waitSync(instance: *runtime.Instance, sync: *runtime.Instance, flags: GLbitfield, timeout: GLint64) anyerror!void {
        if (comptime !implemented.call_waitSync) @compileError("WebGL2RenderingContextBaseImpl declares no call_waitSync: WebGL2RenderingContextBase.waitSync is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_waitSync(instance, sync, flags, timeout);
    }

    pub fn call_vertexAttribI4ui(instance: *runtime.Instance, index: GLuint, x: GLuint, y: GLuint, z: GLuint, w: GLuint) anyerror!void {
        if (comptime !implemented.call_vertexAttribI4ui) @compileError("WebGL2RenderingContextBaseImpl declares no call_vertexAttribI4ui: WebGL2RenderingContextBase.vertexAttribI4ui is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_vertexAttribI4ui(instance, index, x, y, z, w);
    }

    pub fn call_copyTexSubImage3D(instance: *runtime.Instance, target: GLenum, level: GLint, xoffset: GLint, yoffset: GLint, zoffset: GLint, x: GLint, y: GLint, width: GLsizei, height: GLsizei) anyerror!void {
        if (comptime !implemented.call_copyTexSubImage3D) @compileError("WebGL2RenderingContextBaseImpl declares no call_copyTexSubImage3D: WebGL2RenderingContextBase.copyTexSubImage3D is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_copyTexSubImage3D(instance, target, level, xoffset, yoffset, zoffset, x, y, width, height);
    }

    pub fn call_uniform3uiv(instance: *runtime.Instance, location: ?*runtime.Instance, data: Uint32List, srcOffset: webidl.Opt(u64), srcLength: webidl.Opt(GLuint)) anyerror!void {
        if (comptime !implemented.call_uniform3uiv) @compileError("WebGL2RenderingContextBaseImpl declares no call_uniform3uiv: WebGL2RenderingContextBase.uniform3uiv is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_uniform3uiv(instance, location, data, srcOffset, srcLength);
    }

    pub fn call_beginTransformFeedback(instance: *runtime.Instance, primitiveMode: GLenum) anyerror!void {
        if (comptime !implemented.call_beginTransformFeedback) @compileError("WebGL2RenderingContextBaseImpl declares no call_beginTransformFeedback: WebGL2RenderingContextBase.beginTransformFeedback is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_beginTransformFeedback(instance, primitiveMode);
    }

    pub fn call_createQuery(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createQuery) @compileError("WebGL2RenderingContextBaseImpl declares no call_createQuery: WebGL2RenderingContextBase.createQuery is not implemented");
        return try WebGL2RenderingContextBaseImpl.call_createQuery(instance);
    }

    pub fn call_uniform3ui(instance: *runtime.Instance, location: ?*runtime.Instance, v0: GLuint, v1: GLuint, v2: GLuint) anyerror!void {
        if (comptime !implemented.call_uniform3ui) @compileError("WebGL2RenderingContextBaseImpl declares no call_uniform3ui: WebGL2RenderingContextBase.uniform3ui is not implemented");

        return try WebGL2RenderingContextBaseImpl.call_uniform3ui(instance, location, v0, v1, v2);
    }

    pub fn call_compressedTexSubImage3D__1(instance: *runtime.Instance, target: GLenum, level: GLint, xoffset: GLint, yoffset: GLint, zoffset: GLint, width: GLsizei, height: GLsizei, depth: GLsizei, format: GLenum, srcData: ArrayBufferView, srcOffset: webidl.Opt(u64), srcLengthOverride: webidl.Opt(GLuint)) anyerror!void {
        if (comptime @hasDecl(WebGL2RenderingContextBaseImpl, "call_compressedTexSubImage3D__1")) {
            return try WebGL2RenderingContextBaseImpl.call_compressedTexSubImage3D__1(instance, target, level, xoffset, yoffset, zoffset, width, height, depth, format, srcData, srcOffset, srcLengthOverride);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_texImage3D__1(instance: *runtime.Instance, target: GLenum, level: GLint, internalformat: GLint, width: GLsizei, height: GLsizei, depth: GLsizei, border: GLint, format: GLenum, @"type": GLenum, source: TexImageSource) anyerror!void {
        if (comptime @hasDecl(WebGL2RenderingContextBaseImpl, "call_texImage3D__1")) {
            return try WebGL2RenderingContextBaseImpl.call_texImage3D__1(instance, target, level, internalformat, width, height, depth, border, format, @"type", source);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_texImage3D__2(instance: *runtime.Instance, target: GLenum, level: GLint, internalformat: GLint, width: GLsizei, height: GLsizei, depth: GLsizei, border: GLint, format: GLenum, @"type": GLenum, srcData: ?ArrayBufferView) anyerror!void {
        if (comptime @hasDecl(WebGL2RenderingContextBaseImpl, "call_texImage3D__2")) {
            return try WebGL2RenderingContextBaseImpl.call_texImage3D__2(instance, target, level, internalformat, width, height, depth, border, format, @"type", srcData);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_texImage3D__3(instance: *runtime.Instance, target: GLenum, level: GLint, internalformat: GLint, width: GLsizei, height: GLsizei, depth: GLsizei, border: GLint, format: GLenum, @"type": GLenum, srcData: ArrayBufferView, srcOffset: u64) anyerror!void {
        if (comptime @hasDecl(WebGL2RenderingContextBaseImpl, "call_texImage3D__3")) {
            return try WebGL2RenderingContextBaseImpl.call_texImage3D__3(instance, target, level, internalformat, width, height, depth, border, format, @"type", srcData, srcOffset);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_compressedTexImage3D__1(instance: *runtime.Instance, target: GLenum, level: GLint, internalformat: GLenum, width: GLsizei, height: GLsizei, depth: GLsizei, border: GLint, srcData: ArrayBufferView, srcOffset: webidl.Opt(u64), srcLengthOverride: webidl.Opt(GLuint)) anyerror!void {
        if (comptime @hasDecl(WebGL2RenderingContextBaseImpl, "call_compressedTexImage3D__1")) {
            return try WebGL2RenderingContextBaseImpl.call_compressedTexImage3D__1(instance, target, level, internalformat, width, height, depth, border, srcData, srcOffset, srcLengthOverride);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_texSubImage3D__1(instance: *runtime.Instance, target: GLenum, level: GLint, xoffset: GLint, yoffset: GLint, zoffset: GLint, width: GLsizei, height: GLsizei, depth: GLsizei, format: GLenum, @"type": GLenum, source: TexImageSource) anyerror!void {
        if (comptime @hasDecl(WebGL2RenderingContextBaseImpl, "call_texSubImage3D__1")) {
            return try WebGL2RenderingContextBaseImpl.call_texSubImage3D__1(instance, target, level, xoffset, yoffset, zoffset, width, height, depth, format, @"type", source);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_texSubImage3D__2(instance: *runtime.Instance, target: GLenum, level: GLint, xoffset: GLint, yoffset: GLint, zoffset: GLint, width: GLsizei, height: GLsizei, depth: GLsizei, format: GLenum, @"type": GLenum, srcData: ?ArrayBufferView, srcOffset: webidl.Opt(u64)) anyerror!void {
        if (comptime @hasDecl(WebGL2RenderingContextBaseImpl, "call_texSubImage3D__2")) {
            return try WebGL2RenderingContextBaseImpl.call_texSubImage3D__2(instance, target, level, xoffset, yoffset, zoffset, width, height, depth, format, @"type", srcData, srcOffset);
        } else {
            return error.NotImplemented;
        }
    }

    /// WebIDL overload sets: every overload of each overloaded operation,
    /// in IDL order, for the overload resolution algorithm
    /// (webidl.overload_resolution). The binding is installed for the first
    /// overload and forwards to the one the arguments select.
    pub const overloads = .{
        .{ "compressedTexSubImage3D", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_compressedTexSubImage3D", .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} } } },
            .{ .function = "call_compressedTexSubImage3D__1", .implemented = @hasDecl(WebGL2RenderingContextBaseImpl, "call_compressedTexSubImage3D__1"), .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{ .{ .typed_array = "Int8Array" }, .{ .typed_array = "Int16Array" }, .{ .typed_array = "Int32Array" }, .{ .typed_array = "Uint8Array" }, .{ .typed_array = "Uint16Array" }, .{ .typed_array = "Uint32Array" }, .{ .typed_array = "Uint8ClampedArray" }, .{ .typed_array = "BigInt64Array" }, .{ .typed_array = "BigUint64Array" }, .{ .typed_array = "Float16Array" }, .{ .typed_array = "Float32Array" }, .{ .typed_array = "Float64Array" }, .data_view } }, .{ .kinds = &.{.numeric}, .optionality = .optional }, .{ .kinds = &.{.numeric}, .optionality = .optional } } },
        } },
        .{ "texImage3D", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_texImage3D", .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} } } },
            .{ .function = "call_texImage3D__1", .implemented = @hasDecl(WebGL2RenderingContextBaseImpl, "call_texImage3D__1"), .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{ (if (@hasDecl(@import("interfaces"), "ImageBitmap")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageBitmap.State) } else .other), (if (@hasDecl(@import("interfaces"), "ImageData")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageData.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLImageElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLImageElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLCanvasElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLCanvasElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLVideoElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLVideoElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "OffscreenCanvas")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").OffscreenCanvas.State) } else .other), (if (@hasDecl(@import("interfaces"), "VideoFrame")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").VideoFrame.State) } else .other) } } } },
            .{ .function = "call_texImage3D__2", .implemented = @hasDecl(WebGL2RenderingContextBaseImpl, "call_texImage3D__2"), .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{ .{ .typed_array = "Int8Array" }, .{ .typed_array = "Int16Array" }, .{ .typed_array = "Int32Array" }, .{ .typed_array = "Uint8Array" }, .{ .typed_array = "Uint16Array" }, .{ .typed_array = "Uint32Array" }, .{ .typed_array = "Uint8ClampedArray" }, .{ .typed_array = "BigInt64Array" }, .{ .typed_array = "BigUint64Array" }, .{ .typed_array = "Float16Array" }, .{ .typed_array = "Float32Array" }, .{ .typed_array = "Float64Array" }, .data_view }, .nullable = true } } },
            .{ .function = "call_texImage3D__3", .implemented = @hasDecl(WebGL2RenderingContextBaseImpl, "call_texImage3D__3"), .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{ .{ .typed_array = "Int8Array" }, .{ .typed_array = "Int16Array" }, .{ .typed_array = "Int32Array" }, .{ .typed_array = "Uint8Array" }, .{ .typed_array = "Uint16Array" }, .{ .typed_array = "Uint32Array" }, .{ .typed_array = "Uint8ClampedArray" }, .{ .typed_array = "BigInt64Array" }, .{ .typed_array = "BigUint64Array" }, .{ .typed_array = "Float16Array" }, .{ .typed_array = "Float32Array" }, .{ .typed_array = "Float64Array" }, .data_view } }, .{ .kinds = &.{.numeric} } } },
        } },
        .{ "compressedTexImage3D", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_compressedTexImage3D", .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} } } },
            .{ .function = "call_compressedTexImage3D__1", .implemented = @hasDecl(WebGL2RenderingContextBaseImpl, "call_compressedTexImage3D__1"), .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{ .{ .typed_array = "Int8Array" }, .{ .typed_array = "Int16Array" }, .{ .typed_array = "Int32Array" }, .{ .typed_array = "Uint8Array" }, .{ .typed_array = "Uint16Array" }, .{ .typed_array = "Uint32Array" }, .{ .typed_array = "Uint8ClampedArray" }, .{ .typed_array = "BigInt64Array" }, .{ .typed_array = "BigUint64Array" }, .{ .typed_array = "Float16Array" }, .{ .typed_array = "Float32Array" }, .{ .typed_array = "Float64Array" }, .data_view } }, .{ .kinds = &.{.numeric}, .optionality = .optional }, .{ .kinds = &.{.numeric}, .optionality = .optional } } },
        } },
        .{ "texSubImage3D", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_texSubImage3D", .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} } } },
            .{ .function = "call_texSubImage3D__1", .implemented = @hasDecl(WebGL2RenderingContextBaseImpl, "call_texSubImage3D__1"), .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{ (if (@hasDecl(@import("interfaces"), "ImageBitmap")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageBitmap.State) } else .other), (if (@hasDecl(@import("interfaces"), "ImageData")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageData.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLImageElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLImageElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLCanvasElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLCanvasElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLVideoElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLVideoElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "OffscreenCanvas")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").OffscreenCanvas.State) } else .other), (if (@hasDecl(@import("interfaces"), "VideoFrame")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").VideoFrame.State) } else .other) } } } },
            .{ .function = "call_texSubImage3D__2", .implemented = @hasDecl(WebGL2RenderingContextBaseImpl, "call_texSubImage3D__2"), .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{ .{ .typed_array = "Int8Array" }, .{ .typed_array = "Int16Array" }, .{ .typed_array = "Int32Array" }, .{ .typed_array = "Uint8Array" }, .{ .typed_array = "Uint16Array" }, .{ .typed_array = "Uint32Array" }, .{ .typed_array = "Uint8ClampedArray" }, .{ .typed_array = "BigInt64Array" }, .{ .typed_array = "BigUint64Array" }, .{ .typed_array = "Float16Array" }, .{ .typed_array = "Float32Array" }, .{ .typed_array = "Float64Array" }, .data_view }, .nullable = true }, .{ .kinds = &.{.numeric}, .optionality = .optional } } },
        } },
    };

    /// WebIDL sequence arguments: the slice parameters that are one sequence
    /// argument, converted in their place, never a variadic (bit i = argument i).
    pub const sequence_arguments = .{
        .{ "call_invalidateFramebuffer", 0b10 },
        .{ "call_transformFeedbackVaryings", 0b10 },
        .{ "call_getActiveUniforms", 0b10 },
        .{ "call_invalidateSubFramebuffer", 0b10 },
        .{ "call_drawBuffers", 0b1 },
        .{ "call_getUniformIndices", 0b10 },
    };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_bindBufferBase", 2, "WebGLBuffer" },
        .{ "call_uniform2uiv", 0, "WebGLUniformLocation" },
        .{ "call_uniformMatrix4x3fv", 0, "WebGLUniformLocation" },
        .{ "call_transformFeedbackVaryings", 0, "WebGLProgram" },
        .{ "call_getSyncParameter", 0, "WebGLSync" },
        .{ "call_deleteQuery", 0, "WebGLQuery" },
        .{ "call_getFragDataLocation", 0, "WebGLProgram" },
        .{ "call_isQuery", 0, "WebGLQuery" },
        .{ "call_bindSampler", 1, "WebGLSampler" },
        .{ "call_bindBufferRange", 2, "WebGLBuffer" },
        .{ "call_bindTransformFeedback", 1, "WebGLTransformFeedback" },
        .{ "call_uniformBlockBinding", 0, "WebGLProgram" },
        .{ "call_beginQuery", 1, "WebGLQuery" },
        .{ "call_getUniformBlockIndex", 0, "WebGLProgram" },
        .{ "call_framebufferTextureLayer", 2, "WebGLTexture" },
        .{ "call_isSync", 0, "WebGLSync" },
        .{ "call_clientWaitSync", 0, "WebGLSync" },
        .{ "call_uniform4ui", 0, "WebGLUniformLocation" },
        .{ "call_isVertexArray", 0, "WebGLVertexArrayObject" },
        .{ "call_getActiveUniforms", 0, "WebGLProgram" },
        .{ "call_deleteVertexArray", 0, "WebGLVertexArrayObject" },
        .{ "call_isSampler", 0, "WebGLSampler" },
        .{ "call_getActiveUniformBlockParameter", 0, "WebGLProgram" },
        .{ "call_uniform1uiv", 0, "WebGLUniformLocation" },
        .{ "call_getQueryParameter", 0, "WebGLQuery" },
        .{ "call_deleteSync", 0, "WebGLSync" },
        .{ "call_uniformMatrix3x4fv", 0, "WebGLUniformLocation" },
        .{ "call_isTransformFeedback", 0, "WebGLTransformFeedback" },
        .{ "call_uniform1ui", 0, "WebGLUniformLocation" },
        .{ "call_samplerParameteri", 0, "WebGLSampler" },
        .{ "call_uniformMatrix2x4fv", 0, "WebGLUniformLocation" },
        .{ "call_deleteSampler", 0, "WebGLSampler" },
        .{ "call_getSamplerParameter", 0, "WebGLSampler" },
        .{ "call_uniform2ui", 0, "WebGLUniformLocation" },
        .{ "call_getTransformFeedbackVarying", 0, "WebGLProgram" },
        .{ "call_getUniformIndices", 0, "WebGLProgram" },
        .{ "call_uniformMatrix2x3fv", 0, "WebGLUniformLocation" },
        .{ "call_uniformMatrix3x2fv", 0, "WebGLUniformLocation" },
        .{ "call_samplerParameterf", 0, "WebGLSampler" },
        .{ "call_deleteTransformFeedback", 0, "WebGLTransformFeedback" },
        .{ "call_getActiveUniformBlockName", 0, "WebGLProgram" },
        .{ "call_bindVertexArray", 0, "WebGLVertexArrayObject" },
        .{ "call_uniform4uiv", 0, "WebGLUniformLocation" },
        .{ "call_uniformMatrix4x2fv", 0, "WebGLUniformLocation" },
        .{ "call_waitSync", 0, "WebGLSync" },
        .{ "call_uniform3uiv", 0, "WebGLUniformLocation" },
        .{ "call_uniform3ui", 0, "WebGLUniformLocation" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_vertexAttribIPointer = false, // WebGL2RenderingContextBaseImpl.call_vertexAttribIPointer is a NotImplemented stub
        .call_bindBufferBase = false, // WebGL2RenderingContextBaseImpl.call_bindBufferBase is a NotImplemented stub
        .call_uniform2uiv = false, // WebGL2RenderingContextBaseImpl.call_uniform2uiv is a NotImplemented stub
        .call_uniformMatrix4x3fv = false, // WebGL2RenderingContextBaseImpl.call_uniformMatrix4x3fv is a NotImplemented stub
        .call_invalidateFramebuffer = false, // WebGL2RenderingContextBaseImpl.call_invalidateFramebuffer is a NotImplemented stub
        .call_transformFeedbackVaryings = false, // WebGL2RenderingContextBaseImpl.call_transformFeedbackVaryings is a NotImplemented stub
        .call_getSyncParameter = false, // WebGL2RenderingContextBaseImpl.call_getSyncParameter is a NotImplemented stub
        .call_clearBufferfi = false, // WebGL2RenderingContextBaseImpl.call_clearBufferfi is a NotImplemented stub
        .call_deleteQuery = false, // WebGL2RenderingContextBaseImpl.call_deleteQuery is a NotImplemented stub
        .call_getFragDataLocation = false, // WebGL2RenderingContextBaseImpl.call_getFragDataLocation is a NotImplemented stub
        .call_isQuery = false, // WebGL2RenderingContextBaseImpl.call_isQuery is a NotImplemented stub
        .call_getQuery = @hasDecl(WebGL2RenderingContextBaseImpl, "call_getQuery"),
        .call_bindSampler = false, // WebGL2RenderingContextBaseImpl.call_bindSampler is a NotImplemented stub
        .call_bindBufferRange = false, // WebGL2RenderingContextBaseImpl.call_bindBufferRange is a NotImplemented stub
        .call_bindTransformFeedback = false, // WebGL2RenderingContextBaseImpl.call_bindTransformFeedback is a NotImplemented stub
        .call_uniformBlockBinding = false, // WebGL2RenderingContextBaseImpl.call_uniformBlockBinding is a NotImplemented stub
        .call_beginQuery = false, // WebGL2RenderingContextBaseImpl.call_beginQuery is a NotImplemented stub
        .call_copyBufferSubData = false, // WebGL2RenderingContextBaseImpl.call_copyBufferSubData is a NotImplemented stub
        .call_resumeTransformFeedback = false, // WebGL2RenderingContextBaseImpl.call_resumeTransformFeedback is a NotImplemented stub
        .call_drawArraysInstanced = false, // WebGL2RenderingContextBaseImpl.call_drawArraysInstanced is a NotImplemented stub
        .call_renderbufferStorageMultisample = false, // WebGL2RenderingContextBaseImpl.call_renderbufferStorageMultisample is a NotImplemented stub
        .call_getUniformBlockIndex = false, // WebGL2RenderingContextBaseImpl.call_getUniformBlockIndex is a NotImplemented stub
        .call_createVertexArray = false, // WebGL2RenderingContextBaseImpl.call_createVertexArray is a NotImplemented stub
        .call_createTransformFeedback = false, // WebGL2RenderingContextBaseImpl.call_createTransformFeedback is a NotImplemented stub
        .call_framebufferTextureLayer = false, // WebGL2RenderingContextBaseImpl.call_framebufferTextureLayer is a NotImplemented stub
        .call_isSync = false, // WebGL2RenderingContextBaseImpl.call_isSync is a NotImplemented stub
        .call_clientWaitSync = false, // WebGL2RenderingContextBaseImpl.call_clientWaitSync is a NotImplemented stub
        .call_compressedTexSubImage3D = webidl.exposure.overloadSet("WebGL2RenderingContextBase", "compressedTexSubImage3D", .{ false, @hasDecl(WebGL2RenderingContextBaseImpl, "call_compressedTexSubImage3D__1") }),
        .call_getBufferSubData = false, // WebGL2RenderingContextBaseImpl.call_getBufferSubData is a NotImplemented stub
        .call_getInternalformatParameter = false, // WebGL2RenderingContextBaseImpl.call_getInternalformatParameter is a NotImplemented stub
        .call_uniform4ui = false, // WebGL2RenderingContextBaseImpl.call_uniform4ui is a NotImplemented stub
        .call_vertexAttribDivisor = false, // WebGL2RenderingContextBaseImpl.call_vertexAttribDivisor is a NotImplemented stub
        .call_isVertexArray = false, // WebGL2RenderingContextBaseImpl.call_isVertexArray is a NotImplemented stub
        .call_texStorage3D = false, // WebGL2RenderingContextBaseImpl.call_texStorage3D is a NotImplemented stub
        .call_fenceSync = @hasDecl(WebGL2RenderingContextBaseImpl, "call_fenceSync"),
        .call_getActiveUniforms = false, // WebGL2RenderingContextBaseImpl.call_getActiveUniforms is a NotImplemented stub
        .call_deleteVertexArray = false, // WebGL2RenderingContextBaseImpl.call_deleteVertexArray is a NotImplemented stub
        .call_isSampler = false, // WebGL2RenderingContextBaseImpl.call_isSampler is a NotImplemented stub
        .call_getActiveUniformBlockParameter = false, // WebGL2RenderingContextBaseImpl.call_getActiveUniformBlockParameter is a NotImplemented stub
        .call_uniform1uiv = false, // WebGL2RenderingContextBaseImpl.call_uniform1uiv is a NotImplemented stub
        .call_clearBufferiv = false, // WebGL2RenderingContextBaseImpl.call_clearBufferiv is a NotImplemented stub
        .call_getQueryParameter = false, // WebGL2RenderingContextBaseImpl.call_getQueryParameter is a NotImplemented stub
        .call_vertexAttribI4iv = false, // WebGL2RenderingContextBaseImpl.call_vertexAttribI4iv is a NotImplemented stub
        .call_texImage3D = webidl.exposure.overloadSet("WebGL2RenderingContextBase", "texImage3D", .{ false, @hasDecl(WebGL2RenderingContextBaseImpl, "call_texImage3D__1"), @hasDecl(WebGL2RenderingContextBaseImpl, "call_texImage3D__2"), @hasDecl(WebGL2RenderingContextBaseImpl, "call_texImage3D__3") }),
        .call_drawElementsInstanced = false, // WebGL2RenderingContextBaseImpl.call_drawElementsInstanced is a NotImplemented stub
        .call_deleteSync = false, // WebGL2RenderingContextBaseImpl.call_deleteSync is a NotImplemented stub
        .call_vertexAttribI4uiv = false, // WebGL2RenderingContextBaseImpl.call_vertexAttribI4uiv is a NotImplemented stub
        .call_endTransformFeedback = false, // WebGL2RenderingContextBaseImpl.call_endTransformFeedback is a NotImplemented stub
        .call_uniformMatrix3x4fv = false, // WebGL2RenderingContextBaseImpl.call_uniformMatrix3x4fv is a NotImplemented stub
        .call_endQuery = false, // WebGL2RenderingContextBaseImpl.call_endQuery is a NotImplemented stub
        .call_invalidateSubFramebuffer = false, // WebGL2RenderingContextBaseImpl.call_invalidateSubFramebuffer is a NotImplemented stub
        .call_isTransformFeedback = false, // WebGL2RenderingContextBaseImpl.call_isTransformFeedback is a NotImplemented stub
        .call_compressedTexImage3D = webidl.exposure.overloadSet("WebGL2RenderingContextBase", "compressedTexImage3D", .{ false, @hasDecl(WebGL2RenderingContextBaseImpl, "call_compressedTexImage3D__1") }),
        .call_uniform1ui = false, // WebGL2RenderingContextBaseImpl.call_uniform1ui is a NotImplemented stub
        .call_pauseTransformFeedback = false, // WebGL2RenderingContextBaseImpl.call_pauseTransformFeedback is a NotImplemented stub
        .call_samplerParameteri = false, // WebGL2RenderingContextBaseImpl.call_samplerParameteri is a NotImplemented stub
        .call_blitFramebuffer = false, // WebGL2RenderingContextBaseImpl.call_blitFramebuffer is a NotImplemented stub
        .call_clearBufferfv = false, // WebGL2RenderingContextBaseImpl.call_clearBufferfv is a NotImplemented stub
        .call_texSubImage3D = webidl.exposure.overloadSet("WebGL2RenderingContextBase", "texSubImage3D", .{ false, @hasDecl(WebGL2RenderingContextBaseImpl, "call_texSubImage3D__1"), @hasDecl(WebGL2RenderingContextBaseImpl, "call_texSubImage3D__2") }),
        .call_uniformMatrix2x4fv = false, // WebGL2RenderingContextBaseImpl.call_uniformMatrix2x4fv is a NotImplemented stub
        .call_readBuffer = false, // WebGL2RenderingContextBaseImpl.call_readBuffer is a NotImplemented stub
        .call_deleteSampler = false, // WebGL2RenderingContextBaseImpl.call_deleteSampler is a NotImplemented stub
        .call_getSamplerParameter = false, // WebGL2RenderingContextBaseImpl.call_getSamplerParameter is a NotImplemented stub
        .call_drawBuffers = false, // WebGL2RenderingContextBaseImpl.call_drawBuffers is a NotImplemented stub
        .call_uniform2ui = false, // WebGL2RenderingContextBaseImpl.call_uniform2ui is a NotImplemented stub
        .call_getTransformFeedbackVarying = @hasDecl(WebGL2RenderingContextBaseImpl, "call_getTransformFeedbackVarying"),
        .call_getUniformIndices = @hasDecl(WebGL2RenderingContextBaseImpl, "call_getUniformIndices"),
        .call_uniformMatrix2x3fv = false, // WebGL2RenderingContextBaseImpl.call_uniformMatrix2x3fv is a NotImplemented stub
        .call_vertexAttribI4i = false, // WebGL2RenderingContextBaseImpl.call_vertexAttribI4i is a NotImplemented stub
        .call_uniformMatrix3x2fv = false, // WebGL2RenderingContextBaseImpl.call_uniformMatrix3x2fv is a NotImplemented stub
        .call_samplerParameterf = false, // WebGL2RenderingContextBaseImpl.call_samplerParameterf is a NotImplemented stub
        .call_drawRangeElements = false, // WebGL2RenderingContextBaseImpl.call_drawRangeElements is a NotImplemented stub
        .call_texStorage2D = false, // WebGL2RenderingContextBaseImpl.call_texStorage2D is a NotImplemented stub
        .call_deleteTransformFeedback = false, // WebGL2RenderingContextBaseImpl.call_deleteTransformFeedback is a NotImplemented stub
        .call_getIndexedParameter = false, // WebGL2RenderingContextBaseImpl.call_getIndexedParameter is a NotImplemented stub
        .call_getActiveUniformBlockName = @hasDecl(WebGL2RenderingContextBaseImpl, "call_getActiveUniformBlockName"),
        .call_bindVertexArray = false, // WebGL2RenderingContextBaseImpl.call_bindVertexArray is a NotImplemented stub
        .call_uniform4uiv = false, // WebGL2RenderingContextBaseImpl.call_uniform4uiv is a NotImplemented stub
        .call_clearBufferuiv = false, // WebGL2RenderingContextBaseImpl.call_clearBufferuiv is a NotImplemented stub
        .call_uniformMatrix4x2fv = false, // WebGL2RenderingContextBaseImpl.call_uniformMatrix4x2fv is a NotImplemented stub
        .call_createSampler = false, // WebGL2RenderingContextBaseImpl.call_createSampler is a NotImplemented stub
        .call_waitSync = false, // WebGL2RenderingContextBaseImpl.call_waitSync is a NotImplemented stub
        .call_vertexAttribI4ui = false, // WebGL2RenderingContextBaseImpl.call_vertexAttribI4ui is a NotImplemented stub
        .call_copyTexSubImage3D = false, // WebGL2RenderingContextBaseImpl.call_copyTexSubImage3D is a NotImplemented stub
        .call_uniform3uiv = false, // WebGL2RenderingContextBaseImpl.call_uniform3uiv is a NotImplemented stub
        .call_beginTransformFeedback = false, // WebGL2RenderingContextBaseImpl.call_beginTransformFeedback is a NotImplemented stub
        .call_createQuery = false, // WebGL2RenderingContextBaseImpl.call_createQuery is a NotImplemented stub
        .call_uniform3ui = false, // WebGL2RenderingContextBaseImpl.call_uniform3ui is a NotImplemented stub
    };
};
