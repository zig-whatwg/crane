## 1. Introduction

### 1.1. Overview

::: non-normative
*This section is non-normative.*

When a user engages with a website, they expect their actions to cause
changes to the website quickly. In fact,
[research](https://www.nngroup.com/articles/response-times-3-important-limits/)
suggests that any user input that is not handled within 100ms is
considered slow. Therefore, it is important to surface performance
timing information about input events that could not achieve those
guidelines.

A common way to monitor event latency consists of registering an event
listener. The timestamp at which the event was created can be obtained
via the event's
[`timeStamp`](https://dom.spec.whatwg.org/#dom-event-timestamp). In addition,
[`performance.now()`](https://w3c.github.io/hr-time/#dom-performance-now) could be called both at the beginning and at the end of
the event handler logic. By subtracting the hardware timestamp from the
timestamp obtained at the beginning of the event handler, the developer
can compute the **input delay**: the time it takes for an input to start
being processed. By subtracting the timestamp obtained at the beginning
of the event handler from the timestamp obtained at the end of the event
handler, the developer can compute the amount of synchronous work
performed in the event handler. Finally, when inputs are handled
synchronously, the duration from event hardware timestamp to the next
paint after the event is handled is a useful user experience metric.

This approach has several fundamental flaws. First, requiring event
listeners precludes measuring event latency very early in the page load
because listeners might not be registered yet. Second, developers who
are only interested in input delay might be forced to add new listeners
to events that originally did not have them. This adds unnecessary
performance overhead to the event latency calculation. And lastly, it
would be very hard to measure asynchronous work caused by the event via
this approach.

This specification provides an alternative to event latency monitoring
that solves some of these problems. Since the user agent computes the
timestamps, there is no need for event listeners in order to measure
performance. This means that even events that occur very early in the
page load can be captured. This also enables visibility into slow events
without requiring analytics providers to attempt to patch and subscribe
to every conceivable event. In addition to this, the website's
performance will not suffer from the overhead of unneeded event
listeners. Finally, this specification allows developers to obtain
detailed information about the timing of the rendering that occurs right
after the event has been processed. This can be useful to measure the
overhead of website modifications that are triggered by events.

### 1.2. Interactions

::: non-normative
*This section is non-normative.*

A single user
[`Interaction`](#dom-performanceeventtiming-interaction) (sometimes called a Gesture) is typically made up of
multiple physical hardware input events. Each physical input event might
cause the User Agent to dispatch several
[`UIEvent`](https://w3c.github.io/uievents/#uievent)s, and each of those might trigger multiple custom event
listeners, or trigger distinct default actions.

For example, a single user \"tap\" interaction with a touchscreen device
is actually made up of a sequence of physical input events:

- a touch start,

- a tiny amount of touch movement,

- a touch end.

Those physical input events might dispatch a series of
[`UIEvent`](https://w3c.github.io/uievents/#uievent)s:

- [`pointerdown`](https://w3c.github.io/pointerevents/#dfn-pointerdown),

- [`touchstart`](https://w3c.github.io/touch-events/#the-touchstart-event),

- [`pointermove`](https://w3c.github.io/pointerevents/#dfn-pointermove),

- [`touchmove`](https://w3c.github.io/touch-events/#the-touchmove-event),

- [`pointerup`](https://w3c.github.io/pointerevents/#dfn-pointerup),

- [`touchend`](https://w3c.github.io/touch-events/#the-touchend-event),

- [`click`](https://w3c.github.io/pointerevents/#dfn-click),

- \...and potentially some Focus events, Input events, etc, in between.

These individual
[`UIEvent`](https://w3c.github.io/uievents/#uievent)s will each become candidates for their own
[`PerformanceEventTiming`](#performanceeventtiming) entry reporting, which is useful for detailed timing.

[`pointermove`](https://w3c.github.io/pointerevents/#dfn-pointermove) and
[`touchmove`](https://w3c.github.io/touch-events/#the-touchmove-event) are not currently [considered for Event
Timing](#considered-for-event-timing).

However, this specification also defines a mechanism for grouping
related
[`PerformanceEventTiming`](#performanceeventtiming)s into
[`Interaction`](#dom-performanceeventtiming-interaction)s via an
[`interactionId`](#dom-performanceeventtiming-interactionid). This mechanism can be used to define a page
responsiveness metric called [Interaction to Next Paint
(INP)](https://developer.mozilla.org/en-US/docs/Glossary/Interaction_to_next_paint).
The [INP
explainer](https://github.com/w3c/event-timing/blob/main/inp-explainer.md)
describes how to derive this metric from Event Timing entries.

### 1.3. First Input

::: non-normative
*This section is non-normative.*

The very first user
[`Interaction`](#dom-performanceeventtiming-interaction) typically has a disproportionate impact on user
experience, and is also often disproportionately slow.

To that effect, the Event Timing API exposes timing information about
the **first input** of a
[`Window`](https://html.spec.whatwg.org/multipage/nav-history-apis.html#window), defined as the first
[`PerformanceEventTiming`](#performanceeventtiming) entry with a non-0
[`interactionId`](#dom-performanceeventtiming-interactionid).

Unlike most
[`PerformanceEventTiming`](#performanceeventtiming)s, the **first input** entry is reported even if it does
not exceed a provided
[`durationThreshold`](#dom-performanceobserverinit-durationthreshold), and is buffered even if it does not exceed the default
duration threshold of 104ms. This mechanism can be used to define a page
responsiveness metric called [First Input Delay
(FID)](https://developer.mozilla.org/en-US/docs/Glossary/First_input_delay).

This also allows developers to better measure percentiles and
performance improvements, by including data even from pages which are
always very responsive, without having to register event handlers.

### 1.4. Events exposed

The Event Timing API exposes timing information only for certain events.

Given an `event`, to determine if it should be [considered
for Event Timing], run the following steps:

1. If `event`'s
 [`isTrusted`](https://dom.spec.whatwg.org/#dom-event-istrusted) attribute value is set to false, return false.

2. If `event`'s
 [`type`](https://dom.spec.whatwg.org/#dom-event-type) is one of the following:
 [`auxclick`](https://w3c.github.io/pointerevents/#dfn-auxclick),
 [`click`](https://w3c.github.io/pointerevents/#dfn-click),
 [`contextmenu`](https://w3c.github.io/pointerevents/#dfn-contextmenu),
 [`dblclick`](https://w3c.github.io/pointerevents/#dfn-dblclick),
 [`mousedown`](https://w3c.github.io/pointerevents/#dfn-mousedown),
 [`mouseenter`](https://w3c.github.io/pointerevents/#dfn-mouseenter),
 [`mouseleave`](https://w3c.github.io/pointerevents/#dfn-mouseleave),
 [`mouseout`](https://w3c.github.io/pointerevents/#dfn-mouseout),
 [`mouseover`](https://w3c.github.io/pointerevents/#dfn-mouseover),
 [`mouseup`](https://w3c.github.io/pointerevents/#dfn-mouseup),
 [`pointerover`](https://w3c.github.io/pointerevents/#dfn-pointerover),
 [`pointerenter`](https://w3c.github.io/pointerevents/#dfn-pointerenter),
 [`pointerdown`](https://w3c.github.io/pointerevents/#dfn-pointerdown),
 [`pointerup`](https://w3c.github.io/pointerevents/#dfn-pointerup),
 [`pointercancel`](https://w3c.github.io/pointerevents/#dfn-pointercancel),
 [`pointerout`](https://w3c.github.io/pointerevents/#dfn-pointerout),
 [`pointerleave`](https://w3c.github.io/pointerevents/#dfn-pointerleave),
 [`gotpointercapture`](https://w3c.github.io/pointerevents/#dfn-gotpointercapture),
 [`lostpointercapture`](https://w3c.github.io/pointerevents/#dfn-lostpointercapture),
 [`touchstart`](https://w3c.github.io/touch-events/#the-touchstart-event),
 [`touchend`](https://w3c.github.io/touch-events/#the-touchend-event),
 [`touchcancel`](https://w3c.github.io/touch-events/#the-touchcancel-event),
 [`keydown`](https://w3c.github.io/uievents/#event-type-keydown),
 [`keypress`](https://w3c.github.io/uievents/#event-type-keypress),
 [`keyup`](https://w3c.github.io/uievents/#event-type-keyup),
 [`beforeinput`](https://w3c.github.io/uievents/#event-type-beforeinput),
 [`input`](https://w3c.github.io/uievents/#event-type-input),
 [`compositionstart`](https://w3c.github.io/uievents/#event-type-compositionstart),
 [`compositionupdate`](https://w3c.github.io/uievents/#event-type-compositionupdate),
 [`compositionend`](https://w3c.github.io/uievents/#event-type-compositionend),
 [`dragstart`](https://html.spec.whatwg.org/multipage/#event-dnd-dragstart),
 [`dragend`](https://html.spec.whatwg.org/multipage/#event-dnd-dragend),
 [`dragenter`](https://html.spec.whatwg.org/multipage/#event-dnd-dragenter),
 [`dragleave`](https://html.spec.whatwg.org/multipage/#event-dnd-dragleave),
 [`dragover`](https://html.spec.whatwg.org/multipage/#event-dnd-dragover),
 [`drop`](https://html.spec.whatwg.org/multipage/#event-dnd-drop), return true.

3. Return false.

[`mousemove`](https://w3c.github.io/pointerevents/#dfn-mousemove),
[`pointermove`](https://w3c.github.io/pointerevents/#dfn-pointermove),
[`pointerrawupdate`](https://w3c.github.io/pointerevents/#dfn-pointerrawupdate),
[`touchmove`](https://w3c.github.io/touch-events/#the-touchmove-event),
[`wheel`](https://w3c.github.io/pointerevents/#dfn-wheel), and
[`drag`](https://html.spec.whatwg.org/multipage/#event-dnd-drag) are excluded because these are \"continuous\" events.
The current API does not have enough guidance on how to count and
aggregate these events to obtain meaningful performance metrics based on
entries. Therefore, these event types are not exposed.

### 1.5. When events are measured

::: non-normative
*This section is non-normative. It explains at a high level the
information that is exposed in the [§ 3 Processing
model](#sec-processing-model) section.*

Event timing information is only exposed for certain events, and only
when the time difference between user input and paint operations that
follow input processing exceeds a certain duration threshold.

The Event Timing API exposes a
[`duration`](https://w3c.github.io/performance-timeline/#dom-performanceentry-duration) value, which is meant to be the time from when the
physical user input occurs (estimated via the
[`Event`](https://dom.spec.whatwg.org/#event)'s
[`timeStamp`](https://dom.spec.whatwg.org/#dom-event-timestamp)) to the next time the rendering of the
[`Event`](https://dom.spec.whatwg.org/#event)'s [relevant global
object](https://html.spec.whatwg.org/multipage/webappapis.html#concept-relevant-global)'s [associated
Document](https://html.spec.whatwg.org/multipage/nav-history-apis.html#concept-document-window) is updated. This value is provided with 8 millisecond
granularity.

By default, the Event Timing API buffers and exposes entries when the
[`duration`](https://w3c.github.io/performance-timeline/#dom-performanceentry-duration) is 104 or greater, but a developer can set up a
[`PerformanceObserver`](https://w3c.github.io/performance-timeline/#the-performanceobserver-interface) to observe future entries with a different threshold.
Note that this does not change the entries that are buffered and hence
the
[buffered](https://w3c.github.io/performance-timeline/#dom-performanceobserverinit-buffered)
flag only enables receiving past entries with duration greater than or
equal to the default threshold.

An [`Event`](https://dom.spec.whatwg.org/#event)'s **delay** is the difference between the time when the
browser is about to run event handlers for the event and the
[`Event`](https://dom.spec.whatwg.org/#event)'s
[`timeStamp`](https://dom.spec.whatwg.org/#dom-event-timestamp). The former point in time is exposed as the
[`PerformanceEventTiming`](#performanceeventtiming)'s
[`processingStart`](#dom-performanceeventtiming-processingstart), whereas the latter is exposed as
[`PerformanceEventTiming`](#performanceeventtiming)'s
[`startTime`](https://w3c.github.io/performance-timeline/#dom-performanceentry-starttime). Therefore, an
[`Event`](https://dom.spec.whatwg.org/#event)'s delay can be computed as
[`processingStart`](#dom-performanceeventtiming-processingstart)` - `[`startTime`](https://w3c.github.io/performance-timeline/#dom-performanceentry-starttime).

Note that the Event Timing API creates entries for events regardless of
whether they have any event listeners. In particular, the first click or
the first key might not be the user actually trying to interact with the
page functionality; many users do things like select text while they're
reading or click in blank areas to control what has focus. This is a
design choice to capture problems with pages which register their event
listeners too late and to capture performance of inputs that are
meaningful despite not having event listeners, such as hover effects.
Developers can choose to ignore such entries by ignoring those with
essentially zero values of
[`processingEnd`](#dom-performanceeventtiming-processingend)` - `[`processingStart`](#dom-performanceeventtiming-processingstart), as
[`processingEnd`](#dom-performanceeventtiming-processingend) is the time when the [event dispatch
algorithm](https://dom.spec.whatwg.org/#concept-event-dispatch) algorithm has concluded.

### 1.6. Usage example

```
const observer = new PerformanceObserver(function(list, obs) {
 for (let entry of list.getEntries()) {
 // Input Delay
 const inputDelay = entry.processingStart - entry.startTime;
 // Processing duration
 const processingDuration = entry.processingEnd - entry.processingStart;
 // Presentation Delay (approximate)
 const presentationDelay = Math.max(0, entry.startTime + entry.duration - entry.processingEnd);

 // Obtain some information about the target of this event, such as the id.
 const targetId = entry.target ? entry.target.id : 'unknown-target';

 console.log(entry.entryType, entry.name, entry.duration, { inputDelay, processingDuration, presentationDelay });
 }
});
observer.observe({ type: 'first-input', buffered: true });
observer.observe({ type: 'event', buffered: true, durationThreshold: 40 });
```

The following example computes a dictionary mapping
[`interactionId`](#dom-performanceeventtiming-interactionid) to the maximum duration of any of its events. This
dictionary can later be aggregated and reported to analytics.

```
let maxDurations = ;
new PerformanceObserver(list => {
 for (let entry of list.getEntries()) {
 if (entry.interactionId > 0) {
 let id = entry.interactionId;
 if (!maxDurations[id]) {
 maxDurations[id] = entry.duration;
 } else {
 maxDurations[id] = Math.max(maxDurations[id], entry.duration);
 }
 }
 }
}).observe({ type: 'event', buffered: true, durationThreshold: 16 });
```

The following are sample use cases that could be achieved by using this
API:

- Gather **first input delay** data on a website and track its
 performance over time.

- Clicking a button changes the sorting order on a table. Measure how
 long it takes from the click until we display reordered content.

- A user drags a slider to control volume. Measure the latency to drag
 the slider.

- Hovering a menu item triggers a flyout menu. Measure the latency for
 the flyout to appear.

- Measure the 75'th percentile of the latency of the first user click
 (whenever click happens to be the first user interaction).

## 2. Event Timing

Event Timing adds the following interfaces:

### 2.1. [`PerformanceEventTiming` interface]
```
[Exposed=Window]
interface PerformanceEventTiming : PerformanceEntry {
 readonly attribute DOMHighResTimeStamp processingStart;
 readonly attribute DOMHighResTimeStamp processingEnd;
 readonly attribute boolean cancelable;
 readonly attribute Node? target;
 readonly attribute DOMString targetSelector;
 readonly attribute unsigned long long interactionId;
 [Default] object toJSON();
};
```

A
[`PerformanceEventTiming`](#performanceeventtiming) object reports timing information about one [associated
[`Event`](https://dom.spec.whatwg.org/#event)].

Each
[`PerformanceEventTiming`](#performanceeventtiming) object has these associated concepts, all of which are
initially set to `null`:

- An [eventTarget] containing the associated
 [`Node`](https://dom.spec.whatwg.org/#node).

The
[`target`](#dom-performanceeventtiming-target) attribute's getter must perform the following steps:

1. If [this](https://webidl.spec.whatwg.org/#this)'s [eventTarget](#eventtarget) is not [exposed for paint
 timing](https://w3c.github.io/paint-timing/#exposed-for-paint-timing) given null, return null.

2. Return [this](https://webidl.spec.whatwg.org/#this)'s [eventTarget](#eventtarget).

 A user agent implementing the Event Timing API would
need to include \"`first-input`\" and
\"`event`\" in
[`supportedEntryTypes`](https://w3c.github.io/performance-timeline/#supportedentrytypes-attribute) for
[`Window`](https://html.spec.whatwg.org/multipage/nav-history-apis.html#window) contexts. This allows developers to detect support for
event timing.

::: non-normative
*This remainder of this section is non-normative. The values of the
attributes of
[`PerformanceEventTiming`](#performanceeventtiming) are set in the processing model in [§ 3 Processing
model](#sec-processing-model). This section provides an informative
summary of how they will be set.*

[`PerformanceEventTiming`](#performanceeventtiming) extends the following attributes of the
[`PerformanceEntry`](https://w3c.github.io/performance-timeline/#the-performanceentry-interface) interface:

[`name`](https://w3c.github.io/performance-timeline/#dom-performanceentry-name)
: The
 [`name`](https://w3c.github.io/performance-timeline/#dom-performanceentry-name) attribute's getter provides the [associated
 event](#performanceeventtiming-associated-event)'s
 [`type`](https://dom.spec.whatwg.org/#dom-event-type).

[`entryType`](https://w3c.github.io/performance-timeline/#dom-performanceentry-entrytype)
: The
 [`entryType`](https://w3c.github.io/performance-timeline/#dom-performanceentry-entrytype) attribute's getter returns \"`event`\"
 (for long events) or \"`first-input`\" (for the first
 user interaction).

[`startTime`](https://w3c.github.io/performance-timeline/#dom-performanceentry-starttime)
: The
 [`startTime`](https://w3c.github.io/performance-timeline/#dom-performanceentry-starttime) attribute's getter returns the [associated
 event](#performanceeventtiming-associated-event)'s
 [`timeStamp`](https://dom.spec.whatwg.org/#dom-event-timestamp).

[`duration`](https://w3c.github.io/performance-timeline/#dom-performanceentry-duration)
: The
 [`duration`](https://w3c.github.io/performance-timeline/#dom-performanceentry-duration) attribute's getter returns the difference between
 the next time the [update the
 rendering](https://html.spec.whatwg.org/multipage/webappapis.html#update-the-rendering) steps are completed for the [associated
 event](#performanceeventtiming-associated-event)'s
 [`Document`](https://dom.spec.whatwg.org/#document) after the [associated
 event](#performanceeventtiming-associated-event) has been dispatched, and the
 [`startTime`](https://w3c.github.io/performance-timeline/#dom-performanceentry-starttime), rounded to the nearest 8ms.

[`PerformanceEventTiming`](#performanceeventtiming) has the following additional attributes:

[`processingStart`](#dom-performanceeventtiming-processingstart)
: The
 [`processingStart`] attribute's getter returns a
 timestamp captured at the beginning of the [event dispatch
 algorithm](https://dom.spec.whatwg.org/#concept-event-dispatch). This is when event handlers are about to be
 executed.

[`processingEnd`](#dom-performanceeventtiming-processingend)
: The
 [`processingEnd`] attribute's getter returns a
 timestamp captured at the end of the [event dispatch
 algorithm](https://dom.spec.whatwg.org/#concept-event-dispatch). This is when event handlers have finished
 executing. It's equal to
 [`processingStart`](#dom-performanceeventtiming-processingstart) when there are no such event handlers.

[`cancelable`](#dom-performanceeventtiming-cancelable)
: The
 [`cancelable`] attribute's getter returns the
 [associated
 event](#performanceeventtiming-associated-event)'s
 [`cancelable`](https://dom.spec.whatwg.org/#dom-event-cancelable) attribute value.

[`target`](#dom-performanceeventtiming-target)
: The
 [`target`](#dom-performanceeventtiming-target) attribute's getter returns the [associated
 event](#performanceeventtiming-associated-event)'s last
 [`target`](https://dom.spec.whatwg.org/#dom-event-target) when such
 [`Node`](https://dom.spec.whatwg.org/#node) is not disconnected nor in the shadow DOM.

[`targetSelector`](#dom-performanceeventtiming-targetselector)
: The
 [`targetSelector`] attribute's getter returns a string
 that identifies the [associated
 event](#performanceeventtiming-associated-event)'s last
 [`target`](https://dom.spec.whatwg.org/#dom-event-target).

[`interactionId`](#dom-performanceeventtiming-interactionid)
: The
 [`interactionId`] attribute's getter returns a number
 that uniquely identifies the user
 [`Interaction`] which triggered the [associated
 event](#performanceeventtiming-associated-event). This attribute is 0 unless the [associated
 event](#performanceeventtiming-associated-event)'s
 [`type`](https://dom.spec.whatwg.org/#dom-event-type) attribute value is one of:
 - A
 [`pointerdown`](https://w3c.github.io/pointerevents/#dfn-pointerdown),
 [`pointerup`](https://w3c.github.io/pointerevents/#dfn-pointerup), or
 [`click`](https://w3c.github.io/pointerevents/#dfn-click), and belongs to a tap or drag gesture. Note that
 [`pointerdown`](https://w3c.github.io/pointerevents/#dfn-pointerdown) that ends in scroll is excluded.

 - A
 [`keydown`](https://w3c.github.io/uievents/#event-type-keydown) or
 [`keyup`](https://w3c.github.io/uievents/#event-type-keyup), belongs to a user key press.

### 2.2. [`EventCounts` interface]
```
[Exposed=Window]
interface EventCounts {
 readonly maplike<DOMString, unsigned long long>;
};
```

The [`EventCounts`](#eventcounts) object is a map where the keys are event
[`types`](https://dom.spec.whatwg.org/#dom-event-type) and the values are the number of events that have been
dispatched that are of that
[`type`](https://dom.spec.whatwg.org/#dom-event-type). Only events whose
[`type`](https://dom.spec.whatwg.org/#dom-event-type) is supported by
[`PerformanceEventTiming`](#performanceeventtiming) entries (see section [§ 1.4 Events
exposed](#sec-events-exposed)) are counted via this map.

### [2.3. ][Extensions to the [`Performance`](https://w3c.github.io/hr-time/#dom-performance) interface]
```
[Exposed=Window]
partial interface Performance {
 [SameObject] readonly attribute EventCounts eventCounts;
 readonly attribute unsigned long long interactionCount;
};
```

The
[`eventCounts`](#dom-performance-eventcounts) attribute's getter returns
[this](https://webidl.spec.whatwg.org/#this)'s [relevant global
object](https://html.spec.whatwg.org/multipage/webappapis.html#concept-relevant-global)'s
[eventCounts](#window-eventcounts).

The
[`interactionCount`](#dom-performance-interactioncount) attribute's getter returns
[this](https://webidl.spec.whatwg.org/#this)'s [relevant global
object](https://html.spec.whatwg.org/multipage/webappapis.html#concept-relevant-global)'s
[interactionCount](#window-interactioncount).

## 3. Processing model

### 3.1. Modifications to the DOM specification

*This section will be removed once
[\[DOM\]](#biblio-dom "DOM Standard") has been
modified.*

We modify the [event dispatch
algorithm](https://dom.spec.whatwg.org/#concept-event-dispatch) as follows.

Right after step 1, we add the following steps:

1. Let `interactionId` be the result of [computing
 interactionId](#compute-interactionid) given `event`.

2. Let `timingEntry` be the result of [initializing event
 timing](#initialize-event-timing) given `event`, the [current high
 resolution
 time](https://w3c.github.io/hr-time/#dfn-current-high-resolution-time), and `interactionId`.

Right before the returning step of that algorithm, add the following
step:

1. [Finalize event
 timing](#finalize-event-timing) passing `timingEntry`,
 `event`, *target*, and the [current high resolution
 time](https://w3c.github.io/hr-time/#dfn-current-high-resolution-time) as inputs.

 If a user agent skips the [event dispatch
algorithm](https://dom.spec.whatwg.org/#concept-event-dispatch), it can still choose to include an entry for that
[`Event`](https://dom.spec.whatwg.org/#event). In this case, it will estimate the value of
[`processingStart`](#dom-performanceeventtiming-processingstart) and set the
[`processingEnd`](#dom-performanceeventtiming-processingend) to the same value.

### 3.2. Modifications to the HTML specification

*This section will be removed once
[\[HTML\]](#biblio-html "HTML Standard") has been
modified.*

Each
[`Window`](https://html.spec.whatwg.org/multipage/nav-history-apis.html#window) has the following associated concepts:

- [entries to be queued], a list that stores
 [`PerformanceEventTiming`](#performanceeventtiming) objects, which will initially be empty.

- [has dispatched input event], a boolean which is initially
 set to false.

- [user interaction value], an integer which is initially set to a
 random integer between 100 and 10000.

 The [user interaction
 value](#user-interaction-value) is set to a random integer instead of 0 so that
 developers do not rely on it to count the number of interactions in
 the page. By starting at a random value, developers are less likely to
 use it as the source of truth for the number of interactions that have
 occurred in the page.

- [pending key downs], a
 [map](https://infra.spec.whatwg.org/#ordered-map) of integers to
 [`PerformanceEventTimings`](#performanceeventtiming) which is initially empty.

- [pointer interaction value map], a
 [map](https://infra.spec.whatwg.org/#ordered-map) of integers which is initially empty.

- [pending pointer downs], a
 [map](https://infra.spec.whatwg.org/#ordered-map) of integers to
 [`PerformanceEventTimings`](#performanceeventtiming) which is initially empty.

- [is contextmenu triggered], a boolean which is initially set to
 false.

- [eventCounts], a map with entries of the form
 `type` → `numEvents`. This means that there have
 been `numEvents` dispatched such that their
 [`type`](https://dom.spec.whatwg.org/#dom-event-type) attribute value is equal to `type`. Upon
 construction of a
 [`Performance`](https://w3c.github.io/hr-time/#dom-performance) object whose [relevant global
 object](https://html.spec.whatwg.org/multipage/webappapis.html#concept-relevant-global) is a
 [`Window`](https://html.spec.whatwg.org/multipage/nav-history-apis.html#window), its
 [eventCounts](#window-eventcounts) must be initialized to a map containing 0s for all
 event types that the user agent supports from the list described in
 [§ 1.4 Events exposed](#sec-events-exposed).

- [interactionCount], an integer which counts
 the total number of distinct user interactions, for which there was a
 unique
 [`interactionId`](#dom-performanceeventtiming-interactionid) computed via [computing
 interactionId](#compute-interactionid).

In the [update the
rendering](https://html.spec.whatwg.org/multipage/webappapis.html#update-the-rendering) step within the [event loop processing
model](https://html.spec.whatwg.org/multipage/#event-loop-processing-model), add a
step right after the step that calls [mark paint
timing](https://w3c.github.io/paint-timing/#mark-paint-timing):

1. For each [fully
 active](https://html.spec.whatwg.org/multipage/document-sequences.html#fully-active)
 [`Document`](https://dom.spec.whatwg.org/#document) in *docs*, invoke the algorithm to [dispatch
 pending Event Timing
 entries](#dispatch-pending-event-timing-entries) for that
 [`Document`](https://dom.spec.whatwg.org/#document).

### 3.3. Modifications to the Performance Timeline specification

*This section will be removed once
[\[PERFORMANCE-TIMELINE-2\]](#biblio-performance-timeline-2 "Performance Timeline")
had been modified.*

The
[`PerformanceObserverInit`](https://w3c.github.io/performance-timeline/#performanceobserverinit-dictionary) dictionary is augmented:

```
partial dictionary PerformanceObserverInit {
 DOMHighResTimeStamp durationThreshold;
};
```

### 3.4. Should add PerformanceEventTiming

 The following algorithm is used in the
[\[PERFORMANCE-TIMELINE-2\]](#biblio-performance-timeline-2 "Performance Timeline")
specification to determine when a
[`PerformanceEventTiming`](#performanceeventtiming) entry needs to be added to the buffer of a
[`PerformanceObserver`](https://w3c.github.io/performance-timeline/#the-performanceobserver-interface) or to the performance timeline, as described in the
[registry](https://w3c.github.io/timing-entrytypes-registry/#dfn-should-add-entry).

Given a
[`PerformanceEventTiming`](#performanceeventtiming) `entry` and a
[`PerformanceObserverInit`](https://w3c.github.io/performance-timeline/#performanceobserverinit-dictionary) `options`, to determine if we [should add
PerformanceEventTiming], with `entry` and
optionally `options` as inputs, run the following steps:

1. If `entry`'s
 [`entryType`](https://w3c.github.io/performance-timeline/#dom-performanceentry-entrytype) attribute value equals to
 \"`first-input`\", return true.

2. Assert that `entry`'s
 [`entryType`](https://w3c.github.io/performance-timeline/#dom-performanceentry-entrytype) attribute value equals \"`event`\".

3. Let `minDuration` be computed as follows:

 1. If `options` is not present or if
 `options`'s
 [`durationThreshold`](#dom-performanceobserverinit-durationthreshold) is not present, let `minDuration` be
 104.

 2. Otherwise, let `minDuration` be the maximum between
 16 and `options`'s
 [`durationThreshold`](#dom-performanceobserverinit-durationthreshold) value.

4. If `entry`'s
 [`duration`](https://w3c.github.io/performance-timeline/#dom-performanceentry-duration) attribute value is greater than or equal to
 `minDuration`, return true.

5. Otherwise, return false.

### 3.5. Increasing interaction count

When asked to [increase interaction count] given a
[`Window`](https://html.spec.whatwg.org/multipage/nav-history-apis.html#window) `window` object, perform the following
steps:

1. Increase `window`'s [user interaction
 value](#user-interaction-value) value by a small number chosen by the user agent.

2. Let `interactionCount` be `window`'s
 [interactionCount](#window-interactioncount).

3. Set `interactionCount` to `interactionCount` +
 1.

 The [user interaction
value](#user-interaction-value) is increased by a small number chosen by the user agent
instead of 1 to discourage developers from considering it as a counter
of the number of user interactions that have occurred in the web
application. This allows the user agent to choose to eagerly assign a
[user interaction
value](#user-interaction-value) (i.e. at pointerdown) and then discard it (i.e. after
pointercancel), rather than to lazily compute it.

A user agent may choose to increase it by a small random integer every
time, or choose a constant. A user agent must not use a shared global
[user interaction
value](#user-interaction-value)s for all
[`Windows`](https://html.spec.whatwg.org/multipage/nav-history-apis.html#window), because this could introduce cross-origin leaks.

### 3.6. Computing interactionId

When asked to [compute interactionId] with `event` as input,
run the following steps:

1. If `event`'s
 [`isTrusted`](https://dom.spec.whatwg.org/#dom-event-istrusted) attribute value is false, return 0.

2. Let `type` be `event`'s
 [`type`](https://dom.spec.whatwg.org/#dom-event-type) attribute value.

3. If `type` is not one among
 [`keyup`](https://w3c.github.io/uievents/#event-type-keyup),
 [`compositionstart`](https://w3c.github.io/uievents/#event-type-compositionstart),
 [`input`](https://w3c.github.io/uievents/#event-type-input),
 [`pointercancel`](https://w3c.github.io/pointerevents/#dfn-pointercancel),
 [`pointerup`](https://w3c.github.io/pointerevents/#dfn-pointerup),
 [`click`](https://w3c.github.io/pointerevents/#dfn-click), or
 [`contextmenu`](https://w3c.github.io/pointerevents/#dfn-contextmenu), return 0.

 [`keydown`](https://w3c.github.io/uievents/#event-type-keydown) and
 [`pointerdown`](https://w3c.github.io/pointerevents/#dfn-pointerdown) are marked pending in [finalize event
 timing](#finalize-event-timing), and then updated later when [computing
 interactionId](#compute-interactionid) for future events (like
 [`keyup`](https://w3c.github.io/uievents/#event-type-keyup) and
 [`pointerup`](https://w3c.github.io/pointerevents/#dfn-pointerup)).

4. Let `window` be `event`'s [relevant global
 object](https://html.spec.whatwg.org/multipage/webappapis.html#concept-relevant-global).

5. Let `pendingKeyDowns` be `window`'s [pending
 key downs](#pending-key-downs).

6. Let `pointerMap` be `window`'s [pointer
 interaction value
 map](#pointer-interaction-value-map).

7. Let `pendingPointerDowns` be `window`'s
 [pending pointer
 downs](#pending-pointer-downs).

8. If `type` is
 [`keyup`](https://w3c.github.io/uievents/#event-type-keyup):

 1. If `event`'s
 [`isComposing`](https://w3c.github.io/uievents/#dom-keyboardevent-iscomposing) attribute value is true, return 0.

 2. Let `code` be `event`'s
 [`keyCode`](https://w3c.github.io/uievents/#dom-keyboardevent-keycode) attribute value.

 3. If `pendingKeyDowns`\[`code`\] does not
 exist, return 0.

 4. Let `entry` be
 `pendingKeyDowns`\[`code`\].

 5. [Increase interaction
 count](#increase-interaction-count) on `window`.

 6. Let `interactionId` be `window`'s [user
 interaction
 value](#user-interaction-value) value.

 7. Set `entry`'s
 [`interactionId`](#dom-performanceeventtiming-interactionid) to `interactionId`.

 8. Add `entry` to `window`'s [entries to be
 queued](#entries-to-be-queued).

 9. [Remove](https://infra.spec.whatwg.org/#map-remove)
 `pendingKeyDowns`\[`code`\].

 10. Return `interactionId`.

9. If `type` is
 [`compositionstart`](https://w3c.github.io/uievents/#event-type-compositionstart):

 1. For each `entry` in the
 [values](https://infra.spec.whatwg.org/#map-getting-the-values) of `pendingKeyDowns`:

 1. Append `entry` to `window`'s [entries
 to be
 queued](#entries-to-be-queued).

 2. [Clear](https://infra.spec.whatwg.org/#map-clear) `pendingKeyDowns`.

 3. Return 0.

10. If `type` is
 [`input`](https://w3c.github.io/uievents/#event-type-input):

 1. If `event` is not an instance of
 [`InputEvent`](https://w3c.github.io/uievents/#inputevent), return 0. Note: This check is done to exclude
 [`Events`](https://dom.spec.whatwg.org/#event) for which the
 [`type`](https://dom.spec.whatwg.org/#dom-event-type) is
 [`input`](https://w3c.github.io/uievents/#event-type-input) but that are not about modified text content.

 2. If `event`'s
 [`isComposing`](https://w3c.github.io/uievents/#dom-inputevent-iscomposing) attribute value is false, return 0.

 3. [Increase interaction
 count](#increase-interaction-count) on `window`.

 4. Return `window`'s [user interaction
 value](#user-interaction-value).

11. Otherwise (`type` is
 [`pointercancel`](https://w3c.github.io/pointerevents/#dfn-pointercancel),
 [`pointerup`](https://w3c.github.io/pointerevents/#dfn-pointerup),
 [`click`](https://w3c.github.io/pointerevents/#dfn-click), or
 [`contextmenu`](https://w3c.github.io/pointerevents/#dfn-contextmenu)):

 1. Let `pointerId` be `event`'s
 [`pointerId`](https://w3c.github.io/pointerevents/#dom-pointerevent-pointerid) attribute value.

 2. If `type` is
 [`click`](https://w3c.github.io/pointerevents/#dfn-click):

 1. If `pointerMap`\[`pointerId`\] does
 not exist, return 0.

 2. Let `value` be
 `pointerMap`\[`pointerId`\].

 3. Remove `pointerMap`\[`pointerId`\].

 4. Return `value`.

 3. Assert that `type` is
 [`pointerup`](https://w3c.github.io/pointerevents/#dfn-pointerup),
 [`pointercancel`](https://w3c.github.io/pointerevents/#dfn-pointercancel), or
 [`contextmenu`](https://w3c.github.io/pointerevents/#dfn-contextmenu).

 4. If `pendingPointerDowns`\[`pointerId`\]
 does not exist:

 1. If `type` is
 [`contextmenu`](https://w3c.github.io/pointerevents/#dfn-contextmenu), return `window`'s [user
 interaction
 value](#user-interaction-value).

 2. If `type` is
 [`pointerup`](https://w3c.github.io/pointerevents/#dfn-pointerup) and `window`'s [is contextmenu
 triggered](#is-contextmenu-triggered) flag is true:

 1. Set `window`'s [is contextmenu
 triggered](#is-contextmenu-triggered) flag to false.

 2. Return `window`'s [user interaction
 value](#user-interaction-value).

 3. Otherwise, return 0.

 5. Let `pointerDownEntry` be
 `pendingPointerDowns`\[`pointerId`\].

 6. Assert that `pointerDownEntry` is a
 [`PerformanceEventTiming`](#performanceeventtiming) entry.

 7. If `type` is
 [`pointerup`](https://w3c.github.io/pointerevents/#dfn-pointerup) or
 [`contextmenu`](https://w3c.github.io/pointerevents/#dfn-contextmenu):

 1. [Increase interaction
 count](#increase-interaction-count) on `window`.

 2. Set `pointerMap`\[`pointerId`\] to
 `window`'s [user interaction
 value](#user-interaction-value).

 3. Set `pointerDownEntry`'s
 [`interactionId`](#dom-performanceeventtiming-interactionid) to
 `pointerMap`\[`pointerId`\].

 8. Append `pointerDownEntry` to `window`'s
 [entries to be
 queued](#entries-to-be-queued).

 9. Remove
 `pendingPointerDowns`\[`pointerId`\].

 10. If `type` is
 [`contextmenu`](https://w3c.github.io/pointerevents/#dfn-contextmenu), set `window`'s [is contextmenu
 triggered](#is-contextmenu-triggered) to true.

 11. If `type` is
 [`pointercancel`](https://w3c.github.io/pointerevents/#dfn-pointercancel), return 0.

 12. Return `pointerMap`\[`pointerId`\].

 The algorithm attempts to assign events to the
corresponding interaction IDs. For keyboard events, a
[`keydown`](https://w3c.github.io/uievents/#event-type-keydown) triggers a new interaction ID, whereas a
[`keyup`](https://w3c.github.io/uievents/#event-type-keyup) has to match its ID with a previous
[`keydown`](https://w3c.github.io/uievents/#event-type-keydown). For pointer events, when we get a
[`pointerdown`](https://w3c.github.io/pointerevents/#dfn-pointerdown) we have to wait until
[`pointercancel`](https://w3c.github.io/pointerevents/#dfn-pointercancel) or
[`pointerup`](https://w3c.github.io/pointerevents/#dfn-pointerup) occur to know its
[`interactionId`](#dom-performanceeventtiming-interactionid). We try to match
[`click`](https://w3c.github.io/pointerevents/#dfn-click) with a previous interaction ID from a
[`pointerdown`](https://w3c.github.io/pointerevents/#dfn-pointerdown). If
[`pointercancel`](https://w3c.github.io/pointerevents/#dfn-pointercancel) or
[`pointerup`](https://w3c.github.io/pointerevents/#dfn-pointerup) happens, we'll be ready to set the
[`interactionId`](#dom-performanceeventtiming-interactionid) for the stored entry corresponding to
[`pointerdown`](https://w3c.github.io/pointerevents/#dfn-pointerdown). If it is
[`pointercancel`](https://w3c.github.io/pointerevents/#dfn-pointercancel), this means we do not want to assign a new interaction
ID to the
[`pointerdown`](https://w3c.github.io/pointerevents/#dfn-pointerdown). If it is
[`pointerup`](https://w3c.github.io/pointerevents/#dfn-pointerup), we compute a new interaction ID and set it on both the
[`pointerdown`](https://w3c.github.io/pointerevents/#dfn-pointerdown) and the
[`pointerup`](https://w3c.github.io/pointerevents/#dfn-pointerup) (and later, the
[`click`](https://w3c.github.io/pointerevents/#dfn-click) if it occurs).

### 3.7. Initialize event timing

When asked to [initialize event timing], with `event`,
`processingStart`, and `interactionId` as inputs,
run the following steps:

1. If the algorithm to determine if `event` should be
 [considered for Event
 Timing](#considered-for-event-timing) returns false, then return null.

2. Let `timingEntry` be a new
 [`PerformanceEventTiming`](#performanceeventtiming) object with `event`'s [relevant
 realm](https://html.spec.whatwg.org/multipage/webappapis.html#concept-relevant-realm).

3. Set `timingEntry`'s
 [`name`](https://w3c.github.io/performance-timeline/#dom-performanceentry-name) to `event`'s
 [`type`](https://dom.spec.whatwg.org/#dom-event-type) attribute value.

4. Set `timingEntry`'s
 [`entryType`](https://w3c.github.io/performance-timeline/#dom-performanceentry-entrytype) to \"`event`\".

5. Set `timingEntry`'s
 [`startTime`](https://w3c.github.io/performance-timeline/#dom-performanceentry-starttime) to `event`'s
 [`timeStamp`](https://dom.spec.whatwg.org/#dom-event-timestamp) attribute value.

6. Set `timingEntry`'s
 [`processingStart`](#dom-performanceeventtiming-processingstart) to `processingStart`.

7. Set `timingEntry`'s
 [`cancelable`](#dom-performanceeventtiming-cancelable) to `event`'s
 [`cancelable`](https://dom.spec.whatwg.org/#dom-event-cancelable) attribute value.

8. Set `timingEntry`'s
 [`interactionId`](#dom-performanceeventtiming-interactionid) to `interactionId`.

9. Return `timingEntry`.

### 3.8. Finalize event timing

When asked to [finalize event timing], with `timingEntry`,
`event`, `target`, and `processingEnd`
as inputs, run the following steps:

1. If `timingEntry` is null, then return.

2. Let `relevantGlobal` be `target`'s [relevant
 global
 object](https://html.spec.whatwg.org/multipage/webappapis.html#concept-relevant-global).

3. If `relevantGlobal` does not
 [implement](https://webidl.spec.whatwg.org/#implements)
 [`Window`](https://html.spec.whatwg.org/multipage/nav-history-apis.html#window), return.

4. Set `timingEntry`'s
 [`processingEnd`](#dom-performanceeventtiming-processingend) to `processingEnd`.

5. Assert that `target`
 [implements](https://webidl.spec.whatwg.org/#implements)
 [`Node`](https://dom.spec.whatwg.org/#node).

 This assertion holds due to the types of events
 supported by the Event Timing API.

6. Set `timingEntry`'s
 [eventTarget](#eventtarget)
 to `target`.

 This will set
 [eventTarget](#eventtarget)
 to the last event target. So if
 [retargeting](https://dom.spec.whatwg.org/#retarget) occurs, the last target, closest to the
 [root](https://dom.spec.whatwg.org/#concept-tree-root), will be used.

7. Set `timingEntry`'s
 [`targetSelector`](#dom-performanceeventtiming-targetselector) to the result of running the algorithm to [generate
 a CSS
 selector](#generate-a-css-selector) with `target` as input.

8. If `event`'s
 [`type`](https://dom.spec.whatwg.org/#dom-event-type) attribute value is
 [`pointerdown`](https://w3c.github.io/pointerevents/#dfn-pointerdown):

 1. Let `pendingPointerDowns` be
 `relevantGlobal`'s [pending pointer
 downs](#pending-pointer-downs).

 2. Let `pointerId` be `event`'s
 [`pointerId`](https://w3c.github.io/pointerevents/#dom-pointerevent-pointerid).

 3. If `pendingPointerDowns`\[`pointerId`\]
 exists:

 1. Let `previousPointerDownEntry` be
 `pendingPointerDowns`\[`pointerId`\].

 2. Add `previousPointerDownEntry` to
 `relevantGlobal`'s [entries to be
 queued](#entries-to-be-queued).

 4. Set `pendingPointerDowns`\[`pointerId`\]
 to `timingEntry`.

 5. Set `relevantGlobal`'s [is contextmenu
 triggered](#is-contextmenu-triggered) to false.

9. Otherwise, if `event`'s
 [`type`](https://dom.spec.whatwg.org/#dom-event-type) attribute value is
 [`keydown`](https://w3c.github.io/uievents/#event-type-keydown):

 1. If `event`'s
 [`isComposing`](https://w3c.github.io/uievents/#dom-keyboardevent-iscomposing) attribute value is `true`:

 1. Append `timingEntry` to
 `relevantGlobal`'s [entries to be
 queued](#entries-to-be-queued).

 2. Return.

 2. Let `pendingKeyDowns` be
 `relevantGlobal`'s [pending key
 downs](#pending-key-downs).

 3. Let `code` be `event`'s
 [`keyCode`](https://w3c.github.io/uievents/#dom-keyboardevent-keycode) attribute value.

 4. If `pendingKeyDowns`\[`code`\] exists:

 1. Let `previousKeyDownEntry` be
 `pendingKeyDowns`\[`code`\].

 2. If `code` is not 229:

 1. Increase `relevantGlobal`'s [user interaction
 value](#user-interaction-value) value by a small number chosen by the
 user agent.

 2. Set `previousKeyDownEntry`'s
 [`interactionId`](#dom-performanceeventtiming-interactionid) to `relevantGlobal`'s [user
 interaction
 value](#user-interaction-value).

 229 is a special case since it corresponds
 to IME keyboard events. Sometimes multiple of these are sent
 by the user agent, and they do not correspond to holding a
 key down repeatedly.

 3. Add `previousKeyDownEntry` to
 `relevantGlobal`'s [entries to be
 queued](#entries-to-be-queued).

 5. Set `pendingKeyDowns`\[`code`\] to
 `timingEntry`.

10. Otherwise:

 1. Append `timingEntry` to `relevantGlobal`'s
 [entries to be
 queued](#entries-to-be-queued).

### 3.9. Dispatch pending Event Timing entries

When asked to [dispatch pending Event Timing
entries] for a
[`Document`](https://dom.spec.whatwg.org/#document) `doc`, run the following steps:

1. Let `window` be `doc`'s [relevant global
 object](https://html.spec.whatwg.org/multipage/webappapis.html#concept-relevant-global).

2. Let `renderingTimestamp` be the [current high resolution
 time](https://w3c.github.io/hr-time/#dfn-current-high-resolution-time).

3. For each `timingEntry` in `window`'s [entries
 to be queued](#entries-to-be-queued):

 1. [Set event timing entry
 duration](#set-event-timing-entry-duration) passing `timingEntry`,
 `window`, and `renderingTimestamp`.

 2. If `timingEntry`'s
 [`duration`](https://w3c.github.io/performance-timeline/#dom-performanceentry-duration) attribute value is greater than or equal to 16,
 then
 [queue](https://w3c.github.io/performance-timeline/#dfn-queue-a-performanceentry) `timingEntry`.

4. Set `window`'s [entries to be
 queued](#entries-to-be-queued) to an empty list.

5. For each `pendingPointerDownEntry` in the
 [values](https://infra.spec.whatwg.org/#map-getting-the-values) from `window`'s [pending pointer
 downs](#pending-pointer-downs):

 1. [Set event timing entry
 duration](#set-event-timing-entry-duration) passing `pendingPointerDownEntry`,
 `window`, and `renderingTimestamp`.

6. For each `pendingKeyDownEntry` in the
 [values](https://infra.spec.whatwg.org/#map-getting-the-values) from `window`'s [pending key
 downs](#pending-key-downs):

 1. [Set event timing entry
 duration](#set-event-timing-entry-duration) passing `pendingKeyDownEntry`,
 `window`, and `renderingTimestamp`.

When asked to [set event timing entry
duration] given a
[`PerformanceEventTiming`](#performanceeventtiming) `timingEntry`, a
[`Window`](https://html.spec.whatwg.org/multipage/nav-history-apis.html#window) `window`, and a
[`DOMHighResTimeStamp`](https://w3c.github.io/hr-time/#idl-def-domhighrestimestamp) `renderingTimestamp`, perform the following
steps:

1. If `timingEntry`'s
 [`duration`](https://w3c.github.io/performance-timeline/#dom-performanceentry-duration) attribute value is nonzero, return.

2. Let `start` be `timingEntry`'s
 [`startTime`](https://w3c.github.io/performance-timeline/#dom-performanceentry-starttime) attribute value.

3. Set `timingEntry`'s
 [`duration`](https://w3c.github.io/performance-timeline/#dom-performanceentry-duration) to a
 [`DOMHighResTimeStamp`](https://w3c.github.io/hr-time/#idl-def-domhighrestimestamp) resulting from
 `renderingTimestamp`` - ``start`,
 with granularity of 8ms or less.

4. Let `name` be `timingEntry`'s
 [`name`](https://w3c.github.io/performance-timeline/#dom-performanceentry-name) attribute value.

5. Perform the following steps to update the event counts:

 1. Let `eventCounts` be `window`'s
 [eventCounts](#window-eventcounts).

 2. Assert that `eventCounts`
 [contains](https://infra.spec.whatwg.org/#map-exists) `name`.

 3. [Set](https://infra.spec.whatwg.org/#map-set) `eventCounts`\[`name`\]
 to `eventCounts`\[`name`\] + 1.

6. If `window`'s [has dispatched input
 event](#has-dispatched-input-event) is false, and `timingEntry`'s
 [`interactionId`](#dom-performanceeventtiming-interactionid) is not 0, run the following steps:

 1. Let `firstInputEntry` be a copy of
 `timingEntry`.

 2. Set `firstInputEntry`'s
 [`entryType`](https://w3c.github.io/performance-timeline/#dom-performanceentry-entrytype) to \"`first-input`\".

 3. [queue](https://w3c.github.io/performance-timeline/#dfn-queue-a-performanceentry) `firstInputEntry`.

 4. Set `window`'s [has dispatched input
 event](#has-dispatched-input-event) to true.

### 3.10. Target Selectors

To [generate a CSS selector] given an
[`EventTarget`](https://dom.spec.whatwg.org/#eventtarget) `target`, run the following steps:

1. If `target` is a
 [`Node`](https://dom.spec.whatwg.org/#node), run the following steps:

 1. Let `selector` be a string with an initial value of
 `target`'s
 [`nodeName`](https://dom.spec.whatwg.org/#dom-node-nodename).

 2. If `target` is an
 [`Element`](https://dom.spec.whatwg.org/#element), run the following steps:

 1. If `target` has an \`id\` attribute, set
 `selector` to the
 [concatenation](https://infra.spec.whatwg.org/#string-concatenate) of « `selector`, \"#\", the
 value of the \`id\` attribute ».

 2. Otherwise, if `target` has a \`src\` attribute,
 set `selector` to the
 [concatenation](https://infra.spec.whatwg.org/#string-concatenate) of « `selector`, \"\[src=\", the
 value of the \`src\` attribute, \"\]\" ».

 3. Return `selector`.

2. Otherwise, return an empty string.

## 4. Security & privacy considerations

We would not like to introduce more high resolution timers to the web
platform due to the security concerns entailed by such timers. Event
handler timestamps have the same accuracy as
[`performance.now()`](https://w3c.github.io/hr-time/#dom-performance-now). Since
[`processingStart`](#dom-performanceeventtiming-processingstart) and
[`processingEnd`](#dom-performanceeventtiming-processingend) could be computed without using this API, exposing
these attributes does not produce new attack surfaces. Thus,
[`duration`](https://w3c.github.io/performance-timeline/#dom-performanceentry-duration) is the only one which requires further consideration.

The
[`duration`](https://w3c.github.io/performance-timeline/#dom-performanceentry-duration) has an 8 millisecond granularity (it is computed as
such by performing rounding). Thus, a high resolution timer cannot be
produced from these timestamps. However, it does introduce new
information that is not readily available to web developers: the time
pixels draw after an event has been processed. We do not find security
or privacy concerns with exposing the timestamp, especially given its
granularity. In an effort to expose the minimal amount of new
information that is useful, we decided to pick 8 milliseconds as the
granularity. This allows relatively precise timing even for 120Hz
displays.

The choice of 104ms as the default cutoff value for the
[`duration`](https://w3c.github.io/performance-timeline/#dom-performanceentry-duration) is just the first multiple of 8 greater than 100ms. An
event whose rounded duration is greater than or equal to 104ms will have
its pre-rounded duration greater than or equal to 100ms. Such events are
not handled within 100ms and will likely negatively impact user
experience.

The choice of 16ms as the minimum value allowed for
[`durationThreshold`](#dom-performanceobserverinit-durationthreshold) is because it enables the typical use-case of making
sure that the response is smooth. In 120Hz displays, a response that
skips more than a single frame will be at least 16ms, so the entry
corresponding to this user input will be surfaced in the API under the
minimum value.
