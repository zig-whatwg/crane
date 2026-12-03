//! Implementation for SVGSVGElement interface

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const webidl = @import("webidl");
const dom = @import("dom");
const SVGSVGElement = interfaces.SVGSVGElement;
const smil = dom.smil.document_animations;

pub const State = SVGSVGElement.State;

pub const ImplError = error{
    NotImplemented,
};

/// What an svg element keeps, made the first time it needs any of it -
/// most svg elements never do:
/// - the timeline of the SVG document fragment it is the outermost svg
///   element of (SVG Animations 2 4.1), made when an animation or a
///   timeline method needs it;
/// - its currentScale (struct.html 5.13.2: the scale of "the document's
///   magnification and panning transform"), kept on the element as Blink
///   (SVGSVGElement::current_scale_), Gecko (mCurrentScale) and WebKit
///   (m_currentScale) keep it; its pan is its currentTranslate point's.
pub const InternalState = struct {
    timeline: ?smil.Timeline = null,
    current_scale: f32 = 1,

    /// What the state owns (dom.orphan_states: no instance is read).
    pub fn deinit(self: *InternalState) void {
        if (self.timeline) |*timeline| timeline.deinit();
    }
};

/// The state's two exits (dom.orphan_states): this element's deinit, and the
/// sweep at its Browser's end for an orphan no deinit reaches.
const States = dom.orphan_states.Swept(.svg_svg_element, InternalState);

/// `svg`'s state, made when `create` is set.
fn stateOf(svg: *runtime.Instance, create: bool) ?*InternalState {
    const state = svg.stateAs(State) orelse return null;
    if (state.own._internal) |internal| return internal;
    if (!create) return null;
    const made = States.create(svg, .{}) catch return null;
    state.own._internal = made;
    return made;
}

/// dom.smil.document_animations: `svg`'s timeline, made when `create` is
/// set.
fn timelineOf(svg: *runtime.Instance, create: bool) ?*smil.Timeline {
    const internal = stateOf(svg, create) orelse return null;
    if (internal.timeline == null) {
        if (!create) return null;
        internal.timeline = smil.Timeline.init(svg.ctx.allocator);
    }
    return &internal.timeline.?;
}

/// dom.smil.document_animations: whether `element` is an svg element - the
/// brand check, one ancestry entry read.
fn isSvg(element: *runtime.Instance) bool {
    return element.stateAs(State) != null;
}

/// The timeline goes with the element: its animation elements are left on
/// none first, then what it owns.
pub fn deinitOwn(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    const internal = state.own._internal orelse return;
    if (internal.timeline) |*timeline| timeline.detach();
    state.own._internal = null;
    States.destroy(instance);
}

/// The hooks this type owns, installed once, at process start.
pub fn installHooks() void {
    States.installSweep();
    smil.installSvgElement(.{ .timeline_of = &timelineOf, .is_svg = &isSvg });
}

/// SVG 2 struct.html 5.13.2: x reflects the x attribute, an SVGAnimatedLength (SVG 2 types.html
/// 4.6; dom.svg_reflection.lengths_of.x), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_x(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedLength.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.lengths_of.x,
    });
}

/// SVG 2 struct.html 5.13.2: y reflects the y attribute, an SVGAnimatedLength (SVG 2 types.html
/// 4.6; dom.svg_reflection.lengths_of.y), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_y(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedLength.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.lengths_of.y,
    });
}

/// SVG 2 struct.html 5.13.2: width reflects the width attribute, an SVGAnimatedLength (SVG 2 types.html
/// 4.6; dom.svg_reflection.lengths_of.svg_width), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_width(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedLength.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.lengths_of.svg_width,
    });
}

/// SVG 2 struct.html 5.13.2: height reflects the height attribute, an SVGAnimatedLength (SVG 2 types.html
/// 4.6; dom.svg_reflection.lengths_of.svg_height), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_height(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedLength.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.lengths_of.svg_height,
    });
}

/// struct.html 5.13.2 currentScale getter: 1 when this is not the
/// outermost svg element (step 1), else the scale of the magnification and
/// panning transform (steps 2-3). An outermost svg element need not be
/// connected - the spec, Gecko (SVGSVGElement::CurrentScale: IsInner) and
/// WebKit (isOutermostSVGSVGElement) do not ask; Blink also returns 1 for
/// one that is not.
pub fn get_currentScale(instance: *runtime.Instance) anyerror!f32 {
    if (!dom.svg_lengths.isOutermostSvg(instance)) return 1;
    const internal = stateOf(instance, false) orelse return 1;
    return internal.current_scale;
}

/// currentTranslate: the current translate point object, an SVGPoint that
/// represents this element's current translation (shapes.html 10.8.6),
/// made on the getter's first read and kept by the generated [SameObject]
/// cache (same_object_children.zig: made per miss) - so it is the one
/// object for this element's lifetime and its coordinates are the pan.
pub fn get_currentTranslate(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGPoint.initWith(instance.ctx.allocator, instance.ctx, .{ .translate_of = instance });
}

/// currentScale setter steps 1-4: nothing unless this is the outermost svg
/// element; then the transform's scale, its pan kept. Not clamped (the
/// spec, Blink and WebKit; Gecko clamps to [1/16, 16]). Nothing in Crane
/// reads it: no renderer applies it.
pub fn set_currentScale(instance: *runtime.Instance, value: f32) anyerror!void {
    if (!dom.svg_lengths.isOutermostSvg(instance)) return;
    const internal = stateOf(instance, true) orelse return error.OutOfMemory;
    internal.current_scale = value;
}

/// struct.html 5.13.2 createSVGPoint(): a new, detached SVGPoint at (0, 0)
/// (ruling svgtyped1-2: SVG's own SVGPoint, w3c/svgwg#1143).
pub fn call_createSVGPoint(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGPoint.init(instance.ctx.allocator, instance.ctx);
}

/// Operation: suspendRedraw
pub fn call_suspendRedraw(instance: *runtime.Instance, maxWaitMilliseconds: u32) anyerror!u32 {
    _ = instance;
    _ = maxWaitMilliseconds;
    return error.NotImplemented;
}

/// setCurrentTime(seconds) (SVG Animations 2 5.8): seek the timeline, or
/// record the time for one that has not begun; on the outermost svg element
/// only.
pub fn call_setCurrentTime(instance: *runtime.Instance, seconds: f32) anyerror!void {
    smil.setCurrentTime(instance, seconds);
}

/// struct.html 5.13.2 createSVGLength(): "a new, detached SVGLength
/// object whose value is the unitless <number> 0".
pub fn call_createSVGLength(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGLength.init(instance.ctx.allocator, instance.ctx);
}

/// animationsPaused() (5.8): whether the fragment's timeline was paused.
pub fn call_animationsPaused(instance: *runtime.Instance) anyerror!bool {
    return smil.animationsPaused(instance);
}

/// Operation: getIntersectionList
pub fn call_getIntersectionList(instance: *runtime.Instance, rect: *runtime.Instance, referenceElement: ?*runtime.Instance) anyerror!*runtime.Instance {
    _ = instance;
    _ = rect;
    _ = referenceElement;
    return error.NotImplemented;
}

/// Operation: getElementById
pub fn call_getElementById(instance: *runtime.Instance, elementId: runtime.DOMString) anyerror!?*runtime.Instance {
    _ = instance;
    _ = elementId;
    return null;
}

/// Operation: unsuspendRedraw
pub fn call_unsuspendRedraw(instance: *runtime.Instance, suspendHandleID: u32) anyerror!void {
    _ = instance;
    _ = suspendHandleID;
    return error.NotImplemented;
}

/// Operation: getEnclosureList
pub fn call_getEnclosureList(instance: *runtime.Instance, rect: *runtime.Instance, referenceElement: ?*runtime.Instance) anyerror!*runtime.Instance {
    _ = instance;
    _ = rect;
    _ = referenceElement;
    return error.NotImplemented;
}

/// pauseAnimations() (5.8): pause the fragment's timeline; on the
/// outermost svg element only.
pub fn call_pauseAnimations(instance: *runtime.Instance) anyerror!void {
    smil.pauseAnimations(instance);
}

/// struct.html 5.13.2 createSVGAngle(): "a new, detached SVGAngle object
/// whose value is 0 in unspecified units".
pub fn call_createSVGAngle(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAngle.init(instance.ctx.allocator, instance.ctx);
}

/// struct.html 5.13.2 createSVGTransformFromMatrix(matrix): "the same as
/// the createSVGTransformFromMatrix method on SVGTransformList" - a new,
/// detached SVGTransform whose value setMatrix(matrix) gives (coords.html
/// 8.15.2), its TypeError rethrown.
pub fn call_createSVGTransformFromMatrix(instance: *runtime.Instance, matrix: webidl.Opt(dictionaries.DOMMatrix2DInit)) anyerror!*runtime.Instance {
    const value = try dom.svg_values.transformFromMatrixInit(if (matrix.was_passed) matrix.value else dictionaries.DOMMatrix2DInit{});
    return interfaces.SVGTransform.initWith(instance.ctx.allocator, instance.ctx, .{ .transform = value });
}

/// Operation: forceRedraw
pub fn call_forceRedraw(instance: *runtime.Instance) anyerror!void {
    _ = instance;
    return error.NotImplemented;
}

/// Operation: unsuspendRedrawAll
pub fn call_unsuspendRedrawAll(instance: *runtime.Instance) anyerror!void {
    _ = instance;
    return error.NotImplemented;
}

/// struct.html 5.13.2 createSVGMatrix(): a new, detached SVGMatrix, the
/// identity matrix (ruling svgtyped1-2: SVG's own SVGMatrix,
/// w3c/svgwg#1143).
pub fn call_createSVGMatrix(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGMatrix.init(instance.ctx.allocator, instance.ctx);
}

/// getCurrentTime() (5.8): 0 before the timeline began, else its time in
/// seconds.
pub fn call_getCurrentTime(instance: *runtime.Instance) anyerror!f32 {
    return smil.svgCurrentTime(instance);
}

/// Operation: checkIntersection
pub fn call_checkIntersection(instance: *runtime.Instance, element: *runtime.Instance, rect: *runtime.Instance) anyerror!bool {
    _ = instance;
    _ = element;
    _ = rect;
    return error.NotImplemented;
}

/// Operation: checkEnclosure
pub fn call_checkEnclosure(instance: *runtime.Instance, element: *runtime.Instance, rect: *runtime.Instance) anyerror!bool {
    _ = instance;
    _ = element;
    _ = rect;
    return error.NotImplemented;
}

/// unpauseAnimations() (5.8): unpause the fragment's timeline; on the
/// outermost svg element only.
pub fn call_unpauseAnimations(instance: *runtime.Instance) anyerror!void {
    smil.unpauseAnimations(instance);
}

/// Operation: createSVGRect
pub fn call_createSVGRect(instance: *runtime.Instance) anyerror!*runtime.Instance {
    // struct.html 5.13.2: a new, detached SVGRect whose x, y, width and
    // height are all 0 (ruling svgtyped1-2: SVG's own SVGRect,
    // w3c/svgwg#1143).
    return interfaces.SVGRect.init(instance.ctx.allocator, instance.ctx);
}

/// struct.html 5.13.2 createSVGTransform(): "a new, detached SVGTransform
/// object whose value is matrix(1, 0, 0, 1, 0, 0)".
pub fn call_createSVGTransform(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGTransform.init(instance.ctx.allocator, instance.ctx);
}

/// struct.html 5.13.2 createSVGNumber(): "a new, detached SVGNumber object
/// whose value is 0".
pub fn call_createSVGNumber(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGNumber.init(instance.ctx.allocator, instance.ctx);
}

/// Operation: deselectAll
pub fn call_deselectAll(instance: *runtime.Instance) anyerror!void {
    _ = instance;
    return error.NotImplemented;
}
