//! The attestation certificate a virtual U2F authenticator conveys in a
//! "fido-u2f" attestation statement's x5c (WebAuthn 8.6): an X.509 v3
//! certificate (RFC 5280 4.1) for a P-256 attestation key, self-signed with
//! ecdsa-with-SHA256 (RFC 5758 3.2), as Chromium's virtual FIDO device makes
//! one for its attestation key (device/fido/virtual_fido_device.cc,
//! GenerateAttestationCertificate). Its validity is fixed - no clock is read.

const std = @import("std");
const Allocator = std.mem.Allocator;
const webcrypto = @import("webcrypto");
const der = webcrypto.der;
const key_formats = webcrypto.key_formats;
const keys = @import("keys.zig");

/// 1.2.840.10045.4.3.2 ecdsa-with-SHA256.
const ecdsa_with_sha256 = "\x2a\x86\x48\xce\x3d\x04\x03\x02";
/// 2.5.4.3 commonName.
const common_name = "\x55\x04\x03";

pub const Error = error{ OutOfMemory, InvalidKey };

/// A DER certificate for `key` (an ES256 key), subject and issuer
/// CN=`name`. Caller owns it.
pub fn selfSigned(allocator: Allocator, key: keys.PrivateKey, serial: []const u8, name: []const u8) Error![]u8 {
    if (key != .es256) return error.InvalidKey;
    var arena_state = std.heap.ArenaAllocator.init(allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    const algorithm = try enc(arena, 0x30, &.{try enc(arena, 6, &.{ecdsa_with_sha256})});
    const rdn = try enc(arena, 0x31, &.{try enc(arena, 0x30, &.{ try enc(arena, 6, &.{common_name}), try enc(arena, 0x0c, &.{name}) })});
    const dn = try enc(arena, 0x30, &.{rdn});
    // RFC 5280 4.1.2.5: UTCTime through 2049.
    const validity = try enc(arena, 0x30, &.{ try enc(arena, 0x17, &.{"250101000000Z"}), try enc(arena, 0x17, &.{"491231235959Z"}) });

    const Es256 = std.crypto.sign.ecdsa.EcdsaP256Sha256;
    const secret = Es256.SecretKey.fromBytes(key.es256) catch return error.InvalidKey;
    const pair = Es256.KeyPair.fromSecretKey(secret) catch return error.InvalidKey;
    const point = pair.public_key.toUncompressedSec1();
    const spki = key_formats.spki(arena, key_formats.Oid.ec, .{ .tag = 6, .content = key_formats.Oid.p256 }, &point) catch return error.OutOfMemory;

    // A positive serial number (RFC 5280 4.1.2.2).
    var serial_bytes = try arena.dupe(u8, serial);
    if (serial_bytes.len > 0) serial_bytes[0] &= 0x7f;
    const serial_int = der.encodeInteger(arena, serial_bytes) catch return error.OutOfMemory;

    const version = try enc(arena, 0xa0, &.{"\x02\x01\x02"});
    const tbs = try enc(arena, 0x30, &.{ version, serial_int, algorithm, dn, validity, dn, spki });
    const signature = try key.sign(arena, tbs);
    const bits = try enc(arena, 3, &.{ "\x00", signature });
    return enc(allocator, 0x30, &.{ tbs, algorithm, bits });
}

fn enc(allocator: Allocator, tag: u8, parts: []const []const u8) Error![]u8 {
    return der.encode(allocator, tag, parts) catch error.OutOfMemory;
}

/// The uncompressed SEC 1 point of a certificate's subject public key
/// (a view into `certificate`).
pub fn subjectPublicKey(certificate: []const u8) error{DataError}![]const u8 {
    var cert = der.sequence(certificate) catch return error.DataError;
    var tbs: der.Reader = .{ .remaining = cert.read(0x30) catch return error.DataError };
    _ = tbs.read(0xa0) catch return error.DataError; // version
    _ = tbs.read(2) catch return error.DataError; // serialNumber
    _ = tbs.read(0x30) catch return error.DataError; // signature
    _ = tbs.read(0x30) catch return error.DataError; // issuer
    _ = tbs.read(0x30) catch return error.DataError; // validity
    _ = tbs.read(0x30) catch return error.DataError; // subject
    var spki: der.Reader = .{ .remaining = tbs.read(0x30) catch return error.DataError };
    _ = spki.read(0x30) catch return error.DataError;
    return spki.bits() catch error.DataError;
}

test "a self-signed certificate carries the key and verifies with it" {
    const a = std.testing.allocator;
    var stream: keys.TestRandom = .{ .seed = 5 };
    const key = keys.PrivateKey.generate(.es256, stream.random());
    const cert = try selfSigned(a, key, "\x81\x02\x03\x04", "Crane Virtual U2F Authenticator");
    defer a.free(cert);
    const point = try subjectPublicKey(cert);
    const Es256 = std.crypto.sign.ecdsa.EcdsaP256Sha256;
    const public = try Es256.PublicKey.fromSec1(point);
    var outer = try der.sequence(cert);
    const tbs_content = try outer.read(0x30);
    _ = try outer.read(0x30);
    const sig_bits = try outer.bits();
    // Re-encode the TBSCertificate's TLV to verify the signature over it.
    const tbs = try der.encode(a, 0x30, &.{tbs_content});
    defer a.free(tbs);
    try (try Es256.Signature.fromDer(sig_bits)).verify(tbs, public);
}
