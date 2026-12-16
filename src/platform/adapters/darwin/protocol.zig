//! The darwin platform: macOS and iOS (docs/platform-protocol.md section 9).
//!
//! Step 0 of the platform protocol: a composition of kit parts implementing
//! today's behaviour - kit/posix for clocks, randomness, threads, files and
//! identity, kit/memory_store for the storage engine, kit/curl's event-loop
//! port, kit/crypto, and kit/headless for every capability offered to pages
//! but these: fonts are native - CoreText behind kit/sfnt (fonts.zig,
//! decision 20); images decode through kit/image_decoding (D1, the user
//! 2026-11-09); the clipboard is kit/memory_clipboard per Browser (D2, the
//! user 2026-11-09), as headless Chrome's. The other native capabilities of
//! the contract (SecTrust, the system SQLite, CommonCrypto, NSPasteboard /
//! UIPasteboard, the OS permission system, the system UI) arrive with their
//! recipes steps, each flipping its constant.
//!
//! The adapter chooses, per capability, between built-in kit code and
//! linking out to the OS (the user, 2026-11-09 21:09 UTC: "The platform
//! itself that is compiled in will decide if these features are built within
//! the platform or dynamically link out to existing capabilities on the
//! platform. For example, the clipboard too."). This is Crane's default
//! platform - what Crane's own browser, the release console, and the
//! production WPT runner compile in - so the capabilities every browser
//! ships are built in here today: image decoding (kit/image_decoding, D1),
//! image encoding (kit/image_encoding: PNG, the integrator 2026-11-12),
//! media decoding (kit/media_decoding: WAV linear PCM, D4) and the
//! clipboard (kit/memory_clipboard per Browser, D2).

const std = @import("std");
const builtin = @import("builtin");
const platform = @import("platform");
const platform_options = @import("platform_options");
const posix = @import("kit_posix");
const headless = @import("kit_headless");
/// The HTML headless renderer's layout (kit/html_layout, protocol 6.9), on
/// with -Dhtml-layout (GitHub #511 batch 1: off by default until batch 2
/// switches its consumers on).
const html_layout = @import("kit_html_layout");
const html_layout_on = platform_options.html_layout;
/// The remote debugging transport (protocol 6.12) over kit/posix's
/// sockets - macOS only: iOS has no remote debugging (kit/headless answers
/// it) - unless devtools_transport is compiled out (`-Dcdp=false`).
const devtools_transport_built_in = builtin.os.tag != .ios and for (platform_options.platform_without) |capability| {
    if (std.mem.eql(u8, capability, "devtools_transport")) break false;
} else true;
const devtools_transport = if (devtools_transport_built_in) posix else headless;
const brotli = @import("kit_brotli");
const inflate = @import("kit_inflate");
const memory_store = @import("kit_memory_store");
const curl = @import("kit_curl");
/// The bundled libcurl is in the link, and with it the zlib build.zig.zon
/// pins (kit/curl/trust.zig `enabled`: the bundled libcurl and its BoringSSL).
const bundled_zlib = curl.share.trust.enabled;
const crypto = @import("kit_crypto");
const browser_state = @import("kit_browser_state");
const memory_clipboard = @import("kit_memory_clipboard");
const memory_pressure = @import("memory_pressure.zig");

/// CoreText (fonts.zig, decision 20), unless font_decoding is compiled out
/// - or this platform is built for another OS, as the conformance test
/// builds every platform on its host.
const font_decoding = builtin.os.tag.isDarwin() and for (platform_options.platform_without) |capability| {
    if (std.mem.eql(u8, capability, "font_decoding")) break false;
} else true;
const fonts = if (font_decoding) @import("fonts.zig") else headless;

/// macOS's TLS trust store: its trust settings domains through
/// Security.framework (trust_anchors.zig, GitHub #132). Not on iOS, which
/// has no trust settings API (kit/headless: no platform anchors, as before),
/// nor when this platform is built for another OS, as the conformance test
/// builds every platform on its host.
const trust_settings = builtin.os.tag == .macos;
const trust_anchors = if (trust_settings) @import("trust_anchors.zig") else headless;

/// kit/image_decoding's built-in decoders - PNG, BMP and GIF in Zig, JPEG and
/// SVG through kit/image_codecs (D1, the user 2026-11-09) - unless
/// image_decoding is compiled out: then kit/headless's answers, every image
/// broken, as the testing platform does.
const image_decoding_built_in = for (platform_options.platform_without) |capability| {
    if (std.mem.eql(u8, capability, "image_decoding")) break false;
} else true;
const image_decoding = if (image_decoding_built_in) @import("kit_image_decoding") else headless;

/// kit/image_encoding's built-in encoder - PNG in Zig, which HTML 4.12.5.5
/// requires (the integrator, 2026-11-12, D1's pattern) - unless
/// image_encoding is compiled out: then kit/headless's answers, every
/// serialization of a bitmap null, as the testing platform does.
const image_encoding_built_in = for (platform_options.platform_without) |capability| {
    if (std.mem.eql(u8, capability, "image_encoding")) break false;
} else true;
const image_encoding = if (image_encoding_built_in) @import("kit_image_encoding") else headless;

/// kit/media_decoding's built-in decoders - WAV linear PCM (D4, the user
/// 2026-11-09) - unless media_decoding is compiled out: then kit/headless's
/// answers, canPlayType "" for every type.
const media_decoding_built_in = for (platform_options.platform_without) |capability| {
    if (std.mem.eql(u8, capability, "media_decoding")) break false;
} else true;
const media_decoding = if (media_decoding_built_in) @import("kit_media_decoding") else headless;

/// Per-Browser state beyond kit/browser_state's, fresh for every Browser:
/// the in-memory clipboard (kit/memory_clipboard; the user's ruling D2,
/// 2026-11-09), as headless Chrome keeps one - components/headless/
/// clipboard/headless_clipboard.cc, a ui::ClipboardNonBacked that
/// headless/lib/browser/headless_browser_main_parts.cc installs. And the
/// Browser's memory-pressure observer (memory_pressure.zig: a DISPATCH_SOURCE_TYPE_MEMORYPRESSURE source), which
/// reports through the Browser's EventSink from `start` until `deinit`.
const Extra = struct {
    /// One live Browser per profile directory (kit/browser_state).
    pub const ProfileLock = posix.ProfileLock;
    /// The stores of a Browser with a profile directory (kit/browser_state):
    /// SQLite on every platform with one (the user's ruling, 2026-11-21).
    pub const persistent_store = @import("kit_sqlite");

    clipboard: memory_clipboard.Clipboard,
    /// The files a host named by path, by token (kit/posix/user_files).
    user_files: posix.user_files.Table,
    memory_pressure: memory_pressure.Observer = .{},
    /// The Browser's layout: a box tree per document (kit/html_layout).
    layout: html_layout.Layout,

    pub fn init(allocator: std.mem.Allocator, options: *const platform.BrowserOptions) error{OutOfMemory}!Extra {
        _ = options;
        return .{ .clipboard = .init(allocator), .user_files = .init(allocator), .layout = .init(allocator) };
    }

    /// kit/browser_state calls this once the state is at its final address.
    pub fn start(self: *Extra, events: platform.EventSink) void {
        self.memory_pressure.start(events);
    }

    pub fn deinit(self: *Extra) void {
        // First: no event is posted once the observer has stopped.
        self.memory_pressure.stop();
        self.clipboard.deinit();
        self.user_files.deinit();
        self.layout.deinit();
    }
};

const State = browser_state.BrowserState(Extra);

fn layoutOf(browser: *platform.BrowserPlatform) *html_layout.Layout {
    return &State.of(browser).extra.layout;
}

const layout_ops = html_layout.Operations(layoutOf);

/// 6.10.3 for files a host names by path: the Browser's kit/posix token
/// table (user_files.zig). A picker's tokens would share it; there is none.
fn openUserFile(browser: *platform.BrowserPlatform, path: platform.Str, reply: platform.Reply(platform.PickedFile)) void {
    State.of(browser).extra.user_files.open(path, reply);
}

fn openUserDirectory(browser: *platform.BrowserPlatform, path: platform.Str, reply: platform.Reply(platform.PickedFiles)) void {
    State.of(browser).extra.user_files.openDirectory(path, reply);
}

fn readUserFile(browser: *platform.BrowserPlatform, file: platform.FileToken, offset: u64, length: u32, mode: platform.PickedFileReadMode, reply: platform.Reply(platform.PickedFileRead)) void {
    State.of(browser).extra.user_files.read(file, offset, length, mode, reply);
}

fn releaseUserFile(browser: *platform.BrowserPlatform, file: platform.FileToken) void {
    State.of(browser).extra.user_files.release(file);
}

/// openMediaDecoder: kit/media_decoding's, with the Browser's allocator.
fn openMedia(browser: *platform.BrowserPlatform, mime: platform.Str) platform.Error!*platform.MediaDecoder {
    if (!media_decoding_built_in) return headless.openMediaDecoder(browser, mime);
    return media_decoding.openMediaDecoder(State.of(browser).allocator, mime);
}

fn clipboardRead(browser: *platform.BrowserPlatform, requester: *const platform.Requester, types: []const platform.Str, reply: platform.Reply(platform.ClipboardItems)) void {
    _ = requester;
    State.of(browser).extra.clipboard.read(types, reply);
}

fn clipboardWrite(browser: *platform.BrowserPlatform, requester: *const platform.Requester, items: *const platform.ClipboardItems, reply: platform.Reply(platform.Unit)) void {
    // The writer's origin goes with the contents: a read reports it.
    State.of(browser).extra.clipboard.write(requester.origin.slice(), items, reply);
}

pub const protocol = struct {
    pub const name = "darwin";

    /// No options of its own: the OS's permission system and native UI need
    /// none (contract 3.2).
    pub const PlatformBrowserOptions = extern struct {};

    pub const identity: platform.Identity = posix.identity;

    /// Crane's built-in objects and bytes pools (allocator-hardening design 4.2).
    pub const general_memory: platform.GeneralMemoryPolicy = .crane_pools;

    /// Today's behaviour, declared. Everything a page asks of a host is
    /// unsupported (kit/headless) until its recipes step builds it, but the
    /// fonts, image decoding and the in-memory clipboard.
    pub const capabilities: platform.Capabilities = blk: {
        var c = headless.capabilities;
        c.brotli = .native; // Pinned RFC 7932 codec; identical on every OS.
        // zlib's inflate for Fetch's gzip and deflate (kit/inflate/zlib.zig):
        // only where the bundled libcurl links the pinned zlib - not with
        // -Dsystem-curl, whose zlib is the system libcurl's own.
        c.deflate_decoding = if (bundled_zlib) .native else .unsupported;
        // Crane's stores persist under a profile directory today.
        c.persistent_storage = .native;
        // Fetch's scheme fetch "file" reads local files today.
        c.file_urls = .native;
        // The vendored nghttp2 (build.zig -Dhttp2, not with -Dsystem-curl).
        c.http2 = if (platform_options.http2) .native else .unsupported;
        // src/platform/memory.zig reads task_info / /proc/self/statm.
        c.resident_memory = .native;
        // Reserved address space for each Browser's heap (6.11): kit/posix.
        c.address_space = .native;
        // The remote debugging transport (6.12): kit/posix's loopback
        // listener and inherited pipes.
        if (devtools_transport_built_in) c.devtools_transport = .native;
        // kit/memory_clipboard per Browser (D2, the user 2026-11-09), as
        // headless Chrome's. Deviation: nothing leaves the Browser and nothing
        // another application copies arrives.
        c.clipboard = .emulated;
        // kit/posix/user_files per Browser: the files a host names by path
        // (userFile, userDirectory - a remote end's DOM.setFileInputFiles),
        // read through their tokens. Deviation: no picker - showFilePicker
        // answers none chosen (kit/headless), so an input's picker is
        // dismissed with `cancel`, and only host-chosen files are selected.
        c.file_picker = .emulated;
        // kit/image_decoding, built in (D1, the user 2026-11-09): PNG, BMP,
        // GIF, JPEG and SVG, the testing platform's decoders.
        if (image_decoding_built_in) c.image_decoding = .native;
        // kit/image_encoding, built in: PNG, the testing platform's encoder.
        if (image_encoding_built_in) c.image_encoding = .native;
        // kit/media_decoding, built in (D4, the user 2026-11-09): WAV linear
        // PCM; WebM, Ogg and MP4 answer "" until a decoder for them exists.
        if (media_decoding_built_in) c.media_decoding = .native;
        // CoreText, after kit/sfnt's sanitizing (fonts.zig).
        if (font_decoding) c.font_decoding = .native;
        // The trust settings domains' anchors and denials on macOS
        // (trust_anchors.zig), Chrome's and Firefox's reading of them.
        if (trust_settings) c.system_trust_store = .native;
        // HTML's PDF viewer supported (the user, 2026-11-14: on in Crane's
        // default platforms, as in Chrome, Firefox and Safari): a PDF in a
        // navigable is the inline PDF viewer document Crane makes; drawing it
        // is the renderer's (6.9), and an embedder without one builds with
        // -Dplatform-without=pdf_viewer.
        c.pdf_viewer = .native;
        // The HTML headless renderer's approximate layout (kit/html_layout,
        // GitHub #511), behind -Dhtml-layout until its consumers are on.
        if (html_layout_on) c.layout = .emulated;
        break :blk c;
    };

    pub const createBrotliDecoder = brotli.createBrotliDecoder;
    pub const decompressBrotli = brotli.decompressBrotli;
    pub const destroyBrotliDecoder = brotli.destroyBrotliDecoder;
    pub const createBrotliEncoder = brotli.createBrotliEncoder;
    pub const compressBrotli = brotli.compressBrotli;
    pub const destroyBrotliEncoder = brotli.destroyBrotliEncoder;
    pub const createDeflateDecoder = if (bundled_zlib) inflate.zlib_inflate.createDeflateDecoder else headless.createDeflateDecoder;
    pub const decompressDeflate = if (bundled_zlib) inflate.zlib_inflate.decompressDeflate else headless.decompressDeflate;
    pub const destroyDeflateDecoder = if (bundled_zlib) inflate.zlib_inflate.destroyDeflateDecoder else headless.destroyDeflateDecoder;
    pub const createBrowserPlatform = State.create;
    pub const destroyBrowserPlatform = State.destroy;
    pub const initializeBeforeThreadCreation = posix.initializeBeforeThreadCreation;
    pub const initializePlatform = posix.initializePlatform;
    pub const deinitializePlatform = posix.deinitializePlatform;
    pub const defaultDataDirectory = posix.defaultDataDirectory;
    pub const defaultLogDirectory = posix.defaultLogDirectory;
    pub const defaultConfigDirectory = posix.defaultConfigDirectory;
    pub const preferredLanguages = posix.preferredLanguages;
    pub const defaultTimeZone = posix.defaultTimeZone;
    pub const localDateTime = posix.localDateTime;
    pub const logicalProcessorCount = posix.logicalProcessorCount;
    pub const deviceMemoryGiB = posix.deviceMemoryGiB;
    pub const residentMemory = posix.residentMemory;
    pub const releaseFreeMemory = posix.releaseFreeMemory;
    pub const monotonicNow = posix.monotonicNow;
    pub const wallNow = posix.wallNow;
    pub const browserClock = posix.browserClock;
    pub const sleepThread = posix.sleepThread;
    pub const fillRandom = posix.fillRandom;
    pub const fillBrowserRandom = posix.fillBrowserRandom;
    pub const spawnThread = posix.spawnThread;
    pub const joinThread = posix.joinThread;
    pub const detachThread = posix.detachThread;
    pub const currentThreadToken = posix.currentThreadToken;
    pub const attachSignalStack = posix.attachSignalStack;
    pub const detachSignalStack = posix.detachSignalStack;
    // 6.11 Address space: kit/posix's, which takes this OS's own path
    // (darwin: a VM tag per label, MADV_FREE_REUSABLE / MADV_FREE_REUSE;
    // Linux: VMA names, MADV_NOHUGEPAGE on the node cage, mprotect-only
    // commit), chosen by the target it is built for.
    pub const pageSize = posix.pageSize;
    pub const reserveAddressSpace = posix.reserveAddressSpace;
    pub const labelAddressSpace = posix.labelAddressSpace;
    pub const commitPages = posix.commitPages;
    pub const decommitPages = posix.decommitPages;
    pub const protectPages = posix.protectPages;
    pub const releaseAddressSpace = posix.releaseAddressSpace;
    pub const makeDirectoryPath = posix.makeDirectoryPath;
    pub const readFile = posix.readFile;
    pub const writeFileAtomic = posix.writeFileAtomic;
    pub const writeFilePrivate = posix.writeFilePrivate;
    pub const readFilePrivate = posix.readFilePrivate;
    pub const realPath = posix.realPath;
    pub const tempDirectory = posix.tempDirectory;
    pub const deleteFile = posix.deleteFile;
    pub const deleteTree = posix.deleteTree;
    pub const fileInfo = posix.fileInfo;
    pub const listDirectory = posix.listDirectory;
    pub const volumeSpace = posix.volumeSpace;
    pub const openStore = State.openStore;
    pub const closeStore = State.closeStore;
    pub const deleteStore = State.deleteStore;
    pub const beginTransaction = State.beginTransaction;
    pub const commitTransaction = State.commitTransaction;
    pub const abortTransaction = State.abortTransaction;
    pub const storeGet = State.storeGet;
    pub const storePut = State.storePut;
    pub const storeDelete = State.storeDelete;
    pub const storeDeleteRange = State.storeDeleteRange;
    pub const openCursor = State.openCursor;
    pub const cursorNext = State.cursorNext;
    pub const closeCursor = State.closeCursor;
    pub const storeSize = State.storeSize;
    pub const hostRequestBlocking = curl.hostRequestBlocking;
    pub const createEventLoopPort = curl.createEventLoopPort;
    pub const destroyEventLoopPort = curl.destroyEventLoopPort;
    pub const pollEventLoopPort = curl.pollEventLoopPort;
    pub const waitEventLoopPort = curl.waitEventLoopPort;
    pub const wakeEventLoopPort = curl.wakeEventLoopPort;
    pub const startTransfer = curl.startTransfer;
    pub const cancelTransfer = curl.cancelTransfer;
    pub const pauseTransfer = curl.pauseTransfer;
    pub const resumeTransfer = curl.resumeTransfer;
    pub const systemTrustAnchors = trust_anchors.systemTrustAnchors;
    pub const openWebSocket = curl.openWebSocket;
    pub const pollWebSocketHandshake = curl.pollWebSocketHandshake;
    pub const receiveWebSocketFrame = curl.receiveWebSocketFrame;
    pub const sendWebSocketFrame = curl.sendWebSocketFrame;
    pub const closeWebSocket = curl.closeWebSocket;
    pub const releaseWebSocket = curl.releaseWebSocket;
    pub const digest = crypto.digest;
    pub const hmacSign = crypto.hmacSign;
    pub const hmacVerify = crypto.hmacVerify;
    pub const hkdf = crypto.hkdf;
    pub const pbkdf2 = crypto.pbkdf2;
    pub const aesEncrypt = crypto.aesEncrypt;
    pub const aesDecrypt = crypto.aesDecrypt;
    pub const ecGenerate = crypto.ecGenerate;
    pub const ecPublicKey = crypto.ecPublicKey;
    pub const ecValidatePublic = crypto.ecValidatePublic;
    pub const ecdsaSign = crypto.ecdsaSign;
    pub const ecdsaVerify = crypto.ecdsaVerify;
    pub const ecdhDerive = crypto.ecdhDerive;
    pub const okpPublicKey = crypto.okpPublicKey;
    pub const ed25519Sign = crypto.ed25519Sign;
    pub const ed25519Verify = crypto.ed25519Verify;
    pub const x25519Derive = crypto.x25519Derive;
    pub const rsaGenerate = crypto.rsaGenerate;
    pub const rsaPublicKey = crypto.rsaPublicKey;
    pub const rsaSign = crypto.rsaSign;
    pub const rsaVerify = crypto.rsaVerify;
    pub const rsaEncrypt = crypto.rsaEncrypt;
    pub const rsaDecrypt = crypto.rsaDecrypt;
    pub const layoutBox = if (html_layout_on) layout_ops.layoutBox else headless.layoutBox;
    pub const clientRects = if (html_layout_on) layout_ops.clientRects else headless.clientRects;
    pub const scrollPosition = headless.scrollPosition;
    pub const setScrollPosition = headless.setScrollPosition;
    pub const hitTest = if (html_layout_on) layout_ops.hitTest else headless.hitTest;
    pub const isRendered = if (html_layout_on) layout_ops.isRendered else headless.isRendered;
    pub const renderedText = if (html_layout_on) layout_ops.renderedText else headless.renderedText;
    pub const viewport = headless.viewport;
    pub const cssEnvironmentVariable = headless.cssEnvironmentVariable;
    pub const cssEnvironmentRevision = headless.cssEnvironmentRevision;
    pub const invalidateLayout = if (html_layout_on) layout_ops.invalidateLayout else headless.invalidateLayout;
    pub const forceLayout = if (html_layout_on) layout_ops.forceLayout else headless.forceLayout;
    pub const setLayoutSource = if (html_layout_on) layout_ops.setLayoutSource else headless.setLayoutSource;
    pub const discardLayout = if (html_layout_on) layout_ops.discardLayout else headless.discardLayout;
    pub const platformPermissionState = headless.platformPermissionState;
    pub const requestPermission = headless.requestPermission;
    pub const cancelRequest = headless.cancelRequest;
    pub const runSimpleDialog = headless.runSimpleDialog;
    pub const printDocument = headless.printDocument;
    pub const createTopLevelTraversable = headless.createTopLevelTraversable;
    pub const traversableChanged = headless.traversableChanged;
    pub const windowRect = headless.windowRect;
    pub const requestWindowRect = headless.requestWindowRect;
    pub const printConsoleMessage = headless.printConsoleMessage;
    pub const showFilePicker = headless.showFilePicker;
    pub const readPickedFile = readUserFile;
    pub const releasePickedFile = releaseUserFile;
    pub const userFile = openUserFile;
    pub const userDirectory = openUserDirectory;
    pub const screenInfo = headless.screenInfo;
    pub const isOnline = headless.isOnline;
    pub const userPreferences = State.userPreferences;
    pub const systemVisibility = headless.systemVisibility;
    pub const displayRefreshInterval = headless.displayRefreshInterval;
    pub const screenDetails = headless.screenDetails;
    pub const mediaCanPlayType = media_decoding.mediaCanPlayType;
    pub const openMediaDecoder = openMedia;
    pub const pushMediaData = media_decoding.pushMediaData;
    pub const mediaVideoSize = media_decoding.mediaVideoSize;
    pub const closeMediaDecoder = media_decoding.closeMediaDecoder;
    pub const imageMimeTypeSupported = image_decoding.imageMimeTypeSupported;
    pub const decodeImage = image_decoding.decodeImage;
    pub const decodeImageMetadata = image_decoding.decodeImageMetadata;
    pub const imageEncodingMimeTypeSupported = image_encoding.imageEncodingMimeTypeSupported;
    pub const encodeImage = image_encoding.encodeImage;
    pub const decodeFont = fonts.decodeFont;
    pub const genericFontFace = fonts.genericFontFace;
    pub const installedFontFace = fonts.installedFontFace;
    pub const localFontFace = fonts.localFontFace;
    pub const systemFont = fonts.systemFont;
    pub const mediaDecodingInfo = headless.mediaDecodingInfo;
    pub const openCodec = headless.openCodec;
    pub const codecInput = headless.codecInput;
    pub const codecFlush = headless.codecFlush;
    pub const closeCodec = headless.closeCodec;
    pub const requestKeySystemAccess = headless.requestKeySystemAccess;
    pub const createKeySession = headless.createKeySession;
    pub const keySessionGenerateRequest = headless.keySessionGenerateRequest;
    pub const keySessionUpdate = headless.keySessionUpdate;
    pub const closeKeySession = headless.closeKeySession;
    pub const enumerateMediaDevices = headless.enumerateMediaDevices;
    pub const openCaptureSource = headless.openCaptureSource;
    pub const captureSettings = headless.captureSettings;
    pub const captureCapabilities = headless.captureCapabilities;
    pub const applyCaptureConstraints = headless.applyCaptureConstraints;
    pub const setCaptureSink = headless.setCaptureSink;
    pub const closeCaptureSource = headless.closeCaptureSource;
    pub const chooseDisplaySurface = headless.chooseDisplaySurface;
    pub const openAudioOutput = headless.openAudioOutput;
    pub const writeAudio = headless.writeAudio;
    pub const audioOutputLatency = headless.audioOutputLatency;
    pub const closeAudioOutput = headless.closeAudioOutput;
    pub const selectAudioOutput = headless.selectAudioOutput;
    pub const speechVoices = headless.speechVoices;
    pub const speak = headless.speak;
    pub const pauseSpeech = headless.pauseSpeech;
    pub const resumeSpeech = headless.resumeSpeech;
    pub const cancelSpeech = headless.cancelSpeech;
    pub const startRecognition = headless.startRecognition;
    pub const stopRecognition = headless.stopRecognition;
    pub const setMediaSession = headless.setMediaSession;
    pub const enterPictureInPicture = headless.enterPictureInPicture;
    pub const exitPictureInPicture = headless.exitPictureInPicture;
    pub const startPresentation = headless.startPresentation;
    pub const watchRemotePlaybackAvailability = headless.watchRemotePlaybackAvailability;
    pub const readClipboard = clipboardRead;
    pub const writeClipboard = clipboardWrite;
    pub const showNotification = headless.showNotification;
    pub const closeNotification = headless.closeNotification;
    pub const maxNotificationActions = headless.maxNotificationActions;
    pub const pushSubscribe = headless.pushSubscribe;
    pub const pushUnsubscribe = headless.pushUnsubscribe;
    pub const pushSubscription = headless.pushSubscription;
    pub const registerBackgroundSync = headless.registerBackgroundSync;
    pub const startBackgroundFetch = headless.startBackgroundFetch;
    pub const setAppBadge = headless.setAppBadge;
    pub const registerProtocolHandler = headless.registerProtocolHandler;
    pub const currentPosition = headless.currentPosition;
    pub const watchPosition = headless.watchPosition;
    pub const clearWatch = headless.clearWatch;
    pub const startSensor = headless.startSensor;
    pub const stopSensor = headless.stopSensor;
    pub const startDeviceOrientation = headless.startDeviceOrientation;
    pub const stopDeviceOrientation = headless.stopDeviceOrientation;
    pub const batteryStatus = headless.batteryStatus;
    pub const vibrate = headless.vibrate;
    pub const connectionInfo = headless.connectionInfo;
    pub const startPressureObserver = headless.startPressureObserver;
    pub const stopPressureObserver = headless.stopPressureObserver;
    pub const devicePosture = headless.devicePosture;
    pub const startIdleDetection = headless.startIdleDetection;
    pub const stopIdleDetection = headless.stopIdleDetection;
    pub const chooseDevice = headless.chooseDevice;
    pub const grantedDevices = headless.grantedDevices;
    pub const openDevice = headless.openDevice;
    pub const closeDevice = headless.closeDevice;
    pub const deviceRequest = headless.deviceRequest;
    pub const gamepads = headless.gamepads;
    pub const canMakePayment = headless.canMakePayment;
    pub const showPayment = headless.showPayment;
    pub const completePayment = headless.completePayment;
    pub const abortPayment = headless.abortPayment;
    pub const createCredential = headless.createCredential;
    pub const getCredential = headless.getCredential;
    pub const platformAuthenticatorAvailable = headless.platformAuthenticatorAvailable;
    pub const requestIdentityCredential = headless.requestIdentityCredential;
    pub const canShare = headless.canShare;
    pub const share = headless.share;
    pub const contactProperties = headless.contactProperties;
    pub const selectContacts = headless.selectContacts;
    pub const requestFullscreen = headless.requestFullscreen;
    pub const exitFullscreen = headless.exitFullscreen;
    pub const requestPointerLock = headless.requestPointerLock;
    pub const exitPointerLock = headless.exitPointerLock;
    pub const lockKeys = headless.lockKeys;
    pub const unlockKeys = headless.unlockKeys;
    pub const keyboardLayoutMap = headless.keyboardLayoutMap;
    pub const requestWakeLock = headless.requestWakeLock;
    pub const releaseWakeLock = headless.releaseWakeLock;
    pub const openEyeDropper = headless.openEyeDropper;
    pub const queryLocalFonts = headless.queryLocalFonts;
    pub const showVirtualKeyboard = headless.showVirtualKeyboard;
    pub const hideVirtualKeyboard = headless.hideVirtualKeyboard;
    pub const devtoolsListen = devtools_transport.devtoolsListen;
    pub const devtoolsWakeNew = devtools_transport.devtoolsWakeNew;
    pub const devtoolsWake = devtools_transport.devtoolsWake;
    pub const devtoolsWakeClose = devtools_transport.devtoolsWakeClose;
    pub const devtoolsAccept = devtools_transport.devtoolsAccept;
    pub const devtoolsRead = devtools_transport.devtoolsRead;
    pub const devtoolsReadOrWake = devtools_transport.devtoolsReadOrWake;
    pub const devtoolsWrite = devtools_transport.devtoolsWrite;
    pub const devtoolsShutdown = devtools_transport.devtoolsShutdown;
    pub const devtoolsClose = devtools_transport.devtoolsClose;
    pub const devtoolsCloseListener = devtools_transport.devtoolsCloseListener;
    pub const devtoolsOpenInheritedPipe = devtools_transport.devtoolsOpenInheritedPipe;
    pub const devtoolsListenAddress = devtools_transport.devtoolsListenAddress;
    pub const devtoolsTlsServerNew = devtools_transport.devtoolsTlsServerNew;
    pub const devtoolsTlsServerClose = devtools_transport.devtoolsTlsServerClose;
    pub const devtoolsTlsAccept = devtools_transport.devtoolsTlsAccept;
    pub const devtoolsTlsRead = devtools_transport.devtoolsTlsRead;
    pub const devtoolsTlsWrite = devtools_transport.devtoolsTlsWrite;
    pub const devtoolsTlsClose = devtools_transport.devtoolsTlsClose;
};
