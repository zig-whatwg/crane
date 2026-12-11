# Testing: A Text node a script appends to body takes the parser's next text

**Date**: 2026-12-11
**Lesson**: A Text node that a parser-inserted script (or the microtasks after it) appends at the end of `<body>` is body's last child when the parser resumes, so the whitespace after `</script>` is appended to that node's data.

**Why**: HTML "insert a character": if there is a Text node immediately before the adjusted insertion location, the parser appends the data to it instead of making a new node. The parser does not care who created that Text node. A `promise_test` body runs in a microtask after the script ends, but still before the parser reads the next character, so it is caught the same way.

**What Happened**: Lane conf2 (GH #258): `crane/sel-retention.html` appended `document.createTextNode("kept selection")` to body inside a promise_test, then asserted `s.anchorNode.data === "kept selection"` after a few GC turns. Crane read `"kept selection\n"`: the newline between that `</script>` and the next `<script>` had joined the node. Chrome 157, Firefox 161 and Safari 27.0.1 read the same `"kept selection\n"`; body's children were `["\n", SCRIPT, "kept selection\n", SCRIPT]` in all three.

**Fix**: Put the node in an element of its own (`document.body.appendChild(document.createElement("div")).append(node)`), or create it after the parser has finished (in a load handler or after `await`ing a task), or compare with the data read back at creation time.

**Takeaway**: **A script-made Text node at the end of body while the parser is still running is not finished: the parser appends the next text to it. Put a test's text nodes in their own element.**
