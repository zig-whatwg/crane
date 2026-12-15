# Spec Compliance: A JSON form missing a defaulted member writes the default back

**Date**: 2026-12-15
**Lesson**: When a conversion reads a "JSON" dictionary into its IDL twin, every member the twin has must have a JSON counterpart - a twin member with an IDL default and no counterpart silently comes back as its default, not as the input.

**Why**: WebIDL writes a defaulted dictionary member whenever the value converts to script (Crane: `member_defaults`, conversions.zig writeDictionaryMembers), so a member the JSON dictionary never declared is dropped at the binding and then reappears, set to its default. The failure reads "expected true but got false", not "missing".

**What Happened**: GH #475. `PublicKeyCredential.parseCreationOptionsFromJSON({... extensions: {enforceCredentialProtectionPolicy: true}})` returned `enforceCredentialProtectionPolicy: false`. FIDO CTAP adds credProtect's members (`enforceCredentialProtectionPolicy = false`) to AuthenticationExtensionsClientInputs, but declares no partial of AuthenticationExtensionsClientInputsJSON, and webref has none either, so Crane's JSON dictionary lacked them. WebAuthn 5.1.8 lets the JSON dictionary carry IANA-registered extensions and requires it for the inputs the client processes; Chrome (Blink authentication_extensions_client_inputs_json.idl, json.cc) and Firefox (WebAuthentication.webidl, PublicKeyCredential.cpp) both declare and copy them.

**Fix**: A supplementary partial dictionary (specs/supplementary/webauthn-ctap-extensions-json.idl) restating CTAP's members in the JSON dictionary, regenerated, and src/credentials/options_json.zig copying each one.

**Takeaway**: **For a JSON/IDL dictionary pair, diff their member lists (including every other spec's partials, which webref may give only one side) - and a test of a defaulted member must give it the non-default value, or the gap passes.**
