//! Auto-generated mixin: WebGL2RenderingContextBase
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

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

const impl = @import("impls").WebGL2RenderingContextBase;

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
