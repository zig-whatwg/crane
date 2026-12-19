//! Crane's platform protocol: module `platform`.
//!
//! Everything platform-specific - the OS services Crane needs on every target
//! and the capabilities a browser offers pages - is reached through this one
//! module, bound at build time to one platform implementation, as the
//! JavaScript engine is (docs/engine-protocol.md). The signatures and doc
//! comments here ARE the contract; docs/platform-protocol.md summarises it and
//! never overrides it. Consumers write:
//!
//!     const platform = @import("platform");
//!     const start = platform.monotonicNow();
//!
//! Dispatch is static. build.zig binds `platform_impl` to the platform
//! `-Dplatform=` (or `-Dplatform-module=`) selects, whose root declares
//! `pub const protocol`; each operation below is an inline function whose body
//! calls that namespace's function of the same name, so a call site compiles
//! to a direct call: no table, no optional unwrap, no run-time host object.
//!
//! The contract is checked at compile time whenever this module is used (the
//! `comptime` block at the end). Every public inline function here is an
//! operation, and the implementation must declare a function of the same name
//! with exactly the same parameter and return types - every operation,
//! including those gated on a capability it lacks (kit/headless answers those;
//! the gate keeps them from being called). It must also declare `name`,
//! `capabilities`, `identity`, `general_memory` and `PlatformBrowserOptions`
//! (contract 1.3). A missing or mis-typed declaration is a compile error in
//! this file that names it, whether or not anything calls it
//! (docs/lessons/architecture-a-forwarding-facade-checks-only-what-gets-called.md).
//!
//! Capabilities are tri-state and comptime-known: `.native`, `.emulated` (with
//! its deviations listed at the platform's constant) or `.unsupported` (Crane
//! takes the spec's unsupported path). `-Dplatform-without=<capability>,...`
//! forces a capability `.unsupported` whatever the platform declares. A gated
//! operation compiles only inside a check, and the `else` is the spec's
//! unsupported path:
//!
//!     if (platform.capabilities.geolocation != .unsupported) {
//!         platform.currentPosition(browser, &requester, &options, reply);
//!     } else {
//!         // Geolocation: POSITION_UNAVAILABLE to the error callback.
//!     }
//!
//! so an unsupported capability compiles out on both sides.
//!
//! `platform` is a LEAF: it imports only std, `platform_impl` and
//! `platform_options` (this graph's -Dplatform-* choices) - and, until the
//! TRANSITIONAL section near the end goes, the `clock` bridge. Its types are its
//! own; fetch, storage, webcrypto, html and the impls convert at their edge.
//! Everything that crosses is C-representable (contract 1.4): records are
//! `extern struct`s, enums have explicit integer tags, strings are `Str` and
//! byte runs `Bytes`, callbacks are `callconv(.c)` with a context pointer.
//! Error unions, optionals and slices appear only at the Zig surface.
//!
//! Status: platform protocol step 0 (docs/platform-protocol-recipes.md). Every
//! operation of the contract is declared and checked; the built-in platforms
//! implement today's behaviour or alias kit/headless. Nothing outside
//! src/platform/ calls it yet - step 1 moves the first callers.

const std = @import("std");
const impl = @import("platform_impl").protocol;
const platform_options = @import("platform_options");

/// The bound implementation itself, for surfaces only one platform has (the
/// testing platform's control surface, contract section 9). Code that uses it
/// compiles on that platform only, so only tests/ may use it; lint-platform
/// counts `platform.adapter` anywhere else.
pub const adapter = impl;

// ============================================================================
// 2. Types and ownership
// ============================================================================

/// A borrowed or owned UTF-8 string: pointer and length. BORROWED for the call
/// unless an operation says it returns one OWNED (then allocated with the
/// allocator passed in).
pub const Str = extern struct {
    ptr: [*]const u8 = "".ptr,
    len: usize = 0,

    pub const empty: Str = .{};

    pub fn from(text: []const u8) Str {
        return .{ .ptr = text.ptr, .len = text.len };
    }

    pub fn slice(self: Str) []const u8 {
        return self.ptr[0..self.len];
    }
};

/// A borrowed or owned run of bytes: pointer and length (the rules of `Str`).
pub const Bytes = extern struct {
    ptr: [*]const u8 = "".ptr,
    len: usize = 0,

    pub const empty: Bytes = .{};

    pub fn from(bytes: []const u8) Bytes {
        return .{ .ptr = bytes.ptr, .len = bytes.len };
    }

    pub fn slice(self: Bytes) []const u8 {
        return self.ptr[0..self.len];
    }
};

/// A list of strings, BORROWED like `Str`.
pub const StrList = extern struct {
    ptr: [*]const Str = &[_]Str{},
    len: usize = 0,

    pub fn from(items: []const Str) StrList {
        return .{ .ptr = items.ptr, .len = items.len };
    }

    pub fn slice(self: StrList) []const Str {
        return self.ptr[0..self.len];
    }
};

/// A time on the monotonic clock, arbitrary origin: HR-Time 2.1's monotonic
/// clock. Never decreases.
pub const Instant = extern struct {
    ns: u64,
};

/// A time on the wall clock, nanoseconds since the Unix epoch: HR-Time 2.1's
/// wall clock. It jumps.
pub const WallTime = extern struct {
    ns_since_epoch: i64,
};

/// Gregorian calendar fields in the platform's local time zone. Months and
/// days are one-based; hours use the 24-hour clock.
pub const LocalDateTime = extern struct {
    year: i32,
    month: u8,
    day: u8,
    hour: u8,
    minute: u8,
    second: u8,
};

/// What an OS operation fails with. `NotSupported` only from an operation
/// whose capability is `.unsupported`. Network failures are `HttpError`
/// (6.7), storage failures `StoreError` (6.6), crypto failures `CryptoError`
/// (6.8).
pub const Error = error{
    OutOfMemory,
    NotSupported,
    AccessDenied,
    NotFound,
    AlreadyExists,
    NoSpace,
    Io,
    Canceled,
    Busy,
};

/// A value with no content: the payload of a `Reply` that only says "done".
pub const Unit = extern struct {
    reserved: u8 = 0,
};

/// Opaque per-Browser platform state (section 3). OWNED by the Browser:
/// `createBrowserPlatform` / `destroyBrowserPlatform`. Every per-Browser
/// operation takes it first.
pub const BrowserPlatform = opaque {};

/// Names a pending request for `cancelRequest`; unique per Browser.
pub const RequestId = u64;
/// A top-level traversable (a tab) of a Browser.
pub const TabId = u64;
/// A navigable (a frame) of a Browser.
pub const FrameId = u64;

/// Who asks, BORROWED for the call: the inputs of the permission key
/// (Permissions 3.2) and the checks a capability's spec makes. No realm or
/// engine value crosses.
pub const Requester = extern struct {
    request_id: RequestId,
    tab: TabId,
    frame: FrameId,
    /// Serialized origin of the relevant settings object.
    origin: Str,
    /// Serialized origin of its top-level traversable's active document.
    top_level_origin: Str,
    secure_context: bool,
    transient_activation: bool,
};

/// One asynchronous answer (section 4). OWNED by the platform from the call
/// until it calls exactly one of `deliver` / `drop`, once, from any thread,
/// at any time after the call - before the operation returns included, and
/// after the Browser's end included. Crane never runs the request's steps
/// inside either: both post a task to the requesting agent's event loop.
/// A caller that does not wait for its Reply hands the platform a
/// src/html/platform_reply_link.zig `Link` as the context (host-allocated,
/// its Browser-side owner held weakly): never a block of the Browser's heap
/// (GH #396; src/platform/AGENTS.md).
pub fn Reply(comptime T: type) type {
    return extern struct {
        context: *anyopaque,
        /// The value is BORROWED for the call; Crane copies what it keeps.
        deliver: *const fn (context: *anyopaque, value: *const T) callconv(.c) void,
        /// No answer: canceled, or the platform cannot answer. Crane takes the
        /// spec's failure path.
        drop: *const fn (context: *anyopaque) callconv(.c) void,
    };
}

/// One event loop's OS side - its sockets, its wait, its wake (6.7). OWNED by
/// the event loop; used on its thread only, except `wakeEventLoopPort`.
pub const EventLoopPort = opaque {};
/// An HTTP transfer, OWNED by its port until its client's last callback or
/// `cancelTransfer`.
pub const Transfer = opaque {};
/// A WebSocket transport, OWNED by its caller until `releaseWebSocket`.
pub const WebSocket = opaque {};
/// Storage engine handles (6.6), OWNED until closed / committed or aborted.
pub const Store = opaque {};
pub const StoreTransaction = opaque {};
pub const StoreCursor = opaque {};
/// Capability objects, OWNED by Crane from a successful open until its close.
pub const MediaDecoder = opaque {};
pub const Codec = opaque {};
pub const CaptureSource = opaque {};
pub const AudioOutput = opaque {};
pub const DeviceHandle = opaque {};
pub const SensorHandle = opaque {};

/// A file the user picked (6.10.3), OWNED until `releasePickedFile`.
pub const FileToken = extern struct {
    id: u64,
};

/// A thread, OWNED by the spawner until `joinThread`.
pub const Thread = extern struct {
    handle: usize,
};

/// A thread's alternate signal stack, OWNED by the thread that attached it
/// until `detachSignalStack`. `handle` 0: none was made.
pub const SignalStack = extern struct {
    handle: usize = 0,
};

// ============================================================================
// 3. Per-Browser state
// ============================================================================

/// An explicit proxy (docs/instances.md: explicit proxies only for 0.1).
pub const ProxyConfig = extern struct {
    /// e.g. "http://proxy.example:8080"; empty: no proxy for that scheme.
    http: Str = .{},
    https: Str = .{},
    /// Comma-separated hosts that bypass the proxy.
    no_proxy: Str = .{},
};

/// The platform's own per-Browser options (3.2), declared by each platform.
pub const PlatformBrowserOptions = impl.PlatformBrowserOptions;

/// What a Browser asks of its platform state (3.1).
pub const BrowserOptions = struct {
    /// Where the Browser's stores live. Null: in memory, nothing written to
    /// disk (decision 12).
    profile_dir: ?Str = null,
    /// Empty: the platform's default (from `identity`).
    user_agent: Str = .{},
    /// Null: the platform's (OS) preference list.
    preferred_languages: ?[]const Str = null,
    proxy: ?ProxyConfig = null,
    /// Added to the platform's trust store (the WPT runner's cacert.pem).
    extra_trust_anchors_pem: Bytes = .{},
    /// The user's preferences the Browser's media queries answer (Media
    /// Queries 5 section 12; `userPreferences`, 6.10.4): the embedder's, never
    /// read from the operating system (main's ruling icon2-1, 2026-11-29).
    /// The default is light, no-preference and no forced colors on every OS:
    /// deterministic, and what headless Chrome answers on Linux, whose
    /// headless Ozone platform makes no LinuxUiDelegate and so reads no GTK
    /// theme (Chromium ui/ozone/platform/headless/ozone_platform_headless.cc,
    /// ui/linux/linux_ui_factory.cc GetLinuxUi). A host's emulation (CDP
    /// Emulation.setEmulatedMedia) overrides it per tab.
    preferences: UserPreferences = .{},
    platform: PlatformBrowserOptions = .{},
};

/// Make a Browser's platform state. `events` is BORROWED by the platform
/// until `destroyBrowserPlatform` returns. The result is OWNED by the Browser.
pub inline fn createBrowserPlatform(allocator: std.mem.Allocator, options: *const BrowserOptions, events: EventSink) Error!*BrowserPlatform {
    return impl.createBrowserPlatform(allocator, options, events);
}

/// End a Browser's platform state. Pending Replies are still completed
/// (section 4): a platform completes or drops every Reply it was given.
pub inline fn destroyBrowserPlatform(browser: *BrowserPlatform) void {
    return impl.destroyBrowserPlatform(browser);
}

// ============================================================================
// 5. Capabilities
// ============================================================================

/// How a platform has a capability.
pub const Support = enum(u8) {
    /// The platform does it.
    native,
    /// Built on what the platform has, with deviations listed at its constant.
    emulated,
    /// Crane takes the spec's unsupported path.
    unsupported,
};

/// Every capability a platform may lack (contract section 5). Each field's
/// comment is the unsupported path.
pub const Capabilities = struct {
    /// Stores in memory; StorageManager.persisted() false (Storage 5).
    persistent_storage: Support,
    /// Fetch 4.3 scheme fetch "file": a network error.
    file_urls: Support,
    /// Only `extra_trust_anchors_pem` is trusted.
    system_trust_store: Support,
    /// HTTP-network fetch step 8.3: an HTTP/2-only request is a network error.
    http2: Support,
    /// HTTP/1.1 and HTTP/2 only.
    http3: Support,
    /// Compression Streams rejects "brotli" with TypeError; no br content decoding.
    brotli: Support,
    /// Fetch's gzip and deflate content codings decode with Zig's slower
    /// std.compress.flate (src/fetch/content_coding/flate.zig).
    deflate_decoding: Support,
    /// Threads run at the default priority.
    thread_qos: Support,
    /// Diagnostics report no resident memory.
    resident_memory: Support,
    /// Reserved address space (6.11): a Browser's heap. Without it
    /// `Browser.init` fails with NotSupported - no page sees the difference.
    address_space: Support,
    /// CSSOM View with no layout box: zero boxes, no hit (6.9).
    layout: Support,
    /// A permission request in the prompt state is denied.
    os_permissions: Support,
    /// HTML 8.9.1 "cannot show simple dialogs".
    simple_dialogs: Support,
    /// The printing steps end without output.
    printing: Support,
    /// No files chosen (`cancel`; AbortError for File System Access), and
    /// no file a host names by path (`userFile` drops).
    file_picker: Support,
    /// Every popup allowed; window rects ignored.
    windows: Support,
    /// canPlayType answers "".
    media_decoding: Support,
    /// HTML's "PDF viewer supported" (8.9.1.6) is false: navigator
    /// .pdfViewerEnabled is false, navigator.plugins and navigator.mimeTypes
    /// are empty, and a PDF a navigation fetches is handed off to external
    /// software (a download; "load a document" step 2). Supported, a PDF in a
    /// navigable is "a document to display a user agent page or PDF viewer
    /// inline" (HTML 7.5.7): Crane makes that document - an opaque origin, a
    /// full-size embed - and never parses the PDF's bytes; drawing it is the
    /// renderer's, as all drawing is (6.9).
    pdf_viewer: Support,
    /// HTML "handle as a download" step 5.1, "implementation-defined steps to
    /// save response for later use": whether a download is kept is the
    /// embedder's. Unsupported, nothing is saved - step 5.2's "the download is
    /// canceled by the user agent" ends each download once its response
    /// arrives (html.downloads). The request itself is still made (HTML
    /// "download the hyperlink" steps 8-9).
    downloads: Support,
    /// Every image is broken: HTML "update the image data" finds the image
    /// cannot be decoded and fires error.
    image_decoding: Support,
    /// Every serialization of a bitmap as a file is null (HTML 4.12.5.5's
    /// encoder error): toDataURL answers "data:,", and toBlob's callback
    /// gets null.
    image_encoding: Support,
    /// No web font loads (CSS Font Loading 2.2 step 5.2's failure), no face
    /// has metrics - so cap, rcap, ex, ch and ic take CSS Values 4's
    /// fallbacks - and the system font keywords take CSS Fonts 4 2.7's
    /// initial values.
    font_decoding: Support,
    /// NotSupportedError.
    webcodecs: Support,
    media_capabilities: Support,
    encrypted_media: Support,
    /// enumerateDevices() empty; getUserMedia NotFoundError.
    camera: Support,
    microphone: Support,
    /// getDisplayMedia NotAllowedError.
    screen_capture: Support,
    /// No output device: media plays silently.
    audio_output: Support,
    /// No voices; recognition "service-not-allowed".
    speech_synthesis: Support,
    speech_recognition: Support,
    /// Clipboard API read and write reject with NotAllowedError.
    clipboard: Support,
    /// Never shown; permission "denied".
    notifications: Support,
    /// The API's no-service rejection.
    push: Support,
    background_sync: Support,
    background_fetch: Support,
    /// POSITION_UNAVAILABLE.
    geolocation: Support,
    /// NotReadableError (every sensor type).
    sensors: Support,
    /// No events.
    device_orientation: Support,
    /// No device chosen (NotFoundError).
    usb: Support,
    hid: Support,
    serial: Support,
    bluetooth: Support,
    nfc: Support,
    midi: Support,
    /// No gamepads.
    gamepad: Support,
    /// The API's rejection (NotSupportedError / NotAllowedError / AbortError).
    payment: Support,
    webauthn: Support,
    identity_credentials: Support,
    share: Support,
    contacts: Support,
    /// The request fails as its spec says.
    fullscreen: Support,
    pointer_lock: Support,
    keyboard_lock: Support,
    wake_lock: Support,
    /// Each spec's default or rejection (6.10).
    idle_detection: Support,
    battery: Support,
    vibration: Support,
    badging: Support,
    eyedropper: Support,
    local_fonts: Support,
    keyboard_map: Support,
    screen_details: Support,
    presentation: Support,
    remote_playback: Support,
    picture_in_picture: Support,
    media_session: Support,
    network_information: Support,
    compute_pressure: Support,
    device_posture: Support,
    virtual_keyboard: Support,
    protocol_handlers: Support,
    /// The remote debugging transport (6.12): the Chrome DevTools Protocol's
    /// listener and connections. Unsupported, there is no remote debugging -
    /// the console's --remote-debugging-port and WebDriver's se:cdp answer
    /// that this build has none (iOS; `-Dcdp=false` compiles it out).
    devtools_transport: Support,
};

pub const Capability = std.meta.FieldEnum(Capabilities);

/// The platform's declaration with every capability `-Dplatform-without`
/// names forced to `.unsupported`. A name that is no capability is a compile
/// error, so a typo cannot silently keep a capability in.
pub fn withoutCapabilities(declared: Capabilities, comptime without: []const []const u8) Capabilities {
    var result = declared;
    inline for (without) |capability| {
        if (!@hasField(Capabilities, capability)) @compileError("-Dplatform-without names `" ++ capability ++
            "`, which is not a platform capability (src/platform/protocol.zig Capabilities)");
        @field(result, capability) = .unsupported;
    }
    return result;
}

/// The capabilities of the platform this build selected.
pub const capabilities: Capabilities = withoutCapabilities(impl.capabilities, platform_options.platform_without);

/// The platform this build selected, for messages ("darwin", "testing").
pub const name: []const u8 = impl.name;

/// Who supplies a Browser's general memory (objects and bytes partitions;
/// allocator-hardening design 4.2). Not a `Support` tri-state: there is no
/// "unsupported" general memory.
pub const GeneralMemoryPolicy = enum(u8) {
    /// Crane's built-in objects and bytes pools inside the Browser's
    /// reservation (the default on platforms with reserved address space).
    crane_pools,
    /// The platform's own allocator (e.g. a future iOS typed-zone adapter, or
    /// a headless platform without reserved address space).
    platform_allocator,
};

/// How this platform supplies a Browser's general memory at build time.
pub const general_memory: GeneralMemoryPolicy = impl.general_memory;

/// A gated operation reached where the platform lacks its capability: a
/// compile error that says so, and how to write the call.
fn gate(comptime capability: Capability, comptime operation: []const u8) void {
    if (@field(capabilities, @tagName(capability)) == .unsupported) @compileError("platform." ++ operation ++
        " needs platform.capabilities." ++ @tagName(capability) ++ ", which the " ++ name ++
        " platform does not have in this build: call it inside `if (platform.capabilities." ++
        @tagName(capability) ++ " != .unsupported)`, which compiles the call out where it is unsupported");
}

/// As `gate`, for an operation any one of several capabilities serves
/// (enumerateMediaDevices: camera or microphone).
fn gateAny(comptime any: []const Capability, comptime operation: []const u8) void {
    for (any) |capability| {
        if (@field(capabilities, @tagName(capability)) != .unsupported) return;
    }
    var names: []const u8 = "";
    for (any, 0..) |capability, i| names = names ++ (if (i == 0) "" else " or ") ++ @tagName(capability);
    @compileError("platform." ++ operation ++ " needs platform.capabilities." ++ names ++
        ", which the " ++ name ++ " platform does not have in this build: check one of them first");
}

// ============================================================================
// 6.1 Process and identity
// ============================================================================

/// What the process asks of `initializePlatform`.
pub const PlatformOptions = extern struct {
    reserved: u8 = 0,
};

/// The storage engine a platform uses by default (6.6).
pub const StorageEngine = enum(u8) { memory, sqlite, leveldb, other };

/// Comptime identity constants (HTML 8.10.1.1 Client identification).
pub const Identity = extern struct {
    /// navigator.platform.
    navigator_platform: Str,
    /// The OS token of the default User-Agent ("Macintosh; Intel Mac OS X").
    ua_os_token: Str,
    /// navigator.oscpu.
    oscpu: Str,
    /// File API's native line ending ("\n" or "\r\n").
    native_line_ending: Str,
    path_separator: u8,
    storage_engine: StorageEngine,
};

/// The platform's comptime identity.
pub const identity: Identity = impl.identity;

/// Resident memory, for diagnostics (tools) only.
pub const MemoryReading = extern struct {
    resident_bytes: u64,
};

/// The platform's part of a process start that must come before the process
/// makes any thread: per-process state that a thread takes when it first
/// runs, so one made earlier never has it. A host calls it first in its
/// `main`, on the main thread, beside `attachSignalStack` and before the
/// engine's own (engine.initializeBeforeThreadCreation, whose platform starts
/// the engine's worker threads) - before it, or anything it starts, a test
/// runner included, creates a thread. Later calls change nothing.
///
/// kit/posix on glibc: the C library's allocator gets two arenas that every
/// thread shares - the main one and one more - behind each thread's own small
/// cache (mallopt(M_ARENA_MAX, 2); kit/posix `shareMallocArenas` says why two).
/// glibc gives a thread its arena at its first malloc, and V8's workers
/// allocate as they start: a cap set later, in `initializePlatform`, left the
/// 2 to 5 arenas they had already made, and every later thread spread over
/// them (lane retain1, server1, 2026-12-01). Chromium configures its allocator
/// in the same place, early in its content main before it starts a thread
/// (content/app/content_main_runner_impl.cc ContentMainRunnerImpl::Initialize
/// calls base/allocator/partition_alloc_support.cc
/// PartitionAllocSupport::ReconfigureEarlyish; Chromium c7cf1363e2f5).
/// Nothing on another C library or OS.
pub inline fn initializeBeforeThreadCreation() void {
    impl.initializeBeforeThreadCreation();
}

/// Once, before any Browser: what is truly per process (curl_global_init,
/// the process Io and its signal dispositions). crane.Process calls it.
pub inline fn initializePlatform(options: *const PlatformOptions) Error!void {
    return impl.initializePlatform(options);
}

/// At process end.
pub inline fn deinitializePlatform() void {
    return impl.deinitializePlatform();
}

/// A host's names for its profile root (`defaultDataDirectory`): `display`,
/// the folder macOS's Application Support takes ("Crane", "Crane Nightly"),
/// and `id`, the XDG data directory's ("crane", "crane-nightly"). A
/// host's release channel picks it (tools/crane_channel.zig), so a nightly
/// never opens a release's profile - Chrome's "Google/Chrome" and
/// "Google/Chrome Canary" (chrome/common/chrome_paths_mac.mm
/// ProductDirName).
pub const DataDirectoryName = struct {
    display: []const u8,
    id: []const u8,
};

/// A host's default profile root, OWNED (macOS ~/Library/Application
/// Support/<directory.display>; elsewhere $XDG_DATA_HOME/<directory.id>, else
/// ~/.local/share/<directory.id>; null on iOS - the app passes its container -
/// or with no HOME). No host passes one by default yet: the CLI and the
/// console run in memory unless --user-data-dir names a profile. Any thread.
pub inline fn defaultDataDirectory(allocator: std.mem.Allocator, directory: DataDirectoryName) Error!?[]u8 {
    return impl.defaultDataDirectory(allocator, directory);
}

/// A host's default directory for its own logs, OWNED, named per release
/// channel as `defaultDataDirectory` is: macOS ~/Library/Logs/<directory.
/// display> (where Console.app lists an app's logs); elsewhere
/// $XDG_STATE_HOME/<directory.id>, else ~/.local/state/<directory.id> (the
/// XDG Base Directory Specification: "state data ... logs, history" goes in
/// $XDG_STATE_HOME; an empty value is unset); null on iOS or with no HOME.
/// The CLI keeps its crash log there (GitHub #113). Any thread.
pub inline fn defaultLogDirectory(allocator: std.mem.Allocator, directory: DataDirectoryName) Error!?[]u8 {
    return impl.defaultLogDirectory(allocator, directory);
}

/// A host's directory for its settings, OWNED: macOS ~/Library/Application
/// Support/<directory.display> (the Application Support folder macOS apps
/// keep their state in); elsewhere $XDG_CONFIG_HOME/<directory.id>, else
/// ~/.config/<directory.id> (the XDG Base Directory Specification:
/// "user-specific configuration files"; an empty or relative value is
/// unset); null on iOS or with no HOME. The CLI's one settings file for
/// every channel (opt-in crash reports, GitHub #129). Any thread.
pub inline fn defaultConfigDirectory(allocator: std.mem.Allocator, directory: DataDirectoryName) Error!?[]u8 {
    return impl.defaultConfigDirectory(allocator, directory);
}

/// The OS's preferred languages (HTML 8.10.1.2), most preferred first. The
/// slice and every string in it are OWNED, allocated with `allocator`. Any
/// thread.
pub inline fn preferredLanguages(allocator: std.mem.Allocator) Error![]Str {
    return impl.preferredLanguages(allocator);
}

/// The IANA time zone id for the engine adapter's Date and Intl, OWNED.
pub inline fn defaultTimeZone(allocator: std.mem.Allocator) Error![]u8 {
    return impl.defaultTimeZone(allocator);
}

/// Calendar fields for `time` in the OS's local zone. HTML document.lastModified.
/// Any thread. The queued PLATFORM defaultTimeZone fix must align Date on
/// hosts whose /etc/localtime is a regular file: that existing identifier
/// operation falls back to UTC there, while this operation uses the OS zone.
pub inline fn localDateTime(time: WallTime) LocalDateTime {
    return impl.localDateTime(time);
}

/// navigator.hardwareConcurrency's input. At least 1.
pub inline fn logicalProcessorCount() u32 {
    return impl.logicalProcessorCount();
}

/// navigator.deviceMemory before Device Memory's rounding.
pub inline fn deviceMemoryGiB() f64 {
    return impl.deviceMemoryGiB();
}

/// Resident memory now [resident_memory]; null if the OS will not say.
pub inline fn residentMemory() ?MemoryReading {
    comptime gate(.resident_memory, "residentMemory");
    return impl.residentMemory();
}

/// How hard the host wants the allocator's free memory back
/// (`releaseFreeMemory`): `idle` from an event loop with nothing to run -
/// bounded work, as Chrome's MemoryReclaimer::ReclaimFast and Firefox's idle
/// purge task; `pressure` when the OS is short of memory - everything,
/// whatever it costs, as ReclaimAll and jemalloc_free_dirty_pages.
pub const MemoryRelease = enum(u8) { idle, pressure };

/// Return the system allocator's free memory to the OS - what the process
/// freed and the allocator kept - on the calling thread. glibc:
/// malloc_trim(0), which also reaches the free blocks between live ones that
/// no malloc threshold returns. darwin: malloc_zone_pressure_relief(NULL, 0)
/// - without effect on macOS 26 and later, whose allocator ignores it (its
/// freed pages wait in a ring only the kernel drains). The calls WebKit
/// makes (WebProcess::releaseSystemMallocMemory; MemoryPressureHandler::
/// platformReleaseMemory). Both built-in implementations do the same at both
/// levels; the level is for a platform with an allocator of its own. The
/// bytes returned, as far as the platform can tell: 0 when nothing was, or
/// when it cannot tell.
///
/// It can be neither interrupted nor given a time limit, and its time grows
/// with what it returns (glibc 2.43: about 8 ms for 275 MB). So it is never
/// called on an event loop's thread - a task posted meanwhile would wait for
/// it - but on a thread of its own, started for it and detached
/// (`spawnThread`, `detachThread`: WebKit's shape on macOS, a block on a
/// background queue); browser/memory_release.zig holds the rule for when.
/// What it can still delay is an allocation: a thread that allocates from the
/// arena the allocator is trimming at that moment waits for that arena's
/// turn to end. Any thread.
pub inline fn releaseFreeMemory(level: MemoryRelease) usize {
    return impl.releaseFreeMemory(level);
}

/// Synthetic zone tag base for Darwin `malloc_logger` heap callouts (`[V2] D8`,
/// allocator-hardening Batch C item 5; no-op on non-Darwin platforms).
pub const heap_zone_tag_base: usize = @import("memory").heap_zone_tag_base;

/// Emit a Darwin `malloc_logger` allocation callout for a Browser heap block,
/// or no-op on non-Darwin platforms / when no logger is attached. Facade helper
/// (non-inline so adapters need not declare an operation for it).
pub fn logHeapAlloc(zone_id: usize, size: usize, address: usize) void {
    @import("memory").logHeapAlloc(zone_id, size, address);
}

/// Emit a Darwin `malloc_logger` deallocation callout for a Browser heap block,
/// or no-op on non-Darwin platforms / when no logger is attached.
pub fn logHeapFree(zone_id: usize, address: usize) void {
    @import("memory").logHeapFree(zone_id, address);
}

// ============================================================================
// 6.2 Clocks (HR-Time 2.1)
// ============================================================================

/// The monotonic clock's unsafe current time. Any thread; hot (performance.now
/// and every Event.timeStamp pay one call).
pub inline fn monotonicNow() Instant {
    return impl.monotonicNow();
}

/// The wall clock's unsafe current time. Any thread.
pub inline fn wallNow() WallTime {
    return impl.wallNow();
}

/// Block this thread for `nanoseconds`. TRANSITIONAL: deleted once the
/// network step replaces the remaining sleeps with port waits (recipes step 2).
pub inline fn sleepThread(nanoseconds: u64) void {
    return impl.sleepThread(nanoseconds);
}

/// The monotonic clock in whole milliseconds.
pub fn monotonicMillis() i64 {
    return @intCast(monotonicNow().ns / std.time.ns_per_ms);
}

/// The wall clock in whole milliseconds since the epoch.
pub fn wallMillis() i64 {
    return @divFloor(wallNow().ns_since_epoch, std.time.ns_per_ms);
}

/// The wall clock in whole seconds since the epoch.
pub fn wallSeconds() i64 {
    return @divFloor(wallNow().ns_since_epoch, std.time.ns_per_s);
}

/// Elapsed time on the monotonic clock.
pub const Stopwatch = struct {
    start_ns: u64,

    pub fn start() Stopwatch {
        return .{ .start_ns = monotonicNow().ns };
    }

    /// Nanoseconds since start (or the last lap or reset).
    pub fn read(self: *const Stopwatch) u64 {
        return monotonicNow().ns -| self.start_ns;
    }

    /// `read`, then restart from now.
    pub fn lap(self: *Stopwatch) u64 {
        const now = monotonicNow().ns;
        const elapsed = now -| self.start_ns;
        self.start_ns = now;
        return elapsed;
    }

    pub fn reset(self: *Stopwatch) void {
        self.start_ns = monotonicNow().ns;
    }
};

/// A Browser's clocks: what its event loop, its timers and the HR-Time and
/// Date reads of its window realms measure time with. The platform's own
/// clocks (`monotonicNow`, `wallNow`) - every function null, `real` - unless
/// the platform gives the Browser a clock of its own: the testing platform's
/// VIRTUAL clock (its PlatformBrowserOptions.virtual_clock), which moves only
/// when the Browser's event loop is idle and a timer is due, or when a test
/// advances it - Chromium's TaskEnvironment::TimeSource::MOCK_TIME ("a mock
/// clock which only advances when reaching 'idle' ... time advances to the
/// soonest delay", base/test/task_environment.h). Opt-in deterministic
/// execution (the approved test plan, tmp/plans/test-architecture-
/// recommendation.md section 5); WPT keeps real time, as all three browsers'
/// WPT runs do.
///
/// The three functions are all set or all null. C-shaped (contract 1.4) and
/// copied by value; `context` is BORROWED from the BrowserPlatform, which
/// its Browser ends after everything that holds the clock (Browser.deinit
/// ends the event loop and the agent first).
pub const BrowserClock = extern struct {
    context: ?*anyopaque = null,
    /// The Browser's monotonic clock, ns on an arbitrary origin. Null:
    /// `monotonicNow`.
    monotonic_now: ?*const fn (context: ?*anyopaque) callconv(.c) u64 = null,
    /// The Browser's wall clock, ns since the Unix epoch. Null: `wallNow`.
    wall_now: ?*const fn (context: ?*anyopaque) callconv(.c) i64 = null,
    /// Chromium's TimeDomain::MaybeFastForwardToWakeUp: the Browser's event
    /// loop is idle - no runnable task, no I/O in flight - and its next
    /// wake-up is `wake_up` (ns on the monotonic clock). A virtual clock moves
    /// to it (never back) and answers true: the loop runs what is due without
    /// waiting. Null - a real clock - means false: the loop waits.
    fast_forward_to: ?*const fn (context: ?*anyopaque, wake_up: u64) callconv(.c) bool = null,

    /// The platform's own clocks.
    pub const real: BrowserClock = .{};

    pub fn isReal(self: BrowserClock) bool {
        return self.monotonic_now == null;
    }

    pub fn monotonicNow(self: BrowserClock) Instant {
        const now = self.monotonic_now orelse return impl.monotonicNow();
        return .{ .ns = now(self.context) };
    }

    pub fn wallNow(self: BrowserClock) WallTime {
        const now = self.wall_now orelse return impl.wallNow();
        return .{ .ns_since_epoch = now(self.context) };
    }

    /// `fast_forward_to`: whether the loop may run what is due at
    /// `wake_up` now instead of waiting for it.
    pub fn maybeFastForwardToWakeUp(self: BrowserClock, wake_up: Instant) bool {
        const forward = self.fast_forward_to orelse return false;
        return forward(self.context, wake_up.ns);
    }
};

/// `browser`'s clocks (BrowserClock), fixed for the Browser's life. Any thread.
pub inline fn browserClock(browser: *BrowserPlatform) BrowserClock {
    return impl.browserClock(browser);
}

// ============================================================================
// 6.3 Randomness
// ============================================================================

/// Cryptographically strong bytes from the OS (WebCrypto 10.1.1
/// getRandomValues, 10.1.2 randomUUID, key generation, every PRNG seed).
/// Cannot fail: the platform aborts if the OS cannot supply entropy.
pub inline fn fillRandom(bytes: []u8) void {
    return impl.fillRandom(bytes);
}

/// The Browser's own random stream, for randomness a page can observe that
/// need not be secret - first of all its agent's Math.random seed
/// (engine.AgentOptions.random_seed). True, with `bytes` filled from the
/// stream, for a Browser that has one: the testing platform's seeded Browser
/// (its PlatformBrowserOptions.random_seed), which a run replays from its
/// seed - per Browser, never per process: V8's --random-seed gives every
/// context of every isolate the same Math.random sequence. False, `bytes`
/// untouched, for every other Browser: the consumer uses its own entropy
/// (the engine's, or `fillRandom`), as it would without this operation.
///
/// Never cryptographic randomness: crypto.getRandomValues, randomUUID and
/// key generation read `fillRandom` in every mode, as no browser seeds them
/// (Chromium's virtual time and V8's seeds leave base::RandBytes alone;
/// WebKit's forceWeakRandomSeed reaches only Math.random), and a seed that
/// reached them would be a predictable key the day it is set outside a test.
/// Any thread; a stream replays only if its consumers draw in the same order.
pub inline fn fillBrowserRandom(browser: *BrowserPlatform, bytes: []u8) bool {
    return impl.fillBrowserRandom(browser, bytes);
}

// ============================================================================
// 6.4 Threads
// ============================================================================

/// A thread's quality of service [thread_qos]; ignored where unsupported.
pub const ThreadQos = enum(u8) { default, user_interactive, user_initiated, utility, background };

pub const ThreadOptions = extern struct {
    /// Shown by debuggers; empty: none.
    name: Str = .{},
    /// 0: the platform's default.
    stack_size: usize = 0,
    qos: ThreadQos = .default,
};

/// Start a thread running `entry(context)`. OWNED until `joinThread`. Worker
/// agents, IndexedDB's workers, a C embedder's Browser thread.
pub inline fn spawnThread(options: ThreadOptions, entry: *const fn (?*anyopaque) callconv(.c) void, context: ?*anyopaque) Error!Thread {
    return impl.spawnThread(options, entry, context);
}

/// Wait for `thread` to end and release it.
pub inline fn joinThread(thread: Thread) void {
    return impl.joinThread(thread);
}

/// Let `thread` end by itself: it is released when its entry returns, and is
/// never joined - for a thread whose end nobody waits for by its handle (a
/// release of the allocator's free memory, `releaseFreeMemory`, which tells
/// its owner through what it writes). The handle is the platform's from
/// here on. Any thread.
pub inline fn detachThread(thread: Thread) void {
    return impl.detachThread(thread);
}

/// A cheap, non-zero token that uniquely identifies the calling thread among
/// all live threads in the process, stable for the thread's lifetime. Used on
/// hot allocator paths (`runtime.heap`) where `std.Thread.getCurrentId()` is
/// an external dylib call on macOS (`pthread_threadid_np`). Any thread.
pub inline fn currentThreadToken() usize {
    return impl.currentThreadToken();
}

/// Give the calling thread an alternate signal stack: where the process's
/// fault handler runs when the thread's own stack is what ran out, so a
/// stack overflow is reported instead of ending the process silently (POSIX
/// sigaltstack, for a handler installed SA_ONSTACK - Zig std's, in a build
/// with runtime safety). OWNED until `detachSignalStack`. A thread that
/// already has one at least as large keeps it and the handle is 0; so is it
/// on a platform with no such thing. Any thread; synchronous; never fails
/// (a refused mapping is a handle of 0: the thread runs unattached).
///
/// Every thread `spawnThread` starts has one. This is for a thread the
/// platform did not start: the process's main thread (a root sets
/// `std_options.signal_stack_size = null` - std's own is a 256 KB
/// thread-local that every thread touching a thread-local pays for - and
/// calls this first in `main`), a host's own threads, and Crane's worker and
/// IndexedDB threads until they move to `spawnThread`. A thread nobody
/// attached - the JavaScript engine's own worker threads - has none, as it
/// never had: a stack overflow there ends the process without a report.
pub inline fn attachSignalStack() SignalStack {
    return impl.attachSignalStack();
}

/// Release what `attachSignalStack` returned, on the thread that attached
/// it, before that thread ends. A handle of 0 is nothing to release.
pub inline fn detachSignalStack(stack: SignalStack) void {
    return impl.detachSignalStack(stack);
}

// ============================================================================
// 6.5 Files and storage locations
// ============================================================================

pub const FileKind = enum(u8) { file, directory, sym_link, other };

pub const FileInfo = extern struct {
    size: u64,
    modified: WallTime,
    kind: FileKind,
};

/// A directory entry. `name` is OWNED by the allocator `listDirectory` took.
pub const DirEntry = extern struct {
    name: Str,
    kind: FileKind,
};

/// Storage 6 "Usage and quota"'s input.
pub const VolumeSpace = extern struct {
    total: u64,
    available: u64,
};

/// Make `path` and any missing parents. Paths are absolute UTF-8.
pub inline fn makeDirectoryPath(path: Str) Error!void {
    return impl.makeDirectoryPath(path);
}

/// The file's bytes, OWNED; `error.Io` past `limit` bytes. The V8 snapshot,
/// CLDR data, file: URLs [file_urls] (Fetch 4.3 scheme fetch "file").
pub inline fn readFile(allocator: std.mem.Allocator, path: Str, limit: usize) Error![]u8 {
    return impl.readFile(allocator, path, limit);
}

/// Write `bytes` to a temporary beside `path`, then rename it over `path`.
pub inline fn writeFileAtomic(path: Str, bytes: Bytes) Error!void {
    return impl.writeFileAtomic(path, bytes);
}

/// Write `bytes` to `path` in place - created, or truncated when it exists -
/// readable and writable by its owner only (0600), and refused with
/// `error.AccessDenied` when `path` itself is a symbolic link (O_NOFOLLOW): a
/// link planted at the target must not redirect the write. The MCP server's
/// writes under its path policy (chrome-devtools-mcp McpContext #writeFile:
/// O_WRONLY | O_CREAT | O_TRUNC | O_NOFOLLOW, mode 0o600).
pub inline fn writeFilePrivate(path: Str, bytes: Bytes) Error!void {
    return impl.writeFilePrivate(path, bytes);
}

/// What `readFilePrivate` found: the file's bytes (OWNED), or that it was
/// refused because other users may reach it.
pub const PrivateFileRead = union(enum) {
    bytes: []u8,
    refused: PrivateFileRefusal,
};

/// Why `readFilePrivate` refused a file: its permission bits (`mode &
/// 0o7777`) grant its group or other users access, or another user owns it.
pub const PrivateFileRefusal = struct {
    permissions: u32,
    other_owner: bool,
};

/// Read a secret from `path` (symbolic links followed): its bytes, OWNED,
/// only when the file it names is owned by this process's user and its
/// permission bits grant no one else anything (`mode & 0o077 == 0`: the
/// mode rule ssh applies to a private key, OpenSSH authfile.c
/// sshkey_perm_ok) - else `.refused`, nothing read. The owner and mode come
/// from the descriptor that is read (fstat), not from a second lookup of
/// the name. `error.Io` past `limit` bytes or for something not a regular
/// file. The MCP server's `--mcp-token-file` (GitHub #110).
pub inline fn readFilePrivate(allocator: std.mem.Allocator, path: Str, limit: usize) Error!PrivateFileRead {
    return impl.readFilePrivate(allocator, path, limit);
}

/// `path`'s canonical absolute form, every symbolic link and `.`/`..`
/// resolved (realpath(3)), OWNED. `error.NotFound` when it or one of its
/// components does not exist (ENOENT) - not when a component is a file
/// (ENOTDIR: `error.Io`), so a caller walking up to the nearest existing
/// ancestor stops there, as Node's ENOENT-only walk does. A relative path is
/// taken from the process's working directory.
pub inline fn realPath(allocator: std.mem.Allocator, path: Str) Error![]u8 {
    return impl.realPath(allocator, path);
}

/// The directory for temporary files, OWNED: Node's os.tmpdir() on POSIX -
/// TMPDIR, TMP or TEMP (the first set and not empty), else "/tmp", without a
/// trailing slash. On iOS the system sets TMPDIR to the app's tmp directory
/// (NSTemporaryDirectory's answer).
pub inline fn tempDirectory(allocator: std.mem.Allocator) Error![]u8 {
    return impl.tempDirectory(allocator);
}

pub inline fn deleteFile(path: Str) Error!void {
    return impl.deleteFile(path);
}

/// Delete `path` and everything under it; nothing to delete is success.
pub inline fn deleteTree(path: Str) Error!void {
    return impl.deleteTree(path);
}

pub inline fn fileInfo(path: Str) Error!FileInfo {
    return impl.fileInfo(path);
}

/// The entries of a directory, OWNED (the slice and each name).
pub inline fn listDirectory(allocator: std.mem.Allocator, path: Str) Error![]DirEntry {
    return impl.listDirectory(allocator, path);
}

pub inline fn volumeSpace(path: Str) Error!VolumeSpace {
    return impl.volumeSpace(path);
}

// ============================================================================
// 6.6 The storage engine (decision 10)
// ============================================================================
//
// A transactional, ordered key-value store. Keys are byte strings compared
// lexicographically as unsigned bytes - the one order every implementation
// must give. Web-visible behaviour (IndexedDB's key encoding, scheduling,
// quota) is Crane's, above this layer.

pub const StoreError = error{ OutOfMemory, NotFound, Conflict, Corrupt, QuotaExceeded, Io, Closed };

pub const StoreOptions = extern struct {
    /// Create the store if it does not exist.
    create: bool = true,
    /// In memory even when the Browser has a profile directory.
    in_memory: bool = false,
};

pub const TransactionMode = enum(u8) { read, write };
pub const CursorDirection = enum(u8) { forward, reverse };

/// A key range; a bound is used only when its `has_` flag is set.
pub const KeyRange = extern struct {
    lower: Bytes = .{},
    upper: Bytes = .{},
    has_lower: bool = false,
    has_upper: bool = false,
    lower_open: bool = false,
    upper_open: bool = false,

    pub const all: KeyRange = .{};
};

/// A key and its value, both OWNED by the allocator `cursorNext` took.
pub const KeyValue = extern struct {
    key: Bytes,
    value: Bytes,
};

/// Open (or create) the Browser's store `name`: under its profile, or in
/// memory. OWNED until `closeStore`. Any thread.
pub inline fn openStore(browser: *BrowserPlatform, store_name: Str, options: StoreOptions) StoreError!*Store {
    return impl.openStore(browser, store_name, options);
}

pub inline fn closeStore(store: *Store) void {
    return impl.closeStore(store);
}

/// Delete the Browser's store `name` (Clear-Site-Data, IDBFactory.deleteDatabase).
pub inline fn deleteStore(browser: *BrowserPlatform, store_name: Str) StoreError!void {
    return impl.deleteStore(browser, store_name);
}

/// Snapshot isolation for reads; one writer at a time. One thread per
/// transaction.
pub inline fn beginTransaction(store: *Store, mode: TransactionMode) StoreError!*StoreTransaction {
    return impl.beginTransaction(store, mode);
}

/// Durable on return when the store is persistent. Ends the transaction.
pub inline fn commitTransaction(transaction: *StoreTransaction) StoreError!void {
    return impl.commitTransaction(transaction);
}

/// Discard the transaction's writes. Ends the transaction.
pub inline fn abortTransaction(transaction: *StoreTransaction) void {
    return impl.abortTransaction(transaction);
}

/// The value under `key`, OWNED; null if none.
pub inline fn storeGet(transaction: *StoreTransaction, allocator: std.mem.Allocator, key: Bytes) StoreError!?[]u8 {
    return impl.storeGet(transaction, allocator, key);
}

pub inline fn storePut(transaction: *StoreTransaction, key: Bytes, value: Bytes) StoreError!void {
    return impl.storePut(transaction, key, value);
}

pub inline fn storeDelete(transaction: *StoreTransaction, key: Bytes) StoreError!void {
    return impl.storeDelete(transaction, key);
}

pub inline fn storeDeleteRange(transaction: *StoreTransaction, range: KeyRange) StoreError!void {
    return impl.storeDeleteRange(transaction, range);
}

/// A cursor over `range` in the transaction's view. OWNED until `closeCursor`,
/// which must come before the transaction ends.
pub inline fn openCursor(transaction: *StoreTransaction, range: KeyRange, direction: CursorDirection) StoreError!*StoreCursor {
    return impl.openCursor(transaction, range, direction);
}

/// The next pair, OWNED; null at the end.
pub inline fn cursorNext(cursor: *StoreCursor, allocator: std.mem.Allocator) StoreError!?KeyValue {
    return impl.cursorNext(cursor, allocator);
}

pub inline fn closeCursor(cursor: *StoreCursor) void {
    return impl.closeCursor(cursor);
}

/// Bytes the store uses, for Storage 6. Any thread.
pub inline fn storeSize(store: *Store) StoreError!u64 {
    return impl.storeSize(store);
}

// ============================================================================
// Brotli (Compression §§2–5; RFC 7932)
// ============================================================================

/// One opaque compression context, OWNED until its matching destroy operation.
/// It may move between threads, but calls on it must not overlap.
pub const BrotliDecoder = opaque {};
pub const BrotliEncoder = opaque {};
pub const CodecError = error{ OutOfMemory, InvalidData, NotSupported };
pub const CodecStatus = enum(u8) { need_input, need_output, finished };
/// Input/output are BORROWED for the call. Unconsumed input remains the caller's;
/// a finished decoder may leave trailing input for the caller's format rules.
pub const CodecProgress = extern struct {
    consumed: usize,
    produced: usize,
    status: CodecStatus,
};

/// Create an RFC 7932 decoder, using allocator for ALL its native storage.
/// Synchronous, any thread. Unsupported: NotSupported (constructor TypeError).
pub inline fn createBrotliDecoder(allocator: std.mem.Allocator) CodecError!*BrotliDecoder {
    comptime gate(.brotli, "createBrotliDecoder");
    return impl.createBrotliDecoder(allocator);
}

/// Decode into caller storage without retaining input/output pointers. A need_input
/// result at end of input means truncation; final/trailing-data policy is Crane's.
pub inline fn decompressBrotli(decoder: *BrotliDecoder, input: Bytes, output: []u8) CodecError!CodecProgress {
    comptime gate(.brotli, "decompressBrotli");
    return impl.decompressBrotli(decoder, input, output);
}

/// Release the context and all native allocations, including after a failed call.
pub inline fn destroyBrotliDecoder(decoder: *BrotliDecoder) void {
    comptime gate(.brotli, "destroyBrotliDecoder");
    return impl.destroyBrotliDecoder(decoder);
}

/// Create an RFC 7932 encoder. Ownership/thread rules match createBrotliDecoder.
pub inline fn createBrotliEncoder(allocator: std.mem.Allocator) CodecError!*BrotliEncoder {
    comptime gate(.brotli, "createBrotliEncoder");
    return impl.createBrotliEncoder(allocator);
}

/// Compress available input. With finish, repeat with the unconsumed suffix until
/// finished; subsequent calls may not supply new input. Buffers are borrowed.
pub inline fn compressBrotli(encoder: *BrotliEncoder, input: Bytes, output: []u8, finish: bool) CodecError!CodecProgress {
    comptime gate(.brotli, "compressBrotli");
    return impl.compressBrotli(encoder, input, output, finish);
}

/// Release the encoder and every native allocation, including after a failed call.
pub inline fn destroyBrotliEncoder(encoder: *BrotliEncoder) void {
    comptime gate(.brotli, "destroyBrotliEncoder");
    return impl.destroyBrotliEncoder(encoder);
}

/// One raw DEFLATE decoding context, OWNED until destroyDeflateDecoder;
/// thread rules as BrotliDecoder's.
pub const DeflateDecoder = opaque {};

/// Create an RFC 1951 raw DEFLATE decoder (no zlib or gzip wrapper: the
/// caller parses containers; the built-ins run zlib's inflate), using
/// allocator for ALL its native storage. Synchronous, any thread.
pub inline fn createDeflateDecoder(allocator: std.mem.Allocator) CodecError!*DeflateDecoder {
    comptime gate(.deflate_decoding, "createDeflateDecoder");
    return impl.createDeflateDecoder(allocator);
}

/// Decode into caller storage without retaining input/output pointers. Input
/// after the final block is left unconsumed (finished); need_input at the end
/// of input means truncation; invalid DEFLATE is InvalidData.
pub inline fn decompressDeflate(decoder: *DeflateDecoder, input: Bytes, output: []u8) CodecError!CodecProgress {
    comptime gate(.deflate_decoding, "decompressDeflate");
    return impl.decompressDeflate(decoder, input, output);
}

/// Release the context and all native allocations, including after a failed call.
pub inline fn destroyDeflateDecoder(decoder: *DeflateDecoder) void {
    comptime gate(.deflate_decoding, "destroyDeflateDecoder");
    return impl.destroyDeflateDecoder(decoder);
}

// ============================================================================
// 6.7 Network (Fetch 4.7 HTTP-network fetch's transport; WebSockets)
// ============================================================================
//
// The platform moves bytes. Every Fetch algorithm (redirects - the transport
// never follows them -, cookies, CORS, caching) and the WebSocket protocol's
// state stay Crane's.

/// What starting a transfer or a socket fails with, synchronously. Failures
/// after the start arrive in the client's `end` / `closed`.
pub const HttpError = error{ OutOfMemory, InvalidRequest, Canceled, NetworkError };

pub const Header = extern struct {
    name: Str,
    value: Str,
};

pub const HeaderList = extern struct {
    ptr: [*]const Header = &[_]Header{},
    len: usize = 0,

    pub fn from(headers: []const Header) HeaderList {
        return .{ .ptr = headers.ptr, .len = headers.len };
    }

    pub fn slice(self: HeaderList) []const Header {
        return self.ptr[0..self.len];
    }
};

pub const HttpVersion = enum(u8) { any, http1_1, http2, http3 };

pub const RequestBodyKind = enum(u8) { none, bytes, pull };

/// A request body: none, bytes copied with the request, or a pull callback
/// the platform calls inside `pollEventLoopPort` (it returns bytes written
/// into `buffer`, 0 at the end, or a negative value to fail the transfer).
pub const RequestBody = extern struct {
    kind: RequestBodyKind = .none,
    bytes: Bytes = .{},
    pull: ?*const fn (context: ?*anyopaque, buffer: [*]u8, capacity: usize) callconv(.c) isize = null,
    pull_context: ?*anyopaque = null,
    /// The length when known; -1 when not (chunked).
    length: i64 = -1,
};

/// An HTTP request as Crane built it. BORROWED; copied before
/// `startTransfer` returns.
pub const HttpRequest = extern struct {
    url: Str,
    method: Str,
    /// In order, as sent.
    headers: HeaderList = .{},
    body: RequestBody = .{},
    version: HttpVersion = .any,
    /// 0: none.
    connect_timeout_ms: u32 = 0,
    total_timeout_ms: u32 = 0,
    /// HTTP-network fetch step 8.3: refuse anything but HTTP/2.
    require_http2: bool = false,
};

/// Resource Timing marks on the monotonic clock; 0 = did not happen.
pub const TransferTiming = extern struct {
    dns_start: u64 = 0,
    dns_end: u64 = 0,
    connect_start: u64 = 0,
    connect_end: u64 = 0,
    tls_start: u64 = 0,
    request_start: u64 = 0,
    first_byte: u64 = 0,
};

/// A response head. One per block: 1xx informational blocks arrive apart,
/// with `informational` set. BORROWED for the callback.
pub const HttpResponseHead = extern struct {
    status: u16,
    status_message: Str = .{},
    version: HttpVersion = .any,
    headers: HeaderList = .{},
    header_bytes: u64 = 0,
    remote_address: Str = .{},
    connection_reused: bool = false,
    informational: bool = false,
    timing: TransferTiming = .{},
};

/// How a transfer ended. `native_code` keeps the transport's own cause an
/// allowlisted retry needs (docs/lessons/spec-compliance-a-network-error-may-need-a-native-cause.md).
pub const TransferOutcome = enum(u8) { ok, canceled, dns_failed, connect_failed, tls_failed, timed_out, protocol_error, http2_required, too_large, other };

pub const TransferResult = extern struct {
    outcome: TransferOutcome,
    native_code: i32 = 0,
};

/// A transfer's receiver. Every callback runs inside `pollEventLoopPort`,
/// never inside a library call; `end` comes last, exactly once.
pub const TransferClient = extern struct {
    context: ?*anyopaque,
    head: *const fn (context: ?*anyopaque, head: *const HttpResponseHead) callconv(.c) void,
    /// The bytes are BORROWED for the call.
    data: *const fn (context: ?*anyopaque, bytes: Bytes) callconv(.c) void,
    end: *const fn (context: ?*anyopaque, result: *const TransferResult) callconv(.c) void,
};

/// Network options copied by openWebSocket; policy comes from the caller's Browser.
pub const WebSocketNetworkOptions = extern struct {
    user_agent: Str = .{},
    verify_peer: bool = true,
    verify_host: bool = true,
    ca_bundle_path: Str = .{},
    has_ca_bundle: bool = false,
    /// The Browser's TLS trust store (kit/curl trust.zig's Store, which its
    /// network context owns): the handshake verifies against its chain,
    /// parsed once for the Browser. BORROWED until releaseWebSocket. Null:
    /// the CA bundle above, or the system's, as curl's CA file.
    trust_store: ?*anyopaque = null,
    proxy_has_credentials: bool = false,
    has_no_proxy: bool = false,
    has_proxy: bool = false,
    proxy_url: Str = .{},
    proxy_username: Str = .{},
    proxy_password: Str = .{},
    no_proxy: Str = .{},
};

/// The handshake request. All strings/headers are BORROWED for openWebSocket.
/// Cookies, Origin and offered protocols are constructed above the transport.
pub const WebSocketRequest = extern struct {
    url: Str,
    headers: HeaderList = .{},
    network: WebSocketNetworkOptions = .{},
};

pub const WebSocketFrameKind = enum(u8) { text, binary, close, ping, pong };
pub const WebSocketError = HttpError || error{ WouldBlock, ConnectionLost };

/// The real transport response, including a failed handshake's Set-Cookie.
/// Header strings remain BORROWED until releaseWebSocket.
pub const WebSocketHandshake = extern struct {
    head: HttpResponseHead,
    /// The transport verified its handshake (including h1's Accept key).
    verified: bool,
};

/// One chunk of one RFC6455 frame. Bytes refer to the caller's receive buffer.
pub const WebSocketChunk = extern struct {
    bytes: Bytes,
    kind: WebSocketFrameKind,
    bytes_left: u64,
    more_fragments: bool,
};

/// A request the host makes for itself (hostRequestBlocking): never a web
/// fetch - no Browser, no cookies, no CORS, no cache; redirects are not
/// followed.
pub const HostRequest = struct {
    method: []const u8 = "GET",
    url: []const u8,
    /// In order, as sent. BORROWED.
    headers: []const Header = &.{},
    /// BORROWED; empty: none.
    body: []const u8 = "",
    connect_timeout_ms: u32 = 10_000,
    /// The whole exchange, the connection included.
    total_timeout_ms: u32 = 30_000,
};

pub const HostRequestError = error{ OutOfMemory, DnsFailed, ConnectFailed, TlsFailed, TimedOut, NetworkError };

/// Make `request` and wait for its answer, on the calling thread: the
/// response's status (its body is dropped). The host's own requests - the
/// CLI's opt-in crash reports (GitHub #129) - through the platform's
/// network and its system trust store, separate from a Browser's fetch
/// (`startTransfer`, which recipe step 2 brings and which may absorb it).
/// Any thread.
pub inline fn hostRequestBlocking(allocator: std.mem.Allocator, request: *const HostRequest) HostRequestError!u16 {
    return impl.hostRequestBlocking(allocator, request);
}

/// One per event loop (the Browser's, each worker's), OWNED by it, bound to
/// the Browser's network context. The agent's thread.
pub inline fn createEventLoopPort(allocator: std.mem.Allocator, browser: *BrowserPlatform) Error!*EventLoopPort {
    return impl.createEventLoopPort(allocator, browser);
}

/// Cancel what still runs, with no callbacks, and free the port.
pub inline fn destroyEventLoopPort(port: *EventLoopPort) void {
    return impl.destroyEventLoopPort(port);
}

/// One non-blocking step; every transfer and WebSocket callback runs inside
/// it. True if anything ran.
pub inline fn pollEventLoopPort(port: *EventLoopPort) bool {
    return impl.pollEventLoopPort(port);
}

/// Block until a socket is ready, `deadline` (the next timer) passes or
/// `wakeEventLoopPort` is called: the HTML 8.1.7.3 processing model's wait.
pub inline fn waitEventLoopPort(port: *EventLoopPort, deadline: ?Instant) void {
    return impl.waitEventLoopPort(port, deadline);
}

/// End a wait. ANY thread: runtime.TaskSink calls it on every post.
pub inline fn wakeEventLoopPort(port: *EventLoopPort) void {
    return impl.wakeEventLoopPort(port);
}

/// Start a transfer. The request is copied before return; the client hears
/// `head`, `data` and finally `end`, all inside `pollEventLoopPort`.
pub inline fn startTransfer(port: *EventLoopPort, allocator: std.mem.Allocator, request: *const HttpRequest, client: TransferClient) HttpError!*Transfer {
    return impl.startTransfer(port, allocator, request, client);
}

/// Nothing more is heard from the transfer.
pub inline fn cancelTransfer(port: *EventLoopPort, transfer: *Transfer) void {
    return impl.cancelTransfer(port, transfer);
}

/// Receive backpressure.
pub inline fn pauseTransfer(port: *EventLoopPort, transfer: *Transfer) void {
    return impl.pauseTransfer(port, transfer);
}

pub inline fn resumeTransfer(port: *EventLoopPort, transfer: *Transfer) void {
    return impl.resumeTransfer(port, transfer);
}

/// Begin a nonblocking handshake. OWNED until releaseWebSocket, on the
/// requesting agent's thread. The existing owned WebSocket timer drives polling;
/// no callback can outlive the owner. The Browser's CONNECTING gate is above us.
pub inline fn openWebSocket(allocator: std.mem.Allocator, request: *const WebSocketRequest) HttpError!*WebSocket {
    return impl.openWebSocket(allocator, request);
}

/// One nonblocking handshake step; null means pending. A completed response is
/// stable until release, including when verified is false. Cookies are policy
/// above the platform, and must also be processed on a failed handshake.
pub inline fn pollWebSocketHandshake(socket: *WebSocket) HttpError!?WebSocketHandshake {
    return impl.pollWebSocketHandshake(socket);
}

/// Accept part of a frame without waiting. Retry the remainder with the same
/// kind; WouldBlock accepted nothing. This preserves bufferedAmount accounting.
pub inline fn sendWebSocketFrame(socket: *WebSocket, kind: WebSocketFrameKind, bytes: Bytes) WebSocketError!usize {
    return impl.sendWebSocketFrame(socket, kind, bytes);
}

/// Read one chunk without waiting. WouldBlock means no data; ConnectionLost
/// means the transport ended. Frame validation and ping replies are transport work.
pub inline fn receiveWebSocketFrame(socket: *WebSocket, buffer: []u8) WebSocketError!WebSocketChunk {
    return impl.receiveWebSocketFrame(socket, buffer);
}

/// Best-effort closing handshake. Protocol state and close-code validation are
/// above this layer; releaseWebSocket cancels immediately without callbacks.
pub inline fn closeWebSocket(socket: *WebSocket, code: u16, reason: Str) void {
    return impl.closeWebSocket(socket, code, reason);
}

pub inline fn releaseWebSocket(socket: *WebSocket) void {
    return impl.releaseWebSocket(socket);
}

/// How the platform's TLS trust store holds a certificate (systemTrustAnchors).
pub const TrustAnchorKind = enum(u8) {
    /// A trust anchor for TLS server authentication: a root the platform
    /// trusts (macOS: a certificate whose trust settings make it one; Linux:
    /// the distribution's bundle; Windows: the ROOT store).
    trusted = 0,
    /// Never trusted, wherever it appears on a path and whatever else trusts
    /// it (macOS: trust settings that deny it - Keychain Access's "Never
    /// Trust"; Windows: the Disallowed store), as Chrome's trust stores
    /// report a distrusted certificate (net/cert/internal/trust_store_mac.cc
    /// TrustStatus::DISTRUSTED, bssl::CertificateTrust::ForDistrusted).
    denied = 1,
};

/// Where systemTrustAnchors hands each certificate.
pub const TrustAnchorSink = extern struct {
    context: ?*anyopaque,
    /// One certificate, DER. The bytes are BORROWED for the call.
    add: *const fn (context: ?*anyopaque, kind: TrustAnchorKind, der: Bytes) callconv(.c) void,
};

/// The platform's TLS server trust store [system_trust_store]: every
/// certificate it trusts as a root for TLS server authentication and every
/// certificate it denies, each handed to `sink` once, on the calling thread,
/// before this returns, in no particular order. `browser` is the Browser whose
/// connections will verify against them (a platform may keep per-Browser
/// trust, as the testing platform's fake store); null for the host's own
/// requests (hostRequestBlocking). kit/curl's trust store (trust.zig) reads
/// it through the Browser's network context (fetch.network
/// platformTrustSource) once per Browser, at the Browser's first TLS
/// handshake, and builds the Browser's chain from it: the trusted, then the
/// Browser's extra anchors, minus every denied certificate. Chrome's shape: a platform trust
/// store beside its root store, whose distrust wins
/// (net/cert/internal/system_trust_store.cc; bssl TrustStoreCollection).
/// Any thread; may block on the OS (macOS reads its trust settings domains
/// through Security.framework; Linux reads a bundle file). Where the
/// capability is unsupported (iOS; -Dplatform-without=system_trust_store)
/// nothing is handed: a Browser's connections trust its extra anchors alone.
pub inline fn systemTrustAnchors(allocator: std.mem.Allocator, browser: ?*BrowserPlatform, sink: TrustAnchorSink) void {
    if (comptime capabilities.system_trust_store == .unsupported) return;
    return impl.systemTrustAnchors(allocator, browser, sink);
}

// ============================================================================
// 6.8 Crypto primitives (decision 11)
// ============================================================================
//
// WebCrypto's spec steps stay above the protocol; these are primitives over
// raw key material, synchronous, any thread. Crane maps CryptoError to the
// spec's OperationError / DataError at its edge, identically everywhere.

pub const CryptoError = error{ OutOfMemory, InvalidKey, OperationFailed, NotSupported };

pub const HashAlgorithm = enum(u8) { sha1, sha256, sha384, sha512 };
pub const EcCurve = enum(u8) { p256, p384, p521 };
pub const OkpCurve = enum(u8) { ed25519, x25519 };
pub const AesModeKind = enum(u8) { cbc, ctr, gcm, kw };

/// An AES mode and its parameters; fields a mode does not use are ignored.
pub const AesMode = extern struct {
    kind: AesModeKind,
    /// CBC and GCM.
    iv: Bytes = .{},
    /// CTR: the counter block and how many of its rightmost bits count.
    counter: Bytes = .{},
    counter_length: u32 = 0,
    /// GCM.
    additional_data: Bytes = .{},
    tag_bits: u32 = 128,
};

pub const RsaPaddingKind = enum(u8) { pkcs1v15, pss };

pub const RsaPadding = extern struct {
    kind: RsaPaddingKind,
    /// PSS only.
    salt_length: u32 = 0,
};

/// SHA-1, SHA-256/384/512 of `message`, OWNED.
pub inline fn digest(allocator: std.mem.Allocator, hash: HashAlgorithm, message: Bytes) CryptoError![]u8 {
    return impl.digest(allocator, hash, message);
}

pub inline fn hmacSign(allocator: std.mem.Allocator, hash: HashAlgorithm, key: Bytes, message: Bytes) CryptoError![]u8 {
    return impl.hmacSign(allocator, hash, key, message);
}

/// Constant-time comparison of the recomputed MAC.
pub inline fn hmacVerify(hash: HashAlgorithm, key: Bytes, signature: Bytes, message: Bytes) bool {
    return impl.hmacVerify(hash, key, signature, message);
}

/// HKDF-Extract-and-Expand to `bits` bits, OWNED.
pub inline fn hkdf(allocator: std.mem.Allocator, hash: HashAlgorithm, key: Bytes, salt: Bytes, info: Bytes, bits: u32) CryptoError![]u8 {
    return impl.hkdf(allocator, hash, key, salt, info, bits);
}

pub inline fn pbkdf2(allocator: std.mem.Allocator, hash: HashAlgorithm, password: Bytes, salt: Bytes, iterations: u32, bits: u32) CryptoError![]u8 {
    return impl.pbkdf2(allocator, hash, password, salt, iterations, bits);
}

pub inline fn aesEncrypt(allocator: std.mem.Allocator, mode: *const AesMode, key: Bytes, input: Bytes) CryptoError![]u8 {
    return impl.aesEncrypt(allocator, mode, key, input);
}

pub inline fn aesDecrypt(allocator: std.mem.Allocator, mode: *const AesMode, key: Bytes, input: Bytes) CryptoError![]u8 {
    return impl.aesDecrypt(allocator, mode, key, input);
}

/// A new private scalar, OWNED; entropy from `fillRandom`.
pub inline fn ecGenerate(allocator: std.mem.Allocator, curve: EcCurve) CryptoError![]u8 {
    return impl.ecGenerate(allocator, curve);
}

/// The uncompressed public point of a private scalar, OWNED.
pub inline fn ecPublicKey(allocator: std.mem.Allocator, curve: EcCurve, private: Bytes) CryptoError![]u8 {
    return impl.ecPublicKey(allocator, curve, private);
}

/// A point checked on the curve, returned uncompressed, OWNED.
pub inline fn ecValidatePublic(allocator: std.mem.Allocator, curve: EcCurve, point: Bytes) CryptoError![]u8 {
    return impl.ecValidatePublic(allocator, curve, point);
}

/// An IEEE P1363 signature, OWNED.
pub inline fn ecdsaSign(allocator: std.mem.Allocator, curve: EcCurve, hash: HashAlgorithm, private: Bytes, message: Bytes) CryptoError![]u8 {
    return impl.ecdsaSign(allocator, curve, hash, private, message);
}

pub inline fn ecdsaVerify(curve: EcCurve, hash: HashAlgorithm, public: Bytes, signature: Bytes, message: Bytes) CryptoError!bool {
    return impl.ecdsaVerify(curve, hash, public, signature, message);
}

/// The shared secret, truncated to `bits` when given, OWNED.
pub inline fn ecdhDerive(allocator: std.mem.Allocator, curve: EcCurve, private: Bytes, peer_public: Bytes, bits: ?u32) CryptoError![]u8 {
    return impl.ecdhDerive(allocator, curve, private, peer_public, bits);
}

/// The 32-byte public key of a 32-byte private key, OWNED.
pub inline fn okpPublicKey(allocator: std.mem.Allocator, curve: OkpCurve, private: Bytes) CryptoError![]u8 {
    return impl.okpPublicKey(allocator, curve, private);
}

pub inline fn ed25519Sign(allocator: std.mem.Allocator, private: Bytes, message: Bytes) CryptoError![]u8 {
    return impl.ed25519Sign(allocator, private, message);
}

pub inline fn ed25519Verify(public: Bytes, signature: Bytes, message: Bytes) CryptoError!bool {
    return impl.ed25519Verify(public, signature, message);
}

pub inline fn x25519Derive(allocator: std.mem.Allocator, private: Bytes, peer_public: Bytes) CryptoError![]u8 {
    return impl.x25519Derive(allocator, private, peer_public);
}

/// A PKCS#1 private key DER of `bits` bits, OWNED.
pub inline fn rsaGenerate(allocator: std.mem.Allocator, bits: u32, exponent: Bytes) CryptoError![]u8 {
    return impl.rsaGenerate(allocator, bits, exponent);
}

/// The PKCS#1 public key DER of a private key DER, OWNED.
pub inline fn rsaPublicKey(allocator: std.mem.Allocator, private_der: Bytes) CryptoError![]u8 {
    return impl.rsaPublicKey(allocator, private_der);
}

pub inline fn rsaSign(allocator: std.mem.Allocator, padding: RsaPadding, hash: HashAlgorithm, private_der: Bytes, message: Bytes) CryptoError![]u8 {
    return impl.rsaSign(allocator, padding, hash, private_der, message);
}

pub inline fn rsaVerify(padding: RsaPadding, hash: HashAlgorithm, public_der: Bytes, signature: Bytes, message: Bytes) CryptoError!bool {
    return impl.rsaVerify(padding, hash, public_der, signature, message);
}

/// RSA-OAEP.
pub inline fn rsaEncrypt(allocator: std.mem.Allocator, hash: HashAlgorithm, label: Bytes, key_der: Bytes, input: Bytes) CryptoError![]u8 {
    return impl.rsaEncrypt(allocator, hash, label, key_der, input);
}

pub inline fn rsaDecrypt(allocator: std.mem.Allocator, hash: HashAlgorithm, label: Bytes, key_der: Bytes, input: Bytes) CryptoError![]u8 {
    return impl.rsaDecrypt(allocator, hash, label, key_der, input);
}

// ============================================================================
// 6.9 Layout (decision 14) [layout]
// ============================================================================
//
// Crane does not lay out (D3): a rendering host plugs in here, and every box a
// geometry member reports is a READ on it. With no `layout` capability the
// answer is no layout box anywhere. A layout implementation reads Crane's tree
// and computed values through the `LayoutSource` Crane hands it once per
// Browser (`setLayoutSource`, below): a pull interface, read during the 6.9
// call that needs it, so a missed notification cannot leave a stale layout
// (tmp/plans/geo-design.md section 2.1; GitHub #511).

/// A per-Browser node id Crane assigns; no Instance pointer crosses. It names
/// one node for that node's life only: Crane packs the node's slot and its
/// slab generation, so an id kept past its node's end resolves to nothing,
/// never to a node a reissued slot holds (geo-design 2.2). 0 is none. A
/// pseudo-element's box (::before, ::after, ::marker) has an id of its own,
/// derived from its originating element's.
pub const LayoutNode = extern struct {
    id: u64,

    pub const none: LayoutNode = .{ .id = 0 };
};

pub const Point = extern struct {
    x: f64 = 0,
    y: f64 = 0,
};

pub const Rect = extern struct {
    x: f64 = 0,
    y: f64 = 0,
    width: f64 = 0,
    height: f64 = 0,
};

/// A box's CSSOM View metrics (offset*, client*, scroll*).
pub const BoxMetrics = extern struct {
    offset: Rect,
    /// 0: offsetParent is null.
    offset_parent: LayoutNode,
    client: Rect,
    scroll_width: f64,
    scroll_height: f64,
    /// What CSSOM View's scrolling-box and offsetParent steps ask of the box
    /// (geo-design 2.4).
    flags: BoxFlags = .{},
    /// The scroll range of a scroll container: scrollLeft and scrollTop are
    /// clamped to [0, max] (CSS Overflow 3 3.1); 0 for any other box.
    scroll_left_max: f64 = 0,
    scroll_top_max: f64 = 0,
};

pub const BoxFlags = packed struct(u32) {
    /// The box is a scroll container (CSS Overflow 3 3.1: overflow hidden,
    /// scroll or auto).
    scroll_container: bool = false,
    /// position: fixed (CSSOM View offsetParent step 1).
    fixed_position: bool = false,
    /// A transform applies (CSS Transforms 1 section 3).
    transformed: bool = false,
    /// A non-replaced inline box (CSS 2 9.2.2: an inline box, not an atomic
    /// inline): CSSOM View's client* read zero for it, and Resize Observer
    /// gives it an empty content rect and no observations (Resize Observer
    /// 1 section 3.1).
    inline_box: bool = false,
    _: u28 = 0,
};

/// What a LayoutNode names (LayoutSource.kind): a node of the flat tree, or
/// a box generated from a pseudo-element of an element (CSS Pseudo 4).
/// `none`: a node that generates no box whatever its style (a comment, a
/// processing instruction, a doctype), or an id that names nothing now.
pub const LayoutNodeKind = enum(u8) { none = 0, document = 1, element = 2, text = 3, before = 4, after = 5, marker = 6 };

/// An element's namespace, for HTML's rendering section (LayoutSource.name).
pub const LayoutNamespace = enum(u8) { other = 0, html = 1, svg = 2, mathml = 3 };

/// A computed size, margin, padding or inset (CSS Values 4 <length-percentage>,
/// CSS Sizing 3's keywords): `.length` is `px + percent% of the basis` - a
/// length has no percentage, a percentage no px, a computed calc() both, and
/// `has_percent` says whether the value depends on its basis at all (a
/// calc(10px + 0%) does: CSS 2 10.5 treats it as a percentage).
pub const LayoutLength = extern struct {
    kind: Kind = .auto,
    has_percent: bool = false,
    px: f64 = 0,
    percent: f64 = 0,

    pub const Kind = enum(u8) { auto = 0, none = 1, length = 2, min_content = 3, max_content = 4, fit_content = 5, stretch = 6 };

    pub fn fixed(px: f64) LayoutLength {
        return .{ .kind = .length, .px = px };
    }

    pub fn percentage(percent: f64) LayoutLength {
        return .{ .kind = .length, .has_percent = true, .percent = percent };
    }
};

/// The computed `display` (CSS Display 4 section 2): its box type, outer
/// and inner display types and list-item flag, and for a layout-internal box
/// which one.
pub const LayoutDisplay = extern struct {
    box: Box = .normal,
    outer: Outer = .inline_,
    inner: Inner = .flow,
    list_item: bool = false,
    internal: Internal = .table_row_group,

    pub const Box = enum(u8) { normal = 0, none = 1, contents = 2, internal = 3 };
    pub const Outer = enum(u8) { block = 0, inline_ = 1, run_in = 2 };
    pub const Inner = enum(u8) { flow = 0, flow_root = 1, table = 2, flex = 3, grid = 4, ruby = 5, math = 6 };
    pub const Internal = enum(u8) {
        table_row_group = 0,
        table_header_group = 1,
        table_footer_group = 2,
        table_row = 3,
        table_cell = 4,
        table_column_group = 5,
        table_column = 6,
        table_caption = 7,
        ruby_base = 8,
        ruby_text = 9,
        ruby_base_container = 10,
        ruby_text_container = 11,
    };
};

/// The first available font's generic family, or `none` when the first
/// family is a named one (LayoutStyle.font_family).
pub const LayoutGenericFamily = enum(u8) { none = 0, serif = 1, sans_serif = 2, monospace = 3, cursive = 4, fantasy = 5, system_ui = 6, math = 7, emoji = 8, ui_serif = 9, ui_sans_serif = 10, ui_monospace = 11, ui_rounded = 12, fangsong = 13 };

/// `line-height` computed: normal, a number (times font-size), or a length.
pub const LayoutLineHeight = extern struct {
    kind: Kind = .normal,
    value: f64 = 0,

    pub const Kind = enum(u8) { normal = 0, number = 1, length = 2 };
};

/// `vertical-align` computed (CSS 2 10.8.1; CSS Inline 3 4).
pub const LayoutVerticalAlign = extern struct {
    kind: Kind = .baseline,
    length: LayoutLength = .{},

    pub const Kind = enum(u8) { baseline = 0, sub = 1, super = 2, text_top = 3, text_bottom = 4, middle = 5, top = 6, bottom = 7, length = 8 };
};

/// CSS's computed values of one box, typed, as a layout implementation reads
/// them (LayoutSource.style). Versioned and sized so it can grow without
/// breaking a C caller: Crane fills the fields up to `size`, and later
/// phases add fields at the end (flex and grid, transforms). Absolute
/// lengths are CSS px; percentages stay percentages.
pub const LayoutStyle = extern struct {
    version: u32 = current_version,
    size: u32 = @sizeOf(LayoutStyle),
    display: LayoutDisplay = .{},
    position: Position = .static,
    float: Float = .none,
    clear: Clear = .none,
    box_sizing: BoxSizing = .content_box,
    width: LayoutLength = .{},
    height: LayoutLength = .{},
    min_width: LayoutLength = .{},
    min_height: LayoutLength = .{},
    max_width: LayoutLength = .{ .kind = .none },
    max_height: LayoutLength = .{ .kind = .none },
    /// Physical sides: top, right, bottom, left.
    margin: [4]LayoutLength = @splat(LayoutLength.fixed(0)),
    padding: [4]LayoutLength = @splat(LayoutLength.fixed(0)),
    inset: [4]LayoutLength = @splat(LayoutLength{}),
    /// Used border widths: 0 where the side's style is none or hidden
    /// (Backgrounds 3 3.3).
    border: [4]f64 = @splat(0),
    overflow_x: Overflow = .visible,
    overflow_y: Overflow = .visible,
    visibility: BoxVisibility = .visible,
    pointer_events_none: bool = false,
    z_index_auto: bool = true,
    z_index: i32 = 0,
    opacity: f32 = 1,
    font_size: f64 = 16,
    line_height: LayoutLineHeight = .{},
    /// The first generic family in the `font-family` list (`none`: the list
    /// names none - the user agent's default font then).
    font_generic: LayoutGenericFamily = .none,
    /// The list's named families before its first generic one, ASCII-
    /// lowercased and comma-separated (truncated to the buffer): which of
    /// them is available is the renderer's to decide.
    font_family: [64]u8 = @splat(0),
    font_family_len: u8 = 0,
    font_italic: bool = false,
    font_weight: f32 = 400,
    /// Used: `normal` is 0.
    letter_spacing: f64 = 0,
    word_spacing: f64 = 0,
    text_indent: LayoutLength = LayoutLength.fixed(0),
    text_align: TextAlign = .start,
    text_transform: TextTransform = .none,
    white_space_collapse: WhiteSpaceCollapse = .collapse,
    text_wrap_mode: TextWrapMode = .wrap,
    word_break: WordBreak = .normal,
    overflow_wrap: OverflowWrap = .normal,
    direction: Direction = .ltr,
    writing_mode: WritingMode = .horizontal_tb,
    vertical_align: LayoutVerticalAlign = .{},
    list_style_position: ListStylePosition = .outside,
    /// `aspect-ratio`: `auto` (a replaced element's natural ratio) and/or a
    /// ratio; 0 is none.
    aspect_ratio_auto: bool = true,
    aspect_ratio: f64 = 0,
    /// `content-visibility: hidden` skips its contents (CSS Contain 2 4).
    content_visibility_hidden: bool = false,
    /// `margin-trim` (CSS Box 4 3.3): a block container truncates its first
    /// block-level child's block-start margin, its last one's block-end
    /// margin, and the margins collapsed with them.
    margin_trim_block_start: bool = false,
    margin_trim_block_end: bool = false,
    /// Size containment (CSS Contain 2 3.2, 3.3: `contain: size` or
    /// `strict`, `inline-size`, or `content-visibility: hidden`): the box is
    /// sized as if it had no contents, then by `contain-intrinsic-size`.
    size_containment: SizeContainment = .none,
    /// `contain-intrinsic-width` and `-height` (CSS Sizing 4 5.1) in px; a
    /// negative value is `none`. `auto <length>` gives its length (no
    /// last-remembered size is kept here).
    contain_intrinsic_width: f64 = -1,
    contain_intrinsic_height: f64 = -1,
    /// The box keeps one line when it has no in-flow content: an editing
    /// host (HTML's contenteditable), so a caret has a line to sit on -
    /// Blink's LayoutBlock::HasLineIfEmpty, Gecko's and WebKit's editable
    /// blocks alike.
    line_if_empty: bool = false,
    /// A select with `appearance: base-select` (HTML's customizable select):
    /// not a replaced box but its own children's; `picker_open` while it
    /// matches :open (its picker shows its options).
    base_select: bool = false,
    picker_open: bool = false,

    pub const current_version: u32 = 1;

    pub const SizeContainment = enum(u8) { none = 0, inline_size = 1, size = 2 };

    pub const Position = enum(u8) { static = 0, relative = 1, absolute = 2, fixed = 3, sticky = 4 };
    pub const Float = enum(u8) { none = 0, left = 1, right = 2 };
    pub const Clear = enum(u8) { none = 0, left = 1, right = 2, both = 3 };
    pub const BoxSizing = enum(u8) { content_box = 0, border_box = 1 };
    pub const Overflow = enum(u8) { visible = 0, hidden = 1, clip = 2, scroll = 3, auto = 4 };
    pub const BoxVisibility = enum(u8) { visible = 0, hidden = 1, collapse = 2 };
    pub const TextAlign = enum(u8) { start = 0, end = 1, left = 2, right = 3, center = 4, justify = 5, match_parent = 6 };
    pub const TextTransform = enum(u8) { none = 0, uppercase = 1, lowercase = 2, capitalize = 3 };
    pub const WhiteSpaceCollapse = enum(u8) { collapse = 0, preserve = 1, preserve_breaks = 2, preserve_spaces = 3, break_spaces = 4, discard = 5 };
    pub const TextWrapMode = enum(u8) { wrap = 0, nowrap = 1 };
    pub const WordBreak = enum(u8) { normal = 0, break_all = 1, keep_all = 2, break_word = 3 };
    pub const OverflowWrap = enum(u8) { normal = 0, break_word = 1, anywhere = 2 };
    pub const Direction = enum(u8) { ltr = 0, rtl = 1 };
    pub const WritingMode = enum(u8) { horizontal_tb = 0, vertical_rl = 1, vertical_lr = 2, sideways_rl = 3, sideways_lr = 4 };
    pub const ListStylePosition = enum(u8) { outside = 0, inside = 1 };

    /// The named families, comma-separated (empty when the list starts
    /// with a generic family).
    pub fn family(self: *const LayoutStyle) []const u8 {
        return self.font_family[0..self.font_family_len];
    }
};

/// A replaced element's natural dimensions (CSS Images 3 5.1): a decoded
/// image's, a video's; each may be missing. `ratio` 0: none.
pub const NaturalSize = extern struct {
    has_width: bool = false,
    has_height: bool = false,
    width: f64 = 0,
    height: f64 = 0,
    ratio: f64 = 0,
    /// An object element that represents its nested content (its fallback):
    /// an ordinary element whose children are laid out, not a replaced box
    /// (HTML 15.4.1).
    nested_content: bool = false,
};

pub const QuirksMode = enum(u8) { no_quirks = 0, quirks = 1, limited_quirks = 2 };

pub const Size = extern struct {
    width: f64 = 0,
    height: f64 = 0,
};

/// How a layout implementation reads Crane's tree and computed values
/// (geo-design 2.1, the platform-protocol section 13 item 5 question): a
/// pull interface Crane gives the platform once per Browser
/// (`setLayoutSource`), valid on the Browser's agent thread during any 6.9
/// call. A read runs no script, mutates nothing and fires no event, so a 6.9
/// call is re-entrancy-free. Every `Str` a read answers is BORROWED until the
/// next read: a reader copies what it keeps. Crane answers what CSS computed,
/// never what a renderer decides.
pub const LayoutSource = extern struct {
    context: ?*anyopaque = null,
    /// The FLAT tree's children of `node` (DOM 4.2.2.3, CSS Scoping 3:
    /// slots assigned, a host's shadow root in) in order, with the boxes an
    /// element's pseudo-elements generate (::marker, ::before first, ::after
    /// last): the count, of which the first `capacity` are written to `out`.
    /// A caller whose buffer was short asks again with a larger one. The
    /// document's children: its root element (and the nodes beside it).
    children: *const fn (context: ?*anyopaque, node: LayoutNode, out: [*]LayoutNode, capacity: u32) callconv(.c) u32,
    kind: *const fn (context: ?*anyopaque, node: LayoutNode) callconv(.c) LayoutNodeKind,
    /// A Text node's data; a ::before or ::after box's generated text
    /// (`content` strings); a ::marker's text. Empty otherwise.
    text: *const fn (context: ?*anyopaque, node: LayoutNode) callconv(.c) Str,
    /// An element's local name, and its namespace in `namespace`.
    name: *const fn (context: ?*anyopaque, node: LayoutNode, namespace: *LayoutNamespace) callconv(.c) Str,
    /// An element's attribute `name` (no namespace): its value, `present`
    /// false when it has none.
    attribute: *const fn (context: ?*anyopaque, node: LayoutNode, name: Str, present: *bool) callconv(.c) Str,
    /// The computed style of an element or a pseudo-element's box into
    /// `out` (whose `version` and `size` the caller set): false when it has
    /// none (not connected, not in the flat tree, inside display: none).
    style: *const fn (context: ?*anyopaque, node: LayoutNode, out: *LayoutStyle) callconv(.c) bool,
    /// A replaced element's natural size: an image's decoded dimensions.
    naturalSize: *const fn (context: ?*anyopaque, node: LayoutNode) callconv(.c) NaturalSize,
    /// The document's viewport in CSS px - innerWidth and innerHeight as
    /// Crane holds them (a host's emulation override included): the initial
    /// containing block's size (CSS 2 10.1).
    viewportSize: *const fn (context: ?*anyopaque, document: LayoutNode) callconv(.c) Size,
    /// The document's mode (DOM: no-quirks, quirks, limited-quirks), which
    /// HTML's rendering section and CSSOM View's viewport steps read.
    quirksMode: *const fn (context: ?*anyopaque, document: LayoutNode) callconv(.c) QuirksMode,
    /// The document's layout input revision (geo-design 3), into `out`:
    /// what moved since a layout read it. A renderer that lays out the whole
    /// document reads any move as "lay out again"; one that lays out
    /// incrementally reads `document`'s move so and lays out only what the
    /// reports since name (`invalidateLayout`) when `tree` alone moved.
    revision: *const fn (context: ?*anyopaque, document: LayoutNode, out: *LayoutRevision) callconv(.c) void,
    /// The flat-tree parent of `node` (DOM 4.2.2.3, CSS Scoping 3): a slotted
    /// node's slot, a shadow root's top elements' host, a pseudo-element
    /// box's element, the root element's document; `.none` for a node in no
    /// flat tree (a light child of a shadow host that no slot takes, a node
    /// of a detached tree's root) and for the document.
    parent: *const fn (context: ?*anyopaque, node: LayoutNode) callconv(.c) LayoutNode,
    /// A layout pass of `document` begins (GitHub #586): every read until
    /// the matching `endPass` is one extent in which nothing runs script or
    /// changes the tree, so the source may serve them from inputs it
    /// prepares once - Crane reads the pass's computed styles through one
    /// style reader (dom.layout_source), as a browser lays out from the
    /// styles its last style recalc left. A renderer calls it only when it
    /// lays out - never for a read its kept layout answers - before the
    /// pass's first read, and `endPass` after its last, once per beginPass,
    /// nested only by a pass of another document. Optional: a source sets
    /// both or neither; a renderer calls neither when null.
    beginPass: ?*const fn (context: ?*anyopaque, document: LayoutNode) callconv(.c) void = null,
    /// The pass `beginPass` began ends: the source drops what it prepared.
    endPass: ?*const fn (context: ?*anyopaque, document: LayoutNode) callconv(.c) void = null,
    /// Whether any value a layout reads of `node` - what `style` answers
    /// for it, which pseudo-element boxes `children` lists for it, what
    /// `style` and `text` answer for those - may differ from what this
    /// source last answered for it (GitHub #637). False only when none can:
    /// a change resolved to values no box reads, such as a colour. The source
    /// resolves the node's style first when it is stale, and those of its
    /// pseudo-elements it answered before; anything it cannot tell answers
    /// true. A renderer that keeps boxes asks it before reading a reported
    /// node again in full. Optional: a renderer reads in full when null.
    styleChanged: ?*const fn (context: ?*anyopaque, node: LayoutNode) callconv(.c) bool = null,
};

/// A document's layout input revision, in two parts (LayoutSource.revision;
/// geo-design 3 and 6 item 5, GitHub #547).
pub const LayoutRevision = extern struct {
    /// The DOM tree version: every mutation of the document moves it, and
    /// while the document is laid out Crane reports each one as it happens
    /// (`invalidateLayout`: the node whose children, data or attributes
    /// changed). A move with no report since means a change went unreported:
    /// lay out the whole document.
    tree: u64 = 0,
    /// Every other input that may change any box, as one number: the
    /// document's style sheets and media, the style changes the style engine
    /// could not narrow to elements, the slots it could not, its environment
    /// and its viewport. A move of it lays out the whole document; nothing
    /// reports it per node. A style change narrowed to elements moves
    /// neither part: each element is reported (`.style`, `.inherited`).
    document: u64 = 0,
};

pub const ScrollBehavior = enum(u8) { auto, instant, smooth };

/// The viewport: CSSOM View and media queries.
pub const Viewport = extern struct {
    width: f64,
    height: f64,
    device_pixel_ratio: f64,
    visual: Rect,
};

/// CSS Env 1 section 2, VirtualKeyboard's keyboard inset variables and
/// Window Controls Overlay's title bar variables. CSS pixels except
/// preferred_text_scale, a unitless multiplier. No DOM or CSS module
/// crosses this seam.
pub const CssEnvironmentVariable = enum(u8) {
    safe_area_inset_top,
    safe_area_inset_right,
    safe_area_inset_bottom,
    safe_area_inset_left,
    safe_area_max_inset_top,
    safe_area_max_inset_right,
    safe_area_max_inset_bottom,
    safe_area_max_inset_left,
    keyboard_inset_top,
    keyboard_inset_right,
    keyboard_inset_bottom,
    keyboard_inset_left,
    keyboard_inset_width,
    keyboard_inset_height,
    titlebar_area_x,
    titlebar_area_y,
    titlebar_area_width,
    titlebar_area_height,
    viewport_segment_width,
    viewport_segment_height,
    viewport_segment_top,
    viewport_segment_right,
    viewport_segment_bottom,
    viewport_segment_left,
    preferred_text_scale,
};

/// Allocation-free host value; null means undefined and selects env()'s
/// fallback. x/y index viewport segments horizontally/vertically; ignored
/// for scalars. Hosts supply finite values and bump cssEnvironmentRevision
/// whenever a value changes. Available without the layout capability.
/// DOM callers pass the document's tab - its realm's (runtime.TabScope:
/// recipes step 7's document -> TabId mapping), 0 for a realm of no tab;
/// built-in platforms answer per Browser, ignoring tab.
pub inline fn cssEnvironmentVariable(browser: *BrowserPlatform, tab: TabId, variable: CssEnvironmentVariable, x: u32, y: u32) ?f64 {
    return impl.cssEnvironmentVariable(browser, tab, variable, x, y);
}

/// Changes to any CSS environment value advance this revision. The style
/// engine compares it on reads and invalidates its cached computed styles.
/// Immutable headless defaults have revision 0. Allocation-free; no layout
/// capability required. TabId has the same scope as cssEnvironmentVariable.
pub inline fn cssEnvironmentRevision(browser: *BrowserPlatform, tab: TabId) u64 {
    return impl.cssEnvironmentRevision(browser, tab);
}

/// What Crane reports changed of a node while its document is laid out
/// (`invalidateLayout`; GitHub #547). A renderer that keeps a box tree marks
/// what the report reaches; one that does not lays out again.
pub const InvalidationReason = enum(u8) {
    /// The node's flat-tree children changed: one moved, a slot's
    /// assignment, a shadow root attached, an adoption.
    tree,
    /// The element's computed style, or its pseudo-elements', may have
    /// changed (a style invalidation reached it, or a dynamic state of its
    /// own): read it again.
    style,
    /// One of the element's attributes changed, or something read of it
    /// that is not its style: an image's natural size, what an object
    /// represents.
    attribute,
    /// The Text node's data changed.
    text,
    /// The element's style changed in a value its children inherit or
    /// read: read each child's style again (a child whose own style did not
    /// change keeps it).
    inherited,
    /// `child` was inserted into the node (DOM insert; GitHub #584). A
    /// renderer may read it as `.tree` on the node.
    inserted,
    /// `child` was removed from the node (DOM remove). A renderer may read
    /// it as `.tree` on the node. Reports are read lazily: by the read,
    /// `child` may be freed and its id name nothing (LayoutNode's
    /// generation), so a renderer that keeps boxes finds the removed node's
    /// by the id it kept, never through the source.
    removed,
};

/// The node's box metrics; null: no layout box (offsetWidth 0, offsetParent
/// null, ...).
pub inline fn layoutBox(browser: *BrowserPlatform, document: LayoutNode, node: LayoutNode) ?BoxMetrics {
    comptime gate(.layout, "layoutBox");
    return impl.layoutBox(browser, document, node);
}

/// getClientRects (CSSOM View 6): the border box of each of the node's box
/// fragments, in content order, in viewport coordinates (CSS px), OWNED;
/// empty with no box.
pub inline fn clientRects(browser: *BrowserPlatform, document: LayoutNode, node: LayoutNode, allocator: std.mem.Allocator) Error![]Rect {
    comptime gate(.layout, "clientRects");
    return impl.clientRects(browser, document, node, allocator);
}

/// scrollTop/Left; the viewport's when `node` is the document.
pub inline fn scrollPosition(browser: *BrowserPlatform, document: LayoutNode, node: LayoutNode) Point {
    comptime gate(.layout, "scrollPosition");
    return impl.scrollPosition(browser, document, node);
}

pub inline fn setScrollPosition(browser: *BrowserPlatform, document: LayoutNode, node: LayoutNode, point: Point, behavior: ScrollBehavior) void {
    comptime gate(.layout, "setScrollPosition");
    return impl.setScrollPosition(browser, document, node, point, behavior);
}

/// elementsFromPoint (CSSOM View 5): the elements whose boxes are at `point`
/// (viewport coordinates, CSS px), topmost first in painting order, OWNED; a
/// hit on a text run or a pseudo-element's box answers its element. Empty
/// with no layout, and for a point outside the viewport.
pub inline fn hitTest(browser: *BrowserPlatform, document: LayoutNode, point: Point, allocator: std.mem.Allocator) Error![]LayoutNode {
    comptime gate(.layout, "hitTest");
    return impl.hitTest(browser, document, point, allocator);
}

/// HTML's "being rendered"; false with no layout.
pub inline fn isRendered(browser: *BrowserPlatform, document: LayoutNode, node: LayoutNode) bool {
    comptime gate(.layout, "isRendered");
    return impl.isRendered(browser, document, node);
}

/// innerText's rendered text, OWNED; null: Crane uses the not-rendered steps.
pub inline fn renderedText(browser: *BrowserPlatform, document: LayoutNode, node: LayoutNode, allocator: std.mem.Allocator) Error!?[]u8 {
    comptime gate(.layout, "renderedText");
    return impl.renderedText(browser, document, node, allocator);
}

pub inline fn viewport(browser: *BrowserPlatform, tab: TabId) Viewport {
    comptime gate(.layout, "viewport");
    return impl.viewport(browser, tab);
}

/// Crane reports a change; the implementation lays out lazily. `child`:
/// for `.inserted` and `.removed`, the node inserted into or removed from
/// `node`, `.none` when it makes no box (neither an element nor a Text
/// node); `.none` for every other reason.
pub inline fn invalidateLayout(browser: *BrowserPlatform, document: LayoutNode, node: LayoutNode, reason: InvalidationReason, child: LayoutNode) void {
    comptime gate(.layout, "invalidateLayout");
    return impl.invalidateLayout(browser, document, node, reason, child);
}

/// Before a layout-dependent query that must be current.
pub inline fn forceLayout(browser: *BrowserPlatform, document: LayoutNode) void {
    comptime gate(.layout, "forceLayout");
    return impl.forceLayout(browser, document);
}

/// How the platform's layout reads Crane's tree and computed values, for
/// every document of `browser`: once, as the Browser starts, before any
/// other 6.9 call. The source's context outlives every 6.9 call of the
/// Browser.
pub inline fn setLayoutSource(browser: *BrowserPlatform, source: LayoutSource) void {
    comptime gate(.layout, "setLayoutSource");
    return impl.setLayoutSource(browser, source);
}

/// `document` is gone (its end, the point that ends its style engine): the
/// implementation frees what it keeps for it. Its node ids name nothing
/// after this; a later read about it answers as for a document never laid
/// out.
pub inline fn discardLayout(browser: *BrowserPlatform, document: LayoutNode) void {
    comptime gate(.layout, "discardLayout");
    return impl.discardLayout(browser, document);
}

// ============================================================================
// 6.10 Capabilities offered to pages
// ============================================================================
//
// Every operation below is per Browser, called on the requesting agent's
// thread (section 4), and gated on its capability. Crane draws no prompt,
// dialog or picker: a platform uses the OS's own permission requests and
// native system UI; with no window it drops the Reply and Crane takes the
// spec's unsupported path.

// ---- 6.10.1 Permissions [os_permissions] (section 8) ----

/// A powerful feature's name (Permissions, the registry).
pub const PermissionName = enum(u16) {
    accelerometer,
    ambient_light_sensor,
    background_fetch,
    background_sync,
    bluetooth,
    camera,
    clipboard_read,
    clipboard_write,
    compute_pressure,
    display_capture,
    geolocation,
    gyroscope,
    idle_detection,
    keyboard_lock,
    local_fonts,
    magnetometer,
    microphone,
    midi,
    nfc,
    notifications,
    persistent_storage,
    pointer_lock,
    push,
    screen_wake_lock,
    speaker_selection,
    storage_access,
    top_level_storage_access,
    window_management,
    other,
};

/// A permission descriptor; fields a name does not use are ignored.
pub const PermissionDescriptor = extern struct {
    name: PermissionName,
    /// `other`: the descriptor's name as given.
    other_name: Str = .{},
    /// push: userVisibleOnly.
    user_visible_only: bool = false,
    /// midi: sysex.
    sysex: bool = false,
    /// camera: panTiltZoom.
    pan_tilt_zoom: bool = false,
    /// clipboard-read/-write: allowWithoutSanitization.
    allow_without_sanitization: bool = false,
};

pub const PermissionState = enum(u8) { granted, denied, prompt };

/// Whether the OS governs a descriptor and, if so, its state.
pub const PlatformPermission = extern struct {
    governed: bool,
    state: PermissionState,
};

/// One decision per descriptor asked, in order. BORROWED for `deliver`.
pub const PermissionDecisions = extern struct {
    ptr: [*]const PermissionState,
    len: usize,
};

/// Synchronous. The OS's state for an OS-governed descriptor; the platform's
/// default state otherwise (Permissions 5.1 step 8).
pub inline fn platformPermissionState(browser: *BrowserPlatform, requester: *const Requester, descriptor: *const PermissionDescriptor) PlatformPermission {
    comptime gate(.os_permissions, "platformPermissionState");
    return impl.platformPermissionState(browser, requester, descriptor);
}

/// Permissions 5.2 step 3: the OS access request for a governed descriptor;
/// the platform's policy for an ungoverned one in the prompt state.
pub inline fn requestPermission(browser: *BrowserPlatform, requester: *const Requester, descriptors: []const PermissionDescriptor, reply: Reply(PermissionDecisions)) void {
    comptime gate(.os_permissions, "requestPermission");
    return impl.requestPermission(browser, requester, descriptors, reply);
}

/// A hint that a pending request's realm ended (take a prompt down, stop a
/// camera). The platform still completes the Reply. Any capability.
pub inline fn cancelRequest(browser: *BrowserPlatform, id: RequestId) void {
    return impl.cancelRequest(browser, id);
}

// ---- 6.10.2 Dialogs, printing, console and windows ----

pub const DialogKind = enum(u8) { alert, confirm, prompt, beforeunload };

pub const DialogRequest = extern struct {
    kind: DialogKind,
    message: Str = .{},
    /// prompt's default value.
    default_value: Str = .{},
};

/// The user's answer: `accepted` (OK / leave), and prompt's text.
pub const DialogResult = extern struct {
    accepted: bool,
    text: Str = .{},
};

/// HTML 8.9.1's simple dialogs, asked only when the WebDriver BiDi user
/// prompt handler is "none"; Crane pauses until the Reply (section 4).
pub inline fn runSimpleDialog(browser: *BrowserPlatform, requester: *const Requester, request: *const DialogRequest, reply: Reply(DialogResult)) void {
    comptime gate(.simple_dialogs, "runSimpleDialog");
    return impl.runSimpleDialog(browser, requester, request, reply);
}

/// HTML 8.9.2 printing steps.
pub inline fn printDocument(browser: *BrowserPlatform, requester: *const Requester, reply: Reply(Unit)) void {
    comptime gate(.printing, "printDocument");
    return impl.printDocument(browser, requester, reply);
}

/// window.open's request (HTML 7.2.2.1, "the rules for choosing a navigable").
pub const TraversableRequest = extern struct {
    url: Str,
    features: Str = .{},
    noopener: bool = false,
};

pub const TraversableDecision = enum(u8) { allow, block };

pub const TraversableChangeKind = enum(u8) { created, closed, activated };

pub const TraversableChange = extern struct {
    kind: TraversableChangeKind,
    /// `created`: the opener's tab, 0 if none.
    opener: TabId = 0,
};

/// Popup blocking.
pub inline fn createTopLevelTraversable(browser: *BrowserPlatform, requester: *const Requester, request: *const TraversableRequest) TraversableDecision {
    comptime gate(.windows, "createTopLevelTraversable");
    return impl.createTopLevelTraversable(browser, requester, request);
}

pub inline fn traversableChanged(browser: *BrowserPlatform, tab: TabId, change: *const TraversableChange) void {
    comptime gate(.windows, "traversableChanged");
    return impl.traversableChanged(browser, tab, change);
}

/// outerWidth, screenX (CSSOM View).
pub inline fn windowRect(browser: *BrowserPlatform, tab: TabId) Rect {
    comptime gate(.windows, "windowRect");
    return impl.windowRect(browser, tab);
}

/// moveTo / resizeTo.
pub inline fn requestWindowRect(browser: *BrowserPlatform, tab: TabId, rect: Rect) void {
    comptime gate(.windows, "requestWindowRect");
    return impl.requestWindowRect(browser, tab, rect);
}

pub const ConsoleSourceKind = enum(u8) { tab, worker };

pub const ConsoleSource = extern struct {
    kind: ConsoleSourceKind,
    /// The tab, or the worker's id.
    id: u64,
};

pub const ConsoleLevel = enum(u8) { log, debug, info, warn, @"error" };

/// Console Standard 2.3 Printer. Required (kit default: stderr).
pub inline fn printConsoleMessage(browser: *BrowserPlatform, source: *const ConsoleSource, level: ConsoleLevel, text: Str) void {
    return impl.printConsoleMessage(browser, source, level, text);
}

// ---- 6.10.3 File pickers [file_picker] ----

pub const FilePickerMode = enum(u8) { open, open_multiple, save, directory };

pub const FilePickerOptions = extern struct {
    mode: FilePickerMode,
    /// MIME types and extensions, as the accept attribute lists them.
    accept: StrList = .{},
    /// The capture attribute; empty: none.
    capture: Str = .{},
    suggested_name: Str = .{},
};

pub const PickedFile = extern struct {
    token: FileToken,
    name: Str,
    mime_type: Str = .{},
    size: u64,
    last_modified: WallTime,
    /// A file of a chosen directory: its path from the directory, the
    /// directory's own name first ("photos/2026/a.jpg") - File's
    /// webkitRelativePath. Empty for a file chosen on its own.
    relative_path: Str = .{},
};

/// The files chosen; none: canceled. BORROWED for `deliver`.
pub const PickedFiles = extern struct {
    ptr: [*]const PickedFile,
    len: usize,
};

/// HTML 4.10.5.1.17's File Upload picker, showPicker(), File System Access.
pub inline fn showFilePicker(browser: *BrowserPlatform, requester: *const Requester, options: *const FilePickerOptions, reply: Reply(PickedFiles)) void {
    comptime gate(.file_picker, "showFilePicker");
    return impl.showFilePicker(browser, requester, options, reply);
}

/// Outcome of `readPickedFile`: File API distinguishes a file missing on disk
/// (`NotFoundError`) from one modified since its snapshot or unreadable
/// (`NotReadableError`).
pub const PickedFileReadStatus = enum(u8) { ok, not_found, not_readable };

/// One chunk from `readPickedFile`. `bytes` is BORROWED for `deliver` and empty
/// when `status != .ok` or at EOF.
pub const PickedFileRead = extern struct {
    status: PickedFileReadStatus = .ok,
    bytes: Bytes = .{},
};

/// How `readPickedFile` reads: `snapshot`, only while the file is the one
/// that was chosen - its size and modification time as they were (File API
/// 7.1: a file whose snapshot state changed is NotReadableError) - or
/// `unchecked`, as it now is, whatever its size and time (the uploads and
/// IndexedDB's store: the user's ruling blobsrc2-9, the browser majority). A
/// file that is gone is `.not_found` either way.
pub const PickedFileReadMode = enum(u8) { snapshot, unchecked };

/// A picked file's bytes; files stay where the OS keeps them.
pub inline fn readPickedFile(browser: *BrowserPlatform, file: FileToken, offset: u64, length: u32, mode: PickedFileReadMode, reply: Reply(PickedFileRead)) void {
    comptime gate(.file_picker, "readPickedFile");
    return impl.readPickedFile(browser, file, offset, length, mode, reply);
}

pub inline fn releasePickedFile(browser: *BrowserPlatform, file: FileToken) void {
    comptime gate(.file_picker, "releasePickedFile");
    return impl.releasePickedFile(browser, file);
}

/// A file the HOST chose by its path, with no picker: a remote end's
/// DOM.setFileInputFiles (Blink's FileInputType::SetFilesFromPaths), an
/// automation's "set input files". Answers the PickedFile a picker would -
/// its token read by `readPickedFile` and let go by `releasePickedFile`, and
/// let go at the Browser's end when Crane never does. Dropped when `path`
/// (BORROWED for the call) names no regular file the platform can read.
pub inline fn userFile(browser: *BrowserPlatform, path: Str, reply: Reply(PickedFile)) void {
    comptime gate(.file_picker, "userFile");
    return impl.userFile(browser, path, reply);
}

/// The files of a directory the HOST chose by its path (a remote end's
/// DOM.setFileInputFiles on an input with webkitdirectory: Blink's
/// FileInputType::SetFilesFromDirectory): every regular file under it, at
/// any depth, each with its own token and its `relative_path`. Dropped when
/// `path` (BORROWED for the call) names no directory the platform can list.
pub inline fn userDirectory(browser: *BrowserPlatform, path: Str, reply: Reply(PickedFiles)) void {
    comptime gate(.file_picker, "userDirectory");
    return impl.userDirectory(browser, path, reply);
}

// ---- 6.10.4 Screen and system state (required; defaults allowed) ----

pub const OrientationType = enum(u8) { portrait_primary, portrait_secondary, landscape_primary, landscape_secondary };

/// CSSOM View 2.3 and 4.3; Screen Orientation.
pub const ScreenInfo = extern struct {
    width: i32,
    height: i32,
    avail_width: i32,
    avail_height: i32,
    color_depth: u32,
    pixel_depth: u32,
    device_pixel_ratio: f64,
    orientation: OrientationType,
    orientation_angle: u16,
};

pub const ColorScheme = enum(u8) { light, dark };
pub const ReducedMotion = enum(u8) { no_preference, reduce };
pub const Contrast = enum(u8) { no_preference, more, less, custom };
pub const ReducedTransparency = enum(u8) { no_preference, reduce };

/// Media Queries 5's user preferences (section 12): prefers-color-scheme,
/// -reduced-motion, -contrast, -reduced-transparency and forced-colors.
pub const UserPreferences = extern struct {
    color_scheme: ColorScheme = .light,
    reduced_motion: ReducedMotion = .no_preference,
    contrast: Contrast = .no_preference,
    forced_colors: bool = false,
    /// Section 12.2. Chrome ships it alone (wpt.fyi css/mediaqueries/
    /// prefers-reduced-transparency.html Chrome 17/17, Firefox and Safari
    /// 13/17, 2026-11-28; Gecko's pref layout.css.prefers-reduced-transparency
    /// .enabled is false): no-preference, as headless Chrome answers.
    reduced_transparency: ReducedTransparency = .no_preference,
};

pub const Visibility = enum(u8) { visible, hidden };

/// The screens, BORROWED for `deliver` (Window Management).
pub const ScreenList = extern struct {
    ptr: [*]const ScreenInfo,
    len: usize,
};

/// The platform's current screen snapshot; changes arrive as events.
pub inline fn screenInfo(browser: *BrowserPlatform) ScreenInfo {
    return impl.screenInfo(browser);
}

/// HTML 8.10.1.3.
pub inline fn isOnline(browser: *BrowserPlatform) bool {
    return impl.isOnline(browser);
}

/// The Browser's user preferences: its BrowserOptions.preferences on the
/// built-in platforms (kit/browser_state), never the operating system's.
pub inline fn userPreferences(browser: *BrowserPlatform) UserPreferences {
    return impl.userPreferences(browser);
}

/// HTML's system visibility state.
pub inline fn systemVisibility(browser: *BrowserPlatform, tab: TabId) Visibility {
    return impl.systemVisibility(browser, tab);
}

/// The refresh interval, in nanoseconds, of the display `tab` is on: HTML's
/// rendering opportunities account for "hardware refresh rate constraints".
/// Crane's frame clock (src/browser/rendering.zig) puts a navigable's
/// rendering opportunities, and a dedicated worker's animation frames, on a
/// grid of this interval. Any thread. Default 60 Hz (16_666_667).
pub inline fn displayRefreshInterval(browser: *BrowserPlatform, tab: TabId) u64 {
    return impl.displayRefreshInterval(browser, tab);
}

pub inline fn screenDetails(browser: *BrowserPlatform, requester: *const Requester, reply: Reply(ScreenList)) void {
    comptime gate(.screen_details, "screenDetails");
    return impl.screenDetails(browser, requester, reply);
}

// ---- 6.10.5 Media ----

pub const MediaSupport = enum(u8) { unsupported, maybe, probably };

/// What a decoder has learned. Written by `pushMediaData`.
pub const MediaMetadata = extern struct {
    duration: f64 = 0,
    width: u32 = 0,
    height: u32 = 0,
};

pub const MediaResult = enum(u8) { need_more, unsupported, decode_error, metadata, current_data };

pub const VideoSize = extern struct {
    width: u32,
    height: u32,
};

/// HTML canPlayType.
pub inline fn mediaCanPlayType(browser: *BrowserPlatform, mime: Str) MediaSupport {
    comptime gate(.media_decoding, "mediaCanPlayType");
    return impl.mediaCanPlayType(browser, mime);
}

/// OWNED until `closeMediaDecoder`.
pub inline fn openMediaDecoder(browser: *BrowserPlatform, mime: Str) Error!*MediaDecoder {
    comptime gate(.media_decoding, "openMediaDecoder");
    return impl.openMediaDecoder(browser, mime);
}

/// Synchronous; on `metadata` / `current_data` it has written `metadata`.
/// `current_data` only once the decoder really has data at the current
/// playback position - a container header or metadata alone never gives it.
pub inline fn pushMediaData(decoder: *MediaDecoder, bytes: Bytes, end_of_stream: bool, metadata: *MediaMetadata) MediaResult {
    comptime gate(.media_decoding, "pushMediaData");
    return impl.pushMediaData(decoder, bytes, end_of_stream, metadata);
}

/// The video's intrinsic size at `seconds` (a resolution change mid-stream);
/// false if the decoder cannot say (no video, no frame there yet), and the
/// element keeps its last size.
pub inline fn mediaVideoSize(decoder: *MediaDecoder, seconds: f64, size: *VideoSize) bool {
    comptime gate(.media_decoding, "mediaVideoSize");
    return impl.mediaVideoSize(decoder, seconds, size);
}

pub inline fn closeMediaDecoder(decoder: *MediaDecoder) void {
    comptime gate(.media_decoding, "closeMediaDecoder");
    return impl.closeMediaDecoder(decoder);
}

// Image decoding [image_decoding] (decisions 19, 19a, 19c). Crane runs MIME
// Sniffing's rules for images and HTML's image steps above the protocol; the
// platform turns one complete resource's bytes into pixels.

/// The limits Crane sets on one decode (decision 19: decoded-size limits sit
/// on Crane's side of the protocol). An image whose header declares more is
/// refused before any pixel memory is allocated.
pub const ImageLimits = extern struct {
    /// The largest width, and the largest height.
    max_dimension: u32,
    /// The largest width * height.
    max_pixels: u64,
};

/// How a decode ended. HTML breaks an image only when "the image dimensions
/// cannot be obtained"; once a decoder knows them, data that ends early or
/// goes bad leaves an image - the pixels decoded before that point, the rest
/// transparent black - and not an error, as every browser treats it (Blink
/// keeps a partially decoded frame, Gecko's Decoder::CompleteDecode finishes
/// the frame the data left, ImageIO returns the rows it reached; lane
/// imgpart, 2026-10-12). Where a format's dimensions become known is the
/// decoder's to say, as the browsers place it.
pub const ImageDecodeStatus = enum(u8) {
    /// Every pixel decoded, without error: the media data decodes "without
    /// errors" (HTML's fully decodable).
    complete = 0,
    /// The data ended before the image did.
    truncated = 1,
    /// The data was invalid after the dimensions were known: a decoding
    /// error stopped the decode, or the image data the datastream holds is
    /// short or ill-formed.
    corrupt = 2,
};

/// One decoded image: `width` x `height` pixels, rows top to bottom, each
/// pixel R, G, B, A as 8-bit samples with straight (not premultiplied)
/// alpha, in the image's own colour space - no colour management (decision
/// 19: sRGB conversion only where a spec requires it). Of an animated image,
/// its default image (the first frame). `pixels` (width * height * 4 bytes)
/// is OWNED, allocated with the allocator `decodeImage` was given.
pub const DecodedImage = extern struct {
    width: u32,
    height: u32,
    pixels: Bytes,
    /// Complete, or how a partial decode ended (ImageDecodeStatus): then
    /// the pixels it did not reach are transparent black.
    status: ImageDecodeStatus,
    /// A partial decode that reached no pixel data at all: every pixel is
    /// transparent black. False for a complete decode, and whenever a
    /// platform cannot tell.
    empty: bool,
};

/// Why a decode failed. Every one leaves HTML's image "broken".
pub const ImageError = error{
    OutOfMemory,
    /// The `image_decoding` capability is unsupported.
    NotSupported,
    /// The platform decodes images, but not of this MIME type.
    UnsupportedFormat,
    /// Not a valid image of the type, as far as its dimensions: HTML's
    /// "corrupted in some fatal way such that the image dimensions cannot be
    /// obtained". Damage after them is a partial DecodedImage instead.
    Corrupt,
    /// The image's declared size exceeds the limits.
    TooLarge,
};

/// Whether this platform can decode a parsed, lowercase image MIME essence.
/// No allocation, I/O, state or cache; synchronous and callable on any thread.
/// HTML uses this before fetching a picture source. Guard image_decoding first.
pub inline fn imageMimeTypeSupported(essence: Str) bool {
    comptime gate(.image_decoding, "imageMimeTypeSupported");
    return impl.imageMimeTypeSupported(essence);
}

/// Decode one complete image resource. `mime` is the image's type as Crane
/// determined it (MIME Sniffing's rules for images, above the protocol): the
/// platform decodes by it and does not sniff; a type it does not decode is
/// `UnsupportedFormat`. `bytes` is BORROWED - all of the resource the fetch
/// delivered, which may end early: an image whose dimensions it holds is
/// returned, its `status` saying whether the rest decoded. Stateless,
/// synchronous, any thread - HTML decodes "in parallel", so Crane may call it
/// off the agent's thread.
pub inline fn decodeImage(allocator: std.mem.Allocator, mime: Str, bytes: Bytes, limits: ImageLimits) ImageError!DecodedImage {
    comptime gate(.image_decoding, "decodeImage");
    return impl.decodeImage(allocator, mime, bytes, limits);
}

/// What an image's header says (`decodeImageMetadata`): its width and
/// height as `decodeImage` would give them - after EXIF orientation, of an
/// animated image its default image's canvas.
pub const ImageMetadata = extern struct {
    width: u32,
    height: u32,
};

/// The header of one image resource, without its pixels: what HTML's image
/// steps need when the fetch ends ("the user agent is able to determine
/// image request's image's width and height", or that "the image dimensions
/// cannot be obtained"), with the pixels decoded later by `decodeImage`
/// only when something draws them or img.decode() asks. Gecko's metadata
/// decode (image/RasterImage.cpp, RasterImage::DecodeMetadata, which the
/// load event waits for) and Blink's metadata decoder
/// (DeferredImageDecoder::SetDataInternal, which feeds only
/// metadata_decoder_ and checks IsSizeAvailable) [ruling imgdecode1-1].
/// The contract that makes the two interchangeable: it fails exactly when
/// `decodeImage` on the same arguments would fail - with the same error,
/// OutOfMemory aside - and otherwise its size is `decodeImage`'s. Header
/// only: no pixel memory is allocated. `bytes` is BORROWED. Stateless,
/// synchronous, any thread. Guard image_decoding first.
pub inline fn decodeImageMetadata(mime: Str, bytes: Bytes, limits: ImageLimits) ImageError!ImageMetadata {
    comptime gate(.image_decoding, "decodeImageMetadata");
    return impl.decodeImageMetadata(mime, bytes, limits);
}

// Image encoding [image_encoding] (the integrator, 2026-11-12, lane quick1;
// the shape of image_decoding). Crane runs HTML 4.12.5.5 "a serialization of
// the bitmap as a file" above the protocol - the type, lowercased and checked
// here, its fallback to PNG, the conversion to straight alpha - and the
// platform turns one bitmap's pixels into one file of that type.

/// The pixels to encode: `width` x `height`, rows top to bottom, each pixel
/// R, G, B, A as 8-bit samples with straight (not premultiplied) alpha, in
/// sRGB - a 2D context's bitmap, as Crane unpremultiplied it. `pixels`
/// (width * height * 4 bytes) is BORROWED for the call.
pub const EncodeSource = extern struct {
    width: u32,
    height: u32,
    pixels: Bytes,
};

/// Why an encode failed. Every one makes HTML's serialization null.
pub const ImageEncodeError = error{
    OutOfMemory,
    /// The `image_encoding` capability is unsupported.
    NotSupported,
    /// The platform encodes images, but not of this MIME type - or the
    /// source's pixels are not width * height * 4 bytes.
    UnsupportedFormat,
    /// The format cannot hold an image of these dimensions (PNG: either
    /// above 2^31 - 1, or zero), refused before anything is allocated.
    TooLarge,
};

/// Whether this platform can encode a lowercase image MIME essence: what
/// HTML 4.12.5.5 asks before falling back to PNG ("If the user agent does
/// not support the requested type, then it must create the file using the
/// PNG format"). No allocation, I/O, state or cache; synchronous and callable
/// on any thread. Guard image_encoding first.
pub inline fn imageEncodingMimeTypeSupported(essence: Str) bool {
    comptime gate(.image_encoding, "imageEncodingMimeTypeSupported");
    return impl.imageEncodingMimeTypeSupported(essence);
}

/// Encode `source` as one file of the type `mime` - an essence for which
/// `imageEncodingMimeTypeSupported` is true; any other is `UnsupportedFormat`.
/// `quality` is HTML's quality level, 0.0 to 1.0, for a format that has one;
/// a negative value asks for the platform's default (HTML: "the user agent
/// must use its default quality value"). The file is OWNED, allocated with
/// `allocator`. A format that records resolution or a colour space records
/// 96 dpi and sRGB (HTML 4.12.5.5). Stateless, synchronous, any thread - HTML
/// serializes "in parallel", so Crane may call it off the agent's thread.
pub inline fn encodeImage(allocator: std.mem.Allocator, mime: Str, source: EncodeSource, quality: f64) ImageEncodeError!Bytes {
    comptime gate(.image_encoding, "encodeImage");
    return impl.encodeImage(allocator, mime, source, quality);
}

// Font decoding [font_decoding] (decision 20). Crane runs CSS's font steps
// above the protocol - the @font-face src list, CSS Font Loading, font
// matching, the first available font; the platform turns font data into a
// face's description and metrics, and says which faces it has. Nothing here
// renders: the metrics are the ones CSS reads without layout (the ex, cap, ch
// and ic units and font-size-adjust's ex-height, cap-height, ch-width,
// ic-width and ic-height), plus the ascent, descent and line gap.
//
// Every platform sanitizes web font data before its font engine sees it, as
// Blink and Gecko run the OpenType Sanitizer first (Blink's DecodeWebFont,
// Gecko's gfxUserFontEntry::SanitizeOpenTypeData) and WebKit runs CoreText's
// parser or its memory-safe one: the built-in platforms share kit/sfnt, so
// which fonts load does not depend on the platform.
//
// A consumer, for example the cascade's first-available-font resolver:
//
//     if (platform.capabilities.font_decoding != .unsupported) {
//         var face = platform.decodeFont(allocator, .from(bytes), .from(fragment), limits) catch |err| {
//             // CSS Font Loading 2.2 step 5.2: the load fails.
//             return err;
//         };
//         defer face.deinit(allocator);
//         // CSS Values 4 ex: "a value of 0.5em must be assumed" without one.
//         const ex = face.metrics.x_height.ratio(face.metrics.units_per_em) orelse 0.5;
//     } else {
//         // No font loads; every font-relative unit takes CSS's fallback.
//     }
//
// The cascade's font_size_adjust.MetricResolver (rows 117/118) reads the
// first available font's ratio as `metric.ratio(units_per_em)` - null when
// the font lacks it, and then the metric's CSS fallback: ex-height
// `x_height` else 0.5; cap-height `cap_height` else ascent / units_per_em;
// ch-width `zero_advance` (`zero_vertical_advance` typeset upright) else 0.5
// (1 upright); ic-width `ideographic_advance` else 1; ic-height
// `ideographic_vertical_advance` else 1. The computed font picks the face:
// an @font-face face's decodeFont result, else installedFontFace for a
// family name, else genericFontFace for a generic; a null from those is a
// font known to be missing (the resolver's null, so the next family is
// tried). Its style (with its oblique angle), weight and width are the
// FontRequest's; its size is not needed, the ratios being size-independent.

/// The limits Crane sets on one web font (decision 20, decision 19's rule:
/// the limits sit on Crane's side of the protocol). Larger data is `TooLarge`
/// before anything is decompressed. Blink uses 128 MiB for both
/// (web_font_decoder.cc kMaxDecompressedSize); Gecko's sanitizer output stops
/// at 256 MiB (gfxOTSUtils.h); OTS refuses a file over 1 GiB, a decompressed
/// sum over 300 MiB and a table over 150 MiB.
pub const FontLimits = extern struct {
    /// The resource as fetched.
    max_bytes: u64,
    /// The sfnt a WOFF or WOFF2 resource decompresses to.
    max_sfnt_bytes: u64,
};

/// A face's slope, as the font reports it (OS/2 fsSelection ITALIC and
/// OBLIQUE): CSS Fonts 4 2.4's font-style.
pub const FontStyle = enum(u8) { normal = 0, italic = 1, oblique = 2 };

/// A metric a font may lack, in font units. Absent means the font has no
/// such table or glyph, and the caller applies CSS's fallback; a platform
/// never reports a guessed value as present.
pub const FontUnits = extern struct {
    value: f32 = 0,
    present: bool = false,

    pub fn of(value: f32) FontUnits {
        return .{ .value = value, .present = true };
    }

    /// The metric as a fraction of the em, null when absent - what the
    /// font-relative units and font-size-adjust multiply by the font size.
    pub fn ratio(self: FontUnits, units_per_em: u16) ?f32 {
        if (!self.present or units_per_em == 0) return null;
        return self.value / @as(f32, @floatFromInt(units_per_em));
    }
};

/// One face's metrics, in font units (`units_per_em` to the em). Each
/// optional metric names the CSS fallback its absence takes.
pub const FontMetrics = extern struct {
    units_per_em: u16,
    /// Above the baseline, positive.
    ascent: f32,
    /// Below the baseline, positive.
    descent: f32,
    line_gap: f32,
    /// The x-height: the ex unit and font-size-adjust's ex-height. Absent:
    /// 0.5em (CSS Values 4 ex).
    x_height: FontUnits,
    /// The cap-height: the cap and rcap units and cap-height. Absent: the
    /// font's ascent (CSS Values 4 cap).
    cap_height: FontUnits,
    /// The horizontal advance of U+0030 ZERO: the ch unit and ch-width.
    /// Absent: 0.5em (CSS Values 4 ch).
    zero_advance: FontUnits,
    /// The vertical advance of U+0030, from vhea/vmtx: the ch unit when the
    /// glyph is typeset upright. Absent: 1em (CSS Values 4 ch: "0.5em wide
    /// by 1em tall").
    zero_vertical_advance: FontUnits,
    /// The horizontal advance of U+6C34 (水): the ic unit and ic-width.
    /// Absent: 1em (CSS Values 4 ic).
    ideographic_advance: FontUnits,
    /// The vertical advance of U+6C34, from vhea/vmtx: ic-height, and the
    /// ic unit typeset upright. Absent: 1em.
    ideographic_vertical_advance: FontUnits,
};

/// One face: what it says it is and its metrics. The four names are the
/// font's own (the name table's US English record, CSS Fonts 4 4.3.3.1,
/// else its first): `family` name ID 16 or 1, `style_name` 17 or 2,
/// `full_name` 4, `postscript_name` 6, each empty when the font has none.
/// They borrow from `strings`, which is OWNED - one allocation, freed by
/// `deinit` with the allocator the operation was given.
pub const DecodedFont = extern struct {
    family: Str,
    style_name: Str,
    full_name: Str,
    postscript_name: Str,
    /// OS/2 usWeightClass, clamped to 1-1000: CSS Fonts 4 2.2's font-weight.
    weight: u16,
    style: FontStyle,
    /// Percent, from OS/2 usWidthClass by CSS Fonts 4 2.3's font-width
    /// table (1 ultra-condensed 50% ... 9 ultra-expanded 200%).
    stretch: f32,
    metrics: FontMetrics,
    /// `decodeFont` was given a PostScript name and this face has it. False
    /// when no name was given, or none matched and the first face was used.
    matched_name: bool = false,
    strings: Bytes,

    pub fn deinit(self: *DecodedFont, allocator: std.mem.Allocator) void {
        allocator.free(self.strings.slice());
        self.* = undefined;
    }
};

/// Why a web font cannot be used. Every one fails the load.
pub const FontError = error{
    OutOfMemory,
    /// The `font_decoding` capability is unsupported.
    NotSupported,
    /// Not a font format the platform reads: anything but an sfnt
    /// (TrueType, OpenType, a collection), WOFF or WOFF2 - EOT, SVG fonts,
    /// Type 1, garbage.
    UnsupportedFormat,
    /// A supported format that fails validation or that the platform's font
    /// engine refuses, including data that ends early: a font is used whole
    /// or not at all.
    Corrupt,
    /// The data, or the sfnt it declares, exceeds the limits.
    TooLarge,
};

/// Decode one complete web font resource: validate it as the browsers'
/// sanitizers do, and describe the face it holds. `bytes` is BORROWED.
///
/// A collection (an sfnt collection, or a WOFF2 one) yields one face, chosen
/// by `postscript_name` - the URL fragment of the src that named it (CSS
/// Fonts 4 4.3.2), empty for none: the face whose PostScript name equals it
/// exactly, else the first face, with `matched_name` saying which happened.
/// That is WebKit's behaviour (FontCustomPlatformDataCoreText.cpp
/// extractFontCustomPlatformDataShared), decided mechanism by mechanism
/// (golden rule 2): selecting the matching face is the spec's, which Blink
/// (fragment ignored) and Gecko (collections rejected) split on; falling back
/// to face 0 when none matches is Blink's and WebKit's. A single font is its
/// own first face.
///
/// Stateless, synchronous, any thread. The result is OWNED (`deinit`).
pub inline fn decodeFont(allocator: std.mem.Allocator, bytes: Bytes, postscript_name: Str, limits: FontLimits) FontError!DecodedFont {
    comptime gate(.font_decoding, "decodeFont");
    return impl.decodeFont(allocator, bytes, postscript_name, limits);
}

/// CSS Fonts 4 2.1.5's generic font families.
pub const GenericFontFamily = enum(u8) {
    serif = 0,
    sans_serif = 1,
    monospace = 2,
    cursive = 3,
    fantasy = 4,
    system_ui = 5,
    emoji = 6,
    math = 7,
    fangsong = 8,
    ui_serif = 9,
    ui_sans_serif = 10,
    ui_monospace = 11,
    ui_rounded = 12,
};

/// The face a caller wants from a family: CSS Fonts 4 5.2's font style
/// matching is the platform's to apply within an installed family.
pub const FontRequest = extern struct {
    weight: u16 = 400,
    style: FontStyle = .normal,
    /// Degrees, positive a clockwise slant, as CSS's font-style: oblique
    /// <angle>. Meaningful only when `style` is `.oblique` (0 otherwise); a
    /// plain `oblique` carries 14, CSS's default. The built-in platforms
    /// match by style class and ignore it; a platform that matches a
    /// variable font's 'slnt' axis or several oblique faces reads it (5.2).
    oblique_angle: f32 = 0,
    /// Percent.
    stretch: f32 = 100,
    /// The content language (BCP 47), empty for none: a platform may choose
    /// its defaults per script, as browsers do.
    language: Str = .{},
};

/// The face the platform maps a generic family to (CSS Fonts 4 2.1.5), or
/// null when it maps none - as the ui-* families on "platforms without an
/// appropriate system font". The result is OWNED (`deinit`). Stateless,
/// synchronous, any thread.
pub inline fn genericFontFace(allocator: std.mem.Allocator, generic: GenericFontFamily, request: FontRequest) FontError!?DecodedFont {
    comptime gate(.font_decoding, "genericFontFace");
    return impl.genericFontFace(allocator, generic, request);
}

/// The face of an installed family a font-family list names (CSS Fonts 4
/// 5.1: family names match case-insensitively), the face within it nearest
/// `request`; null when no such family is installed. The result is OWNED
/// (`deinit`). Stateless, synchronous, any thread.
pub inline fn installedFontFace(allocator: std.mem.Allocator, family: Str, request: FontRequest) FontError!?DecodedFont {
    comptime gate(.font_decoding, "installedFontFace");
    return impl.installedFontFace(allocator, family, request);
}

/// The installed face an @font-face src's local() names (CSS Fonts 4
/// 4.3.3.1): the face whose full name (name ID 4) or PostScript name (6), in
/// its US English record, is `face_name`; null when none is. The result is OWNED
/// (`deinit`). Stateless, synchronous, any thread.
pub inline fn localFontFace(allocator: std.mem.Allocator, face_name: Str) FontError!?DecodedFont {
    comptime gate(.font_decoding, "localFontFace");
    return impl.localFontFace(allocator, face_name);
}

/// CSS Fonts 4 2.7's system font keywords.
pub const SystemFontKeyword = enum(u8) {
    caption = 0,
    icon = 1,
    menu = 2,
    message_box = 3,
    small_caption = 4,
    status_bar = 5,
};

/// A system font keyword's values. CSS Fonts 4 2.7: a property the
/// platform has no preference for takes its initial value - an empty
/// `family` (initial: the user agent's default family) and a zero `size`
/// (use medium) say so; style, weight and stretch are normal, 400 and 100%
/// then. `family` borrows from `strings`, which is OWNED (`deinit`).
///
/// font_system.Resolver's SystemValues (rows 118/119) take these one for
/// one: families from `family` (`system-ui` when `system_ui`), style and
/// `oblique_angle`, absolute weight, width from `stretch`, size from
/// `size`. `systemFont` failing (NotSupported, the capability
/// compiled out) is the resolver's null: 2.7's fallback.
pub const SystemFont = extern struct {
    family: Str,
    /// `family` is the platform's system UI face, the one system-ui maps
    /// to: Crane may name it `system-ui` rather than a private name (such as
    /// darwin's ".AppleSystemUIFont").
    system_ui: bool,
    /// CSS px; 0 for no preference.
    size: f32,
    style: FontStyle,
    /// Degrees, positive a clockwise slant, when `style` is `.oblique` and
    /// the platform reports a real oblique system font; 0 otherwise.
    oblique_angle: f32 = 0,
    weight: u16,
    /// Percent.
    stretch: f32,
    strings: Bytes,

    pub fn deinit(self: *SystemFont, allocator: std.mem.Allocator) void {
        allocator.free(self.strings.slice());
        self.* = undefined;
    }
};

/// The values of a system font keyword (CSS Fonts 4 2.7) for `language`
/// (BCP 47, empty for none). The result is OWNED (`deinit`). Stateless,
/// synchronous, any thread.
pub inline fn systemFont(allocator: std.mem.Allocator, keyword: SystemFontKeyword, language: Str) FontError!SystemFont {
    comptime gate(.font_decoding, "systemFont");
    return impl.systemFont(allocator, keyword, language);
}

/// A Media Capabilities decoding configuration.
pub const MediaDecodingConfig = extern struct {
    content_type: Str,
    is_video: bool,
    width: u32 = 0,
    height: u32 = 0,
    bitrate: u64 = 0,
    framerate: f64 = 0,
    channels: Str = .{},
    samplerate: u32 = 0,
};

pub const DecodingInfo = extern struct {
    supported: bool = false,
    smooth: bool = false,
    power_efficient: bool = false,
};

pub inline fn mediaDecodingInfo(browser: *BrowserPlatform, config: *const MediaDecodingConfig) DecodingInfo {
    comptime gate(.media_capabilities, "mediaDecodingInfo");
    return impl.mediaDecodingInfo(browser, config);
}

pub const CodecKind = enum(u8) { video_decoder, video_encoder, audio_decoder, audio_encoder };

/// A WebCodecs configuration: the codec string and its description.
pub const CodecConfig = extern struct {
    kind: CodecKind,
    codec: Str,
    description: Bytes = .{},
    width: u32 = 0,
    height: u32 = 0,
    sample_rate: u32 = 0,
    channels: u32 = 0,
    bitrate: u64 = 0,
};

pub const EncodedChunk = extern struct {
    key: bool,
    timestamp_us: i64,
    duration_us: u64 = 0,
    data: Bytes,
};

/// A decoded frame or an encoded chunk, BORROWED for the call.
pub const CodecOutput = extern struct {
    timestamp_us: i64,
    duration_us: u64 = 0,
    key: bool = false,
    data: Bytes,
    width: u32 = 0,
    height: u32 = 0,
};

/// A codec's outputs and errors, from any thread.
pub const CodecSink = extern struct {
    context: ?*anyopaque,
    output: *const fn (context: ?*anyopaque, output: *const CodecOutput) callconv(.c) void,
    failed: *const fn (context: ?*anyopaque, message: Str) callconv(.c) void,
};

/// OWNED until `closeCodec`.
pub inline fn openCodec(browser: *BrowserPlatform, config: *const CodecConfig, output: CodecSink) Error!*Codec {
    comptime gate(.webcodecs, "openCodec");
    return impl.openCodec(browser, config, output);
}

pub inline fn codecInput(codec: *Codec, chunk: *const EncodedChunk, reply: Reply(Unit)) void {
    comptime gate(.webcodecs, "codecInput");
    return impl.codecInput(codec, chunk, reply);
}

pub inline fn codecFlush(codec: *Codec, reply: Reply(Unit)) void {
    comptime gate(.webcodecs, "codecFlush");
    return impl.codecFlush(codec, reply);
}

pub inline fn closeCodec(codec: *Codec) void {
    comptime gate(.webcodecs, "closeCodec");
    return impl.closeCodec(codec);
}

/// requestMediaKeySystemAccess's request.
pub const KeySystemRequest = extern struct {
    key_system: Str,
    init_data_types: StrList = .{},
    content_types: StrList = .{},
};

pub const KeySystemAccess = extern struct {
    key_system: Str,
};

pub const KeySessionType = enum(u8) { temporary, persistent_license };

pub const KeySessionId = extern struct {
    id: u64,
};

/// Encrypted Media Extensions; messages arrive as `key_session_message`.
pub inline fn requestKeySystemAccess(browser: *BrowserPlatform, requester: *const Requester, request: *const KeySystemRequest, reply: Reply(KeySystemAccess)) void {
    comptime gate(.encrypted_media, "requestKeySystemAccess");
    return impl.requestKeySystemAccess(browser, requester, request, reply);
}

pub inline fn createKeySession(browser: *BrowserPlatform, key_system: Str, session_type: KeySessionType, reply: Reply(KeySessionId)) void {
    comptime gate(.encrypted_media, "createKeySession");
    return impl.createKeySession(browser, key_system, session_type, reply);
}

pub inline fn keySessionGenerateRequest(browser: *BrowserPlatform, session: KeySessionId, init_data_type: Str, init_data: Bytes, reply: Reply(Unit)) void {
    comptime gate(.encrypted_media, "keySessionGenerateRequest");
    return impl.keySessionGenerateRequest(browser, session, init_data_type, init_data, reply);
}

pub inline fn keySessionUpdate(browser: *BrowserPlatform, session: KeySessionId, response: Bytes, reply: Reply(Unit)) void {
    comptime gate(.encrypted_media, "keySessionUpdate");
    return impl.keySessionUpdate(browser, session, response, reply);
}

pub inline fn closeKeySession(browser: *BrowserPlatform, session: KeySessionId, reply: Reply(Unit)) void {
    comptime gate(.encrypted_media, "closeKeySession");
    return impl.closeKeySession(browser, session, reply);
}

pub const MediaDeviceKind = enum(u8) { audioinput, audiooutput, videoinput };

/// A device as the platform names it: raw id and label. Crane salts and
/// hashes ids per origin and applies "device information exposure".
pub const MediaDeviceInfo = extern struct {
    kind: MediaDeviceKind,
    device_id: Str,
    group_id: Str = .{},
    label: Str = .{},
};

pub const MediaDeviceList = extern struct {
    ptr: [*]const MediaDeviceInfo,
    len: usize,
};

/// A chooser's answer: a device, or none.
pub const MediaDeviceChoice = extern struct {
    chosen: bool,
    device: MediaDeviceInfo,
};

pub const CaptureKind = enum(u8) { video, audio };

/// Constraints the platform applies (Media Capture and Streams); 0 = none.
pub const CaptureConstraints = extern struct {
    width: u32 = 0,
    height: u32 = 0,
    frame_rate: f64 = 0,
    sample_rate: u32 = 0,
    channel_count: u32 = 0,
    facing_mode: Str = .{},
};

pub const CaptureRequest = extern struct {
    kind: CaptureKind,
    /// Empty: the default device.
    device_id: Str = .{},
    constraints: CaptureConstraints = .{},
};

pub const CaptureOpened = extern struct {
    source: *CaptureSource,
    device: MediaDeviceInfo,
};

pub const TrackSettings = extern struct {
    width: u32 = 0,
    height: u32 = 0,
    frame_rate: f64 = 0,
    sample_rate: u32 = 0,
    channel_count: u32 = 0,
    device_id: Str = .{},
};

pub const TrackCapabilities = extern struct {
    max_width: u32 = 0,
    max_height: u32 = 0,
    max_frame_rate: f64 = 0,
    sample_rates: StrList = .{},
};

pub const ConstraintResult = extern struct {
    satisfied: bool,
    /// The constraint that could not be met, if any.
    failed_constraint: Str = .{},
};

/// A captured frame or audio buffer, BORROWED for the call.
pub const CapturedFrame = extern struct {
    kind: CaptureKind,
    timestamp_us: i64,
    data: Bytes,
    width: u32 = 0,
    height: u32 = 0,
};

/// Frames to Crane, from any thread.
pub const FrameSink = extern struct {
    context: ?*anyopaque,
    frame: *const fn (context: ?*anyopaque, frame: *const CapturedFrame) callconv(.c) void,
};

/// Raw ids and labels; enumerateDevices().
pub inline fn enumerateMediaDevices(browser: *BrowserPlatform, requester: *const Requester, reply: Reply(MediaDeviceList)) void {
    comptime gateAny(&.{ .camera, .microphone }, "enumerateMediaDevices");
    return impl.enumerateMediaDevices(browser, requester, reply);
}

/// getUserMedia's source. OWNED from delivery until `closeCaptureSource`.
pub inline fn openCaptureSource(browser: *BrowserPlatform, requester: *const Requester, request: *const CaptureRequest, reply: Reply(CaptureOpened)) void {
    comptime gateAny(&.{ .camera, .microphone }, "openCaptureSource");
    return impl.openCaptureSource(browser, requester, request, reply);
}

pub inline fn captureSettings(source: *CaptureSource) TrackSettings {
    comptime gateAny(&.{ .camera, .microphone }, "captureSettings");
    return impl.captureSettings(source);
}

pub inline fn captureCapabilities(source: *CaptureSource) TrackCapabilities {
    comptime gateAny(&.{ .camera, .microphone }, "captureCapabilities");
    return impl.captureCapabilities(source);
}

pub inline fn applyCaptureConstraints(source: *CaptureSource, constraints: *const CaptureConstraints, reply: Reply(ConstraintResult)) void {
    comptime gateAny(&.{ .camera, .microphone }, "applyCaptureConstraints");
    return impl.applyCaptureConstraints(source, constraints, reply);
}

pub inline fn setCaptureSink(source: *CaptureSource, sink: FrameSink) void {
    comptime gateAny(&.{ .camera, .microphone }, "setCaptureSink");
    return impl.setCaptureSink(source, sink);
}

pub inline fn closeCaptureSource(source: *CaptureSource) void {
    comptime gateAny(&.{ .camera, .microphone }, "closeCaptureSource");
    return impl.closeCaptureSource(source);
}

pub const DisplayMediaOptions = extern struct {
    video: bool = true,
    audio: bool = false,
};

/// getDisplayMedia.
pub inline fn chooseDisplaySurface(browser: *BrowserPlatform, requester: *const Requester, options: *const DisplayMediaOptions, reply: Reply(CaptureOpened)) void {
    comptime gate(.screen_capture, "chooseDisplaySurface");
    return impl.chooseDisplaySurface(browser, requester, options, reply);
}

pub const AudioSampleFormat = enum(u8) { f32, s16 };

pub const AudioFormat = extern struct {
    sample_rate: u32,
    channels: u32,
    sample_format: AudioSampleFormat = .f32,
};

/// An output stream; `device_id` null: the default. OWNED until
/// `closeAudioOutput`.
pub inline fn openAudioOutput(browser: *BrowserPlatform, requester: *const Requester, format: *const AudioFormat, device_id: ?Str) Error!*AudioOutput {
    comptime gate(.audio_output, "openAudioOutput");
    return impl.openAudioOutput(browser, requester, format, device_id);
}

/// Bytes of interleaved frames accepted.
pub inline fn writeAudio(output: *AudioOutput, frames: Bytes) usize {
    comptime gate(.audio_output, "writeAudio");
    return impl.writeAudio(output, frames);
}

/// Seconds.
pub inline fn audioOutputLatency(output: *AudioOutput) f64 {
    comptime gate(.audio_output, "audioOutputLatency");
    return impl.audioOutputLatency(output);
}

pub inline fn closeAudioOutput(output: *AudioOutput) void {
    comptime gate(.audio_output, "closeAudioOutput");
    return impl.closeAudioOutput(output);
}

/// Audio Output Devices' selectAudioOutput.
pub inline fn selectAudioOutput(browser: *BrowserPlatform, requester: *const Requester, reply: Reply(MediaDeviceChoice)) void {
    comptime gate(.audio_output, "selectAudioOutput");
    return impl.selectAudioOutput(browser, requester, reply);
}

/// A SpeechSynthesisVoice. Strings OWNED by the allocator `speechVoices` took.
pub const Voice = extern struct {
    voice_uri: Str,
    name: Str,
    lang: Str,
    local_service: bool,
    default: bool,
};

pub const Utterance = extern struct {
    text: Str,
    lang: Str = .{},
    voice_uri: Str = .{},
    volume: f32 = 1,
    rate: f32 = 1,
    pitch: f32 = 1,
};

pub const SpeechEndKind = enum(u8) { ended, canceled, interrupted, failed };

pub const SpeechEnd = extern struct {
    kind: SpeechEndKind,
    /// SpeechSynthesisErrorCode when `failed`.
    error_code: Str = .{},
};

pub inline fn speechVoices(browser: *BrowserPlatform, allocator: std.mem.Allocator) Error![]Voice {
    comptime gate(.speech_synthesis, "speechVoices");
    return impl.speechVoices(browser, allocator);
}

pub inline fn speak(browser: *BrowserPlatform, requester: *const Requester, utterance: *const Utterance, reply: Reply(SpeechEnd)) void {
    comptime gate(.speech_synthesis, "speak");
    return impl.speak(browser, requester, utterance, reply);
}

pub inline fn pauseSpeech(browser: *BrowserPlatform) void {
    comptime gate(.speech_synthesis, "pauseSpeech");
    return impl.pauseSpeech(browser);
}

pub inline fn resumeSpeech(browser: *BrowserPlatform) void {
    comptime gate(.speech_synthesis, "resumeSpeech");
    return impl.resumeSpeech(browser);
}

pub inline fn cancelSpeech(browser: *BrowserPlatform) void {
    comptime gate(.speech_synthesis, "cancelSpeech");
    return impl.cancelSpeech(browser);
}

pub const RecognitionOptions = extern struct {
    lang: Str = .{},
    continuous: bool = false,
    interim_results: bool = false,
    max_alternatives: u32 = 1,
};

pub const RecognitionId = extern struct {
    id: u64,
};

/// Results arrive as `speech_event`s.
pub inline fn startRecognition(browser: *BrowserPlatform, requester: *const Requester, options: *const RecognitionOptions) Error!RecognitionId {
    comptime gate(.speech_recognition, "startRecognition");
    return impl.startRecognition(browser, requester, options);
}

pub inline fn stopRecognition(browser: *BrowserPlatform, id: RecognitionId) void {
    comptime gate(.speech_recognition, "stopRecognition");
    return impl.stopRecognition(browser, id);
}

pub const MediaSessionPlaybackState = enum(u8) { none, paused, playing };

pub const MediaSessionState = extern struct {
    title: Str = .{},
    artist: Str = .{},
    album: Str = .{},
    playback_state: MediaSessionPlaybackState = .none,
    /// The actions with handlers ("play", "pause", ...).
    actions: StrList = .{},
};

pub inline fn setMediaSession(browser: *BrowserPlatform, tab: TabId, state: *const MediaSessionState) void {
    comptime gate(.media_session, "setMediaSession");
    return impl.setMediaSession(browser, tab, state);
}

pub const PictureInPictureWindow = extern struct {
    width: u32,
    height: u32,
};

pub inline fn enterPictureInPicture(browser: *BrowserPlatform, requester: *const Requester, reply: Reply(PictureInPictureWindow)) void {
    comptime gate(.picture_in_picture, "enterPictureInPicture");
    return impl.enterPictureInPicture(browser, requester, reply);
}

pub inline fn exitPictureInPicture(browser: *BrowserPlatform, tab: TabId, reply: Reply(Unit)) void {
    comptime gate(.picture_in_picture, "exitPictureInPicture");
    return impl.exitPictureInPicture(browser, tab, reply);
}

pub const PresentationConnection = extern struct {
    id: u64,
    url: Str,
};

pub const Availability = extern struct {
    available: bool,
};

pub inline fn startPresentation(browser: *BrowserPlatform, requester: *const Requester, urls: StrList, reply: Reply(PresentationConnection)) void {
    comptime gate(.presentation, "startPresentation");
    return impl.startPresentation(browser, requester, urls, reply);
}

pub inline fn watchRemotePlaybackAvailability(browser: *BrowserPlatform, requester: *const Requester, media_url: Str, reply: Reply(Availability)) void {
    comptime gate(.remote_playback, "watchRemotePlaybackAvailability");
    return impl.watchRemotePlaybackAvailability(browser, requester, media_url, reply);
}

// ---- 6.10.6 Clipboard [clipboard] (decision 8) ----

pub const ClipboardRepresentation = extern struct {
    mime_type: Str,
    data: Bytes,
};

pub const ClipboardEntry = extern struct {
    ptr: [*]const ClipboardRepresentation,
    len: usize,
};

/// BORROWED for the call (and for `deliver`).
pub const ClipboardItems = extern struct {
    ptr: [*]const ClipboardEntry,
    len: usize,
    /// On a read's delivery: the serialized origin of the document whose
    /// write put these contents on the clipboard (the writer's
    /// `Requester.origin`), empty when they came from outside the Browser or
    /// the clipboard is empty - so Crane tells same-origin data from
    /// another's, as Gecko's data principal (widget/nsBaseClipboard.cpp
    /// GetDataSnapshot) and WebKit's pasteboard origin
    /// (UIProcess/mac/WebViewImpl.mm requestDOMPasteAccess) do. Ignored on a
    /// write: the platform takes the writer's origin from its Requester.
    origin: Str = .{},
    /// On a read's delivery: the clipboard change count (Clipboard API 4),
    /// "a value that changes each time the system clipboard data is
    /// modified" - NSPasteboard.changeCount, Windows'
    /// GetClipboardSequenceNumber. Ignored on a write.
    change_count: u64 = 0,
};

/// read()/readText() and a paste. The Async Clipboard API's permission rules
/// are Crane's, above.
pub inline fn readClipboard(browser: *BrowserPlatform, requester: *const Requester, types: []const Str, reply: Reply(ClipboardItems)) void {
    comptime gate(.clipboard, "readClipboard");
    return impl.readClipboard(browser, requester, types, reply);
}

/// write()/writeText() and execCommand copy/cut.
pub inline fn writeClipboard(browser: *BrowserPlatform, requester: *const Requester, items: *const ClipboardItems, reply: Reply(Unit)) void {
    comptime gate(.clipboard, "writeClipboard");
    return impl.writeClipboard(browser, requester, items, reply);
}

// ---- 6.10.7 Notifications, push and background work ----

pub const NotificationId = extern struct {
    id: u64,
};

pub const NotificationData = extern struct {
    id: NotificationId,
    title: Str,
    body: Str = .{},
    tag: Str = .{},
    icon_url: Str = .{},
    silent: bool = false,
    require_interaction: bool = false,
    actions: StrList = .{},
};

/// Notifications 2.6; clicks and closes arrive as `notification_event`s.
/// Delivers whether it was shown.
pub inline fn showNotification(browser: *BrowserPlatform, requester: *const Requester, notification: *const NotificationData, reply: Reply(bool)) void {
    comptime gate(.notifications, "showNotification");
    return impl.showNotification(browser, requester, notification, reply);
}

pub inline fn closeNotification(browser: *BrowserPlatform, id: NotificationId) void {
    comptime gate(.notifications, "closeNotification");
    return impl.closeNotification(browser, id);
}

pub inline fn maxNotificationActions(browser: *BrowserPlatform) u32 {
    comptime gate(.notifications, "maxNotificationActions");
    return impl.maxNotificationActions(browser);
}

pub const PushSubscriptionOptions = extern struct {
    user_visible_only: bool = true,
    application_server_key: Bytes = .{},
    /// The service worker registration's scope.
    scope: Str,
};

pub const PushSubscription = extern struct {
    endpoint: Str,
    p256dh: Bytes = .{},
    auth: Bytes = .{},
    expiration_ms: i64 = -1,
};

pub const PushSubscriptionState = extern struct {
    subscribed: bool,
    subscription: PushSubscription,
};

/// Push API; messages arrive as `push_message`s.
pub inline fn pushSubscribe(browser: *BrowserPlatform, requester: *const Requester, options: *const PushSubscriptionOptions, reply: Reply(PushSubscription)) void {
    comptime gate(.push, "pushSubscribe");
    return impl.pushSubscribe(browser, requester, options, reply);
}

pub inline fn pushUnsubscribe(browser: *BrowserPlatform, requester: *const Requester, scope: Str, reply: Reply(bool)) void {
    comptime gate(.push, "pushUnsubscribe");
    return impl.pushUnsubscribe(browser, requester, scope, reply);
}

pub inline fn pushSubscription(browser: *BrowserPlatform, requester: *const Requester, scope: Str, reply: Reply(PushSubscriptionState)) void {
    comptime gate(.push, "pushSubscription");
    return impl.pushSubscription(browser, requester, scope, reply);
}

pub inline fn registerBackgroundSync(browser: *BrowserPlatform, requester: *const Requester, tag: Str, reply: Reply(Unit)) void {
    comptime gate(.background_sync, "registerBackgroundSync");
    return impl.registerBackgroundSync(browser, requester, tag, reply);
}

pub const BackgroundFetchRequest = extern struct {
    id: Str,
    urls: StrList,
    title: Str = .{},
    download_total: u64 = 0,
};

pub inline fn startBackgroundFetch(browser: *BrowserPlatform, requester: *const Requester, request: *const BackgroundFetchRequest, reply: Reply(Unit)) void {
    comptime gate(.background_fetch, "startBackgroundFetch");
    return impl.startBackgroundFetch(browser, requester, request, reply);
}

/// Badging; null clears the badge, 0 shows a flag.
pub inline fn setAppBadge(browser: *BrowserPlatform, requester: *const Requester, value: ?u64) void {
    comptime gate(.badging, "setAppBadge");
    return impl.setAppBadge(browser, requester, value);
}

/// HTML 8.10.1.4.
pub inline fn registerProtocolHandler(browser: *BrowserPlatform, requester: *const Requester, scheme: Str, url: Str) void {
    comptime gate(.protocol_handlers, "registerProtocolHandler");
    return impl.registerProtocolHandler(browser, requester, scheme, url);
}

// ---- 6.10.8 Location, sensors and device state ----

pub const PositionOptions = extern struct {
    enable_high_accuracy: bool = false,
    timeout_ms: u32 = std.math.maxInt(u32),
    maximum_age_ms: u32 = 0,
};

pub const PositionErrorCode = enum(u8) { none, permission_denied, position_unavailable, timeout };

/// A position (GeolocationCoordinates) or its error.
pub const PositionResult = extern struct {
    error_code: PositionErrorCode = .none,
    latitude: f64 = 0,
    longitude: f64 = 0,
    accuracy: f64 = 0,
    /// NaN: not available.
    altitude: f64 = std.math.nan(f64),
    altitude_accuracy: f64 = std.math.nan(f64),
    heading: f64 = std.math.nan(f64),
    speed: f64 = std.math.nan(f64),
    timestamp: WallTime = .{ .ns_since_epoch = 0 },
};

pub const WatchId = extern struct {
    id: u64,
};

pub inline fn currentPosition(browser: *BrowserPlatform, requester: *const Requester, options: *const PositionOptions, reply: Reply(PositionResult)) void {
    comptime gate(.geolocation, "currentPosition");
    return impl.currentPosition(browser, requester, options, reply);
}

/// Positions arrive as `position` events.
pub inline fn watchPosition(browser: *BrowserPlatform, requester: *const Requester, options: *const PositionOptions) Error!WatchId {
    comptime gate(.geolocation, "watchPosition");
    return impl.watchPosition(browser, requester, options);
}

pub inline fn clearWatch(browser: *BrowserPlatform, id: WatchId) void {
    comptime gate(.geolocation, "clearWatch");
    return impl.clearWatch(browser, id);
}

pub const SensorType = enum(u8) { accelerometer, linear_acceleration, gravity, gyroscope, magnetometer, ambient_light, absolute_orientation, relative_orientation, proximity, geolocation };

/// Readings arrive as `sensor_reading` events. OWNED until `stopSensor`.
pub inline fn startSensor(browser: *BrowserPlatform, requester: *const Requester, sensor_type: SensorType, frequency: f64) Error!*SensorHandle {
    comptime gate(.sensors, "startSensor");
    return impl.startSensor(browser, requester, sensor_type, frequency);
}

pub inline fn stopSensor(sensor: *SensorHandle) void {
    comptime gate(.sensors, "stopSensor");
    return impl.stopSensor(sensor);
}

/// Readings arrive as `orientation` events.
pub inline fn startDeviceOrientation(browser: *BrowserPlatform, requester: *const Requester) Error!void {
    comptime gate(.device_orientation, "startDeviceOrientation");
    return impl.startDeviceOrientation(browser, requester);
}

pub inline fn stopDeviceOrientation(browser: *BrowserPlatform) void {
    comptime gate(.device_orientation, "stopDeviceOrientation");
    return impl.stopDeviceOrientation(browser);
}

pub const BatteryStatus = extern struct {
    charging: bool = true,
    /// Seconds; +inf: unknown.
    charging_time: f64 = 0,
    discharging_time: f64 = std.math.inf(f64),
    level: f64 = 1.0,
};

/// Changes arrive as `battery_changed`.
pub inline fn batteryStatus(browser: *BrowserPlatform) BatteryStatus {
    comptime gate(.battery, "batteryStatus");
    return impl.batteryStatus(browser);
}

/// Vibration's "perform vibration"; false: no vibration mechanism.
pub inline fn vibrate(browser: *BrowserPlatform, pattern: []const u32) bool {
    comptime gate(.vibration, "vibrate");
    return impl.vibrate(browser, pattern);
}

pub const ConnectionType = enum(u8) { unknown, bluetooth, cellular, ethernet, none, wifi, wimax, other };

pub const ConnectionInfo = extern struct {
    connection_type: ConnectionType = .unknown,
    effective_type: Str = .{},
    downlink_mbps: f64 = 0,
    rtt_ms: u32 = 0,
    save_data: bool = false,
};

pub inline fn connectionInfo(browser: *BrowserPlatform) ConnectionInfo {
    comptime gate(.network_information, "connectionInfo");
    return impl.connectionInfo(browser);
}

pub const PressureSource = enum(u8) { cpu };

pub const PressureObserverId = extern struct {
    id: u64,
};

/// Readings arrive as `pressure_changed`.
pub inline fn startPressureObserver(browser: *BrowserPlatform, requester: *const Requester, source: PressureSource, sample_interval_ms: u32) Error!PressureObserverId {
    comptime gate(.compute_pressure, "startPressureObserver");
    return impl.startPressureObserver(browser, requester, source, sample_interval_ms);
}

pub inline fn stopPressureObserver(browser: *BrowserPlatform, id: PressureObserverId) void {
    comptime gate(.compute_pressure, "stopPressureObserver");
    return impl.stopPressureObserver(browser, id);
}

pub const Posture = enum(u8) { continuous, folded };

pub inline fn devicePosture(browser: *BrowserPlatform) Posture {
    comptime gate(.device_posture, "devicePosture");
    return impl.devicePosture(browser);
}

pub const IdleDetectorId = extern struct {
    id: u64,
};

/// States arrive as `idle_changed`.
pub inline fn startIdleDetection(browser: *BrowserPlatform, requester: *const Requester, threshold_ms: u64) Error!IdleDetectorId {
    comptime gate(.idle_detection, "startIdleDetection");
    return impl.startIdleDetection(browser, requester, threshold_ms);
}

pub inline fn stopIdleDetection(browser: *BrowserPlatform, id: IdleDetectorId) void {
    comptime gate(.idle_detection, "stopIdleDetection");
    return impl.stopIdleDetection(browser, id);
}

// ---- 6.10.9 Devices [usb, hid, serial, bluetooth, nfc, midi, gamepad] ----

pub const DeviceKind = enum(u8) { usb, hid, serial, bluetooth, nfc, midi };

pub const DeviceId = extern struct {
    id: u64,
};

/// A requestDevice / requestPort filter set: each filter's fields, as
/// key=value strings in the order the page gave them.
pub const DeviceFilters = extern struct {
    filters: StrList = .{},
    exclusion_filters: StrList = .{},
};

pub const DeviceInfo = extern struct {
    id: DeviceId,
    kind: DeviceKind,
    name: Str = .{},
    vendor_id: u16 = 0,
    product_id: u16 = 0,
};

pub const DeviceChoice = extern struct {
    chosen: bool,
    device: DeviceInfo,
};

pub const DeviceList = extern struct {
    ptr: [*]const DeviceInfo,
    len: usize,
};

pub const OpenedDevice = extern struct {
    handle: *DeviceHandle,
};

/// One request shape for every device kind: `operation` names it (a USB
/// control/bulk/interrupt/isochronous transfer, a HID report, a serial
/// read/write/signal, a GATT read/write/notify, an NFC read/write, a MIDI
/// send), with its parameters and data.
pub const DeviceRequest = extern struct {
    operation: Str,
    parameters: StrList = .{},
    data: Bytes = .{},
    length: u32 = 0,
};

pub const DeviceResponse = extern struct {
    status: Str = .{},
    data: Bytes = .{},
};

pub const GamepadState = extern struct {
    index: u32,
    connected: bool,
    id: [64]u8 = @as([64]u8, @splat(0)),
    timestamp: Instant = .{ .ns = 0 },
    axes: [8]f64 = @as([8]f64, @splat(0)),
    axis_count: u32 = 0,
    buttons: [32]f64 = @as([32]f64, @splat(0)),
    button_count: u32 = 0,
};

/// The chooser: requestDevice / requestPort / Bluetooth requestDevice.
pub inline fn chooseDevice(browser: *BrowserPlatform, requester: *const Requester, kind: DeviceKind, filters: *const DeviceFilters, reply: Reply(DeviceChoice)) void {
    comptime gateAny(&.{ .usb, .hid, .serial, .bluetooth, .nfc, .midi }, "chooseDevice");
    return impl.chooseDevice(browser, requester, kind, filters, reply);
}

/// getDevices() / getPorts().
pub inline fn grantedDevices(browser: *BrowserPlatform, requester: *const Requester, kind: DeviceKind, reply: Reply(DeviceList)) void {
    comptime gateAny(&.{ .usb, .hid, .serial, .bluetooth, .nfc, .midi }, "grantedDevices");
    return impl.grantedDevices(browser, requester, kind, reply);
}

/// OWNED from delivery until `closeDevice`.
pub inline fn openDevice(browser: *BrowserPlatform, device: DeviceId, reply: Reply(OpenedDevice)) void {
    comptime gateAny(&.{ .usb, .hid, .serial, .bluetooth, .nfc, .midi }, "openDevice");
    return impl.openDevice(browser, device, reply);
}

pub inline fn closeDevice(handle: *DeviceHandle) void {
    comptime gateAny(&.{ .usb, .hid, .serial, .bluetooth, .nfc, .midi }, "closeDevice");
    return impl.closeDevice(handle);
}

/// Input (reports, notifications, readings, messages, disconnects) arrives as
/// `device_event`s.
pub inline fn deviceRequest(handle: *DeviceHandle, request: *const DeviceRequest, reply: Reply(DeviceResponse)) void {
    comptime gateAny(&.{ .usb, .hid, .serial, .bluetooth, .nfc, .midi }, "deviceRequest");
    return impl.deviceRequest(handle, request, reply);
}

/// Gamepad API snapshot into `out`; the count written.
pub inline fn gamepads(browser: *BrowserPlatform, out: []GamepadState) usize {
    comptime gate(.gamepad, "gamepads");
    return impl.gamepads(browser, out);
}

// ---- 6.10.10 Payments, credentials, sharing, input and UI ----

pub const PaymentId = extern struct {
    id: u64,
};

/// A PaymentRequest, its method data and details serialized as JSON.
pub const PaymentRequestData = extern struct {
    id: PaymentId,
    method_data_json: Str,
    details_json: Str,
    options_json: Str = .{},
};

pub const PaymentResponse = extern struct {
    method_name: Str,
    details_json: Str,
};

pub const PaymentComplete = enum(u8) { unknown, success, fail };

pub inline fn canMakePayment(browser: *BrowserPlatform, requester: *const Requester, request: *const PaymentRequestData, reply: Reply(bool)) void {
    comptime gate(.payment, "canMakePayment");
    return impl.canMakePayment(browser, requester, request, reply);
}

pub inline fn showPayment(browser: *BrowserPlatform, requester: *const Requester, request: *const PaymentRequestData, reply: Reply(PaymentResponse)) void {
    comptime gate(.payment, "showPayment");
    return impl.showPayment(browser, requester, request, reply);
}

pub inline fn completePayment(browser: *BrowserPlatform, id: PaymentId, result: PaymentComplete, reply: Reply(Unit)) void {
    comptime gate(.payment, "completePayment");
    return impl.completePayment(browser, id, result, reply);
}

pub inline fn abortPayment(browser: *BrowserPlatform, id: PaymentId, reply: Reply(bool)) void {
    comptime gate(.payment, "abortPayment");
    return impl.abortPayment(browser, id, reply);
}

/// WebAuthn options and results, as their JSON serializations
/// (PublicKeyCredential's toJSON / parse*OptionsFromJSON shapes).
pub const CredentialOptions = extern struct {
    options_json: Str,
};

pub const CredentialResult = extern struct {
    credential_json: Str,
};

pub inline fn createCredential(browser: *BrowserPlatform, requester: *const Requester, options: *const CredentialOptions, reply: Reply(CredentialResult)) void {
    comptime gate(.webauthn, "createCredential");
    return impl.createCredential(browser, requester, options, reply);
}

pub inline fn getCredential(browser: *BrowserPlatform, requester: *const Requester, options: *const CredentialOptions, reply: Reply(CredentialResult)) void {
    comptime gate(.webauthn, "getCredential");
    return impl.getCredential(browser, requester, options, reply);
}

pub inline fn platformAuthenticatorAvailable(browser: *BrowserPlatform, reply: Reply(bool)) void {
    comptime gate(.webauthn, "platformAuthenticatorAvailable");
    return impl.platformAuthenticatorAvailable(browser, reply);
}

/// FedCM / Digital Credentials request and token, as JSON.
pub const IdentityRequest = extern struct {
    request_json: Str,
};

pub const IdentityCredential = extern struct {
    token: Str,
};

pub inline fn requestIdentityCredential(browser: *BrowserPlatform, requester: *const Requester, request: *const IdentityRequest, reply: Reply(IdentityCredential)) void {
    comptime gate(.identity_credentials, "requestIdentityCredential");
    return impl.requestIdentityCredential(browser, requester, request, reply);
}

/// Web Share data; files as picked-file tokens.
pub const ShareData = extern struct {
    title: Str = .{},
    text: Str = .{},
    url: Str = .{},
    file_count: u32 = 0,
};

pub inline fn canShare(browser: *BrowserPlatform, data: *const ShareData) bool {
    comptime gate(.share, "canShare");
    return impl.canShare(browser, data);
}

pub inline fn share(browser: *BrowserPlatform, requester: *const Requester, data: *const ShareData, reply: Reply(bool)) void {
    comptime gate(.share, "share");
    return impl.share(browser, requester, data, reply);
}

pub const ContactPropertyList = extern struct {
    /// "address", "email", "icon", "name", "tel".
    properties: StrList,
};

pub const ContactsRequest = extern struct {
    properties: StrList,
    multiple: bool = false,
};

/// The selected contacts as JSON (ContactInfo dictionaries).
pub const ContactList = extern struct {
    contacts_json: Str,
};

pub inline fn contactProperties(browser: *BrowserPlatform, reply: Reply(ContactPropertyList)) void {
    comptime gate(.contacts, "contactProperties");
    return impl.contactProperties(browser, reply);
}

pub inline fn selectContacts(browser: *BrowserPlatform, requester: *const Requester, request: *const ContactsRequest, reply: Reply(ContactList)) void {
    comptime gate(.contacts, "selectContacts");
    return impl.selectContacts(browser, requester, request, reply);
}

/// Fullscreen API: whether the tab went fullscreen.
pub inline fn requestFullscreen(browser: *BrowserPlatform, requester: *const Requester, tab: TabId, reply: Reply(bool)) void {
    comptime gate(.fullscreen, "requestFullscreen");
    return impl.requestFullscreen(browser, requester, tab, reply);
}

pub inline fn exitFullscreen(browser: *BrowserPlatform, tab: TabId) void {
    comptime gate(.fullscreen, "exitFullscreen");
    return impl.exitFullscreen(browser, tab);
}

pub inline fn requestPointerLock(browser: *BrowserPlatform, requester: *const Requester, reply: Reply(bool)) void {
    comptime gate(.pointer_lock, "requestPointerLock");
    return impl.requestPointerLock(browser, requester, reply);
}

pub inline fn exitPointerLock(browser: *BrowserPlatform, tab: TabId) void {
    comptime gate(.pointer_lock, "exitPointerLock");
    return impl.exitPointerLock(browser, tab);
}

/// Keyboard Lock; `keys` empty: every key.
pub inline fn lockKeys(browser: *BrowserPlatform, requester: *const Requester, keys: StrList, reply: Reply(Unit)) void {
    comptime gate(.keyboard_lock, "lockKeys");
    return impl.lockKeys(browser, requester, keys, reply);
}

pub inline fn unlockKeys(browser: *BrowserPlatform, tab: TabId) void {
    comptime gate(.keyboard_lock, "unlockKeys");
    return impl.unlockKeys(browser, tab);
}

pub const KeyboardMapEntry = extern struct {
    code: Str,
    key: Str,
};

pub const KeyboardMap = extern struct {
    ptr: [*]const KeyboardMapEntry,
    len: usize,
};

pub inline fn keyboardLayoutMap(browser: *BrowserPlatform, reply: Reply(KeyboardMap)) void {
    comptime gate(.keyboard_map, "keyboardLayoutMap");
    return impl.keyboardLayoutMap(browser, reply);
}

pub const WakeLockType = enum(u8) { screen };

pub const WakeLockId = extern struct {
    id: u64,
};

/// Screen Wake Lock.
pub inline fn requestWakeLock(browser: *BrowserPlatform, requester: *const Requester, kind: WakeLockType, reply: Reply(WakeLockId)) void {
    comptime gate(.wake_lock, "requestWakeLock");
    return impl.requestWakeLock(browser, requester, kind, reply);
}

pub inline fn releaseWakeLock(browser: *BrowserPlatform, id: WakeLockId) void {
    comptime gate(.wake_lock, "releaseWakeLock");
    return impl.releaseWakeLock(browser, id);
}

pub const EyeDropperResult = extern struct {
    /// sRGBHex, "#rrggbb".
    srgb_hex: [8]u8,
};

pub inline fn openEyeDropper(browser: *BrowserPlatform, requester: *const Requester, reply: Reply(EyeDropperResult)) void {
    comptime gate(.eyedropper, "openEyeDropper");
    return impl.openEyeDropper(browser, requester, reply);
}

pub const FontData = extern struct {
    postscript_name: Str,
    full_name: Str,
    family: Str,
    style: Str,
};

pub const FontList = extern struct {
    ptr: [*]const FontData,
    len: usize,
};

/// Local Font Access.
pub inline fn queryLocalFonts(browser: *BrowserPlatform, requester: *const Requester, reply: Reply(FontList)) void {
    comptime gate(.local_fonts, "queryLocalFonts");
    return impl.queryLocalFonts(browser, requester, reply);
}

/// VirtualKeyboard; geometry arrives as `virtual_keyboard_geometry`.
pub inline fn showVirtualKeyboard(browser: *BrowserPlatform, tab: TabId) void {
    comptime gate(.virtual_keyboard, "showVirtualKeyboard");
    return impl.showVirtualKeyboard(browser, tab);
}

pub inline fn hideVirtualKeyboard(browser: *BrowserPlatform, tab: TabId) void {
    comptime gate(.virtual_keyboard, "hideVirtualKeyboard");
    return impl.hideVirtualKeyboard(browser, tab);
}

// ============================================================================
// 6.11 Address space [address_space]
// ============================================================================
//
// Reserved address space, committed and decommitted in place: the pages a
// Browser's own heap is made of (tmp/redesign/node-memory-architecture.md
// 6.6, as amended by node-memory-plan-v2.md). Each Browser reserves one range
// aligned to its size; its node cage, its general pools and its allocator
// metadata are parts of it (runtime.BrowserScope.Heap). The model is
// PartitionAlloc's page allocator (base/allocator/partition_allocator/src/
// partition_alloc/page_allocator.h, page_allocator_internals_posix.h at
// Chromium 145): reserve inaccessible, commit by changing protection, decommit
// by discarding in place, never unmapping a part while the range lives - as
// V8 takes its pages from the embedder's v8::PageAllocator.
//
// Offsets and lengths are multiples of `pageSize()`, which is a run-time value
// on aarch64-linux (4-64 KiB): nothing here assumes a page size at compile
// time. Every operation may be called from any thread; the ranges are the
// caller's, and two threads never operate on one page at once.
//
// Gated on `address_space`, a capability no page sees: Crane's own platforms
// (darwin, linux, testing) all have it; kit/headless answers
// `error.NotSupported`, and a Browser on a platform without it fails
// `Browser.init` cleanly (runtime.BrowserScope.reserveHeap).

/// What a reserved range is for. The OS's tools show the range under it -
/// darwin's VM tag (vmmap and footprint: "App-Specific Tag 1" to "4", tags 240
/// to 243, beside Chrome's 251-255 and V8's 255), Linux's VMA name
/// (`[anon:crane-node-cage]` in /proc/<pid>/maps, Linux 5.17 and later) - and
/// on Linux it decides the range's transparent huge pages.
pub const AddressLabel = enum(u8) {
    /// A Browser's node cage: every compressed link decodes into it. Linux
    /// also excludes it from transparent huge pages (MADV_NOHUGEPAGE: a
    /// sparse class-stable pool costs 2 MiB per touched super page under THP
    /// `always`, and khugepaged undoes span decommit; oss review R4).
    node_cage = 0,
    /// Pointer-bearing Crane structs: the objects pool.
    objects = 1,
    /// Page-controlled bytes: text, attribute values, bodies.
    bytes = 2,
    /// The heap's own metadata - header, span table, free bitmaps, the
    /// Browser's tables - outside the cage, where no link decodes (oss R1).
    heap_metadata = 3,
};

/// A reserved range: `base` is a multiple of the alignment it was reserved
/// with (plus its alignment offset), `size` a multiple of `pageSize()`.
pub const AddressRange = extern struct {
    base: usize,
    size: usize,
};

/// What a committed page may be used for.
pub const PageAccess = enum(u8) { none = 0, read = 1, read_write = 2 };

/// The OS page size: the unit of every offset and length in this group. Read
/// at run time (std.heap.pageSize): 16 KiB on Apple silicon, 4 KiB on x86-64,
/// 4 to 64 KiB on aarch64-linux. Any thread.
pub inline fn pageSize() usize {
    comptime gate(.address_space, "pageSize");
    return impl.pageSize();
}

/// Reserve `size` bytes of address space, inaccessible and uncommitted, whose
/// `base` is `alignment_offset` above a multiple of `alignment` (a power of
/// two, at least `pageSize()`; the offset a page multiple below it). Named
/// `label` in the OS's tools. Exact-size hints first - random aligned
/// addresses, so consecutive reservations do not land where the last one was
/// released (oss review R12) - then over-reserve and trim, PartitionAlloc's
/// AllocPagesWithAlignOffset. `error.OutOfMemory` when the process's address
/// space (or its RLIMIT_AS) has no room. The result is OWNED by the caller
/// until `releaseAddressSpace`. Any thread.
pub inline fn reserveAddressSpace(size: usize, alignment: usize, alignment_offset: usize, label: AddressLabel) Error!AddressRange {
    comptime gate(.address_space, "reserveAddressSpace");
    return impl.reserveAddressSpace(size, alignment, alignment_offset, label);
}

/// Rename `[offset, offset + length)` of `range` - a part none of whose pages
/// is committed yet - as `label`: a Browser names its cage, metadata and pools
/// once, at reservation, before anything lives there. darwin maps the part
/// again in place with the new tag (MAP_FIXED over its own inaccessible
/// reservation - never over a live page); Linux names the VMA once
/// (PR_SET_VMA_ANON_NAME; absent before Linux 5.17, as in PartitionAlloc) and
/// applies the label's huge-page advice. Best effort: a platform that cannot
/// label leaves the part as it was. Any thread.
pub inline fn labelAddressSpace(range: AddressRange, offset: usize, length: usize, label: AddressLabel) void {
    comptime gate(.address_space, "labelAddressSpace");
    return impl.labelAddressSpace(range, offset, length, label);
}

/// Make `[offset, offset + length)` of `range` readable and writable with its
/// memory accounted again: a part never committed, or one `decommitPages`
/// released (whose contents are then unspecified). Linux: one mprotect, never
/// MAP_FIXED over a live range (oss R24). darwin: mprotect, then
/// MADV_FREE_REUSE - without it a page decommitted with MADV_FREE_REUSABLE and
/// written again stays out of the task's footprint (oss R3, measured: 64 of 64
/// MiB missing), PartitionAlloc's RecommitSystemPages. `error.OutOfMemory`
/// when the OS will not commit (strict overcommit, RLIMIT_DATA). Any thread.
pub inline fn commitPages(range: AddressRange, offset: usize, length: usize) Error!void {
    comptime gate(.address_space, "commitPages");
    return impl.commitPages(range, offset, length);
}

/// Give the memory of `[offset, offset + length)` of `range` back to the OS,
/// keeping the pages reserved and accessible: the next touch reads zero
/// (Linux) or either zero or the old bytes (darwin - write whatever a freed
/// block must say before decommitting it). The part must be committed and
/// readable-and-writable throughout: darwin's MADV_FREE_REUSABLE fails with
/// EPERM on an inaccessible page or a range with one in it and releases
/// nothing, so a caller decommits BEFORE it protects (oss R3; PartitionAlloc
/// discards before it changes protection, "the opposite order resulted in PMF
/// regression on Mac"), and never across a super page it has not committed.
/// darwin: MADV_FREE_REUSABLE, falling back to MADV_DONTNEED when it fails
/// (PartitionAlloc: it "sometimes fails"); Linux: MADV_DONTNEED. An error when
/// the OS refused both. Any thread.
pub inline fn decommitPages(range: AddressRange, offset: usize, length: usize) Error!void {
    comptime gate(.address_space, "decommitPages");
    return impl.decommitPages(range, offset, length);
}

/// Set the access of `[offset, offset + length)` of `range`: the bug-finding
/// build's inaccessible freed spans and released Browsers. Contents are kept;
/// to release memory and make it inaccessible, `decommitPages` first, then
/// this. Any thread.
pub inline fn protectPages(range: AddressRange, offset: usize, length: usize, access: PageAccess) Error!void {
    comptime gate(.address_space, "protectPages");
    return impl.protectPages(range, offset, length, access);
}

/// Return the whole of `range` to the OS, once, at its owner's end. After it,
/// a stale pointer into the range faults until the OS hands the address to a
/// later reservation. Any thread.
pub inline fn releaseAddressSpace(range: AddressRange) void {
    comptime gate(.address_space, "releaseAddressSpace");
    return impl.releaseAddressSpace(range);
}

// ============================================================================
// 6.12 Remote debugging transport [devtools_transport]
// ============================================================================
//
// The Chrome DevTools Protocol's transport (src/devtools; CDP part 1,
// tmp/plans/cdp-part1-design.md 2.1): a TCP listener on the loopback interface
// only - Chrome's DevToolsHttpHandler binds 127.0.0.1 unless told otherwise
// (content/browser/devtools/devtools_http_handler.cc) and Crane never binds
// another address - its accepted connections, and the inherited pipe pair of
// Chrome's --remote-debugging-pipe (devtools_pipe_handler.cc: fd 3 reads, fd
// 4 writes). Blocking calls, made from the remote end's own threads, never
// from a Browser thread: a connection's reader blocks in `devtoolsRead`, its
// writer in `devtoolsWrite`, and `devtoolsShutdown` from another thread ends
// a blocked read of a socket (the connection's end); the acceptor and a pipe's
// reader wait on their descriptor and a `DevtoolsWake` together, with no
// timeout, so an idle remote end makes no syscalls and the waker (the
// server's stop, the connection's end) ends the wait - Chrome's
// DevToolsHttpHandler waits on its IO thread's message loop, whose socket
// watcher wakes only for a connection or a quit task. Darwin and Linux:
// kit/posix. iOS has no remote debugging: kit/headless answers
// `error.NotSupported`.

/// A listening socket, OWNED until `devtoolsCloseListener`. `port` is the
/// port it listens on (the one asked for, or the one the OS chose for 0).
pub const DevtoolsListener = extern struct {
    handle: i64,
    port: u16,
};

/// One end of a byte stream - an accepted connection, or one direction of
/// an inherited pipe. OWNED until `devtoolsClose`.
pub const DevtoolsStream = extern struct {
    handle: i64,
};

/// The two inherited pipe ends of --remote-debugging-pipe.
pub const DevtoolsPipe = extern struct {
    read: DevtoolsStream,
    write: DevtoolsStream,
};

/// What ends a wait of `devtoolsAccept` or `devtoolsReadOrWake` from another
/// thread: once `devtoolsWake` was called on it, every wait on it returns at
/// once (it stays woken). OWNED until `devtoolsWakeClose`. Its descriptors
/// are the platform's.
pub const DevtoolsWake = extern struct {
    read: i64,
    write: i64,
};

/// A new wake, not woken.
pub inline fn devtoolsWakeNew() Error!DevtoolsWake {
    comptime gate(.devtools_transport, "devtoolsWakeNew");
    return impl.devtoolsWakeNew();
}

/// Wake every wait on `wake`, now and later. Any thread.
pub inline fn devtoolsWake(wake: DevtoolsWake) void {
    comptime gate(.devtools_transport, "devtoolsWake");
    return impl.devtoolsWake(wake);
}

/// Release `wake`. Nothing may be waiting on it.
pub inline fn devtoolsWakeClose(wake: DevtoolsWake) void {
    comptime gate(.devtools_transport, "devtoolsWakeClose");
    return impl.devtoolsWakeClose(wake);
}

/// Listen on 127.0.0.1:`port` (0: any free port). `error.Busy` when the
/// port is taken, `error.AccessDenied` when the OS refuses it.
pub inline fn devtoolsListen(port: u16) Error!DevtoolsListener {
    comptime gate(.devtools_transport, "devtoolsListen");
    return impl.devtoolsListen(port);
}

/// Wait for a connection on `listener`, with no timeout, until one comes or
/// `wake` is woken: null then (the caller is stopping). The connection is
/// OWNED by the caller.
pub inline fn devtoolsAccept(listener: DevtoolsListener, wake: DevtoolsWake) Error!?DevtoolsStream {
    comptime gate(.devtools_transport, "devtoolsAccept");
    return impl.devtoolsAccept(listener, wake);
}

/// Read what has arrived, at most `buffer.len` bytes, blocking until
/// something has. 0: the peer closed its end, or `devtoolsShutdown` ended
/// the read.
pub inline fn devtoolsRead(stream: DevtoolsStream, buffer: []u8) Error!usize {
    comptime gate(.devtools_transport, "devtoolsRead");
    return impl.devtoolsRead(stream, buffer);
}

/// `devtoolsRead`, waiting with no timeout until something arrives or
/// `wake` is woken: null then (the caller's connection was shut). The pipe's
/// reader needs it: `devtoolsShutdown` cannot end a read blocked on a pipe
/// (shutdown(2) is for sockets), so the connection's end wakes the reader
/// instead (Chrome's DevToolsPipeHandler never waits for its pipe reader:
/// devtools_pipe_handler.cc PipeIOBase::Shutdown).
pub inline fn devtoolsReadOrWake(stream: DevtoolsStream, buffer: []u8, wake: DevtoolsWake) Error!?usize {
    comptime gate(.devtools_transport, "devtoolsReadOrWake");
    return impl.devtoolsReadOrWake(stream, buffer, wake);
}

/// Write all of `bytes` (BORROWED), blocking until the OS has taken them.
/// `error.Io` when the peer has gone.
pub inline fn devtoolsWrite(stream: DevtoolsStream, bytes: Bytes) Error!void {
    comptime gate(.devtools_transport, "devtoolsWrite");
    return impl.devtoolsWrite(stream, bytes);
}

/// End both directions of `stream` without releasing it: a read blocked in
/// another thread returns 0. Any thread.
pub inline fn devtoolsShutdown(stream: DevtoolsStream) void {
    comptime gate(.devtools_transport, "devtoolsShutdown");
    return impl.devtoolsShutdown(stream);
}

/// Release `stream`. Nothing may be blocked on it.
pub inline fn devtoolsClose(stream: DevtoolsStream) void {
    comptime gate(.devtools_transport, "devtoolsClose");
    return impl.devtoolsClose(stream);
}

/// Stop listening and release `listener`. Nothing may be blocked on it.
pub inline fn devtoolsCloseListener(listener: DevtoolsListener) void {
    comptime gate(.devtools_transport, "devtoolsCloseListener");
    return impl.devtoolsCloseListener(listener);
}

/// Take the pipe pair the process inherited: `read_fd` to read the
/// client's messages from, `write_fd` to write to it (Chrome's 3 and 4).
/// `error.NotFound` when either descriptor is not open.
pub inline fn devtoolsOpenInheritedPipe(read_fd: i32, write_fd: i32) Error!DevtoolsPipe {
    comptime gate(.devtools_transport, "devtoolsOpenInheritedPipe");
    return impl.devtoolsOpenInheritedPipe(read_fd, write_fd);
}

/// An opaque TLS server configuration (certificate chain, private key, cipher
/// policy), OWNED until `devtoolsTlsServerClose`.
pub const DevtoolsTlsServer = opaque {};

/// One accepted TLS connection wrapping a `DevtoolsStream`, OWNED until
/// `devtoolsTlsClose`.
pub const DevtoolsTlsStream = opaque {};

/// Options for `devtoolsTlsServerNew`.
pub const DevtoolsTlsOptions = extern struct {
    /// Host-supplied PEM certificate (and optional chain). Empty: generate an
    /// ephemeral self-signed ECDSA P-256 X.509 v3 certificate for this server.
    cert_pem: Bytes = .empty,
    /// Host-supplied PEM private key (required when `cert_pem` is non-empty).
    key_pem: Bytes = .empty,
    /// Optional host/IP literal to include in the ephemeral certificate's SAN
    /// beside `localhost`, `127.0.0.1` and `::1`. Empty: `"localhost"`.
    common_name: Str = .empty,
};

/// Result of `devtoolsTlsServerNew`: the server handle and the leaf
/// certificate's raw DER SHA-256 fingerprint (for client pinning).
pub const DevtoolsTlsServerInfo = extern struct {
    handle: *DevtoolsTlsServer,
    cert_sha256: [32]u8,
};

/// Listen on `host`:`port` (`host` empty, `"localhost"`, `"127.0.0.1"` or
/// `"::1"` for loopback; any other IPv4/IPv6 literal such as `"0.0.0.0"` or a
/// LAN interface IP for non-loopback; non-IP hostnames are refused with
/// `error.AccessDenied` without DNS). `port` 0 picks any free port. Callers
/// binding a non-loopback address MUST wrap accepted connections in TLS.
pub inline fn devtoolsListenAddress(host: Str, port: u16) Error!DevtoolsListener {
    comptime gate(.devtools_transport, "devtoolsListenAddress");
    return impl.devtoolsListenAddress(host, port);
}

/// Create a TLS 1.2/1.3 server configuration with either host-supplied PEM
/// cert/key or an ephemeral self-signed ECDSA P-256 certificate, returning its
/// SHA-256 DER fingerprint. OWNED by the caller until `devtoolsTlsServerClose`.
pub inline fn devtoolsTlsServerNew(allocator: std.mem.Allocator, options: *const DevtoolsTlsOptions) Error!DevtoolsTlsServerInfo {
    comptime gate(.devtools_transport, "devtoolsTlsServerNew");
    return impl.devtoolsTlsServerNew(allocator, options);
}

/// Release a TLS server configuration. No active `DevtoolsTlsStream` may still
/// reference it.
pub inline fn devtoolsTlsServerClose(server: *DevtoolsTlsServer) void {
    comptime gate(.devtools_transport, "devtoolsTlsServerClose");
    return impl.devtoolsTlsServerClose(server);
}

/// Wrap an accepted TCP `stream` in TLS and run the server handshake, aborting
/// immediately (returning `null`) if `wake` is woken. The caller keeps
/// ownership of the underlying `stream` and closes it after `devtoolsTlsClose`.
pub inline fn devtoolsTlsAccept(allocator: std.mem.Allocator, server: *DevtoolsTlsServer, stream: DevtoolsStream, wake: DevtoolsWake) Error!?*DevtoolsTlsStream {
    comptime gate(.devtools_transport, "devtoolsTlsAccept");
    return impl.devtoolsTlsAccept(allocator, server, stream, wake);
}

/// Read decrypted bytes from `stream`, waiting until data arrives or `wake` is
/// woken (`null` then). Returns `0` on orderly peer close (`close_notify`/EOF).
pub inline fn devtoolsTlsRead(stream: *DevtoolsTlsStream, buffer: []u8, wake: DevtoolsWake) Error!?usize {
    comptime gate(.devtools_transport, "devtoolsTlsRead");
    return impl.devtoolsTlsRead(stream, buffer, wake);
}

/// Encrypt and write all of `bytes` to `stream`.
pub inline fn devtoolsTlsWrite(stream: *DevtoolsTlsStream, bytes: Bytes) Error!void {
    comptime gate(.devtools_transport, "devtoolsTlsWrite");
    return impl.devtoolsTlsWrite(stream, bytes);
}

/// Send TLS `close_notify` (best-effort) and release `stream`. Does not close
/// the underlying `DevtoolsStream`.
pub inline fn devtoolsTlsClose(stream: *DevtoolsTlsStream) void {
    comptime gate(.devtools_transport, "devtoolsTlsClose");
    return impl.devtoolsTlsClose(stream);
}

// ============================================================================
// 7. Platform events
// ============================================================================

pub const PlatformEventKind = enum(u16) {
    screen_changed,
    online_changed,
    languages_changed,
    preferences_changed,
    visibility_changed,
    memory_pressure,
    permission_changed,
    media_devices_changed,
    capture_ended,
    capture_muted,
    notification_event,
    push_message,
    position,
    sensor_reading,
    orientation,
    device_event,
    gamepad_connected,
    battery_changed,
    idle_changed,
    pressure_changed,
    connection_changed,
    key_session_message,
    speech_event,
    virtual_keyboard_geometry,
    window_rect_changed,
};

pub const MemoryPressureLevel = enum(u8) { normal, warning, critical };

pub const NotificationAction = enum(u8) { click, close };

/// What the platform reports unasked. `kind` says which fields are set; the
/// rest are zero. BORROWED for `EventSink.post`.
pub const PlatformEvent = extern struct {
    kind: PlatformEventKind,
    tab: TabId = 0,
    /// online_changed, capture_muted, gamepad_connected: the new value.
    flag: bool = false,
    screen: ScreenInfo = std.mem.zeroes(ScreenInfo),
    preferences: UserPreferences = .{},
    visibility: Visibility = .visible,
    memory_pressure: MemoryPressureLevel = .normal,
    /// permission_changed.
    permission: PermissionDescriptor = .{ .name = .other },
    origin: Str = .{},
    top_level_origin: Str = .{},
    permission_state: PermissionState = .prompt,
    /// capture_ended, capture_muted.
    capture_source: ?*CaptureSource = null,
    /// notification_event.
    notification: NotificationId = .{ .id = 0 },
    notification_action: NotificationAction = .click,
    /// position.
    watch: WatchId = .{ .id = 0 },
    position: PositionResult = .{},
    /// sensor_reading.
    sensor: ?*SensorHandle = null,
    /// device_event.
    device: ?*DeviceHandle = null,
    /// gamepad_connected.
    index: u32 = 0,
    /// window_rect_changed, virtual_keyboard_geometry.
    rect: Rect = .{},
    /// Readings, messages and payloads (sensor values, push data, key session
    /// messages, speech results, device input), BORROWED.
    data: Bytes = .{},
    /// A label for `data` (the event type of a device event, a speech event's
    /// name, a key session's message type).
    detail: Str = .{},
};

/// Crane's receiver for platform events, given to `createBrowserPlatform`.
pub const EventSink = extern struct {
    context: ?*anyopaque,
    /// Any thread. The event is BORROWED for the call; Crane copies it and
    /// queues the steps on the event loops that need it. Never runs script
    /// inside.
    post: *const fn (context: ?*anyopaque, event: *const PlatformEvent) callconv(.c) void,
};

// ============================================================================
// TRANSITIONAL: today's backends, re-exported so their callers keep importing
// `@import("platform")` while the protocol replaces them (the integrator's
// ruling for step 0, 2026-10-09). None of these is part of the contract: each
// goes with the recipes step named beside it, once its replacement is in place
// and tested (decision 15 as changed: nothing old is deleted before that). lint-platform counts every use
// as `platform.<name>` against its baseline, so today's callers are allowed
// and a new one fails. They are std-only except timer_backend, which reads the
// `clock` bridge - the facade's one import beyond its leaf set, until it goes.
// ============================================================================

/// Recipes step 2c (the event loop's wait; step 0 counted it dead).
pub const timer_backend = @import("timer_backend.zig");
/// Recipes step 11 (the clipboard).
pub const clipboard_backend = @import("clipboard_backend.zig");
pub const ClipboardBackend = clipboard_backend.ClipboardBackend;
pub const StubClipboardBackend = clipboard_backend.StubClipboardBackend;
pub const DeniedClipboardBackend = clipboard_backend.DeniedClipboardBackend;
pub const ClipboardFormat = clipboard_backend.ClipboardFormat;
pub const ClipboardItem = clipboard_backend.ClipboardItem;
pub const ClipboardResult = clipboard_backend.ClipboardResult;

// ============================================================================
// The contract, checked
// ============================================================================

comptime {
    @setEvalBranchQuota(200_000);
    checkPlatform(impl);
}

/// Every check the contract makes of a platform's `protocol` namespace: each
/// operation declared with exactly its type, and the declarations of contract
/// 1.3. A third-party platform (-Dplatform-module) is held to the same.
fn checkPlatform(comptime platform: type) void {
    const label = "platform `" ++ (if (@hasDecl(platform, "name")) platform.name else "?") ++ "` (platform_impl.protocol)";
    // 1.3: the declarations.
    for ([_][]const u8{ "name", "capabilities", "identity", "general_memory", "PlatformBrowserOptions" }) |required| {
        if (!@hasDecl(platform, required)) @compileError(label ++ " lacks `" ++ required ++ "` (docs/platform-protocol.md 1.3)");
    }
    if (@TypeOf(platform.name) != []const u8 and !isStringLiteral(@TypeOf(platform.name))) @compileError(label ++ ": `name` must be a []const u8");
    if (@TypeOf(platform.capabilities) != Capabilities) @compileError(label ++ ": `capabilities` must be a platform.Capabilities");
    if (@TypeOf(platform.identity) != Identity) @compileError(label ++ ": `identity` must be a platform.Identity");
    if (@TypeOf(platform.general_memory) != GeneralMemoryPolicy) @compileError(label ++ ": `general_memory` must be a platform.GeneralMemoryPolicy");
    checkBrowserOptions(label, platform.PlatformBrowserOptions);
    // Every public inline function here is an operation.
    const protocol = @This();
    for (@typeInfo(protocol).@"struct".decl_names) |decl_name| {
        const expected = switch (@typeInfo(@TypeOf(@field(protocol, decl_name)))) {
            .@"fn" => |f| f,
            else => continue,
        };
        if (expected.attrs.@"callconv" != .@"inline") continue;
        switch (conformance(platform, decl_name, expected)) {
            .matches => {},
            .missing => @compileError(label ++ " lacks protocol operation `" ++ decl_name ++ "`"),
            .not_a_function => @compileError(label ++ ": `" ++ decl_name ++ "` is not a function"),
            .mistyped => @compileError(label ++ ": `" ++ decl_name ++ "` is " ++
                @typeName(@TypeOf(@field(platform, decl_name))) ++ "; the protocol's signature is " ++ signatureText(expected)),
        }
        // In a test build, compile the implementation's function whole: a stub
        // nothing calls still has to type-check.
        if (@import("builtin").is_test) _ = &@field(platform, decl_name);
    }
}

fn isStringLiteral(comptime T: type) bool {
    return switch (@typeInfo(T)) {
        .pointer => |p| p.size == .one and @typeInfo(p.child) == .array and @typeInfo(p.child).array.child == u8,
        else => false,
    };
}

/// PlatformBrowserOptions: an extern struct whose every field has a default,
/// so `.{}` is valid.
fn checkBrowserOptions(comptime label: []const u8, comptime T: type) void {
    const info = switch (@typeInfo(T)) {
        .@"struct" => |s| s,
        else => @compileError(label ++ ": `PlatformBrowserOptions` must be an extern struct"),
    };
    if (info.layout != .@"extern") @compileError(label ++ ": `PlatformBrowserOptions` must be an extern struct (C-representable, contract 1.4)");
    for (info.field_names, info.field_attrs) |field_name, field_attrs| {
        if (field_attrs.default_value_ptr == null) @compileError(label ++ ": `PlatformBrowserOptions." ++ field_name ++ "` needs a default, so `.{}` is valid");
    }
}

/// How a platform's declaration of one operation compares with the
/// protocol's. A function the comptime check and tests/platform share, so the
/// comparison itself is unit-tested (a compile error cannot be a test's
/// expected outcome).
pub const Conformance = enum { matches, missing, not_a_function, mistyped };

/// Compare `platform`'s declaration `operation` with the protocol's type
/// `expected`: exactly the same parameter and return types, not generic.
pub fn conformance(comptime platform: type, comptime operation: []const u8, comptime expected: std.builtin.Type.Fn) Conformance {
    if (!@hasDecl(platform, operation)) return .missing;
    const actual = switch (@typeInfo(@TypeOf(@field(platform, operation)))) {
        .@"fn" => |f| f,
        else => return .not_a_function,
    };
    if (actual.is_generic or actual.return_type != expected.return_type or actual.param_types.len != expected.param_types.len) return .mistyped;
    for (actual.param_types, expected.param_types) |a, e| {
        if (a != e) return .mistyped;
    }
    return .matches;
}

fn signatureText(comptime f: std.builtin.Type.Fn) []const u8 {
    var text: []const u8 = "fn (";
    for (f.param_types, 0..) |p, i| text = text ++ (if (i == 0) "" else ", ") ++ @typeName(p.?);
    return text ++ ") " ++ @typeName(f.return_type.?);
}
