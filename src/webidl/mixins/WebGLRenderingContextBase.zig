//! Auto-generated mixin: WebGLRenderingContextBase
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const WebGLRenderingContextBaseImpl = @import("impls").WebGLRenderingContextBase;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const WebGLShaderPrecisionFormat = @import("interfaces").WebGLShaderPrecisionFormat;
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
const WebGLTexture = @import("interfaces").WebGLTexture;

const impl = @import("impls").WebGLRenderingContextBase;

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
