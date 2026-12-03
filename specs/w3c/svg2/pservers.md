## 14.1. Introduction

This section covers **Paint Servers**, a method which allows the
[fill](painting.html#FillProperty) or
[stroke](painting.html#StrokeProperty) of an object to be defined by a resource
found elsewhere. It allows resources to be reused throughout a document.
See the section [Painting: Filling and Stroking](painting.html) for a
general discussion of filling and stroking objects.

SVG defines several types of paint servers:

- [Gradients](#Gradients),
- [Patterns](#Patterns).

SVG 2 Requirement:

Arbitrary fills for shapes.

Resolution:

[SVG 2 shall support filling and stroking from arbitrary
elements.](https://www.w3.org/2011/10/28-svg-irc#T18-32-32)

Purpose:

To allow for example videos or images to be used as a fill source.

Owner:

Alex? (no action)

![Image of two types of paint
servers.](images/pservers/pservers_example.svg)

Two types of paint servers. From left to right: A linear gradient. A
pattern.

Paint servers are used by including a [URL
reference](linking.html#TermURLReference) in a
[fill](painting.html#FillProperty) or
[stroke](painting.html#StrokeProperty) property (i.e.
fill=\"url(#MyLightPurple)\").

[properties](styling.html#TermProperty) inherit into a paint-server element from its ancestors;
properties do *not* inherit from the element referencing the paint
server element.

Paint-server elements are never rendered directly; their only usage is
as something that can be referenced using the
[fill](painting.html#FillProperty) and
[stroke](painting.html#StrokeProperty) properties. They are [never-rendered
elements](render.html#TermNeverRenderedElement). Paint-server elements are available for referencing
even when the [display](render.html#VisibilityControl)
property on the paint-server element or any of its ancestors is set to
[none].

### 14.1.1. Using paint servers as templates

Most paint server elements accept an ['href'] attribute,
which can be used to define a compatible paint server element as a
template. Attributes defined for the template element are used instead
of the initial value if corresponding attributes are not specified on
the current element. Furthermore, if the current element does not have
any child content other than [descriptive
elements](struct.html#TermDescriptiveElement), than the child content of the template element is
cloned to replace it.

The exclusion of descriptive content is new in SVG 2 for
['[`pattern`](#elementdef-pattern)'], consistent with the behavior of
gradients, and with changes to make descriptive content valid for any
SVG element.

Also new: template cross-references may be to external file resources
(different chapters in SVG 1.1 had inconsistent guidance on this point),
and the \"inheritance\" of child elements is represented through a
shadow tree.

Templating can be indirect to an arbitrary level (subject to security
limits on external file resources, which can make a reference invalid).
Thus, if the referenced template element does not have relevant child
content or does not define the specified attribute, then the attribute
value or cloned content is derived from another element referenced by
the template's own ['href'] attribute.

The description of each ['href'] attribute in this chapter
defines the limits of the templating process, as follows:

- What type of element is a valid target for the reference
- Which attributes are duplicated from the template

If any of the specified attributes are not defined on the current
element, or if the current element has no child elements other than
[descriptive
elements](struct.html#TermDescriptiveElement), the user agent must [process the
URL](linking.html#processingURL) to identify the referenced resource. If
the URL reference is not
[invalid](types.html#TermInvalidValue), then the URL's target element is used as the template
element, as follows:

- For any of the specified attributes not defined on the current
 element, the user agent must determine the value of the attribute for
 the template element and use it as the value for the current element.
 The template value is derived from recursive cross-references if
 required. The initial value for the attribute is only substituted
 after all valid URL references are exhausted.

- If the current element has no child elements other than [descriptive
 elements](struct.html#TermDescriptiveElement), the user agent must generate a [shadow
 tree](struct.html#TermShadowTree) for this element, which must behave equivalently to a
 [use-element shadow
 tree](struct.html#TermUseElementShadowTree), except that the host is the current paint server
 element. The source elements in the [referenced document
 subtree](struct.html#TermReferencedDocumentSubtree) for the [element
 instances](struct.html#TermElementInstance) cloned into the shadow tree are:

 - the child content of the template element, if it has child elements
 other than [descriptive
 elements](struct.html#TermDescriptiveElement),
 - the source elements that are used, or would be used, to generate the
 template element's own shadow tree, otherwise.

When a paint-server element has a shadow tree, the [element
instances](struct.html#TermElementInstance) in that tree must be used in rendering the paint server
effect, as if they were the paint server element's own children.

The [use-element shadow
tree](struct.html#TermUseElementShadowTree) model for templating allows cloned content to inherit
different styles than the original. This behavior is newly defined in
SVG 2; SVG 1.1 did not define how styles applied to inherited paint
server content.

## 14.2. Gradients

Gradients consist of smooth color transitions between points on a
drawing surface. SVG provides for two types of gradients:

- [linear gradients](#LinearGradients),
- [radial gradients](#RadialGradients).

Once a gradient is defined, a [graphics
element](struct.html#TermGraphicsElement) can be filled or stroked with
the gradient by setting the
[fill](painting.html#FillProperty) or
[stroke](painting.html#StrokeProperty) properties to reference the gradient.

Color transitions for linear and radial gradients are defined by a
series of color [stops](#GradientStops) along a gradient vector. A
gradient normal defines how the colors in a vector are painted to the
surface. For a linear gradient, a normal is a line perpendicular to the
vector. For a radial gradient, a normal is a circle intersecting the
vector at a right angle. Each gradient normal is painted with one color
determined by the vector.

![Image of linear and radial gradients with vectors and normals
indicated.](images/pservers/gradient_vector_and_normal_alt.png)

Linear and radial gradients with the gradient vector indicated. The
vector consists of three stops shown by small circles. One gradient
normal is shown for each gradient.

For linear and radial gradients, the color value between two stops along
the gradient vector is the linear interpolation, per channel, of the
color for each stop, weighted by the distance from each stop. The
interpolation is performed in the [interpolation color
space](https://drafts.csswg.org/css-color-4/#interpolation-color-space)
given by the
[color-interpolation](painting.html#ColorInterpolationProperty) property.
\[[css-color-4](refs.html#ref-css-color-4)\]

$$V = C_{0} + \left( C_{1} - C_{0} \right)\left( \frac{D - O_{0}}{O_{1} - O_{0}} \right)$$

```

 $V = C0.rgba + (C1.rgba - C0.rgba) * ((D - C0.offset) / (C1.offset - C0.offset));
```

Where, for each channel:

- V is the interpolated result for that channel
- C~0~ is the stop color for the stop with the lowest offset
- O~0~ is the offset of C~0~
- C~1~ is the other stop color
- O~1~ is the offset of C~1~
- D is the distance along the gradient vector

When a [graphics element](struct.html#TermGraphicsElement) references a
gradient, conceptually the [graphics
element](struct.html#TermGraphicsElement) should take a copy of the
gradient vector with gradient normals and treat it as part of its own
geometry. Any transformations applied to the [graphics
element](struct.html#TermGraphicsElement) geometry also apply to the
copied gradient vector and gradient normals. Any gradient transforms
that are specified on the reference gradient are applied before any
[graphics element](struct.html#TermGraphicsElement) transformations are
applied to the gradient.

### 14.2.1. Definitions

[gradient element]
: A gradient element is one that defines a gradient paint server. This
 specification defines the following gradient elements:
 ['[`linearGradient`](#elementdef-linearGradient)'] and
 ['[`radialGradient`](#elementdef-radialGradient)'].

### 14.2.2. Linear gradients

Linear gradients are
defined by a
['[`linearGradient`](#elementdef-linearGradient)'] element.

::: element-summary-name
['[`linearGradient`]']

Categories:
: [Gradient
 element](#TermGradientElement), [never-rendered
 element](render.html#TermNeverRenderedElement), [paint server
 element](painting.html#TermPaintServerElement)

Content model:
: Any number of the following elements, in any order:
 - [descriptive
 elements](struct.html#TermDescriptiveElement)[ ---
 ['[`desc`](struct.html#elementdef-desc)'],
 ['[`title`](struct.html#elementdef-title)'],
 ['[`metadata`](struct.html#elementdef-metadata)']]

 [[animate](https://w3c.github.io/svgwg/specs/animations/#AnimateElement)],
 [[animateTransform](https://w3c.github.io/svgwg/specs/animations/#AnimateTransformElement)],
 [[`script`](interact.html#elementdef-script)],
 [[set](https://w3c.github.io/svgwg/specs/animations/#SetElement)],
 [[`stop`](#elementdef-stop)],
 [[`style`](styling.html#elementdef-style)]

Attributes:

: - [core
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
 - [deprecated xlink attributes](linking.html#XLinkRefAttrs)[ ---
 ['[`xlink:href`](linking.html#XLinkHrefAttribute)'],
 ['[`xlink:title`](linking.html#XLinkTitleAttribute)']]
 - ['[x1](#LinearGradientElementX1Attribute)']
 - ['[y1](#LinearGradientElementY1Attribute)']
 - ['[x2](#LinearGradientElementX2Attribute)']
 - ['[y2](#LinearGradientElementY2Attribute)']
 - ['[gradientUnits](#LinearGradientElementGradientUnitsAttribute)']
 - ['[gradientTransform](#LinearGradientElementGradientTransformAttribute)']
 - ['[spreadMethod](#LinearGradientElementSpreadMethodAttribute)']
 - ['[href](#LinearGradientElementHrefAttribute)']

DOM Interfaces:

: - [`SVGLinearGradientElement`](#svglineargradientelement)

#### 14.2.2.1. Attributes

Note that the
['[x1](#LinearGradientElementX1Attribute)'],['[y1](#LinearGradientElementY1Attribute)'],
['[x2](#LinearGradientElementX2Attribute)']
and
['[y2](#LinearGradientElementY2Attribute)']
attributes on a
['[`linearGradient`](#elementdef-linearGradient)'] are not presentation attributes;
the used value is not affected by CSS styles. The
['[gradientTransform](#LinearGradientElementGradientTransformAttribute)']
attribute is a presentation attribute for the
[transform](coords.html#TransformProperty) property.

[gradientUnits]

: Defines the coordinate system for attributes
 ['[x1](#LinearGradientElementX1Attribute)'],
 ['[y1](#LinearGradientElementY1Attribute)'],
 ['[x2](#LinearGradientElementX2Attribute)']
 and
 ['[y2](#LinearGradientElementY2Attribute)'].

 Value
 : userSpaceOnUse \| objectBoundingBox

 [initial value](types.html#TermInitialValue)
 : objectBoundingBox

 [Animatable](https://w3c.github.io/svgwg/specs/animations/#Animatable)
 : yes

 userSpaceOnUse

 : If [gradientUnits=\"userSpaceOnUse\"],
 ['[x1](#LinearGradientElementX1Attribute)'],
 ['[y1](#LinearGradientElementY1Attribute)'],
 ['[x2](#LinearGradientElementX2Attribute)'],
 and
 ['[y2](#LinearGradientElementY2Attribute)']
 represent values in the coordinate system that results from
 taking the current user coordinate system in place at the time
 when the gradient element is referenced (i.e., the user
 coordinate system for the element referencing the gradient
 element via a
 [fill](painting.html#FillProperty) or
 [stroke](painting.html#StrokeProperty) property) and then applying
 the transform specified by attribute
 ['[gradientTransform](#LinearGradientElementGradientTransformAttribute)'].
 Percentages represent values relative to the current SVG
 viewport.

 objectBoundingBox

 : If [gradientUnits=\"objectBoundingBox\"], the user
 coordinate system for attributes
 ['[x1](#LinearGradientElementX1Attribute)'],
 ['[y1](#LinearGradientElementY1Attribute)'],
 ['[x2](#LinearGradientElementX2Attribute)']
 and
 ['[y2](#LinearGradientElementY2Attribute)']
 is established using the bounding box of the element to which
 the gradient is applied (see [Object bounding box
 units](coords.html#ObjectBoundingBox)) and then applying the
 transform specified by attribute
 ['[gradientTransform](#LinearGradientElementGradientTransformAttribute)'].
 Percentages represent values relative to the bounding box for
 the object.

 When [gradientUnits=\"objectBoundingBox\"] and
 ['[gradientTransform](#LinearGradientElementGradientTransformAttribute)']
 is the identity matrix, the normal of the linear gradient is
 perpendicular to the gradient vector in object bounding box
 space (i.e., the abstract coordinate system where (0,0) is at
 the top/left of the object bounding box and (1,1) is at the
 bottom/right of the object bounding box). When the object's
 bounding box is not square, the gradient normal which is
 initially perpendicular to the gradient vector within object
 bounding box space may render non-perpendicular relative to the
 gradient vector in user space. If the gradient vector is
 parallel to one of the axes of the bounding box, the gradient
 normal will remain perpendicular. This transformation is due to
 application of the non-uniform scaling transformation from
 bounding box space to user coordinate system.

[gradientTransform]

: Contains the definition of an optional additional transformation
 from the gradient coordinate system onto the target coordinate
 system (i.e., [\'userSpaceOnUse\'] or
 [\'objectBoundingBox\']). This allows for things such
 as skewing the gradient. This additional transformation matrix is
 post-multiplied to (i.e., inserted to the right of) any previously
 defined transformations, including the implicit transformation
 necessary to convert from [object bounding box
 units](coords.html#ObjectBoundingBox) to user coordinate system.

 Value
 : [\<transform-list\>](https://drafts.csswg.org/css-transforms/#typedef-transform-list)

 [initial value](types.html#TermInitialValue)
 : identity transform

 [Animatable](https://w3c.github.io/svgwg/specs/animations/#Animatable)
 : yes

[x1]

: ['[x1](#LinearGradientElementX1Attribute)'],
 ['[y1](#LinearGradientElementY1Attribute)'],
 ['[x2](#LinearGradientElementX2Attribute)']
 and
 ['[y2](#LinearGradientElementY2Attribute)']
 define a *gradient vector* for the linear gradient. This *gradient
 vector* provides starting and ending points onto which the [gradient
 stops](#GradientStops) are mapped. The values of
 ['[x1](#LinearGradientElementX1Attribute)'],
 ['[y1](#LinearGradientElementY1Attribute)'],
 ['[x2](#LinearGradientElementX2Attribute)']
 and
 ['[y2](#LinearGradientElementY2Attribute)']
 can be either numbers or percentages.

 Value
 : [\<length\>](https://www.w3.org/TR/css3-values/#lengths)

 [initial value](types.html#TermInitialValue)
 : 0%

 [Animatable](https://w3c.github.io/svgwg/specs/animations/#Animatable)
 : yes

[y1]

: See
 ['[x1](#LinearGradientElementX1Attribute)'].

 Value
 : [\<length\>](https://www.w3.org/TR/css3-values/#lengths)

 [initial value](types.html#TermInitialValue)
 : 0%

 [Animatable](https://w3c.github.io/svgwg/specs/animations/#Animatable)
 : yes

[x2]

: See
 ['[x1](#LinearGradientElementX1Attribute)'].

 Value
 : [\<length\>](https://www.w3.org/TR/css3-values/#lengths)

 [initial value](types.html#TermInitialValue)
 : 100%

 [Animatable](https://w3c.github.io/svgwg/specs/animations/#Animatable)
 : yes

[y2]

: See
 ['[x1](#LinearGradientElementX1Attribute)'].

 Value
 : [\<length\>](https://www.w3.org/TR/css3-values/#lengths)

 [initial value](types.html#TermInitialValue)
 : 0%

 [Animatable](https://w3c.github.io/svgwg/specs/animations/#Animatable)
 : yes

[spreadMethod]

: Indicates what happens if the gradient starts or ends inside the
 bounds of the *target rectangle*.

 Value
 : pad \| reflect \| repeat

 [initial value](types.html#TermInitialValue)
 : pad

 [Animatable](https://w3c.github.io/svgwg/specs/animations/#Animatable)
 : yes

 pad
 : Use the terminal colors of the gradient to fill the remainder of
 the target region.

 reflect
 : Reflect the gradient pattern start-to-end, end-to-start,
 start-to-end, etc. continuously until the *target rectangle* is
 filled.

 repeat
 : Repeat the gradient pattern start-to-end, start-to-end,
 start-to-end, etc. continuously until the target region is
 filled.

 ::: figure
 ![Image of the three possible values for
 \'spreadMethod\'.](images/pservers/spread_method.png)
 Illustration of the three possible values for [spreadMethod],
 from left to right: pad, reflect, repeat. The gradient vector spans
 from 40% to 60% of the bounding box width.
 :::

[href]

: A [URL
 reference](linking.html#TermURLReference) to a template gradient element; to be valid, the
 reference must be to a different
 ['[`linearGradient`](#elementdef-linearGradient)'] or a
 ['[`radialGradient`](#elementdef-radialGradient)'] element.

 Refer to the process for [using paint servers as
 templates](#PaintServerTemplates), and to the common handling
 defined for [URL reference attributes](linking.html#linkRefAttrs)
 and [deprecated XLink attributes](linking.html#XLinkRefAttrs).

 The specified attributes that will be copied from the template are:

 - ['[x1](#LinearGradientElementX1Attribute)']
 - ['[y1](#LinearGradientElementY1Attribute)']
 - ['[x2](#LinearGradientElementX2Attribute)']
 - ['[y2](#LinearGradientElementY2Attribute)']
 - ['[gradientTransform](#LinearGradientElementGradientTransformAttribute)']
 - ['[gradientUnits](#LinearGradientElementGradientUnitsAttribute)']
 - ['[spreadMethod](#LinearGradientElementSpreadMethodAttribute)']

 Value
 : URL [\[URL\]](types.html#attribute-url)

 [initial value](types.html#TermInitialValue)
 : empty

 [Animatable](https://w3c.github.io/svgwg/specs/animations/#Animatable)
 : yes

#### 14.2.2.2. Notes on linear gradients

If
['[x1](#LinearGradientElementX1Attribute)']
=
['[x2](#LinearGradientElementX2Attribute)']
and
['[y1](#LinearGradientElementY1Attribute)']
=
['[y2](#LinearGradientElementY2Attribute)'],
then the area to be painted will be painted as a single color using the
color and opacity of the last [gradient stop](#GradientStops).

[Example
lingrad01] shows how to fill a rectangle by referencing a
linear gradient paint server.

```
<?xml version="1.0" standalone="no"?>
<svg xmlns="http://www.w3.org/2000/svg"
 version="1.1"
 viewBox="0 0 300 200" >

 <title>Example lingrag01</title>
 <desc>Fill a rectangle using a linear-gradient paint server.</desc>

 <defs>
 <linearGradient id="MyGradient">
 <stop offset="5%" stop-color="#A8F" />
 <stop offset="95%" stop-color="#FDC" />
 </linearGradient>
 </defs>

 <!-- The rectangle is filled using a linear-gradient paint server -->
 <rect fill="url(#MyGradient)"
 stroke="black"
 stroke-width="2"
 x="25" y="25" width="250" height="150"/>
</svg>
```

![Example lingrad01 --- Fill a rectangle by referencing a linear
gradient paint server](images/pservers/lingrad01.png)

Example lingrad01

[View this example as SVG (SVG-enabled browsers
only)](images/pservers/lingrad01.svg)

:::::::::: ready-for-wider-review
### 14.2.3. Radial gradients

Radial gradients are
defined by a
['[`radialGradient`](#elementdef-radialGradient)'] element.

::: element-summary-name
['[`radialGradient`]']

Categories:
: [Gradient
 element](#TermGradientElement), [never-rendered
 element](render.html#TermNeverRenderedElement), [paint server
 element](painting.html#TermPaintServerElement)

Content model:
: Any number of the following elements, in any order:
 - [descriptive
 elements](struct.html#TermDescriptiveElement)[ ---
 ['[`desc`](struct.html#elementdef-desc)'],
 ['[`title`](struct.html#elementdef-title)'],
 ['[`metadata`](struct.html#elementdef-metadata)']]

 [[animate](https://w3c.github.io/svgwg/specs/animations/#AnimateElement)],
 [[animateTransform](https://w3c.github.io/svgwg/specs/animations/#AnimateTransformElement)],
 [[`script`](interact.html#elementdef-script)],
 [[set](https://w3c.github.io/svgwg/specs/animations/#SetElement)],
 [[`stop`](#elementdef-stop)],
 [[`style`](styling.html#elementdef-style)]

Attributes:

: - [core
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
 - [deprecated xlink attributes](linking.html#XLinkRefAttrs)[ ---
 ['[`xlink:href`](linking.html#XLinkHrefAttribute)'],
 ['[`xlink:title`](linking.html#XLinkTitleAttribute)']]
 - ['[cx](#RadialGradientElementCXAttribute)']
 - ['[cy](#RadialGradientElementCYAttribute)']
 - ['[r](#RadialGradientElementRAttribute)']
 - ['[fx](#RadialGradientElementFXAttribute)']
 - ['[fy](#RadialGradientElementFYAttribute)']
 - ['[fr](#RadialGradientElementFRAttribute)']
 - ['[gradientUnits](#RadialGradientElementGradientUnitsAttribute)']
 - ['[gradientTransform](#RadialGradientElementGradientTransformAttribute)']
 - ['[spreadMethod](#RadialGradientElementSpreadMethodAttribute)']
 - ['[href](#RadialGradientElementHrefAttribute)']

DOM Interfaces:

: - [`SVGRadialGradientElement`](#svgradialgradientelement)

#### 14.2.3.1. Attributes

Note that the
['[cx](#RadialGradientElementCXAttribute)'],['[cy](#RadialGradientElementCYAttribute)'],
and
['[r](#RadialGradientElementRAttribute)']
attributes on a
['[`radialGradient`](#elementdef-radialGradient)'] are not presentation attributes;
the used value is not affected by CSS styles. The
['[gradientTransform](#RadialGradientElementGradientTransformAttribute)']
attribute is a presentation attribute for the
[transform](coords.html#TransformProperty) property.

[gradientUnits] = \"[userSpaceOnUse \| objectBoundingBox]\"

: Defines the coordinate system for attributes
 ['[cx](#RadialGradientElementCXAttribute)'],
 ['[cy](#RadialGradientElementCYAttribute)'],
 ['[r](#RadialGradientElementRAttribute)'],
 ['[fx](#RadialGradientElementFXAttribute)'],
 ['[fy](#RadialGradientElementFYAttribute)'],
 and
 ['[fr](#RadialGradientElementFRAttribute)'].

 [initial value](types.html#TermInitialValue)
 : objectBoundingBox

 [Animatable](https://w3c.github.io/svgwg/specs/animations/#Animatable)
 : yes

 userSpaceOnUse

 : If [gradientUnits=\"userSpaceOnUse\"],
 ['[cx](#RadialGradientElementCXAttribute)'],
 ['[cy](#RadialGradientElementCYAttribute)'],
 ['[r](#RadialGradientElementRAttribute)'],
 ['[fx](#RadialGradientElementFXAttribute)'],
 ['[fy](#RadialGradientElementFYAttribute)'],
 and
 ['[fr](#RadialGradientElementFRAttribute)']
 represent values in the coordinate system that results from
 taking the current user coordinate system in place at the time
 when the gradient element is referenced (i.e., the user
 coordinate system for the element referencing the gradient
 element via a
 [fill](painting.html#FillProperty) or
 [stroke](painting.html#StrokeProperty) property) and then applying
 the transform specified by attribute
 ['[gradientTransform](#RadialGradientElementGradientTransformAttribute)'].
 Percentages represent values relative to the current SVG
 viewport.

 objectBoundingBox

 : If [gradientUnits=\"objectBoundingBox\"], the user
 coordinate system for attributes
 ['[cx](#RadialGradientElementCXAttribute)'],
 ['[cy](#RadialGradientElementCYAttribute)'],
 ['[r](#RadialGradientElementRAttribute)'],
 ['[fx](#RadialGradientElementFXAttribute)'],
 ['[fy](#RadialGradientElementFYAttribute)'],
 and
 ['[fr](#RadialGradientElementFRAttribute)']
 is established using the bounding box of the element to which
 the gradient is applied (see [Object bounding box
 units](coords.html#ObjectBoundingBox)) and then applying the
 transform specified by attribute
 ['[gradientTransform](#RadialGradientElementGradientTransformAttribute)'].
 Percentages represent values relative to the bounding box for
 the object.

 When [gradientUnits=\"objectBoundingBox\"] and
 ['[gradientTransform](#RadialGradientElementGradientTransformAttribute)']
 is the identity matrix, then the rings of the radial gradient
 are circular with respect to the object bounding box space
 (i.e., the abstract coordinate system where (0,0) is at the
 top/left of the object bounding box and (1,1) is at the
 bottom/right of the object bounding box). When the object's
 bounding box is not square, the rings that are conceptually
 circular within object bounding box space will render as
 elliptical due to application of the non-uniform scaling
 transformation from bounding box space to user coordinate
 system.

[gradientTransform] = \"[[\<transform-list\>](https://drafts.csswg.org/css-transforms/#typedef-transform-list)]\"

: Contains the definition of an optional additional transformation
 from the gradient coordinate system onto the target coordinate
 system (i.e., [\'userSpaceOnUse\'] or
 [\'objectBoundingBox\']). This allows for things such
 as skewing the gradient. This additional transformation matrix is
 post-multiplied to (i.e., inserted to the right of) any previously
 defined transformations, including the implicit transformation
 necessary to convert from [object bounding box
 units](coords.html#ObjectBoundingBox) to user coordinate system.

 [initial value](types.html#TermInitialValue)
 : identity transform

 [Animatable](https://w3c.github.io/svgwg/specs/animations/#Animatable)
 : yes

[cx] = \"[[\<length\>](https://www.w3.org/TR/css3-values/#lengths)]\"

: ['[cx](#RadialGradientElementCXAttribute)'],
 ['[cy](#RadialGradientElementCYAttribute)']
 and
 ['[r](#RadialGradientElementRAttribute)']
 define the end circle for the radial gradient. The gradient will be
 drawn such that the 100% [gradient stop](#GradientStops) is mapped
 to the perimeter of this end circle.

 [initial value](types.html#TermInitialValue)
 : 50%

 [Animatable](https://w3c.github.io/svgwg/specs/animations/#Animatable)
 : yes

[cy] = \"[[\<length\>](https://www.w3.org/TR/css3-values/#lengths)]\"

: See
 ['[cx](#RadialGradientElementCXAttribute)'].

 [initial value](types.html#TermInitialValue)
 : 50%

 [Animatable](https://w3c.github.io/svgwg/specs/animations/#Animatable)
 : yes

[r] = \"[[\<length\>](https://www.w3.org/TR/css3-values/#lengths)]\"

: See
 ['[cx](#RadialGradientElementCXAttribute)'].

 A negative value is an error (see [Error
 processing](conform.html#ErrorProcessing)).

 [initial value](types.html#TermInitialValue)
 : 50%

 [Animatable](https://w3c.github.io/svgwg/specs/animations/#Animatable)
 : yes

[fx] = \"[[\<length\>](https://www.w3.org/TR/css3-values/#lengths)]\"

: ['[fx](#RadialGradientElementFXAttribute)'],
 ['[fy](#RadialGradientElementFYAttribute)'],
 and
 ['[fr](#RadialGradientElementFRAttribute)']
 define the start circle for the radial gradient. The gradient will
 be drawn such that the 0% [gradient stop](#GradientStops) is mapped
 to the perimeter of this start circle.

 [initial value](types.html#TermInitialValue)
 : 50%

 [Animatable](https://w3c.github.io/svgwg/specs/animations/#Animatable)
 : yes

 If the element references an element that specifies a value for
 \'fx\', then the value of \'fx\' is inherited from the referenced
 element.

 ::: figure
 ![Diagram of various radial gradient
 attributes.](images/pservers/radial_gradient_dimensions.png)
 This diagram shows how the geometric attributes are defined for the
 case where
 ['[fr](#RadialGradientElementFRAttribute)']
 is 50% of
 ['[r](#RadialGradientElementRAttribute)'].
 The small circle marks the center of the outermost circle
 (['[cx](#RadialGradientElementCXAttribute)'],['[cy](#RadialGradientElementCYAttribute)']),
 while the cross marks the center of the innermost circle
 (['[fx](#RadialGradientElementFXAttribute)'],['[fy](#RadialGradientElementFYAttribute)']).
 The dashed lines show two gradient vectors. Vectors connect
 corresponding points on the inner and outer most circles. The region
 outside the outer circle is painted with the last
 [stop-color](#StopColorProperty) while the region inside
 the inner circle is painted with the first
 [stop-color](#StopColorProperty).
 :::

[fy] = \"[[\<length\>](https://www.w3.org/TR/css3-values/#lengths)]\"

: See
 ['[fx](#RadialGradientElementFXAttribute)'].

 [initial value](types.html#TermInitialValue)
 : 50%

 [Animatable](https://w3c.github.io/svgwg/specs/animations/#Animatable)
 : yes

 If the element references an element that specifies a value for
 \'fy\', then the value of \'fy\' is inherited from the referenced
 element.

[fr] = \"[[\<length\>](https://www.w3.org/TR/css3-values/#lengths)]\"

: New in SVG 2. Added to align with Canvas.

 ['[fr](#RadialGradientElementFRAttribute)']
 is the radius of the focal circle. See
 ['[fx](#RadialGradientElementFXAttribute)'].

 A negative value is an error (see [Error
 processing](conform.html#ErrorProcessing)).

 [initial value](types.html#TermInitialValue)
 : 0%, see below

 [Animatable](https://w3c.github.io/svgwg/specs/animations/#Animatable)
 : yes

 If the attribute is not specified, the effect is as if a value of
 [\'0%\'] were specified. If the element references an
 element that specifies a value for \'fr\', then the value of \'fr\'
 is inherited from the referenced element.

 :::
 SVG 2 Requirement:
 Allow specifying focal circle radius in radial gradients.
 Resolution:
 [Add an ['fr'] attribute to
 ['radialGradient']\> for SVG
 2.](https://www.w3.org/2011/07/29-svg-minutes.html#item06)
 Purpose:
 To align with Canvas. The zero-offset stop would be along the circle
 defined by the ['fx'], ['fy'] and
 ['fr'] attributes.
 Owner:
 Erik
 ([ACTION-3098](https://www.w3.org/Graphics/SVG/WG/track/actions/3098))
 :::

[spreadMethod] = \"pad \| reflect \| repeat\"

: Indicates what happens if the gradient starts or ends inside the
 bounds of the object(s) being painted by the gradient. Has the same
 values and meanings as the
 ['[spreadMethod](#LinearGradientElementSpreadMethodAttribute)']
 attribute on
 ['[`linearGradient`](#elementdef-linearGradient)'] element.

 [initial value](types.html#TermInitialValue)
 : pad

 [Animatable](https://w3c.github.io/svgwg/specs/animations/#Animatable)
 : yes

[href] = [\[URL\]](types.html#attribute-url)

: A [URL
 reference](linking.html#TermURLReference) to a template gradient element; to be valid, the
 reference must be to a
 ['[`linearGradient`](#elementdef-linearGradient)'] element or a different
 ['[`radialGradient`](#elementdef-radialGradient)'] element.

 Refer to the process for [using paint servers as
 templates](#PaintServerTemplates), and to the common handling
 defined for [URL reference attributes](linking.html#linkRefAttrs)
 and [deprecated XLink attributes](linking.html#XLinkRefAttrs).

 The specified attributes that will be copied from the template are:

 - ['[cx](#RadialGradientElementCXAttribute)']
 - ['[cy](#RadialGradientElementCYAttribute)']
 - ['[r](#RadialGradientElementRAttribute)']
 - ['[fx](#RadialGradientElementFXAttribute)']
 - ['[fy](#RadialGradientElementFYAttribute)']
 - ['[fr](#RadialGradientElementFRAttribute)']
 - ['[gradientTransform](#RadialGradientElementGradientTransformAttribute)']
 - ['[gradientUnits](#RadialGradientElementGradientUnitsAttribute)']
 - ['[spreadMethod](#RadialGradientElementSpreadMethodAttribute)']

 Refer to the common handling defined for [URL reference
 attributes](linking.html#linkRefAttrs) and [deprecated XLink
 attributes](linking.html#XLinkRefAttrs).

 [initial value](types.html#TermInitialValue)
 : empty

 [Animatable](https://w3c.github.io/svgwg/specs/animations/#Animatable)
 : yes

SVG 2 Requirement:

Clarify radial gradients with focal point on the circle.

Resolution:

[When the focal point is on the circle edge, with repeat, then the
distance between the first and last stop for the repeating colors is 0
and the paint should generate a color that is the average of all the
gradient stops.](https://www.w3.org/2011/07/29-svg-minutes.html#item05)

Purpose:

To improve interoperability of radial gradients.

Owner:

Erik
([ACTION-3097](https://www.w3.org/Graphics/SVG/WG/track/actions/3097))

Note:

SVG 1.1 does not define what to do when the focal point is on the circle
edge, with \'repeat\'. The distance between the first and last stop for
the repeating colors is 0. It was resolved that the paint should
generate a color that is the weighted average (by offset) of all the
gradient stops.

#### 14.2.3.2. Notes on radial gradients

Changed in SVG 2. SVG 1.1 required that the focal point, if outside the
end circle, be moved to be on the end circle. The change was made to
align with Canvas.

Allowing the focal point to lie outside the end circle was resolved at
the [Rigi Kaltbad working group
meeting](https://www.w3.org/2012/09/19-svg-minutes.html#item01).

If the start circle defined by
['[fx](#RadialGradientElementFXAttribute)'],
['[fy](#RadialGradientElementFYAttribute)']
and
['[fr](#RadialGradientElementFRAttribute)']
lies outside the end circle defined by
['[cx](#RadialGradientElementCXAttribute)'],
['[cy](#RadialGradientElementCYAttribute)'],
and
['[r](#RadialGradientElementRAttribute)'],
effectively a cone is created, touched by the two circles. Areas outside
the cone stay untouched by the gradient (transparent black).

If the start circle fully overlaps with the end circle, no gradient is
drawn. The area stays untouched (transparent black).

![Image of a radial gradient with the focal (start circle) outside the
start circle.](images/pservers/radial_gradient_focus_reflect.png)

A radial gradient with the focal (start) circle outside the end circle.
The focal circle is the smaller circle on the right. The gradient has
[spreadMethod=\"reflect\"].

![Image of two radial gradients, one with the focus just inside the
circumference and one with the focus on the
circumference.](images/pservers/radial_gradient_focus.png)

Two radial gradients with [spreadMethod=\"repeat\"]. On the
left, the focal point is just inside the right side of the circle
defined by
['[cx](#RadialGradientElementCXAttribute)'],
['[cy](#RadialGradientElementCYAttribute)'],
and
['[r](#RadialGradientElementRAttribute)'].
On the right, the focal point is on the circle. In this case, the area
painted to the right of the circumference has a fill equal to the
weighted average of the colors in the gradient vector.

The treatment of the area to the right of the gradient in the right-hand
side of the above figure is different from that of Canvas where the area
would be transparent black. The difference is to maintain compatibility
with SVG 1.1.

The color space for the weighted average is the same as in which the
gradient is interpolated. See [Rigi Kaltbad working group
meeting](https://www.w3.org/2012/09/19-svg-minutes.html#item01).

[Example
radgrad01] shows how to fill a rectangle by referencing a
radial gradient paint server.

```
<?xml version="1.0" standalone="no"?>
<svg xmlns="http://www.w3.org/2000/svg"
 viewBox="0 0 300 200" >
 <title>Example radgrad01</title>
 <desc>Fill a rectangle by referencing a radial gradient paint server.</desc>

 <defs>
 <radialGradient id="MyGradient"
 gradientUnits="userSpaceOnUse"
 cx="150" cy="100"
 r="100">
 <stop offset="0%" stop-color="#A8F" />
 <stop offset="50%" stop-color="#FDC" />
 <stop offset="100%" stop-color="#A8F" />
 </radialGradient>
 </defs>

 <!-- The rectangle is filled using a radial gradient paint server -->
 <rect fill="url(#MyGradient)"
 stroke="black"
 stroke-width="2"
 x="25" y="25" width="250" height="150"/>
</svg>
```

![Example radgrad01 --- Fill a rectangle by referencing a radial
gradient paint server](images/pservers/radgrad01.png)

Example radgrad01

[View this example as SVG (SVG-enabled browsers
only)](images/pservers/radgrad01.svg)

### 14.2.4. Gradient stops

The vector of colors to use in a
gradient is defined by the
['[`stop`](#elementdef-stop)'] elements that are child elements
to a
['[`linearGradient`](#elementdef-linearGradient)'], or
['[`radialGradient`](#elementdef-radialGradient)'] element.

In SVG 1.1, the above read: \"The ramp of colors\...\" but \"ramp\" is
used nowhere else in this section.

::: element-summary-name
['[`stop`]']

Categories:
: None

Content model:
: Any number of the following elements, in any order:

 [[animate](https://w3c.github.io/svgwg/specs/animations/#AnimateElement)],
 [[`script`](interact.html#elementdef-script)],
 [[set](https://w3c.github.io/svgwg/specs/animations/#SetElement)],
 [[`style`](styling.html#elementdef-style)]

Attributes:

: - [core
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
 - ['[offset](#StopElementOffsetAttribute)']

DOM Interfaces:

: - [`SVGStopElement`](#svgstopelement)

#### 14.2.4.1. Attributes

[offset]

: Indicates were the gradient stop is placed. For linear gradients,
 the
 ['[offset](#StopElementOffsetAttribute)']
 attribute represents a location along the *gradient vector*. For
 radial gradients, it represents a fractional distance from the edge
 of the innermost/smallest circle to the edge of the
 outermost/largest circle.

 Value
 : [\<number\>](https://www.w3.org/TR/css3-values/#numbers) \|
 [\<percentage\>](https://www.w3.org/TR/css3-values/#percentages)

 [initial value](types.html#TermInitialValue)
 : 0

 [Animatable](https://w3c.github.io/svgwg/specs/animations/#Animatable)
 : yes

 [\<number\>](https://www.w3.org/TR/css3-values/#numbers)
 : A number usually ranging from 0 to 1.

 [\<percentage\>](https://www.w3.org/TR/css3-values/#percentages)
 : A percentage usually ranging from 0% to 100%.

#### 14.2.4.2. Properties

'[stop-color]'

: The [stop-color](#StopColorProperty) property indicates
 what color to use at that gradient stop. The keyword
 [currentColor] and other color syntaxes can be
 specified in the same manner as within a
 [\<paint\>](painting.html#SpecifyingPaint) specification for the
 [fill](painting.html#FillProperty) and
 [stroke](painting.html#StrokeProperty) properties.

 With respect to gradients, SVG treats the \'transparent\' keyword
 differently than CSS. SVG does not calculate gradients in
 pre-multiplied space, so \'transparent\' really means transparent
 black. Specifying a [stop-color](#StopColorProperty) with
 the value \'transparent\' is equivalent to specifying a
 [stop-color](#StopColorProperty) with the value \'black\'
 and a [stop-opacity](#StopOpacityProperty) with the value
 \'0\'.

 Value
 : \<'[color](painting.html#ColorProperty)'\>

 Initial
 : black

 Applies to
 : ['[`stop`](#elementdef-stop)'] elements

 Inherited
 : no

 Percentages
 : N/A

 Media
 : visual

 [Animatable](https://w3c.github.io/svgwg/specs/animations/#Animatable)
 : yes

'[stop-opacity]'

: The [stop-opacity](#StopOpacityProperty) property defines
 the opacity of a given gradient stop. [ The opacity value used for
 the gradient calculation is the product of the value of
 [stop-opacity](#StopOpacityProperty) and the opacity of
 the value of [stop-color](#StopColorProperty). For
 [stop-color](#StopColorProperty) value types of that
 don't include explicit opacity information, the opacity of that
 component must be treated as 1.]

 Value
 : \<'[opacity](render.html#ObjectAndGroupOpacityProperties)'\>

 Initial
 : 1

 Applies to
 : ['[`stop`](#elementdef-stop)'] elements

 Inherited
 : no

 Percentages
 : N/A

 Media
 : visual

 Computed value
 : the specified value converted to a number, clamped to the range
 \[0,1\]

 [Animatable](https://w3c.github.io/svgwg/specs/animations/#Animatable)
 : yes

 \<number\>
 : The opacity of the [stop-color](#StopColorProperty).
 Any values outside the range 0.0 (fully transparent) to 1.0
 (fully opaque) must be clamped to this range.

 \<percentage\>
 : The opacity of the [stop-color](#StopColorProperty)
 expressed as a percentage of the range 0 to 1.

#### 14.2.4.3. Notes on gradient stops

- Gradient offset values less than 0 (or less than 0%) are rounded up to
 0%. Gradient offset values greater than 1 (or greater than 100%) are
 rounded down to 100%.

- It is necessary that at least two stops defined to have a gradient
 effect. If no stops are defined, then painting shall occur as if
 \'none\' were specified as the paint style. If one stop is defined,
 then paint with the solid color fill using the color defined for that
 gradient stop.

- Each gradient offset value is required to be equal to or greater than
 the previous gradient stop's offset value. If a given gradient stop's
 offset value is not equal to or greater than all previous offset
 values, then the offset value is adjusted to be equal to the largest
 of all previous offset values.

- If two gradient stops have the same offset value, then the latter
 gradient stop controls the color value at the overlap point. In
 particular:

 <stop offset="0" stop-color="white"/>
 <stop offset=".2" stop-color="red"/>
 <stop offset=".2" stop-color="blue"/>
 <stop offset="1" stop-color="black"/>

 will have approximately the same effect as:

 <stop offset="0" stop-color="white"/>
 <stop offset=".1999999999" stop-color="red"/>
 <stop offset=".2" stop-color="blue"/>
 <stop offset="1" stop-color="black"/>

 which is a gradient that goes smoothly from white to red, then
 abruptly shifts from red to blue, and then goes smoothly from blue to
 black.

## 14.3. Patterns

A pattern is used to
[fill](painting.html#FillProperty) or
[stroke](painting.html#StrokeProperty) an object using a pre-defined graphic
object which can be replicated (\"tiled\") at fixed intervals in *x* and
*y* to cover the areas to be painted. Patterns are defined using a
['[`pattern`](#elementdef-pattern)'] element and then referenced by
properties [fill](painting.html#FillProperty) and
[stroke](painting.html#StrokeProperty) on a given [graphics
element](struct.html#TermGraphicsElement) to indicate that the given
element shall be filled or stroked with the pattern.

Attributes
['[x](#PatternElementXAttribute)'],
['[y](#PatternElementYAttribute)'],
['[width](#PatternElementWidthAttribute)'],
['[height](#PatternElementHeightAttribute)']
and
['[patternUnits](#PatternElementPatternUnitsAttribute)']
define a reference rectangle somewhere on the infinite canvas. The
reference rectangle has its top/left at (`x`, `y`)
and its bottom/right at
(`x` + `width`, `y` + `height`).
The tiling theoretically extends a series of such rectangles to infinity
in X and Y (positive and negative), with rectangles starting at
(`x` + m\*`width`, `y` + n\*
`height`) for each possible integer value for *m* and *n*.

::: element-summary-name
['[`pattern`]']

Categories:
: [Container element](struct.html#TermContainerElement),
 [never-rendered
 element](render.html#TermNeverRenderedElement), [paint server
 element](painting.html#TermPaintServerElement)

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
 ['[`linearGradient`](#elementdef-linearGradient)'],
 ['[`radialGradient`](#elementdef-radialGradient)'],
 ['[`pattern`](#elementdef-pattern)']]
 - [shape
 elements](shapes.html#TermShapeElement)[ ---
 ['[`circle`](shapes.html#elementdef-circle)'],
 ['[`ellipse`](shapes.html#elementdef-ellipse)'],
 ['[`line`](shapes.html#elementdef-line)'],
 ['[`path`](paths.html#elementdef-path)'],
 ['[`polygon`](shapes.html#elementdef-polygon)'],
 ['[`polyline`](shapes.html#elementdef-polyline)'],
 ['[`rect`](shapes.html#elementdef-rect)']]
 - [structural
 elements](struct.html#TermStructuralElement)[ ---
 ['[`defs`](struct.html#elementdef-defs)'],
 ['[`g`](struct.html#elementdef-g)'],
 ['[`svg`](struct.html#elementdef-svg)'],
 ['[`symbol`](struct.html#elementdef-symbol)'],
 ['[`use`](struct.html#elementdef-use)']]

 [[`a`](linking.html#elementdef-a)],
 [[clipPath](https://drafts.csswg.org/css-masking-1/#ClipPathElement)],
 [[filter](https://drafts.csswg.org/filter-effects-1/#FilterElement)],
 [[`foreignObject`](embedded.html#elementdef-foreignObject)],
 [[`image`](embedded.html#elementdef-image)],
 [[`marker`](painting.html#elementdef-marker)],
 [[mask](https://drafts.csswg.org/css-masking-1/#MaskElement)],
 [[`script`](interact.html#elementdef-script)],
 [[`style`](styling.html#elementdef-style)],
 [[`switch`](struct.html#elementdef-switch)],
 [[`text`](text.html#elementdef-text)],
 [[`view`](linking.html#elementdef-view)]

Attributes:

: - [core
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
 - [deprecated xlink attributes](linking.html#XLinkRefAttrs)[ ---
 ['[`xlink:href`](linking.html#XLinkHrefAttribute)'],
 ['[`xlink:title`](linking.html#XLinkTitleAttribute)']]
 - ['[viewBox](coords.html#ViewBoxAttribute)']
 - ['[preserveAspectRatio](coords.html#PreserveAspectRatioAttribute)']
 - ['[x](#PatternElementXAttribute)']
 - ['[y](#PatternElementYAttribute)']
 - ['[width](#PatternElementWidthAttribute)']
 - ['[height](#PatternElementHeightAttribute)']
 - ['[patternUnits](#PatternElementPatternUnitsAttribute)']
 - ['[patternContentUnits](#PatternElementPatternContentUnitsAttribute)']
 - ['[patternTransform](#PatternElementPatternTransformAttribute)']
 - ['[href](#PatternElementHrefAttribute)']

DOM Interfaces:

: - [`SVGPatternElement`](#svgpatternelement)

### 14.3.1. Attributes

Note that the
['[x](#PatternElementXAttribute)'],['[y](#PatternElementYAttribute)'],
['[width](#PatternElementWidthAttribute)']
and
['[height](#PatternElementHeightAttribute)']
attributes on a
['[`pattern`](#elementdef-pattern)'] are not presentation attributes;
the used value is not affected by CSS styles. The
['[patternTransform](#PatternElementPatternTransformAttribute)']
attribute is a presentation attribute for the
[transform](coords.html#TransformProperty) property.

[patternUnits]

: Defines the coordinate system for attributes
 ['[x](#PatternElementXAttribute)'],
 ['[y](#PatternElementYAttribute)'],
 ['[width](#PatternElementWidthAttribute)']
 and
 ['[height](#PatternElementHeightAttribute)'].

 Value
 : userSpaceOnUse \| objectBoundingBox

 [initial value](types.html#TermInitialValue)
 : objectBoundingBox

 [Animatable](https://w3c.github.io/svgwg/specs/animations/#Animatable)
 : yes

 userSpaceOnUse

 : If [patternUnits=\"userSpaceOnUse\"],
 ['[x](#PatternElementXAttribute)'],
 ['[y](#PatternElementYAttribute)'],
 ['[width](#PatternElementWidthAttribute)']
 and
 ['[height](#PatternElementHeightAttribute)']
 represent values in the coordinate system that results from
 taking the current user coordinate system in place at the time
 when the
 ['[`pattern`](#elementdef-pattern)'] element is referenced
 (i.e., the user coordinate system for the element referencing
 the
 ['[`pattern`](#elementdef-pattern)'] element via a
 [fill](painting.html#FillProperty) or
 [stroke](painting.html#StrokeProperty) property) and then applying
 the transform specified by attribute
 ['[patternTransform](#PatternElementPatternTransformAttribute)'].
 Percentages represent values relative to the current SVG
 viewport.

 objectBoundingBox

 : If [patternUnits=\"objectBoundingBox\"], the user
 coordinate system for attributes
 ['[x](#PatternElementXAttribute)'],
 ['[y](#PatternElementYAttribute)'],
 ['[width](#PatternElementWidthAttribute)']
 and
 ['[height](#PatternElementHeightAttribute)']
 is established using the bounding box of the element to which
 the pattern is applied (see [Object bounding box
 units](coords.html#ObjectBoundingBox)) and then applying the
 transform specified by attribute
 ['[patternTransform](#PatternElementPatternTransformAttribute)'].
 Percentages represent values relative to the bounding box for
 the object.

[patternContentUnits]

: Defines the coordinate system for the contents of the
 ['[`pattern`](#elementdef-pattern)']. Note that this attribute has
 no effect if attribute
 ['[viewBox](coords.html#ViewBoxAttribute)']
 is specified.

 Value
 : userSpaceOnUse \| objectBoundingBox

 [initial value](types.html#TermInitialValue)
 : userSpaceOnUse

 [Animatable](https://w3c.github.io/svgwg/specs/animations/#Animatable)
 : yes

 userSpaceOnUse

 : If [patternContentUnits=\"userSpaceOnUse\"], the
 user coordinate system for the contents of the
 ['[`pattern`](#elementdef-pattern)'] element is the coordinate
 system that results from taking the current user coordinate
 system in place at the time when the
 ['[`pattern`](#elementdef-pattern)'] element is referenced
 (i.e., the user coordinate system for the element referencing
 the
 ['[`pattern`](#elementdef-pattern)'] element via a
 [fill](painting.html#FillProperty) or
 [stroke](painting.html#StrokeProperty) property) and then applying
 the transform specified by attribute
 ['[patternTransform](#PatternElementPatternTransformAttribute)'].

 objectBoundingBox

 : If [patternContentUnits=\"objectBoundingBox\"], the
 user coordinate system for the contents of the
 ['[`pattern`](#elementdef-pattern)'] element is established
 using the bounding box of the element to which the pattern is
 applied (see [Object bounding box
 units](coords.html#ObjectBoundingBox)) and then applying the
 transform specified by attribute
 ['[patternTransform](#PatternElementPatternTransformAttribute)'].

[patternTransform]

: Contains the definition of an optional additional transformation
 from the pattern coordinate system onto the target coordinate system
 (i.e., [\'userSpaceOnUse\'] or
 [\'objectBoundingBox\']). This allows for things such
 as skewing the pattern tiles. This additional transformation matrix
 is post-multiplied to (i.e., inserted to the right of) any
 previously defined transformations, including the implicit
 transformation necessary to convert from [object bounding box
 units](coords.html#ObjectBoundingBox) to user coordinate system.

 Value
 : [\<transform-list\>](https://drafts.csswg.org/css-transforms/#typedef-transform-list)

 [initial value](types.html#TermInitialValue)
 : identity transform

 [Animatable](https://w3c.github.io/svgwg/specs/animations/#Animatable)
 : yes

[x]

: ['[x](#PatternElementXAttribute)'],
 ['[y](#PatternElementYAttribute)'],
 ['[width](#PatternElementWidthAttribute)']
 and
 ['[height](#PatternElementHeightAttribute)']
 indicate how the pattern tiles are placed and spaced. These
 attributes represent coordinates and values in the coordinate space
 specified by the combination of attributes
 ['[patternUnits](#PatternElementPatternUnitsAttribute)']
 and
 ['[patternTransform](#PatternElementPatternTransformAttribute)'].

 Value
 : [\<length\>](https://www.w3.org/TR/css3-values/#lengths)

 [initial value](types.html#TermInitialValue)
 : 0

 [Animatable](https://w3c.github.io/svgwg/specs/animations/#Animatable)
 : yes

[y]

: See
 ['[x](#PatternElementXAttribute)'].

 Value
 : [\<length\>](https://www.w3.org/TR/css3-values/#lengths)

 [initial value](types.html#TermInitialValue)
 : 0

 [Animatable](https://w3c.github.io/svgwg/specs/animations/#Animatable)
 : yes

[width]

: See
 ['[x](#PatternElementXAttribute)'].

 Value
 : [\<length \[0,∞\]\>](https://www.w3.org/TR/css3-values/#lengths)

 [initial value](types.html#TermInitialValue)
 : 0

 [Animatable](https://w3c.github.io/svgwg/specs/animations/#Animatable)
 : yes

 A value of zero disables rendering of the element (i.e., no paint is
 applied).

 A negative value is out of range, so the attribute is treated as its
 [initial
 value](types.html#TermInitialValue) (see [Attribute syntax](types.html#syntax)).

[height]

: See
 ['[x](#PatternElementXAttribute)'].

 Value
 : [\<length \[0,∞\]\>](https://www.w3.org/TR/css3-values/#lengths)

 [initial value](types.html#TermInitialValue)
 : 0

 [Animatable](https://w3c.github.io/svgwg/specs/animations/#Animatable)
 : yes

 A value of zero disables rendering of the element (i.e., no paint is
 applied).

 A negative value is out of range, so the attribute is treated as its
 [initial
 value](types.html#TermInitialValue) (see [Attribute syntax](types.html#syntax)).

[href]

: A [URL
 reference](linking.html#TermURLReference) to a template element, which must be a different
 ['[`pattern`](#elementdef-pattern)'] element to be valid.

 Refer to the process for [using paint servers as
 templates](#PaintServerTemplates), and to the common handling
 defined for [URL reference attributes](linking.html#linkRefAttrs)
 and [deprecated XLink attributes](linking.html#XLinkRefAttrs).

 The specified attributes that will be copied from the template are:

 - ['[x](#PatternElementXAttribute)']
 - ['[y](#PatternElementYAttribute)']
 - ['[width](#PatternElementWidthAttribute)']
 - ['[height](#PatternElementHeightAttribute)']
 - ['[viewBox](coords.html#ViewBoxAttribute)']
 - ['[preserveAspectRatio](coords.html#PreserveAspectRatioAttribute)']
 - ['[patternTransform](#PatternElementPatternTransformAttribute)']
 - ['[patternUnits](#PatternElementPatternUnitsAttribute)']
 - ['[patternContentUnits](#PatternElementPatternContentUnitsAttribute)']

 Value
 : URL [\[URL\]](types.html#attribute-url)

 [initial value](types.html#TermInitialValue)
 : empty

 [Animatable](https://w3c.github.io/svgwg/specs/animations/#Animatable)
 : yes

### 14.3.2. Notes on patterns

SVG's [user agent style sheet](styling.html#UAStyleSheet) sets the
[overflow](render.html#OverflowAndClipProperties) property
for ['[`pattern`](#elementdef-pattern)'] elements to [hidden],
which causes a rectangular clipping path to be created at the bounds of
the pattern tile. Unless the
[overflow](render.html#OverflowAndClipProperties) property is
overridden, any graphics within the pattern which goes outside of the
pattern rectangle will be clipped. [Example
pattern01](#ExamplePattern01) below shows the effect of clipping to the
pattern tile.

Note that if the
[overflow](render.html#OverflowAndClipProperties) property is
set to [visible] the rendering behavior for the pattern
outside the bounds of the pattern is currently undefined. A future
version of SVG may require the overflow to be shown. SVG implementers
are encouraged to render the overflow as this is the behavior expected
by authors. If overflow is rendered, the pattern tiles should be
rendered left to right in rows and the rows from top to bottom.

See [GitHub Issue 129](https://github.com/w3c/svgwg/issues/129)

The contents of the
['[`pattern`](#elementdef-pattern)'] are relative to a new coordinate
system. If there is a
['[viewBox](coords.html#ViewBoxAttribute)']
attribute, then the new coordinate system is fitted into the region
defined by the
['[x](#PatternElementXAttribute)'],
['[y](#PatternElementYAttribute)'],
['[width](#PatternElementWidthAttribute)'],
['[height](#PatternElementHeightAttribute)']
and
['[patternUnits](#PatternElementPatternUnitsAttribute)']
attributes on the
['[`pattern`](#elementdef-pattern)'] element using the standard rules
for
['[viewBox](coords.html#ViewBoxAttribute)']
and
['[preserveAspectRatio](coords.html#PreserveAspectRatioAttribute)'].
If there is no
['[viewBox](coords.html#ViewBoxAttribute)']
attribute, then the new coordinate system has its origin at
(`x`, `y`), where `x` is established by
the
['[x](#PatternElementXAttribute)']
attribute on the
['[`pattern`](#elementdef-pattern)'] element, and `y` is
established by the
['[y](#PatternElementYAttribute)']
attribute on the
['[`pattern`](#elementdef-pattern)'] element. Thus, in the following
example:

<pattern x="10" y="10" width="20" height="20">
 <rect x="5" y="5" width="10" height="10"/>
 </pattern>

the rectangle has its top/left located 5 units to the right and 5 units
down from the origin of the pattern tile.

The
['[viewBox](coords.html#ViewBoxAttribute)']
attribute introduces a supplemental transformation which is applied on
top of any transformations necessary to create a new pattern coordinate
system due to attributes
['[x](#PatternElementXAttribute)'],
['[y](#PatternElementYAttribute)'],
['[width](#PatternElementWidthAttribute)'],
['[height](#PatternElementHeightAttribute)']
and
['[patternUnits](#PatternElementPatternUnitsAttribute)'].

[Event attributes and event listeners](interact.html#EventAttributes)
attached to the contents of a
['[`pattern`](#elementdef-pattern)'] element are not processed; only
the rendering aspects of
['[`pattern`](#elementdef-pattern)'] elements are processed.

[Example
pattern01] shows how to fill a rectangle by referencing a
pattern paint server. Note how the blue stroke of each triangle has been
slightly clipped at the top and the left. This is due to SVG's [user
agent style sheet](styling.html#UAStyleSheet) setting the
[overflow](render.html#OverflowAndClipProperties) property
for ['[`pattern`](#elementdef-pattern)'] elements to [hidden],
which causes the pattern to be clipped to the bounds of the pattern
tile.

```
<?xml version="1.0" standalone="no"?>
<svg xmlns="http://www.w3.org/2000/svg"
 version="1.1"
 viewBox="0 0 300 200" >

 <title>Example pattern01</title>
 <desc>Fill an ellipse using a pattern paint server.</desc>

 <defs>
 <pattern id="TrianglePattern"
 patternUnits="userSpaceOnUse"
 x="0" y="0" width="50" height="50"
 viewBox="0 0 10 10" >
 <path d="M 0 0 L 7 0 L 3.5 7 z"
 fill="plum"
 stroke="blue" />
 </pattern>
 </defs>

 <!-- The ellipse is filled using a triangle pattern paint server -->
 <ellipse fill="url(#TrianglePattern)"
 stroke="black"
 stroke-width="2"
 cx="150" cy="100" rx="125" ry="75" />
</svg>

```

![Example pattern01 --- fill a rectangle by referencing a pattern paint
server](images/pservers/pattern01.png)

Example pattern01

[View this example as SVG (SVG-enabled browsers
only)](images/pservers/pattern01.svg)

## 14.4. DOM interfaces

### 14.4.1. Interface SVGGradientElement

The
[`SVGGradientElement`](#svggradientelement) interface is used as a base interface for gradient
paint server element interfaces.

```
[Exposed=Window]
interface SVGGradientElement : SVGElement {

 // Spread Method Types
 const unsigned short SVG_SPREADMETHOD_UNKNOWN = 0;
 const unsigned short SVG_SPREADMETHOD_PAD = 1;
 const unsigned short SVG_SPREADMETHOD_REFLECT = 2;
 const unsigned short SVG_SPREADMETHOD_REPEAT = 3;

 [SameObject] readonly attribute SVGAnimatedEnumeration gradientUnits;
 [SameObject] readonly attribute SVGAnimatedTransformList gradientTransform;
 [SameObject] readonly attribute SVGAnimatedEnumeration spreadMethod;
};

SVGGradientElement includes SVGURIReference;
```

The numeric spread method type constants defined on
[`SVGGradientElement`](#svggradientelement) are used to represent the keyword values that the
['spreadMethod'] attribute can take. Their meanings are as
follows:

Constant

Meaning

[`SVG_SPREADMETHOD_PAD`]

The [pad] keyword.

[`SVG_SPREADMETHOD_REFLECT`]

The [reflect] keyword.

[`SVG_SPREADMETHOD_REPEAT`]

The [repeat] keyword.

[`SVG_SPREADMETHOD_UNKNOWN`]

Some other value.

The [`gradientUnits`] IDL attribute
[reflects](types.html#TermReflect) the ['gradientUnits'] content attribute.
The [numeric type
values](types.html#TermNumericTypeValue) for ['gradientUnits'] attributes on
gradient elements are as follows:

Value

Numeric type value

[userSpaceOnUse]

[`SVG_UNIT_TYPE_USERSPACEONUSE`](types.html#__svg__SVGUnitTypes__SVG_UNIT_TYPE_USERSPACEONUSE)

[objectBoundingBox]

[`SVG_UNIT_TYPE_OBJECTBOUNDINGBOX`](types.html#__svg__SVGUnitTypes__SVG_UNIT_TYPE_OBJECTBOUNDINGBOX)

The [`gradientTransform`] IDL attribute
[reflects](types.html#TermReflect) the computed value of the
[transform](coords.html#TransformProperty) property and the
[\'gradientTransform\'] presentation attribute for
['[`linearGradient`](#elementdef-linearGradient)'] and
['[`radialGradient`](#elementdef-radialGradient)'] elements.

The [`spreadMethod`] IDL attribute
[reflects](types.html#TermReflect) the ['spreadMethod'] content attribute. The
[numeric type
values](types.html#TermNumericTypeValue) for ['spreadMethod'] attributes on gradient
elements are as described above in the numeric spread type constant
table.

### 14.4.2. Interface SVGLinearGradientElement

[`SVGLinearGradientElement`](#svglineargradientelement) object represents an
['[`linearGradient`](#elementdef-linearGradient)'] in the DOM.

```
[Exposed=Window]
interface SVGLinearGradientElement : SVGGradientElement {
 [SameObject] readonly attribute SVGAnimatedLength x1;
 [SameObject] readonly attribute SVGAnimatedLength y1;
 [SameObject] readonly attribute SVGAnimatedLength x2;
 [SameObject] readonly attribute SVGAnimatedLength y2;
};
```

The [`x1`], [`y1`], [`x2`] and [`y2`] IDL attributes
[reflect](types.html#TermReflect) the
['[x1](#LinearGradientElementX1Attribute)'],
['[y1](#LinearGradientElementY1Attribute)'],
['[x2](#LinearGradientElementX2Attribute)']
and
['[y2](#LinearGradientElementY2Attribute)']
content attributes, respectively

### 14.4.3. Interface SVGRadialGradientElement

[`SVGRadialGradientElement`](#svgradialgradientelement) object represents an
['[`radialGradient`](#elementdef-radialGradient)'] in the DOM.

```
[Exposed=Window]
interface SVGRadialGradientElement : SVGGradientElement {
 [SameObject] readonly attribute SVGAnimatedLength cx;
 [SameObject] readonly attribute SVGAnimatedLength cy;
 [SameObject] readonly attribute SVGAnimatedLength r;
 [SameObject] readonly attribute SVGAnimatedLength fx;
 [SameObject] readonly attribute SVGAnimatedLength fy;
 [SameObject] readonly attribute SVGAnimatedLength fr;
};
```

The [`cx`], [`cy`], [`r`], [`fx`], [`fy`] and [`fr`] IDL attributes
[reflect](types.html#TermReflect) the
['[cx](#RadialGradientElementCXAttribute)'],
['[cy](#RadialGradientElementCYAttribute)'],
['[r](#RadialGradientElementRAttribute)'],
['[fx](#RadialGradientElementFXAttribute)'],
['[fy](#RadialGradientElementFYAttribute)']
and
['[fr](#RadialGradientElementFRAttribute)']
content attributes, respectively

### 14.4.4. Interface SVGStopElement

An [`SVGStopElement`](#svgstopelement) object represents a
['[`stop`](#elementdef-stop)'] element in the DOM.

```
[Exposed=Window]
interface SVGStopElement : SVGElement {
 [SameObject] readonly attribute SVGAnimatedNumber offset;
};
```

The [`offset`] IDL
attribute [reflects](types.html#TermReflect) the
['[offset](#StopElementOffsetAttribute)']
content attribute.

Note that
[`SVGStopElement`](#svgstopelement) does not have a
[reflecting](types.html#TermReflect) IDL attribute for its
['[`path`](paths.html#elementdef-path)'] attribute.

### 14.4.5. Interface SVGPatternElement

[`SVGPatternElement`](#svgpatternelement) object represents a
['[`pattern`](#elementdef-pattern)'] element in the DOM.

```
[Exposed=Window]
interface SVGPatternElement : SVGElement {
 [SameObject] readonly attribute SVGAnimatedEnumeration patternUnits;
 [SameObject] readonly attribute SVGAnimatedEnumeration patternContentUnits;
 [SameObject] readonly attribute SVGAnimatedTransformList patternTransform;
 [SameObject] readonly attribute SVGAnimatedLength x;
 [SameObject] readonly attribute SVGAnimatedLength y;
 [SameObject] readonly attribute SVGAnimatedLength width;
 [SameObject] readonly attribute SVGAnimatedLength height;
};

SVGPatternElement includes SVGFitToViewBox;
SVGPatternElement includes SVGURIReference;
```

The [`patternUnits`] and
[`patternContentUnits`] IDL attributes
[reflect](types.html#TermReflect) the
['[patternUnits](#PatternElementPatternUnitsAttribute)']
and
['[patternContentUnits](#PatternElementPatternContentUnitsAttribute)']
content attributes, respectively. The [numeric type
values](types.html#TermNumericTypeValue) for
['[patternUnits](#PatternElementPatternUnitsAttribute)']
and
['[patternContentUnits](#PatternElementPatternContentUnitsAttribute)']
are as follows:

Value

Numeric type value

[userSpaceOnUse]

[`SVG_UNIT_TYPE_USERSPACEONUSE`](types.html#__svg__SVGUnitTypes__SVG_UNIT_TYPE_USERSPACEONUSE)

[objectBoundingBox]

[`SVG_UNIT_TYPE_OBJECTBOUNDINGBOX`](types.html#__svg__SVGUnitTypes__SVG_UNIT_TYPE_OBJECTBOUNDINGBOX)

The [`patternTransform`] IDL attribute
[reflects](types.html#TermReflect) the computed value of the
[transform](coords.html#TransformProperty) property and the
['patternTransform'] presentation attribute.

The [`x`],
[`y`],
[`width`]
and [`height`]
IDL attributes [reflect](types.html#TermReflect) the
['[x](#PatternElementXAttribute)'],
['[y](#PatternElementYAttribute)'],
['[width](#PatternElementWidthAttribute)']
and
['[height](#PatternElementHeightAttribute)']
content attributes, respectively.
