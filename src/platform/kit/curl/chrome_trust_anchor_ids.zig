//! The TLS trust anchor IDs (draft-ietf-tls-trust-anchor-ids) the Chrome
//! Root Store gives its anchors: Chromium's net/data/ssl/chrome_root_store/
//! root_store.textproto at tag 157.0.8103.51 (version_major 42), every
//! `trust_anchors` and `additional_certs` entry with a `trust_anchor_id` -
//! 28 of them - by the SHA-256 of the certificate (`sha256_hex`), in the
//! file's order. BSD-3-Clause, Copyright The Chromium Authors (Chromium's LICENSE;
//! THIRD_PARTY_NOTICES.md): the data copied, as the licence allows.
//!
//! Chrome 157 sends every one in its ClientHello's trust_anchors extension
//! (SSLContextConfig::SelectAllTrustAnchorIDs, net/ssl/ssl_config_service.cc;
//! ssl_connect_job.cc): 186 bytes in chrome1.jsonl. Crane requests the IDs
//! of the anchors its Browser trusts - the platform's store, not Chrome's -
//! that the Chrome Root Store names ([ruling boringssl1-1] D2), and sends no
//! extension when none matches, as Chrome sends none with no IDs
//! (SSLContextConfig::ShouldAdvertiseTrustAnchorIDs). trust.zig builds the
//! list (`Anchors.trust_anchor_ids`), chrome_tls.zig sends it.

pub const Entry = struct {
    /// SHA-256 of the certificate's DER.
    sha256: [32]u8,
    /// The trust anchor ID, as it goes on the wire (a relative OID's bytes).
    id: []const u8,
};

fn hexDigest(comptime text: *const [64]u8) [32]u8 {
    @setEvalBranchQuota(10_000);
    var out: [32]u8 = undefined;
    _ = @import("std").fmt.hexToBytes(&out, text) catch unreachable;
    return out;
}

pub const entries = [_]Entry{
    .{ .sha256 = hexDigest("31ad6648f8104138c738f39ea4320133393e3a18cc02296ef97c2ac9ef6731d0"), .id = "\x83\x9a\x64\x8c\x9b\x2d\x01\x0a" }, // 52580.200109.1.10 (trust_anchors)
    .{ .sha256 = hexDigest("cb3ccbb76031e5e0138f8dd39a23f9de47ffc35e43c1144cea27d46a5ab1cb5f"), .id = "\x83\x9a\x64\x8c\x9b\x2d\x01\x09" }, // 52580.200109.1.9 (trust_anchors)
    .{ .sha256 = hexDigest("d947432abde7b7fa90fc2e6b59101b1280e0e1c7e4e40fa3c6887fff57a7f4cf"), .id = "\xd6\x79\x09\x01" }, // 11129.9.1 (trust_anchors)
    .{ .sha256 = hexDigest("349dfa4058c5e263123b398ae795573c4e1313c83fe68f93556cd5e8031b3c7d"), .id = "\xd6\x79\x09\x04" }, // 11129.9.4 (trust_anchors)
    .{ .sha256 = hexDigest("96bcec06264976f37460779acf28c5a7cfe8a3c0aae11a8ffcee05c0bddf08c6"), .id = "\x82\xdf\x13\x02\x01" }, // 44947.2.1 (trust_anchors)
    .{ .sha256 = hexDigest("88ef81de202eb018452e43f864725cea5fbd1fc2d9d205730709c5d8b8690f46"), .id = "\x83\x9a\x64\x8c\x9b\x2d\x01\x08" }, // 52580.200109.1.8 (trust_anchors)
    .{ .sha256 = hexDigest("8fe4fb0af93a4d0d67db0bebb23e37c71bf325dcbcdd240ea04daf58b47e1840"), .id = "\x83\x9a\x64\x8c\x9b\x2d\x01\x07" }, // 52580.200109.1.7 (trust_anchors)
    .{ .sha256 = hexDigest("69729b8e15a86efc177a57afb7171dfc64add28c2fca8cf1507e34453ccb1470"), .id = "\x82\xdf\x13\x02\x06" }, // 44947.2.6 (trust_anchors)
    .{ .sha256 = hexDigest("018e13f0772532cf809bd1b17281867283fc48c6e13be9c69812854a490c1b05"), .id = "\x83\x9a\x64\x8c\x9b\x2d\x01\x13" }, // 52580.200109.1.19 (trust_anchors)
    .{ .sha256 = hexDigest("371a00dc0533b3721a7eeb40e8419e70799d2b0a0f2c1d80693165f7cec4ad75"), .id = "\x83\x9a\x64\x8c\x9b\x2d\x01\x12" }, // 52580.200109.1.18 (trust_anchors)
    .{ .sha256 = hexDigest("552f7bdcf1a7af9e6ce672017f4f12abf77240c78e761ac203d1d9d20ac89988"), .id = "\x83\x9a\x64\x8c\x9b\x2d\x01\x0b" }, // 52580.200109.1.11 (trust_anchors)
    .{ .sha256 = hexDigest("7d05ebb682339f8c9451ee094eebfefa7953a114edb2f44949452fab7d2fc185"), .id = "\x83\x9a\x64\x8c\x9b\x2d\x01\x0c" }, // 52580.200109.1.12 (trust_anchors)
    .{ .sha256 = hexDigest("7e37cb8b4c47090cab36551ba6f45db840680fba166a952db100717f43053fc2"), .id = "\x83\x9a\x64\x8c\x9b\x2d\x01\x0d" }, // 52580.200109.1.13 (trust_anchors)
    .{ .sha256 = hexDigest("b10b6f00e609509e8700f6d34687a2bfce38ea05a8fdf1cdc40c3a2a0d0d0e45"), .id = "\xd6\x79\x09\x05" }, // 11129.9.5 (additional_certs)
    .{ .sha256 = hexDigest("e6fe22bf45e4f0d3b85c59e02c0f495418e1eb8d3210f788d48cd5e1cb547cd4"), .id = "\xd6\x79\x09\x06" }, // 11129.9.6 (additional_certs)
    .{ .sha256 = hexDigest("2fe357db13751ff9160e87354975b3407498f41c9bd16a48657866e6e5a9b4c7"), .id = "\xd6\x79\x09\x07" }, // 11129.9.7 (additional_certs)
    .{ .sha256 = hexDigest("dc9416c2f855126d6de977677538f2f967ff4998e90dfa435a17219be077fc06"), .id = "\xd6\x79\x09\x08" }, // 11129.9.8 (additional_certs)
    .{ .sha256 = hexDigest("1dfc1605fbad358d8bc844f76d15203fac9ca5c1a79fd4857ffaf2864fbebf96"), .id = "\xd6\x79\x09\x0a" }, // 11129.9.10 (additional_certs)
    .{ .sha256 = hexDigest("9c3f2fd11c57d7c649ad5a0932c0f0d29756f6a0a1c74c43e1e89a62d64cd320"), .id = "\xd6\x79\x09\x0b" }, // 11129.9.11 (additional_certs)
    .{ .sha256 = hexDigest("9f819a4c876e12dc84e6fe0e37c1a69b137094b453fa98449398f4b71f4d0092"), .id = "\xd6\x79\x09\x0c" }, // 11129.9.12 (additional_certs)
    .{ .sha256 = hexDigest("d0c97e56c7b0ba812d944ad771f7799b5d4144a2327a4e416554f7ee2aa0aeae"), .id = "\xd6\x79\x09\x0d" }, // 11129.9.13 (additional_certs)
    .{ .sha256 = hexDigest("812c212e9e45dc5005c7f47411183f5fb2ff1baee184d3354b2e93d78c280164"), .id = "\xd6\x79\x09\x0f" }, // 11129.9.15 (additional_certs)
    .{ .sha256 = hexDigest("54715420224c5b65beed018dc3940d7338c577e322d5488f633d8c6a8fed61b2"), .id = "\x82\xdf\x13\x02\x0d" }, // 44947.2.13 (additional_certs)
    .{ .sha256 = hexDigest("ac1274542267f17b525535b5563bf731febb182533b46a82dc869cb64eb528c0"), .id = "\x82\xdf\x13\x02\x0e" }, // 44947.2.14 (additional_certs)
    .{ .sha256 = hexDigest("4185df97806c2ba76f1d79823f112ffa639a49ccdc990908102067ab6412b886"), .id = "\x82\xdf\x13\x02\x0f" }, // 44947.2.15 (additional_certs)
    .{ .sha256 = hexDigest("131fce7784016899a5a00203a9efc80f18ebbd75580717edc1553580930836ec"), .id = "\x82\xdf\x13\x02\x12" }, // 44947.2.18 (additional_certs)
    .{ .sha256 = hexDigest("d3b128216a843f8ef1321501f5df52a5df52939ee2c19297712cd3de4d419354"), .id = "\x82\xdf\x13\x02\x13" }, // 44947.2.19 (additional_certs)
    .{ .sha256 = hexDigest("24d45aa9b8d6053d281f3842c8cc0c6c1af7ccdfd42dd5c12f6a74fa9323f7a2"), .id = "\x82\xdf\x13\x02\x14" }, // 44947.2.20 (additional_certs)
};

test "28 entries, each ID non-empty and short enough for its one-byte length prefix" {
    try @import("std").testing.expectEqual(@as(usize, 28), entries.len);
    for (entries) |entry| try @import("std").testing.expect(entry.id.len > 0 and entry.id.len < 256);
}
