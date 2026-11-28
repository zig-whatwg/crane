//! Credential Management Level 1 and Web Authentication Level 3: the
//! authenticator model, virtual authenticators and their automation, and
//! the client's realm-free steps (specs/w3c/webappsec-credential-
//! management.md, specs/w3c/webauthn.md).
//!
//! The parts here need no realm and no engine, and their tests run in the
//! `src-credentials` suite. The steps that run in a realm - the
//! CredentialsContainer algorithms, [[Create]] and
//! [[DiscoverFromExternalSource]], the ceremony on the event loop - are in
//! client.zig and ceremony.zig, which the impls delegate to.

pub const cbor = @import("cbor.zig");
pub const base64url = @import("base64url.zig");
pub const keys = @import("keys.zig");
pub const x509 = @import("x509.zig");
pub const authenticator = @import("authenticator.zig");
pub const virtual = @import("virtual.zig");
pub const automation = @import("automation.zig");
pub const rp_id = @import("rp_id.zig");

test {
    _ = cbor;
    _ = base64url;
    _ = keys;
    _ = x509;
    _ = authenticator;
    _ = virtual;
    _ = automation;
    _ = rp_id;
}
