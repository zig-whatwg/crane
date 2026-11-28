
## 1. Purpose

Performance Timeline
[\[PERFORMANCE-TIMELINE-2\]](#biblio-performance-timeline-2 "Performance Timeline")
defines primitives that enable web developers to access, instrument, and
retrieve various performance metrics from the full lifecycle of a web
application. The performance data of various metrics is hosted in
[`PerformanceEntry`](https://w3c.github.io/performance-timeline/#performanceentry) objects. The type of interface for a
[`PerformanceEntry`](https://w3c.github.io/performance-timeline/#performanceentry) object is identified with
[`entryType`](https://w3c.github.io/performance-timeline/#dom-performanceentry-entrytype).

This registry is intended to provide a central location for enumerating
identified interface types of
[`PerformanceEntry`](https://w3c.github.io/performance-timeline/#performanceentry) object.

## 2. Registration Entry Requirements and Update Process

- Each entry type must include a unique identifier used by
 [`entryType`](https://w3c.github.io/performance-timeline/#dom-performanceentry-entrytype), where the scope of uniqueness is the
 [`entryType`](https://w3c.github.io/performance-timeline/#dom-performanceentry-entrytype) itself.
- Each entry type should include a link that references a public
 available specification (PAS) that defines the associated interface
 type.
- Each entry type must include contact information of the requestor.
- Each entry type must include an
 [`availableFromTimeline`] boolean indicating whether this entry type
 is available from the
 [`Performance`](https://w3c.github.io/hr-time/#performance) interface.
- Each entry type must include a [`maxBufferSize`] indicating the maximum
 buffer size for this entry type.
- Each entry type must specify an algorithm [should add
 entry] which, given a
 [`PerformanceEntry`](https://w3c.github.io/performance-timeline/#performanceentry) `entry` of the entry type and optionally a
 [`PerformanceObserverInit`](https://w3c.github.io/performance-timeline/#dictdef-performanceobserverinit) `options` of an observer observing that
 entry type, determines the following:
 1. If `options` was not provided, whether
 `entry` is eligible to be added to the performance
 timeline, regardless of limitations in the buffer size.
 2. Otherwise, given [registered performance
 observer](https://w3c.github.io/performance-timeline/#registered-performance-observer) `regObs` containing
 `options` in its [options
 list](https://w3c.github.io/performance-timeline/#options-list), whether `entry` must be appended to
 `regObs`'s
 [observer](https://w3c.github.io/performance-timeline/#observer)'s [observer
 buffer](https://w3c.github.io/performance-timeline/#observer-buffer).

An update to this registry is one of the following:

- An addition or deprecation of an identifier. Removal of identifiers is
 strongly discouraged.
- An addition, change, or removal of a column to the table. The column
 containing identifiers must not be removed or changed.

Any person can request an update to this registry by pull requests to
the
[timing-entrytypes-registry](https://github.com/w3c/timing-entrytypes-registry/)
repository. The Web Performance Working Group will place it on an
upcoming meeting agenda and notify the requestor. Consideration and
disposition of the request is by consensus of the W3C Web Performance
Working Group. The Chair will then notify the requestor of the outcome
and update the registry accordingly.

## 3. Registry

This section is the registry of identified
[`entryType`](https://w3c.github.io/performance-timeline/#dom-performanceentry-entrytype) values for performance timeline interfaces
[\[PERFORMANCE-TIMELINE-2\]](#biblio-performance-timeline-2 "Performance Timeline").

`entryType` Identifier

Interface Type(s)

[availableFromTimeline](#dfn-availablefromtimeline)

[maxBufferSize](#dfn-maxbuffersize)

[should add entry](#dfn-should-add-entry)

Public Specification(s)

Requestor Contact

`"container"`

[`PerformanceContainerTiming`](https://w3c.github.io/container-timing/#performancecontainertiming)

`False`

`150`

Return true

[\[CONTAINER-TIMING\]](#biblio-container-timing "Container Timing API")

[W3C](https://www.w3.org/webperf/)

`"element"`

[`PerformanceElementTiming`](https://w3c.github.io/element-timing/#performanceelementtiming)

`False`

`150`

Return true

[\[ELEMENT-TIMING\]](#biblio-element-timing "Element Timing API")

[WICG](https://wicg.io)

`"event"`

[`PerformanceEventTiming`](https://w3c.github.io/event-timing/#performanceeventtiming)

`False`

`150`

[Should add
PerformanceEventTiming](https://w3c.github.io/event-timing/#should-add-performanceeventtiming)

[\[EVENT-TIMING\]](#biblio-event-timing "Event Timing API")

[W3C](https://www.w3.org/webperf/)

`"first-input"`

[`PerformanceEventTiming`](https://w3c.github.io/event-timing/#performanceeventtiming)

`True`

`1`

[Should add
PerformanceEventTiming](https://w3c.github.io/event-timing/#should-add-performanceeventtiming)

[\[EVENT-TIMING\]](#biblio-event-timing "Event Timing API")

[W3C](https://www.w3.org/webperf/)

`"interaction-contentful-paint"`

[`InteractionContentfulPaint`](https://wicg.github.io/soft-navigations/#interactioncontentfulpaint)

`False`

`150`

Return true

[\[SOFT-NAVIGATIONS\]](#biblio-soft-navigations "Soft Navigations and Interaction Contentful Paint")

[WICG](https://wicg.io)

`"largest-contentful-paint"`

[`LargestContentfulPaint`](https://w3c.github.io/largest-contentful-paint/#largestcontentfulpaint)

`False`

`150`

Return true

[\[LARGEST-CONTENTFUL-PAINT\]](#biblio-largest-contentful-paint "Largest Contentful Paint")

[W3C](https://www.w3.org/webperf/)

`"layout-shift"`

[`LayoutShift`](https://wicg.github.io/layout-instability/#layoutshift)

`False`

`150`

Return true

[\[LAYOUT-INSTABILITY\]](#biblio-layout-instability "Layout Instability API")

[WICG](https://wicg.io)

`"longtask"`

[`PerformanceLongTaskTiming`]

`False`

`200`

Return true

[\[LONGTASKS-1\]](#biblio-longtasks-1 "Long Tasks API")

[W3C](https://www.w3.org/webperf/)

`"long-animation-frame"`

[`PerformanceLongAnimationFrameTiming`](https://w3c.github.io/long-animation-frames/#performancelonganimationframetiming)

`True`

`200`

Return true

[\[LONG-ANIMATION-FRAMES\]](#biblio-long-animation-frames "Long Animation Frames API")

[W3C](https://www.w3.org/webperf/)

`"mark"`

[`PerformanceMark`](https://w3c.github.io/user-timing/#performancemark)

`True`

`Infinite`

Return true

[\[USER-TIMING-2\]](#biblio-user-timing-2 "User Timing Level 2")

[W3C](https://www.w3.org/webperf/)

`"measure"`

[`PerformanceMeasure`](https://w3c.github.io/user-timing/#performancemeasure)

`True`

`Infinite`

Return true

[\[USER-TIMING-2\]](#biblio-user-timing-2 "User Timing Level 2")

[W3C](https://www.w3.org/webperf/)

`"navigation"`

[`PerformanceNavigationTiming`](https://w3c.github.io/navigation-timing/#performancenavigationtiming)

`True`

`Infinite`

Return true

[\[NAVIGATION-TIMING-2\]](#biblio-navigation-timing-2 "Navigation Timing Level 2")

[W3C](https://www.w3.org/webperf/)

`"paint"`

[`PerformancePaintTiming`](https://w3c.github.io/paint-timing/#performancepainttiming)

`True`

`2`

Return true

[\[PAINT-TIMING\]](#biblio-paint-timing "Paint Timing")

[W3C](https://www.w3.org/webperf/)

`"resource"`

[`PerformanceResourceTiming`](https://w3c.github.io/resource-timing/#performanceresourcetiming)

`True`

`250`

Return true

[\[RESOURCE-TIMING-2\]](#biblio-resource-timing-2 "Resource Timing")

[W3C](https://www.w3.org/webperf/)

`"soft-navigation"`

[`PerformanceSoftNavigation`](https://wicg.github.io/soft-navigations/#performancesoftnavigation)

`True`

`50`

Return true

[\[SOFT-NAVIGATIONS\]](#biblio-soft-navigations "Soft Navigations and Interaction Contentful Paint")

[WICG](https://wicg.io)

`"visibility-state"`

[`VisibilityStateEntry`](https://html.spec.whatwg.org/multipage/interaction.html#visibilitystateentry)

`True`

`50`

Return true

[\[HTML\]](#biblio-html "HTML Standard")

[HTML](https://whatwg.org/)
