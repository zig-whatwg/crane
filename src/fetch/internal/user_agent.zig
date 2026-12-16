//! The default `User-Agent` value.
//!
//! Fetch's HTTP-network-or-cache fetch sends the environment default
//! `User-Agent` value (step 8.15) when a request has no `User-Agent` of its
//! own, and HTML's navigator.userAgent - in a Window and in a worker -
//! returns it, so the two always agree. A Browser's is its network
//! context's (BrowserConfig.user_agent, fetch.network.NetworkContext); this
//! is the one a Browser that sets none gets.
//!
//! Spec: https://fetch.spec.whatwg.org/#default-user-agent-value

const std = @import("std");
const builtin = @import("builtin");
// Crane's version: build.zig.zon's, through build.zig.
const build_options = @import("build_options");

/// Crane's version, build.zig.zon's `.version` (build_options.crane_version):
/// the one place it is written (the user, 2026-12-15 3:37 AM ET).
const crane_version = std.SemanticVersion.parse(build_options.crane_version) catch
    @compileError("build.zig.zon's .version is not a semantic version: " ++ build_options.crane_version);

/// Crane's product token in the `User-Agent` value (the user, 2026-11-20):
/// "Crane/<major>.<minor>", computed from build.zig.zon's version (the
/// release ruling of 2026-12-15, R2) - as Chrome's reduced user agent names
/// its major version and zeroes the rest, a patch release leaves it alone.
pub const product_token = std.fmt.comptimePrint("Crane/{d}.{d}", .{ crane_version.major, crane_version.minor });

/// The Chrome major version Crane's user agent names: V8's Chrome branch
/// (the V8 Crane builds is Chrome 157's). Chrome's reduced user agent and
/// its Sec-CH-UA brand list are both built from it.
pub const chrome_major = "157";

/// What the user agent says of the OS it runs on, in one place (the one OS
/// switch outside src/platform this file keeps - lint-platform's baseline):
/// - `unified`: Chrome's unified platform, frozen per OS in the reduced user
///   agent (components/embedder_support/user_agent_utils.cc GetUnifiedPlatform
///   at 157.0.8103.51) - macOS always "10_15_7", Linux always x86_64;
/// - `brand`: UA-CH 3.9's platform brand, Chromium's GetUserAgentPlatform
///   names;
/// - `mobile`: UA-CH 3.7's mobileness (a phone's OS).
const Os = struct { unified: []const u8, brand: []const u8, mobile: bool };
const os: Os = switch (builtin.os.tag) {
    .macos => .{ .unified = "Macintosh; Intel Mac OS X 10_15_7", .brand = "macOS", .mobile = false },
    .linux => if (builtin.abi.isAndroid())
        .{ .unified = "Linux; Android 10; K", .brand = "Android", .mobile = true }
    else
        .{ .unified = "X11; Linux x86_64", .brand = "Linux", .mobile = false },
    .windows => .{ .unified = "Windows NT 10.0; Win64; x64", .brand = "Windows", .mobile = false },
    .ios => .{ .unified = "iPhone; CPU iPhone OS 14_0 like Mac OS X", .brand = "iOS", .mobile = true },
    .fuchsia => .{ .unified = "Fuchsia", .brand = "Fuchsia", .mobile = false },
    else => .{ .unified = "X11; Linux x86_64", .brand = "Unknown", .mobile = false },
};
const unified_platform = os.unified;

/// Chrome's product: "Chrome/<major>.0.0.0", with " Mobile" on a phone.
const chrome_product = "Chrome/" ++ chrome_major ++ ".0.0.0" ++ (if (os.mobile) " Mobile" else "");

/// The default `User-Agent` value: implementation-defined (Fetch). Chrome
/// 157's reduced user agent (user_agent_utils.cc
/// BuildUserAgentFromOSAndProduct: "Mozilla/5.0 (%s) AppleWebKit/537.36
/// (KHTML, like Gecko) %s Safari/537.36") with Crane's product token
/// appended, as Edge appends "Edg/" (the user, 2026-12-05 5:56 PM ET; queue
/// 247). navigator.vendor stays "Crane" (ruling 2026-11-21).
pub const default_user_agent = "Mozilla/5.0 (" ++ unified_platform ++ ") AppleWebKit/537.36 (KHTML, like Gecko) " ++ chrome_product ++ " Safari/537.36 " ++ product_token;

/// HTML's navigator.appVersion in the Chrome/WebKit compatibility mode (the
/// mode productSub "20030107" names): the user agent string without its
/// leading "Mozilla/".
pub const app_version = default_user_agent["Mozilla/".len..];

/// HTML navigator.appVersion's getter steps for user agent string
/// `user_agent`, in the Chrome/WebKit navigator compatibility mode: "2. If
/// userAgent does not start with `Mozilla/5.0 (`, then return the empty
/// string. 3. Let trail be the substring of userAgent ... that follows the
/// "Mozilla/" prefix. 4. ... Return trail."
pub fn appVersionOf(user_agent: []const u8) []const u8 {
    if (!std.mem.startsWith(u8, user_agent, "Mozilla/5.0 (")) return "";
    return user_agent["Mozilla/".len..];
}

// ---- User-Agent Client Hints (WICG UA-CH; queue 247, [ruling net2-7]).

/// One entry of a brand list (UA-CH 4.1.2 "create brands").
pub const BrandVersion = struct { brand: []const u8, version: []const u8 };

/// Crane's brand and its significant version (its major), in Google
/// Chrome's place - the Edge model the user chose for the user agent
/// ([ruling net2-7] Q2) - and its full version, major.minor.patch (UA-CH's
/// full version is the whole version, as Chrome's "157.0.8103.51"; the 0.1
/// release ruling of 2026-12-15, R2). Both computed from build.zig.zon's
/// version; a pre-release ("-dev") is not part of either.
const crane_brand = "Crane";
const crane_significant_version = std.fmt.comptimePrint("{d}", .{crane_version.major});
const crane_full_version = std.fmt.comptimePrint("{d}.{d}.{d}", .{ crane_version.major, crane_version.minor, crane_version.patch });

/// UA-CH 4.1.3 "create arbitrary brand and version values", as Chromium
/// makes it (user_agent_utils.cc GetGreasedUserAgentBrandVersion, seeded by
/// the major version): "Not" GREASE-char "A" GREASE-char "Brand".
const grease_chars = [_][]const u8{ " ", "(", ":", "-", ".", "/", ")", ";", "=", "?", "_" };
const grease_versions = [_][]const u8{ "8", "99", "24" };
const seed = std.fmt.parseInt(usize, chrome_major, 10) catch @compileError("chrome_major is a decimal number");
const grease_brand = "Not" ++ grease_chars[seed % grease_chars.len] ++ "A" ++ grease_chars[(seed + 1) % grease_chars.len] ++ "Brand";
const grease_version = grease_versions[seed % grease_versions.len];

/// Chromium's stable shuffle of a three-brand list (user_agent_utils.cc
/// GetRandomOrder and ShuffleBrandList): entry `i` of [GREASE, Chromium,
/// brand] goes to position `order[i]`.
fn shuffled(list: [3]BrandVersion) [3]BrandVersion {
    const orders = [6][3]usize{ .{ 0, 1, 2 }, .{ 0, 2, 1 }, .{ 1, 0, 2 }, .{ 1, 2, 0 }, .{ 2, 0, 1 }, .{ 2, 1, 0 } };
    const order = orders[seed % orders.len];
    var out: [3]BrandVersion = undefined;
    for (list, 0..) |entry, i| out[order[i]] = entry;
    return out;
}

const brand_array = shuffled(.{
    .{ .brand = grease_brand, .version = grease_version },
    .{ .brand = "Chromium", .version = chrome_major },
    .{ .brand = crane_brand, .version = crane_significant_version },
});
const full_version_array = shuffled(.{
    .{ .brand = grease_brand, .version = grease_version ++ ".0.0.0" },
    .{ .brand = "Chromium", .version = chrome_major ++ ".0.0.0" },
    .{ .brand = crane_brand, .version = crane_full_version },
});

/// The user agent's brands (UA-CH 4.1.2): navigator.userAgentData.brands
/// and Sec-CH-UA.
pub const brands: []const BrandVersion = &brand_array;
/// The full version list (Sec-CH-UA-Full-Version-List,
/// getHighEntropyValues' fullVersionList): Chromium's reduced full version.
pub const full_version_list: []const BrandVersion = &full_version_array;

/// UA-CH 3.1 Sec-CH-UA: the brand list as a structured-field list of
/// strings, each with its `v` parameter.
pub const sec_ch_ua = blk: {
    var value: []const u8 = "";
    for (brand_array, 0..) |entry, i| value = value ++ (if (i > 0) ", " else "") ++ "\"" ++ entry.brand ++ "\";v=\"" ++ entry.version ++ "\"";
    break :blk value;
};

/// UA-CH 3.9: the platform brand (Chromium's GetUserAgentPlatform names).
pub const platform_name = os.brand;
pub const sec_ch_ua_platform = "\"" ++ platform_name ++ "\"";

/// UA-CH 3.7: whether the user agent prefers a mobile experience.
pub const mobile = os.mobile;
pub const sec_ch_ua_mobile = if (mobile) "?1" else "?0";

/// UA-CH's high-entropy values, as navigator.userAgentData's
/// getHighEntropyValues states them ([ruling net2-7] Q1: "what Crane
/// states"). Platform architecture and bitness as Chromium names them
/// (user_agent_utils.cc GetCpuArchitecture / GetCpuBitness: "arm" or "x86",
/// "64" or "32").
pub const architecture = switch (builtin.cpu.arch) {
    .aarch64, .aarch64_be, .arm, .armeb, .thumb, .thumbeb => "arm",
    else => "x86",
};
pub const bitness = if (@bitSizeOf(usize) == 64) "64" else "32";
/// The device model: empty off a phone (UA-CH 1.x's example, Chrome's on a
/// desktop).
pub const model = "";
/// The form-factors (UA-CH 3.4): Chrome's "Desktop", "Mobile" on a phone.
pub const form_factors = if (mobile) "Mobile" else "Desktop";
/// WoW64-ness: a 32-bit build on 64-bit Windows only; Crane builds none.
pub const wow64 = false;
/// The user agent's full version (getHighEntropyValues' uaFullVersion):
/// Crane's.
pub const full_version = crane_full_version;
/// UA-CH 3.10 "get the platform version": the empty string on Linux and
/// Fuchsia. TODO(platform protocol): macOS, Windows, Android and iOS need the
/// operating system's version, which no platform operation reports yet;
/// until one does, Crane states none ("").
pub const platform_version = "";

// ---- A host's user agent override of the client hints (CDP's
// userAgentMetadata; GH #501). Crane's own values above are unchanged.

/// The values UA-CH reports - navigator.userAgentData's and the Sec-CH-UA
/// headers' - as one record: Blink's blink::UserAgentMetadata
/// (third_party/blink/public/common/user_agent/user_agent_metadata.h), which
/// Chrome 157's EmulationHandler::SetUserAgentOverride fills from CDP's
/// Emulation.UserAgentMetadata
/// (content/browser/devtools/protocol/emulation_handler.cc).
pub const Metadata = struct {
    brands: []const BrandVersion = &.{},
    full_version_list: []const BrandVersion = &.{},
    full_version: []const u8 = "",
    platform: []const u8 = "",
    platform_version: []const u8 = "",
    architecture: []const u8 = "",
    model: []const u8 = "",
    mobile: bool = false,
    bitness: []const u8 = "",
    wow64: bool = false,
    form_factors: []const []const u8 = &.{},

    /// A copy of `self` whose every string and list `allocator` owns
    /// (`destroy`).
    pub fn clone(self: *const Metadata, allocator: std.mem.Allocator) std.mem.Allocator.Error!*Metadata {
        const copy = try allocator.create(Metadata);
        copy.* = .{ .mobile = self.mobile, .wow64 = self.wow64 };
        errdefer copy.destroy(allocator);
        copy.brands = try cloneBrands(allocator, self.brands);
        copy.full_version_list = try cloneBrands(allocator, self.full_version_list);
        copy.full_version = try allocator.dupe(u8, self.full_version);
        copy.platform = try allocator.dupe(u8, self.platform);
        copy.platform_version = try allocator.dupe(u8, self.platform_version);
        copy.architecture = try allocator.dupe(u8, self.architecture);
        copy.model = try allocator.dupe(u8, self.model);
        copy.bitness = try allocator.dupe(u8, self.bitness);
        const forms = try allocator.alloc([]const u8, self.form_factors.len);
        @memset(forms, "");
        copy.form_factors = forms;
        for (self.form_factors, forms) |from, *to| to.* = try allocator.dupe(u8, from);
        return copy;
    }

    /// Free a copy `clone` made.
    pub fn destroy(self: *Metadata, allocator: std.mem.Allocator) void {
        freeBrands(allocator, self.brands);
        freeBrands(allocator, self.full_version_list);
        for ([_][]const u8{ self.full_version, self.platform, self.platform_version, self.architecture, self.model, self.bitness }) |text| allocator.free(text);
        for (self.form_factors) |form| allocator.free(form);
        allocator.free(self.form_factors);
        allocator.destroy(self);
    }

    fn cloneBrands(allocator: std.mem.Allocator, list: []const BrandVersion) std.mem.Allocator.Error![]const BrandVersion {
        const out = try allocator.alloc(BrandVersion, list.len);
        @memset(out, .{ .brand = "", .version = "" });
        errdefer freeBrands(allocator, out);
        for (list, out) |from, *to| {
            to.brand = try allocator.dupe(u8, from.brand);
            to.version = try allocator.dupe(u8, from.version);
        }
        return out;
    }

    fn freeBrands(allocator: std.mem.Allocator, list: []const BrandVersion) void {
        for (list) |entry| {
            allocator.free(entry.brand);
            allocator.free(entry.version);
        }
        allocator.free(list);
    }
};

const own_form_factors = [_][]const u8{form_factors};

/// Crane's own metadata: the values above, as one record.
pub const own_metadata: Metadata = .{
    .brands = brands,
    .full_version_list = full_version_list,
    .full_version = full_version,
    .platform = platform_name,
    .platform_version = platform_version,
    .architecture = architecture,
    .model = model,
    .mobile = mobile,
    .bitness = bitness,
    .wow64 = wow64,
    .form_factors = &own_form_factors,
};

/// What a context whose user agent is overridden WITHOUT metadata reports:
/// Blink's empty UserAgentMetadata - LocalDOMWindow::GetUserAgentMetadata
/// takes `value_or(blink::UserAgentMetadata())` of the frame's, which
/// InspectorEmulationAgent::ApplyUserAgentMetadataOverride sets to the
/// override's metadata (none) whenever a user agent override is set. No
/// brands, not mobile, every string empty.
pub const empty_metadata: Metadata = .{};

/// The metadata a context reports: Crane's own while its user agent is not
/// overridden (`overridden` false), else the override's - or the empty
/// metadata when the override carries none.
pub fn reported(overridden: bool, override_metadata: ?*const Metadata) *const Metadata {
    if (!overridden) return &own_metadata;
    return override_metadata orelse &empty_metadata;
}

/// UA-CH 3.1's Sec-CH-UA (and Sec-CH-UA-Full-Version-List) value for
/// `list`: a structured-field list of strings, each with its `v` parameter
/// - none for an empty version, as Blink's SerializeBrandVersionList
/// (user_agent_metadata.cc) leaves it out. OWNED.
pub fn serializeBrandList(allocator: std.mem.Allocator, list: []const BrandVersion) std.mem.Allocator.Error![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    for (list, 0..) |entry, i| {
        if (i > 0) try out.appendSlice(allocator, ", ");
        try appendStructuredString(allocator, &out, entry.brand);
        if (entry.version.len == 0) continue;
        try out.appendSlice(allocator, ";v=");
        try appendStructuredString(allocator, &out, entry.version);
    }
    return out.toOwnedSlice(allocator);
}

/// A structured-field string (RFC 8941 4.1.6): quoted, `"` and `\`
/// escaped. Its characters are printable ASCII - CDP refuses any other
/// (emulation_handler.cc ValidateClientHintString). OWNED.
pub fn serializeString(allocator: std.mem.Allocator, text: []const u8) std.mem.Allocator.Error![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    try appendStructuredString(allocator, &out, text);
    return out.toOwnedSlice(allocator);
}

fn appendStructuredString(allocator: std.mem.Allocator, out: *std.ArrayList(u8), text: []const u8) std.mem.Allocator.Error!void {
    try out.append(allocator, '"');
    for (text) |c| {
        if (c == '"' or c == '\\') try out.append(allocator, '\\');
        try out.append(allocator, c);
    }
    try out.append(allocator, '"');
}

/// What the tests expect of build.zig.zon's version, worked out here and not
/// from the constants above: the token's major.minor, the brand's major and
/// the full version's major.minor.patch.
const expected_version = std.SemanticVersion.parse(build_options.crane_version) catch unreachable;
const expected_token = std.fmt.comptimePrint("Crane/{d}.{d}", .{ expected_version.major, expected_version.minor });
const expected_major = std.fmt.comptimePrint("{d}", .{expected_version.major});
const expected_full = std.fmt.comptimePrint("{d}.{d}.{d}", .{ expected_version.major, expected_version.minor, expected_version.patch });

test "Crane's product token and client-hint versions are build.zig.zon's version, computed, never written" {
    try std.testing.expectEqualStrings(expected_token, product_token);
    try std.testing.expectEqualStrings(expected_major, crane_significant_version);
    try std.testing.expectEqualStrings(expected_full, crane_full_version);
    try std.testing.expectEqualStrings(expected_full, full_version);
}

test "the default User-Agent: Chrome 157's reduced user agent with Crane's product token appended" {
    const expected = switch (builtin.os.tag) {
        .macos => "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/157.0.0.0 Safari/537.36 " ++ expected_token,
        .linux => if (builtin.abi.isAndroid())
            "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/157.0.0.0 Mobile Safari/537.36 " ++ expected_token
        else
            "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/157.0.0.0 Safari/537.36 " ++ expected_token,
        .windows => "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/157.0.0.0 Safari/537.36 " ++ expected_token,
        else => return error.SkipZigTest,
    };
    try std.testing.expectEqualStrings(expected, default_user_agent);
    try std.testing.expectEqualStrings(expected["Mozilla/".len..], app_version);
}

test "Sec-CH-UA: Chromium's GREASE brand list for major 157, with Crane in Google Chrome's place" {
    try std.testing.expectEqual(@as(usize, 3), brands.len);
    try std.testing.expectEqualStrings("Not-A.Brand", brands[0].brand);
    try std.testing.expectEqualStrings("99", brands[0].version);
    try std.testing.expectEqualStrings("Crane", brands[1].brand);
    try std.testing.expectEqualStrings(expected_major, brands[1].version);
    try std.testing.expectEqualStrings("Chromium", brands[2].brand);
    try std.testing.expectEqualStrings("157", brands[2].version);
    try std.testing.expectEqualStrings("\"Not-A.Brand\";v=\"99\", \"Crane\";v=\"" ++ expected_major ++ "\", \"Chromium\";v=\"157\"", sec_ch_ua);
    try std.testing.expectEqualStrings("99.0.0.0", full_version_list[0].version);
    try std.testing.expectEqualStrings(expected_full, full_version_list[1].version);
    try std.testing.expectEqualStrings("157.0.0.0", full_version_list[2].version);
}

test "Sec-CH-UA-Platform and Sec-CH-UA-Mobile" {
    const name = switch (builtin.os.tag) {
        .macos => "macOS",
        .linux => if (builtin.abi.isAndroid()) "Android" else "Linux",
        .windows => "Windows",
        else => return error.SkipZigTest,
    };
    try std.testing.expectEqualStrings(name, platform_name);
    var quoted: [32]u8 = undefined;
    try std.testing.expectEqualStrings(try std.fmt.bufPrint(&quoted, "\"{s}\"", .{name}), sec_ch_ua_platform);
    try std.testing.expectEqualStrings(if (builtin.abi.isAndroid()) "?1" else "?0", sec_ch_ua_mobile);
}

test "appVersion of a user agent string: the trail after Mozilla/, or empty" {
    try std.testing.expectEqualStrings(app_version, appVersionOf(default_user_agent));
    try std.testing.expectEqualStrings("5.0 (X; Y) Z/1", appVersionOf("Mozilla/5.0 (X; Y) Z/1"));
    try std.testing.expectEqualStrings("", appVersionOf("CraneBot/1.0"));
    try std.testing.expectEqualStrings("", appVersionOf("Mozilla/4.0 (X)"));
}

test "appVersion is the user agent after Mozilla/" {
    try std.testing.expect(std.mem.startsWith(u8, default_user_agent, "Mozilla/"));
    try std.testing.expect(std.mem.endsWith(u8, default_user_agent, app_version));
    try std.testing.expect(std.mem.startsWith(u8, app_version, "5.0 "));
}

test "Crane's own metadata is the values Sec-CH-UA and navigator.userAgentData report" {
    try std.testing.expectEqual(brands.ptr, own_metadata.brands.ptr);
    try std.testing.expectEqualStrings(platform_name, own_metadata.platform);
    try std.testing.expectEqualStrings(form_factors, own_metadata.form_factors[0]);
    const header = try serializeBrandList(std.testing.allocator, own_metadata.brands);
    defer std.testing.allocator.free(header);
    try std.testing.expectEqualStrings(sec_ch_ua, header);
    try std.testing.expectEqual(&own_metadata, reported(false, &empty_metadata));
    try std.testing.expectEqual(&empty_metadata, reported(true, null));
}

test "an override's metadata: owned copies, and its brand list and strings serialized as structured fields" {
    const allocator = std.testing.allocator;
    const given: Metadata = .{
        .brands = &.{ .{ .brand = "Not\\A\"Brand", .version = "8" }, .{ .brand = "Emu", .version = "" } },
        .platform = "Android",
        .mobile = true,
        .form_factors = &.{ "Mobile", "Tablet" },
    };
    const copy = try given.clone(allocator);
    defer copy.destroy(allocator);
    try std.testing.expect(copy.brands.ptr != given.brands.ptr);
    try std.testing.expectEqualStrings("Tablet", copy.form_factors[1]);
    const header = try serializeBrandList(allocator, copy.brands);
    defer allocator.free(header);
    try std.testing.expectEqualStrings("\"Not\\\\A\\\"Brand\";v=\"8\", \"Emu\"", header);
    const platform = try serializeString(allocator, copy.platform);
    defer allocator.free(platform);
    try std.testing.expectEqualStrings("\"Android\"", platform);
    try std.testing.expect(reported(true, copy).mobile);
}

test "Metadata.clone frees what it copied when an allocation fails" {
    const given: Metadata = .{ .brands = &.{.{ .brand = "B", .version = "1" }}, .full_version_list = &.{.{ .brand = "B", .version = "1.2.3.4" }}, .platform = "P", .form_factors = &.{"Desktop"} };
    try std.testing.checkAllAllocationFailures(std.testing.allocator, struct {
        fn run(allocator: std.mem.Allocator, metadata: *const Metadata) !void {
            const copy = try metadata.clone(allocator);
            copy.destroy(allocator);
        }
    }.run, .{&given});
}
