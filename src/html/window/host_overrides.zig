//! A host's overrides of what the platform answers for one top-level
//! traversable - its tab: the media its documents' media queries see, the
//! touch points and the user agent its navigator reports. What an automation
//! client emulates: CDP's Emulation domain (Chrome's EmulationHandler and
//! Blink's InspectorEmulationAgent keep them per page,
//! content/browser/devtools/protocol/emulation_handler.cc,
//! third_party/blink/renderer/core/inspector/inspector_emulation_agent.cc),
//! and WebDriver BiDi's emulation module the same way. Generic: compiled in
//! with or without CDP (lane cdph, P4; the integrator's ruling 7:27 PM ET
//! 2026-11-21).
//!
//! Each group records which setter set it (an opaque token: a CDP session),
//! so a setter that goes clears only what it set - Chrome clears a detaching
//! session's own overrides and leaves another session's. The last setter of
//! a group wins. Strings are copied and owned here: freed when replaced,
//! cleared, or when the browsing context ends. On the Browser's window
//! thread.

const std = @import("std");
const Allocator = std.mem.Allocator;
const platform_mod = @import("platform");
const user_agent_mod = @import("fetch").internal.user_agent;

/// The client hints a user agent override reports (fetch.internal.user_agent).
pub const UserAgentMetadata = user_agent_mod.Metadata;

pub const MediaType = enum { screen, print };
pub const ColorScheme = enum { light, dark };
pub const ReducedMotion = enum { no_preference, reduce };
pub const Contrast = enum { no_preference, more, less, custom };
pub const ReducedTransparency = enum { no_preference, reduce };
pub const InvertedColors = enum { none, inverted };
pub const ColorGamut = enum { srgb, p3, rec2020 };
pub const DynamicRange = enum { standard, high };
pub const ReducedData = enum { no_preference, reduce };

/// CSS Color Adjustment 1 section 5.1's ForcedColorsModeAutomationTheme.
pub const ForcedColorsModeAutomationTheme = enum { none, light, dark };

/// The media a document's media queries are evaluated against (Media
/// Queries 5): each null field answers as the platform does.
pub const Media = struct {
    media_type: ?MediaType = null,
    color_scheme: ?ColorScheme = null,
    reduced_motion: ?ReducedMotion = null,
    contrast: ?Contrast = null,
    forced_colors: ?bool = null,
    reduced_transparency: ?ReducedTransparency = null,
    inverted_colors: ?InvertedColors = null,
    color_gamut: ?ColorGamut = null,
    dynamic_range: ?DynamicRange = null,
    reduced_data: ?ReducedData = null,
};

/// The screen an emulated device reports (CDP's
/// Emulation.setDeviceMetricsOverride; Blink's ScreenMetricsEmulator):
/// screen.width/height - availWidth/availHeight with them, as the emulator
/// sets the available rect to the screen rect - devicePixelRatio and the
/// current orientation type and angle. Null fields answer as the platform
/// does.
pub const Screen = struct {
    width: ?i32 = null,
    height: ?i32 = null,
    device_pixel_ratio: ?f64 = null,
    orientation: ?Orientation = null,

    pub const Orientation = struct {
        type: platform_mod.OrientationType,
        angle: u16,
    };
};

/// An opaque token naming who set an override; 0 is nobody.
pub const Owner = usize;

/// WGS84 geographic coordinates for W3C Geolocation §9 / §12 (and CDP
/// Emulation.setGeolocationOverride / WebDriver BiDi emulation.setGeolocationOverride).
pub const GeolocationCoordinates = struct {
    latitude: f64,
    longitude: f64,
    accuracy: f64,
    altitude: ?f64 = null,
    altitude_accuracy: ?f64 = null,
    heading: ?f64 = null,
    speed: ?f64 = null,
};

/// W3C Geolocation §12 "emulated position data" associated with a top-level
/// traversable: either coordinates or a position-unavailable error (CDP
/// Emulation.setGeolocationOverride with omitted latitude/longitude/accuracy,
/// or BiDi `{ error: { type: "positionUnavailable" } }`).
pub const GeolocationOverride = union(enum) {
    coordinates: GeolocationCoordinates,
    position_unavailable,
};

/// One extra header: fetch's (http_fetch.ExtraHeader), which the request
/// reader hands on as it is.
pub const ExtraHeader = @import("fetch").algorithms.http_fetch.ExtraHeader;
pub const NetworkConditions = @import("fetch").algorithms.http_fetch.NetworkConditions;
pub const NetworkRule = @import("fetch").algorithms.http_fetch.NetworkRule;

pub const HostOverrides = struct {
    media: ?Media = null,
    media_owner: Owner = 0,
    /// navigator.maxTouchPoints (Pointer Events 3).
    max_touch_points: ?i32 = null,
    touch_owner: Owner = 0,
    /// The emulated device's screen (html.screen_info reads it).
    screen: ?Screen = null,
    screen_owner: Owner = 0,
    /// navigator.userAgent, navigator.platform and the navigator's languages
    /// (from an Accept-Language list). OWNED.
    user_agent: ?[]u8 = null,
    platform: ?[]u8 = null,
    accept_language: ?[]u8 = null,
    /// The user agent override's client hints (CDP's userAgentMetadata):
    /// what navigator.userAgentData and the Sec-CH-UA headers report while
    /// `user_agent` is set. None with a user agent override: the tab reports
    /// empty values and sends no UA client hint, as Chrome does
    /// (EmulationHandler::ApplyUserAgentMetadataOverrides and
    /// InspectorEmulationAgent::ApplyUserAgentMetadataOverride apply the
    /// override's metadata, none included, whenever the user agent is
    /// overridden). OWNED; part of the user agent group.
    user_agent_metadata: ?*UserAgentMetadata = null,
    user_agent_owner: Owner = 0,
    /// CDP Network.setExtraHTTPHeaders: headers every request of the tab's
    /// documents carries (Chrome's NetworkHandler and Blink's
    /// InspectorNetworkAgent keep them per session; the last setter wins
    /// here). OWNED, names and values.
    extra_headers: []ExtraHeader = &.{},
    extra_headers_owner: Owner = 0,
    /// CDP Network.overrideNetworkState (and legacy emulateNetworkConditions):
    /// whether navigator.onLine reports false for this tab's windows.
    network_state_offline: bool = false,
    network_state_owner: Owner = 0,
    /// CDP Network.emulateNetworkConditionsByRule (and legacy
    /// emulateNetworkConditions): URL-matched request rules, the first
    /// match winning. OWNED (`url_pattern` strings when non-empty, each
    /// rule's matcher, and the slice).
    network_rules: []NetworkRule = &.{},
    network_conditions_owner: Owner = 0,
    /// W3C Geolocation §12 emulated position data (CDP
    /// Emulation.setGeolocationOverride, WebDriver BiDi
    /// emulation.setGeolocationOverride). Null: no override (use platform).
    geolocation: ?GeolocationOverride = null,
    geolocation_owner: Owner = 0,
    /// CSS Color Adjustment 1 section 5.1: "Each top-level traversable has
    /// an associated emulated forced colors theme data ... initially none".
    /// Set by CDP Emulation.setEmulatedMedia's forced-colors feature, as
    /// Blink's InspectorEmulationAgent::setEmulatedMedia emulates forced
    /// colors (Page::EmulateForcedColors); chromium-bidi's
    /// emulation.setForcedColorsModeThemeOverride sends that call.
    emulated_forced_colors_theme: ForcedColorsModeAutomationTheme = .none,
    emulated_forced_colors_theme_owner: Owner = 0,

    /// Free what is owned (the browsing context's end).
    pub fn deinit(self: *HostOverrides, allocator: Allocator) void {
        self.freeUserAgent(allocator);
        self.freeExtraHeaders(allocator);
        self.freeNetworkConditions(allocator);
        self.* = .{};
    }

    /// Replace the extra headers with copies of `headers` (none: cleared).
    pub fn setExtraHeaders(self: *HostOverrides, allocator: Allocator, owner: Owner, headers: []const ExtraHeader) Allocator.Error!void {
        const copy = try allocator.alloc(ExtraHeader, headers.len);
        var made: usize = 0;
        errdefer {
            for (copy[0..made]) |h| {
                allocator.free(h.name);
                allocator.free(h.value);
            }
            allocator.free(copy);
        }
        for (headers, 0..) |h, i| {
            const name = try allocator.dupe(u8, h.name);
            errdefer allocator.free(name);
            copy[i] = .{ .name = name, .value = try allocator.dupe(u8, h.value) };
            made += 1;
        }
        self.freeExtraHeaders(allocator);
        if (copy.len == 0) {
            allocator.free(copy);
            return;
        }
        self.extra_headers = copy;
        self.extra_headers_owner = owner;
    }

    fn freeExtraHeaders(self: *HostOverrides, allocator: Allocator) void {
        for (self.extra_headers) |h| {
            allocator.free(h.name);
            allocator.free(h.value);
        }
        if (self.extra_headers.len > 0) allocator.free(self.extra_headers);
        self.extra_headers = &.{};
        self.extra_headers_owner = 0;
    }

    pub fn setMedia(self: *HostOverrides, owner: Owner, media: ?Media) void {
        self.media = media;
        self.media_owner = if (media != null) owner else 0;
    }

    pub fn setMaxTouchPoints(self: *HostOverrides, owner: Owner, points: ?i32) void {
        self.max_touch_points = points;
        self.touch_owner = if (points != null) owner else 0;
    }

    pub fn setScreen(self: *HostOverrides, owner: Owner, screen: ?Screen) void {
        self.screen = screen;
        self.screen_owner = if (screen != null) owner else 0;
    }

    pub fn setGeolocation(self: *HostOverrides, owner: Owner, override: ?GeolocationOverride) void {
        self.geolocation = override;
        self.geolocation_owner = if (override != null) owner else 0;
    }

    /// Replace the user agent override with copies of `user_agent`,
    /// `platform` and `accept_language`. Each null or empty one is not
    /// overridden - an empty user agent with an Accept-Language overrides
    /// the languages alone (Chrome's EmulationHandler::ApplyOverrides and
    /// Blink's InspectorEmulationAgent apply each field only when it is
    /// non-empty; Playwright sends `userAgent: ""` with every locale). All
    /// three empty clears it.
    pub fn setUserAgent(self: *HostOverrides, allocator: Allocator, owner: Owner, user_agent: ?[]const u8, platform: ?[]const u8, accept_language: ?[]const u8) Allocator.Error!void {
        const ua_copy: ?[]u8 = if (user_agent) |u| (if (u.len > 0) try allocator.dupe(u8, u) else null) else null;
        errdefer if (ua_copy) |u| allocator.free(u);
        const platform_copy: ?[]u8 = if (platform) |p| (if (p.len > 0) try allocator.dupe(u8, p) else null) else null;
        errdefer if (platform_copy) |p| allocator.free(p);
        const language_copy: ?[]u8 = if (accept_language) |l| (if (l.len > 0) try allocator.dupe(u8, l) else null) else null;
        self.freeUserAgent(allocator);
        if (ua_copy == null and platform_copy == null and language_copy == null) return;
        self.user_agent = ua_copy;
        self.platform = platform_copy;
        self.accept_language = language_copy;
        self.user_agent_owner = owner;
    }

    /// Give the user agent override `metadata` (OWNED by `allocator`, taken
    /// here; null: none). Chrome's EmulationHandler::SetUserAgentOverride
    /// clears it on every call and sets it only with a user agent, so it is
    /// set after `setUserAgent`, and freed when there is no user agent
    /// override to carry it.
    pub fn adoptUserAgentMetadata(self: *HostOverrides, allocator: Allocator, metadata: ?*UserAgentMetadata) void {
        if (self.user_agent_metadata) |old| old.destroy(allocator);
        self.user_agent_metadata = null;
        const given = metadata orelse return;
        if (self.user_agent == null) return given.destroy(allocator);
        self.user_agent_metadata = given;
    }

    /// The client hints this tab's documents report (navigator.userAgentData,
    /// Sec-CH-UA): Crane's own, the override's, or the empty metadata of an
    /// override that carries none. BORROWED until the override next changes.
    pub fn reportedUserAgentMetadata(self: *const HostOverrides) *const UserAgentMetadata {
        return user_agent_mod.reported(self.user_agent != null, self.user_agent_metadata);
    }

    /// Set the navigator online/offline state override. Returns whether the
    /// effective offline state changed (so the caller fires `offline`/`online`).
    pub fn setNetworkStateOffline(self: *HostOverrides, owner: Owner, offline: bool) bool {
        const changed = self.network_state_offline != offline;
        self.network_state_offline = offline;
        self.network_state_owner = if (offline) owner else 0;
        return changed;
    }

    /// Replace the emulated network conditions' URL rules with a copy of
    /// `rules` (their patterns and matchers copied; none: no emulation).
    pub fn setNetworkConditions(
        self: *HostOverrides,
        allocator: Allocator,
        owner: Owner,
        rules: []const NetworkRule,
    ) Allocator.Error!void {
        if (rules.len == 0) {
            self.freeNetworkConditions(allocator);
            return;
        }
        const copy = try allocator.alloc(NetworkRule, rules.len);
        var made: usize = 0;
        errdefer {
            freeRules(allocator, copy[0..made]);
            allocator.free(copy);
        }
        for (rules, 0..) |r, i| {
            const pattern = if (r.url_pattern.len > 0) try allocator.dupe(u8, r.url_pattern) else "";
            errdefer if (pattern.len > 0) allocator.free(pattern);
            copy[i] = .{
                .url_pattern = pattern,
                .matcher = if (r.matcher) |m| try m.clone(allocator) else null,
                .conditions = r.conditions,
            };
            made += 1;
        }
        self.freeNetworkConditions(allocator);
        self.network_rules = copy;
        self.network_conditions_owner = owner;
    }

    fn freeRules(allocator: Allocator, rules: []const NetworkRule) void {
        for (rules) |r| {
            if (r.url_pattern.len > 0) allocator.free(r.url_pattern);
            if (r.matcher) |m| m.destroy(allocator);
        }
    }

    pub fn freeNetworkConditions(self: *HostOverrides, allocator: Allocator) void {
        freeRules(allocator, self.network_rules);
        if (self.network_rules.len > 0) allocator.free(self.network_rules);
        self.network_rules = &.{};
        self.network_conditions_owner = 0;
    }

    /// Clear every override `owner` set (a setter that goes: Chrome's
    /// detaching session); another setter's stay.
    pub fn clearOwnedBy(self: *HostOverrides, allocator: Allocator, owner: Owner) void {
        if (owner == 0) return;
        if (self.media_owner == owner) self.setMedia(0, null);
        if (self.touch_owner == owner) self.setMaxTouchPoints(0, null);
        if (self.screen_owner == owner) self.setScreen(0, null);
        if (self.user_agent_owner == owner) self.freeUserAgent(allocator);
        if (self.extra_headers_owner == owner) self.freeExtraHeaders(allocator);
        if (self.network_state_owner == owner) _ = self.setNetworkStateOffline(0, false);
        if (self.network_conditions_owner == owner) self.freeNetworkConditions(allocator);
        if (self.geolocation_owner == owner) self.setGeolocation(0, null);
        if (self.emulated_forced_colors_theme_owner == owner) self.setEmulatedForcedColorsTheme(0, .none);
    }

    /// CSS Color Adjustment 1 section 5.1 "set emulated forced colors theme
    /// data", given this top-level traversable (steps 2-3: the caller found
    /// it, the browsing context's top) and `theme` (step 1: the type is the
    /// assertion). Step 3.2, "UAs must consider this a change that requires
    /// style recalculation", is the caller's: it asks the tab's document for
    /// a rendering opportunity, whose media queries step re-evaluates.
    pub fn setEmulatedForcedColorsTheme(self: *HostOverrides, owner: Owner, theme: ForcedColorsModeAutomationTheme) void {
        // Step 3.1.
        self.emulated_forced_colors_theme = theme;
        self.emulated_forced_colors_theme_owner = if (theme != .none) owner else 0;
    }

    /// CSS Color Adjustment 1 section 5.1 "get emulated forced colors theme
    /// data", step 5: this top-level traversable's (steps 1-4, the document's
    /// node navigable and its top-level traversable, are the caller's).
    pub fn emulatedForcedColorsTheme(self: *const HostOverrides) ForcedColorsModeAutomationTheme {
        return self.emulated_forced_colors_theme;
    }

    fn freeUserAgent(self: *HostOverrides, allocator: Allocator) void {
        if (self.user_agent_metadata) |m| m.destroy(allocator);
        self.user_agent_metadata = null;
        if (self.user_agent) |s| allocator.free(s);
        if (self.platform) |s| allocator.free(s);
        if (self.accept_language) |s| allocator.free(s);
        self.user_agent = null;
        self.platform = null;
        self.accept_language = null;
        self.user_agent_owner = 0;
    }

    /// The navigator's languages from the Accept-Language override
    /// (`parseLanguages`), or null when there is none. OWNED.
    pub fn languages(self: *const HostOverrides, allocator: Allocator) Allocator.Error!?Languages {
        const list = self.accept_language orelse return null;
        return try parseLanguages(allocator, list);
    }
};

/// The languages a navigator reports, most preferred first:
/// navigator.languages, whose first is navigator.language. Never empty.
/// OWNED (`deinit`).
pub const Languages = struct {
    tags: [][]u8,

    pub fn first(self: *const Languages) []const u8 {
        return self.tags[0];
    }

    pub fn deinit(self: *Languages, allocator: Allocator) void {
        for (self.tags) |tag| allocator.free(tag);
        allocator.free(self.tags);
        self.* = undefined;
    }
};

/// Blink's ParseAndSanitize (third_party/blink/renderer/core/frame/
/// navigator_language.cc, BSD; reproduced, not copied), which
/// NavigatorLanguage::EnsureUpdatedLanguage runs on the Accept-Language
/// override (InspectorEmulationAgent::ApplyAcceptLanguageOverride hands it
/// over as given) and on the browser's own list: `list` split at ',',
/// empty items skipped; each item stripped of white space and, when its
/// third character is '_', that made '-' ("en_US" -> "en-US"); nothing
/// left, the default language. No q-value is removed and nothing is
/// deduplicated - Chrome's navigator.languages under the override
/// "de-DE,de;q=0.9" is ["de-DE", "de;q=0.9"]: only Chrome ships the CDP
/// override, so its behaviour decides (golden rule 2). Only the
/// Accept-Language header gets q-values (Fetch's step 14, fetch_job.zig).
pub fn parseLanguages(allocator: Allocator, list: []const u8) Allocator.Error!Languages {
    var tags: std.ArrayList([]u8) = .empty;
    errdefer {
        for (tags.items) |tag| allocator.free(tag);
        tags.deinit(allocator);
    }
    var items = std.mem.tokenizeScalar(u8, list, ',');
    while (items.next()) |item| {
        const tag = try sanitizedCopy(allocator, item);
        errdefer allocator.free(tag);
        try tags.append(allocator, tag);
    }
    if (tags.items.len == 0) {
        // DefaultLanguage(): the platform's.
        var default = try platformLanguages(allocator);
        defer default.deinit(allocator);
        const tag = try allocator.dupe(u8, default.first());
        errdefer allocator.free(tag);
        try tags.append(allocator, tag);
    }
    return .{ .tags = try tags.toOwnedSlice(allocator) };
}

/// One ParseAndSanitize token: stripped of white space, a third character
/// '_' made '-'.
fn sanitizedCopy(allocator: Allocator, item: []const u8) Allocator.Error![]u8 {
    const tag = try allocator.dupe(u8, std.mem.trim(u8, item, " \t\n\r\x0b\x0c"));
    if (tag.len >= 3 and tag[2] == '_') tag[2] = '-';
    return tag;
}

/// The languages with no override: the platform's preferred languages,
/// sanitized as ParseAndSanitize does Chrome's accept-languages preference
/// (Blink: ParseAndSanitize(GetAcceptLanguages())). For an en-US user that
/// list is "en-US,en" in Chrome (its accept-languages default) and in
/// Firefox (intl.accept_languages "en-US, en"); Safari reports "en-US"
/// alone - the majority is the platform's default list
/// (platform/kit/posix preferredLanguages). A platform that has no list
/// answers "en-US", Crane's language before the platform had one.
pub fn platformLanguages(allocator: Allocator) Allocator.Error!Languages {
    var tags: std.ArrayList([]u8) = .empty;
    errdefer {
        for (tags.items) |tag| allocator.free(tag);
        tags.deinit(allocator);
    }
    const preferred: ?[]platform_mod.Str = platform_mod.preferredLanguages(allocator) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => null,
    };
    if (preferred) |list| {
        defer allocator.free(list);
        defer for (list) |language| allocator.free(language.slice());
        for (list) |language| {
            const tag = try sanitizedCopy(allocator, language.slice());
            errdefer allocator.free(tag);
            try tags.append(allocator, tag);
        }
    }
    if (tags.items.len == 0) {
        const tag = try allocator.dupe(u8, "en-US");
        errdefer allocator.free(tag);
        try tags.append(allocator, tag);
    }
    return .{ .tags = try tags.toOwnedSlice(allocator) };
}

/// A copy of a tab's user agent override, taken when a dedicated worker is
/// made, which the worker's navigator and requests use for its life: Chrome
/// copies its owner's user agent - the override applied
/// (FrameLoader::UserAgent through probe::ApplyUserAgentOverride) - into the
/// worker's creation params (DedicatedWorker::CreateGlobalScopeCreationParams
/// `user_agent`, third_party/blink/renderer/core/workers/
/// dedicated_worker.cc), and WorkerFetchContext::PrepareRequest sends that
/// copy. An override set later reaches only workers made later. Thread-safe
/// by construction: copied on the owner's thread before the worker's thread
/// starts, read only on the worker's. OWNED; null fields: none.
///
/// No Accept-Language: the worker's requests send the default
/// (user_agent_override.read) and its navigator.languages is the platform's
/// list (impls/NavigatorLanguage.zig, ruling smalls5-1), as Chrome's are
/// under the page session's override.
pub const UserAgentSnapshot = struct {
    user_agent: ?[]u8 = null,
    platform: ?[]u8 = null,
    /// The override's client hints: Blink copies the owner's
    /// GetUserAgentMetadata() into the worker's creation params too
    /// (DedicatedWorker::CreateGlobalScopeCreationParams), which its
    /// navigator.userAgentData reports.
    user_agent_metadata: ?*UserAgentMetadata = null,

    /// The override as `overrides` holds it now.
    pub fn of(allocator: Allocator, overrides: *const HostOverrides) Allocator.Error!UserAgentSnapshot {
        return copyOf(allocator, overrides.user_agent, overrides.platform, overrides.user_agent_metadata);
    }

    /// Another snapshot's copy (a nested dedicated worker takes its owner
    /// worker's).
    pub fn clone(self: *const UserAgentSnapshot, allocator: Allocator) Allocator.Error!UserAgentSnapshot {
        return copyOf(allocator, self.user_agent, self.platform, self.user_agent_metadata);
    }

    fn copyOf(allocator: Allocator, user_agent: ?[]const u8, platform: ?[]const u8, metadata: ?*const UserAgentMetadata) Allocator.Error!UserAgentSnapshot {
        var copy: UserAgentSnapshot = .{};
        errdefer copy.deinit(allocator);
        if (user_agent) |text| copy.user_agent = try allocator.dupe(u8, text);
        if (platform) |text| copy.platform = try allocator.dupe(u8, text);
        if (metadata) |given| copy.user_agent_metadata = try given.clone(allocator);
        return copy;
    }

    /// The client hints the worker reports (`HostOverrides.reportedUserAgentMetadata`).
    pub fn reportedUserAgentMetadata(self: *const UserAgentSnapshot) *const UserAgentMetadata {
        return user_agent_mod.reported(self.user_agent != null, self.user_agent_metadata);
    }

    pub fn deinit(self: *UserAgentSnapshot, allocator: Allocator) void {
        if (self.user_agent) |text| allocator.free(text);
        if (self.platform) |text| allocator.free(text);
        if (self.user_agent_metadata) |given| given.destroy(allocator);
        self.* = .{};
    }
};

test "a setter that goes clears only what it set; strings are owned" {
    const allocator = std.testing.allocator;
    var overrides: HostOverrides = .{};
    defer overrides.deinit(allocator);
    try overrides.setUserAgent(allocator, 1, "UA-one", "Plat", "de-DE,de;q=0.9");
    overrides.setMedia(2, .{ .color_scheme = .dark });
    overrides.setMaxTouchPoints(1, 5);
    overrides.setScreen(1, .{ .width = 390, .height = 844, .device_pixel_ratio = 3 });
    try std.testing.expectEqualStrings("de-DE,de;q=0.9", overrides.accept_language.?);
    overrides.clearOwnedBy(allocator, 1);
    try std.testing.expect(overrides.user_agent == null);
    try std.testing.expect(overrides.max_touch_points == null);
    try std.testing.expect(overrides.screen == null);
    try std.testing.expectEqual(ColorScheme.dark, overrides.media.?.color_scheme.?);
    // The last setter wins: setter 3 replaces 2's media; 2 going leaves 3's.
    overrides.setMedia(3, .{ .media_type = .print });
    overrides.clearOwnedBy(allocator, 2);
    try std.testing.expectEqual(MediaType.print, overrides.media.?.media_type.?);
}

test "network state and network conditions overrides respect ownership and clear cleanly" {
    const allocator = std.testing.allocator;
    var overrides: HostOverrides = .{};
    defer overrides.deinit(allocator);

    try std.testing.expect(overrides.setNetworkStateOffline(1, true));
    try std.testing.expect(!overrides.setNetworkStateOffline(1, true));
    try std.testing.expect(overrides.network_state_offline);

    const rules = [_]NetworkRule{
        .{ .url_pattern = "", .conditions = .{ .offline = true } },
        .{ .url_pattern = "", .conditions = .{ .latency_ms = 150, .download_bps = 50000 } },
    };
    try overrides.setNetworkConditions(allocator, 2, &rules);
    try std.testing.expectEqual(@as(usize, 2), overrides.network_rules.len);

    // Owner 1 going clears navigator offline but leaves owner 2's rules.
    overrides.clearOwnedBy(allocator, 1);
    try std.testing.expect(!overrides.network_state_offline);
    try std.testing.expectEqual(@as(usize, 2), overrides.network_rules.len);

    // Owner 2 going clears its rules cleanly.
    overrides.clearOwnedBy(allocator, 2);
    try std.testing.expectEqual(@as(usize, 0), overrides.network_rules.len);
}

test "geolocation override respects ownership and clears cleanly" {
    const allocator = std.testing.allocator;
    var overrides: HostOverrides = .{};
    defer overrides.deinit(allocator);

    overrides.setGeolocation(1, .{ .coordinates = .{ .latitude = 52.5, .longitude = 13.4, .accuracy = 10 } });
    try std.testing.expect(overrides.geolocation != null);
    try std.testing.expectEqual(@as(Owner, 1), overrides.geolocation_owner);

    // Owner 2 clearing leaves owner 1's geolocation override.
    overrides.clearOwnedBy(allocator, 2);
    try std.testing.expect(overrides.geolocation != null);

    // Owner 2 replacing takes ownership; owner 1 clearing leaves owner 2's.
    overrides.setGeolocation(2, .position_unavailable);
    overrides.clearOwnedBy(allocator, 1);
    try std.testing.expectEqual(GeolocationOverride.position_unavailable, overrides.geolocation.?);

    // Owner 2 clearing removes it.
    overrides.clearOwnedBy(allocator, 2);
    try std.testing.expect(overrides.geolocation == null);
    try std.testing.expectEqual(@as(Owner, 0), overrides.geolocation_owner);
}

test "CSS Color Adjustment 1 section 5.1: the emulated forced colors theme data starts none, is the last setter's, and goes with its setter" {
    const allocator = std.testing.allocator;
    var overrides: HostOverrides = .{};
    defer overrides.deinit(allocator);
    // "initially none".
    try std.testing.expectEqual(ForcedColorsModeAutomationTheme.none, overrides.emulatedForcedColorsTheme());
    overrides.setEmulatedForcedColorsTheme(1, .dark);
    try std.testing.expectEqual(ForcedColorsModeAutomationTheme.dark, overrides.emulatedForcedColorsTheme());
    overrides.setEmulatedForcedColorsTheme(2, .light);
    try std.testing.expectEqual(ForcedColorsModeAutomationTheme.light, overrides.emulatedForcedColorsTheme());
    // Setter 1 going leaves setter 2's; setter 2 going gives none back.
    overrides.clearOwnedBy(allocator, 1);
    try std.testing.expectEqual(ForcedColorsModeAutomationTheme.light, overrides.emulatedForcedColorsTheme());
    overrides.clearOwnedBy(allocator, 2);
    try std.testing.expectEqual(ForcedColorsModeAutomationTheme.none, overrides.emulatedForcedColorsTheme());
}

test "a user agent override's metadata goes with the override, is reported only while it is set, and is copied into a worker's snapshot" {
    const allocator = std.testing.allocator;
    var overrides: HostOverrides = .{};
    defer overrides.deinit(allocator);
    const given: UserAgentMetadata = .{ .brands = &.{.{ .brand = "Emu", .version = "1" }}, .platform = "EmuOS", .mobile = true };
    // No user agent override: Crane's own; metadata with none is dropped.
    try std.testing.expectEqual(&user_agent_mod.own_metadata, overrides.reportedUserAgentMetadata());
    overrides.adoptUserAgentMetadata(allocator, try given.clone(allocator));
    try std.testing.expect(overrides.user_agent_metadata == null);
    // A user agent override with none: the empty metadata.
    try overrides.setUserAgent(allocator, 1, "Emu/1", null, null);
    try std.testing.expectEqual(&user_agent_mod.empty_metadata, overrides.reportedUserAgentMetadata());
    overrides.adoptUserAgentMetadata(allocator, try given.clone(allocator));
    try std.testing.expectEqualStrings("EmuOS", overrides.reportedUserAgentMetadata().platform);
    var snapshot = try UserAgentSnapshot.of(allocator, &overrides);
    defer snapshot.deinit(allocator);
    try std.testing.expect(snapshot.reportedUserAgentMetadata().mobile);
    // The override set again clears its metadata (Chrome's every call).
    try overrides.setUserAgent(allocator, 1, "Emu/2", null, null);
    try std.testing.expectEqual(&user_agent_mod.empty_metadata, overrides.reportedUserAgentMetadata());
    overrides.adoptUserAgentMetadata(allocator, try given.clone(allocator));
    // Its setter going clears it with the user agent.
    overrides.clearOwnedBy(allocator, 1);
    try std.testing.expect(overrides.user_agent_metadata == null);
    try std.testing.expectEqual(&user_agent_mod.own_metadata, overrides.reportedUserAgentMetadata());
    // The snapshot keeps its own copy.
    try std.testing.expectEqualStrings("Emu", snapshot.reportedUserAgentMetadata().brands[0].brand);
}
