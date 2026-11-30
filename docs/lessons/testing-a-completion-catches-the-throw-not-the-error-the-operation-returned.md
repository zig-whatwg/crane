# Testing: A completion catches the throw, not the error the operation returned

**Date**: 2026-11-29
**Lesson**: `engine.completionOf` returns the pending exception as the throw completion whatever error the steps returned, so a test that wants to pin an operation's *error contract* (ExceptionPending, never OperationFailed) must record the error the operation returned before the completion swallows it.

**Why**: A V8 adapter operation can throw (a serialization step's DataCloneError) and still return a different error to its caller. Here the inline `structuredSerializeForStorage` returned `OperationFailed` while that DataCloneError was pending. `completionOf` looks at what is pending first, hands back the DataCloneError, and the test's assertion on the thrown value's `name` passes either way.

**What Happened**: Lane blobsrc2 wrote a red test for review fix b1 ("a failed file read in the inline op is the steps' DataCloneError, never OperationFailed"). It ran the op inside `completionOf` and checked that the thrown name was "DataCloneError". At the unfixed tree f0744a501 the test passed (5/5 in tests/v8). The op did return OperationFailed, but the completion caught the exception that the step had already thrown.

**Fix**: The test's steps catch the operation's error, store it (`returned`), and rethrow it. After `completionOf`, the test asserts `returned != error.OperationFailed` as well as the thrown value's name (tests/v8/blobsrc2_storage_attachments_test.zig, `Thrown`).

**Takeaway**: **When the contract under test is the error an operation returns, assert that error itself: a completion reports what was thrown, and an operation can throw one thing and return another.**
