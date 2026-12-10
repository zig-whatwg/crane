# Spec Compliance: Release Actions resets WebDriver's sources, not the browser's mouse

**Date**: 2026-12-10
**Lesson**: A WebDriver input state is the local end's set of sources: where each source is and what it holds. The element under the mouse belongs to the browser and outlives every Release Actions.

**Why**: WebDriver 15.8 Release Actions dispatches the input cancel list and then resets the input state. A new pointer source starts at the viewport's (0, 0) (15.2.3). Nothing in either step moves the browser's mouse:
- Blink keeps the element under the mouse in EventHandler (`last_node_under_mouse`, third_party/blink/renderer/core/input/event_handler.cc).
- Gecko keeps it in EventStateManager (`mLastMouseOverElement`, dom/events/EventStateManager.cpp).
- The next move or press computes its boundary events from that element, wherever the new source starts.

**What Happened**: Lane vendor1 (GH #283) made the WPT runner a WebDriver client, and the runner releases actions before every action sequence after a test's first, as wptrunner's ActionSequenceAction does. Crane's remote end kept the mouse device (`html.user_input.Pointer`) inside the input state, so Release Actions threw it away. css/selectors/hover-boundary-events.html moves to #a, then to #b in a second sequence: the second move came from no element, #a never heard mouseout, and the file went OK 1 -> TIMEOUT 0 in the lane's full A/B. The old runner had kept one Pointer per page and never released, so nothing had shown this.

**Fix**: The remote end owns one mouse per top-level browsing context (`src/webdriver/input.zig` `Mouse`), and its input states borrow it. Resetting the input state forgets only where WebDriver last put the mouse, which the drag threshold reads. A source starts at the viewport's origin as before: until a move of the new input state places the mouse, a press first moves it to the root element (no layout), with the boundary events from wherever the old state left it. Test: tests/webdriver/wd4_input_test.zig, "the mouse stays over its element across Release Actions".

**Takeaway**: **Keep the device's state (hover, the element under the pointer) with the browser and the protocol's state (sources, positions, pressed buttons) with the session: a protocol reset clears only the second.**
