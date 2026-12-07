//! kit/curl verifies a server's certificates with Chrome's verifier (queue
//! 276 step 4): BoringSSL's pki path builder, run as Chrome runs it in
//! net/cert/cert_verify_proc_builtin.cc TryBuildPath at 157.0.8103.51 - a
//! CertPathBuilder over the trust store, the server's certificates as an
//! issuer source, KeyPurpose::SERVER_AUTH, anyPolicy, an iteration limit of
//! 20, and PathBuilderDelegateImpl's base, SimplePathBuilderDelegate with a
//! 1024-bit RSA floor and DigestPolicy::kStrong (no SHA-1).
//!
//! Two things a one-issuer-per-name verifier (OpenSSL's X509_verify_cert,
//! which BoringSSL's legacy x509 keeps) does not do:
//! - it backtracks: when the first candidate issuer leads nowhere, the next
//!   one with the same name and key identifier is tried (path_builder.cc
//!   CertPathIter::GetNextPath);
//! - it refuses a SHA-1 signature (simple_path_builder_delegate.cc
//!   IsSignatureAlgorithmAcceptable).
//!
//! Fixtures: tests/fetch/fixtures/boringssl1/ (README there).

const std = @import("std");
const testing = std.testing;
const kit = @import("kit_curl_share");
const tls12 = @import("tls1_tls12_server.zig");
const trust = kit.trust;

const dir = "tests/fetch/fixtures/boringssl1/";
const root = dir ++ "root.pem";
const untrusted_root = dir ++ "untrusted-root.pem";
const inter_from_untrusted = dir ++ "inter-from-untrusted.pem";
const inter_from_root = dir ++ "inter-from-root.pem";
const leaf = dir ++ "leaf.pem";
const leaf_sha1 = dir ++ "leaf-sha1.pem";
const leaf_sha256 = dir ++ "leaf-sha256.pem";

/// kit/curl's verdict on `presented` (PEM files, the server's order, its own
/// first) for "chrome-verify.test", against the anchor at `anchor_pem` alone.
fn verify(presented: []const []const u8, anchor_pem: []const u8) !trust.Verdict {
    var ders: std.ArrayList([]u8) = .empty;
    defer {
        for (ders.items) |der| testing.allocator.free(der);
        ders.deinit(testing.allocator);
    }
    for (presented) |path| {
        const der = try tls12.derOf(testing.allocator, path);
        ders.append(testing.allocator, der) catch |err| {
            testing.allocator.free(der);
            return err;
        };
    }
    const anchor = try tls12.derOf(testing.allocator, anchor_pem);
    defer testing.allocator.free(anchor);
    const anchors = trust.Anchors.fromDer(testing.allocator, &.{anchor}, &.{}) orelse return error.NoAnchors;
    defer anchors.destroy();
    const chain: []const []const u8 = @ptrCast(ders.items);
    return trust.verifyChain(anchors, chain, "chrome-verify.test");
}

test "a dead-end issuer first does not stop the path through the next one with the same name: the path builder backtracks" {
    if (!trust.enabled) return error.SkipZigTest;
    try testing.expectEqual(trust.Verdict.trusted, try verify(&.{ leaf, inter_from_untrusted, inter_from_root }, root));
    // The other order (control: one issuer per name finds it first).
    try testing.expectEqual(trust.Verdict.trusted, try verify(&.{ leaf, inter_from_root, inter_from_untrusted }, root));
    // With the untrusted root sent too, and the dead end alone (refused).
    try testing.expectEqual(trust.Verdict.trusted, try verify(&.{ leaf, inter_from_untrusted, untrusted_root, inter_from_root }, root));
    try testing.expectEqual(trust.Verdict.untrusted, try verify(&.{ leaf, inter_from_untrusted, untrusted_root }, root));
}

test "a certificate signed with SHA-1 is refused, as Chrome refuses it" {
    if (!trust.enabled) return error.SkipZigTest;
    try testing.expectEqual(trust.Verdict.untrusted, try verify(&.{leaf_sha1}, root));
    // The same certificate signed with SHA-256 (control).
    try testing.expectEqual(trust.Verdict.trusted, try verify(&.{leaf_sha256}, root));
}
