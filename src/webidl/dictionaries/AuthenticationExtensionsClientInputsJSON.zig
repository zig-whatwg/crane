//! WebIDL dictionary: AuthenticationExtensionsClientInputsJSON
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const runtime = @import("runtime");
const AuthenticationExtensionsLargeBlobInputsJSON = @import("AuthenticationExtensionsLargeBlobInputsJSON.zig").AuthenticationExtensionsLargeBlobInputsJSON;
const AuthenticationExtensionsPRFInputsJSON = @import("AuthenticationExtensionsPRFInputsJSON.zig").AuthenticationExtensionsPRFInputsJSON;

pub const AuthenticationExtensionsClientInputsJSON = struct {
    /// A WebIDL dictionary (the binding's dictionary rules read this marker).
    pub const webidl_dictionary = true;
    credentialProtectionPolicy: ?runtime.USVString = null,
    enforceCredentialProtectionPolicy: ?bool = null,
    getCredBlob: ?bool = null,
    minPinLength: ?bool = null,
    hmacCreateSecret: ?bool = null,
    appid: ?runtime.DOMString = null,
    appidExclude: ?runtime.DOMString = null,
    credProps: ?bool = null,
    prf: ?AuthenticationExtensionsPRFInputsJSON = null,
    largeBlob: ?AuthenticationExtensionsLargeBlobInputsJSON = null,
    remoteClientDataJSON: ?runtime.DOMString = null,

    /// Optional members' IDL default values: a member the value leaves
    /// unset is written with its default when converted to script.
    pub const member_defaults = .{
        .{ "enforceCredentialProtectionPolicy", .{ .boolean = false } },
    };
};
