# Spec Compliance: A WebDriver remote end accepts only the permission names its own browser keeps a state for

**Date**: 2026-12-07
**Lesson**: Before writing "browser X's WebDriver accepts name N", read that remote end's set-permission path: each one accepts only the names it maps to a permission it implements, and the three browsers' lists differ.

**Why**: Permissions B.1.1 "Set Permission" step 4 converts the descriptor to the "permission descriptor type matching" its name, and which names have a descriptor type is left to each implementation. A remote end's list is therefore the list of permissions its own browser keeps, not a spec list.

**What Happened**: GH #205 (lane gate1). The WPT runner's test_driver.set_permission refused clipboard-read, because it validated names with permissions.query's list, and so clipboard-apis/permissions/readText-granted.https.html was the 0.1 gate's one hard blocker. The triage and the issue both said that Chrome's and Firefox's WebDriver accept the clipboard names. Reading the sources showed otherwise:
- Firefox 160 refuses them. Both remote/marionette/driver.sys.mjs permissions_setPermission and the BiDi permissions module call navigator.permissions.parseSetParameters, which converts to dom/webidl/Permissions.webidl's PermissionName enum (its query list, with no clipboard name), so they answer InvalidArgumentError.
- WebKit's remote end sets no permission except storage-access (BidiPermissionsAgent.cpp).
- Only Chrome takes the names: CDP Browser.setPermission's PermissionDescriptorToPermissionType maps clipboard-read to CLIPBOARD_READ_WRITE and clipboard-write to CLIPBOARD_SANITIZED_WRITE.
The fix (src/permissions/automation.zig setPermissionName) states the shared rule instead of a browser list: the names permissions.query supports, plus the clipboard permissions that Crane's store holds a state for (Clipboard.readPermission reads clipboard-read). The issue's public text was corrected.

**Fix**:
1. For each browser, follow the command from its driver to the name check: ChromeDriver -> CDP browser_handler.cc; Marionette or BiDi -> Permissions.cpp ParseSetParameters -> Permissions.webidl; WebKit BidiPermissionsAgent.cpp.
2. Accept a name when Crane keeps a permission state for it, and say which browsers do the same.
3. Keep permissions.query's own list separate: the query refuses clipboard names in Firefox and Safari even where a remote end sets them.

**Takeaway**: **A remote end's permission names are its browser's own permissions: check each driver's source before you cite it, and derive Crane's list from the permissions Crane itself keeps.**
