# Debugging: A command's parsed bytes kept by a Browser are freed by the wrong heap

**Date**: 2026-11-28
**Lesson**: Bytes decoded with a WebDriver/CDP command's allocator and stored in an object the Browser owns are freed at the Browser's end by the Browser's heap, which aborts: copy every kept byte into the owner's allocator, and decode with the caller's.

**Why**: The automation entry points (credentials.automation, run for test_driver, WebDriver and CDP) take the CALLER's allocator - the command's - while the virtual authenticator they fill belongs to the Browser and frees with its own (`va.model.allocator`). Each Browser has a heap of its own (src/runtime/heap), and a free is checked against the heap that issued the block (`.other_heap`: "a free of a block another Browser's heap issued, or no heap").

**What Happened**: Lane webauthn1's first WPT probe crashed (ABRT) in webauthn/getcredential-timeout.https.html: "heap: a free of a block another Browser's heap issued", in Authenticator.deinit under TabState.removeAuthenticator. automation.addCredential had stored its base64url-decoded credential ID, RP ID, user handle and large blob - slices of the command's allocator - straight into the new Credential. Nothing failed until the authenticator was removed at the test's end.

**Fix**: Decode with the command's allocator (deferred frees), then dupe every byte the credential keeps into `va.model.allocator` in one block, so an out-of-memory midway frees what was duped and nothing else (src/credentials/automation.zig, addCredential's `fill:` block).

**Takeaway**: **An object's fields are freed by the object's owner: anything a caller-allocated parse produced must be copied into the owner's allocator before the owner keeps it - mixing them shows only at teardown, as a cross-heap free.**
