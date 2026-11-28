//! Implementation for CredentialsContainer interface
//!
//! Credential Management Level 1 2.3: navigator.credentials. Its methods
//! run "Request a Credential", "Store a Credential", "Create a Credential"
//! and "Prevent Silent Access" (2.5), with PublicKeyCredential's internal
//! methods (WebAuthn Level 3 5.1.3-5.1.5), in src/credentials/client.zig.
//! The object keeps nothing of its own: a settings object's active
//! credential types are its realm's ceremonies, which the Browser keeps
//! (client.Ceremonies).

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const webidl = @import("webidl");
const dom = @import("dom");
const credentials = @import("credentials");
const client = credentials.client;
const CredentialsContainer = interfaces.CredentialsContainer;

pub const State = CredentialsContainer.State;

pub const ImplError = error{
    NotImplemented,
};

pub const InternalState = struct {};

/// The hook this impl owns: a document's end ends its ceremonies (HTML's
/// unloading document cleanup steps; WebAuthn is [Exposed=Window], so a
/// worker's end has none).
pub fn installHooks() void {
    dom.unloading_cleanup.installDocumentOnly(&client.endEnvironment);
}

/// Operation: store(credential)
pub fn call_store(instance: *runtime.Instance, credential: *runtime.Instance) anyerror!runtime.JSValue {
    return client.store(instance, credential);
}

/// Operation: get(options)
pub fn call_get(instance: *runtime.Instance, options: webidl.Opt(dictionaries.CredentialRequestOptions)) anyerror!runtime.JSValue {
    return client.get(instance, if (options.wasPassed()) options.getValue() else .{});
}

/// Operation: preventSilentAccess()
pub fn call_preventSilentAccess(instance: *runtime.Instance) anyerror!runtime.JSValue {
    return client.preventSilentAccess(instance);
}

/// Operation: create(options)
pub fn call_create(instance: *runtime.Instance, options: webidl.Opt(dictionaries.CredentialCreationOptions)) anyerror!runtime.JSValue {
    return client.create(instance, if (options.wasPassed()) options.getValue() else .{});
}
