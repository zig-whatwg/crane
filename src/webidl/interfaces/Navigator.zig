//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const NavigatorImpl = @import("impls").Navigator;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const NavigatorBadge = @import("mixins").NavigatorBadge;
const NavigatorCrossOriginStorage = @import("mixins").NavigatorCrossOriginStorage;
const NavigatorDeviceMemory = @import("mixins").NavigatorDeviceMemory;
const GlobalPrivacyControl = @import("mixins").GlobalPrivacyControl;
const NavigatorID = @import("mixins").NavigatorID;
const NavigatorLanguage = @import("mixins").NavigatorLanguage;
const NavigatorOnLine = @import("mixins").NavigatorOnLine;
const NavigatorContentUtils = @import("mixins").NavigatorContentUtils;
const NavigatorCookies = @import("mixins").NavigatorCookies;
const NavigatorPlugins = @import("mixins").NavigatorPlugins;
const NavigatorConcurrentHardware = @import("mixins").NavigatorConcurrentHardware;
const NavigatorNetworkInformation = @import("mixins").NavigatorNetworkInformation;
const NavigatorStorageBuckets = @import("mixins").NavigatorStorageBuckets;
const NavigatorStorage = @import("mixins").NavigatorStorage;
const NavigatorUA = @import("mixins").NavigatorUA;
const NavigatorLocks = @import("mixins").NavigatorLocks;
const NavigatorAutomationInformation = @import("mixins").NavigatorAutomationInformation;
const NavigatorGPU = @import("mixins").NavigatorGPU;
const NavigatorML = @import("mixins").NavigatorML;
const MimeTypeArray = @import("interfaces").MimeTypeArray;
const UrnOrConfig = @import("typedefs").UrnOrConfig;
const Serial = @import("interfaces").Serial;
const Presentation = @import("interfaces").Presentation;
const HID = @import("interfaces").HID;
const MediaKeySystemAccess = @import("interfaces").MediaKeySystemAccess;
const WebInstallResult = @import("dictionaries").WebInstallResult;
const PreferenceManager = @import("interfaces").PreferenceManager;
const VibratePattern = @import("typedefs").VibratePattern;
const USVString = @import("typedefs").USVString;
const NetworkInformation = @import("interfaces").NetworkInformation;
const ML = @import("interfaces").ML;
const BatteryManager = @import("interfaces").BatteryManager;
const StorageBucketManager = @import("interfaces").StorageBucketManager;
const BodyInit = @import("typedefs").BodyInit;
const HandwritingRecognizer = @import("interfaces").HandwritingRecognizer;
const MIDIAccess = @import("interfaces").MIDIAccess;
const Attribution = @import("interfaces").Attribution;
const VirtualKeyboard = @import("interfaces").VirtualKeyboard;
const AutoplayPolicy = @import("enums").AutoplayPolicy;
const Scheduling = @import("interfaces").Scheduling;
const ShareData = @import("dictionaries").ShareData;
const Clipboard = @import("interfaces").Clipboard;
const HandwritingModelConstraint = @import("dictionaries").HandwritingModelConstraint;
const CrossOriginStorageManager = @import("interfaces").CrossOriginStorageManager;
const StorageManager = @import("interfaces").StorageManager;
const MediaKeySystemConfiguration = @import("dictionaries").MediaKeySystemConfiguration;
const AudioSession = @import("interfaces").AudioSession;
const CredentialsContainer = @import("interfaces").CredentialsContainer;
const ServiceWorkerContainer = @import("interfaces").ServiceWorkerContainer;
const HTMLMediaElement = @import("interfaces").HTMLMediaElement;
const MediaDevices = @import("interfaces").MediaDevices;
const DOMString = @import("typedefs").DOMString;
const Permissions = @import("interfaces").Permissions;
const NavigatorManagedData = @import("interfaces").NavigatorManagedData;
const LockManager = @import("interfaces").LockManager;
const AudioContext = @import("interfaces").AudioContext;
const HandwritingRecognizerQueryResult = @import("dictionaries").HandwritingRecognizerQueryResult;
const ContactsManager = @import("interfaces").ContactsManager;
const DevicePosture = @import("interfaces").DevicePosture;
const Geolocation = @import("interfaces").Geolocation;
const PluginArray = @import("interfaces").PluginArray;
const NavigatorUAData = @import("interfaces").NavigatorUAData;
const WakeLock = @import("interfaces").WakeLock;
const GPU = @import("interfaces").GPU;
const MediaSession = @import("interfaces").MediaSession;
const NavigatorLogin = @import("interfaces").NavigatorLogin;
const Bluetooth = @import("interfaces").Bluetooth;
const EpubReadingSystem = @import("interfaces").EpubReadingSystem;
const USB = @import("interfaces").USB;
const AutoplayPolicyMediaType = @import("enums").AutoplayPolicyMediaType;
const MIDIOptions = @import("dictionaries").MIDIOptions;
const Ink = @import("interfaces").Ink;
const XRSystem = @import("interfaces").XRSystem;
const Keyboard = @import("interfaces").Keyboard;
const WindowControlsOverlay = @import("interfaces").WindowControlsOverlay;
const UserActivation = @import("interfaces").UserActivation;
const MediaCapabilities = @import("interfaces").MediaCapabilities;
const InstallParams = @import("dictionaries").InstallParams;

pub const Navigator = struct {
    pub const Meta = struct {
        pub const name = "Navigator";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{
            NavigatorBadge,
            NavigatorCrossOriginStorage,
            NavigatorDeviceMemory,
            GlobalPrivacyControl,
            NavigatorID,
            NavigatorLanguage,
            NavigatorOnLine,
            NavigatorContentUtils,
            NavigatorCookies,
            NavigatorPlugins,
            NavigatorConcurrentHardware,
            NavigatorNetworkInformation,
            NavigatorStorageBuckets,
            NavigatorStorage,
            NavigatorUA,
            NavigatorLocks,
            NavigatorAutomationInformation,
            NavigatorGPU,
            NavigatorML,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("Navigator", implemented, .{
            .{ "attribution", "get_attribution", null },
            .{ "audioSession", "get_audioSession", null },
            .{ "bluetooth", "get_bluetooth", null },
            .{ "clipboard", "get_clipboard", null },
            .{ "contacts", "get_contacts", null },
            .{ "cpuPerformance", "get_cpuPerformance", null },
            .{ "credentials", "get_credentials", null },
            .{ "devicePosture", "get_devicePosture", null },
            .{ "epubReadingSystem", "get_epubReadingSystem", null },
            .{ "geolocation", "get_geolocation", null },
            .{ "hid", "get_hid", null },
            .{ "userActivation", "get_userActivation", null },
            .{ "ink", "get_ink", null },
            .{ "scheduling", "get_scheduling", null },
            .{ "keyboard", "get_keyboard", null },
            .{ "login", "get_login", null },
            .{ "managed", "get_managed", null },
            .{ "mediaCapabilities", "get_mediaCapabilities", null },
            .{ "mediaDevices", "get_mediaDevices", null },
            .{ "preferences", "get_preferences", null },
            .{ "mediaSession", "get_mediaSession", null },
            .{ "permissions", "get_permissions", null },
            .{ "maxTouchPoints", "get_maxTouchPoints", null },
            .{ "presentation", "get_presentation", null },
            .{ "wakeLock", "get_wakeLock", null },
            .{ "serial", "get_serial", null },
            .{ "serviceWorker", "get_serviceWorker", null },
            .{ "usb", "get_usb", null },
            .{ "virtualKeyboard", "get_virtualKeyboard", null },
            .{ "xr", "get_xr", null },
            .{ "windowControlsOverlay", "get_windowControlsOverlay", null },
            .{ "crossOriginStorage", "get_crossOriginStorage", null },
            .{ "deviceMemory", "get_deviceMemory", null },
            .{ "globalPrivacyControl", "get_globalPrivacyControl", null },
            .{ "appCodeName", "get_appCodeName", null },
            .{ "appName", "get_appName", null },
            .{ "appVersion", "get_appVersion", null },
            .{ "platform", "get_platform", null },
            .{ "product", "get_product", null },
            .{ "productSub", "get_productSub", null },
            .{ "userAgent", "get_userAgent", null },
            .{ "vendor", "get_vendor", null },
            .{ "vendorSub", "get_vendorSub", null },
            .{ "oscpu", "get_oscpu", null },
            .{ "language", "get_language", null },
            .{ "languages", "get_languages", null },
            .{ "onLine", "get_onLine", null },
            .{ "cookieEnabled", "get_cookieEnabled", null },
            .{ "plugins", "get_plugins", null },
            .{ "mimeTypes", "get_mimeTypes", null },
            .{ "pdfViewerEnabled", "get_pdfViewerEnabled", null },
            .{ "hardwareConcurrency", "get_hardwareConcurrency", null },
            .{ "connection", "get_connection", null },
            .{ "storageBuckets", "get_storageBuckets", null },
            .{ "storage", "get_storage", null },
            .{ "userAgentData", "get_userAgentData", null },
            .{ "locks", "get_locks", null },
            .{ "webdriver", "get_webdriver", null },
            .{ "gpu", "get_gpu", null },
            .{ "ml", "get_ml", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "attribution",
            "bluetooth",
            "clipboard",
            "contacts",
            "credentials",
            "devicePosture",
            "epubReadingSystem",
            "geolocation",
            "hid",
            "userActivation",
            "ink",
            "keyboard",
            "managed",
            "mediaCapabilities",
            "mediaDevices",
            "preferences",
            "mediaSession",
            "permissions",
            "presentation",
            "wakeLock",
            "serial",
            "serviceWorker",
            "usb",
            "virtualKeyboard",
            "xr",
            "windowControlsOverlay",
            "crossOriginStorage",
            "plugins",
            "mimeTypes",
            "connection",
            "storageBuckets",
            "storage",
            "gpu",
            "ml",
        };

        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and
        /// the binding gives each isolated world a frozen array of its own.
        pub const frozen_array_attributes = .{
            "languages",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getAutoplayPolicy", "call_getAutoplayPolicy", 1 },
            .{ "getBattery", "call_getBattery", 0 },
            .{ "sendBeacon", "call_sendBeacon", 1 },
            .{ "requestMediaKeySystemAccess", "call_requestMediaKeySystemAccess", 2 },
            .{ "deprecatedReplaceInURN", "call_deprecatedReplaceInURN", 2 },
            .{ "deprecatedURNtoURL", "call_deprecatedURNtoURL", 1 },
            .{ "adAuctionComponents", "call_adAuctionComponents", 1 },
            .{ "getGamepads", "call_getGamepads", 0 },
            .{ "getInstalledRelatedApps", "call_getInstalledRelatedApps", 0 },
            .{ "queryHandwritingRecognizer", "call_queryHandwritingRecognizer", 1 },
            .{ "createHandwritingRecognizer", "call_createHandwritingRecognizer", 1 },
            .{ "install", "call_install", 0 },
            .{ "vibrate", "call_vibrate", 1 },
            .{ "share", "call_share", 0 },
            .{ "canShare", "call_canShare", 0 },
            .{ "requestMIDIAccess", "call_requestMIDIAccess", 0 },
            .{ "setAppBadge", "call_setAppBadge", 0 },
            .{ "clearAppBadge", "call_clearAppBadge", 0 },
            .{ "taintEnabled", "call_taintEnabled", 0 },
            .{ "registerProtocolHandler", "call_registerProtocolHandler", 2 },
            .{ "unregisterProtocolHandler", "call_unregisterProtocolHandler", 2 },
            .{ "javaEnabled", "call_javaEnabled", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getAutoplayPolicy",
            "getBattery",
            "sendBeacon",
            "requestMediaKeySystemAccess",
            "deprecatedReplaceInURN",
            "deprecatedURNtoURL",
            "adAuctionComponents",
            "getGamepads",
            "getInstalledRelatedApps",
            "queryHandwritingRecognizer",
            "createHandwritingRecognizer",
            "install",
            "vibrate",
            "share",
            "canShare",
            "requestMIDIAccess",
            "setAppBadge",
            "clearAppBadge",
            "taintEnabled",
            "registerProtocolHandler",
            "unregisterProtocolHandler",
            "javaEnabled",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("Navigator", implemented, .{
            .{ "attribution", "get_attribution", null },
            .{ "audioSession", "get_audioSession", null },
            .{ "bluetooth", "get_bluetooth", null },
            .{ "clipboard", "get_clipboard", null },
            .{ "contacts", "get_contacts", null },
            .{ "cpuPerformance", "get_cpuPerformance", null },
            .{ "credentials", "get_credentials", null },
            .{ "devicePosture", "get_devicePosture", null },
            .{ "epubReadingSystem", "get_epubReadingSystem", null },
            .{ "geolocation", "get_geolocation", null },
            .{ "hid", "get_hid", null },
            .{ "userActivation", "get_userActivation", null },
            .{ "ink", "get_ink", null },
            .{ "scheduling", "get_scheduling", null },
            .{ "keyboard", "get_keyboard", null },
            .{ "login", "get_login", null },
            .{ "managed", "get_managed", null },
            .{ "mediaCapabilities", "get_mediaCapabilities", null },
            .{ "mediaDevices", "get_mediaDevices", null },
            .{ "preferences", "get_preferences", null },
            .{ "mediaSession", "get_mediaSession", null },
            .{ "permissions", "get_permissions", null },
            .{ "maxTouchPoints", "get_maxTouchPoints", null },
            .{ "presentation", "get_presentation", null },
            .{ "wakeLock", "get_wakeLock", null },
            .{ "serial", "get_serial", null },
            .{ "serviceWorker", "get_serviceWorker", null },
            .{ "usb", "get_usb", null },
            .{ "virtualKeyboard", "get_virtualKeyboard", null },
            .{ "xr", "get_xr", null },
            .{ "windowControlsOverlay", "get_windowControlsOverlay", null },
            .{ "crossOriginStorage", "get_crossOriginStorage", null },
            .{ "deviceMemory", "get_deviceMemory", null },
            .{ "globalPrivacyControl", "get_globalPrivacyControl", null },
            .{ "appCodeName", "get_appCodeName", null },
            .{ "appName", "get_appName", null },
            .{ "appVersion", "get_appVersion", null },
            .{ "platform", "get_platform", null },
            .{ "product", "get_product", null },
            .{ "productSub", "get_productSub", null },
            .{ "userAgent", "get_userAgent", null },
            .{ "vendor", "get_vendor", null },
            .{ "vendorSub", "get_vendorSub", null },
            .{ "oscpu", "get_oscpu", null },
            .{ "language", "get_language", null },
            .{ "languages", "get_languages", null },
            .{ "onLine", "get_onLine", null },
            .{ "cookieEnabled", "get_cookieEnabled", null },
            .{ "plugins", "get_plugins", null },
            .{ "mimeTypes", "get_mimeTypes", null },
            .{ "pdfViewerEnabled", "get_pdfViewerEnabled", null },
            .{ "hardwareConcurrency", "get_hardwareConcurrency", null },
            .{ "connection", "get_connection", null },
            .{ "storageBuckets", "get_storageBuckets", null },
            .{ "storage", "get_storage", null },
            .{ "userAgentData", "get_userAgentData", null },
            .{ "locks", "get_locks", null },
            .{ "webdriver", "get_webdriver", null },
            .{ "gpu", "get_gpu", null },
            .{ "ml", "get_ml", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("Navigator", implemented, .{});

        pub const has_constructor = false;
        pub const unforgeable_members = webidl.exposure.rows(.{.{ implemented.get_epubReadingSystem, "epubReadingSystem" }});

        /// [SecureContext] members - their own, their partial interface's or
        /// their mixin's: hidden in a realm that is not a secure context
        /// (WebIDL 3.3.13).
        pub const secure_context_members = .{
            "attribution",
            "bluetooth",
            "clipboard",
            "contacts",
            "cpuPerformance",
            "credentials",
            "devicePosture",
            "hid",
            "keyboard",
            "login",
            "managed",
            "mediaDevices",
            "preferences",
            "presentation",
            "wakeLock",
            "serial",
            "serviceWorker",
            "usb",
            "virtualKeyboard",
            "xr",
            "windowControlsOverlay",
            "crossOriginStorage",
            "deviceMemory",
            "storageBuckets",
            "storage",
            "userAgentData",
            "locks",
            "gpu",
            "ml",
            "getBattery",
            "requestMediaKeySystemAccess",
            "getInstalledRelatedApps",
            "queryHandwritingRecognizer",
            "createHandwritingRecognizer",
            "install",
            "share",
            "canShare",
            "requestMIDIAccess",
            "setAppBadge",
            "clearAppBadge",
            "registerProtocolHandler",
            "unregisterProtocolHandler",
        };
        /// Member-level [Exposed] overrides; unlisted members inherit the interface.
        pub const exposed_members = .{
            .{ "audioSession", .{"Window"} },
            .{ "contacts", .{"Window"} },
            .{ "cpuPerformance", .{"Window"} },
            .{ "devicePosture", .{"Window"} },
            .{ "ink", .{"Window"} },
            .{ "mediaCapabilities", .{"Window"} },
            .{ "preferences", .{"Window"} },
            .{ "mediaSession", .{"Window"} },
            .{ "permissions", .{"Window"} },
            .{ "serial", .{"Window"} },
            .{ "usb", .{"Window"} },
            .{ "windowControlsOverlay", .{"Window"} },
            .{ "deviceMemory", .{ "Window", "Worker" } },
            .{ "productSub", .{"Window"} },
            .{ "vendor", .{"Window"} },
            .{ "vendorSub", .{"Window"} },
            .{ "oscpu", .{"Window"} },
            .{ "getAutoplayPolicy", .{"Window"} },
            .{ "requestMediaKeySystemAccess", .{"Window"} },
            .{ "getGamepads", .{"Window"} },
            .{ "getInstalledRelatedApps", .{"Window"} },
            .{ "taintEnabled", .{"Window"} },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_attribution: ?*runtime.Instance = null,
            cached_bluetooth: ?*runtime.Instance = null,
            cached_clipboard: ?*runtime.Instance = null,
            cached_contacts: ?*runtime.Instance = null,
            cached_credentials: ?*runtime.Instance = null,
            cached_devicePosture: ?*runtime.Instance = null,
            cached_epubReadingSystem: ?*runtime.Instance = null,
            cached_geolocation: ?*runtime.Instance = null,
            cached_hid: ?*runtime.Instance = null,
            cached_userActivation: ?*runtime.Instance = null,
            cached_ink: ?*runtime.Instance = null,
            cached_keyboard: ?*runtime.Instance = null,
            cached_managed: ?*runtime.Instance = null,
            cached_mediaCapabilities: ?*runtime.Instance = null,
            cached_mediaDevices: ?*runtime.Instance = null,
            cached_preferences: ?*runtime.Instance = null,
            cached_mediaSession: ?*runtime.Instance = null,
            cached_permissions: ?*runtime.Instance = null,
            cached_presentation: ?*runtime.Instance = null,
            cached_wakeLock: ?*runtime.Instance = null,
            cached_serial: ?*runtime.Instance = null,
            cached_serviceWorker: ?*runtime.Instance = null,
            cached_usb: ?*runtime.Instance = null,
            cached_virtualKeyboard: ?*runtime.Instance = null,
            cached_xr: ?*runtime.Instance = null,
            cached_windowControlsOverlay: ?*runtime.Instance = null,
            cached_crossOriginStorage: ?*runtime.Instance = null,
            cached_plugins: ?*runtime.Instance = null,
            cached_mimeTypes: ?*runtime.Instance = null,
            cached_connection: ?*runtime.Instance = null,
            cached_storageBuckets: ?*runtime.Instance = null,
            cached_storage: ?*runtime.Instance = null,
            cached_gpu: ?*runtime.Instance = null,
            cached_ml: ?*runtime.Instance = null,
            _internal: ?*NavigatorImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_appCodeName = if (implemented.get_appCodeName) &get_appCodeName else null,
        .get_appName = if (implemented.get_appName) &get_appName else null,
        .get_appVersion = if (implemented.get_appVersion) &get_appVersion else null,
        .get_attribution = if (implemented.get_attribution) &get_attribution else null,
        .get_audioSession = if (implemented.get_audioSession) &get_audioSession else null,
        .get_bluetooth = if (implemented.get_bluetooth) &get_bluetooth else null,
        .get_clipboard = if (implemented.get_clipboard) &get_clipboard else null,
        .get_connection = if (implemented.get_connection) &get_connection else null,
        .get_contacts = if (implemented.get_contacts) &get_contacts else null,
        .get_cookieEnabled = if (implemented.get_cookieEnabled) &get_cookieEnabled else null,
        .get_cpuPerformance = if (implemented.get_cpuPerformance) &get_cpuPerformance else null,
        .get_credentials = if (implemented.get_credentials) &get_credentials else null,
        .get_crossOriginStorage = if (implemented.get_crossOriginStorage) &get_crossOriginStorage else null,
        .get_deviceMemory = if (implemented.get_deviceMemory) &get_deviceMemory else null,
        .get_devicePosture = if (implemented.get_devicePosture) &get_devicePosture else null,
        .get_epubReadingSystem = if (implemented.get_epubReadingSystem) &get_epubReadingSystem else null,
        .get_geolocation = if (implemented.get_geolocation) &get_geolocation else null,
        .get_globalPrivacyControl = if (implemented.get_globalPrivacyControl) &get_globalPrivacyControl else null,
        .get_gpu = if (implemented.get_gpu) &get_gpu else null,
        .get_hardwareConcurrency = if (implemented.get_hardwareConcurrency) &get_hardwareConcurrency else null,
        .get_hid = if (implemented.get_hid) &get_hid else null,
        .get_ink = if (implemented.get_ink) &get_ink else null,
        .get_keyboard = if (implemented.get_keyboard) &get_keyboard else null,
        .get_language = if (implemented.get_language) &get_language else null,
        .get_languages = if (implemented.get_languages) &get_languages else null,
        .get_locks = if (implemented.get_locks) &get_locks else null,
        .get_login = if (implemented.get_login) &get_login else null,
        .get_managed = if (implemented.get_managed) &get_managed else null,
        .get_maxTouchPoints = if (implemented.get_maxTouchPoints) &get_maxTouchPoints else null,
        .get_mediaCapabilities = if (implemented.get_mediaCapabilities) &get_mediaCapabilities else null,
        .get_mediaDevices = if (implemented.get_mediaDevices) &get_mediaDevices else null,
        .get_mediaSession = if (implemented.get_mediaSession) &get_mediaSession else null,
        .get_mimeTypes = if (implemented.get_mimeTypes) &get_mimeTypes else null,
        .get_ml = if (implemented.get_ml) &get_ml else null,
        .get_onLine = if (implemented.get_onLine) &get_onLine else null,
        .get_oscpu = if (implemented.get_oscpu) &get_oscpu else null,
        .get_pdfViewerEnabled = if (implemented.get_pdfViewerEnabled) &get_pdfViewerEnabled else null,
        .get_permissions = if (implemented.get_permissions) &get_permissions else null,
        .get_platform = if (implemented.get_platform) &get_platform else null,
        .get_plugins = if (implemented.get_plugins) &get_plugins else null,
        .get_preferences = if (implemented.get_preferences) &get_preferences else null,
        .get_presentation = if (implemented.get_presentation) &get_presentation else null,
        .get_product = if (implemented.get_product) &get_product else null,
        .get_productSub = if (implemented.get_productSub) &get_productSub else null,
        .get_scheduling = if (implemented.get_scheduling) &get_scheduling else null,
        .get_serial = if (implemented.get_serial) &get_serial else null,
        .get_serviceWorker = if (implemented.get_serviceWorker) &get_serviceWorker else null,
        .get_storage = if (implemented.get_storage) &get_storage else null,
        .get_storageBuckets = if (implemented.get_storageBuckets) &get_storageBuckets else null,
        .get_usb = if (implemented.get_usb) &get_usb else null,
        .get_userActivation = if (implemented.get_userActivation) &get_userActivation else null,
        .get_userAgent = if (implemented.get_userAgent) &get_userAgent else null,
        .get_userAgentData = if (implemented.get_userAgentData) &get_userAgentData else null,
        .get_vendor = if (implemented.get_vendor) &get_vendor else null,
        .get_vendorSub = if (implemented.get_vendorSub) &get_vendorSub else null,
        .get_virtualKeyboard = if (implemented.get_virtualKeyboard) &get_virtualKeyboard else null,
        .get_wakeLock = if (implemented.get_wakeLock) &get_wakeLock else null,
        .get_webdriver = if (implemented.get_webdriver) &get_webdriver else null,
        .get_windowControlsOverlay = if (implemented.get_windowControlsOverlay) &get_windowControlsOverlay else null,
        .get_xr = if (implemented.get_xr) &get_xr else null,

        .call_adAuctionComponents = if (implemented.call_adAuctionComponents) &call_adAuctionComponents else null,
        .call_canShare = if (implemented.call_canShare) &call_canShare else null,
        .call_clearAppBadge = if (implemented.call_clearAppBadge) &call_clearAppBadge else null,
        .call_createHandwritingRecognizer = if (implemented.call_createHandwritingRecognizer) &call_createHandwritingRecognizer else null,
        .call_deprecatedReplaceInURN = if (implemented.call_deprecatedReplaceInURN) &call_deprecatedReplaceInURN else null,
        .call_deprecatedURNtoURL = if (implemented.call_deprecatedURNtoURL) &call_deprecatedURNtoURL else null,
        .call_getAutoplayPolicy = if (implemented.call_getAutoplayPolicy) &call_getAutoplayPolicy else null,
        .call_getBattery = if (implemented.call_getBattery) &call_getBattery else null,
        .call_getGamepads = if (implemented.call_getGamepads) &call_getGamepads else null,
        .call_getInstalledRelatedApps = if (implemented.call_getInstalledRelatedApps) &call_getInstalledRelatedApps else null,
        .call_install = if (implemented.call_install) &call_install else null,
        .call_javaEnabled = if (implemented.call_javaEnabled) &call_javaEnabled else null,
        .call_queryHandwritingRecognizer = if (implemented.call_queryHandwritingRecognizer) &call_queryHandwritingRecognizer else null,
        .call_registerProtocolHandler = if (implemented.call_registerProtocolHandler) &call_registerProtocolHandler else null,
        .call_requestMIDIAccess = if (implemented.call_requestMIDIAccess) &call_requestMIDIAccess else null,
        .call_requestMediaKeySystemAccess = if (implemented.call_requestMediaKeySystemAccess) &call_requestMediaKeySystemAccess else null,
        .call_sendBeacon = if (implemented.call_sendBeacon) &call_sendBeacon else null,
        .call_setAppBadge = if (implemented.call_setAppBadge) &call_setAppBadge else null,
        .call_share = if (implemented.call_share) &call_share else null,
        .call_taintEnabled = if (implemented.call_taintEnabled) &call_taintEnabled else null,
        .call_unregisterProtocolHandler = if (implemented.call_unregisterProtocolHandler) &call_unregisterProtocolHandler else null,
        .call_vibrate = if (implemented.call_vibrate) &call_vibrate else null,

        .deinit = &deinit,
    };
    pub const vtable = runtime.buildVTable(&delegates, Meta.name, State);

    /// Make a new instance: the construction chain, this interface's State
    /// and vtable.
    pub fn init(allocator: std.mem.Allocator, ctx: runtime.Context) !*runtime.Instance {
        return initChain(allocator, State, &vtable, ctx, .{});
    }

    /// Make a new instance with construction arguments: facts given at
    /// construction, as a C++ constructor's parameters. Each field of `args`
    /// must be taken by an impl on the chain (its `construction_args`).
    pub fn initWith(allocator: std.mem.Allocator, ctx: runtime.Context, args: anytype) !*runtime.Instance {
        inline for (@typeInfo(@TypeOf(args)).@"struct".field_names) |field_name| {
            if (comptime !takesConstructionArg(field_name)) @compileError("Navigator has no construction argument '" ++ field_name ++ "'");
        }
        return initChain(allocator, State, &vtable, ctx, args);
    }

    /// The construction chain for a descendant's State and vtable, for an
    /// impl that still chains by hand.
    pub fn initWithState(
        allocator: std.mem.Allocator,
        comptime StateType: type,
        vtable_ptr: *const runtime.VTable,
        ctx: runtime.Context,
    ) !*runtime.Instance {
        return initChain(allocator, StateType, vtable_ptr, ctx, .{});
    }

    /// The construction chain: the parent interface's, then the impl's own
    /// steps (`initOwn`), whose failure unwinds the parent's part and frees
    /// the slot. An impl that still defines `init` chains by hand.
    pub inline fn initChain(
        allocator: std.mem.Allocator,
        comptime StateType: type,
        vtable_ptr: *const runtime.VTable,
        ctx: runtime.Context,
        args: anytype,
    ) !*runtime.Instance {
        if (comptime @hasDecl(NavigatorImpl, "init") and @hasDecl(NavigatorImpl, "initOwn")) @compileError("NavigatorImpl defines both init and initOwn");
        if (comptime @hasDecl(NavigatorImpl, "init")) return NavigatorImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(NavigatorImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try NavigatorImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(NavigatorImpl, "init")) return false;
        if (comptime @hasDecl(NavigatorImpl, "construction_args")) {
            inline for (NavigatorImpl.construction_args) |arg| {
                if (comptime std.mem.eql(u8, arg, name)) return true;
            }
        }
        return false;
    }

    /// The vtable's destructor: the destruction chain.
    pub fn deinit(instance: *runtime.Instance) void {
        deinitChain(instance);
    }

    /// The destruction chain: the impl's own part (`deinitOwn`), then the
    /// parent interface's - construction in reverse. An impl that still
    /// defines `deinit` chains by hand.
    pub inline fn deinitChain(instance: *runtime.Instance) void {
        if (comptime @hasDecl(NavigatorImpl, "deinit") and @hasDecl(NavigatorImpl, "deinitOwn")) @compileError("NavigatorImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(NavigatorImpl, "deinit")) return NavigatorImpl.deinit(instance);
        if (comptime @hasDecl(NavigatorImpl, "deinitOwn")) NavigatorImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "Navigator")) {
            if (comptime @hasDecl(impls.Navigator, "installHooks")) impls.Navigator.installHooks();
        }
    }

    /// Extended attributes: [SecureContext], [SameObject]
    pub fn get_attribution(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_attribution) @compileError("NavigatorImpl declares no get_attribution: Navigator.attribution is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_attribution) |cached| {
            return cached;
        }
        const value = try NavigatorImpl.get_attribution(instance);
        try @import("dom").same_object_cache.made(instance, value, "attribution", .impl_keeps);
        state.own.cached_attribution = value;
        return value;
    }

    /// Extended attributes: [Exposed=Window]
    pub fn get_audioSession(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_audioSession) @compileError("NavigatorImpl declares no get_audioSession: Navigator.audioSession is not implemented");
        return try NavigatorImpl.get_audioSession(instance);
    }

    /// Extended attributes: [SameObject], [SecureContext]
    pub fn get_bluetooth(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_bluetooth) @compileError("NavigatorImpl declares no get_bluetooth: Navigator.bluetooth is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_bluetooth) |cached| {
            return cached;
        }
        const value = try NavigatorImpl.get_bluetooth(instance);
        try @import("dom").same_object_cache.made(instance, value, "bluetooth", .impl_keeps);
        state.own.cached_bluetooth = value;
        return value;
    }

    /// Extended attributes: [SecureContext], [SameObject]
    pub fn get_clipboard(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_clipboard) @compileError("NavigatorImpl declares no get_clipboard: Navigator.clipboard is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_clipboard) |cached| {
            return cached;
        }
        const value = try NavigatorImpl.get_clipboard(instance);
        try @import("dom").same_object_cache.made(instance, value, "clipboard", .impl_keeps);
        state.own.cached_clipboard = value;
        return value;
    }

    /// Extended attributes: [SecureContext], [SameObject], [Exposed=Window]
    pub fn get_contacts(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_contacts) @compileError("NavigatorImpl declares no get_contacts: Navigator.contacts is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_contacts) |cached| {
            return cached;
        }
        const value = try NavigatorImpl.get_contacts(instance);
        try @import("dom").same_object_cache.made(instance, value, "contacts", .impl_keeps);
        state.own.cached_contacts = value;
        return value;
    }

    /// Extended attributes: [SecureContext], [Exposed=Window]
    pub fn get_cpuPerformance(instance: *runtime.Instance) anyerror!u16 {
        if (comptime !implemented.get_cpuPerformance) @compileError("NavigatorImpl declares no get_cpuPerformance: Navigator.cpuPerformance is not implemented");
        return try NavigatorImpl.get_cpuPerformance(instance);
    }

    /// Extended attributes: [SecureContext], [SameObject]
    pub fn get_credentials(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_credentials) @compileError("NavigatorImpl declares no get_credentials: Navigator.credentials is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_credentials) |cached| {
            return cached;
        }
        const value = try NavigatorImpl.get_credentials(instance);
        try @import("dom").same_object_cache.made(instance, value, "credentials", .per_miss);
        state.own.cached_credentials = value;
        return value;
    }

    /// Extended attributes: [SameObject], [SecureContext], [Exposed=(Window)]
    pub fn get_devicePosture(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_devicePosture) @compileError("NavigatorImpl declares no get_devicePosture: Navigator.devicePosture is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_devicePosture) |cached| {
            return cached;
        }
        const value = try NavigatorImpl.get_devicePosture(instance);
        try @import("dom").same_object_cache.made(instance, value, "devicePosture", .impl_keeps);
        state.own.cached_devicePosture = value;
        return value;
    }

    /// Extended attributes: [LegacyUnforgeable], [SameObject]
    pub fn get_epubReadingSystem(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_epubReadingSystem) @compileError("NavigatorImpl declares no get_epubReadingSystem: Navigator.epubReadingSystem is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_epubReadingSystem) |cached| {
            return cached;
        }
        const value = try NavigatorImpl.get_epubReadingSystem(instance);
        try @import("dom").same_object_cache.made(instance, value, "epubReadingSystem", .impl_keeps);
        state.own.cached_epubReadingSystem = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_geolocation(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_geolocation) @compileError("NavigatorImpl declares no get_geolocation: Navigator.geolocation is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_geolocation) |cached| {
            return cached;
        }
        const value = try NavigatorImpl.get_geolocation(instance);
        try @import("dom").same_object_cache.made(instance, value, "geolocation", .per_miss);
        state.own.cached_geolocation = value;
        return value;
    }

    /// Extended attributes: [SameObject], [SecureContext]
    pub fn get_hid(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_hid) @compileError("NavigatorImpl declares no get_hid: Navigator.hid is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_hid) |cached| {
            return cached;
        }
        const value = try NavigatorImpl.get_hid(instance);
        try @import("dom").same_object_cache.made(instance, value, "hid", .impl_keeps);
        state.own.cached_hid = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_userActivation(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_userActivation) @compileError("NavigatorImpl declares no get_userActivation: Navigator.userActivation is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_userActivation) |cached| {
            return cached;
        }
        const value = try NavigatorImpl.get_userActivation(instance);
        try @import("dom").same_object_cache.made(instance, value, "userActivation", .per_miss);
        state.own.cached_userActivation = value;
        return value;
    }

    /// Extended attributes: [SameObject], [Exposed=Window]
    pub fn get_ink(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_ink) @compileError("NavigatorImpl declares no get_ink: Navigator.ink is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_ink) |cached| {
            return cached;
        }
        const value = try NavigatorImpl.get_ink(instance);
        try @import("dom").same_object_cache.made(instance, value, "ink", .impl_keeps);
        state.own.cached_ink = value;
        return value;
    }

    pub fn get_scheduling(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_scheduling) @compileError("NavigatorImpl declares no get_scheduling: Navigator.scheduling is not implemented");
        return try NavigatorImpl.get_scheduling(instance);
    }

    /// Extended attributes: [SecureContext], [SameObject]
    pub fn get_keyboard(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_keyboard) @compileError("NavigatorImpl declares no get_keyboard: Navigator.keyboard is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_keyboard) |cached| {
            return cached;
        }
        const value = try NavigatorImpl.get_keyboard(instance);
        try @import("dom").same_object_cache.made(instance, value, "keyboard", .per_miss);
        state.own.cached_keyboard = value;
        return value;
    }

    /// Extended attributes: [SecureContext]
    pub fn get_login(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_login) @compileError("NavigatorImpl declares no get_login: Navigator.login is not implemented");
        return try NavigatorImpl.get_login(instance);
    }

    /// Extended attributes: [SecureContext], [SameObject]
    pub fn get_managed(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_managed) @compileError("NavigatorImpl declares no get_managed: Navigator.managed is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_managed) |cached| {
            return cached;
        }
        const value = try NavigatorImpl.get_managed(instance);
        try @import("dom").same_object_cache.made(instance, value, "managed", .impl_keeps);
        state.own.cached_managed = value;
        return value;
    }

    /// Extended attributes: [SameObject], [Exposed=Window]
    pub fn get_mediaCapabilities(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_mediaCapabilities) @compileError("NavigatorImpl declares no get_mediaCapabilities: Navigator.mediaCapabilities is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_mediaCapabilities) |cached| {
            return cached;
        }
        const value = try NavigatorImpl.get_mediaCapabilities(instance);
        try @import("dom").same_object_cache.made(instance, value, "mediaCapabilities", .impl_keeps);
        state.own.cached_mediaCapabilities = value;
        return value;
    }

    /// Extended attributes: [SameObject], [SecureContext]
    pub fn get_mediaDevices(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_mediaDevices) @compileError("NavigatorImpl declares no get_mediaDevices: Navigator.mediaDevices is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_mediaDevices) |cached| {
            return cached;
        }
        const value = try NavigatorImpl.get_mediaDevices(instance);
        try @import("dom").same_object_cache.made(instance, value, "mediaDevices", .impl_keeps);
        state.own.cached_mediaDevices = value;
        return value;
    }

    /// Extended attributes: [SameObject], [Exposed=Window], [SecureContext]
    pub fn get_preferences(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_preferences) @compileError("NavigatorImpl declares no get_preferences: Navigator.preferences is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_preferences) |cached| {
            return cached;
        }
        const value = try NavigatorImpl.get_preferences(instance);
        try @import("dom").same_object_cache.made(instance, value, "preferences", .impl_keeps);
        state.own.cached_preferences = value;
        return value;
    }

    /// Extended attributes: [SameObject], [Exposed=Window]
    pub fn get_mediaSession(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_mediaSession) @compileError("NavigatorImpl declares no get_mediaSession: Navigator.mediaSession is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_mediaSession) |cached| {
            return cached;
        }
        const value = try NavigatorImpl.get_mediaSession(instance);
        try @import("dom").same_object_cache.made(instance, value, "mediaSession", .impl_keeps);
        state.own.cached_mediaSession = value;
        return value;
    }

    /// Extended attributes: [SameObject], [Exposed=(Window)]
    pub fn get_permissions(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_permissions) @compileError("NavigatorImpl declares no get_permissions: Navigator.permissions is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_permissions) |cached| {
            return cached;
        }
        const value = try NavigatorImpl.get_permissions(instance);
        try @import("dom").same_object_cache.made(instance, value, "permissions", .per_miss);
        state.own.cached_permissions = value;
        return value;
    }

    pub fn get_maxTouchPoints(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_maxTouchPoints) @compileError("NavigatorImpl declares no get_maxTouchPoints: Navigator.maxTouchPoints is not implemented");
        return try NavigatorImpl.get_maxTouchPoints(instance);
    }

    /// Extended attributes: [SecureContext], [SameObject]
    pub fn get_presentation(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_presentation) @compileError("NavigatorImpl declares no get_presentation: Navigator.presentation is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_presentation) |cached| {
            return cached;
        }
        const value = try NavigatorImpl.get_presentation(instance);
        try @import("dom").same_object_cache.made(instance, value, "presentation", .impl_keeps);
        state.own.cached_presentation = value;
        return value;
    }

    /// Extended attributes: [SameObject], [SecureContext]
    pub fn get_wakeLock(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_wakeLock) @compileError("NavigatorImpl declares no get_wakeLock: Navigator.wakeLock is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_wakeLock) |cached| {
            return cached;
        }
        const value = try NavigatorImpl.get_wakeLock(instance);
        try @import("dom").same_object_cache.made(instance, value, "wakeLock", .impl_keeps);
        state.own.cached_wakeLock = value;
        return value;
    }

    /// Extended attributes: [SameObject], [Exposed=Window], [SecureContext]
    pub fn get_serial(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_serial) @compileError("NavigatorImpl declares no get_serial: Navigator.serial is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_serial) |cached| {
            return cached;
        }
        const value = try NavigatorImpl.get_serial(instance);
        try @import("dom").same_object_cache.made(instance, value, "serial", .impl_keeps);
        state.own.cached_serial = value;
        return value;
    }

    /// Extended attributes: [SecureContext], [SameObject]
    pub fn get_serviceWorker(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_serviceWorker) @compileError("NavigatorImpl declares no get_serviceWorker: Navigator.serviceWorker is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_serviceWorker) |cached| {
            return cached;
        }
        const value = try NavigatorImpl.get_serviceWorker(instance);
        try @import("dom").same_object_cache.made(instance, value, "serviceWorker", .per_miss);
        state.own.cached_serviceWorker = value;
        return value;
    }

    /// Extended attributes: [SameObject], [Exposed=Window], [SecureContext]
    pub fn get_usb(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_usb) @compileError("NavigatorImpl declares no get_usb: Navigator.usb is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_usb) |cached| {
            return cached;
        }
        const value = try NavigatorImpl.get_usb(instance);
        try @import("dom").same_object_cache.made(instance, value, "usb", .impl_keeps);
        state.own.cached_usb = value;
        return value;
    }

    /// Extended attributes: [SecureContext], [SameObject]
    pub fn get_virtualKeyboard(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_virtualKeyboard) @compileError("NavigatorImpl declares no get_virtualKeyboard: Navigator.virtualKeyboard is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_virtualKeyboard) |cached| {
            return cached;
        }
        const value = try NavigatorImpl.get_virtualKeyboard(instance);
        try @import("dom").same_object_cache.made(instance, value, "virtualKeyboard", .impl_keeps);
        state.own.cached_virtualKeyboard = value;
        return value;
    }

    /// Extended attributes: [SecureContext], [SameObject]
    pub fn get_xr(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_xr) @compileError("NavigatorImpl declares no get_xr: Navigator.xr is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_xr) |cached| {
            return cached;
        }
        const value = try NavigatorImpl.get_xr(instance);
        try @import("dom").same_object_cache.made(instance, value, "xr", .impl_keeps);
        state.own.cached_xr = value;
        return value;
    }

    /// Extended attributes: [SameObject], [SecureContext], [Exposed=(Window)]
    pub fn get_windowControlsOverlay(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_windowControlsOverlay) @compileError("NavigatorImpl declares no get_windowControlsOverlay: Navigator.windowControlsOverlay is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_windowControlsOverlay) |cached| {
            return cached;
        }
        const value = try NavigatorImpl.get_windowControlsOverlay(instance);
        try @import("dom").same_object_cache.made(instance, value, "windowControlsOverlay", .impl_keeps);
        state.own.cached_windowControlsOverlay = value;
        return value;
    }

    /// Extended attributes: [SameObject], [SecureContext]
    pub fn get_crossOriginStorage(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_crossOriginStorage) |cached| {
            return cached;
        }
        const value = try mixins.NavigatorCrossOriginStorage.get_crossOriginStorage(instance);
        try @import("dom").same_object_cache.made(instance, value, "crossOriginStorage", .impl_keeps);
        state.own.cached_crossOriginStorage = value;
        return value;
    }

    /// Extended attributes: [SecureContext], [Exposed=(Window,Worker)]
    pub const get_deviceMemory = mixins.NavigatorDeviceMemory.get_deviceMemory;

    pub const get_globalPrivacyControl = mixins.GlobalPrivacyControl.get_globalPrivacyControl;

    pub const get_appCodeName = mixins.NavigatorID.get_appCodeName;

    pub const get_appName = mixins.NavigatorID.get_appName;

    pub const get_appVersion = mixins.NavigatorID.get_appVersion;

    pub const get_platform = mixins.NavigatorID.get_platform;

    pub const get_product = mixins.NavigatorID.get_product;

    /// Extended attributes: [Exposed=Window]
    pub const get_productSub = mixins.NavigatorID.get_productSub;

    pub const get_userAgent = mixins.NavigatorID.get_userAgent;

    /// Extended attributes: [Exposed=Window]
    pub const get_vendor = mixins.NavigatorID.get_vendor;

    /// Extended attributes: [Exposed=Window]
    pub const get_vendorSub = mixins.NavigatorID.get_vendorSub;

    /// Extended attributes: [Exposed=Window]
    pub const get_oscpu = mixins.NavigatorID.get_oscpu;

    pub const get_language = mixins.NavigatorLanguage.get_language;

    pub const get_languages = mixins.NavigatorLanguage.get_languages;

    pub const get_onLine = mixins.NavigatorOnLine.get_onLine;

    pub const get_cookieEnabled = mixins.NavigatorCookies.get_cookieEnabled;

    /// Extended attributes: [SameObject]
    pub fn get_plugins(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_plugins) |cached| {
            return cached;
        }
        const value = try mixins.NavigatorPlugins.get_plugins(instance);
        try @import("dom").same_object_cache.made(instance, value, "plugins", .per_miss);
        state.own.cached_plugins = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_mimeTypes(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_mimeTypes) |cached| {
            return cached;
        }
        const value = try mixins.NavigatorPlugins.get_mimeTypes(instance);
        try @import("dom").same_object_cache.made(instance, value, "mimeTypes", .per_miss);
        state.own.cached_mimeTypes = value;
        return value;
    }

    pub const get_pdfViewerEnabled = mixins.NavigatorPlugins.get_pdfViewerEnabled;

    pub const get_hardwareConcurrency = mixins.NavigatorConcurrentHardware.get_hardwareConcurrency;

    /// Extended attributes: [SameObject]
    pub fn get_connection(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_connection) |cached| {
            return cached;
        }
        const value = try mixins.NavigatorNetworkInformation.get_connection(instance);
        try @import("dom").same_object_cache.made(instance, value, "connection", .impl_keeps);
        state.own.cached_connection = value;
        return value;
    }

    /// Extended attributes: [SameObject], [SecureContext]
    pub fn get_storageBuckets(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_storageBuckets) |cached| {
            return cached;
        }
        const value = try mixins.NavigatorStorageBuckets.get_storageBuckets(instance);
        try @import("dom").same_object_cache.made(instance, value, "storageBuckets", .impl_keeps);
        state.own.cached_storageBuckets = value;
        return value;
    }

    /// Extended attributes: [SameObject], [SecureContext]
    pub fn get_storage(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_storage) |cached| {
            return cached;
        }
        const value = try mixins.NavigatorStorage.get_storage(instance);
        try @import("dom").same_object_cache.made(instance, value, "storage", .per_miss);
        state.own.cached_storage = value;
        return value;
    }

    /// Extended attributes: [SecureContext]
    pub const get_userAgentData = mixins.NavigatorUA.get_userAgentData;

    /// Extended attributes: [SecureContext]
    pub const get_locks = mixins.NavigatorLocks.get_locks;

    pub const get_webdriver = mixins.NavigatorAutomationInformation.get_webdriver;

    /// Extended attributes: [SameObject], [SecureContext]
    pub fn get_gpu(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_gpu) |cached| {
            return cached;
        }
        const value = try mixins.NavigatorGPU.get_gpu(instance);
        try @import("dom").same_object_cache.made(instance, value, "gpu", .impl_keeps);
        state.own.cached_gpu = value;
        return value;
    }

    /// Extended attributes: [SecureContext], [SameObject]
    pub fn get_ml(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_ml) |cached| {
            return cached;
        }
        const value = try mixins.NavigatorML.get_ml(instance);
        try @import("dom").same_object_cache.made(instance, value, "ml", .impl_keeps);
        state.own.cached_ml = value;
        return value;
    }

    pub fn call_deprecatedReplaceInURN(instance: *runtime.Instance, urnOrConfig: UrnOrConfig, replacements: runtime.JSValue) anyerror!runtime.JSValue {
        if (comptime !implemented.call_deprecatedReplaceInURN) @compileError("NavigatorImpl declares no call_deprecatedReplaceInURN: Navigator.deprecatedReplaceInURN is not implemented");

        return try NavigatorImpl.call_deprecatedReplaceInURN(instance, urnOrConfig, replacements);
    }

    pub fn call_deprecatedURNtoURL(instance: *runtime.Instance, urnOrConfig: UrnOrConfig, send_reports: webidl.Opt(bool)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_deprecatedURNtoURL) @compileError("NavigatorImpl declares no call_deprecatedURNtoURL: Navigator.deprecatedURNtoURL is not implemented");

        return try NavigatorImpl.call_deprecatedURNtoURL(instance, urnOrConfig, send_reports);
    }

    /// Extended attributes: [SecureContext], [Exposed=Window]
    pub fn call_requestMediaKeySystemAccess(instance: *runtime.Instance, keySystem: runtime.DOMString, supportedConfigurations: []const MediaKeySystemConfiguration) anyerror!runtime.JSValue {
        if (comptime !implemented.call_requestMediaKeySystemAccess) @compileError("NavigatorImpl declares no call_requestMediaKeySystemAccess: Navigator.requestMediaKeySystemAccess is not implemented");

        return try NavigatorImpl.call_requestMediaKeySystemAccess(instance, keySystem, supportedConfigurations);
    }

    pub const call_clearAppBadge = mixins.NavigatorBadge.call_clearAppBadge;

    /// Extended attributes: [SecureContext]
    pub fn call_canShare(instance: *runtime.Instance, data: webidl.Opt(ShareData)) anyerror!bool {
        if (comptime !implemented.call_canShare) @compileError("NavigatorImpl declares no call_canShare: Navigator.canShare is not implemented");

        return try NavigatorImpl.call_canShare(instance, data);
    }

    pub const call_taintEnabled = mixins.NavigatorID.call_taintEnabled;

    /// Extended attributes: [SecureContext]
    pub fn call_queryHandwritingRecognizer(instance: *runtime.Instance, constraint: HandwritingModelConstraint) anyerror!runtime.JSValue {
        if (comptime !implemented.call_queryHandwritingRecognizer) @compileError("NavigatorImpl declares no call_queryHandwritingRecognizer: Navigator.queryHandwritingRecognizer is not implemented");

        return try NavigatorImpl.call_queryHandwritingRecognizer(instance, constraint);
    }

    /// Extended attributes: [SecureContext]
    pub fn call_requestMIDIAccess(instance: *runtime.Instance, options: webidl.Opt(MIDIOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_requestMIDIAccess) @compileError("NavigatorImpl declares no call_requestMIDIAccess: Navigator.requestMIDIAccess is not implemented");

        return try NavigatorImpl.call_requestMIDIAccess(instance, options);
    }

    /// Extended attributes: [SecureContext]
    pub fn call_install(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_install) @compileError("NavigatorImpl declares no call_install: Navigator.install is not implemented");
        return try NavigatorImpl.call_install(instance);
    }

    pub fn call_adAuctionComponents(instance: *runtime.Instance, numAdComponents: u16) anyerror!runtime.JSValue {
        if (comptime !implemented.call_adAuctionComponents) @compileError("NavigatorImpl declares no call_adAuctionComponents: Navigator.adAuctionComponents is not implemented");

        return try NavigatorImpl.call_adAuctionComponents(instance, numAdComponents);
    }

    pub const call_registerProtocolHandler = mixins.NavigatorContentUtils.call_registerProtocolHandler;

    pub const call_setAppBadge = mixins.NavigatorBadge.call_setAppBadge;

    pub fn call_vibrate(instance: *runtime.Instance, pattern: VibratePattern) anyerror!bool {
        if (comptime !implemented.call_vibrate) @compileError("NavigatorImpl declares no call_vibrate: Navigator.vibrate is not implemented");

        return try NavigatorImpl.call_vibrate(instance, pattern);
    }

    /// Extended attributes: [Exposed=Window]
    pub fn call_getAutoplayPolicy(instance: *runtime.Instance, @"type": AutoplayPolicyMediaType) anyerror!AutoplayPolicy {
        if (comptime !implemented.call_getAutoplayPolicy) @compileError("NavigatorImpl declares no call_getAutoplayPolicy: Navigator.getAutoplayPolicy is not implemented");

        return try NavigatorImpl.call_getAutoplayPolicy(instance, @"type");
    }

    pub fn call_sendBeacon(instance: *runtime.Instance, url: runtime.USVString, data: webidl.Opt(?BodyInit)) anyerror!bool {
        if (comptime !implemented.call_sendBeacon) @compileError("NavigatorImpl declares no call_sendBeacon: Navigator.sendBeacon is not implemented");

        return try NavigatorImpl.call_sendBeacon(instance, url, data);
    }

    /// Extended attributes: [SecureContext], [Exposed=Window]
    pub fn call_getInstalledRelatedApps(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getInstalledRelatedApps) @compileError("NavigatorImpl declares no call_getInstalledRelatedApps: Navigator.getInstalledRelatedApps is not implemented");
        return try NavigatorImpl.call_getInstalledRelatedApps(instance);
    }

    /// Extended attributes: [SecureContext]
    pub fn call_getBattery(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getBattery) @compileError("NavigatorImpl declares no call_getBattery: Navigator.getBattery is not implemented");
        return try NavigatorImpl.call_getBattery(instance);
    }

    /// Extended attributes: [SecureContext]
    pub fn call_share(instance: *runtime.Instance, data: webidl.Opt(ShareData)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_share) @compileError("NavigatorImpl declares no call_share: Navigator.share is not implemented");

        return try NavigatorImpl.call_share(instance, data);
    }

    pub const call_unregisterProtocolHandler = mixins.NavigatorContentUtils.call_unregisterProtocolHandler;

    /// Extended attributes: [Exposed=Window]
    pub fn call_getGamepads(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getGamepads) @compileError("NavigatorImpl declares no call_getGamepads: Navigator.getGamepads is not implemented");
        return try NavigatorImpl.call_getGamepads(instance);
    }

    pub const call_javaEnabled = mixins.NavigatorPlugins.call_javaEnabled;

    /// Extended attributes: [SecureContext]
    pub fn call_createHandwritingRecognizer(instance: *runtime.Instance, constraint: HandwritingModelConstraint) anyerror!runtime.JSValue {
        if (comptime !implemented.call_createHandwritingRecognizer) @compileError("NavigatorImpl declares no call_createHandwritingRecognizer: Navigator.createHandwritingRecognizer is not implemented");

        return try NavigatorImpl.call_createHandwritingRecognizer(instance, constraint);
    }

    /// Extended attributes: [SecureContext]
    pub fn call_install__1(instance: *runtime.Instance, options: InstallParams) anyerror!runtime.JSValue {
        if (comptime @hasDecl(NavigatorImpl, "call_install__1")) {
            return try NavigatorImpl.call_install__1(instance, options);
        } else {
            return error.NotImplemented;
        }
    }

    /// Extended attributes: [Exposed=Window]
    pub fn call_getAutoplayPolicy__1(instance: *runtime.Instance, element: *runtime.Instance) anyerror!AutoplayPolicy {
        if (comptime @hasDecl(NavigatorImpl, "call_getAutoplayPolicy__1")) {
            return try NavigatorImpl.call_getAutoplayPolicy__1(instance, element);
        } else {
            return error.NotImplemented;
        }
    }

    /// Extended attributes: [Exposed=Window]
    pub fn call_getAutoplayPolicy__2(instance: *runtime.Instance, context: *runtime.Instance) anyerror!AutoplayPolicy {
        if (comptime @hasDecl(NavigatorImpl, "call_getAutoplayPolicy__2")) {
            return try NavigatorImpl.call_getAutoplayPolicy__2(instance, context);
        } else {
            return error.NotImplemented;
        }
    }

    /// WebIDL overload sets: every overload of each overloaded operation,
    /// in IDL order, for the overload resolution algorithm
    /// (webidl.overload_resolution). The binding is installed for the first
    /// overload and forwards to the one the arguments select.
    pub const overloads = .{
        .{ "install", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_install", .args = &.{} },
            .{ .function = "call_install__1", .implemented = @hasDecl(NavigatorImpl, "call_install__1"), .args = &.{.{ .kinds = &.{.dictionary} }} },
        } },
        .{ "getAutoplayPolicy", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_getAutoplayPolicy", .args = &.{.{ .kinds = &.{.string} }} },
            .{ .function = "call_getAutoplayPolicy__1", .implemented = @hasDecl(NavigatorImpl, "call_getAutoplayPolicy__1"), .args = &.{.{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "HTMLMediaElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLMediaElement.State) } else .other)} }} },
            .{ .function = "call_getAutoplayPolicy__2", .implemented = @hasDecl(NavigatorImpl, "call_getAutoplayPolicy__2"), .args = &.{.{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "AudioContext")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").AudioContext.State) } else .other)} }} },
        } },
    };

    /// WebIDL sequence arguments: the slice parameters that are one sequence
    /// argument, converted in their place, never a variadic (bit i = argument i).
    pub const sequence_arguments = .{
        .{ "call_requestMediaKeySystemAccess", 0b10 },
    };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_getAutoplayPolicy__1", 0, "HTMLMediaElement" },
        .{ "call_getAutoplayPolicy__2", 0, "AudioContext" },
    };

    /// WebIDL [EnforceRange]: the integer arguments and attribute values
    /// whose conversion takes that branch of ConvertToInt (bit i = argument i;
    /// an attribute setter's value is bit 0).
    pub const enforce_range = .{
        .{ "call_setAppBadge", 0b1 },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_deprecatedReplaceInURN",
        "call_deprecatedURNtoURL",
        "call_requestMediaKeySystemAccess",
        "call_clearAppBadge",
        "call_queryHandwritingRecognizer",
        "call_requestMIDIAccess",
        "call_install",
        "call_install__1",
        "call_setAppBadge",
        "call_getInstalledRelatedApps",
        "call_getBattery",
        "call_share",
        "call_createHandwritingRecognizer",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_attribution = false, // NavigatorImpl.get_attribution is a NotImplemented stub
        .get_audioSession = false, // NavigatorImpl.get_audioSession is a NotImplemented stub
        .get_bluetooth = false, // NavigatorImpl.get_bluetooth is a NotImplemented stub
        .get_clipboard = @hasDecl(NavigatorImpl, "get_clipboard"),
        .get_contacts = false, // NavigatorImpl.get_contacts is a NotImplemented stub
        .get_cpuPerformance = false, // NavigatorImpl.get_cpuPerformance is a NotImplemented stub
        .get_credentials = @hasDecl(NavigatorImpl, "get_credentials"),
        .get_devicePosture = false, // NavigatorImpl.get_devicePosture is a NotImplemented stub
        .get_epubReadingSystem = false, // NavigatorImpl.get_epubReadingSystem is a NotImplemented stub
        .get_geolocation = @hasDecl(NavigatorImpl, "get_geolocation"),
        .get_hid = false, // NavigatorImpl.get_hid is a NotImplemented stub
        .get_userActivation = @hasDecl(NavigatorImpl, "get_userActivation"),
        .get_ink = false, // NavigatorImpl.get_ink is a NotImplemented stub
        .get_scheduling = false, // NavigatorImpl.get_scheduling is a NotImplemented stub
        .get_keyboard = @hasDecl(NavigatorImpl, "get_keyboard"),
        .get_login = false, // NavigatorImpl.get_login is a NotImplemented stub
        .get_managed = false, // NavigatorImpl.get_managed is a NotImplemented stub
        .get_mediaCapabilities = false, // NavigatorImpl.get_mediaCapabilities is a NotImplemented stub
        .get_mediaDevices = false, // NavigatorImpl.get_mediaDevices is a NotImplemented stub
        .get_preferences = false, // NavigatorImpl.get_preferences is a NotImplemented stub
        .get_mediaSession = false, // NavigatorImpl.get_mediaSession is a NotImplemented stub
        .get_permissions = @hasDecl(NavigatorImpl, "get_permissions"),
        .get_maxTouchPoints = @hasDecl(NavigatorImpl, "get_maxTouchPoints"),
        .get_presentation = false, // NavigatorImpl.get_presentation is a NotImplemented stub
        .get_wakeLock = false, // NavigatorImpl.get_wakeLock is a NotImplemented stub
        .get_serial = false, // NavigatorImpl.get_serial is a NotImplemented stub
        .get_serviceWorker = @hasDecl(NavigatorImpl, "get_serviceWorker"),
        .get_usb = false, // NavigatorImpl.get_usb is a NotImplemented stub
        .get_virtualKeyboard = false, // NavigatorImpl.get_virtualKeyboard is a NotImplemented stub
        .get_xr = false, // NavigatorImpl.get_xr is a NotImplemented stub
        .get_windowControlsOverlay = false, // NavigatorImpl.get_windowControlsOverlay is a NotImplemented stub
        .get_crossOriginStorage = mixins.NavigatorCrossOriginStorage.implemented.get_crossOriginStorage,
        .get_deviceMemory = mixins.NavigatorDeviceMemory.implemented.get_deviceMemory,
        .get_globalPrivacyControl = mixins.GlobalPrivacyControl.implemented.get_globalPrivacyControl,
        .get_appCodeName = mixins.NavigatorID.implemented.get_appCodeName,
        .get_appName = mixins.NavigatorID.implemented.get_appName,
        .get_appVersion = mixins.NavigatorID.implemented.get_appVersion,
        .get_platform = mixins.NavigatorID.implemented.get_platform,
        .get_product = mixins.NavigatorID.implemented.get_product,
        .get_productSub = mixins.NavigatorID.implemented.get_productSub,
        .get_userAgent = mixins.NavigatorID.implemented.get_userAgent,
        .get_vendor = mixins.NavigatorID.implemented.get_vendor,
        .get_vendorSub = mixins.NavigatorID.implemented.get_vendorSub,
        .get_oscpu = mixins.NavigatorID.implemented.get_oscpu,
        .get_language = mixins.NavigatorLanguage.implemented.get_language,
        .get_languages = mixins.NavigatorLanguage.implemented.get_languages,
        .get_onLine = mixins.NavigatorOnLine.implemented.get_onLine,
        .get_cookieEnabled = mixins.NavigatorCookies.implemented.get_cookieEnabled,
        .get_plugins = mixins.NavigatorPlugins.implemented.get_plugins,
        .get_mimeTypes = mixins.NavigatorPlugins.implemented.get_mimeTypes,
        .get_pdfViewerEnabled = mixins.NavigatorPlugins.implemented.get_pdfViewerEnabled,
        .get_hardwareConcurrency = mixins.NavigatorConcurrentHardware.implemented.get_hardwareConcurrency,
        .get_connection = mixins.NavigatorNetworkInformation.implemented.get_connection,
        .get_storageBuckets = mixins.NavigatorStorageBuckets.implemented.get_storageBuckets,
        .get_storage = mixins.NavigatorStorage.implemented.get_storage,
        .get_userAgentData = mixins.NavigatorUA.implemented.get_userAgentData,
        .get_locks = mixins.NavigatorLocks.implemented.get_locks,
        .get_webdriver = mixins.NavigatorAutomationInformation.implemented.get_webdriver,
        .get_gpu = mixins.NavigatorGPU.implemented.get_gpu,
        .get_ml = mixins.NavigatorML.implemented.get_ml,
        .call_deprecatedReplaceInURN = false, // NavigatorImpl.call_deprecatedReplaceInURN is a NotImplemented stub
        .call_deprecatedURNtoURL = false, // NavigatorImpl.call_deprecatedURNtoURL is a NotImplemented stub
        .call_requestMediaKeySystemAccess = false, // NavigatorImpl.call_requestMediaKeySystemAccess is a NotImplemented stub
        .call_clearAppBadge = mixins.NavigatorBadge.implemented.call_clearAppBadge,
        .call_canShare = false, // NavigatorImpl.call_canShare is a NotImplemented stub
        .call_taintEnabled = mixins.NavigatorID.implemented.call_taintEnabled,
        .call_queryHandwritingRecognizer = false, // NavigatorImpl.call_queryHandwritingRecognizer is a NotImplemented stub
        .call_requestMIDIAccess = false, // NavigatorImpl.call_requestMIDIAccess is a NotImplemented stub
        .call_install = webidl.exposure.overloadSet("Navigator", "install", .{ false, @hasDecl(NavigatorImpl, "call_install__1") }),
        .call_adAuctionComponents = false, // NavigatorImpl.call_adAuctionComponents is a NotImplemented stub
        .call_registerProtocolHandler = mixins.NavigatorContentUtils.implemented.call_registerProtocolHandler,
        .call_setAppBadge = mixins.NavigatorBadge.implemented.call_setAppBadge,
        .call_vibrate = false, // NavigatorImpl.call_vibrate is a NotImplemented stub
        .call_getAutoplayPolicy = webidl.exposure.overloadSet("Navigator", "getAutoplayPolicy", .{ false, @hasDecl(NavigatorImpl, "call_getAutoplayPolicy__1"), @hasDecl(NavigatorImpl, "call_getAutoplayPolicy__2") }),
        .call_sendBeacon = @hasDecl(NavigatorImpl, "call_sendBeacon"),
        .call_getInstalledRelatedApps = false, // NavigatorImpl.call_getInstalledRelatedApps is a NotImplemented stub
        .call_getBattery = false, // NavigatorImpl.call_getBattery is a NotImplemented stub
        .call_share = false, // NavigatorImpl.call_share is a NotImplemented stub
        .call_unregisterProtocolHandler = mixins.NavigatorContentUtils.implemented.call_unregisterProtocolHandler,
        .call_getGamepads = false, // NavigatorImpl.call_getGamepads is a NotImplemented stub
        .call_javaEnabled = mixins.NavigatorPlugins.implemented.call_javaEnabled,
        .call_createHandwritingRecognizer = false, // NavigatorImpl.call_createHandwritingRecognizer is a NotImplemented stub
    };
};
