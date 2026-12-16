# Workflow: A PreToolUse guard cannot see the prompt, so a user's approval goes through UserPromptSubmit

**Date**: 2026-12-16

**Lesson**: A rule like "never do X unless the user asks for it in that message" cannot be enforced by a PreToolUse hook alone, because that hook sees only the tool call, never the user's message. Record the approval when the prompt arrives, from a UserPromptSubmit hook, and let the PreToolUse hook read it.

**Why**: Claude Code gives a PreToolUse hook the tool's name and input, the session id and the transcript path, but not the prompt that started the turn. A guard that refuses every match can never be satisfied, whatever the user writes.

**What Happened**: The user asked main to delete the last Swift binding file, an Xcode workspace. They said "delete it", then "yes", then "I already gave you fucking permission to delete it". crane_guard refused every attempt, and main asked the user to retype a magic phrase, which could not have worked either. The user had to run the command by hand.

**Fix**: crane_guard now also runs as the UserPromptSubmit hook.
- A user prompt that names an Xcode removal, or answers yes to main's last message when that message named one, writes the session id to `tmp/crane-guard-xcode-approval`.
- Every other user prompt deletes the file.
- Notifications and other agents' messages, which also reach UserPromptSubmit, never set or clear it.
- In PreToolUse, the Xcode rule is lifted only when the file holds the current session id, in the main conversation (never a subagent), and for that rule alone.

**Takeaway**: **When a guard's rule depends on what the user said, check whether the hook can see what the user said. If it cannot, record the user's words at UserPromptSubmit; never ask the user to repeat a phrase the guard cannot read.**
