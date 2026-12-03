
## 10.1. Introduction and definitions

[basic shape]\
shape\
[shape elements]
: A graphics element that is defined by some combination of straight
 lines and curves. Specifically:
 ['[`circle`](#elementdef-circle)'],
 ['[`ellipse`](#elementdef-ellipse)'],
 ['[`line`](#elementdef-line)'],
 ['[`path`](paths.html#elementdef-path)'],
 ['[`polygon`](#elementdef-polygon)'],
 ['[`polyline`](#elementdef-polyline)'] and
 ['[`rect`](#elementdef-rect)'].

SVG contains the following set of basic shape elements:

- rectangles (including optional rounded corners), created with the
 ['[`rect`](#elementdef-rect)'] element,
- circles, created with the
 ['[`circle`](#elementdef-circle)'] element,
- ellipses, created with the
 ['[`ellipse`](#elementdef-ellipse)'] element,
- straight lines, created with the
 ['[`line`](#elementdef-line)'] element,
- polylines, created with the
 ['[`polyline`](#elementdef-polyline)'] element, and
- polygons, created with the
 ['[`polygon`](#elementdef-polygon)'] element

Mathematically, these shape elements are equivalent to a
['[`path`](paths.html#elementdef-path)'] element that would construct the
same shape. The basic shapes may be stroked, filled and used as clip
paths. All of the properties available for
['[`path`](paths.html#elementdef-path)'] elements also apply to the basic
shapes.

The [equivalent
path](paths.html#TermEquivalentPath) and algorithm to compute the stroke for each shape are
defined in the shape sections below.

The [equivalent
paths](paths.html#TermEquivalentPath) of
['[`rect`](#elementdef-rect)'],
['[`circle`](#elementdef-circle)'] and
['[`ellipse`](#elementdef-ellipse)'] below each end with a
[closepath](paths.html#PathDataClosePathCommand) that draws a line of
zero length, because the command before it already ends at the [initial
point](paths.html#TermInitialPoint). A zero-length line does not change how the shape is
filled or stroked. It can affect where [vertex
markers](painting.html#TermVertexMarker) go, but markers on these elements are placed by the
rules in [Vertex markers](painting.html#VertexMarkerProperties), not by
counting the commands listed for each shape.

## [10.2. ][The ['rect'] element]
The ['[`rect`](#elementdef-rect)'] element defines a rectangle which
is axis-aligned with the current [user coordinate
system](https://drafts.csswg.org/css-transforms/#user-coordinate-system).
Rounded rectangles can be achieved by setting non-zero values for the
[rx](geometry.html#RxProperty) and
[ry](geometry.html#RyProperty) geometric properties.

::: element-summary-name
['[`rect`]']

Categories:
: [Graphics element](struct.html#TermGraphicsElement), [renderable
 element](render.html#TermRenderableElement), [shape
 element](#TermShapeElement)

Content model:
: Any number of the following elements, in any order:
 - [animation
 elements](https://w3c.github.io/svgwg/specs/animations/#TermAnimationElement)[
 ---
 ['[animate](https://w3c.github.io/svgwg/specs/animations/#AnimateElement)'],
 ['[animateMotion](https://w3c.github.io/svgwg/specs/animations/#AnimateMotionElement)'],
 ['[animateTransform](https://w3c.github.io/svgwg/specs/animations/#AnimateTransformElement)'],
 ['[set](https://w3c.github.io/svgwg/specs/animations/#SetElement)']]
 - [descriptive
 elements](struct.html#TermDescriptiveElement)[ ---
 ['[`desc`](struct.html#elementdef-desc)'],
 ['[`title`](struct.html#elementdef-title)'],
 ['[`metadata`](struct.html#elementdef-metadata)']]
 - [paint server
 elements](painting.html#TermPaintServerElement)[ ---
 ['[`linearGradient`](pservers.html#elementdef-linearGradient)'],
 ['[`radialGradient`](pservers.html#elementdef-radialGradient)'],
 ['[`pattern`](pservers.html#elementdef-pattern)']]

 [[clipPath](https://drafts.csswg.org/css-masking-1/#ClipPathElement)],
 [[`marker`](painting.html#elementdef-marker)],
 [[mask](https://drafts.csswg.org/css-masking-1/#MaskElement)],
 [[`script`](interact.html#elementdef-script)],
 [[`style`](styling.html#elementdef-style)]

Attributes:

: - [aria
 attributes](struct.html#TermARIAAttribute)[ ---
 ['[aria-activedescendant](https://www.w3.org/TR/wai-aria-1.1/#aria-activedescendant)'],
 ['[aria-atomic](https://www.w3.org/TR/wai-aria-1.1/#aria-atomic)'],
 ['[aria-autocomplete](https://www.w3.org/TR/wai-aria-1.1/#aria-autocomplete)'],
 ['[aria-busy](https://www.w3.org/TR/wai-aria-1.1/#aria-busy)'],
 ['[aria-checked](https://www.w3.org/TR/wai-aria-1.1/#aria-checked)'],
 ['[aria-colcount](https://www.w3.org/TR/wai-aria-1.1/#aria-colcount)'],
 ['[aria-colindex](https://www.w3.org/TR/wai-aria-1.1/#aria-colindex)'],
 ['[aria-colspan](https://www.w3.org/TR/wai-aria-1.1/#aria-colspan)'],
 ['[aria-controls](https://www.w3.org/TR/wai-aria-1.1/#aria-controls)'],
 ['[aria-current](https://www.w3.org/TR/wai-aria-1.1/#aria-current)'],
 ['[aria-describedby](https://www.w3.org/TR/wai-aria-1.1/#aria-describedby)'],
 ['[aria-details](https://www.w3.org/TR/wai-aria-1.1/#aria-details)'],
 ['[aria-disabled](https://www.w3.org/TR/wai-aria-1.1/#aria-disabled)'],
 ['[aria-dropeffect](https://www.w3.org/TR/wai-aria-1.1/#aria-dropeffect)'],
 ['[aria-errormessage](https://www.w3.org/TR/wai-aria-1.1/#aria-errormessage)'],
 ['[aria-expanded](https://www.w3.org/TR/wai-aria-1.1/#aria-expanded)'],
 ['[aria-flowto](https://www.w3.org/TR/wai-aria-1.1/#aria-flowto)'],
 ['[aria-grabbed](https://www.w3.org/TR/wai-aria-1.1/#aria-grabbed)'],
 ['[aria-haspopup](https://www.w3.org/TR/wai-aria-1.1/#aria-haspopup)'],
 ['[aria-hidden](https://www.w3.org/TR/wai-aria-1.1/#aria-hidden)'],
 ['[aria-invalid](https://www.w3.org/TR/wai-aria-1.1/#aria-invalid)'],
 ['[aria-keyshortcuts](https://www.w3.org/TR/wai-aria-1.1/#aria-keyshortcuts)'],
 ['[aria-label](https://www.w3.org/TR/wai-aria-1.1/#aria-label)'],
 ['[aria-labelledby](https://www.w3.org/TR/wai-aria-1.1/#aria-labelledby)'],
 ['[aria-level](https://www.w3.org/TR/wai-aria-1.1/#aria-level)'],
 ['[aria-live](https://www.w3.org/TR/wai-aria-1.1/#aria-live)'],
 ['[aria-modal](https://www.w3.org/TR/wai-aria-1.1/#aria-modal)'],
 ['[aria-multiline](https://www.w3.org/TR/wai-aria-1.1/#aria-multiline)'],
 ['[aria-multiselectable](https://www.w3.org/TR/wai-aria-1.1/#aria-multiselectable)'],
 ['[aria-orientation](https://www.w3.org/TR/wai-aria-1.1/#aria-orientation)'],
 ['[aria-owns](https://www.w3.org/TR/wai-aria-1.1/#aria-owns)'],
 ['[aria-placeholder](https://www.w3.org/TR/wai-aria-1.1/#aria-placeholder)'],
 ['[aria-posinset](https://www.w3.org/TR/wai-aria-1.1/#aria-posinset)'],
 ['[aria-pressed](https://www.w3.org/TR/wai-aria-1.1/#aria-pressed)'],
 ['[aria-readonly](https://www.w3.org/TR/wai-aria-1.1/#aria-readonly)'],
 ['[aria-relevant](https://www.w3.org/TR/wai-aria-1.1/#aria-relevant)'],
 ['[aria-required](https://www.w3.org/TR/wai-aria-1.1/#aria-required)'],
 ['[aria-roledescription](https://www.w3.org/TR/wai-aria-1.1/#aria-roledescription)'],
 ['[aria-rowcount](https://www.w3.org/TR/wai-aria-1.1/#aria-rowcount)'],
 ['[aria-rowindex](https://www.w3.org/TR/wai-aria-1.1/#aria-rowindex)'],
 ['[aria-rowspan](https://www.w3.org/TR/wai-aria-1.1/#aria-rowspan)'],
 ['[aria-selected](https://www.w3.org/TR/wai-aria-1.1/#aria-selected)'],
 ['[aria-setsize](https://www.w3.org/TR/wai-aria-1.1/#aria-setsize)'],
 ['[aria-sort](https://www.w3.org/TR/wai-aria-1.1/#aria-sort)'],
 ['[aria-valuemax](https://www.w3.org/TR/wai-aria-1.1/#aria-valuemax)'],
 ['[aria-valuemin](https://www.w3.org/TR/wai-aria-1.1/#aria-valuemin)'],
 ['[aria-valuenow](https://www.w3.org/TR/wai-aria-1.1/#aria-valuenow)'],
 ['[aria-valuetext](https://www.w3.org/TR/wai-aria-1.1/#aria-valuetext)'],
 ['[`role`](struct.html#RoleAttribute)']]
 - [conditional processing
 attributes](struct.html#TermConditionalProcessingAttribute)[ ---
 ['[requiredExtensions](struct.html#RequiredExtensionsAttribute)'],
 ['[systemLanguage](struct.html#SystemLanguageAttribute)']]
 - [core
 attributes](struct.html#TermCoreAttribute)[ ---
 ['[`id`](struct.html#IDAttribute)'],
 ['[`tabindex`](struct.html#SVGElementTabindexAttribute)'],
 ['[`autofocus`](struct.html#SVGElementAutofocusAttribute)'],
 ['[`lang`](struct.html#LangAttribute)'],
 ['[`xml:space`](struct.html#XMLSpaceAttribute)'],
 ['[`class`](styling.html#ClassAttribute)'],
 ['[`style`](styling.html#StyleAttribute)']]
 - [global event
 attributes](https://html.spec.whatwg.org/multipage/webappapis.html#globaleventhandlers)[
 ---
 ['[oncancel](interact.html#EventAttributes)'],
 ['[oncanplay](interact.html#EventAttributes)'],
 ['[oncanplaythrough](interact.html#EventAttributes)'],
 ['[onchange](interact.html#EventAttributes)'],
 ['[onclick](interact.html#EventAttributes)'],
 ['[onclose](interact.html#EventAttributes)'],
 ['[oncopy](interact.html#EventAttributes)'],
 ['[oncuechange](interact.html#EventAttributes)'],
 ['[oncut](interact.html#EventAttributes)'],
 ['[ondblclick](interact.html#EventAttributes)'],
 ['[ondrag](interact.html#EventAttributes)'],
 ['[ondragend](interact.html#EventAttributes)'],
 ['[ondragenter](interact.html#EventAttributes)'],
 ['[ondragexit](interact.html#EventAttributes)'],
 ['[ondragleave](interact.html#EventAttributes)'],
 ['[ondragover](interact.html#EventAttributes)'],
 ['[ondragstart](interact.html#EventAttributes)'],
 ['[ondrop](interact.html#EventAttributes)'],
 ['[ondurationchange](interact.html#EventAttributes)'],
 ['[onemptied](interact.html#EventAttributes)'],
 ['[onended](interact.html#EventAttributes)'],
 ['[onerror](interact.html#EventAttributes)'],
 ['[onfocus](interact.html#EventAttributes)'],
 ['[oninput](interact.html#EventAttributes)'],
 ['[oninvalid](interact.html#EventAttributes)'],
 ['[onkeydown](interact.html#EventAttributes)'],
 ['[onkeypress](interact.html#EventAttributes)'],
 ['[onkeyup](interact.html#EventAttributes)'],
 ['[onload](interact.html#EventAttributes)'],
 ['[onloadeddata](interact.html#EventAttributes)'],
 ['[onloadedmetadata](interact.html#EventAttributes)'],
 ['[onloadstart](interact.html#EventAttributes)'],
 ['[onmousedown](interact.html#EventAttributes)'],
 ['[onmouseenter](interact.html#EventAttributes)'],
 ['[onmouseleave](interact.html#EventAttributes)'],
 ['[onmousemove](interact.html#EventAttributes)'],
 ['[onmouseout](interact.html#EventAttributes)'],
 ['[onmouseover](interact.html#EventAttributes)'],
 ['[onmouseup](interact.html#EventAttributes)'],
 ['[onpaste](interact.html#EventAttributes)'],
 ['[onpause](interact.html#EventAttributes)'],
 ['[onplay](interact.html#EventAttributes)'],
 ['[onplaying](interact.html#EventAttributes)'],
 ['[onprogress](interact.html#EventAttributes)'],
 ['[onratechange](interact.html#EventAttributes)'],
 ['[onreset](interact.html#EventAttributes)'],
 ['[onresize](interact.html#EventAttributes)'],
 ['[onscroll](interact.html#EventAttributes)'],
 ['[onseeked](interact.html#EventAttributes)'],
 ['[onseeking](interact.html#EventAttributes)'],
 ['[onselect](interact.html#EventAttributes)'],
 ['[onshow](interact.html#EventAttributes)'],
 ['[onstalled](interact.html#EventAttributes)'],
 ['[onsubmit](interact.html#EventAttributes)'],
 ['[onsuspend](interact.html#EventAttributes)'],
 ['[ontimeupdate](interact.html#EventAttributes)'],
 ['[ontoggle](interact.html#EventAttributes)'],
 ['[onvolumechange](interact.html#EventAttributes)'],
 ['[onwaiting](interact.html#EventAttributes)'],
 ['[onwheel](interact.html#EventAttributes)']]
 - [presentation
 attributes](styling.html#TermPresentationAttribute)[ --- ]
 - ['[pathLength](paths.html#PathLengthAttribute)']

Geometry properties:

: - [x](geometry.html#XProperty)
 - [y](geometry.html#YProperty)
 - [width](geometry.html#Sizing)
 - [height](geometry.html#Sizing)
 - [rx](geometry.html#RxProperty)
 - [ry](geometry.html#RyProperty)

DOM Interfaces:

: - [`SVGRectElement`](#svgrectelement)

The [x](geometry.html#XProperty) and
[y](geometry.html#YProperty) coordinates refer to the left and top edges of the
rectangle, in the current user coordinate system.

The [width](geometry.html#Sizing) and
[height](geometry.html#Sizing) properties define the overall
width and height of the rectangle. A negative value for either property
is [invalid](types.html#TermInvalidValue) and must be
[ignored](https://drafts.csswg.org/css-syntax/#css-ignored). A computed
value of zero for either dimension disables rendering of the element.

For rounded rectangles, the computed values of the
[rx](geometry.html#RxProperty) and
[ry](geometry.html#RyProperty) properties define the x- and y-axis radii of
elliptical arcs used to round off the corners of the rectangle. The arc
are always symmetrical along both horizontal and vertical axis; to
create a rectangle with uneven corner rounding, define the shape
explicitly with a
['[`path`](paths.html#elementdef-path)']. A negative value for either
property is
[invalid](types.html#TermInvalidValue) and must be
[ignored](https://drafts.csswg.org/css-syntax/#css-ignored). A computed
value of zero for either dimension, or a computed value of `auto` for
*both* dimensions, results in a rectangle without corner rounding.

The used values for the x- and y-axis rounded corner radii may be
determined implicitly from the other dimension (using the `auto` value),
and are also subject to clamping so that the lengths of the straight
segments of the rectangle are never negative. The used values for
[rx](geometry.html#RxProperty) and
[ry](geometry.html#RyProperty) are determined from the computed values by
following these steps in order:

1. If both [rx](geometry.html#RxProperty) and
 [ry](geometry.html#RyProperty) have a computed value of `auto` (since `auto`
 is the initial value for both properties, this will also occur if
 neither are specified by the author or if all author-supplied values
 are invalid), then the used value of both
 [rx](geometry.html#RxProperty) and
 [ry](geometry.html#RyProperty) is 0. (This will result in square corners.)
2. Otherwise, convert specified values to absolute values as follows:
 1. If [rx](geometry.html#RxProperty) is set to a length value or a
 percentage, but
 [ry](geometry.html#RyProperty) is `auto`, calculate an absolute
 length equivalent for
 [rx](geometry.html#RxProperty), resolving percentages against
 the used [width](geometry.html#Sizing) of the
 rectangle; the absolute value for
 [ry](geometry.html#RyProperty) is the same.
 2. If [ry](geometry.html#RyProperty) is set to a length value or a
 percentage, but
 [rx](geometry.html#RxProperty) is `auto`, calculate the
 absolute length equivalent for
 [ry](geometry.html#RyProperty), resolving percentages against
 the used [height](geometry.html#Sizing) of the
 rectangle; the absolute value for
 [rx](geometry.html#RxProperty) is the same.
 3. If both [rx](geometry.html#RxProperty) and
 [ry](geometry.html#RyProperty) were set to lengths or
 percentages, absolute values are generated individually,
 resolving [rx](geometry.html#RxProperty) percentages against the
 used [width](geometry.html#Sizing), and resolving
 [ry](geometry.html#RyProperty) percentages against the used
 [height](geometry.html#Sizing).
3. Finally, apply clamping to generate the used values:
 1. If the absolute
 [rx](geometry.html#RxProperty) (after the above steps) is
 greater than half of the used
 [width](geometry.html#Sizing), then the used value of
 [rx](geometry.html#RxProperty) is half of the used
 [width](geometry.html#Sizing).
 2. If the absolute
 [ry](geometry.html#RyProperty) (after the above steps) is
 greater than half of the used
 [height](geometry.html#Sizing), then the used value
 of [ry](geometry.html#RyProperty) is half of the used
 [height](geometry.html#Sizing).
 3. Otherwise, the used values of
 [rx](geometry.html#RxProperty) and
 [ry](geometry.html#RyProperty) are the absolute values computed
 previously.

Mathematically, a
['[`rect`](#elementdef-rect)'] element is mapped to an equivalent
['[`path`](paths.html#elementdef-path)'] element as follows, after
generating absolute used values `x`, `y`,
`width`, `height`, `rx`, and
`rx` in user units for the user coordinate system, for each
of the equivalent geometric properties following the rules specified
above and in [Units](coords.html#Units):

1. perform an absolute [moveto](paths.html#PathDataMovetoCommands)
 operation to location (`x+rx`,`y`);
2. perform an absolute horizontal
 [lineto](paths.html#PathDataLinetoCommands) with parameter
 `x+width-rx`;
3. *if* both `rx` and `ry` are greater than zero,
 perform an absolute [elliptical
 arc](paths.html#PathDataEllipticalArcCommands) operation to
 coordinate (`x+width`,`y+ry`), where
 `rx` and `ry` are used as the equivalent
 parameters to the [elliptical
 arc](paths.html#PathDataEllipticalArcCommands) command, the
 `x-axis-rotation` and `large-arc-flag` are set
 to zero, the `sweep-flag` is set to one;
4. perform an absolute vertical
 [lineto](paths.html#PathDataLinetoCommands) parameter
 `y+height-ry`;
5. *if* both `rx` and `ry` are greater than zero,
 perform an absolute [elliptical
 arc](paths.html#PathDataEllipticalArcCommands) operation to
 coordinate (`x+width-rx`,`y+height`), using
 the same parameters as previously;
6. perform an absolute horizontal
 [lineto](paths.html#PathDataLinetoCommands) parameter
 `x+rx`;
7. *if* both `rx` and `ry` are greater than zero,
 perform an absolute [elliptical
 arc](paths.html#PathDataEllipticalArcCommands) operation to
 coordinate (`x`,`y+height-ry`), using the same
 parameters as previously;
8. perform an absolute vertical
 [lineto](paths.html#PathDataLinetoCommands) parameter
 `y+ry`
9. *if* both `rx` and `ry` are greater than zero,
 perform an absolute [elliptical
 arc](paths.html#PathDataEllipticalArcCommands) operation to
 coordinate (`x+rx`,`y`), using the same
 parameters as previously;
10. perform a [closepath](paths.html#PathDataClosePathCommand) command.

Path decomposition resolved during teleconference on [June 3rd,
2013](https://www.w3.org/2013/06/03-svg-minutes.html#item03).

[Example rect01] shows
a rectangle with sharp corners. The
['[`rect`](#elementdef-rect)'] element is filled with yellow and
stroked with navy.

```
<?xml version="1.0" standalone="no"?>
<svg width="12cm" height="4cm" viewBox="0 0 1200 400"
 xmlns="http://www.w3.org/2000/svg" version="1.1">
 <desc>Example rect01 - rectangle with sharp corners</desc>

 <!-- Show outline of viewport using 'rect' element -->
 <rect x="1" y="1" width="1198" height="398"
 fill="none" stroke="blue" stroke-width="2"/>

 <rect x="400" y="100" width="400" height="200"
 fill="yellow" stroke="navy" stroke-width="10" />
</svg>
```

![Example rect01 --- rectangle with sharp
corners](images/shapes/rect01.png)

Example rect01

[View this example as SVG (SVG-enabled browsers
only)](images/shapes/rect01.svg)

[Example rect02] shows
two rounded rectangles. The
[rx](geometry.html#RxProperty) specifies how to round the corners of the
rectangles. Note that since no value has been specified for the
[ry](geometry.html#RyProperty) attribute, the used value will be derived from the
[rx](geometry.html#RxProperty) attribute.

```
<?xml version="1.0" standalone="no"?>
<svg width="12cm" height="4cm" viewBox="0 0 1200 400"
 xmlns="http://www.w3.org/2000/svg" version="1.1">
 <desc>Example rect02 - rounded rectangles</desc>

 <!-- Show outline of viewport using 'rect' element -->
 <rect x="1" y="1" width="1198" height="398"
 fill="none" stroke="blue" stroke-width="2"/>

 <rect x="100" y="100" width="400" height="200" rx="50"
 fill="green" />

 <g transform="translate(700 210) rotate(-30)">
 <rect x="0" y="0" width="400" height="200" rx="50"
 fill="none" stroke="purple" stroke-width="30" />
 </g>
</svg>
```

![Example rect02 --- rounded rectangles expressed in user
coordinates](images/shapes/rect02.png)

Example rect02

[View this example as SVG (SVG-enabled browsers
only)](images/shapes/rect02.svg)

## [10.3. ][The ['circle'] element]
The ['[`circle`](#elementdef-circle)'] element defines a circle based on
a center point and a radius.

::: element-summary-name
['[`circle`]']

Categories:
: [Graphics element](struct.html#TermGraphicsElement), [renderable
 element](render.html#TermRenderableElement), [shape
 element](#TermShapeElement)

Content model:
: Any number of the following elements, in any order:
 - [animation
 elements](https://w3c.github.io/svgwg/specs/animations/#TermAnimationElement)[
 ---
 ['[animate](https://w3c.github.io/svgwg/specs/animations/#AnimateElement)'],
 ['[animateMotion](https://w3c.github.io/svgwg/specs/animations/#AnimateMotionElement)'],
 ['[animateTransform](https://w3c.github.io/svgwg/specs/animations/#AnimateTransformElement)'],
 ['[set](https://w3c.github.io/svgwg/specs/animations/#SetElement)']]
 - [descriptive
 elements](struct.html#TermDescriptiveElement)[ ---
 ['[`desc`](struct.html#elementdef-desc)'],
 ['[`title`](struct.html#elementdef-title)'],
 ['[`metadata`](struct.html#elementdef-metadata)']]
 - [paint server
 elements](painting.html#TermPaintServerElement)[ ---
 ['[`linearGradient`](pservers.html#elementdef-linearGradient)'],
 ['[`radialGradient`](pservers.html#elementdef-radialGradient)'],
 ['[`pattern`](pservers.html#elementdef-pattern)']]

 [[clipPath](https://drafts.csswg.org/css-masking-1/#ClipPathElement)],
 [[`marker`](painting.html#elementdef-marker)],
 [[mask](https://drafts.csswg.org/css-masking-1/#MaskElement)],
 [[`script`](interact.html#elementdef-script)],
 [[`style`](styling.html#elementdef-style)]

Attributes:

: - [aria
 attributes](struct.html#TermARIAAttribute)[ ---
 ['[aria-activedescendant](https://www.w3.org/TR/wai-aria-1.1/#aria-activedescendant)'],
 ['[aria-atomic](https://www.w3.org/TR/wai-aria-1.1/#aria-atomic)'],
 ['[aria-autocomplete](https://www.w3.org/TR/wai-aria-1.1/#aria-autocomplete)'],
 ['[aria-busy](https://www.w3.org/TR/wai-aria-1.1/#aria-busy)'],
 ['[aria-checked](https://www.w3.org/TR/wai-aria-1.1/#aria-checked)'],
 ['[aria-colcount](https://www.w3.org/TR/wai-aria-1.1/#aria-colcount)'],
 ['[aria-colindex](https://www.w3.org/TR/wai-aria-1.1/#aria-colindex)'],
 ['[aria-colspan](https://www.w3.org/TR/wai-aria-1.1/#aria-colspan)'],
 ['[aria-controls](https://www.w3.org/TR/wai-aria-1.1/#aria-controls)'],
 ['[aria-current](https://www.w3.org/TR/wai-aria-1.1/#aria-current)'],
 ['[aria-describedby](https://www.w3.org/TR/wai-aria-1.1/#aria-describedby)'],
 ['[aria-details](https://www.w3.org/TR/wai-aria-1.1/#aria-details)'],
 ['[aria-disabled](https://www.w3.org/TR/wai-aria-1.1/#aria-disabled)'],
 ['[aria-dropeffect](https://www.w3.org/TR/wai-aria-1.1/#aria-dropeffect)'],
 ['[aria-errormessage](https://www.w3.org/TR/wai-aria-1.1/#aria-errormessage)'],
 ['[aria-expanded](https://www.w3.org/TR/wai-aria-1.1/#aria-expanded)'],
 ['[aria-flowto](https://www.w3.org/TR/wai-aria-1.1/#aria-flowto)'],
 ['[aria-grabbed](https://www.w3.org/TR/wai-aria-1.1/#aria-grabbed)'],
 ['[aria-haspopup](https://www.w3.org/TR/wai-aria-1.1/#aria-haspopup)'],
 ['[aria-hidden](https://www.w3.org/TR/wai-aria-1.1/#aria-hidden)'],
 ['[aria-invalid](https://www.w3.org/TR/wai-aria-1.1/#aria-invalid)'],
 ['[aria-keyshortcuts](https://www.w3.org/TR/wai-aria-1.1/#aria-keyshortcuts)'],
 ['[aria-label](https://www.w3.org/TR/wai-aria-1.1/#aria-label)'],
 ['[aria-labelledby](https://www.w3.org/TR/wai-aria-1.1/#aria-labelledby)'],
 ['[aria-level](https://www.w3.org/TR/wai-aria-1.1/#aria-level)'],
 ['[aria-live](https://www.w3.org/TR/wai-aria-1.1/#aria-live)'],
 ['[aria-modal](https://www.w3.org/TR/wai-aria-1.1/#aria-modal)'],
 ['[aria-multiline](https://www.w3.org/TR/wai-aria-1.1/#aria-multiline)'],
 ['[aria-multiselectable](https://www.w3.org/TR/wai-aria-1.1/#aria-multiselectable)'],
 ['[aria-orientation](https://www.w3.org/TR/wai-aria-1.1/#aria-orientation)'],
 ['[aria-owns](https://www.w3.org/TR/wai-aria-1.1/#aria-owns)'],
 ['[aria-placeholder](https://www.w3.org/TR/wai-aria-1.1/#aria-placeholder)'],
 ['[aria-posinset](https://www.w3.org/TR/wai-aria-1.1/#aria-posinset)'],
 ['[aria-pressed](https://www.w3.org/TR/wai-aria-1.1/#aria-pressed)'],
 ['[aria-readonly](https://www.w3.org/TR/wai-aria-1.1/#aria-readonly)'],
 ['[aria-relevant](https://www.w3.org/TR/wai-aria-1.1/#aria-relevant)'],
 ['[aria-required](https://www.w3.org/TR/wai-aria-1.1/#aria-required)'],
 ['[aria-roledescription](https://www.w3.org/TR/wai-aria-1.1/#aria-roledescription)'],
 ['[aria-rowcount](https://www.w3.org/TR/wai-aria-1.1/#aria-rowcount)'],
 ['[aria-rowindex](https://www.w3.org/TR/wai-aria-1.1/#aria-rowindex)'],
 ['[aria-rowspan](https://www.w3.org/TR/wai-aria-1.1/#aria-rowspan)'],
 ['[aria-selected](https://www.w3.org/TR/wai-aria-1.1/#aria-selected)'],
 ['[aria-setsize](https://www.w3.org/TR/wai-aria-1.1/#aria-setsize)'],
 ['[aria-sort](https://www.w3.org/TR/wai-aria-1.1/#aria-sort)'],
 ['[aria-valuemax](https://www.w3.org/TR/wai-aria-1.1/#aria-valuemax)'],
 ['[aria-valuemin](https://www.w3.org/TR/wai-aria-1.1/#aria-valuemin)'],
 ['[aria-valuenow](https://www.w3.org/TR/wai-aria-1.1/#aria-valuenow)'],
 ['[aria-valuetext](https://www.w3.org/TR/wai-aria-1.1/#aria-valuetext)'],
 ['[`role`](struct.html#RoleAttribute)']]
 - [conditional processing
 attributes](struct.html#TermConditionalProcessingAttribute)[ ---
 ['[requiredExtensions](struct.html#RequiredExtensionsAttribute)'],
 ['[systemLanguage](struct.html#SystemLanguageAttribute)']]
 - [core
 attributes](struct.html#TermCoreAttribute)[ ---
 ['[`id`](struct.html#IDAttribute)'],
 ['[`tabindex`](struct.html#SVGElementTabindexAttribute)'],
 ['[`autofocus`](struct.html#SVGElementAutofocusAttribute)'],
 ['[`lang`](struct.html#LangAttribute)'],
 ['[`xml:space`](struct.html#XMLSpaceAttribute)'],
 ['[`class`](styling.html#ClassAttribute)'],
 ['[`style`](styling.html#StyleAttribute)']]
 - [global event
 attributes](https://html.spec.whatwg.org/multipage/webappapis.html#globaleventhandlers)[
 ---
 ['[oncancel](interact.html#EventAttributes)'],
 ['[oncanplay](interact.html#EventAttributes)'],
 ['[oncanplaythrough](interact.html#EventAttributes)'],
 ['[onchange](interact.html#EventAttributes)'],
 ['[onclick](interact.html#EventAttributes)'],
 ['[onclose](interact.html#EventAttributes)'],
 ['[oncopy](interact.html#EventAttributes)'],
 ['[oncuechange](interact.html#EventAttributes)'],
 ['[oncut](interact.html#EventAttributes)'],
 ['[ondblclick](interact.html#EventAttributes)'],
 ['[ondrag](interact.html#EventAttributes)'],
 ['[ondragend](interact.html#EventAttributes)'],
 ['[ondragenter](interact.html#EventAttributes)'],
 ['[ondragexit](interact.html#EventAttributes)'],
 ['[ondragleave](interact.html#EventAttributes)'],
 ['[ondragover](interact.html#EventAttributes)'],
 ['[ondragstart](interact.html#EventAttributes)'],
 ['[ondrop](interact.html#EventAttributes)'],
 ['[ondurationchange](interact.html#EventAttributes)'],
 ['[onemptied](interact.html#EventAttributes)'],
 ['[onended](interact.html#EventAttributes)'],
 ['[onerror](interact.html#EventAttributes)'],
 ['[onfocus](interact.html#EventAttributes)'],
 ['[oninput](interact.html#EventAttributes)'],
 ['[oninvalid](interact.html#EventAttributes)'],
 ['[onkeydown](interact.html#EventAttributes)'],
 ['[onkeypress](interact.html#EventAttributes)'],
 ['[onkeyup](interact.html#EventAttributes)'],
 ['[onload](interact.html#EventAttributes)'],
 ['[onloadeddata](interact.html#EventAttributes)'],
 ['[onloadedmetadata](interact.html#EventAttributes)'],
 ['[onloadstart](interact.html#EventAttributes)'],
 ['[onmousedown](interact.html#EventAttributes)'],
 ['[onmouseenter](interact.html#EventAttributes)'],
 ['[onmouseleave](interact.html#EventAttributes)'],
 ['[onmousemove](interact.html#EventAttributes)'],
 ['[onmouseout](interact.html#EventAttributes)'],
 ['[onmouseover](interact.html#EventAttributes)'],
 ['[onmouseup](interact.html#EventAttributes)'],
 ['[onpaste](interact.html#EventAttributes)'],
 ['[onpause](interact.html#EventAttributes)'],
 ['[onplay](interact.html#EventAttributes)'],
 ['[onplaying](interact.html#EventAttributes)'],
 ['[onprogress](interact.html#EventAttributes)'],
 ['[onratechange](interact.html#EventAttributes)'],
 ['[onreset](interact.html#EventAttributes)'],
 ['[onresize](interact.html#EventAttributes)'],
 ['[onscroll](interact.html#EventAttributes)'],
 ['[onseeked](interact.html#EventAttributes)'],
 ['[onseeking](interact.html#EventAttributes)'],
 ['[onselect](interact.html#EventAttributes)'],
 ['[onshow](interact.html#EventAttributes)'],
 ['[onstalled](interact.html#EventAttributes)'],
 ['[onsubmit](interact.html#EventAttributes)'],
 ['[onsuspend](interact.html#EventAttributes)'],
 ['[ontimeupdate](interact.html#EventAttributes)'],
 ['[ontoggle](interact.html#EventAttributes)'],
 ['[onvolumechange](interact.html#EventAttributes)'],
 ['[onwaiting](interact.html#EventAttributes)'],
 ['[onwheel](interact.html#EventAttributes)']]
 - [presentation
 attributes](styling.html#TermPresentationAttribute)[ --- ]
 - ['[pathLength](paths.html#PathLengthAttribute)']

Geometry properties:

: - [cx](geometry.html#CxProperty)
 - [cy](geometry.html#CyProperty)
 - [r](geometry.html#RProperty)

DOM Interfaces:

: - [`SVGCircleElement`](#svgcircleelement)

The [cx](geometry.html#CxProperty) and
[cy](geometry.html#CyProperty) attributes define the coordinates of the center of
the circle.

The [r](geometry.html#RProperty) attribute defines the radius of the circle. A
negative value is
[invalid](types.html#TermInvalidValue) and must be
[ignored](https://drafts.csswg.org/css-syntax/#css-ignored). A computed
value of zero disables rendering of the element.

Mathematically, a
['[`circle`](#elementdef-circle)'] element is mapped to an equivalent
['[`path`](paths.html#elementdef-path)'] element that consists of four
[elliptical arc](paths.html#PathDataEllipticalArcCommands) segments,
each covering a quarter of the circle. The path begins at the \"3
o'clock\" point on the radius and proceeds in a clock-wise direction
(before any transformations). The `rx` and `ry`
parameters to the arc commands are both equal to the used value of the
[r](geometry.html#RProperty) property, after conversion to local user units,
while the `x-axis-rotation` and the
`large-arc-flag` are set to zero, and the
`sweep-flag` is set to one. The coordinates are computed as
follows, where `cx`, `cy`, and `r` are
the used values of the equivalent properties, converted to user units:

1. A move-to command to the point `cx+r`,`cy`;
2. arc to `cx`,`cy+r`;
3. arc to `cx-r`,`cy`;
4. arc to `cx`,`cy-r`;
5. arc to `cx+r`,`cy`;
6. a [closepath](paths.html#PathDataClosePathCommand) command.

Path decomposition resolved during teleconference on [June 3rd,
2013](https://www.w3.org/2013/06/03-svg-minutes.html#item03).

[Example circle01]
consists of a
['[`circle`](#elementdef-circle)'] element that is filled with red
and stroked with blue.

```
<?xml version="1.0" standalone="no"?>
<svg width="12cm" height="4cm" viewBox="0 0 1200 400"
 xmlns="http://www.w3.org/2000/svg" version="1.1">
 <desc>Example circle01 - circle filled with red and stroked with blue</desc>

 <!-- Show outline of viewport using 'rect' element -->
 <rect x="1" y="1" width="1198" height="398"
 fill="none" stroke="blue" stroke-width="2"/>

 <circle cx="600" cy="200" r="100"
 fill="red" stroke="blue" stroke-width="10" />
</svg>
```

![Example circle01 --- circle filled with red and stroked with
blue](images/shapes/circle01.png)

Example circle01

[View this example as SVG (SVG-enabled browsers
only)](images/shapes/circle01.svg)

## [10.4. ][The ['ellipse'] element]
The ['[`ellipse`](#elementdef-ellipse)'] element defines an ellipse which
is axis-aligned with the current [user coordinate
system](https://drafts.csswg.org/css-transforms/#user-coordinate-system)
based on a center point and two radii.

::: element-summary-name
['[`ellipse`]']

Categories:
: [Graphics element](struct.html#TermGraphicsElement), [renderable
 element](render.html#TermRenderableElement), [shape
 element](#TermShapeElement)

Content model:
: Any number of the following elements, in any order:
 - [animation
 elements](https://w3c.github.io/svgwg/specs/animations/#TermAnimationElement)[
 ---
 ['[animate](https://w3c.github.io/svgwg/specs/animations/#AnimateElement)'],
 ['[animateMotion](https://w3c.github.io/svgwg/specs/animations/#AnimateMotionElement)'],
 ['[animateTransform](https://w3c.github.io/svgwg/specs/animations/#AnimateTransformElement)'],
 ['[set](https://w3c.github.io/svgwg/specs/animations/#SetElement)']]
 - [descriptive
 elements](struct.html#TermDescriptiveElement)[ ---
 ['[`desc`](struct.html#elementdef-desc)'],
 ['[`title`](struct.html#elementdef-title)'],
 ['[`metadata`](struct.html#elementdef-metadata)']]
 - [paint server
 elements](painting.html#TermPaintServerElement)[ ---
 ['[`linearGradient`](pservers.html#elementdef-linearGradient)'],
 ['[`radialGradient`](pservers.html#elementdef-radialGradient)'],
 ['[`pattern`](pservers.html#elementdef-pattern)']]

 [[clipPath](https://drafts.csswg.org/css-masking-1/#ClipPathElement)],
 [[`marker`](painting.html#elementdef-marker)],
 [[mask](https://drafts.csswg.org/css-masking-1/#MaskElement)],
 [[`script`](interact.html#elementdef-script)],
 [[`style`](styling.html#elementdef-style)]

Attributes:

: - [aria
 attributes](struct.html#TermARIAAttribute)[ ---
 ['[aria-activedescendant](https://www.w3.org/TR/wai-aria-1.1/#aria-activedescendant)'],
 ['[aria-atomic](https://www.w3.org/TR/wai-aria-1.1/#aria-atomic)'],
 ['[aria-autocomplete](https://www.w3.org/TR/wai-aria-1.1/#aria-autocomplete)'],
 ['[aria-busy](https://www.w3.org/TR/wai-aria-1.1/#aria-busy)'],
 ['[aria-checked](https://www.w3.org/TR/wai-aria-1.1/#aria-checked)'],
 ['[aria-colcount](https://www.w3.org/TR/wai-aria-1.1/#aria-colcount)'],
 ['[aria-colindex](https://www.w3.org/TR/wai-aria-1.1/#aria-colindex)'],
 ['[aria-colspan](https://www.w3.org/TR/wai-aria-1.1/#aria-colspan)'],
 ['[aria-controls](https://www.w3.org/TR/wai-aria-1.1/#aria-controls)'],
 ['[aria-current](https://www.w3.org/TR/wai-aria-1.1/#aria-current)'],
 ['[aria-describedby](https://www.w3.org/TR/wai-aria-1.1/#aria-describedby)'],
 ['[aria-details](https://www.w3.org/TR/wai-aria-1.1/#aria-details)'],
 ['[aria-disabled](https://www.w3.org/TR/wai-aria-1.1/#aria-disabled)'],
 ['[aria-dropeffect](https://www.w3.org/TR/wai-aria-1.1/#aria-dropeffect)'],
 ['[aria-errormessage](https://www.w3.org/TR/wai-aria-1.1/#aria-errormessage)'],
 ['[aria-expanded](https://www.w3.org/TR/wai-aria-1.1/#aria-expanded)'],
 ['[aria-flowto](https://www.w3.org/TR/wai-aria-1.1/#aria-flowto)'],
 ['[aria-grabbed](https://www.w3.org/TR/wai-aria-1.1/#aria-grabbed)'],
 ['[aria-haspopup](https://www.w3.org/TR/wai-aria-1.1/#aria-haspopup)'],
 ['[aria-hidden](https://www.w3.org/TR/wai-aria-1.1/#aria-hidden)'],
 ['[aria-invalid](https://www.w3.org/TR/wai-aria-1.1/#aria-invalid)'],
 ['[aria-keyshortcuts](https://www.w3.org/TR/wai-aria-1.1/#aria-keyshortcuts)'],
 ['[aria-label](https://www.w3.org/TR/wai-aria-1.1/#aria-label)'],
 ['[aria-labelledby](https://www.w3.org/TR/wai-aria-1.1/#aria-labelledby)'],
 ['[aria-level](https://www.w3.org/TR/wai-aria-1.1/#aria-level)'],
 ['[aria-live](https://www.w3.org/TR/wai-aria-1.1/#aria-live)'],
 ['[aria-modal](https://www.w3.org/TR/wai-aria-1.1/#aria-modal)'],
 ['[aria-multiline](https://www.w3.org/TR/wai-aria-1.1/#aria-multiline)'],
 ['[aria-multiselectable](https://www.w3.org/TR/wai-aria-1.1/#aria-multiselectable)'],
 ['[aria-orientation](https://www.w3.org/TR/wai-aria-1.1/#aria-orientation)'],
 ['[aria-owns](https://www.w3.org/TR/wai-aria-1.1/#aria-owns)'],
 ['[aria-placeholder](https://www.w3.org/TR/wai-aria-1.1/#aria-placeholder)'],
 ['[aria-posinset](https://www.w3.org/TR/wai-aria-1.1/#aria-posinset)'],
 ['[aria-pressed](https://www.w3.org/TR/wai-aria-1.1/#aria-pressed)'],
 ['[aria-readonly](https://www.w3.org/TR/wai-aria-1.1/#aria-readonly)'],
 ['[aria-relevant](https://www.w3.org/TR/wai-aria-1.1/#aria-relevant)'],
 ['[aria-required](https://www.w3.org/TR/wai-aria-1.1/#aria-required)'],
 ['[aria-roledescription](https://www.w3.org/TR/wai-aria-1.1/#aria-roledescription)'],
 ['[aria-rowcount](https://www.w3.org/TR/wai-aria-1.1/#aria-rowcount)'],
 ['[aria-rowindex](https://www.w3.org/TR/wai-aria-1.1/#aria-rowindex)'],
 ['[aria-rowspan](https://www.w3.org/TR/wai-aria-1.1/#aria-rowspan)'],
 ['[aria-selected](https://www.w3.org/TR/wai-aria-1.1/#aria-selected)'],
 ['[aria-setsize](https://www.w3.org/TR/wai-aria-1.1/#aria-setsize)'],
 ['[aria-sort](https://www.w3.org/TR/wai-aria-1.1/#aria-sort)'],
 ['[aria-valuemax](https://www.w3.org/TR/wai-aria-1.1/#aria-valuemax)'],
 ['[aria-valuemin](https://www.w3.org/TR/wai-aria-1.1/#aria-valuemin)'],
 ['[aria-valuenow](https://www.w3.org/TR/wai-aria-1.1/#aria-valuenow)'],
 ['[aria-valuetext](https://www.w3.org/TR/wai-aria-1.1/#aria-valuetext)'],
 ['[`role`](struct.html#RoleAttribute)']]
 - [conditional processing
 attributes](struct.html#TermConditionalProcessingAttribute)[ ---
 ['[requiredExtensions](struct.html#RequiredExtensionsAttribute)'],
 ['[systemLanguage](struct.html#SystemLanguageAttribute)']]
 - [core
 attributes](struct.html#TermCoreAttribute)[ ---
 ['[`id`](struct.html#IDAttribute)'],
 ['[`tabindex`](struct.html#SVGElementTabindexAttribute)'],
 ['[`autofocus`](struct.html#SVGElementAutofocusAttribute)'],
 ['[`lang`](struct.html#LangAttribute)'],
 ['[`xml:space`](struct.html#XMLSpaceAttribute)'],
 ['[`class`](styling.html#ClassAttribute)'],
 ['[`style`](styling.html#StyleAttribute)']]
 - [global event
 attributes](https://html.spec.whatwg.org/multipage/webappapis.html#globaleventhandlers)[
 ---
 ['[oncancel](interact.html#EventAttributes)'],
 ['[oncanplay](interact.html#EventAttributes)'],
 ['[oncanplaythrough](interact.html#EventAttributes)'],
 ['[onchange](interact.html#EventAttributes)'],
 ['[onclick](interact.html#EventAttributes)'],
 ['[onclose](interact.html#EventAttributes)'],
 ['[oncopy](interact.html#EventAttributes)'],
 ['[oncuechange](interact.html#EventAttributes)'],
 ['[oncut](interact.html#EventAttributes)'],
 ['[ondblclick](interact.html#EventAttributes)'],
 ['[ondrag](interact.html#EventAttributes)'],
 ['[ondragend](interact.html#EventAttributes)'],
 ['[ondragenter](interact.html#EventAttributes)'],
 ['[ondragexit](interact.html#EventAttributes)'],
 ['[ondragleave](interact.html#EventAttributes)'],
 ['[ondragover](interact.html#EventAttributes)'],
 ['[ondragstart](interact.html#EventAttributes)'],
 ['[ondrop](interact.html#EventAttributes)'],
 ['[ondurationchange](interact.html#EventAttributes)'],
 ['[onemptied](interact.html#EventAttributes)'],
 ['[onended](interact.html#EventAttributes)'],
 ['[onerror](interact.html#EventAttributes)'],
 ['[onfocus](interact.html#EventAttributes)'],
 ['[oninput](interact.html#EventAttributes)'],
 ['[oninvalid](interact.html#EventAttributes)'],
 ['[onkeydown](interact.html#EventAttributes)'],
 ['[onkeypress](interact.html#EventAttributes)'],
 ['[onkeyup](interact.html#EventAttributes)'],
 ['[onload](interact.html#EventAttributes)'],
 ['[onloadeddata](interact.html#EventAttributes)'],
 ['[onloadedmetadata](interact.html#EventAttributes)'],
 ['[onloadstart](interact.html#EventAttributes)'],
 ['[onmousedown](interact.html#EventAttributes)'],
 ['[onmouseenter](interact.html#EventAttributes)'],
 ['[onmouseleave](interact.html#EventAttributes)'],
 ['[onmousemove](interact.html#EventAttributes)'],
 ['[onmouseout](interact.html#EventAttributes)'],
 ['[onmouseover](interact.html#EventAttributes)'],
 ['[onmouseup](interact.html#EventAttributes)'],
 ['[onpaste](interact.html#EventAttributes)'],
 ['[onpause](interact.html#EventAttributes)'],
 ['[onplay](interact.html#EventAttributes)'],
 ['[onplaying](interact.html#EventAttributes)'],
 ['[onprogress](interact.html#EventAttributes)'],
 ['[onratechange](interact.html#EventAttributes)'],
 ['[onreset](interact.html#EventAttributes)'],
 ['[onresize](interact.html#EventAttributes)'],
 ['[onscroll](interact.html#EventAttributes)'],
 ['[onseeked](interact.html#EventAttributes)'],
 ['[onseeking](interact.html#EventAttributes)'],
 ['[onselect](interact.html#EventAttributes)'],
 ['[onshow](interact.html#EventAttributes)'],
 ['[onstalled](interact.html#EventAttributes)'],
 ['[onsubmit](interact.html#EventAttributes)'],
 ['[onsuspend](interact.html#EventAttributes)'],
 ['[ontimeupdate](interact.html#EventAttributes)'],
 ['[ontoggle](interact.html#EventAttributes)'],
 ['[onvolumechange](interact.html#EventAttributes)'],
 ['[onwaiting](interact.html#EventAttributes)'],
 ['[onwheel](interact.html#EventAttributes)']]
 - [presentation
 attributes](styling.html#TermPresentationAttribute)[ --- ]
 - ['[pathLength](paths.html#PathLengthAttribute)']

Geometry properties:

: - [cx](geometry.html#CxProperty)
 - [cy](geometry.html#CyProperty)
 - [rx](geometry.html#RxProperty)
 - [ry](geometry.html#RyProperty)

DOM Interfaces:

: - [`SVGEllipseElement`](#svgellipseelement)

The [cx](geometry.html#CxProperty) and
[cy](geometry.html#CyProperty) coordinates define the center of the ellipse.

The [rx](geometry.html#RxProperty) and
[ry](geometry.html#RyProperty) properties define the x- and y-axis radii of the
ellipse. A negative value for either property is
[invalid](types.html#TermInvalidValue) and must be
[ignored](https://drafts.csswg.org/css-syntax/#css-ignored). A computed
value of zero for either dimension, or a computed value of `auto` for
*both* dimensions, disables rendering of the element.

An `auto` value for *either*
[rx](geometry.html#RxProperty) or
[ry](geometry.html#RyProperty) is converted to a used value, following the rules
given above for rectangles (but without any clamping based on
[width](geometry.html#Sizing) or
[height](geometry.html#Sizing)). Effectively, an `auto` value
creates a circular shape whose radius is defined by a value expressed
solely in one dimension; this allows for creating a circle with a radius
defined in terms of one of the following:

- a percentage of the coordinate system **width**; that is, a percentage
 value for [rx](geometry.html#RxProperty) and an `auto` value for
 [ry](geometry.html#RyProperty).
- a percentage of the coordinate system **height**; that is, an `auto`
 value for [rx](geometry.html#RxProperty) and a percentage value for
 [ry](geometry.html#RyProperty).

New in SVG 2. The `auto` value for
[rx](geometry.html#RxProperty) and
[ry](geometry.html#RyProperty) was added to allow consistent parsing of these
properties for both ellipses and rectangles. Previously, if either
[rx](geometry.html#RxProperty) or
[ry](geometry.html#RyProperty) was unspecified, the ellipse would not render.

Mathematically, an
['[`ellipse`](#elementdef-ellipse)'] element is mapped to an equivalent
['[`path`](paths.html#elementdef-path)'] element that consists of four
[elliptical arc](paths.html#PathDataEllipticalArcCommands) segments,
each covering a quarter of the ellipse. The path begins at the \"3
o'clock\" point on the radius and proceeds in a clock-wise direction
(before any transformation). The `rx` and `ry`
parameters to the arc commands are the used values of the equivalent
properties after conversion to local user units, while the
`x-axis-rotation` and the `large-arc-flag` are set
to zero, and the `sweep-flag` is set to one. The coordinates
are computed as follows, where `cx`, `cy`,
`rx`, and `ry` are the used values of the
equivalent properties, converted to user units:

1. A move-to command to the point `cx+rx`,`cy`;
2. arc to `cx`,`cy+ry`;
3. arc to `cx-rx`,`cy`;
4. arc to `cx`,`cy-ry`;
5. arc to `cx+rx`,`cy`;
6. a [closepath](paths.html#PathDataClosePathCommand) command.

Path decomposition resolved during teleconference on [June 3rd,
2013](https://www.w3.org/2013/06/03-svg-minutes.html#item03).

[Example ellipse01] below specifies the coordinates of the
two ellipses in the user coordinate system established by the
['[viewBox](coords.html#ViewBoxAttribute)']
attribute on the
['[`svg`](struct.html#elementdef-svg)'] element and the
[transform](coords.html#TransformProperty) property on the
['[`g`](struct.html#elementdef-g)'] and
['[`ellipse`](#elementdef-ellipse)'] elements. Both ellipses use the
default values of zero for the
[cx](geometry.html#CxProperty) and
[cy](geometry.html#CyProperty) attributes (the center of the ellipse). The second
ellipse is rotated.

```
<?xml version="1.0" standalone="no"?>
<svg width="12cm" height="4cm" viewBox="0 0 1200 400"
 xmlns="http://www.w3.org/2000/svg" version="1.1">
 <desc>Example ellipse01 - examples of ellipses</desc>

 <!-- Show outline of viewport using 'rect' element -->
 <rect x="1" y="1" width="1198" height="398"
 fill="none" stroke="blue" stroke-width="2" />

 <g transform="translate(300 200)">
 <ellipse rx="250" ry="100"
 fill="red" />
 </g>

 <ellipse transform="translate(900 200) rotate(-30)"
 rx="250" ry="100"
 fill="none" stroke="blue" stroke-width="20" />

</svg>
```

![Example ellipse01 --- ellipses expressed in user
coordinates](images/shapes/ellipse01.png)

Example ellipse01

[View this example as SVG (SVG-enabled browsers
only)](images/shapes/ellipse01.svg)

## [10.5. ][The ['line'] element]
The ['[`line`](#elementdef-line)'] element defines a line segment
that starts at one point and ends at another.

::: element-summary-name
['[`line`]']

Categories:
: [Graphics element](struct.html#TermGraphicsElement), [renderable
 element](render.html#TermRenderableElement), [shape
 element](#TermShapeElement)

Content model:
: Any number of the following elements, in any order:
 - [animation
 elements](https://w3c.github.io/svgwg/specs/animations/#TermAnimationElement)[
 ---
 ['[animate](https://w3c.github.io/svgwg/specs/animations/#AnimateElement)'],
 ['[animateMotion](https://w3c.github.io/svgwg/specs/animations/#AnimateMotionElement)'],
 ['[animateTransform](https://w3c.github.io/svgwg/specs/animations/#AnimateTransformElement)'],
 ['[set](https://w3c.github.io/svgwg/specs/animations/#SetElement)']]
 - [descriptive
 elements](struct.html#TermDescriptiveElement)[ ---
 ['[`desc`](struct.html#elementdef-desc)'],
 ['[`title`](struct.html#elementdef-title)'],
 ['[`metadata`](struct.html#elementdef-metadata)']]
 - [paint server
 elements](painting.html#TermPaintServerElement)[ ---
 ['[`linearGradient`](pservers.html#elementdef-linearGradient)'],
 ['[`radialGradient`](pservers.html#elementdef-radialGradient)'],
 ['[`pattern`](pservers.html#elementdef-pattern)']]

 [[clipPath](https://drafts.csswg.org/css-masking-1/#ClipPathElement)],
 [[`marker`](painting.html#elementdef-marker)],
 [[mask](https://drafts.csswg.org/css-masking-1/#MaskElement)],
 [[`script`](interact.html#elementdef-script)],
 [[`style`](styling.html#elementdef-style)]

Attributes:

: - [aria
 attributes](struct.html#TermARIAAttribute)[ ---
 ['[aria-activedescendant](https://www.w3.org/TR/wai-aria-1.1/#aria-activedescendant)'],
 ['[aria-atomic](https://www.w3.org/TR/wai-aria-1.1/#aria-atomic)'],
 ['[aria-autocomplete](https://www.w3.org/TR/wai-aria-1.1/#aria-autocomplete)'],
 ['[aria-busy](https://www.w3.org/TR/wai-aria-1.1/#aria-busy)'],
 ['[aria-checked](https://www.w3.org/TR/wai-aria-1.1/#aria-checked)'],
 ['[aria-colcount](https://www.w3.org/TR/wai-aria-1.1/#aria-colcount)'],
 ['[aria-colindex](https://www.w3.org/TR/wai-aria-1.1/#aria-colindex)'],
 ['[aria-colspan](https://www.w3.org/TR/wai-aria-1.1/#aria-colspan)'],
 ['[aria-controls](https://www.w3.org/TR/wai-aria-1.1/#aria-controls)'],
 ['[aria-current](https://www.w3.org/TR/wai-aria-1.1/#aria-current)'],
 ['[aria-describedby](https://www.w3.org/TR/wai-aria-1.1/#aria-describedby)'],
 ['[aria-details](https://www.w3.org/TR/wai-aria-1.1/#aria-details)'],
 ['[aria-disabled](https://www.w3.org/TR/wai-aria-1.1/#aria-disabled)'],
 ['[aria-dropeffect](https://www.w3.org/TR/wai-aria-1.1/#aria-dropeffect)'],
 ['[aria-errormessage](https://www.w3.org/TR/wai-aria-1.1/#aria-errormessage)'],
 ['[aria-expanded](https://www.w3.org/TR/wai-aria-1.1/#aria-expanded)'],
 ['[aria-flowto](https://www.w3.org/TR/wai-aria-1.1/#aria-flowto)'],
 ['[aria-grabbed](https://www.w3.org/TR/wai-aria-1.1/#aria-grabbed)'],
 ['[aria-haspopup](https://www.w3.org/TR/wai-aria-1.1/#aria-haspopup)'],
 ['[aria-hidden](https://www.w3.org/TR/wai-aria-1.1/#aria-hidden)'],
 ['[aria-invalid](https://www.w3.org/TR/wai-aria-1.1/#aria-invalid)'],
 ['[aria-keyshortcuts](https://www.w3.org/TR/wai-aria-1.1/#aria-keyshortcuts)'],
 ['[aria-label](https://www.w3.org/TR/wai-aria-1.1/#aria-label)'],
 ['[aria-labelledby](https://www.w3.org/TR/wai-aria-1.1/#aria-labelledby)'],
 ['[aria-level](https://www.w3.org/TR/wai-aria-1.1/#aria-level)'],
 ['[aria-live](https://www.w3.org/TR/wai-aria-1.1/#aria-live)'],
 ['[aria-modal](https://www.w3.org/TR/wai-aria-1.1/#aria-modal)'],
 ['[aria-multiline](https://www.w3.org/TR/wai-aria-1.1/#aria-multiline)'],
 ['[aria-multiselectable](https://www.w3.org/TR/wai-aria-1.1/#aria-multiselectable)'],
 ['[aria-orientation](https://www.w3.org/TR/wai-aria-1.1/#aria-orientation)'],
 ['[aria-owns](https://www.w3.org/TR/wai-aria-1.1/#aria-owns)'],
 ['[aria-placeholder](https://www.w3.org/TR/wai-aria-1.1/#aria-placeholder)'],
 ['[aria-posinset](https://www.w3.org/TR/wai-aria-1.1/#aria-posinset)'],
 ['[aria-pressed](https://www.w3.org/TR/wai-aria-1.1/#aria-pressed)'],
 ['[aria-readonly](https://www.w3.org/TR/wai-aria-1.1/#aria-readonly)'],
 ['[aria-relevant](https://www.w3.org/TR/wai-aria-1.1/#aria-relevant)'],
 ['[aria-required](https://www.w3.org/TR/wai-aria-1.1/#aria-required)'],
 ['[aria-roledescription](https://www.w3.org/TR/wai-aria-1.1/#aria-roledescription)'],
 ['[aria-rowcount](https://www.w3.org/TR/wai-aria-1.1/#aria-rowcount)'],
 ['[aria-rowindex](https://www.w3.org/TR/wai-aria-1.1/#aria-rowindex)'],
 ['[aria-rowspan](https://www.w3.org/TR/wai-aria-1.1/#aria-rowspan)'],
 ['[aria-selected](https://www.w3.org/TR/wai-aria-1.1/#aria-selected)'],
 ['[aria-setsize](https://www.w3.org/TR/wai-aria-1.1/#aria-setsize)'],
 ['[aria-sort](https://www.w3.org/TR/wai-aria-1.1/#aria-sort)'],
 ['[aria-valuemax](https://www.w3.org/TR/wai-aria-1.1/#aria-valuemax)'],
 ['[aria-valuemin](https://www.w3.org/TR/wai-aria-1.1/#aria-valuemin)'],
 ['[aria-valuenow](https://www.w3.org/TR/wai-aria-1.1/#aria-valuenow)'],
 ['[aria-valuetext](https://www.w3.org/TR/wai-aria-1.1/#aria-valuetext)'],
 ['[`role`](struct.html#RoleAttribute)']]
 - [conditional processing
 attributes](struct.html#TermConditionalProcessingAttribute)[ ---
 ['[requiredExtensions](struct.html#RequiredExtensionsAttribute)'],
 ['[systemLanguage](struct.html#SystemLanguageAttribute)']]
 - [core
 attributes](struct.html#TermCoreAttribute)[ ---
 ['[`id`](struct.html#IDAttribute)'],
 ['[`tabindex`](struct.html#SVGElementTabindexAttribute)'],
 ['[`autofocus`](struct.html#SVGElementAutofocusAttribute)'],
 ['[`lang`](struct.html#LangAttribute)'],
 ['[`xml:space`](struct.html#XMLSpaceAttribute)'],
 ['[`class`](styling.html#ClassAttribute)'],
 ['[`style`](styling.html#StyleAttribute)']]
 - [global event
 attributes](https://html.spec.whatwg.org/multipage/webappapis.html#globaleventhandlers)[
 ---
 ['[oncancel](interact.html#EventAttributes)'],
 ['[oncanplay](interact.html#EventAttributes)'],
 ['[oncanplaythrough](interact.html#EventAttributes)'],
 ['[onchange](interact.html#EventAttributes)'],
 ['[onclick](interact.html#EventAttributes)'],
 ['[onclose](interact.html#EventAttributes)'],
 ['[oncopy](interact.html#EventAttributes)'],
 ['[oncuechange](interact.html#EventAttributes)'],
 ['[oncut](interact.html#EventAttributes)'],
 ['[ondblclick](interact.html#EventAttributes)'],
 ['[ondrag](interact.html#EventAttributes)'],
 ['[ondragend](interact.html#EventAttributes)'],
 ['[ondragenter](interact.html#EventAttributes)'],
 ['[ondragexit](interact.html#EventAttributes)'],
 ['[ondragleave](interact.html#EventAttributes)'],
 ['[ondragover](interact.html#EventAttributes)'],
 ['[ondragstart](interact.html#EventAttributes)'],
 ['[ondrop](interact.html#EventAttributes)'],
 ['[ondurationchange](interact.html#EventAttributes)'],
 ['[onemptied](interact.html#EventAttributes)'],
 ['[onended](interact.html#EventAttributes)'],
 ['[onerror](interact.html#EventAttributes)'],
 ['[onfocus](interact.html#EventAttributes)'],
 ['[oninput](interact.html#EventAttributes)'],
 ['[oninvalid](interact.html#EventAttributes)'],
 ['[onkeydown](interact.html#EventAttributes)'],
 ['[onkeypress](interact.html#EventAttributes)'],
 ['[onkeyup](interact.html#EventAttributes)'],
 ['[onload](interact.html#EventAttributes)'],
 ['[onloadeddata](interact.html#EventAttributes)'],
 ['[onloadedmetadata](interact.html#EventAttributes)'],
 ['[onloadstart](interact.html#EventAttributes)'],
 ['[onmousedown](interact.html#EventAttributes)'],
 ['[onmouseenter](interact.html#EventAttributes)'],
 ['[onmouseleave](interact.html#EventAttributes)'],
 ['[onmousemove](interact.html#EventAttributes)'],
 ['[onmouseout](interact.html#EventAttributes)'],
 ['[onmouseover](interact.html#EventAttributes)'],
 ['[onmouseup](interact.html#EventAttributes)'],
 ['[onpaste](interact.html#EventAttributes)'],
 ['[onpause](interact.html#EventAttributes)'],
 ['[onplay](interact.html#EventAttributes)'],
 ['[onplaying](interact.html#EventAttributes)'],
 ['[onprogress](interact.html#EventAttributes)'],
 ['[onratechange](interact.html#EventAttributes)'],
 ['[onreset](interact.html#EventAttributes)'],
 ['[onresize](interact.html#EventAttributes)'],
 ['[onscroll](interact.html#EventAttributes)'],
 ['[onseeked](interact.html#EventAttributes)'],
 ['[onseeking](interact.html#EventAttributes)'],
 ['[onselect](interact.html#EventAttributes)'],
 ['[onshow](interact.html#EventAttributes)'],
 ['[onstalled](interact.html#EventAttributes)'],
 ['[onsubmit](interact.html#EventAttributes)'],
 ['[onsuspend](interact.html#EventAttributes)'],
 ['[ontimeupdate](interact.html#EventAttributes)'],
 ['[ontoggle](interact.html#EventAttributes)'],
 ['[onvolumechange](interact.html#EventAttributes)'],
 ['[onwaiting](interact.html#EventAttributes)'],
 ['[onwheel](interact.html#EventAttributes)']]
 - [presentation
 attributes](styling.html#TermPresentationAttribute)[ --- ]
 - ['[pathLength](paths.html#PathLengthAttribute)']
 - ['[`x1`](#LineElementX1Attribute)']
 - ['[`y1`](#LineElementY1Attribute)']
 - ['[`x2`](#LineElementX2Attribute)']
 - ['[`y2`](#LineElementY2Attribute)']

DOM Interfaces:

: - [`SVGLineElement`](#svglineelement)

*Attribute definitions:*

Name

Value

Initial value

Animatable

[`x1`],
[`y1`]

[\<length-percentage\>](https://www.w3.org/TR/css-values/#typedef-length-percentage)
\| [\<number\>](https://www.w3.org/TR/css3-values/#numbers)

0

yes

The x- and y-axis coordinates of the start of the line.

Name

Value

Initial value

Animatable

[`x2`],
[`y2`]

[\<length-percentage\>](https://www.w3.org/TR/css-values/#typedef-length-percentage)
\| [\<number\>](https://www.w3.org/TR/css3-values/#numbers)

0

yes

The x- and y-axis coordinates of the end of the line.

A future specification may convert the
['[`x1`](#LineElementX1Attribute)'],
['[`y1`](#LineElementY1Attribute)'],
['[`x2`](#LineElementX2Attribute)'], and
['[`y2`](#LineElementY2Attribute)'] attributes to geometric
properties. Currently, they can only be specified via element
attributes, and not CSS.

Mathematically, a
['[`line`](#elementdef-line)'] element can be mapped to an
equivalent
['[`path`](paths.html#elementdef-path)'] element as follows, after
converting coordinates into user coordinate system user units according
to [Units](coords.html#Units) to generate values `x1`,
`y1`, `x2`, and `y2`:

- perform an absolute [moveto](paths.html#PathDataMovetoCommands)
 operation to absolute location (`x1`,`y1`)
- perform an absolute [lineto](paths.html#PathDataLinetoCommands)
 operation to absolute location (`x2`,`y2`)

Because ['[`line`](#elementdef-line)'] elements are single lines and thus
are geometrically one-dimensional, they have no interior; thus,
['[`line`](#elementdef-line)'] elements are never filled (see the
[fill](painting.html#FillProperty) property).

[Example line01] below
specifies the coordinates of the five lines in the user coordinate
system established by the
['[viewBox](coords.html#ViewBoxAttribute)']
attribute on the
['[`svg`](struct.html#elementdef-svg)'] element. The lines have different
thicknesses.

```
<?xml version="1.0" standalone="no"?>
<svg width="12cm" height="4cm" viewBox="0 0 1200 400"
 xmlns="http://www.w3.org/2000/svg" version="1.1">
 <desc>Example line01 - lines expressed in user coordinates</desc>

 <!-- Show outline of viewport using 'rect' element -->
 <rect x="1" y="1" width="1198" height="398"
 fill="none" stroke="blue" stroke-width="2" />

 <g stroke="green" >
 <line x1="100" y1="300" x2="300" y2="100"
 stroke-width="5" />
 <line x1="300" y1="300" x2="500" y2="100"
 stroke-width="10" />
 <line x1="500" y1="300" x2="700" y2="100"
 stroke-width="15" />
 <line x1="700" y1="300" x2="900" y2="100"
 stroke-width="20" />
 <line x1="900" y1="300" x2="1100" y2="100"
 stroke-width="25" />
 </g>
</svg>
```

![Example line01 --- lines expressed in user
coordinates](images/shapes/line01.png)

Example line01

[View this example as SVG (SVG-enabled browsers
only)](images/shapes/line01.svg)

## [10.6. ][The ['polyline'] element]
The ['[`polyline`](#elementdef-polyline)'] element defines a set of connected
straight line segments. Typically,
['[`polyline`](#elementdef-polyline)'] elements define open shapes.

::: element-summary-name
['[`polyline`]']

Categories:
: [Graphics element](struct.html#TermGraphicsElement), [renderable
 element](render.html#TermRenderableElement), [shape
 element](#TermShapeElement)

Content model:
: Any number of the following elements, in any order:
 - [animation
 elements](https://w3c.github.io/svgwg/specs/animations/#TermAnimationElement)[
 ---
 ['[animate](https://w3c.github.io/svgwg/specs/animations/#AnimateElement)'],
 ['[animateMotion](https://w3c.github.io/svgwg/specs/animations/#AnimateMotionElement)'],
 ['[animateTransform](https://w3c.github.io/svgwg/specs/animations/#AnimateTransformElement)'],
 ['[set](https://w3c.github.io/svgwg/specs/animations/#SetElement)']]
 - [descriptive
 elements](struct.html#TermDescriptiveElement)[ ---
 ['[`desc`](struct.html#elementdef-desc)'],
 ['[`title`](struct.html#elementdef-title)'],
 ['[`metadata`](struct.html#elementdef-metadata)']]
 - [paint server
 elements](painting.html#TermPaintServerElement)[ ---
 ['[`linearGradient`](pservers.html#elementdef-linearGradient)'],
 ['[`radialGradient`](pservers.html#elementdef-radialGradient)'],
 ['[`pattern`](pservers.html#elementdef-pattern)']]

 [[clipPath](https://drafts.csswg.org/css-masking-1/#ClipPathElement)],
 [[`marker`](painting.html#elementdef-marker)],
 [[mask](https://drafts.csswg.org/css-masking-1/#MaskElement)],
 [[`script`](interact.html#elementdef-script)],
 [[`style`](styling.html#elementdef-style)]

Attributes:

: - [aria
 attributes](struct.html#TermARIAAttribute)[ ---
 ['[aria-activedescendant](https://www.w3.org/TR/wai-aria-1.1/#aria-activedescendant)'],
 ['[aria-atomic](https://www.w3.org/TR/wai-aria-1.1/#aria-atomic)'],
 ['[aria-autocomplete](https://www.w3.org/TR/wai-aria-1.1/#aria-autocomplete)'],
 ['[aria-busy](https://www.w3.org/TR/wai-aria-1.1/#aria-busy)'],
 ['[aria-checked](https://www.w3.org/TR/wai-aria-1.1/#aria-checked)'],
 ['[aria-colcount](https://www.w3.org/TR/wai-aria-1.1/#aria-colcount)'],
 ['[aria-colindex](https://www.w3.org/TR/wai-aria-1.1/#aria-colindex)'],
 ['[aria-colspan](https://www.w3.org/TR/wai-aria-1.1/#aria-colspan)'],
 ['[aria-controls](https://www.w3.org/TR/wai-aria-1.1/#aria-controls)'],
 ['[aria-current](https://www.w3.org/TR/wai-aria-1.1/#aria-current)'],
 ['[aria-describedby](https://www.w3.org/TR/wai-aria-1.1/#aria-describedby)'],
 ['[aria-details](https://www.w3.org/TR/wai-aria-1.1/#aria-details)'],
 ['[aria-disabled](https://www.w3.org/TR/wai-aria-1.1/#aria-disabled)'],
 ['[aria-dropeffect](https://www.w3.org/TR/wai-aria-1.1/#aria-dropeffect)'],
 ['[aria-errormessage](https://www.w3.org/TR/wai-aria-1.1/#aria-errormessage)'],
 ['[aria-expanded](https://www.w3.org/TR/wai-aria-1.1/#aria-expanded)'],
 ['[aria-flowto](https://www.w3.org/TR/wai-aria-1.1/#aria-flowto)'],
 ['[aria-grabbed](https://www.w3.org/TR/wai-aria-1.1/#aria-grabbed)'],
 ['[aria-haspopup](https://www.w3.org/TR/wai-aria-1.1/#aria-haspopup)'],
 ['[aria-hidden](https://www.w3.org/TR/wai-aria-1.1/#aria-hidden)'],
 ['[aria-invalid](https://www.w3.org/TR/wai-aria-1.1/#aria-invalid)'],
 ['[aria-keyshortcuts](https://www.w3.org/TR/wai-aria-1.1/#aria-keyshortcuts)'],
 ['[aria-label](https://www.w3.org/TR/wai-aria-1.1/#aria-label)'],
 ['[aria-labelledby](https://www.w3.org/TR/wai-aria-1.1/#aria-labelledby)'],
 ['[aria-level](https://www.w3.org/TR/wai-aria-1.1/#aria-level)'],
 ['[aria-live](https://www.w3.org/TR/wai-aria-1.1/#aria-live)'],
 ['[aria-modal](https://www.w3.org/TR/wai-aria-1.1/#aria-modal)'],
 ['[aria-multiline](https://www.w3.org/TR/wai-aria-1.1/#aria-multiline)'],
 ['[aria-multiselectable](https://www.w3.org/TR/wai-aria-1.1/#aria-multiselectable)'],
 ['[aria-orientation](https://www.w3.org/TR/wai-aria-1.1/#aria-orientation)'],
 ['[aria-owns](https://www.w3.org/TR/wai-aria-1.1/#aria-owns)'],
 ['[aria-placeholder](https://www.w3.org/TR/wai-aria-1.1/#aria-placeholder)'],
 ['[aria-posinset](https://www.w3.org/TR/wai-aria-1.1/#aria-posinset)'],
 ['[aria-pressed](https://www.w3.org/TR/wai-aria-1.1/#aria-pressed)'],
 ['[aria-readonly](https://www.w3.org/TR/wai-aria-1.1/#aria-readonly)'],
 ['[aria-relevant](https://www.w3.org/TR/wai-aria-1.1/#aria-relevant)'],
 ['[aria-required](https://www.w3.org/TR/wai-aria-1.1/#aria-required)'],
 ['[aria-roledescription](https://www.w3.org/TR/wai-aria-1.1/#aria-roledescription)'],
 ['[aria-rowcount](https://www.w3.org/TR/wai-aria-1.1/#aria-rowcount)'],
 ['[aria-rowindex](https://www.w3.org/TR/wai-aria-1.1/#aria-rowindex)'],
 ['[aria-rowspan](https://www.w3.org/TR/wai-aria-1.1/#aria-rowspan)'],
 ['[aria-selected](https://www.w3.org/TR/wai-aria-1.1/#aria-selected)'],
 ['[aria-setsize](https://www.w3.org/TR/wai-aria-1.1/#aria-setsize)'],
 ['[aria-sort](https://www.w3.org/TR/wai-aria-1.1/#aria-sort)'],
 ['[aria-valuemax](https://www.w3.org/TR/wai-aria-1.1/#aria-valuemax)'],
 ['[aria-valuemin](https://www.w3.org/TR/wai-aria-1.1/#aria-valuemin)'],
 ['[aria-valuenow](https://www.w3.org/TR/wai-aria-1.1/#aria-valuenow)'],
 ['[aria-valuetext](https://www.w3.org/TR/wai-aria-1.1/#aria-valuetext)'],
 ['[`role`](struct.html#RoleAttribute)']]
 - [conditional processing
 attributes](struct.html#TermConditionalProcessingAttribute)[ ---
 ['[requiredExtensions](struct.html#RequiredExtensionsAttribute)'],
 ['[systemLanguage](struct.html#SystemLanguageAttribute)']]
 - [core
 attributes](struct.html#TermCoreAttribute)[ ---
 ['[`id`](struct.html#IDAttribute)'],
 ['[`tabindex`](struct.html#SVGElementTabindexAttribute)'],
 ['[`autofocus`](struct.html#SVGElementAutofocusAttribute)'],
 ['[`lang`](struct.html#LangAttribute)'],
 ['[`xml:space`](struct.html#XMLSpaceAttribute)'],
 ['[`class`](styling.html#ClassAttribute)'],
 ['[`style`](styling.html#StyleAttribute)']]
 - [global event
 attributes](https://html.spec.whatwg.org/multipage/webappapis.html#globaleventhandlers)[
 ---
 ['[oncancel](interact.html#EventAttributes)'],
 ['[oncanplay](interact.html#EventAttributes)'],
 ['[oncanplaythrough](interact.html#EventAttributes)'],
 ['[onchange](interact.html#EventAttributes)'],
 ['[onclick](interact.html#EventAttributes)'],
 ['[onclose](interact.html#EventAttributes)'],
 ['[oncopy](interact.html#EventAttributes)'],
 ['[oncuechange](interact.html#EventAttributes)'],
 ['[oncut](interact.html#EventAttributes)'],
 ['[ondblclick](interact.html#EventAttributes)'],
 ['[ondrag](interact.html#EventAttributes)'],
 ['[ondragend](interact.html#EventAttributes)'],
 ['[ondragenter](interact.html#EventAttributes)'],
 ['[ondragexit](interact.html#EventAttributes)'],
 ['[ondragleave](interact.html#EventAttributes)'],
 ['[ondragover](interact.html#EventAttributes)'],
 ['[ondragstart](interact.html#EventAttributes)'],
 ['[ondrop](interact.html#EventAttributes)'],
 ['[ondurationchange](interact.html#EventAttributes)'],
 ['[onemptied](interact.html#EventAttributes)'],
 ['[onended](interact.html#EventAttributes)'],
 ['[onerror](interact.html#EventAttributes)'],
 ['[onfocus](interact.html#EventAttributes)'],
 ['[oninput](interact.html#EventAttributes)'],
 ['[oninvalid](interact.html#EventAttributes)'],
 ['[onkeydown](interact.html#EventAttributes)'],
 ['[onkeypress](interact.html#EventAttributes)'],
 ['[onkeyup](interact.html#EventAttributes)'],
 ['[onload](interact.html#EventAttributes)'],
 ['[onloadeddata](interact.html#EventAttributes)'],
 ['[onloadedmetadata](interact.html#EventAttributes)'],
 ['[onloadstart](interact.html#EventAttributes)'],
 ['[onmousedown](interact.html#EventAttributes)'],
 ['[onmouseenter](interact.html#EventAttributes)'],
 ['[onmouseleave](interact.html#EventAttributes)'],
 ['[onmousemove](interact.html#EventAttributes)'],
 ['[onmouseout](interact.html#EventAttributes)'],
 ['[onmouseover](interact.html#EventAttributes)'],
 ['[onmouseup](interact.html#EventAttributes)'],
 ['[onpaste](interact.html#EventAttributes)'],
 ['[onpause](interact.html#EventAttributes)'],
 ['[onplay](interact.html#EventAttributes)'],
 ['[onplaying](interact.html#EventAttributes)'],
 ['[onprogress](interact.html#EventAttributes)'],
 ['[onratechange](interact.html#EventAttributes)'],
 ['[onreset](interact.html#EventAttributes)'],
 ['[onresize](interact.html#EventAttributes)'],
 ['[onscroll](interact.html#EventAttributes)'],
 ['[onseeked](interact.html#EventAttributes)'],
 ['[onseeking](interact.html#EventAttributes)'],
 ['[onselect](interact.html#EventAttributes)'],
 ['[onshow](interact.html#EventAttributes)'],
 ['[onstalled](interact.html#EventAttributes)'],
 ['[onsubmit](interact.html#EventAttributes)'],
 ['[onsuspend](interact.html#EventAttributes)'],
 ['[ontimeupdate](interact.html#EventAttributes)'],
 ['[ontoggle](interact.html#EventAttributes)'],
 ['[onvolumechange](interact.html#EventAttributes)'],
 ['[onwaiting](interact.html#EventAttributes)'],
 ['[onwheel](interact.html#EventAttributes)']]
 - [presentation
 attributes](styling.html#TermPresentationAttribute)[ --- ]
 - ['[pathLength](paths.html#PathLengthAttribute)']
 - ['[`points`](#PolylineElementPointsAttribute)']

DOM Interfaces:

: - [`SVGPolylineElement`](#svgpolylineelement)

*Attribute definitions:*

Name

Value

Initial value

Animatable

[`points`]

[\<points\>](#DataTypePoints)

(none)

yes

where:

[\<points\>] =

::: {style="margin-left: 4em"}
\[ [\<number\>](https://www.w3.org/TR/css3-values/#numbers)+ \]#

The points that make up the polyline. All coordinate values are in the
user coordinate system.

If an odd number of coordinates is provided, then the element is in
error, with the same user agent behavior as occurs with an incorrectly
specified
['[`path`](paths.html#elementdef-path)'] element. In such error cases the
user agent will drop the last, odd coordinate and otherwise render the
shape.

The initial value, (none), indicates that the polyline element is valid
but does not render.

A future specification may convert the
['[`points`](#PolylineElementPointsAttribute)'] attribute to a geometric
property. Currently, it can only be specified via an element attribute,
and not CSS.

Mathematically, a
['[`polyline`](#elementdef-polyline)'] element can be mapped to an
equivalent
['[`path`](paths.html#elementdef-path)'] element as follows:

- perform an absolute [moveto](paths.html#PathDataMovetoCommands)
 operation to the first coordinate pair in the list of points
- for each subsequent coordinate pair, perform an absolute
 [lineto](paths.html#PathDataLinetoCommands) operation to that
 coordinate pair.

[Example
polyline01] below specifies a polyline in the user
coordinate system established by the
['[viewBox](coords.html#ViewBoxAttribute)']
attribute on the
['[`svg`](struct.html#elementdef-svg)'] element.

```
<?xml version="1.0" standalone="no"?>
<svg width="12cm" height="4cm" viewBox="0 0 1200 400"
 xmlns="http://www.w3.org/2000/svg" version="1.1">
 <desc>Example polyline01 - increasingly larger bars</desc>

 <!-- Show outline of viewport using 'rect' element -->
 <rect x="1" y="1" width="1198" height="398"
 fill="none" stroke="blue" stroke-width="2" />

 <polyline fill="none" stroke="blue" stroke-width="10"
 points="50,375
 150,375 150,325 250,325 250,375
 350,375 350,250 450,250 450,375
 550,375 550,175 650,175 650,375
 750,375 750,100 850,100 850,375
 950,375 950,25 1050,25 1050,375
 1150,375" />
</svg>
```

![Example polyline01 --- increasingly larger
bars](images/shapes/polyline01.png)

Example polyline01

[View this example as SVG (SVG-enabled browsers
only)](images/shapes/polyline01.svg)

## [10.7. ][The ['polygon'] element]
The ['[`polygon`](#elementdef-polygon)'] element defines a closed shape
consisting of a set of connected straight line segments.

::: element-summary-name
['[`polygon`]']

Categories:
: [Graphics element](struct.html#TermGraphicsElement), [renderable
 element](render.html#TermRenderableElement), [shape
 element](#TermShapeElement)

Content model:
: Any number of the following elements, in any order:
 - [animation
 elements](https://w3c.github.io/svgwg/specs/animations/#TermAnimationElement)[
 ---
 ['[animate](https://w3c.github.io/svgwg/specs/animations/#AnimateElement)'],
 ['[animateMotion](https://w3c.github.io/svgwg/specs/animations/#AnimateMotionElement)'],
 ['[animateTransform](https://w3c.github.io/svgwg/specs/animations/#AnimateTransformElement)'],
 ['[set](https://w3c.github.io/svgwg/specs/animations/#SetElement)']]
 - [descriptive
 elements](struct.html#TermDescriptiveElement)[ ---
 ['[`desc`](struct.html#elementdef-desc)'],
 ['[`title`](struct.html#elementdef-title)'],
 ['[`metadata`](struct.html#elementdef-metadata)']]
 - [paint server
 elements](painting.html#TermPaintServerElement)[ ---
 ['[`linearGradient`](pservers.html#elementdef-linearGradient)'],
 ['[`radialGradient`](pservers.html#elementdef-radialGradient)'],
 ['[`pattern`](pservers.html#elementdef-pattern)']]

 [[clipPath](https://drafts.csswg.org/css-masking-1/#ClipPathElement)],
 [[`marker`](painting.html#elementdef-marker)],
 [[mask](https://drafts.csswg.org/css-masking-1/#MaskElement)],
 [[`script`](interact.html#elementdef-script)],
 [[`style`](styling.html#elementdef-style)]

Attributes:

: - [aria
 attributes](struct.html#TermARIAAttribute)[ ---
 ['[aria-activedescendant](https://www.w3.org/TR/wai-aria-1.1/#aria-activedescendant)'],
 ['[aria-atomic](https://www.w3.org/TR/wai-aria-1.1/#aria-atomic)'],
 ['[aria-autocomplete](https://www.w3.org/TR/wai-aria-1.1/#aria-autocomplete)'],
 ['[aria-busy](https://www.w3.org/TR/wai-aria-1.1/#aria-busy)'],
 ['[aria-checked](https://www.w3.org/TR/wai-aria-1.1/#aria-checked)'],
 ['[aria-colcount](https://www.w3.org/TR/wai-aria-1.1/#aria-colcount)'],
 ['[aria-colindex](https://www.w3.org/TR/wai-aria-1.1/#aria-colindex)'],
 ['[aria-colspan](https://www.w3.org/TR/wai-aria-1.1/#aria-colspan)'],
 ['[aria-controls](https://www.w3.org/TR/wai-aria-1.1/#aria-controls)'],
 ['[aria-current](https://www.w3.org/TR/wai-aria-1.1/#aria-current)'],
 ['[aria-describedby](https://www.w3.org/TR/wai-aria-1.1/#aria-describedby)'],
 ['[aria-details](https://www.w3.org/TR/wai-aria-1.1/#aria-details)'],
 ['[aria-disabled](https://www.w3.org/TR/wai-aria-1.1/#aria-disabled)'],
 ['[aria-dropeffect](https://www.w3.org/TR/wai-aria-1.1/#aria-dropeffect)'],
 ['[aria-errormessage](https://www.w3.org/TR/wai-aria-1.1/#aria-errormessage)'],
 ['[aria-expanded](https://www.w3.org/TR/wai-aria-1.1/#aria-expanded)'],
 ['[aria-flowto](https://www.w3.org/TR/wai-aria-1.1/#aria-flowto)'],
 ['[aria-grabbed](https://www.w3.org/TR/wai-aria-1.1/#aria-grabbed)'],
 ['[aria-haspopup](https://www.w3.org/TR/wai-aria-1.1/#aria-haspopup)'],
 ['[aria-hidden](https://www.w3.org/TR/wai-aria-1.1/#aria-hidden)'],
 ['[aria-invalid](https://www.w3.org/TR/wai-aria-1.1/#aria-invalid)'],
 ['[aria-keyshortcuts](https://www.w3.org/TR/wai-aria-1.1/#aria-keyshortcuts)'],
 ['[aria-label](https://www.w3.org/TR/wai-aria-1.1/#aria-label)'],
 ['[aria-labelledby](https://www.w3.org/TR/wai-aria-1.1/#aria-labelledby)'],
 ['[aria-level](https://www.w3.org/TR/wai-aria-1.1/#aria-level)'],
 ['[aria-live](https://www.w3.org/TR/wai-aria-1.1/#aria-live)'],
 ['[aria-modal](https://www.w3.org/TR/wai-aria-1.1/#aria-modal)'],
 ['[aria-multiline](https://www.w3.org/TR/wai-aria-1.1/#aria-multiline)'],
 ['[aria-multiselectable](https://www.w3.org/TR/wai-aria-1.1/#aria-multiselectable)'],
 ['[aria-orientation](https://www.w3.org/TR/wai-aria-1.1/#aria-orientation)'],
 ['[aria-owns](https://www.w3.org/TR/wai-aria-1.1/#aria-owns)'],
 ['[aria-placeholder](https://www.w3.org/TR/wai-aria-1.1/#aria-placeholder)'],
 ['[aria-posinset](https://www.w3.org/TR/wai-aria-1.1/#aria-posinset)'],
 ['[aria-pressed](https://www.w3.org/TR/wai-aria-1.1/#aria-pressed)'],
 ['[aria-readonly](https://www.w3.org/TR/wai-aria-1.1/#aria-readonly)'],
 ['[aria-relevant](https://www.w3.org/TR/wai-aria-1.1/#aria-relevant)'],
 ['[aria-required](https://www.w3.org/TR/wai-aria-1.1/#aria-required)'],
 ['[aria-roledescription](https://www.w3.org/TR/wai-aria-1.1/#aria-roledescription)'],
 ['[aria-rowcount](https://www.w3.org/TR/wai-aria-1.1/#aria-rowcount)'],
 ['[aria-rowindex](https://www.w3.org/TR/wai-aria-1.1/#aria-rowindex)'],
 ['[aria-rowspan](https://www.w3.org/TR/wai-aria-1.1/#aria-rowspan)'],
 ['[aria-selected](https://www.w3.org/TR/wai-aria-1.1/#aria-selected)'],
 ['[aria-setsize](https://www.w3.org/TR/wai-aria-1.1/#aria-setsize)'],
 ['[aria-sort](https://www.w3.org/TR/wai-aria-1.1/#aria-sort)'],
 ['[aria-valuemax](https://www.w3.org/TR/wai-aria-1.1/#aria-valuemax)'],
 ['[aria-valuemin](https://www.w3.org/TR/wai-aria-1.1/#aria-valuemin)'],
 ['[aria-valuenow](https://www.w3.org/TR/wai-aria-1.1/#aria-valuenow)'],
 ['[aria-valuetext](https://www.w3.org/TR/wai-aria-1.1/#aria-valuetext)'],
 ['[`role`](struct.html#RoleAttribute)']]
 - [conditional processing
 attributes](struct.html#TermConditionalProcessingAttribute)[ ---
 ['[requiredExtensions](struct.html#RequiredExtensionsAttribute)'],
 ['[systemLanguage](struct.html#SystemLanguageAttribute)']]
 - [core
 attributes](struct.html#TermCoreAttribute)[ ---
 ['[`id`](struct.html#IDAttribute)'],
 ['[`tabindex`](struct.html#SVGElementTabindexAttribute)'],
 ['[`autofocus`](struct.html#SVGElementAutofocusAttribute)'],
 ['[`lang`](struct.html#LangAttribute)'],
 ['[`xml:space`](struct.html#XMLSpaceAttribute)'],
 ['[`class`](styling.html#ClassAttribute)'],
 ['[`style`](styling.html#StyleAttribute)']]
 - [global event
 attributes](https://html.spec.whatwg.org/multipage/webappapis.html#globaleventhandlers)[
 ---
 ['[oncancel](interact.html#EventAttributes)'],
 ['[oncanplay](interact.html#EventAttributes)'],
 ['[oncanplaythrough](interact.html#EventAttributes)'],
 ['[onchange](interact.html#EventAttributes)'],
 ['[onclick](interact.html#EventAttributes)'],
 ['[onclose](interact.html#EventAttributes)'],
 ['[oncopy](interact.html#EventAttributes)'],
 ['[oncuechange](interact.html#EventAttributes)'],
 ['[oncut](interact.html#EventAttributes)'],
 ['[ondblclick](interact.html#EventAttributes)'],
 ['[ondrag](interact.html#EventAttributes)'],
 ['[ondragend](interact.html#EventAttributes)'],
 ['[ondragenter](interact.html#EventAttributes)'],
 ['[ondragexit](interact.html#EventAttributes)'],
 ['[ondragleave](interact.html#EventAttributes)'],
 ['[ondragover](interact.html#EventAttributes)'],
 ['[ondragstart](interact.html#EventAttributes)'],
 ['[ondrop](interact.html#EventAttributes)'],
 ['[ondurationchange](interact.html#EventAttributes)'],
 ['[onemptied](interact.html#EventAttributes)'],
 ['[onended](interact.html#EventAttributes)'],
 ['[onerror](interact.html#EventAttributes)'],
 ['[onfocus](interact.html#EventAttributes)'],
 ['[oninput](interact.html#EventAttributes)'],
 ['[oninvalid](interact.html#EventAttributes)'],
 ['[onkeydown](interact.html#EventAttributes)'],
 ['[onkeypress](interact.html#EventAttributes)'],
 ['[onkeyup](interact.html#EventAttributes)'],
 ['[onload](interact.html#EventAttributes)'],
 ['[onloadeddata](interact.html#EventAttributes)'],
 ['[onloadedmetadata](interact.html#EventAttributes)'],
 ['[onloadstart](interact.html#EventAttributes)'],
 ['[onmousedown](interact.html#EventAttributes)'],
 ['[onmouseenter](interact.html#EventAttributes)'],
 ['[onmouseleave](interact.html#EventAttributes)'],
 ['[onmousemove](interact.html#EventAttributes)'],
 ['[onmouseout](interact.html#EventAttributes)'],
 ['[onmouseover](interact.html#EventAttributes)'],
 ['[onmouseup](interact.html#EventAttributes)'],
 ['[onpaste](interact.html#EventAttributes)'],
 ['[onpause](interact.html#EventAttributes)'],
 ['[onplay](interact.html#EventAttributes)'],
 ['[onplaying](interact.html#EventAttributes)'],
 ['[onprogress](interact.html#EventAttributes)'],
 ['[onratechange](interact.html#EventAttributes)'],
 ['[onreset](interact.html#EventAttributes)'],
 ['[onresize](interact.html#EventAttributes)'],
 ['[onscroll](interact.html#EventAttributes)'],
 ['[onseeked](interact.html#EventAttributes)'],
 ['[onseeking](interact.html#EventAttributes)'],
 ['[onselect](interact.html#EventAttributes)'],
 ['[onshow](interact.html#EventAttributes)'],
 ['[onstalled](interact.html#EventAttributes)'],
 ['[onsubmit](interact.html#EventAttributes)'],
 ['[onsuspend](interact.html#EventAttributes)'],
 ['[ontimeupdate](interact.html#EventAttributes)'],
 ['[ontoggle](interact.html#EventAttributes)'],
 ['[onvolumechange](interact.html#EventAttributes)'],
 ['[onwaiting](interact.html#EventAttributes)'],
 ['[onwheel](interact.html#EventAttributes)']]
 - [presentation
 attributes](styling.html#TermPresentationAttribute)[ --- ]
 - ['[pathLength](paths.html#PathLengthAttribute)']
 - ['[`points`](#PolygonElementPointsAttribute)']

DOM Interfaces:

: - [`SVGPolygonElement`](#svgpolygonelement)

*Attribute definitions:*

Name

Value

Initial value

Animatable

[`points`]

[\<points\>](#DataTypePoints)

(none)

yes

The points that make up the polygon. All coordinate values are in the
user coordinate system.

If an odd number of coordinates is provided, then the element is in
error, with the same user agent behavior as occurs with an incorrectly
specified
['[`path`](paths.html#elementdef-path)'] element.

The initial value, (none), indicates that the polygon element is valid,
but does not render.

A future specification may convert the
['[`points`](#PolygonElementPointsAttribute)'] attribute to a geometric
property. Currently, it can only be specified via an element attribute,
and not CSS.

Mathematically, a
['[`polygon`](#elementdef-polygon)'] element can be mapped to an
equivalent
['[`path`](paths.html#elementdef-path)'] element as follows:

- perform an absolute [moveto](paths.html#PathDataMovetoCommands)
 operation to the first coordinate pair in the list of points
- for each subsequent coordinate pair, perform an absolute
 [lineto](paths.html#PathDataLinetoCommands) operation to that
 coordinate pair
- perform a [closepath](paths.html#PathDataClosePathCommand) command

[Example polygon01]
below specifies two polygons (a star and a hexagon) in the user
coordinate system established by the
['[viewBox](coords.html#ViewBoxAttribute)']
attribute on the
['[`svg`](struct.html#elementdef-svg)'] element.

```
<?xml version="1.0" standalone="no"?>
<svg width="12cm" height="4cm" viewBox="0 0 1200 400"
 xmlns="http://www.w3.org/2000/svg" version="1.1">
 <desc>Example polygon01 - star and hexagon</desc>

 <!-- Show outline of viewport using 'rect' element -->
 <rect x="1" y="1" width="1198" height="398"
 fill="none" stroke="blue" stroke-width="2" />

 <polygon fill="red" stroke="blue" stroke-width="10"
 points="350,75 379,161 469,161 397,215
 423,301 350,250 277,301 303,215
 231,161 321,161" />
 <polygon fill="lime" stroke="blue" stroke-width="10"
 points="850,75 958,137.5 958,262.5
 850,325 742,262.6 742,137.5" />
</svg>
```

![Example polygon01 --- star and hexagon](images/shapes/polygon01.png)

Example polygon01

[View this example as SVG (SVG-enabled browsers
only)](images/shapes/polygon01.svg)

::: ready-for-wider-review

## 10.8. DOM interfaces

### 10.8.1. Interface SVGRectElement

An [`SVGRectElement`](#svgrectelement) object represents a
['[`rect`](#elementdef-rect)'] element in the DOM.

```
[Exposed=Window]
interface SVGRectElement : SVGGeometryElement {
 [SameObject] readonly attribute SVGAnimatedLength x;
 [SameObject] readonly attribute SVGAnimatedLength y;
 [SameObject] readonly attribute SVGAnimatedLength width;
 [SameObject] readonly attribute SVGAnimatedLength height;
 [SameObject] readonly attribute SVGAnimatedLength rx;
 [SameObject] readonly attribute SVGAnimatedLength ry;
};
```

The [`x`],
[`y`],
[`width`],
[`height`],
[`rx`] and
[`ry`] IDL attributes
[reflect](types.html#TermReflect) the computed values of the
[x](geometry.html#XProperty), [y](geometry.html#YProperty),
[width](geometry.html#Sizing),
[height](geometry.html#Sizing),
[rx](geometry.html#RxProperty) and
[ry](geometry.html#RyProperty) properties and their corresponding presentation
attributes, respectively.

### 10.8.2. Interface SVGCircleElement

[`SVGCircleElement`](#svgcircleelement) object represents a
['[`circle`](#elementdef-circle)'] element in the DOM.

```
[Exposed=Window]
interface SVGCircleElement : SVGGeometryElement {
 [SameObject] readonly attribute SVGAnimatedLength cx;
 [SameObject] readonly attribute SVGAnimatedLength cy;
 [SameObject] readonly attribute SVGAnimatedLength r;
};
```

The [`cx`],
[`cy`] and
[`r`] IDL
attributes [reflect](types.html#TermReflect) the computed values of the
[cx](geometry.html#CxProperty),
[cy](geometry.html#CyProperty) and
[r](geometry.html#RProperty) properties and their corresponding presentation
attributes, respectively.

### 10.8.3. Interface SVGEllipseElement

[`SVGEllipseElement`](#svgellipseelement) object represents a
['[`ellipse`](#elementdef-ellipse)'] element in the DOM.

```
[Exposed=Window]
interface SVGEllipseElement : SVGGeometryElement {
 [SameObject] readonly attribute SVGAnimatedLength cx;
 [SameObject] readonly attribute SVGAnimatedLength cy;
 [SameObject] readonly attribute SVGAnimatedLength rx;
 [SameObject] readonly attribute SVGAnimatedLength ry;
};
```

The [`cx`],
[`cy`],
[`rx`]
and [`ry`]
IDL attributes [reflect](types.html#TermReflect) the computed values of the
[cx](geometry.html#CxProperty),
[cy](geometry.html#CyProperty),
[rx](geometry.html#RxProperty) and
[ry](geometry.html#RyProperty) properties and their corresponding presentation
attributes, respectively.

### 10.8.4. Interface SVGLineElement

The [`SVGLineElement`](#svglineelement) interface corresponds to the
['[`line`](#elementdef-line)'] element.

```
[Exposed=Window]
interface SVGLineElement : SVGGeometryElement {
 [SameObject] readonly attribute SVGAnimatedLength x1;
 [SameObject] readonly attribute SVGAnimatedLength y1;
 [SameObject] readonly attribute SVGAnimatedLength x2;
 [SameObject] readonly attribute SVGAnimatedLength y2;
};
```

The [`x1`],
[`y1`],
[`x2`] and
[`y2`] IDL attributes
[reflect](types.html#TermReflect) the
['[`x1`](#LineElementX1Attribute)'],
['[`y1`](#LineElementY1Attribute)'],
['[`x2`](#LineElementX2Attribute)'] and
['[`y2`](#LineElementY2Attribute)'] content attributes, respectively

### 10.8.5. Mixin SVGAnimatedPoints

The
[`SVGAnimatedPoints`](#InterfaceSVGAnimatedPoints) interface is used to
[reflect](types.html#TermReflect) a
['[`points`](#PolygonElementPointsAttribute)'] attribute on a
['[`polygon`](#elementdef-polygon)'] or
['[`polyline`](#elementdef-polyline)'] element. It is mixed in to the
[`SVGPolygonElement`](#svgpolygonelement) and
[`SVGPolylineElement`](#svgpolylineelement) interfaces.

```
interface mixin SVGAnimatedPoints {
 [SameObject] readonly attribute SVGPointList points;
 [SameObject] readonly attribute SVGPointList animatedPoints;
};
```

The [`points`]
IDL attribute represents the current non-animated value of the reflected
attribute. On getting
[`points`](#__svg__SVGAnimatedPoints__points), an
[`SVGPointList`](#svgpointlist) object is returned that reflects the base value of the
reflected attribute.

The [`animatedPoints`] IDL attribute represents the current
non-animated value of the reflected attribute. On getting
[`animatedPoints`](#__svg__SVGAnimatedPoints__animatedPoints), an
[`SVGPointList`](#svgpointlist) object is returned that reflects the animated value of
the reflected attribute.

The objects returned from
[`points`](#__svg__SVGAnimatedPoints__points) and
[`animatedPoints`](#__svg__SVGAnimatedPoints__animatedPoints) must be distinct, even if there is no animation
currently affecting the attribute.

### 10.8.6. Interface SVGPointList

The [`SVGPointList`](#svgpointlist) interface is a [list
interface](types.html#TermListInterface) whose elements are
[SVGPoint](https://drafts.csswg.org/geometry-1/#dompoint) objects. An
[`SVGPointList`](#svgpointlist) object represents a list of points.

```
[Exposed=Window]
interface SVGPointList {

 readonly attribute unsigned long length;
 readonly attribute unsigned long numberOfItems;

 undefined clear();
 SVGPoint initialize(SVGPoint newItem);
 getter SVGPoint getItem(unsigned long index);
 SVGPoint insertItemBefore(SVGPoint newItem, unsigned long index);
 SVGPoint replaceItem(SVGPoint newItem, unsigned long index);
 SVGPoint removeItem(unsigned long index);
 SVGPoint appendItem(SVGPoint newItem);
 setter undefined (unsigned long index, SVGPoint newItem);
};
```

The behavior of all of the interface members of
[`SVGPointList`](#svgpointlist) are defined in [List
interfaces](types.html#ListInterfaces).

This specification imposes additional requirements on the behaviour of
[SVGPoint](https://drafts.csswg.org/geometry-1/#dompoint) objects beyond those described in the [Geometry
Interfaces](https://drafts.csswg.org/geometry-1/) specification, so that
they can be used to reflect
['[`points`](#PolygonElementPointsAttribute)'] attributes.

Every
[SVGPoint](https://drafts.csswg.org/geometry-1/#dompoint) object operates in one of four modes. It can:

::: ready-for-wg-review
1. *reflect an element of the base value* of a
 [reflected](types.html#TermReflect) animatable attribute (being exposed through the
 methods on the
 [`points`](#__svg__SVGAnimatedPoints__points) member of an
 [`SVGAnimatedPoints`](#InterfaceSVGAnimatedPoints)),
2. *reflect an element of the animated value* of a
 [reflected](types.html#TermReflect) animatable attribute (being exposed through the
 methods on the
 [`animatedPoints`](#__svg__SVGAnimatedPoints__animatedPoints) member of an
 [`SVGAnimatedPoints`](#InterfaceSVGAnimatedPoints)),
3. *represent the current translation* of a given
 ['[`svg`](struct.html#elementdef-svg)'] element (being exposed through
 the
 [`currentTranslate`](struct.html#__svg__SVGSVGElement__currentTranslate) member on
 [`SVGSVGElement`](struct.html#svgsvgelement)), or
4. *be detached*, which is the case for
 [SVGPoint](https://drafts.csswg.org/geometry-1/#dompoint) objects created using their constructor or with
 [`createSVGPoint`](struct.html#__svg__SVGSVGElement__createSVGPoint).

A
[SVGPoint](https://drafts.csswg.org/geometry-1/#dompoint) object can be *associated* with a particular element. The
associated element is used to determine which element's content
attribute to update if the object
[reflects](types.html#TermReflect) an attribute. Unless otherwise described, a
[SVGPoint](https://drafts.csswg.org/geometry-1/#dompoint) object is not associated with any element.

A
[SVGPoint](https://drafts.csswg.org/geometry-1/#dompoint) object can be designated as *read only*, which means that
attempts to modify the object will result in an exception being thrown.
When assigning to a read only
[SVGPoint](https://drafts.csswg.org/geometry-1/#dompoint)'s
[x](https://drafts.csswg.org/geometry-1/#dom-dompointreadonly-x),
[y](https://drafts.csswg.org/geometry-1/#dom-dompointreadonly-y),
[w](https://drafts.csswg.org/geometry-1/#dom-dompointreadonly-w) or
[z](https://drafts.csswg.org/geometry-1/#dom-dompointreadonly-z) IDL
attribute, a
[NoModificationAllowedError](https://webidl.spec.whatwg.org/#nomodificationallowederror)
must be [thrown](https://webidl.spec.whatwg.org/#dfn-throw) instead of
updating the internal coordinate value.

Note that per [svgwg#706](https://github.com/w3c/svgwg/issues/706)
(2019-10 WG resolutions) SVG 2 reverts to the SVG 1.1 idiom: there is no
separate read-only-variant interface. An
[SVGPoint](https://drafts.csswg.org/geometry-1/#dompoint) may be designated read-only via an internal flag; writes
throw
[NoModificationAllowedError](https://webidl.spec.whatwg.org/#nomodificationallowederror)
on the same interface.

When assigning to a writable
[SVGPoint](https://drafts.csswg.org/geometry-1/#dompoint)'s
[x](https://drafts.csswg.org/geometry-1/#dom-dompointreadonly-x),
[y](https://drafts.csswg.org/geometry-1/#dom-dompointreadonly-y),
[w](https://drafts.csswg.org/geometry-1/#dom-dompointreadonly-w) or
[z](https://drafts.csswg.org/geometry-1/#dom-dompointreadonly-z) IDL
attribute, the following steps are run after updating the internal
coordinate value:

1. If the
 [SVGPoint](https://drafts.csswg.org/geometry-1/#dompoint) [reflects an element of the base value](#PointMode)
 of a [reflected](types.html#TermReflect) attribute, then
 [reserialize](types.html#TermReserialize) the reflected attribute using the
 [`SVGPointList`](#svgpointlist) that reflects the attribute's base value.
2. Otherwise, if the
 [SVGPoint](https://drafts.csswg.org/geometry-1/#dompoint) [represents the current translation](#PointMode) of
 an ['[`svg`](struct.html#elementdef-svg)'] element and that element is
 the [outermost svg
 element](struct.html#TermOutermostSVGElement), then:
 1. Let \[`a` `b` `c`
 `d` `e` `f`\] be the 2x3 matrix
 that represents the document's magnification and panning
 transform.
 2. Let `x` and `y` be the x and y coordinates
 of the
 [SVGPoint](https://drafts.csswg.org/geometry-1/#dompoint) object, respectively.
 3. Set the document's magnification and panning transform to
 \[`a` 0 0 `d` `x`
 `y`\].

### 10.8.7. Interface SVGPolylineElement

[`SVGPolylineElement`](#svgpolylineelement) object represents a
['[`polyline`](#elementdef-polyline)'] element in the DOM.

```
[Exposed=Window]
interface SVGPolylineElement : SVGGeometryElement ;

SVGPolylineElement includes SVGAnimatedPoints;
```

### 10.8.8. Interface SVGPolygonElement

[`SVGPolygonElement`](#svgpolygonelement) object represents a
['[`polygon`](#elementdef-polygon)'] element in the DOM.

```
[Exposed=Window]
interface SVGPolygonElement : SVGGeometryElement ;

SVGPolygonElement includes SVGAnimatedPoints;
```
