//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const WindowImpl = @import("impls").Window;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const GlobalEventHandlers = @import("mixins").GlobalEventHandlers;
const WindowEventHandlers = @import("mixins").WindowEventHandlers;
const WindowOrWorkerGlobalScope = @import("mixins").WindowOrWorkerGlobalScope;
const AnimationFrameProvider = @import("mixins").AnimationFrameProvider;
const WindowSessionStorage = @import("mixins").WindowSessionStorage;
const WindowLocalStorage = @import("mixins").WindowLocalStorage;
const PushManagerAttribute = @import("mixins").PushManagerAttribute;
const External = @import("interfaces").External;
const CSSOMString = @import("typedefs").CSSOMString;
const Navigator = @import("interfaces").Navigator;
const FetchLaterResult = @import("interfaces").FetchLaterResult;
const ImageBitmapSource = @import("typedefs").ImageBitmapSource;
const TimerHandler = @import("typedefs").TimerHandler;
const USVString = @import("typedefs").USVString;
const FileSystemFileHandle = @import("interfaces").FileSystemFileHandle;
const History = @import("interfaces").History;
const Scheduler = @import("interfaces").Scheduler;
const Element = @import("interfaces").Element;
const VisualViewport = @import("interfaces").VisualViewport;
const PushManager = @import("interfaces").PushManager;
const Crypto = @import("interfaces").Crypto;
const Location = @import("interfaces").Location;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const ImageBitmapOptions = @import("dictionaries").ImageBitmapOptions;
const CSSStyleProperties = @import("interfaces").CSSStyleProperties;
const CookieStore = @import("interfaces").CookieStore;
const IdleRequestCallback = @import("callbacks").IdleRequestCallback;
const PortalHost = @import("interfaces").PortalHost;
const FrameRequestCallback = @import("callbacks").FrameRequestCallback;
const CustomElementRegistry = @import("interfaces").CustomElementRegistry;
const RequestInit = @import("dictionaries").RequestInit;
const Storage = @import("interfaces").Storage;
const Event = @import("interfaces").Event;
const DirectoryPickerOptions = @import("dictionaries").DirectoryPickerOptions;
const SaveFilePickerOptions = @import("dictionaries").SaveFilePickerOptions;
const Response = @import("interfaces").Response;
const DOMString = @import("typedefs").DOMString;
const DocumentPictureInPicture = @import("interfaces").DocumentPictureInPicture;
const Document = @import("interfaces").Document;
const FileSystemDirectoryHandle = @import("interfaces").FileSystemDirectoryHandle;
const OnErrorEventHandler = @import("typedefs").OnErrorEventHandler;
const ByteString = @import("typedefs").ByteString;
const ScrollToOptions = @import("dictionaries").ScrollToOptions;
const DigitalGoodsService = @import("interfaces").DigitalGoodsService;
const OpenFilePickerOptions = @import("dictionaries").OpenFilePickerOptions;
const StructuredSerializeOptions = @import("dictionaries").StructuredSerializeOptions;
const ScrollResult = @import("dictionaries").ScrollResult;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const DeferredRequestInit = @import("dictionaries").DeferredRequestInit;
const Navigation = @import("interfaces").Navigation;
const WindowPostMessageOptions = @import("dictionaries").WindowPostMessageOptions;
const CrashReportContext = @import("interfaces").CrashReportContext;
const EventOrUndefined = @import("typedefs").EventOrUndefined;
const EventHandler = @import("typedefs").EventHandler;
const Fence = @import("interfaces").Fence;
const QueryOptions = @import("dictionaries").QueryOptions;
const OnBeforeUnloadEventHandler = @import("typedefs").OnBeforeUnloadEventHandler;
const ImageBitmap = @import("interfaces").ImageBitmap;
const SpatialNavigationDirection = @import("enums").SpatialNavigationDirection;
const WindowProxy = @import("typedefs").WindowProxy;
const Screen = @import("interfaces").Screen;
const RequestInfo = @import("typedefs").RequestInfo;
const ScreenDetails = @import("interfaces").ScreenDetails;
const VoidFunction = @import("callbacks").VoidFunction;
const IDBFactory = @import("interfaces").IDBFactory;
const BarProp = @import("interfaces").BarProp;
const Performance = @import("interfaces").Performance;
const CacheStorage = @import("interfaces").CacheStorage;
const TrustedTypePolicyFactory = @import("interfaces").TrustedTypePolicyFactory;
const Observable = @import("interfaces").Observable;
const IdleRequestOptions = @import("dictionaries").IdleRequestOptions;
const LaunchQueue = @import("interfaces").LaunchQueue;
const SpeechSynthesis = @import("interfaces").SpeechSynthesis;
const Viewport = @import("interfaces").Viewport;
const MediaQueryList = @import("interfaces").MediaQueryList;
const Selection = @import("interfaces").Selection;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;

pub const Window = struct {
    pub const Meta = struct {
        pub const name = "Window";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{
            GlobalEventHandlers,
            WindowEventHandlers,
            WindowOrWorkerGlobalScope,
            AnimationFrameProvider,
            WindowSessionStorage,
            WindowLocalStorage,
            PushManagerAttribute,
        };
        pub const extended_attributes = .{
            .{ .name = "Global", .value = .{ .identifier = "Window" } },
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
            .{ .name = "LegacyUnenumerableNamedProperties" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("Window", implemented, .{
            .{ "window", "get_window", null },
            .{ "self", "get_self", "set_self" },
            .{ "document", "get_document", null },
            .{ "name", "get_name", "set_name" },
            .{ "location", "get_location", "set_location" },
            .{ "history", "get_history", null },
            .{ "navigation", "get_navigation", "set_navigation" },
            .{ "customElements", "get_customElements", null },
            .{ "locationbar", "get_locationbar", "set_locationbar" },
            .{ "menubar", "get_menubar", "set_menubar" },
            .{ "personalbar", "get_personalbar", "set_personalbar" },
            .{ "scrollbars", "get_scrollbars", "set_scrollbars" },
            .{ "statusbar", "get_statusbar", "set_statusbar" },
            .{ "toolbar", "get_toolbar", "set_toolbar" },
            .{ "status", "get_status", "set_status" },
            .{ "closed", "get_closed", null },
            .{ "frames", "get_frames", "set_frames" },
            .{ "length", "get_length", "set_length" },
            .{ "top", "get_top", null },
            .{ "opener", "get_opener", "set_opener" },
            .{ "parent", "get_parent", "set_parent" },
            .{ "frameElement", "get_frameElement", null },
            .{ "navigator", "get_navigator", null },
            .{ "clientInformation", "get_clientInformation", "set_clientInformation" },
            .{ "originAgentCluster", "get_originAgentCluster", null },
            .{ "credentialless", "get_credentialless", null },
            .{ "orientation", "get_orientation", null },
            .{ "onorientationchange", "get_onorientationchange", "set_onorientationchange" },
            .{ "cookieStore", "get_cookieStore", null },
            .{ "crashReport", "get_crashReport", null },
            .{ "viewport", "get_viewport", "set_viewport" },
            .{ "screen", "get_screen", "set_screen" },
            .{ "visualViewport", "get_visualViewport", "set_visualViewport" },
            .{ "innerWidth", "get_innerWidth", "set_innerWidth" },
            .{ "innerHeight", "get_innerHeight", "set_innerHeight" },
            .{ "scrollX", "get_scrollX", "set_scrollX" },
            .{ "pageXOffset", "get_pageXOffset", "set_pageXOffset" },
            .{ "scrollY", "get_scrollY", "set_scrollY" },
            .{ "pageYOffset", "get_pageYOffset", "set_pageYOffset" },
            .{ "screenX", "get_screenX", "set_screenX" },
            .{ "screenLeft", "get_screenLeft", "set_screenLeft" },
            .{ "screenY", "get_screenY", "set_screenY" },
            .{ "screenTop", "get_screenTop", "set_screenTop" },
            .{ "outerWidth", "get_outerWidth", "set_outerWidth" },
            .{ "outerHeight", "get_outerHeight", "set_outerHeight" },
            .{ "devicePixelRatio", "get_devicePixelRatio", "set_devicePixelRatio" },
            .{ "documentPictureInPicture", "get_documentPictureInPicture", null },
            .{ "event", "get_event", "set_event" },
            .{ "fence", "get_fence", null },
            .{ "external", "get_external", "set_external" },
            .{ "onappinstalled", "get_onappinstalled", "set_onappinstalled" },
            .{ "onbeforeinstallprompt", "get_onbeforeinstallprompt", "set_onbeforeinstallprompt" },
            .{ "ondeviceorientation", "get_ondeviceorientation", "set_ondeviceorientation" },
            .{ "ondeviceorientationabsolute", "get_ondeviceorientationabsolute", "set_ondeviceorientationabsolute" },
            .{ "ondevicemotion", "get_ondevicemotion", "set_ondevicemotion" },
            .{ "portalHost", "get_portalHost", null },
            .{ "speechSynthesis", "get_speechSynthesis", null },
            .{ "launchQueue", "get_launchQueue", null },
            .{ "onabort", "get_onabort", "set_onabort" },
            .{ "onauxclick", "get_onauxclick", "set_onauxclick" },
            .{ "onbeforeinput", "get_onbeforeinput", "set_onbeforeinput" },
            .{ "onbeforematch", "get_onbeforematch", "set_onbeforematch" },
            .{ "onbeforetoggle", "get_onbeforetoggle", "set_onbeforetoggle" },
            .{ "onblur", "get_onblur", "set_onblur" },
            .{ "oncancel", "get_oncancel", "set_oncancel" },
            .{ "oncanplay", "get_oncanplay", "set_oncanplay" },
            .{ "oncanplaythrough", "get_oncanplaythrough", "set_oncanplaythrough" },
            .{ "onchange", "get_onchange", "set_onchange" },
            .{ "onclick", "get_onclick", "set_onclick" },
            .{ "onclose", "get_onclose", "set_onclose" },
            .{ "oncommand", "get_oncommand", "set_oncommand" },
            .{ "oncontextlost", "get_oncontextlost", "set_oncontextlost" },
            .{ "oncontextmenu", "get_oncontextmenu", "set_oncontextmenu" },
            .{ "oncontextrestored", "get_oncontextrestored", "set_oncontextrestored" },
            .{ "oncopy", "get_oncopy", "set_oncopy" },
            .{ "oncuechange", "get_oncuechange", "set_oncuechange" },
            .{ "oncut", "get_oncut", "set_oncut" },
            .{ "ondblclick", "get_ondblclick", "set_ondblclick" },
            .{ "ondrag", "get_ondrag", "set_ondrag" },
            .{ "ondragend", "get_ondragend", "set_ondragend" },
            .{ "ondragenter", "get_ondragenter", "set_ondragenter" },
            .{ "ondragleave", "get_ondragleave", "set_ondragleave" },
            .{ "ondragover", "get_ondragover", "set_ondragover" },
            .{ "ondragstart", "get_ondragstart", "set_ondragstart" },
            .{ "ondrop", "get_ondrop", "set_ondrop" },
            .{ "ondurationchange", "get_ondurationchange", "set_ondurationchange" },
            .{ "onemptied", "get_onemptied", "set_onemptied" },
            .{ "onended", "get_onended", "set_onended" },
            .{ "onerror", "get_onerror", "set_onerror" },
            .{ "onfocus", "get_onfocus", "set_onfocus" },
            .{ "onformdata", "get_onformdata", "set_onformdata" },
            .{ "oninput", "get_oninput", "set_oninput" },
            .{ "oninvalid", "get_oninvalid", "set_oninvalid" },
            .{ "onkeydown", "get_onkeydown", "set_onkeydown" },
            .{ "onkeypress", "get_onkeypress", "set_onkeypress" },
            .{ "onkeyup", "get_onkeyup", "set_onkeyup" },
            .{ "onload", "get_onload", "set_onload" },
            .{ "onloadeddata", "get_onloadeddata", "set_onloadeddata" },
            .{ "onloadedmetadata", "get_onloadedmetadata", "set_onloadedmetadata" },
            .{ "onloadstart", "get_onloadstart", "set_onloadstart" },
            .{ "onmousedown", "get_onmousedown", "set_onmousedown" },
            .{ "onmouseenter", "get_onmouseenter", "set_onmouseenter" },
            .{ "onmouseleave", "get_onmouseleave", "set_onmouseleave" },
            .{ "onmousemove", "get_onmousemove", "set_onmousemove" },
            .{ "onmouseout", "get_onmouseout", "set_onmouseout" },
            .{ "onmouseover", "get_onmouseover", "set_onmouseover" },
            .{ "onmouseup", "get_onmouseup", "set_onmouseup" },
            .{ "onpaste", "get_onpaste", "set_onpaste" },
            .{ "onpause", "get_onpause", "set_onpause" },
            .{ "onplay", "get_onplay", "set_onplay" },
            .{ "onplaying", "get_onplaying", "set_onplaying" },
            .{ "onprogress", "get_onprogress", "set_onprogress" },
            .{ "onratechange", "get_onratechange", "set_onratechange" },
            .{ "onreset", "get_onreset", "set_onreset" },
            .{ "onresize", "get_onresize", "set_onresize" },
            .{ "onscroll", "get_onscroll", "set_onscroll" },
            .{ "onscrollend", "get_onscrollend", "set_onscrollend" },
            .{ "onsecuritypolicyviolation", "get_onsecuritypolicyviolation", "set_onsecuritypolicyviolation" },
            .{ "onseeked", "get_onseeked", "set_onseeked" },
            .{ "onseeking", "get_onseeking", "set_onseeking" },
            .{ "onselect", "get_onselect", "set_onselect" },
            .{ "onslotchange", "get_onslotchange", "set_onslotchange" },
            .{ "onstalled", "get_onstalled", "set_onstalled" },
            .{ "onsubmit", "get_onsubmit", "set_onsubmit" },
            .{ "onsuspend", "get_onsuspend", "set_onsuspend" },
            .{ "ontimeupdate", "get_ontimeupdate", "set_ontimeupdate" },
            .{ "ontoggle", "get_ontoggle", "set_ontoggle" },
            .{ "onvolumechange", "get_onvolumechange", "set_onvolumechange" },
            .{ "onwaiting", "get_onwaiting", "set_onwaiting" },
            .{ "onwebkitanimationend", "get_onwebkitanimationend", "set_onwebkitanimationend" },
            .{ "onwebkitanimationiteration", "get_onwebkitanimationiteration", "set_onwebkitanimationiteration" },
            .{ "onwebkitanimationstart", "get_onwebkitanimationstart", "set_onwebkitanimationstart" },
            .{ "onwebkittransitionend", "get_onwebkittransitionend", "set_onwebkittransitionend" },
            .{ "onwheel", "get_onwheel", "set_onwheel" },
            .{ "onanimationstart", "get_onanimationstart", "set_onanimationstart" },
            .{ "onanimationiteration", "get_onanimationiteration", "set_onanimationiteration" },
            .{ "onanimationend", "get_onanimationend", "set_onanimationend" },
            .{ "onanimationcancel", "get_onanimationcancel", "set_onanimationcancel" },
            .{ "onsnapchanged", "get_onsnapchanged", "set_onsnapchanged" },
            .{ "onsnapchanging", "get_onsnapchanging", "set_onsnapchanging" },
            .{ "ontransitionrun", "get_ontransitionrun", "set_ontransitionrun" },
            .{ "ontransitionstart", "get_ontransitionstart", "set_ontransitionstart" },
            .{ "ontransitionend", "get_ontransitionend", "set_ontransitionend" },
            .{ "ontransitioncancel", "get_ontransitioncancel", "set_ontransitioncancel" },
            .{ "onfencedtreeclick", "get_onfencedtreeclick", "set_onfencedtreeclick" },
            .{ "oninstallresult", "get_oninstallresult", "set_oninstallresult" },
            .{ "onpointerover", "get_onpointerover", "set_onpointerover" },
            .{ "onpointerenter", "get_onpointerenter", "set_onpointerenter" },
            .{ "onpointerdown", "get_onpointerdown", "set_onpointerdown" },
            .{ "onpointermove", "get_onpointermove", "set_onpointermove" },
            .{ "onpointerrawupdate", "get_onpointerrawupdate", "set_onpointerrawupdate" },
            .{ "onpointerup", "get_onpointerup", "set_onpointerup" },
            .{ "onpointercancel", "get_onpointercancel", "set_onpointercancel" },
            .{ "onpointerout", "get_onpointerout", "set_onpointerout" },
            .{ "onpointerleave", "get_onpointerleave", "set_onpointerleave" },
            .{ "ongotpointercapture", "get_ongotpointercapture", "set_ongotpointercapture" },
            .{ "onlostpointercapture", "get_onlostpointercapture", "set_onlostpointercapture" },
            .{ "onselectstart", "get_onselectstart", "set_onselectstart" },
            .{ "onselectionchange", "get_onselectionchange", "set_onselectionchange" },
            .{ "ontouchstart", "get_ontouchstart", "set_ontouchstart" },
            .{ "ontouchend", "get_ontouchend", "set_ontouchend" },
            .{ "ontouchmove", "get_ontouchmove", "set_ontouchmove" },
            .{ "ontouchcancel", "get_ontouchcancel", "set_ontouchcancel" },
            .{ "onbeforexrselect", "get_onbeforexrselect", "set_onbeforexrselect" },
            .{ "onafterprint", "get_onafterprint", "set_onafterprint" },
            .{ "onbeforeprint", "get_onbeforeprint", "set_onbeforeprint" },
            .{ "onbeforeunload", "get_onbeforeunload", "set_onbeforeunload" },
            .{ "onhashchange", "get_onhashchange", "set_onhashchange" },
            .{ "onlanguagechange", "get_onlanguagechange", "set_onlanguagechange" },
            .{ "onmessage", "get_onmessage", "set_onmessage" },
            .{ "onmessageerror", "get_onmessageerror", "set_onmessageerror" },
            .{ "onoffline", "get_onoffline", "set_onoffline" },
            .{ "ononline", "get_ononline", "set_ononline" },
            .{ "onpagehide", "get_onpagehide", "set_onpagehide" },
            .{ "onpagereveal", "get_onpagereveal", "set_onpagereveal" },
            .{ "onpageshow", "get_onpageshow", "set_onpageshow" },
            .{ "onpageswap", "get_onpageswap", "set_onpageswap" },
            .{ "onpopstate", "get_onpopstate", "set_onpopstate" },
            .{ "onrejectionhandled", "get_onrejectionhandled", "set_onrejectionhandled" },
            .{ "onstorage", "get_onstorage", "set_onstorage" },
            .{ "onunhandledrejection", "get_onunhandledrejection", "set_onunhandledrejection" },
            .{ "onunload", "get_onunload", "set_onunload" },
            .{ "ongamepadconnected", "get_ongamepadconnected", "set_ongamepadconnected" },
            .{ "ongamepaddisconnected", "get_ongamepaddisconnected", "set_ongamepaddisconnected" },
            .{ "onportalactivate", "get_onportalactivate", "set_onportalactivate" },
            .{ "origin", "get_origin", "set_origin" },
            .{ "isSecureContext", "get_isSecureContext", null },
            .{ "crossOriginIsolated", "get_crossOriginIsolated", null },
            .{ "indexedDB", "get_indexedDB", null },
            .{ "performance", "get_performance", "set_performance" },
            .{ "scheduler", "get_scheduler", "set_scheduler" },
            .{ "caches", "get_caches", null },
            .{ "trustedTypes", "get_trustedTypes", null },
            .{ "crypto", "get_crypto", null },
            .{ "sessionStorage", "get_sessionStorage", null },
            .{ "localStorage", "get_localStorage", null },
            .{ "pushManager", "get_pushManager", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "cookieStore",
            "viewport",
            "screen",
            "visualViewport",
            "documentPictureInPicture",
            "external",
            "speechSynthesis",
            "indexedDB",
            "caches",
            "crypto",
        };

        /// [PutForwards] attributes: setting the attribute forwards to a property on the value
        /// Format: { "attrName", "forwardedProperty" }
        pub const put_forwards_attributes = webidl.exposure.rows(.{
            .{ implemented.get_location, .{ "location", "href" } },
        });

        /// [LegacyLenientThis] attributes: do NOT throw TypeError on invalid this
        /// Getters return undefined, setters silently return
        pub const lenient_this_attributes = .{
            "onmouseenter",
            "onmouseleave",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "close", "call_close", 0 },
            .{ "stop", "call_stop", 0 },
            .{ "focus", "call_focus", 0 },
            .{ "blur", "call_blur", 0 },
            .{ "open", "call_open", 0 },
            .{ "alert", "call_alert", 0 },
            .{ "confirm", "call_confirm", 0 },
            .{ "prompt", "call_prompt", 0 },
            .{ "print", "call_print", 0 },
            .{ "postMessage", "call_postMessage", 1 },
            .{ "navigate", "call_navigate", 1 },
            .{ "requestResize", "call_requestResize", 0 },
            .{ "matchMedia", "call_matchMedia", 1 },
            .{ "moveTo", "call_moveTo", 2 },
            .{ "moveBy", "call_moveBy", 2 },
            .{ "resizeTo", "call_resizeTo", 2 },
            .{ "resizeBy", "call_resizeBy", 2 },
            .{ "scroll", "call_scroll", 0 },
            .{ "scrollTo", "call_scrollTo", 0 },
            .{ "scrollBy", "call_scrollBy", 0 },
            .{ "getComputedStyle", "call_getComputedStyle", 1 },
            .{ "getDigitalGoodsService", "call_getDigitalGoodsService", 1 },
            .{ "fetchLater", "call_fetchLater", 1 },
            .{ "showOpenFilePicker", "call_showOpenFilePicker", 0 },
            .{ "showSaveFilePicker", "call_showSaveFilePicker", 0 },
            .{ "showDirectoryPicker", "call_showDirectoryPicker", 0 },
            .{ "captureEvents", "call_captureEvents", 0 },
            .{ "releaseEvents", "call_releaseEvents", 0 },
            .{ "queryLocalFonts", "call_queryLocalFonts", 0 },
            .{ "requestIdleCallback", "call_requestIdleCallback", 1 },
            .{ "cancelIdleCallback", "call_cancelIdleCallback", 1 },
            .{ "getSelection", "call_getSelection", 0 },
            .{ "find", "call_find", 0 },
            .{ "getScreenDetails", "call_getScreenDetails", 0 },
            .{ "minimize", "call_minimize", 0 },
            .{ "maximize", "call_maximize", 0 },
            .{ "restore", "call_restore", 0 },
            .{ "setResizable", "call_setResizable", 1 },
            .{ "reportError", "call_reportError", 1 },
            .{ "btoa", "call_btoa", 1 },
            .{ "atob", "call_atob", 1 },
            .{ "setTimeout", "call_setTimeout", 1 },
            .{ "clearTimeout", "call_clearTimeout", 0 },
            .{ "setInterval", "call_setInterval", 1 },
            .{ "clearInterval", "call_clearInterval", 0 },
            .{ "queueMicrotask", "call_queueMicrotask", 1 },
            .{ "createImageBitmap", "call_createImageBitmap", 1 },
            .{ "structuredClone", "call_structuredClone", 1 },
            .{ "fetch", "call_fetch", 1 },
            .{ "requestAnimationFrame", "call_requestAnimationFrame", 1 },
            .{ "cancelAnimationFrame", "call_cancelAnimationFrame", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "close",
            "stop",
            "focus",
            "blur",
            "open",
            "alert",
            "confirm",
            "prompt",
            "print",
            "postMessage",
            "navigate",
            "requestResize",
            "matchMedia",
            "moveTo",
            "moveBy",
            "resizeTo",
            "resizeBy",
            "scroll",
            "scrollTo",
            "scrollBy",
            "getComputedStyle",
            "getDigitalGoodsService",
            "fetchLater",
            "showOpenFilePicker",
            "showSaveFilePicker",
            "showDirectoryPicker",
            "captureEvents",
            "releaseEvents",
            "queryLocalFonts",
            "requestIdleCallback",
            "cancelIdleCallback",
            "getSelection",
            "find",
            "getScreenDetails",
            "minimize",
            "maximize",
            "restore",
            "setResizable",
            "reportError",
            "btoa",
            "atob",
            "setTimeout",
            "clearTimeout",
            "setInterval",
            "clearInterval",
            "queueMicrotask",
            "createImageBitmap",
            "structuredClone",
            "fetch",
            "requestAnimationFrame",
            "cancelAnimationFrame",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("Window", implemented, .{
            .{ "window", "get_window", null },
            .{ "self", "get_self", "set_self" },
            .{ "document", "get_document", null },
            .{ "name", "get_name", "set_name" },
            .{ "location", "get_location", "set_location" },
            .{ "history", "get_history", null },
            .{ "navigation", "get_navigation", "set_navigation" },
            .{ "customElements", "get_customElements", null },
            .{ "locationbar", "get_locationbar", "set_locationbar" },
            .{ "menubar", "get_menubar", "set_menubar" },
            .{ "personalbar", "get_personalbar", "set_personalbar" },
            .{ "scrollbars", "get_scrollbars", "set_scrollbars" },
            .{ "statusbar", "get_statusbar", "set_statusbar" },
            .{ "toolbar", "get_toolbar", "set_toolbar" },
            .{ "status", "get_status", "set_status" },
            .{ "closed", "get_closed", null },
            .{ "frames", "get_frames", "set_frames" },
            .{ "length", "get_length", "set_length" },
            .{ "top", "get_top", null },
            .{ "opener", "get_opener", "set_opener" },
            .{ "parent", "get_parent", "set_parent" },
            .{ "frameElement", "get_frameElement", null },
            .{ "navigator", "get_navigator", null },
            .{ "clientInformation", "get_clientInformation", "set_clientInformation" },
            .{ "originAgentCluster", "get_originAgentCluster", null },
            .{ "credentialless", "get_credentialless", null },
            .{ "orientation", "get_orientation", null },
            .{ "onorientationchange", "get_onorientationchange", "set_onorientationchange" },
            .{ "cookieStore", "get_cookieStore", null },
            .{ "crashReport", "get_crashReport", null },
            .{ "viewport", "get_viewport", "set_viewport" },
            .{ "screen", "get_screen", "set_screen" },
            .{ "visualViewport", "get_visualViewport", "set_visualViewport" },
            .{ "innerWidth", "get_innerWidth", "set_innerWidth" },
            .{ "innerHeight", "get_innerHeight", "set_innerHeight" },
            .{ "scrollX", "get_scrollX", "set_scrollX" },
            .{ "pageXOffset", "get_pageXOffset", "set_pageXOffset" },
            .{ "scrollY", "get_scrollY", "set_scrollY" },
            .{ "pageYOffset", "get_pageYOffset", "set_pageYOffset" },
            .{ "screenX", "get_screenX", "set_screenX" },
            .{ "screenLeft", "get_screenLeft", "set_screenLeft" },
            .{ "screenY", "get_screenY", "set_screenY" },
            .{ "screenTop", "get_screenTop", "set_screenTop" },
            .{ "outerWidth", "get_outerWidth", "set_outerWidth" },
            .{ "outerHeight", "get_outerHeight", "set_outerHeight" },
            .{ "devicePixelRatio", "get_devicePixelRatio", "set_devicePixelRatio" },
            .{ "documentPictureInPicture", "get_documentPictureInPicture", null },
            .{ "event", "get_event", "set_event" },
            .{ "fence", "get_fence", null },
            .{ "external", "get_external", "set_external" },
            .{ "onappinstalled", "get_onappinstalled", "set_onappinstalled" },
            .{ "onbeforeinstallprompt", "get_onbeforeinstallprompt", "set_onbeforeinstallprompt" },
            .{ "ondeviceorientation", "get_ondeviceorientation", "set_ondeviceorientation" },
            .{ "ondeviceorientationabsolute", "get_ondeviceorientationabsolute", "set_ondeviceorientationabsolute" },
            .{ "ondevicemotion", "get_ondevicemotion", "set_ondevicemotion" },
            .{ "portalHost", "get_portalHost", null },
            .{ "speechSynthesis", "get_speechSynthesis", null },
            .{ "launchQueue", "get_launchQueue", null },
            .{ "onabort", "get_onabort", "set_onabort" },
            .{ "onauxclick", "get_onauxclick", "set_onauxclick" },
            .{ "onbeforeinput", "get_onbeforeinput", "set_onbeforeinput" },
            .{ "onbeforematch", "get_onbeforematch", "set_onbeforematch" },
            .{ "onbeforetoggle", "get_onbeforetoggle", "set_onbeforetoggle" },
            .{ "onblur", "get_onblur", "set_onblur" },
            .{ "oncancel", "get_oncancel", "set_oncancel" },
            .{ "oncanplay", "get_oncanplay", "set_oncanplay" },
            .{ "oncanplaythrough", "get_oncanplaythrough", "set_oncanplaythrough" },
            .{ "onchange", "get_onchange", "set_onchange" },
            .{ "onclick", "get_onclick", "set_onclick" },
            .{ "onclose", "get_onclose", "set_onclose" },
            .{ "oncommand", "get_oncommand", "set_oncommand" },
            .{ "oncontextlost", "get_oncontextlost", "set_oncontextlost" },
            .{ "oncontextmenu", "get_oncontextmenu", "set_oncontextmenu" },
            .{ "oncontextrestored", "get_oncontextrestored", "set_oncontextrestored" },
            .{ "oncopy", "get_oncopy", "set_oncopy" },
            .{ "oncuechange", "get_oncuechange", "set_oncuechange" },
            .{ "oncut", "get_oncut", "set_oncut" },
            .{ "ondblclick", "get_ondblclick", "set_ondblclick" },
            .{ "ondrag", "get_ondrag", "set_ondrag" },
            .{ "ondragend", "get_ondragend", "set_ondragend" },
            .{ "ondragenter", "get_ondragenter", "set_ondragenter" },
            .{ "ondragleave", "get_ondragleave", "set_ondragleave" },
            .{ "ondragover", "get_ondragover", "set_ondragover" },
            .{ "ondragstart", "get_ondragstart", "set_ondragstart" },
            .{ "ondrop", "get_ondrop", "set_ondrop" },
            .{ "ondurationchange", "get_ondurationchange", "set_ondurationchange" },
            .{ "onemptied", "get_onemptied", "set_onemptied" },
            .{ "onended", "get_onended", "set_onended" },
            .{ "onerror", "get_onerror", "set_onerror" },
            .{ "onfocus", "get_onfocus", "set_onfocus" },
            .{ "onformdata", "get_onformdata", "set_onformdata" },
            .{ "oninput", "get_oninput", "set_oninput" },
            .{ "oninvalid", "get_oninvalid", "set_oninvalid" },
            .{ "onkeydown", "get_onkeydown", "set_onkeydown" },
            .{ "onkeypress", "get_onkeypress", "set_onkeypress" },
            .{ "onkeyup", "get_onkeyup", "set_onkeyup" },
            .{ "onload", "get_onload", "set_onload" },
            .{ "onloadeddata", "get_onloadeddata", "set_onloadeddata" },
            .{ "onloadedmetadata", "get_onloadedmetadata", "set_onloadedmetadata" },
            .{ "onloadstart", "get_onloadstart", "set_onloadstart" },
            .{ "onmousedown", "get_onmousedown", "set_onmousedown" },
            .{ "onmouseenter", "get_onmouseenter", "set_onmouseenter" },
            .{ "onmouseleave", "get_onmouseleave", "set_onmouseleave" },
            .{ "onmousemove", "get_onmousemove", "set_onmousemove" },
            .{ "onmouseout", "get_onmouseout", "set_onmouseout" },
            .{ "onmouseover", "get_onmouseover", "set_onmouseover" },
            .{ "onmouseup", "get_onmouseup", "set_onmouseup" },
            .{ "onpaste", "get_onpaste", "set_onpaste" },
            .{ "onpause", "get_onpause", "set_onpause" },
            .{ "onplay", "get_onplay", "set_onplay" },
            .{ "onplaying", "get_onplaying", "set_onplaying" },
            .{ "onprogress", "get_onprogress", "set_onprogress" },
            .{ "onratechange", "get_onratechange", "set_onratechange" },
            .{ "onreset", "get_onreset", "set_onreset" },
            .{ "onresize", "get_onresize", "set_onresize" },
            .{ "onscroll", "get_onscroll", "set_onscroll" },
            .{ "onscrollend", "get_onscrollend", "set_onscrollend" },
            .{ "onsecuritypolicyviolation", "get_onsecuritypolicyviolation", "set_onsecuritypolicyviolation" },
            .{ "onseeked", "get_onseeked", "set_onseeked" },
            .{ "onseeking", "get_onseeking", "set_onseeking" },
            .{ "onselect", "get_onselect", "set_onselect" },
            .{ "onslotchange", "get_onslotchange", "set_onslotchange" },
            .{ "onstalled", "get_onstalled", "set_onstalled" },
            .{ "onsubmit", "get_onsubmit", "set_onsubmit" },
            .{ "onsuspend", "get_onsuspend", "set_onsuspend" },
            .{ "ontimeupdate", "get_ontimeupdate", "set_ontimeupdate" },
            .{ "ontoggle", "get_ontoggle", "set_ontoggle" },
            .{ "onvolumechange", "get_onvolumechange", "set_onvolumechange" },
            .{ "onwaiting", "get_onwaiting", "set_onwaiting" },
            .{ "onwebkitanimationend", "get_onwebkitanimationend", "set_onwebkitanimationend" },
            .{ "onwebkitanimationiteration", "get_onwebkitanimationiteration", "set_onwebkitanimationiteration" },
            .{ "onwebkitanimationstart", "get_onwebkitanimationstart", "set_onwebkitanimationstart" },
            .{ "onwebkittransitionend", "get_onwebkittransitionend", "set_onwebkittransitionend" },
            .{ "onwheel", "get_onwheel", "set_onwheel" },
            .{ "onanimationstart", "get_onanimationstart", "set_onanimationstart" },
            .{ "onanimationiteration", "get_onanimationiteration", "set_onanimationiteration" },
            .{ "onanimationend", "get_onanimationend", "set_onanimationend" },
            .{ "onanimationcancel", "get_onanimationcancel", "set_onanimationcancel" },
            .{ "onsnapchanged", "get_onsnapchanged", "set_onsnapchanged" },
            .{ "onsnapchanging", "get_onsnapchanging", "set_onsnapchanging" },
            .{ "ontransitionrun", "get_ontransitionrun", "set_ontransitionrun" },
            .{ "ontransitionstart", "get_ontransitionstart", "set_ontransitionstart" },
            .{ "ontransitionend", "get_ontransitionend", "set_ontransitionend" },
            .{ "ontransitioncancel", "get_ontransitioncancel", "set_ontransitioncancel" },
            .{ "onfencedtreeclick", "get_onfencedtreeclick", "set_onfencedtreeclick" },
            .{ "oninstallresult", "get_oninstallresult", "set_oninstallresult" },
            .{ "onpointerover", "get_onpointerover", "set_onpointerover" },
            .{ "onpointerenter", "get_onpointerenter", "set_onpointerenter" },
            .{ "onpointerdown", "get_onpointerdown", "set_onpointerdown" },
            .{ "onpointermove", "get_onpointermove", "set_onpointermove" },
            .{ "onpointerrawupdate", "get_onpointerrawupdate", "set_onpointerrawupdate" },
            .{ "onpointerup", "get_onpointerup", "set_onpointerup" },
            .{ "onpointercancel", "get_onpointercancel", "set_onpointercancel" },
            .{ "onpointerout", "get_onpointerout", "set_onpointerout" },
            .{ "onpointerleave", "get_onpointerleave", "set_onpointerleave" },
            .{ "ongotpointercapture", "get_ongotpointercapture", "set_ongotpointercapture" },
            .{ "onlostpointercapture", "get_onlostpointercapture", "set_onlostpointercapture" },
            .{ "onselectstart", "get_onselectstart", "set_onselectstart" },
            .{ "onselectionchange", "get_onselectionchange", "set_onselectionchange" },
            .{ "ontouchstart", "get_ontouchstart", "set_ontouchstart" },
            .{ "ontouchend", "get_ontouchend", "set_ontouchend" },
            .{ "ontouchmove", "get_ontouchmove", "set_ontouchmove" },
            .{ "ontouchcancel", "get_ontouchcancel", "set_ontouchcancel" },
            .{ "onbeforexrselect", "get_onbeforexrselect", "set_onbeforexrselect" },
            .{ "onafterprint", "get_onafterprint", "set_onafterprint" },
            .{ "onbeforeprint", "get_onbeforeprint", "set_onbeforeprint" },
            .{ "onbeforeunload", "get_onbeforeunload", "set_onbeforeunload" },
            .{ "onhashchange", "get_onhashchange", "set_onhashchange" },
            .{ "onlanguagechange", "get_onlanguagechange", "set_onlanguagechange" },
            .{ "onmessage", "get_onmessage", "set_onmessage" },
            .{ "onmessageerror", "get_onmessageerror", "set_onmessageerror" },
            .{ "onoffline", "get_onoffline", "set_onoffline" },
            .{ "ononline", "get_ononline", "set_ononline" },
            .{ "onpagehide", "get_onpagehide", "set_onpagehide" },
            .{ "onpagereveal", "get_onpagereveal", "set_onpagereveal" },
            .{ "onpageshow", "get_onpageshow", "set_onpageshow" },
            .{ "onpageswap", "get_onpageswap", "set_onpageswap" },
            .{ "onpopstate", "get_onpopstate", "set_onpopstate" },
            .{ "onrejectionhandled", "get_onrejectionhandled", "set_onrejectionhandled" },
            .{ "onstorage", "get_onstorage", "set_onstorage" },
            .{ "onunhandledrejection", "get_onunhandledrejection", "set_onunhandledrejection" },
            .{ "onunload", "get_onunload", "set_onunload" },
            .{ "ongamepadconnected", "get_ongamepadconnected", "set_ongamepadconnected" },
            .{ "ongamepaddisconnected", "get_ongamepaddisconnected", "set_ongamepaddisconnected" },
            .{ "onportalactivate", "get_onportalactivate", "set_onportalactivate" },
            .{ "origin", "get_origin", "set_origin" },
            .{ "isSecureContext", "get_isSecureContext", null },
            .{ "crossOriginIsolated", "get_crossOriginIsolated", null },
            .{ "indexedDB", "get_indexedDB", null },
            .{ "performance", "get_performance", "set_performance" },
            .{ "scheduler", "get_scheduler", "set_scheduler" },
            .{ "caches", "get_caches", null },
            .{ "trustedTypes", "get_trustedTypes", null },
            .{ "crypto", "get_crypto", null },
            .{ "sessionStorage", "get_sessionStorage", null },
            .{ "localStorage", "get_localStorage", null },
            .{ "pushManager", "get_pushManager", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("Window", implemented, .{});

        pub const has_constructor = false;
        pub const unforgeable_members = webidl.exposure.rows(.{ .{ implemented.get_window, "window" }, .{ implemented.get_document, "document" }, .{ implemented.get_location, "location" }, .{ implemented.get_top, "top" } });

        /// WebIDL 2.5.6 special operations, own or inherited (the derived-most):
        /// the function that runs each. The binding installs indexed and named
        /// property handlers from this table (webidl.SpecialOperations).
        pub const special_operations: webidl.SpecialOperations = .{
            .indexed_getter = .{ .function = "call_getter__1", .implemented = @hasDecl(WindowImpl, "call_getter__1") },
            .named_getter = .{ .function = "call_getter", .implemented = @hasDecl(WindowImpl, "call_getter") },
            .supported_property_name = .{ .function = "isSupportedPropertyName", .implemented = @hasDecl(WindowImpl, "isSupportedPropertyName") },
            .legacy_unenumerable_named_properties = true,
        };

        /// [SecureContext] members - their own, their partial interface's or
        /// their mixin's: hidden in a realm that is not a secure context
        /// (WebIDL 3.3.13).
        pub const secure_context_members = .{
            "cookieStore",
            "documentPictureInPicture",
            "ondeviceorientation",
            "ondeviceorientationabsolute",
            "ondevicemotion",
            "onpointerrawupdate",
            "caches",
            "pushManager",
            "getDigitalGoodsService",
            "fetchLater",
            "showOpenFilePicker",
            "showSaveFilePicker",
            "showDirectoryPicker",
            "queryLocalFonts",
            "getScreenDetails",
            "minimize",
            "maximize",
            "restore",
            "setResizable",
        };
        /// Member-level [Exposed] overrides; unlisted members inherit the interface.
        pub const exposed_members = .{
            .{ "documentPictureInPicture", .{"Window"} },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_cookieStore: ?*runtime.Instance = null,
            cached_viewport: ?*runtime.Instance = null,
            cached_screen: ?*runtime.Instance = null,
            cached_visualViewport: ?*runtime.Instance = null,
            cached_documentPictureInPicture: ?*runtime.Instance = null,
            cached_external: ?*runtime.Instance = null,
            cached_speechSynthesis: ?*runtime.Instance = null,
            cached_indexedDB: ?*runtime.Instance = null,
            cached_caches: ?*runtime.Instance = null,
            cached_crypto: ?*runtime.Instance = null,
            _internal: ?*WindowImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_caches = if (implemented.get_caches) &get_caches else null,
        .get_clientInformation = if (implemented.get_clientInformation) &get_clientInformation else null,
        .get_closed = if (implemented.get_closed) &get_closed else null,
        .get_cookieStore = if (implemented.get_cookieStore) &get_cookieStore else null,
        .get_crashReport = if (implemented.get_crashReport) &get_crashReport else null,
        .get_credentialless = if (implemented.get_credentialless) &get_credentialless else null,
        .get_crossOriginIsolated = if (implemented.get_crossOriginIsolated) &get_crossOriginIsolated else null,
        .get_crypto = if (implemented.get_crypto) &get_crypto else null,
        .get_customElements = if (implemented.get_customElements) &get_customElements else null,
        .get_devicePixelRatio = if (implemented.get_devicePixelRatio) &get_devicePixelRatio else null,
        .get_document = if (implemented.get_document) &get_document else null,
        .get_documentPictureInPicture = if (implemented.get_documentPictureInPicture) &get_documentPictureInPicture else null,
        .get_event = if (implemented.get_event) &get_event else null,
        .get_external = if (implemented.get_external) &get_external else null,
        .get_fence = if (implemented.get_fence) &get_fence else null,
        .get_frameElement = if (implemented.get_frameElement) &get_frameElement else null,
        .get_frames = if (implemented.get_frames) &get_frames else null,
        .get_history = if (implemented.get_history) &get_history else null,
        .get_indexedDB = if (implemented.get_indexedDB) &get_indexedDB else null,
        .get_innerHeight = if (implemented.get_innerHeight) &get_innerHeight else null,
        .get_innerWidth = if (implemented.get_innerWidth) &get_innerWidth else null,
        .get_isSecureContext = if (implemented.get_isSecureContext) &get_isSecureContext else null,
        .get_launchQueue = if (implemented.get_launchQueue) &get_launchQueue else null,
        .get_length = if (implemented.get_length) &get_length else null,
        .get_localStorage = if (implemented.get_localStorage) &get_localStorage else null,
        .get_location = if (implemented.get_location) &get_location else null,
        .get_locationbar = if (implemented.get_locationbar) &get_locationbar else null,
        .get_menubar = if (implemented.get_menubar) &get_menubar else null,
        .get_name = if (implemented.get_name) &get_name else null,
        .get_navigation = if (implemented.get_navigation) &get_navigation else null,
        .get_navigator = if (implemented.get_navigator) &get_navigator else null,
        .get_onabort = if (implemented.get_onabort) &get_onabort else null,
        .get_onafterprint = if (implemented.get_onafterprint) &get_onafterprint else null,
        .get_onanimationcancel = if (implemented.get_onanimationcancel) &get_onanimationcancel else null,
        .get_onanimationend = if (implemented.get_onanimationend) &get_onanimationend else null,
        .get_onanimationiteration = if (implemented.get_onanimationiteration) &get_onanimationiteration else null,
        .get_onanimationstart = if (implemented.get_onanimationstart) &get_onanimationstart else null,
        .get_onappinstalled = if (implemented.get_onappinstalled) &get_onappinstalled else null,
        .get_onauxclick = if (implemented.get_onauxclick) &get_onauxclick else null,
        .get_onbeforeinput = if (implemented.get_onbeforeinput) &get_onbeforeinput else null,
        .get_onbeforeinstallprompt = if (implemented.get_onbeforeinstallprompt) &get_onbeforeinstallprompt else null,
        .get_onbeforematch = if (implemented.get_onbeforematch) &get_onbeforematch else null,
        .get_onbeforeprint = if (implemented.get_onbeforeprint) &get_onbeforeprint else null,
        .get_onbeforetoggle = if (implemented.get_onbeforetoggle) &get_onbeforetoggle else null,
        .get_onbeforeunload = if (implemented.get_onbeforeunload) &get_onbeforeunload else null,
        .get_onbeforexrselect = if (implemented.get_onbeforexrselect) &get_onbeforexrselect else null,
        .get_onblur = if (implemented.get_onblur) &get_onblur else null,
        .get_oncancel = if (implemented.get_oncancel) &get_oncancel else null,
        .get_oncanplay = if (implemented.get_oncanplay) &get_oncanplay else null,
        .get_oncanplaythrough = if (implemented.get_oncanplaythrough) &get_oncanplaythrough else null,
        .get_onchange = if (implemented.get_onchange) &get_onchange else null,
        .get_onclick = if (implemented.get_onclick) &get_onclick else null,
        .get_onclose = if (implemented.get_onclose) &get_onclose else null,
        .get_oncommand = if (implemented.get_oncommand) &get_oncommand else null,
        .get_oncontextlost = if (implemented.get_oncontextlost) &get_oncontextlost else null,
        .get_oncontextmenu = if (implemented.get_oncontextmenu) &get_oncontextmenu else null,
        .get_oncontextrestored = if (implemented.get_oncontextrestored) &get_oncontextrestored else null,
        .get_oncopy = if (implemented.get_oncopy) &get_oncopy else null,
        .get_oncuechange = if (implemented.get_oncuechange) &get_oncuechange else null,
        .get_oncut = if (implemented.get_oncut) &get_oncut else null,
        .get_ondblclick = if (implemented.get_ondblclick) &get_ondblclick else null,
        .get_ondevicemotion = if (implemented.get_ondevicemotion) &get_ondevicemotion else null,
        .get_ondeviceorientation = if (implemented.get_ondeviceorientation) &get_ondeviceorientation else null,
        .get_ondeviceorientationabsolute = if (implemented.get_ondeviceorientationabsolute) &get_ondeviceorientationabsolute else null,
        .get_ondrag = if (implemented.get_ondrag) &get_ondrag else null,
        .get_ondragend = if (implemented.get_ondragend) &get_ondragend else null,
        .get_ondragenter = if (implemented.get_ondragenter) &get_ondragenter else null,
        .get_ondragleave = if (implemented.get_ondragleave) &get_ondragleave else null,
        .get_ondragover = if (implemented.get_ondragover) &get_ondragover else null,
        .get_ondragstart = if (implemented.get_ondragstart) &get_ondragstart else null,
        .get_ondrop = if (implemented.get_ondrop) &get_ondrop else null,
        .get_ondurationchange = if (implemented.get_ondurationchange) &get_ondurationchange else null,
        .get_onemptied = if (implemented.get_onemptied) &get_onemptied else null,
        .get_onended = if (implemented.get_onended) &get_onended else null,
        .get_onerror = if (implemented.get_onerror) &get_onerror else null,
        .get_onfencedtreeclick = if (implemented.get_onfencedtreeclick) &get_onfencedtreeclick else null,
        .get_onfocus = if (implemented.get_onfocus) &get_onfocus else null,
        .get_onformdata = if (implemented.get_onformdata) &get_onformdata else null,
        .get_ongamepadconnected = if (implemented.get_ongamepadconnected) &get_ongamepadconnected else null,
        .get_ongamepaddisconnected = if (implemented.get_ongamepaddisconnected) &get_ongamepaddisconnected else null,
        .get_ongotpointercapture = if (implemented.get_ongotpointercapture) &get_ongotpointercapture else null,
        .get_onhashchange = if (implemented.get_onhashchange) &get_onhashchange else null,
        .get_oninput = if (implemented.get_oninput) &get_oninput else null,
        .get_oninstallresult = if (implemented.get_oninstallresult) &get_oninstallresult else null,
        .get_oninvalid = if (implemented.get_oninvalid) &get_oninvalid else null,
        .get_onkeydown = if (implemented.get_onkeydown) &get_onkeydown else null,
        .get_onkeypress = if (implemented.get_onkeypress) &get_onkeypress else null,
        .get_onkeyup = if (implemented.get_onkeyup) &get_onkeyup else null,
        .get_onlanguagechange = if (implemented.get_onlanguagechange) &get_onlanguagechange else null,
        .get_onload = if (implemented.get_onload) &get_onload else null,
        .get_onloadeddata = if (implemented.get_onloadeddata) &get_onloadeddata else null,
        .get_onloadedmetadata = if (implemented.get_onloadedmetadata) &get_onloadedmetadata else null,
        .get_onloadstart = if (implemented.get_onloadstart) &get_onloadstart else null,
        .get_onlostpointercapture = if (implemented.get_onlostpointercapture) &get_onlostpointercapture else null,
        .get_onmessage = if (implemented.get_onmessage) &get_onmessage else null,
        .get_onmessageerror = if (implemented.get_onmessageerror) &get_onmessageerror else null,
        .get_onmousedown = if (implemented.get_onmousedown) &get_onmousedown else null,
        .get_onmouseenter = if (implemented.get_onmouseenter) &get_onmouseenter else null,
        .get_onmouseleave = if (implemented.get_onmouseleave) &get_onmouseleave else null,
        .get_onmousemove = if (implemented.get_onmousemove) &get_onmousemove else null,
        .get_onmouseout = if (implemented.get_onmouseout) &get_onmouseout else null,
        .get_onmouseover = if (implemented.get_onmouseover) &get_onmouseover else null,
        .get_onmouseup = if (implemented.get_onmouseup) &get_onmouseup else null,
        .get_onoffline = if (implemented.get_onoffline) &get_onoffline else null,
        .get_ononline = if (implemented.get_ononline) &get_ononline else null,
        .get_onorientationchange = if (implemented.get_onorientationchange) &get_onorientationchange else null,
        .get_onpagehide = if (implemented.get_onpagehide) &get_onpagehide else null,
        .get_onpagereveal = if (implemented.get_onpagereveal) &get_onpagereveal else null,
        .get_onpageshow = if (implemented.get_onpageshow) &get_onpageshow else null,
        .get_onpageswap = if (implemented.get_onpageswap) &get_onpageswap else null,
        .get_onpaste = if (implemented.get_onpaste) &get_onpaste else null,
        .get_onpause = if (implemented.get_onpause) &get_onpause else null,
        .get_onplay = if (implemented.get_onplay) &get_onplay else null,
        .get_onplaying = if (implemented.get_onplaying) &get_onplaying else null,
        .get_onpointercancel = if (implemented.get_onpointercancel) &get_onpointercancel else null,
        .get_onpointerdown = if (implemented.get_onpointerdown) &get_onpointerdown else null,
        .get_onpointerenter = if (implemented.get_onpointerenter) &get_onpointerenter else null,
        .get_onpointerleave = if (implemented.get_onpointerleave) &get_onpointerleave else null,
        .get_onpointermove = if (implemented.get_onpointermove) &get_onpointermove else null,
        .get_onpointerout = if (implemented.get_onpointerout) &get_onpointerout else null,
        .get_onpointerover = if (implemented.get_onpointerover) &get_onpointerover else null,
        .get_onpointerrawupdate = if (implemented.get_onpointerrawupdate) &get_onpointerrawupdate else null,
        .get_onpointerup = if (implemented.get_onpointerup) &get_onpointerup else null,
        .get_onpopstate = if (implemented.get_onpopstate) &get_onpopstate else null,
        .get_onportalactivate = if (implemented.get_onportalactivate) &get_onportalactivate else null,
        .get_onprogress = if (implemented.get_onprogress) &get_onprogress else null,
        .get_onratechange = if (implemented.get_onratechange) &get_onratechange else null,
        .get_onrejectionhandled = if (implemented.get_onrejectionhandled) &get_onrejectionhandled else null,
        .get_onreset = if (implemented.get_onreset) &get_onreset else null,
        .get_onresize = if (implemented.get_onresize) &get_onresize else null,
        .get_onscroll = if (implemented.get_onscroll) &get_onscroll else null,
        .get_onscrollend = if (implemented.get_onscrollend) &get_onscrollend else null,
        .get_onsecuritypolicyviolation = if (implemented.get_onsecuritypolicyviolation) &get_onsecuritypolicyviolation else null,
        .get_onseeked = if (implemented.get_onseeked) &get_onseeked else null,
        .get_onseeking = if (implemented.get_onseeking) &get_onseeking else null,
        .get_onselect = if (implemented.get_onselect) &get_onselect else null,
        .get_onselectionchange = if (implemented.get_onselectionchange) &get_onselectionchange else null,
        .get_onselectstart = if (implemented.get_onselectstart) &get_onselectstart else null,
        .get_onslotchange = if (implemented.get_onslotchange) &get_onslotchange else null,
        .get_onsnapchanged = if (implemented.get_onsnapchanged) &get_onsnapchanged else null,
        .get_onsnapchanging = if (implemented.get_onsnapchanging) &get_onsnapchanging else null,
        .get_onstalled = if (implemented.get_onstalled) &get_onstalled else null,
        .get_onstorage = if (implemented.get_onstorage) &get_onstorage else null,
        .get_onsubmit = if (implemented.get_onsubmit) &get_onsubmit else null,
        .get_onsuspend = if (implemented.get_onsuspend) &get_onsuspend else null,
        .get_ontimeupdate = if (implemented.get_ontimeupdate) &get_ontimeupdate else null,
        .get_ontoggle = if (implemented.get_ontoggle) &get_ontoggle else null,
        .get_ontouchcancel = if (implemented.get_ontouchcancel) &get_ontouchcancel else null,
        .get_ontouchend = if (implemented.get_ontouchend) &get_ontouchend else null,
        .get_ontouchmove = if (implemented.get_ontouchmove) &get_ontouchmove else null,
        .get_ontouchstart = if (implemented.get_ontouchstart) &get_ontouchstart else null,
        .get_ontransitioncancel = if (implemented.get_ontransitioncancel) &get_ontransitioncancel else null,
        .get_ontransitionend = if (implemented.get_ontransitionend) &get_ontransitionend else null,
        .get_ontransitionrun = if (implemented.get_ontransitionrun) &get_ontransitionrun else null,
        .get_ontransitionstart = if (implemented.get_ontransitionstart) &get_ontransitionstart else null,
        .get_onunhandledrejection = if (implemented.get_onunhandledrejection) &get_onunhandledrejection else null,
        .get_onunload = if (implemented.get_onunload) &get_onunload else null,
        .get_onvolumechange = if (implemented.get_onvolumechange) &get_onvolumechange else null,
        .get_onwaiting = if (implemented.get_onwaiting) &get_onwaiting else null,
        .get_onwebkitanimationend = if (implemented.get_onwebkitanimationend) &get_onwebkitanimationend else null,
        .get_onwebkitanimationiteration = if (implemented.get_onwebkitanimationiteration) &get_onwebkitanimationiteration else null,
        .get_onwebkitanimationstart = if (implemented.get_onwebkitanimationstart) &get_onwebkitanimationstart else null,
        .get_onwebkittransitionend = if (implemented.get_onwebkittransitionend) &get_onwebkittransitionend else null,
        .get_onwheel = if (implemented.get_onwheel) &get_onwheel else null,
        .get_opener = if (implemented.get_opener) &get_opener else null,
        .get_orientation = if (implemented.get_orientation) &get_orientation else null,
        .get_origin = if (implemented.get_origin) &get_origin else null,
        .get_originAgentCluster = if (implemented.get_originAgentCluster) &get_originAgentCluster else null,
        .get_outerHeight = if (implemented.get_outerHeight) &get_outerHeight else null,
        .get_outerWidth = if (implemented.get_outerWidth) &get_outerWidth else null,
        .get_pageXOffset = if (implemented.get_pageXOffset) &get_pageXOffset else null,
        .get_pageYOffset = if (implemented.get_pageYOffset) &get_pageYOffset else null,
        .get_parent = if (implemented.get_parent) &get_parent else null,
        .get_performance = if (implemented.get_performance) &get_performance else null,
        .get_personalbar = if (implemented.get_personalbar) &get_personalbar else null,
        .get_portalHost = if (implemented.get_portalHost) &get_portalHost else null,
        .get_pushManager = if (implemented.get_pushManager) &get_pushManager else null,
        .get_scheduler = if (implemented.get_scheduler) &get_scheduler else null,
        .get_screen = if (implemented.get_screen) &get_screen else null,
        .get_screenLeft = if (implemented.get_screenLeft) &get_screenLeft else null,
        .get_screenTop = if (implemented.get_screenTop) &get_screenTop else null,
        .get_screenX = if (implemented.get_screenX) &get_screenX else null,
        .get_screenY = if (implemented.get_screenY) &get_screenY else null,
        .get_scrollX = if (implemented.get_scrollX) &get_scrollX else null,
        .get_scrollY = if (implemented.get_scrollY) &get_scrollY else null,
        .get_scrollbars = if (implemented.get_scrollbars) &get_scrollbars else null,
        .get_self = if (implemented.get_self) &get_self else null,
        .get_sessionStorage = if (implemented.get_sessionStorage) &get_sessionStorage else null,
        .get_speechSynthesis = if (implemented.get_speechSynthesis) &get_speechSynthesis else null,
        .get_status = if (implemented.get_status) &get_status else null,
        .get_statusbar = if (implemented.get_statusbar) &get_statusbar else null,
        .get_toolbar = if (implemented.get_toolbar) &get_toolbar else null,
        .get_top = if (implemented.get_top) &get_top else null,
        .get_trustedTypes = if (implemented.get_trustedTypes) &get_trustedTypes else null,
        .get_viewport = if (implemented.get_viewport) &get_viewport else null,
        .get_visualViewport = if (implemented.get_visualViewport) &get_visualViewport else null,
        .get_window = if (implemented.get_window) &get_window else null,

        .set_clientInformation = if (implemented.set_clientInformation) &set_clientInformation else null,
        .set_devicePixelRatio = if (implemented.set_devicePixelRatio) &set_devicePixelRatio else null,
        .set_event = if (implemented.set_event) &set_event else null,
        .set_external = if (implemented.set_external) &set_external else null,
        .set_frames = if (implemented.set_frames) &set_frames else null,
        .set_innerHeight = if (implemented.set_innerHeight) &set_innerHeight else null,
        .set_innerWidth = if (implemented.set_innerWidth) &set_innerWidth else null,
        .set_length = if (implemented.set_length) &set_length else null,
        .set_location = if (implemented.set_location) &set_location else null,
        .set_locationbar = if (implemented.set_locationbar) &set_locationbar else null,
        .set_menubar = if (implemented.set_menubar) &set_menubar else null,
        .set_name = if (implemented.set_name) &set_name else null,
        .set_navigation = if (implemented.set_navigation) &set_navigation else null,
        .set_onabort = if (implemented.set_onabort) &set_onabort else null,
        .set_onafterprint = if (implemented.set_onafterprint) &set_onafterprint else null,
        .set_onanimationcancel = if (implemented.set_onanimationcancel) &set_onanimationcancel else null,
        .set_onanimationend = if (implemented.set_onanimationend) &set_onanimationend else null,
        .set_onanimationiteration = if (implemented.set_onanimationiteration) &set_onanimationiteration else null,
        .set_onanimationstart = if (implemented.set_onanimationstart) &set_onanimationstart else null,
        .set_onappinstalled = if (implemented.set_onappinstalled) &set_onappinstalled else null,
        .set_onauxclick = if (implemented.set_onauxclick) &set_onauxclick else null,
        .set_onbeforeinput = if (implemented.set_onbeforeinput) &set_onbeforeinput else null,
        .set_onbeforeinstallprompt = if (implemented.set_onbeforeinstallprompt) &set_onbeforeinstallprompt else null,
        .set_onbeforematch = if (implemented.set_onbeforematch) &set_onbeforematch else null,
        .set_onbeforeprint = if (implemented.set_onbeforeprint) &set_onbeforeprint else null,
        .set_onbeforetoggle = if (implemented.set_onbeforetoggle) &set_onbeforetoggle else null,
        .set_onbeforeunload = if (implemented.set_onbeforeunload) &set_onbeforeunload else null,
        .set_onbeforexrselect = if (implemented.set_onbeforexrselect) &set_onbeforexrselect else null,
        .set_onblur = if (implemented.set_onblur) &set_onblur else null,
        .set_oncancel = if (implemented.set_oncancel) &set_oncancel else null,
        .set_oncanplay = if (implemented.set_oncanplay) &set_oncanplay else null,
        .set_oncanplaythrough = if (implemented.set_oncanplaythrough) &set_oncanplaythrough else null,
        .set_onchange = if (implemented.set_onchange) &set_onchange else null,
        .set_onclick = if (implemented.set_onclick) &set_onclick else null,
        .set_onclose = if (implemented.set_onclose) &set_onclose else null,
        .set_oncommand = if (implemented.set_oncommand) &set_oncommand else null,
        .set_oncontextlost = if (implemented.set_oncontextlost) &set_oncontextlost else null,
        .set_oncontextmenu = if (implemented.set_oncontextmenu) &set_oncontextmenu else null,
        .set_oncontextrestored = if (implemented.set_oncontextrestored) &set_oncontextrestored else null,
        .set_oncopy = if (implemented.set_oncopy) &set_oncopy else null,
        .set_oncuechange = if (implemented.set_oncuechange) &set_oncuechange else null,
        .set_oncut = if (implemented.set_oncut) &set_oncut else null,
        .set_ondblclick = if (implemented.set_ondblclick) &set_ondblclick else null,
        .set_ondevicemotion = if (implemented.set_ondevicemotion) &set_ondevicemotion else null,
        .set_ondeviceorientation = if (implemented.set_ondeviceorientation) &set_ondeviceorientation else null,
        .set_ondeviceorientationabsolute = if (implemented.set_ondeviceorientationabsolute) &set_ondeviceorientationabsolute else null,
        .set_ondrag = if (implemented.set_ondrag) &set_ondrag else null,
        .set_ondragend = if (implemented.set_ondragend) &set_ondragend else null,
        .set_ondragenter = if (implemented.set_ondragenter) &set_ondragenter else null,
        .set_ondragleave = if (implemented.set_ondragleave) &set_ondragleave else null,
        .set_ondragover = if (implemented.set_ondragover) &set_ondragover else null,
        .set_ondragstart = if (implemented.set_ondragstart) &set_ondragstart else null,
        .set_ondrop = if (implemented.set_ondrop) &set_ondrop else null,
        .set_ondurationchange = if (implemented.set_ondurationchange) &set_ondurationchange else null,
        .set_onemptied = if (implemented.set_onemptied) &set_onemptied else null,
        .set_onended = if (implemented.set_onended) &set_onended else null,
        .set_onerror = if (implemented.set_onerror) &set_onerror else null,
        .set_onfencedtreeclick = if (implemented.set_onfencedtreeclick) &set_onfencedtreeclick else null,
        .set_onfocus = if (implemented.set_onfocus) &set_onfocus else null,
        .set_onformdata = if (implemented.set_onformdata) &set_onformdata else null,
        .set_ongamepadconnected = if (implemented.set_ongamepadconnected) &set_ongamepadconnected else null,
        .set_ongamepaddisconnected = if (implemented.set_ongamepaddisconnected) &set_ongamepaddisconnected else null,
        .set_ongotpointercapture = if (implemented.set_ongotpointercapture) &set_ongotpointercapture else null,
        .set_onhashchange = if (implemented.set_onhashchange) &set_onhashchange else null,
        .set_oninput = if (implemented.set_oninput) &set_oninput else null,
        .set_oninstallresult = if (implemented.set_oninstallresult) &set_oninstallresult else null,
        .set_oninvalid = if (implemented.set_oninvalid) &set_oninvalid else null,
        .set_onkeydown = if (implemented.set_onkeydown) &set_onkeydown else null,
        .set_onkeypress = if (implemented.set_onkeypress) &set_onkeypress else null,
        .set_onkeyup = if (implemented.set_onkeyup) &set_onkeyup else null,
        .set_onlanguagechange = if (implemented.set_onlanguagechange) &set_onlanguagechange else null,
        .set_onload = if (implemented.set_onload) &set_onload else null,
        .set_onloadeddata = if (implemented.set_onloadeddata) &set_onloadeddata else null,
        .set_onloadedmetadata = if (implemented.set_onloadedmetadata) &set_onloadedmetadata else null,
        .set_onloadstart = if (implemented.set_onloadstart) &set_onloadstart else null,
        .set_onlostpointercapture = if (implemented.set_onlostpointercapture) &set_onlostpointercapture else null,
        .set_onmessage = if (implemented.set_onmessage) &set_onmessage else null,
        .set_onmessageerror = if (implemented.set_onmessageerror) &set_onmessageerror else null,
        .set_onmousedown = if (implemented.set_onmousedown) &set_onmousedown else null,
        .set_onmouseenter = if (implemented.set_onmouseenter) &set_onmouseenter else null,
        .set_onmouseleave = if (implemented.set_onmouseleave) &set_onmouseleave else null,
        .set_onmousemove = if (implemented.set_onmousemove) &set_onmousemove else null,
        .set_onmouseout = if (implemented.set_onmouseout) &set_onmouseout else null,
        .set_onmouseover = if (implemented.set_onmouseover) &set_onmouseover else null,
        .set_onmouseup = if (implemented.set_onmouseup) &set_onmouseup else null,
        .set_onoffline = if (implemented.set_onoffline) &set_onoffline else null,
        .set_ononline = if (implemented.set_ononline) &set_ononline else null,
        .set_onorientationchange = if (implemented.set_onorientationchange) &set_onorientationchange else null,
        .set_onpagehide = if (implemented.set_onpagehide) &set_onpagehide else null,
        .set_onpagereveal = if (implemented.set_onpagereveal) &set_onpagereveal else null,
        .set_onpageshow = if (implemented.set_onpageshow) &set_onpageshow else null,
        .set_onpageswap = if (implemented.set_onpageswap) &set_onpageswap else null,
        .set_onpaste = if (implemented.set_onpaste) &set_onpaste else null,
        .set_onpause = if (implemented.set_onpause) &set_onpause else null,
        .set_onplay = if (implemented.set_onplay) &set_onplay else null,
        .set_onplaying = if (implemented.set_onplaying) &set_onplaying else null,
        .set_onpointercancel = if (implemented.set_onpointercancel) &set_onpointercancel else null,
        .set_onpointerdown = if (implemented.set_onpointerdown) &set_onpointerdown else null,
        .set_onpointerenter = if (implemented.set_onpointerenter) &set_onpointerenter else null,
        .set_onpointerleave = if (implemented.set_onpointerleave) &set_onpointerleave else null,
        .set_onpointermove = if (implemented.set_onpointermove) &set_onpointermove else null,
        .set_onpointerout = if (implemented.set_onpointerout) &set_onpointerout else null,
        .set_onpointerover = if (implemented.set_onpointerover) &set_onpointerover else null,
        .set_onpointerrawupdate = if (implemented.set_onpointerrawupdate) &set_onpointerrawupdate else null,
        .set_onpointerup = if (implemented.set_onpointerup) &set_onpointerup else null,
        .set_onpopstate = if (implemented.set_onpopstate) &set_onpopstate else null,
        .set_onportalactivate = if (implemented.set_onportalactivate) &set_onportalactivate else null,
        .set_onprogress = if (implemented.set_onprogress) &set_onprogress else null,
        .set_onratechange = if (implemented.set_onratechange) &set_onratechange else null,
        .set_onrejectionhandled = if (implemented.set_onrejectionhandled) &set_onrejectionhandled else null,
        .set_onreset = if (implemented.set_onreset) &set_onreset else null,
        .set_onresize = if (implemented.set_onresize) &set_onresize else null,
        .set_onscroll = if (implemented.set_onscroll) &set_onscroll else null,
        .set_onscrollend = if (implemented.set_onscrollend) &set_onscrollend else null,
        .set_onsecuritypolicyviolation = if (implemented.set_onsecuritypolicyviolation) &set_onsecuritypolicyviolation else null,
        .set_onseeked = if (implemented.set_onseeked) &set_onseeked else null,
        .set_onseeking = if (implemented.set_onseeking) &set_onseeking else null,
        .set_onselect = if (implemented.set_onselect) &set_onselect else null,
        .set_onselectionchange = if (implemented.set_onselectionchange) &set_onselectionchange else null,
        .set_onselectstart = if (implemented.set_onselectstart) &set_onselectstart else null,
        .set_onslotchange = if (implemented.set_onslotchange) &set_onslotchange else null,
        .set_onsnapchanged = if (implemented.set_onsnapchanged) &set_onsnapchanged else null,
        .set_onsnapchanging = if (implemented.set_onsnapchanging) &set_onsnapchanging else null,
        .set_onstalled = if (implemented.set_onstalled) &set_onstalled else null,
        .set_onstorage = if (implemented.set_onstorage) &set_onstorage else null,
        .set_onsubmit = if (implemented.set_onsubmit) &set_onsubmit else null,
        .set_onsuspend = if (implemented.set_onsuspend) &set_onsuspend else null,
        .set_ontimeupdate = if (implemented.set_ontimeupdate) &set_ontimeupdate else null,
        .set_ontoggle = if (implemented.set_ontoggle) &set_ontoggle else null,
        .set_ontouchcancel = if (implemented.set_ontouchcancel) &set_ontouchcancel else null,
        .set_ontouchend = if (implemented.set_ontouchend) &set_ontouchend else null,
        .set_ontouchmove = if (implemented.set_ontouchmove) &set_ontouchmove else null,
        .set_ontouchstart = if (implemented.set_ontouchstart) &set_ontouchstart else null,
        .set_ontransitioncancel = if (implemented.set_ontransitioncancel) &set_ontransitioncancel else null,
        .set_ontransitionend = if (implemented.set_ontransitionend) &set_ontransitionend else null,
        .set_ontransitionrun = if (implemented.set_ontransitionrun) &set_ontransitionrun else null,
        .set_ontransitionstart = if (implemented.set_ontransitionstart) &set_ontransitionstart else null,
        .set_onunhandledrejection = if (implemented.set_onunhandledrejection) &set_onunhandledrejection else null,
        .set_onunload = if (implemented.set_onunload) &set_onunload else null,
        .set_onvolumechange = if (implemented.set_onvolumechange) &set_onvolumechange else null,
        .set_onwaiting = if (implemented.set_onwaiting) &set_onwaiting else null,
        .set_onwebkitanimationend = if (implemented.set_onwebkitanimationend) &set_onwebkitanimationend else null,
        .set_onwebkitanimationiteration = if (implemented.set_onwebkitanimationiteration) &set_onwebkitanimationiteration else null,
        .set_onwebkitanimationstart = if (implemented.set_onwebkitanimationstart) &set_onwebkitanimationstart else null,
        .set_onwebkittransitionend = if (implemented.set_onwebkittransitionend) &set_onwebkittransitionend else null,
        .set_onwheel = if (implemented.set_onwheel) &set_onwheel else null,
        .set_opener = if (implemented.set_opener) &set_opener else null,
        .set_origin = if (implemented.set_origin) &set_origin else null,
        .set_outerHeight = if (implemented.set_outerHeight) &set_outerHeight else null,
        .set_outerWidth = if (implemented.set_outerWidth) &set_outerWidth else null,
        .set_pageXOffset = if (implemented.set_pageXOffset) &set_pageXOffset else null,
        .set_pageYOffset = if (implemented.set_pageYOffset) &set_pageYOffset else null,
        .set_parent = if (implemented.set_parent) &set_parent else null,
        .set_performance = if (implemented.set_performance) &set_performance else null,
        .set_personalbar = if (implemented.set_personalbar) &set_personalbar else null,
        .set_scheduler = if (implemented.set_scheduler) &set_scheduler else null,
        .set_screen = if (implemented.set_screen) &set_screen else null,
        .set_screenLeft = if (implemented.set_screenLeft) &set_screenLeft else null,
        .set_screenTop = if (implemented.set_screenTop) &set_screenTop else null,
        .set_screenX = if (implemented.set_screenX) &set_screenX else null,
        .set_screenY = if (implemented.set_screenY) &set_screenY else null,
        .set_scrollX = if (implemented.set_scrollX) &set_scrollX else null,
        .set_scrollY = if (implemented.set_scrollY) &set_scrollY else null,
        .set_scrollbars = if (implemented.set_scrollbars) &set_scrollbars else null,
        .set_self = if (implemented.set_self) &set_self else null,
        .set_status = if (implemented.set_status) &set_status else null,
        .set_statusbar = if (implemented.set_statusbar) &set_statusbar else null,
        .set_toolbar = if (implemented.set_toolbar) &set_toolbar else null,
        .set_viewport = if (implemented.set_viewport) &set_viewport else null,
        .set_visualViewport = if (implemented.set_visualViewport) &set_visualViewport else null,

        .call_alert = if (implemented.call_alert) &call_alert else null,
        .call_atob = if (implemented.call_atob) &call_atob else null,
        .call_blur = if (implemented.call_blur) &call_blur else null,
        .call_btoa = if (implemented.call_btoa) &call_btoa else null,
        .call_cancelAnimationFrame = if (implemented.call_cancelAnimationFrame) &call_cancelAnimationFrame else null,
        .call_cancelIdleCallback = if (implemented.call_cancelIdleCallback) &call_cancelIdleCallback else null,
        .call_captureEvents = if (implemented.call_captureEvents) &call_captureEvents else null,
        .call_clearInterval = if (implemented.call_clearInterval) &call_clearInterval else null,
        .call_clearTimeout = if (implemented.call_clearTimeout) &call_clearTimeout else null,
        .call_close = if (implemented.call_close) &call_close else null,
        .call_confirm = if (implemented.call_confirm) &call_confirm else null,
        .call_createImageBitmap = if (implemented.call_createImageBitmap) &call_createImageBitmap else null,
        .call_fetch = if (implemented.call_fetch) &call_fetch else null,
        .call_fetchLater = if (implemented.call_fetchLater) &call_fetchLater else null,
        .call_find = if (implemented.call_find) &call_find else null,
        .call_focus = if (implemented.call_focus) &call_focus else null,
        .call_getComputedStyle = if (implemented.call_getComputedStyle) &call_getComputedStyle else null,
        .call_getDigitalGoodsService = if (implemented.call_getDigitalGoodsService) &call_getDigitalGoodsService else null,
        .call_getScreenDetails = if (implemented.call_getScreenDetails) &call_getScreenDetails else null,
        .call_getSelection = if (implemented.call_getSelection) &call_getSelection else null,
        .call_matchMedia = if (implemented.call_matchMedia) &call_matchMedia else null,
        .call_maximize = if (implemented.call_maximize) &call_maximize else null,
        .call_minimize = if (implemented.call_minimize) &call_minimize else null,
        .call_moveBy = if (implemented.call_moveBy) &call_moveBy else null,
        .call_moveTo = if (implemented.call_moveTo) &call_moveTo else null,
        .call_navigate = if (implemented.call_navigate) &call_navigate else null,
        .call_open = if (implemented.call_open) &call_open else null,
        .call_postMessage = if (implemented.call_postMessage) &call_postMessage else null,
        .call_print = if (implemented.call_print) &call_print else null,
        .call_prompt = if (implemented.call_prompt) &call_prompt else null,
        .call_queryLocalFonts = if (implemented.call_queryLocalFonts) &call_queryLocalFonts else null,
        .call_queueMicrotask = if (implemented.call_queueMicrotask) &call_queueMicrotask else null,
        .call_releaseEvents = if (implemented.call_releaseEvents) &call_releaseEvents else null,
        .call_reportError = if (implemented.call_reportError) &call_reportError else null,
        .call_requestAnimationFrame = if (implemented.call_requestAnimationFrame) &call_requestAnimationFrame else null,
        .call_requestIdleCallback = if (implemented.call_requestIdleCallback) &call_requestIdleCallback else null,
        .call_requestResize = if (implemented.call_requestResize) &call_requestResize else null,
        .call_resizeBy = if (implemented.call_resizeBy) &call_resizeBy else null,
        .call_resizeTo = if (implemented.call_resizeTo) &call_resizeTo else null,
        .call_restore = if (implemented.call_restore) &call_restore else null,
        .call_scroll = if (implemented.call_scroll) &call_scroll else null,
        .call_scrollBy = if (implemented.call_scrollBy) &call_scrollBy else null,
        .call_scrollTo = if (implemented.call_scrollTo) &call_scrollTo else null,
        .call_setInterval = if (implemented.call_setInterval) &call_setInterval else null,
        .call_setResizable = if (implemented.call_setResizable) &call_setResizable else null,
        .call_setTimeout = if (implemented.call_setTimeout) &call_setTimeout else null,
        .call_showDirectoryPicker = if (implemented.call_showDirectoryPicker) &call_showDirectoryPicker else null,
        .call_showOpenFilePicker = if (implemented.call_showOpenFilePicker) &call_showOpenFilePicker else null,
        .call_showSaveFilePicker = if (implemented.call_showSaveFilePicker) &call_showSaveFilePicker else null,
        .call_stop = if (implemented.call_stop) &call_stop else null,
        .call_structuredClone = if (implemented.call_structuredClone) &call_structuredClone else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("Window has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(WindowImpl, "init") and @hasDecl(WindowImpl, "initOwn")) @compileError("WindowImpl defines both init and initOwn");
        if (comptime @hasDecl(WindowImpl, "init")) return WindowImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(WindowImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try WindowImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(WindowImpl, "init")) return false;
        if (comptime @hasDecl(WindowImpl, "construction_args")) {
            inline for (WindowImpl.construction_args) |arg| {
                if (comptime std.mem.eql(u8, arg, name)) return true;
            }
        }
        return Meta.ParentInterface.takesConstructionArg(name);
    }

    /// The vtable's destructor: the destruction chain.
    pub fn deinit(instance: *runtime.Instance) void {
        deinitChain(instance);
    }

    /// The destruction chain: the impl's own part (`deinitOwn`), then the
    /// parent interface's - construction in reverse. An impl that still
    /// defines `deinit` chains by hand.
    pub inline fn deinitChain(instance: *runtime.Instance) void {
        if (comptime @hasDecl(WindowImpl, "deinit") and @hasDecl(WindowImpl, "deinitOwn")) @compileError("WindowImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(WindowImpl, "deinit")) return WindowImpl.deinit(instance);
        if (comptime @hasDecl(WindowImpl, "deinitOwn")) WindowImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "Window")) {
            if (comptime @hasDecl(impls.Window, "installHooks")) impls.Window.installHooks();
        }
    }

    /// Extended attributes: [LegacyUnforgeable]
    pub fn get_window(instance: *runtime.Instance) anyerror!WindowProxy {
        if (comptime !implemented.get_window) @compileError("WindowImpl declares no get_window: Window.window is not implemented");
        return try WindowImpl.get_window(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn get_self(instance: *runtime.Instance) anyerror!WindowProxy {
        if (comptime !implemented.get_self) @compileError("WindowImpl declares no get_self: Window.self is not implemented");
        return try WindowImpl.get_self(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn set_self(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "self", value);
    }

    /// Extended attributes: [LegacyUnforgeable]
    pub fn get_document(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_document) @compileError("WindowImpl declares no get_document: Window.document is not implemented");
        return try WindowImpl.get_document(instance);
    }

    pub fn get_name(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_name) @compileError("WindowImpl declares no get_name: Window.name is not implemented");
        return try WindowImpl.get_name(instance);
    }

    pub fn set_name(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_name) @compileError("WindowImpl declares no set_name: Window.name is not implemented");
        try WindowImpl.set_name(instance, value);
    }

    /// Extended attributes: [PutForwards=href], [LegacyUnforgeable]
    pub fn get_location(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_location) @compileError("WindowImpl declares no get_location: Window.location is not implemented");
        return try WindowImpl.get_location(instance);
    }

    /// Extended attributes: [PutForwards=href], [LegacyUnforgeable]
    pub fn set_location(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [PutForwards] - Get target object and set the forwarded property
        // Per WebIDL spec: setting 'location' forwards to 'href' on the attribute's value
        const target = try get_location(instance);

        // Use JavaScript [[Set]] semantics to set the forwarded property
        // This respects prototype chain and user-defined setters
        try runtime.setPropertyOnInstance(target, "href", value);
    }

    pub fn get_history(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_history) @compileError("WindowImpl declares no get_history: Window.history is not implemented");
        return try WindowImpl.get_history(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn get_navigation(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_navigation) @compileError("WindowImpl declares no get_navigation: Window.navigation is not implemented");
        return try WindowImpl.get_navigation(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn set_navigation(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "navigation", value);
    }

    pub fn get_customElements(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_customElements) @compileError("WindowImpl declares no get_customElements: Window.customElements is not implemented");
        return try WindowImpl.get_customElements(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn get_locationbar(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_locationbar) @compileError("WindowImpl declares no get_locationbar: Window.locationbar is not implemented");
        return try WindowImpl.get_locationbar(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn set_locationbar(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "locationbar", value);
    }

    /// Extended attributes: [Replaceable]
    pub fn get_menubar(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_menubar) @compileError("WindowImpl declares no get_menubar: Window.menubar is not implemented");
        return try WindowImpl.get_menubar(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn set_menubar(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "menubar", value);
    }

    /// Extended attributes: [Replaceable]
    pub fn get_personalbar(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_personalbar) @compileError("WindowImpl declares no get_personalbar: Window.personalbar is not implemented");
        return try WindowImpl.get_personalbar(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn set_personalbar(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "personalbar", value);
    }

    /// Extended attributes: [Replaceable]
    pub fn get_scrollbars(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_scrollbars) @compileError("WindowImpl declares no get_scrollbars: Window.scrollbars is not implemented");
        return try WindowImpl.get_scrollbars(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn set_scrollbars(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "scrollbars", value);
    }

    /// Extended attributes: [Replaceable]
    pub fn get_statusbar(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_statusbar) @compileError("WindowImpl declares no get_statusbar: Window.statusbar is not implemented");
        return try WindowImpl.get_statusbar(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn set_statusbar(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "statusbar", value);
    }

    /// Extended attributes: [Replaceable]
    pub fn get_toolbar(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_toolbar) @compileError("WindowImpl declares no get_toolbar: Window.toolbar is not implemented");
        return try WindowImpl.get_toolbar(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn set_toolbar(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "toolbar", value);
    }

    pub fn get_status(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_status) @compileError("WindowImpl declares no get_status: Window.status is not implemented");
        return try WindowImpl.get_status(instance);
    }

    pub fn set_status(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_status) @compileError("WindowImpl declares no set_status: Window.status is not implemented");
        try WindowImpl.set_status(instance, value);
    }

    pub fn get_closed(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_closed) @compileError("WindowImpl declares no get_closed: Window.closed is not implemented");
        return try WindowImpl.get_closed(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn get_frames(instance: *runtime.Instance) anyerror!WindowProxy {
        if (comptime !implemented.get_frames) @compileError("WindowImpl declares no get_frames: Window.frames is not implemented");
        return try WindowImpl.get_frames(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn set_frames(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "frames", value);
    }

    /// Extended attributes: [Replaceable]
    pub fn get_length(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_length) @compileError("WindowImpl declares no get_length: Window.length is not implemented");
        return try WindowImpl.get_length(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn set_length(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "length", value);
    }

    /// Extended attributes: [LegacyUnforgeable]
    pub fn get_top(instance: *runtime.Instance) anyerror!?WindowProxy {
        if (comptime !implemented.get_top) @compileError("WindowImpl declares no get_top: Window.top is not implemented");
        return try WindowImpl.get_top(instance);
    }

    pub fn get_opener(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_opener) @compileError("WindowImpl declares no get_opener: Window.opener is not implemented");
        return try WindowImpl.get_opener(instance);
    }

    pub fn set_opener(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        if (comptime !implemented.set_opener) @compileError("WindowImpl declares no set_opener: Window.opener is not implemented");
        try WindowImpl.set_opener(instance, value);
    }

    /// Extended attributes: [Replaceable]
    pub fn get_parent(instance: *runtime.Instance) anyerror!?WindowProxy {
        if (comptime !implemented.get_parent) @compileError("WindowImpl declares no get_parent: Window.parent is not implemented");
        return try WindowImpl.get_parent(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn set_parent(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "parent", value);
    }

    pub fn get_frameElement(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_frameElement) @compileError("WindowImpl declares no get_frameElement: Window.frameElement is not implemented");
        return try WindowImpl.get_frameElement(instance);
    }

    pub fn get_navigator(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_navigator) @compileError("WindowImpl declares no get_navigator: Window.navigator is not implemented");
        return try WindowImpl.get_navigator(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn get_clientInformation(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_clientInformation) @compileError("WindowImpl declares no get_clientInformation: Window.clientInformation is not implemented");
        return try WindowImpl.get_clientInformation(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn set_clientInformation(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "clientInformation", value);
    }

    pub fn get_originAgentCluster(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_originAgentCluster) @compileError("WindowImpl declares no get_originAgentCluster: Window.originAgentCluster is not implemented");
        return try WindowImpl.get_originAgentCluster(instance);
    }

    pub fn get_credentialless(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_credentialless) @compileError("WindowImpl declares no get_credentialless: Window.credentialless is not implemented");
        return try WindowImpl.get_credentialless(instance);
    }

    pub fn get_orientation(instance: *runtime.Instance) anyerror!i16 {
        if (comptime !implemented.get_orientation) @compileError("WindowImpl declares no get_orientation: Window.orientation is not implemented");
        return try WindowImpl.get_orientation(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onorientationchange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(WindowImpl, "get_onorientationchange")) return try WindowImpl.get_onorientationchange(instance);
        return event_handlers.value(EventHandler, instance, "onorientationchange");
    }

    pub fn set_onorientationchange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(WindowImpl, "set_onorientationchange")) return try WindowImpl.set_onorientationchange(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onorientationchange", value);
    }

    /// Extended attributes: [SameObject], [SecureContext]
    pub fn get_cookieStore(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_cookieStore) @compileError("WindowImpl declares no get_cookieStore: Window.cookieStore is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_cookieStore) |cached| {
            return cached;
        }
        const value = try WindowImpl.get_cookieStore(instance);
        try @import("dom").same_object_cache.made(instance, value, "cookieStore", .per_miss);
        state.own.cached_cookieStore = value;
        return value;
    }

    pub fn get_crashReport(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_crashReport) @compileError("WindowImpl declares no get_crashReport: Window.crashReport is not implemented");
        return try WindowImpl.get_crashReport(instance);
    }

    /// Extended attributes: [SameObject], [Replaceable]
    pub fn get_viewport(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_viewport) @compileError("WindowImpl declares no get_viewport: Window.viewport is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_viewport) |cached| {
            return cached;
        }
        const value = try WindowImpl.get_viewport(instance);
        try @import("dom").same_object_cache.made(instance, value, "viewport", .impl_keeps);
        state.own.cached_viewport = value;
        return value;
    }

    /// Extended attributes: [SameObject], [Replaceable]
    pub fn set_viewport(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "viewport", value);
    }

    /// Extended attributes: [SameObject], [Replaceable]
    pub fn get_screen(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_screen) @compileError("WindowImpl declares no get_screen: Window.screen is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_screen) |cached| {
            return cached;
        }
        const value = try WindowImpl.get_screen(instance);
        try @import("dom").same_object_cache.made(instance, value, "screen", .per_miss);
        state.own.cached_screen = value;
        return value;
    }

    /// Extended attributes: [SameObject], [Replaceable]
    pub fn set_screen(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "screen", value);
    }

    /// Extended attributes: [SameObject], [Replaceable]
    pub fn get_visualViewport(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_visualViewport) @compileError("WindowImpl declares no get_visualViewport: Window.visualViewport is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_visualViewport) |cached| {
            return cached;
        }
        const value = try WindowImpl.get_visualViewport(instance);
        if (value) |child| try @import("dom").same_object_cache.made(instance, child, "visualViewport", .impl_keeps);
        state.own.cached_visualViewport = value;
        return value;
    }

    /// Extended attributes: [SameObject], [Replaceable]
    pub fn set_visualViewport(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "visualViewport", value);
    }

    /// Extended attributes: [Replaceable]
    pub fn get_innerWidth(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_innerWidth) @compileError("WindowImpl declares no get_innerWidth: Window.innerWidth is not implemented");
        return try WindowImpl.get_innerWidth(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn set_innerWidth(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "innerWidth", value);
    }

    /// Extended attributes: [Replaceable]
    pub fn get_innerHeight(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_innerHeight) @compileError("WindowImpl declares no get_innerHeight: Window.innerHeight is not implemented");
        return try WindowImpl.get_innerHeight(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn set_innerHeight(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "innerHeight", value);
    }

    /// Extended attributes: [Replaceable]
    pub fn get_scrollX(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_scrollX) @compileError("WindowImpl declares no get_scrollX: Window.scrollX is not implemented");
        return try WindowImpl.get_scrollX(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn set_scrollX(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "scrollX", value);
    }

    /// Extended attributes: [Replaceable]
    pub fn get_pageXOffset(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_pageXOffset) @compileError("WindowImpl declares no get_pageXOffset: Window.pageXOffset is not implemented");
        return try WindowImpl.get_pageXOffset(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn set_pageXOffset(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "pageXOffset", value);
    }

    /// Extended attributes: [Replaceable]
    pub fn get_scrollY(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_scrollY) @compileError("WindowImpl declares no get_scrollY: Window.scrollY is not implemented");
        return try WindowImpl.get_scrollY(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn set_scrollY(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "scrollY", value);
    }

    /// Extended attributes: [Replaceable]
    pub fn get_pageYOffset(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_pageYOffset) @compileError("WindowImpl declares no get_pageYOffset: Window.pageYOffset is not implemented");
        return try WindowImpl.get_pageYOffset(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn set_pageYOffset(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "pageYOffset", value);
    }

    /// Extended attributes: [Replaceable]
    pub fn get_screenX(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_screenX) @compileError("WindowImpl declares no get_screenX: Window.screenX is not implemented");
        return try WindowImpl.get_screenX(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn set_screenX(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "screenX", value);
    }

    /// Extended attributes: [Replaceable]
    pub fn get_screenLeft(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_screenLeft) @compileError("WindowImpl declares no get_screenLeft: Window.screenLeft is not implemented");
        return try WindowImpl.get_screenLeft(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn set_screenLeft(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "screenLeft", value);
    }

    /// Extended attributes: [Replaceable]
    pub fn get_screenY(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_screenY) @compileError("WindowImpl declares no get_screenY: Window.screenY is not implemented");
        return try WindowImpl.get_screenY(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn set_screenY(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "screenY", value);
    }

    /// Extended attributes: [Replaceable]
    pub fn get_screenTop(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_screenTop) @compileError("WindowImpl declares no get_screenTop: Window.screenTop is not implemented");
        return try WindowImpl.get_screenTop(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn set_screenTop(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "screenTop", value);
    }

    /// Extended attributes: [Replaceable]
    pub fn get_outerWidth(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_outerWidth) @compileError("WindowImpl declares no get_outerWidth: Window.outerWidth is not implemented");
        return try WindowImpl.get_outerWidth(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn set_outerWidth(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "outerWidth", value);
    }

    /// Extended attributes: [Replaceable]
    pub fn get_outerHeight(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_outerHeight) @compileError("WindowImpl declares no get_outerHeight: Window.outerHeight is not implemented");
        return try WindowImpl.get_outerHeight(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn set_outerHeight(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "outerHeight", value);
    }

    /// Extended attributes: [Replaceable]
    pub fn get_devicePixelRatio(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_devicePixelRatio) @compileError("WindowImpl declares no get_devicePixelRatio: Window.devicePixelRatio is not implemented");
        return try WindowImpl.get_devicePixelRatio(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn set_devicePixelRatio(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "devicePixelRatio", value);
    }

    /// Extended attributes: [SameObject], [SecureContext], [Exposed=Window]
    pub fn get_documentPictureInPicture(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_documentPictureInPicture) @compileError("WindowImpl declares no get_documentPictureInPicture: Window.documentPictureInPicture is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_documentPictureInPicture) |cached| {
            return cached;
        }
        const value = try WindowImpl.get_documentPictureInPicture(instance);
        try @import("dom").same_object_cache.made(instance, value, "documentPictureInPicture", .impl_keeps);
        state.own.cached_documentPictureInPicture = value;
        return value;
    }

    /// Extended attributes: [Replaceable]
    pub fn get_event(instance: *runtime.Instance) anyerror!EventOrUndefined {
        if (comptime !implemented.get_event) @compileError("WindowImpl declares no get_event: Window.event is not implemented");
        return try WindowImpl.get_event(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn set_event(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "event", value);
    }

    pub fn get_fence(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_fence) @compileError("WindowImpl declares no get_fence: Window.fence is not implemented");
        return try WindowImpl.get_fence(instance);
    }

    /// Extended attributes: [Replaceable], [SameObject]
    pub fn get_external(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_external) @compileError("WindowImpl declares no get_external: Window.external is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_external) |cached| {
            return cached;
        }
        const value = try WindowImpl.get_external(instance);
        try @import("dom").same_object_cache.made(instance, value, "external", .per_miss);
        state.own.cached_external = value;
        return value;
    }

    /// Extended attributes: [Replaceable], [SameObject]
    pub fn set_external(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "external", value);
    }

    pub fn get_onappinstalled(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(WindowImpl, "get_onappinstalled")) return try WindowImpl.get_onappinstalled(instance);
        return event_handlers.value(EventHandler, instance, "onappinstalled");
    }

    pub fn set_onappinstalled(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(WindowImpl, "set_onappinstalled")) return try WindowImpl.set_onappinstalled(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onappinstalled", value);
    }

    pub fn get_onbeforeinstallprompt(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(WindowImpl, "get_onbeforeinstallprompt")) return try WindowImpl.get_onbeforeinstallprompt(instance);
        return event_handlers.value(EventHandler, instance, "onbeforeinstallprompt");
    }

    pub fn set_onbeforeinstallprompt(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(WindowImpl, "set_onbeforeinstallprompt")) return try WindowImpl.set_onbeforeinstallprompt(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onbeforeinstallprompt", value);
    }

    /// Extended attributes: [SecureContext]
    pub fn get_ondeviceorientation(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(WindowImpl, "get_ondeviceorientation")) return try WindowImpl.get_ondeviceorientation(instance);
        return event_handlers.value(EventHandler, instance, "ondeviceorientation");
    }

    /// Extended attributes: [SecureContext]
    pub fn set_ondeviceorientation(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(WindowImpl, "set_ondeviceorientation")) return try WindowImpl.set_ondeviceorientation(instance, value);
        try event_handlers.setValue(EventHandler, instance, "ondeviceorientation", value);
    }

    /// Extended attributes: [SecureContext]
    pub fn get_ondeviceorientationabsolute(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(WindowImpl, "get_ondeviceorientationabsolute")) return try WindowImpl.get_ondeviceorientationabsolute(instance);
        return event_handlers.value(EventHandler, instance, "ondeviceorientationabsolute");
    }

    /// Extended attributes: [SecureContext]
    pub fn set_ondeviceorientationabsolute(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(WindowImpl, "set_ondeviceorientationabsolute")) return try WindowImpl.set_ondeviceorientationabsolute(instance, value);
        try event_handlers.setValue(EventHandler, instance, "ondeviceorientationabsolute", value);
    }

    /// Extended attributes: [SecureContext]
    pub fn get_ondevicemotion(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(WindowImpl, "get_ondevicemotion")) return try WindowImpl.get_ondevicemotion(instance);
        return event_handlers.value(EventHandler, instance, "ondevicemotion");
    }

    /// Extended attributes: [SecureContext]
    pub fn set_ondevicemotion(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(WindowImpl, "set_ondevicemotion")) return try WindowImpl.set_ondevicemotion(instance, value);
        try event_handlers.setValue(EventHandler, instance, "ondevicemotion", value);
    }

    pub fn get_portalHost(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_portalHost) @compileError("WindowImpl declares no get_portalHost: Window.portalHost is not implemented");
        return try WindowImpl.get_portalHost(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_speechSynthesis(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_speechSynthesis) @compileError("WindowImpl declares no get_speechSynthesis: Window.speechSynthesis is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_speechSynthesis) |cached| {
            return cached;
        }
        const value = try WindowImpl.get_speechSynthesis(instance);
        try @import("dom").same_object_cache.made(instance, value, "speechSynthesis", .impl_keeps);
        state.own.cached_speechSynthesis = value;
        return value;
    }

    pub fn get_launchQueue(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_launchQueue) @compileError("WindowImpl declares no get_launchQueue: Window.launchQueue is not implemented");
        return try WindowImpl.get_launchQueue(instance);
    }

    pub const get_onabort = mixins.GlobalEventHandlers.get_onabort;
    pub const set_onabort = mixins.GlobalEventHandlers.set_onabort;

    pub const get_onauxclick = mixins.GlobalEventHandlers.get_onauxclick;
    pub const set_onauxclick = mixins.GlobalEventHandlers.set_onauxclick;

    pub const get_onbeforeinput = mixins.GlobalEventHandlers.get_onbeforeinput;
    pub const set_onbeforeinput = mixins.GlobalEventHandlers.set_onbeforeinput;

    pub const get_onbeforematch = mixins.GlobalEventHandlers.get_onbeforematch;
    pub const set_onbeforematch = mixins.GlobalEventHandlers.set_onbeforematch;

    pub const get_onbeforetoggle = mixins.GlobalEventHandlers.get_onbeforetoggle;
    pub const set_onbeforetoggle = mixins.GlobalEventHandlers.set_onbeforetoggle;

    pub const get_onblur = mixins.GlobalEventHandlers.get_onblur;
    pub const set_onblur = mixins.GlobalEventHandlers.set_onblur;

    pub const get_oncancel = mixins.GlobalEventHandlers.get_oncancel;
    pub const set_oncancel = mixins.GlobalEventHandlers.set_oncancel;

    pub const get_oncanplay = mixins.GlobalEventHandlers.get_oncanplay;
    pub const set_oncanplay = mixins.GlobalEventHandlers.set_oncanplay;

    pub const get_oncanplaythrough = mixins.GlobalEventHandlers.get_oncanplaythrough;
    pub const set_oncanplaythrough = mixins.GlobalEventHandlers.set_oncanplaythrough;

    pub const get_onchange = mixins.GlobalEventHandlers.get_onchange;
    pub const set_onchange = mixins.GlobalEventHandlers.set_onchange;

    pub const get_onclick = mixins.GlobalEventHandlers.get_onclick;
    pub const set_onclick = mixins.GlobalEventHandlers.set_onclick;

    pub const get_onclose = mixins.GlobalEventHandlers.get_onclose;
    pub const set_onclose = mixins.GlobalEventHandlers.set_onclose;

    pub const get_oncommand = mixins.GlobalEventHandlers.get_oncommand;
    pub const set_oncommand = mixins.GlobalEventHandlers.set_oncommand;

    pub const get_oncontextlost = mixins.GlobalEventHandlers.get_oncontextlost;
    pub const set_oncontextlost = mixins.GlobalEventHandlers.set_oncontextlost;

    pub const get_oncontextmenu = mixins.GlobalEventHandlers.get_oncontextmenu;
    pub const set_oncontextmenu = mixins.GlobalEventHandlers.set_oncontextmenu;

    pub const get_oncontextrestored = mixins.GlobalEventHandlers.get_oncontextrestored;
    pub const set_oncontextrestored = mixins.GlobalEventHandlers.set_oncontextrestored;

    pub const get_oncopy = mixins.GlobalEventHandlers.get_oncopy;
    pub const set_oncopy = mixins.GlobalEventHandlers.set_oncopy;

    pub const get_oncuechange = mixins.GlobalEventHandlers.get_oncuechange;
    pub const set_oncuechange = mixins.GlobalEventHandlers.set_oncuechange;

    pub const get_oncut = mixins.GlobalEventHandlers.get_oncut;
    pub const set_oncut = mixins.GlobalEventHandlers.set_oncut;

    pub const get_ondblclick = mixins.GlobalEventHandlers.get_ondblclick;
    pub const set_ondblclick = mixins.GlobalEventHandlers.set_ondblclick;

    pub const get_ondrag = mixins.GlobalEventHandlers.get_ondrag;
    pub const set_ondrag = mixins.GlobalEventHandlers.set_ondrag;

    pub const get_ondragend = mixins.GlobalEventHandlers.get_ondragend;
    pub const set_ondragend = mixins.GlobalEventHandlers.set_ondragend;

    pub const get_ondragenter = mixins.GlobalEventHandlers.get_ondragenter;
    pub const set_ondragenter = mixins.GlobalEventHandlers.set_ondragenter;

    pub const get_ondragleave = mixins.GlobalEventHandlers.get_ondragleave;
    pub const set_ondragleave = mixins.GlobalEventHandlers.set_ondragleave;

    pub const get_ondragover = mixins.GlobalEventHandlers.get_ondragover;
    pub const set_ondragover = mixins.GlobalEventHandlers.set_ondragover;

    pub const get_ondragstart = mixins.GlobalEventHandlers.get_ondragstart;
    pub const set_ondragstart = mixins.GlobalEventHandlers.set_ondragstart;

    pub const get_ondrop = mixins.GlobalEventHandlers.get_ondrop;
    pub const set_ondrop = mixins.GlobalEventHandlers.set_ondrop;

    pub const get_ondurationchange = mixins.GlobalEventHandlers.get_ondurationchange;
    pub const set_ondurationchange = mixins.GlobalEventHandlers.set_ondurationchange;

    pub const get_onemptied = mixins.GlobalEventHandlers.get_onemptied;
    pub const set_onemptied = mixins.GlobalEventHandlers.set_onemptied;

    pub const get_onended = mixins.GlobalEventHandlers.get_onended;
    pub const set_onended = mixins.GlobalEventHandlers.set_onended;

    pub const get_onerror = mixins.GlobalEventHandlers.get_onerror;
    pub const set_onerror = mixins.GlobalEventHandlers.set_onerror;

    pub const get_onfocus = mixins.GlobalEventHandlers.get_onfocus;
    pub const set_onfocus = mixins.GlobalEventHandlers.set_onfocus;

    pub const get_onformdata = mixins.GlobalEventHandlers.get_onformdata;
    pub const set_onformdata = mixins.GlobalEventHandlers.set_onformdata;

    pub const get_oninput = mixins.GlobalEventHandlers.get_oninput;
    pub const set_oninput = mixins.GlobalEventHandlers.set_oninput;

    pub const get_oninvalid = mixins.GlobalEventHandlers.get_oninvalid;
    pub const set_oninvalid = mixins.GlobalEventHandlers.set_oninvalid;

    pub const get_onkeydown = mixins.GlobalEventHandlers.get_onkeydown;
    pub const set_onkeydown = mixins.GlobalEventHandlers.set_onkeydown;

    pub const get_onkeypress = mixins.GlobalEventHandlers.get_onkeypress;
    pub const set_onkeypress = mixins.GlobalEventHandlers.set_onkeypress;

    pub const get_onkeyup = mixins.GlobalEventHandlers.get_onkeyup;
    pub const set_onkeyup = mixins.GlobalEventHandlers.set_onkeyup;

    pub const get_onload = mixins.GlobalEventHandlers.get_onload;
    pub const set_onload = mixins.GlobalEventHandlers.set_onload;

    pub const get_onloadeddata = mixins.GlobalEventHandlers.get_onloadeddata;
    pub const set_onloadeddata = mixins.GlobalEventHandlers.set_onloadeddata;

    pub const get_onloadedmetadata = mixins.GlobalEventHandlers.get_onloadedmetadata;
    pub const set_onloadedmetadata = mixins.GlobalEventHandlers.set_onloadedmetadata;

    pub const get_onloadstart = mixins.GlobalEventHandlers.get_onloadstart;
    pub const set_onloadstart = mixins.GlobalEventHandlers.set_onloadstart;

    pub const get_onmousedown = mixins.GlobalEventHandlers.get_onmousedown;
    pub const set_onmousedown = mixins.GlobalEventHandlers.set_onmousedown;

    /// Extended attributes: [LegacyLenientThis]
    pub const get_onmouseenter = mixins.GlobalEventHandlers.get_onmouseenter;
    pub const set_onmouseenter = mixins.GlobalEventHandlers.set_onmouseenter;

    /// Extended attributes: [LegacyLenientThis]
    pub const get_onmouseleave = mixins.GlobalEventHandlers.get_onmouseleave;
    pub const set_onmouseleave = mixins.GlobalEventHandlers.set_onmouseleave;

    pub const get_onmousemove = mixins.GlobalEventHandlers.get_onmousemove;
    pub const set_onmousemove = mixins.GlobalEventHandlers.set_onmousemove;

    pub const get_onmouseout = mixins.GlobalEventHandlers.get_onmouseout;
    pub const set_onmouseout = mixins.GlobalEventHandlers.set_onmouseout;

    pub const get_onmouseover = mixins.GlobalEventHandlers.get_onmouseover;
    pub const set_onmouseover = mixins.GlobalEventHandlers.set_onmouseover;

    pub const get_onmouseup = mixins.GlobalEventHandlers.get_onmouseup;
    pub const set_onmouseup = mixins.GlobalEventHandlers.set_onmouseup;

    pub const get_onpaste = mixins.GlobalEventHandlers.get_onpaste;
    pub const set_onpaste = mixins.GlobalEventHandlers.set_onpaste;

    pub const get_onpause = mixins.GlobalEventHandlers.get_onpause;
    pub const set_onpause = mixins.GlobalEventHandlers.set_onpause;

    pub const get_onplay = mixins.GlobalEventHandlers.get_onplay;
    pub const set_onplay = mixins.GlobalEventHandlers.set_onplay;

    pub const get_onplaying = mixins.GlobalEventHandlers.get_onplaying;
    pub const set_onplaying = mixins.GlobalEventHandlers.set_onplaying;

    pub const get_onprogress = mixins.GlobalEventHandlers.get_onprogress;
    pub const set_onprogress = mixins.GlobalEventHandlers.set_onprogress;

    pub const get_onratechange = mixins.GlobalEventHandlers.get_onratechange;
    pub const set_onratechange = mixins.GlobalEventHandlers.set_onratechange;

    pub const get_onreset = mixins.GlobalEventHandlers.get_onreset;
    pub const set_onreset = mixins.GlobalEventHandlers.set_onreset;

    pub const get_onresize = mixins.GlobalEventHandlers.get_onresize;
    pub const set_onresize = mixins.GlobalEventHandlers.set_onresize;

    pub const get_onscroll = mixins.GlobalEventHandlers.get_onscroll;
    pub const set_onscroll = mixins.GlobalEventHandlers.set_onscroll;

    pub const get_onscrollend = mixins.GlobalEventHandlers.get_onscrollend;
    pub const set_onscrollend = mixins.GlobalEventHandlers.set_onscrollend;

    pub const get_onsecuritypolicyviolation = mixins.GlobalEventHandlers.get_onsecuritypolicyviolation;
    pub const set_onsecuritypolicyviolation = mixins.GlobalEventHandlers.set_onsecuritypolicyviolation;

    pub const get_onseeked = mixins.GlobalEventHandlers.get_onseeked;
    pub const set_onseeked = mixins.GlobalEventHandlers.set_onseeked;

    pub const get_onseeking = mixins.GlobalEventHandlers.get_onseeking;
    pub const set_onseeking = mixins.GlobalEventHandlers.set_onseeking;

    pub const get_onselect = mixins.GlobalEventHandlers.get_onselect;
    pub const set_onselect = mixins.GlobalEventHandlers.set_onselect;

    pub const get_onslotchange = mixins.GlobalEventHandlers.get_onslotchange;
    pub const set_onslotchange = mixins.GlobalEventHandlers.set_onslotchange;

    pub const get_onstalled = mixins.GlobalEventHandlers.get_onstalled;
    pub const set_onstalled = mixins.GlobalEventHandlers.set_onstalled;

    pub const get_onsubmit = mixins.GlobalEventHandlers.get_onsubmit;
    pub const set_onsubmit = mixins.GlobalEventHandlers.set_onsubmit;

    pub const get_onsuspend = mixins.GlobalEventHandlers.get_onsuspend;
    pub const set_onsuspend = mixins.GlobalEventHandlers.set_onsuspend;

    pub const get_ontimeupdate = mixins.GlobalEventHandlers.get_ontimeupdate;
    pub const set_ontimeupdate = mixins.GlobalEventHandlers.set_ontimeupdate;

    pub const get_ontoggle = mixins.GlobalEventHandlers.get_ontoggle;
    pub const set_ontoggle = mixins.GlobalEventHandlers.set_ontoggle;

    pub const get_onvolumechange = mixins.GlobalEventHandlers.get_onvolumechange;
    pub const set_onvolumechange = mixins.GlobalEventHandlers.set_onvolumechange;

    pub const get_onwaiting = mixins.GlobalEventHandlers.get_onwaiting;
    pub const set_onwaiting = mixins.GlobalEventHandlers.set_onwaiting;

    pub const get_onwebkitanimationend = mixins.GlobalEventHandlers.get_onwebkitanimationend;
    pub const set_onwebkitanimationend = mixins.GlobalEventHandlers.set_onwebkitanimationend;

    pub const get_onwebkitanimationiteration = mixins.GlobalEventHandlers.get_onwebkitanimationiteration;
    pub const set_onwebkitanimationiteration = mixins.GlobalEventHandlers.set_onwebkitanimationiteration;

    pub const get_onwebkitanimationstart = mixins.GlobalEventHandlers.get_onwebkitanimationstart;
    pub const set_onwebkitanimationstart = mixins.GlobalEventHandlers.set_onwebkitanimationstart;

    pub const get_onwebkittransitionend = mixins.GlobalEventHandlers.get_onwebkittransitionend;
    pub const set_onwebkittransitionend = mixins.GlobalEventHandlers.set_onwebkittransitionend;

    pub const get_onwheel = mixins.GlobalEventHandlers.get_onwheel;
    pub const set_onwheel = mixins.GlobalEventHandlers.set_onwheel;

    pub const get_onanimationstart = mixins.GlobalEventHandlers.get_onanimationstart;
    pub const set_onanimationstart = mixins.GlobalEventHandlers.set_onanimationstart;

    pub const get_onanimationiteration = mixins.GlobalEventHandlers.get_onanimationiteration;
    pub const set_onanimationiteration = mixins.GlobalEventHandlers.set_onanimationiteration;

    pub const get_onanimationend = mixins.GlobalEventHandlers.get_onanimationend;
    pub const set_onanimationend = mixins.GlobalEventHandlers.set_onanimationend;

    pub const get_onanimationcancel = mixins.GlobalEventHandlers.get_onanimationcancel;
    pub const set_onanimationcancel = mixins.GlobalEventHandlers.set_onanimationcancel;

    pub const get_onsnapchanged = mixins.GlobalEventHandlers.get_onsnapchanged;
    pub const set_onsnapchanged = mixins.GlobalEventHandlers.set_onsnapchanged;

    pub const get_onsnapchanging = mixins.GlobalEventHandlers.get_onsnapchanging;
    pub const set_onsnapchanging = mixins.GlobalEventHandlers.set_onsnapchanging;

    pub const get_ontransitionrun = mixins.GlobalEventHandlers.get_ontransitionrun;
    pub const set_ontransitionrun = mixins.GlobalEventHandlers.set_ontransitionrun;

    pub const get_ontransitionstart = mixins.GlobalEventHandlers.get_ontransitionstart;
    pub const set_ontransitionstart = mixins.GlobalEventHandlers.set_ontransitionstart;

    pub const get_ontransitionend = mixins.GlobalEventHandlers.get_ontransitionend;
    pub const set_ontransitionend = mixins.GlobalEventHandlers.set_ontransitionend;

    pub const get_ontransitioncancel = mixins.GlobalEventHandlers.get_ontransitioncancel;
    pub const set_ontransitioncancel = mixins.GlobalEventHandlers.set_ontransitioncancel;

    pub const get_onfencedtreeclick = mixins.GlobalEventHandlers.get_onfencedtreeclick;
    pub const set_onfencedtreeclick = mixins.GlobalEventHandlers.set_onfencedtreeclick;

    pub const get_oninstallresult = mixins.GlobalEventHandlers.get_oninstallresult;
    pub const set_oninstallresult = mixins.GlobalEventHandlers.set_oninstallresult;

    pub const get_onpointerover = mixins.GlobalEventHandlers.get_onpointerover;
    pub const set_onpointerover = mixins.GlobalEventHandlers.set_onpointerover;

    pub const get_onpointerenter = mixins.GlobalEventHandlers.get_onpointerenter;
    pub const set_onpointerenter = mixins.GlobalEventHandlers.set_onpointerenter;

    pub const get_onpointerdown = mixins.GlobalEventHandlers.get_onpointerdown;
    pub const set_onpointerdown = mixins.GlobalEventHandlers.set_onpointerdown;

    pub const get_onpointermove = mixins.GlobalEventHandlers.get_onpointermove;
    pub const set_onpointermove = mixins.GlobalEventHandlers.set_onpointermove;

    /// Extended attributes: [SecureContext]
    pub const get_onpointerrawupdate = mixins.GlobalEventHandlers.get_onpointerrawupdate;
    pub const set_onpointerrawupdate = mixins.GlobalEventHandlers.set_onpointerrawupdate;

    pub const get_onpointerup = mixins.GlobalEventHandlers.get_onpointerup;
    pub const set_onpointerup = mixins.GlobalEventHandlers.set_onpointerup;

    pub const get_onpointercancel = mixins.GlobalEventHandlers.get_onpointercancel;
    pub const set_onpointercancel = mixins.GlobalEventHandlers.set_onpointercancel;

    pub const get_onpointerout = mixins.GlobalEventHandlers.get_onpointerout;
    pub const set_onpointerout = mixins.GlobalEventHandlers.set_onpointerout;

    pub const get_onpointerleave = mixins.GlobalEventHandlers.get_onpointerleave;
    pub const set_onpointerleave = mixins.GlobalEventHandlers.set_onpointerleave;

    pub const get_ongotpointercapture = mixins.GlobalEventHandlers.get_ongotpointercapture;
    pub const set_ongotpointercapture = mixins.GlobalEventHandlers.set_ongotpointercapture;

    pub const get_onlostpointercapture = mixins.GlobalEventHandlers.get_onlostpointercapture;
    pub const set_onlostpointercapture = mixins.GlobalEventHandlers.set_onlostpointercapture;

    pub const get_onselectstart = mixins.GlobalEventHandlers.get_onselectstart;
    pub const set_onselectstart = mixins.GlobalEventHandlers.set_onselectstart;

    pub const get_onselectionchange = mixins.GlobalEventHandlers.get_onselectionchange;
    pub const set_onselectionchange = mixins.GlobalEventHandlers.set_onselectionchange;

    pub const get_ontouchstart = mixins.GlobalEventHandlers.get_ontouchstart;
    pub const set_ontouchstart = mixins.GlobalEventHandlers.set_ontouchstart;

    pub const get_ontouchend = mixins.GlobalEventHandlers.get_ontouchend;
    pub const set_ontouchend = mixins.GlobalEventHandlers.set_ontouchend;

    pub const get_ontouchmove = mixins.GlobalEventHandlers.get_ontouchmove;
    pub const set_ontouchmove = mixins.GlobalEventHandlers.set_ontouchmove;

    pub const get_ontouchcancel = mixins.GlobalEventHandlers.get_ontouchcancel;
    pub const set_ontouchcancel = mixins.GlobalEventHandlers.set_ontouchcancel;

    pub const get_onbeforexrselect = mixins.GlobalEventHandlers.get_onbeforexrselect;
    pub const set_onbeforexrselect = mixins.GlobalEventHandlers.set_onbeforexrselect;

    pub const get_onafterprint = mixins.WindowEventHandlers.get_onafterprint;
    pub const set_onafterprint = mixins.WindowEventHandlers.set_onafterprint;

    pub const get_onbeforeprint = mixins.WindowEventHandlers.get_onbeforeprint;
    pub const set_onbeforeprint = mixins.WindowEventHandlers.set_onbeforeprint;

    pub const get_onbeforeunload = mixins.WindowEventHandlers.get_onbeforeunload;
    pub const set_onbeforeunload = mixins.WindowEventHandlers.set_onbeforeunload;

    pub const get_onhashchange = mixins.WindowEventHandlers.get_onhashchange;
    pub const set_onhashchange = mixins.WindowEventHandlers.set_onhashchange;

    pub const get_onlanguagechange = mixins.WindowEventHandlers.get_onlanguagechange;
    pub const set_onlanguagechange = mixins.WindowEventHandlers.set_onlanguagechange;

    pub const get_onmessage = mixins.WindowEventHandlers.get_onmessage;
    pub const set_onmessage = mixins.WindowEventHandlers.set_onmessage;

    pub const get_onmessageerror = mixins.WindowEventHandlers.get_onmessageerror;
    pub const set_onmessageerror = mixins.WindowEventHandlers.set_onmessageerror;

    pub const get_onoffline = mixins.WindowEventHandlers.get_onoffline;
    pub const set_onoffline = mixins.WindowEventHandlers.set_onoffline;

    pub const get_ononline = mixins.WindowEventHandlers.get_ononline;
    pub const set_ononline = mixins.WindowEventHandlers.set_ononline;

    pub const get_onpagehide = mixins.WindowEventHandlers.get_onpagehide;
    pub const set_onpagehide = mixins.WindowEventHandlers.set_onpagehide;

    pub const get_onpagereveal = mixins.WindowEventHandlers.get_onpagereveal;
    pub const set_onpagereveal = mixins.WindowEventHandlers.set_onpagereveal;

    pub const get_onpageshow = mixins.WindowEventHandlers.get_onpageshow;
    pub const set_onpageshow = mixins.WindowEventHandlers.set_onpageshow;

    pub const get_onpageswap = mixins.WindowEventHandlers.get_onpageswap;
    pub const set_onpageswap = mixins.WindowEventHandlers.set_onpageswap;

    pub const get_onpopstate = mixins.WindowEventHandlers.get_onpopstate;
    pub const set_onpopstate = mixins.WindowEventHandlers.set_onpopstate;

    pub const get_onrejectionhandled = mixins.WindowEventHandlers.get_onrejectionhandled;
    pub const set_onrejectionhandled = mixins.WindowEventHandlers.set_onrejectionhandled;

    pub const get_onstorage = mixins.WindowEventHandlers.get_onstorage;
    pub const set_onstorage = mixins.WindowEventHandlers.set_onstorage;

    pub const get_onunhandledrejection = mixins.WindowEventHandlers.get_onunhandledrejection;
    pub const set_onunhandledrejection = mixins.WindowEventHandlers.set_onunhandledrejection;

    pub const get_onunload = mixins.WindowEventHandlers.get_onunload;
    pub const set_onunload = mixins.WindowEventHandlers.set_onunload;

    pub const get_ongamepadconnected = mixins.WindowEventHandlers.get_ongamepadconnected;
    pub const set_ongamepadconnected = mixins.WindowEventHandlers.set_ongamepadconnected;

    pub const get_ongamepaddisconnected = mixins.WindowEventHandlers.get_ongamepaddisconnected;
    pub const set_ongamepaddisconnected = mixins.WindowEventHandlers.set_ongamepaddisconnected;

    pub const get_onportalactivate = mixins.WindowEventHandlers.get_onportalactivate;
    pub const set_onportalactivate = mixins.WindowEventHandlers.set_onportalactivate;

    /// Extended attributes: [Replaceable]
    pub const get_origin = mixins.WindowOrWorkerGlobalScope.get_origin;
    pub const set_origin = mixins.WindowOrWorkerGlobalScope.set_origin;

    pub const get_isSecureContext = mixins.WindowOrWorkerGlobalScope.get_isSecureContext;

    pub const get_crossOriginIsolated = mixins.WindowOrWorkerGlobalScope.get_crossOriginIsolated;

    /// Extended attributes: [SameObject]
    pub fn get_indexedDB(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_indexedDB) |cached| {
            return cached;
        }
        const value = try mixins.WindowOrWorkerGlobalScope.get_indexedDB(instance);
        try @import("dom").same_object_cache.made(instance, value, "indexedDB", .impl_keeps);
        state.own.cached_indexedDB = value;
        return value;
    }

    /// Extended attributes: [Replaceable]
    pub const get_performance = mixins.WindowOrWorkerGlobalScope.get_performance;
    pub const set_performance = mixins.WindowOrWorkerGlobalScope.set_performance;

    /// Extended attributes: [Replaceable]
    pub const get_scheduler = mixins.WindowOrWorkerGlobalScope.get_scheduler;
    pub const set_scheduler = mixins.WindowOrWorkerGlobalScope.set_scheduler;

    /// Extended attributes: [SecureContext], [SameObject]
    pub fn get_caches(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_caches) |cached| {
            return cached;
        }
        const value = try mixins.WindowOrWorkerGlobalScope.get_caches(instance);
        try @import("dom").same_object_cache.made(instance, value, "caches", .impl_keeps);
        state.own.cached_caches = value;
        return value;
    }

    pub const get_trustedTypes = mixins.WindowOrWorkerGlobalScope.get_trustedTypes;

    /// Extended attributes: [SameObject]
    pub fn get_crypto(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_crypto) |cached| {
            return cached;
        }
        const value = try mixins.WindowOrWorkerGlobalScope.get_crypto(instance);
        try @import("dom").same_object_cache.made(instance, value, "crypto", .impl_keeps);
        state.own.cached_crypto = value;
        return value;
    }

    pub const get_sessionStorage = mixins.WindowSessionStorage.get_sessionStorage;

    pub const get_localStorage = mixins.WindowLocalStorage.get_localStorage;

    /// Extended attributes: [SecureContext]
    pub const get_pushManager = mixins.PushManagerAttribute.get_pushManager;

    pub fn call_getter(instance: *runtime.Instance, name: runtime.DOMString) anyerror!runtime.JSValue {
        if (comptime @hasDecl(WindowImpl, "call_getter")) {
            return try WindowImpl.call_getter(instance, name);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_getter__1(instance: *runtime.Instance, index: u32) anyerror!?WindowProxy {
        if (comptime @hasDecl(WindowImpl, "call_getter__1")) {
            return try WindowImpl.call_getter__1(instance, index);
        } else {
            return error.NotImplemented;
        }
    }

    pub const call_structuredClone = mixins.WindowOrWorkerGlobalScope.call_structuredClone;

    pub fn call_requestResize(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_requestResize) @compileError("WindowImpl declares no call_requestResize: Window.requestResize is not implemented");
        return try WindowImpl.call_requestResize(instance);
    }

    pub const call_atob = mixins.WindowOrWorkerGlobalScope.call_atob;

    pub fn call_open(instance: *runtime.Instance, url: webidl.Opt(runtime.USVString), target: webidl.Opt(runtime.DOMString), features: webidl.Opt(runtime.DOMString)) anyerror!?WindowProxy {
        if (comptime !implemented.call_open) @compileError("WindowImpl declares no call_open: Window.open is not implemented");

        return try WindowImpl.call_open(instance, url, target, features);
    }

    pub fn call_moveTo(instance: *runtime.Instance, x: i32, y: i32) anyerror!void {
        if (comptime !implemented.call_moveTo) @compileError("WindowImpl declares no call_moveTo: Window.moveTo is not implemented");

        return try WindowImpl.call_moveTo(instance, x, y);
    }

    pub fn call_confirm(instance: *runtime.Instance, message: webidl.Opt(runtime.DOMString)) anyerror!bool {
        if (comptime !implemented.call_confirm) @compileError("WindowImpl declares no call_confirm: Window.confirm is not implemented");

        return try WindowImpl.call_confirm(instance, message);
    }

    pub fn call_requestIdleCallback(instance: *runtime.Instance, callback: IdleRequestCallback, options: webidl.Opt(IdleRequestOptions)) anyerror!u32 {
        if (comptime !implemented.call_requestIdleCallback) @compileError("WindowImpl declares no call_requestIdleCallback: Window.requestIdleCallback is not implemented");

        return try WindowImpl.call_requestIdleCallback(instance, callback, options);
    }

    pub fn call_cancelIdleCallback(instance: *runtime.Instance, handle: u32) anyerror!void {
        if (comptime !implemented.call_cancelIdleCallback) @compileError("WindowImpl declares no call_cancelIdleCallback: Window.cancelIdleCallback is not implemented");

        return try WindowImpl.call_cancelIdleCallback(instance, handle);
    }

    pub const call_clearInterval = mixins.WindowOrWorkerGlobalScope.call_clearInterval;

    /// Extended attributes: [SecureContext]
    pub fn call_getScreenDetails(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getScreenDetails) @compileError("WindowImpl declares no call_getScreenDetails: Window.getScreenDetails is not implemented");
        return try WindowImpl.call_getScreenDetails(instance);
    }

    pub const call_clearTimeout = mixins.WindowOrWorkerGlobalScope.call_clearTimeout;

    pub fn call_prompt(instance: *runtime.Instance, message: webidl.Opt(runtime.DOMString), default: webidl.Opt(runtime.DOMString)) anyerror!?runtime.DOMString {
        if (comptime !implemented.call_prompt) @compileError("WindowImpl declares no call_prompt: Window.prompt is not implemented");

        return try WindowImpl.call_prompt(instance, message, default);
    }

    /// Extended attributes: [NewObject]
    pub fn call_matchMedia(instance: *runtime.Instance, query: CSSOMString) anyerror!*runtime.Instance {
        if (comptime !implemented.call_matchMedia) @compileError("WindowImpl declares no call_matchMedia: Window.matchMedia is not implemented");
        // [NewObject] - Caller owns the returned object

        return try WindowImpl.call_matchMedia(instance, query);
    }

    pub fn call_alert(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_alert) @compileError("WindowImpl declares no call_alert: Window.alert is not implemented");
        return try WindowImpl.call_alert(instance);
    }

    pub fn call_close(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_close) @compileError("WindowImpl declares no call_close: Window.close is not implemented");
        return try WindowImpl.call_close(instance);
    }

    pub fn call_moveBy(instance: *runtime.Instance, x: i32, y: i32) anyerror!void {
        if (comptime !implemented.call_moveBy) @compileError("WindowImpl declares no call_moveBy: Window.moveBy is not implemented");

        return try WindowImpl.call_moveBy(instance, x, y);
    }

    /// Extended attributes: [SecureContext]
    pub fn call_maximize(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_maximize) @compileError("WindowImpl declares no call_maximize: Window.maximize is not implemented");
        return try WindowImpl.call_maximize(instance);
    }

    pub const call_setInterval = mixins.WindowOrWorkerGlobalScope.call_setInterval;

    pub const call_createImageBitmap = mixins.WindowOrWorkerGlobalScope.call_createImageBitmap;

    pub fn call_print(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_print) @compileError("WindowImpl declares no call_print: Window.print is not implemented");
        return try WindowImpl.call_print(instance);
    }

    pub fn call_navigate(instance: *runtime.Instance, dir: SpatialNavigationDirection) anyerror!void {
        if (comptime !implemented.call_navigate) @compileError("WindowImpl declares no call_navigate: Window.navigate is not implemented");

        return try WindowImpl.call_navigate(instance, dir);
    }

    /// Extended attributes: [SecureContext]
    pub fn call_showOpenFilePicker(instance: *runtime.Instance, options: webidl.Opt(OpenFilePickerOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_showOpenFilePicker) @compileError("WindowImpl declares no call_showOpenFilePicker: Window.showOpenFilePicker is not implemented");

        return try WindowImpl.call_showOpenFilePicker(instance, options);
    }

    /// Extended attributes: [NewObject], [SecureContext]
    pub fn call_fetchLater(instance: *runtime.Instance, input: RequestInfo, init_data: webidl.Opt(DeferredRequestInit)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_fetchLater) @compileError("WindowImpl declares no call_fetchLater: Window.fetchLater is not implemented");
        // [NewObject] - Caller owns the returned object

        return try WindowImpl.call_fetchLater(instance, input, init_data);
    }

    /// Extended attributes: [SecureContext]
    pub fn call_minimize(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_minimize) @compileError("WindowImpl declares no call_minimize: Window.minimize is not implemented");
        return try WindowImpl.call_minimize(instance);
    }

    pub fn call_scroll(instance: *runtime.Instance, options: webidl.Opt(ScrollToOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_scroll) @compileError("WindowImpl declares no call_scroll: Window.scroll is not implemented");

        return try WindowImpl.call_scroll(instance, options);
    }

    pub const call_btoa = mixins.WindowOrWorkerGlobalScope.call_btoa;

    pub const call_reportError = mixins.WindowOrWorkerGlobalScope.call_reportError;

    /// Extended attributes: [SecureContext]
    pub fn call_showSaveFilePicker(instance: *runtime.Instance, options: webidl.Opt(SaveFilePickerOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_showSaveFilePicker) @compileError("WindowImpl declares no call_showSaveFilePicker: Window.showSaveFilePicker is not implemented");

        return try WindowImpl.call_showSaveFilePicker(instance, options);
    }

    pub const call_queueMicrotask = mixins.WindowOrWorkerGlobalScope.call_queueMicrotask;

    pub const call_requestAnimationFrame = mixins.AnimationFrameProvider.call_requestAnimationFrame;

    pub fn call_focus(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_focus) @compileError("WindowImpl declares no call_focus: Window.focus is not implemented");
        return try WindowImpl.call_focus(instance);
    }

    /// Extended attributes: [SecureContext]
    pub fn call_getDigitalGoodsService(instance: *runtime.Instance, serviceProvider: runtime.DOMString) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getDigitalGoodsService) @compileError("WindowImpl declares no call_getDigitalGoodsService: Window.getDigitalGoodsService is not implemented");

        return try WindowImpl.call_getDigitalGoodsService(instance, serviceProvider);
    }

    /// Extended attributes: [SecureContext]
    pub fn call_setResizable(instance: *runtime.Instance, resizable: bool) anyerror!runtime.JSValue {
        if (comptime !implemented.call_setResizable) @compileError("WindowImpl declares no call_setResizable: Window.setResizable is not implemented");

        return try WindowImpl.call_setResizable(instance, resizable);
    }

    pub fn call_find(instance: *runtime.Instance, string: webidl.Opt(runtime.DOMString), caseSensitive: webidl.Opt(bool), backwards: webidl.Opt(bool), wrap: webidl.Opt(bool), wholeWord: webidl.Opt(bool), searchInFrames: webidl.Opt(bool), showDialog: webidl.Opt(bool)) anyerror!bool {
        if (comptime !implemented.call_find) @compileError("WindowImpl declares no call_find: Window.find is not implemented");

        return try WindowImpl.call_find(instance, string, caseSensitive, backwards, wrap, wholeWord, searchInFrames, showDialog);
    }

    pub fn call_blur(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_blur) @compileError("WindowImpl declares no call_blur: Window.blur is not implemented");
        return try WindowImpl.call_blur(instance);
    }

    pub fn call_captureEvents(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_captureEvents) @compileError("WindowImpl declares no call_captureEvents: Window.captureEvents is not implemented");
        return try WindowImpl.call_captureEvents(instance);
    }

    pub fn call_postMessage(instance: *runtime.Instance, message: runtime.JSValue, targetOrigin: runtime.USVString, transfer: webidl.Opt([]const runtime.JSValue)) anyerror!void {
        if (comptime !implemented.call_postMessage) @compileError("WindowImpl declares no call_postMessage: Window.postMessage is not implemented");

        return try WindowImpl.call_postMessage(instance, message, targetOrigin, transfer);
    }

    pub fn call_scrollBy(instance: *runtime.Instance, options: webidl.Opt(ScrollToOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_scrollBy) @compileError("WindowImpl declares no call_scrollBy: Window.scrollBy is not implemented");

        return try WindowImpl.call_scrollBy(instance, options);
    }

    /// Extended attributes: [SecureContext]
    pub fn call_queryLocalFonts(instance: *runtime.Instance, options: webidl.Opt(QueryOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_queryLocalFonts) @compileError("WindowImpl declares no call_queryLocalFonts: Window.queryLocalFonts is not implemented");

        return try WindowImpl.call_queryLocalFonts(instance, options);
    }

    pub fn call_releaseEvents(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_releaseEvents) @compileError("WindowImpl declares no call_releaseEvents: Window.releaseEvents is not implemented");
        return try WindowImpl.call_releaseEvents(instance);
    }

    /// Extended attributes: [SecureContext]
    pub fn call_showDirectoryPicker(instance: *runtime.Instance, options: webidl.Opt(DirectoryPickerOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_showDirectoryPicker) @compileError("WindowImpl declares no call_showDirectoryPicker: Window.showDirectoryPicker is not implemented");

        return try WindowImpl.call_showDirectoryPicker(instance, options);
    }

    pub const call_setTimeout = mixins.WindowOrWorkerGlobalScope.call_setTimeout;

    pub fn call_scrollTo(instance: *runtime.Instance, options: webidl.Opt(ScrollToOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_scrollTo) @compileError("WindowImpl declares no call_scrollTo: Window.scrollTo is not implemented");

        return try WindowImpl.call_scrollTo(instance, options);
    }

    pub fn call_resizeTo(instance: *runtime.Instance, width: i32, height: i32) anyerror!void {
        if (comptime !implemented.call_resizeTo) @compileError("WindowImpl declares no call_resizeTo: Window.resizeTo is not implemented");

        return try WindowImpl.call_resizeTo(instance, width, height);
    }

    pub const call_fetch = mixins.WindowOrWorkerGlobalScope.call_fetch;

    pub fn call_resizeBy(instance: *runtime.Instance, x: i32, y: i32) anyerror!void {
        if (comptime !implemented.call_resizeBy) @compileError("WindowImpl declares no call_resizeBy: Window.resizeBy is not implemented");

        return try WindowImpl.call_resizeBy(instance, x, y);
    }

    /// Extended attributes: [NewObject]
    pub fn call_getComputedStyle(instance: *runtime.Instance, elt: *runtime.Instance, pseudoElt: webidl.Opt(?CSSOMString)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_getComputedStyle) @compileError("WindowImpl declares no call_getComputedStyle: Window.getComputedStyle is not implemented");
        // [NewObject] - Caller owns the returned object

        return try WindowImpl.call_getComputedStyle(instance, elt, pseudoElt);
    }

    pub fn call_getSelection(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_getSelection) @compileError("WindowImpl declares no call_getSelection: Window.getSelection is not implemented");
        return try WindowImpl.call_getSelection(instance);
    }

    /// Extended attributes: [SecureContext]
    pub fn call_restore(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_restore) @compileError("WindowImpl declares no call_restore: Window.restore is not implemented");
        return try WindowImpl.call_restore(instance);
    }

    pub fn call_stop(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_stop) @compileError("WindowImpl declares no call_stop: Window.stop is not implemented");
        return try WindowImpl.call_stop(instance);
    }

    pub const call_cancelAnimationFrame = mixins.AnimationFrameProvider.call_cancelAnimationFrame;

    pub fn call_alert__1(instance: *runtime.Instance, message: runtime.DOMString) anyerror!void {
        if (comptime @hasDecl(WindowImpl, "call_alert__1")) {
            return try WindowImpl.call_alert__1(instance, message);
        } else {
            return error.NotImplemented;
        }
    }

    pub const call_createImageBitmap__1 = mixins.WindowOrWorkerGlobalScope.call_createImageBitmap__1;

    pub fn call_scroll__1(instance: *runtime.Instance, x: f64, y: f64) anyerror!runtime.JSValue {
        if (comptime @hasDecl(WindowImpl, "call_scroll__1")) {
            return try WindowImpl.call_scroll__1(instance, x, y);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_postMessage__1(instance: *runtime.Instance, message: runtime.JSValue, options: webidl.Opt(WindowPostMessageOptions)) anyerror!void {
        if (comptime @hasDecl(WindowImpl, "call_postMessage__1")) {
            return try WindowImpl.call_postMessage__1(instance, message, options);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_scrollBy__1(instance: *runtime.Instance, x: f64, y: f64) anyerror!runtime.JSValue {
        if (comptime @hasDecl(WindowImpl, "call_scrollBy__1")) {
            return try WindowImpl.call_scrollBy__1(instance, x, y);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_scrollTo__1(instance: *runtime.Instance, x: f64, y: f64) anyerror!runtime.JSValue {
        if (comptime @hasDecl(WindowImpl, "call_scrollTo__1")) {
            return try WindowImpl.call_scrollTo__1(instance, x, y);
        } else {
            return error.NotImplemented;
        }
    }

    /// WebIDL overload sets: every overload of each overloaded operation,
    /// in IDL order, for the overload resolution algorithm
    /// (webidl.overload_resolution). The binding is installed for the first
    /// overload and forwards to the one the arguments select.
    pub const overloads = .{
        .{ "alert", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_alert", .args = &.{} },
            .{ .function = "call_alert__1", .implemented = @hasDecl(WindowImpl, "call_alert__1"), .args = &.{.{ .kinds = &.{.string} }} },
        } },
        .{ "createImageBitmap", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_createImageBitmap", .args = &.{ .{ .kinds = &.{ (if (@hasDecl(@import("interfaces"), "HTMLImageElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLImageElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "SVGImageElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").SVGImageElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLVideoElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLVideoElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLCanvasElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLCanvasElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "ImageBitmap")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageBitmap.State) } else .other), (if (@hasDecl(@import("interfaces"), "OffscreenCanvas")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").OffscreenCanvas.State) } else .other), (if (@hasDecl(@import("interfaces"), "VideoFrame")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").VideoFrame.State) } else .other), (if (@hasDecl(@import("interfaces"), "Blob")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").Blob.State) } else .other), (if (@hasDecl(@import("interfaces"), "ImageData")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageData.State) } else .other) } }, .{ .kinds = &.{.dictionary}, .optionality = .optional } } },
            .{ .function = "call_createImageBitmap__1", .implemented = @hasDecl(@import("impls").WindowOrWorkerGlobalScope, "call_createImageBitmap__1"), .args = &.{ .{ .kinds = &.{ (if (@hasDecl(@import("interfaces"), "HTMLImageElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLImageElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "SVGImageElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").SVGImageElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLVideoElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLVideoElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLCanvasElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLCanvasElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "ImageBitmap")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageBitmap.State) } else .other), (if (@hasDecl(@import("interfaces"), "OffscreenCanvas")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").OffscreenCanvas.State) } else .other), (if (@hasDecl(@import("interfaces"), "VideoFrame")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").VideoFrame.State) } else .other), (if (@hasDecl(@import("interfaces"), "Blob")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").Blob.State) } else .other), (if (@hasDecl(@import("interfaces"), "ImageData")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageData.State) } else .other) } }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.dictionary}, .optionality = .optional } } },
        } },
        .{ "scroll", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_scroll", .args = &.{.{ .kinds = &.{.dictionary}, .optionality = .optional }} },
            .{ .function = "call_scroll__1", .implemented = @hasDecl(WindowImpl, "call_scroll__1"), .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} } } },
        } },
        .{ "postMessage", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_postMessage", .args = &.{ .{ .kinds = &.{.any} }, .{ .kinds = &.{.string} }, .{ .kinds = &.{.sequence}, .optionality = .optional } } },
            .{ .function = "call_postMessage__1", .implemented = @hasDecl(WindowImpl, "call_postMessage__1"), .args = &.{ .{ .kinds = &.{.any} }, .{ .kinds = &.{.dictionary}, .optionality = .optional } } },
        } },
        .{ "scrollBy", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_scrollBy", .args = &.{.{ .kinds = &.{.dictionary}, .optionality = .optional }} },
            .{ .function = "call_scrollBy__1", .implemented = @hasDecl(WindowImpl, "call_scrollBy__1"), .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} } } },
        } },
        .{ "scrollTo", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_scrollTo", .args = &.{.{ .kinds = &.{.dictionary}, .optionality = .optional }} },
            .{ .function = "call_scrollTo__1", .implemented = @hasDecl(WindowImpl, "call_scrollTo__1"), .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} } } },
        } },
    };

    /// WebIDL [LegacyNullToEmptyString]: the values null converts to "" for
    /// (bit i = argument i; an attribute setter's value is bit 0).
    pub const legacy_null_to_empty = .{
        .{ "call_open", 0b100 },
    };

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onorientationchange", "set_onappinstalled", "set_onbeforeinstallprompt", "set_ondeviceorientation", "set_ondeviceorientationabsolute", "set_ondevicemotion", "set_onabort", "set_onauxclick", "set_onbeforeinput", "set_onbeforematch", "set_onbeforetoggle", "set_onblur", "set_oncancel", "set_oncanplay", "set_oncanplaythrough", "set_onchange", "set_onclick", "set_onclose", "set_oncommand", "set_oncontextlost", "set_oncontextmenu", "set_oncontextrestored", "set_oncopy", "set_oncuechange", "set_oncut", "set_ondblclick", "set_ondrag", "set_ondragend", "set_ondragenter", "set_ondragleave", "set_ondragover", "set_ondragstart", "set_ondrop", "set_ondurationchange", "set_onemptied", "set_onended", "set_onerror", "set_onfocus", "set_onformdata", "set_oninput", "set_oninvalid", "set_onkeydown", "set_onkeypress", "set_onkeyup", "set_onload", "set_onloadeddata", "set_onloadedmetadata", "set_onloadstart", "set_onmousedown", "set_onmouseenter", "set_onmouseleave", "set_onmousemove", "set_onmouseout", "set_onmouseover", "set_onmouseup", "set_onpaste", "set_onpause", "set_onplay", "set_onplaying", "set_onprogress", "set_onratechange", "set_onreset", "set_onresize", "set_onscroll", "set_onscrollend", "set_onsecuritypolicyviolation", "set_onseeked", "set_onseeking", "set_onselect", "set_onslotchange", "set_onstalled", "set_onsubmit", "set_onsuspend", "set_ontimeupdate", "set_ontoggle", "set_onvolumechange", "set_onwaiting", "set_onwebkitanimationend", "set_onwebkitanimationiteration", "set_onwebkitanimationstart", "set_onwebkittransitionend", "set_onwheel", "set_onanimationstart", "set_onanimationiteration", "set_onanimationend", "set_onanimationcancel", "set_onsnapchanged", "set_onsnapchanging", "set_ontransitionrun", "set_ontransitionstart", "set_ontransitionend", "set_ontransitioncancel", "set_onfencedtreeclick", "set_oninstallresult", "set_onpointerover", "set_onpointerenter", "set_onpointerdown", "set_onpointermove", "set_onpointerrawupdate", "set_onpointerup", "set_onpointercancel", "set_onpointerout", "set_onpointerleave", "set_ongotpointercapture", "set_onlostpointercapture", "set_onselectstart", "set_onselectionchange", "set_ontouchstart", "set_ontouchend", "set_ontouchmove", "set_ontouchcancel", "set_onbeforexrselect", "set_onafterprint", "set_onbeforeprint", "set_onbeforeunload", "set_onhashchange", "set_onlanguagechange", "set_onmessage", "set_onmessageerror", "set_onoffline", "set_ononline", "set_onpagehide", "set_onpagereveal", "set_onpageshow", "set_onpageswap", "set_onpopstate", "set_onrejectionhandled", "set_onstorage", "set_onunhandledrejection", "set_onunload", "set_ongamepadconnected", "set_ongamepaddisconnected", "set_onportalactivate" };

    /// WebIDL ByteString results: each byte becomes the code unit of its value.
    pub const byte_string_returns = .{
        "call_atob",
    };

    /// WebIDL `object` arguments (or sequences of `object`): a value that is
    /// not an Object throws a TypeError (bit i = argument i).
    pub const object_arguments = .{
        .{ "call_postMessage", 0b100 },
    };

    /// WebIDL sequence arguments: the slice parameters that are one sequence
    /// argument, converted in their place, never a variadic (bit i = argument i).
    pub const sequence_arguments = .{
        .{ "call_postMessage", 0b100 },
    };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_getComputedStyle", 0, "Element" },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_getScreenDetails",
        "call_maximize",
        "call_createImageBitmap",
        "call_createImageBitmap__1",
        "call_showOpenFilePicker",
        "call_minimize",
        "call_scroll",
        "call_scroll__1",
        "call_showSaveFilePicker",
        "call_getDigitalGoodsService",
        "call_setResizable",
        "call_scrollBy",
        "call_scrollBy__1",
        "call_queryLocalFonts",
        "call_showDirectoryPicker",
        "call_scrollTo",
        "call_scrollTo__1",
        "call_fetch",
        "call_restore",
    };

    /// WebIDL [NewObject] operations: a new platform object per call, which
    /// the binding frees itself when it cannot wrap it.
    pub const new_object_operations = .{
        "call_matchMedia",
        "call_fetchLater",
        "call_getComputedStyle",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_window = @hasDecl(WindowImpl, "get_window"),
        .get_self = @hasDecl(WindowImpl, "get_self"),
        .set_self = @hasDecl(WindowImpl, "get_self"),
        .get_document = @hasDecl(WindowImpl, "get_document"),
        .get_name = @hasDecl(WindowImpl, "get_name"),
        .set_name = @hasDecl(WindowImpl, "set_name"),
        .get_location = @hasDecl(WindowImpl, "get_location"),
        .set_location = @hasDecl(WindowImpl, "get_location"),
        .get_history = @hasDecl(WindowImpl, "get_history"),
        .get_navigation = @hasDecl(WindowImpl, "get_navigation"),
        .set_navigation = @hasDecl(WindowImpl, "get_navigation"),
        .get_customElements = @hasDecl(WindowImpl, "get_customElements"),
        .get_locationbar = @hasDecl(WindowImpl, "get_locationbar"),
        .set_locationbar = @hasDecl(WindowImpl, "get_locationbar"),
        .get_menubar = @hasDecl(WindowImpl, "get_menubar"),
        .set_menubar = @hasDecl(WindowImpl, "get_menubar"),
        .get_personalbar = @hasDecl(WindowImpl, "get_personalbar"),
        .set_personalbar = @hasDecl(WindowImpl, "get_personalbar"),
        .get_scrollbars = @hasDecl(WindowImpl, "get_scrollbars"),
        .set_scrollbars = @hasDecl(WindowImpl, "get_scrollbars"),
        .get_statusbar = @hasDecl(WindowImpl, "get_statusbar"),
        .set_statusbar = @hasDecl(WindowImpl, "get_statusbar"),
        .get_toolbar = @hasDecl(WindowImpl, "get_toolbar"),
        .set_toolbar = @hasDecl(WindowImpl, "get_toolbar"),
        .get_status = @hasDecl(WindowImpl, "get_status"),
        .set_status = @hasDecl(WindowImpl, "set_status"),
        .get_closed = @hasDecl(WindowImpl, "get_closed"),
        .get_frames = @hasDecl(WindowImpl, "get_frames"),
        .set_frames = @hasDecl(WindowImpl, "get_frames"),
        .get_length = @hasDecl(WindowImpl, "get_length"),
        .set_length = @hasDecl(WindowImpl, "get_length"),
        .get_top = @hasDecl(WindowImpl, "get_top"),
        .get_opener = @hasDecl(WindowImpl, "get_opener"),
        .set_opener = @hasDecl(WindowImpl, "set_opener"),
        .get_parent = @hasDecl(WindowImpl, "get_parent"),
        .set_parent = @hasDecl(WindowImpl, "get_parent"),
        .get_frameElement = @hasDecl(WindowImpl, "get_frameElement"),
        .get_navigator = @hasDecl(WindowImpl, "get_navigator"),
        .get_clientInformation = @hasDecl(WindowImpl, "get_clientInformation"),
        .set_clientInformation = @hasDecl(WindowImpl, "get_clientInformation"),
        .get_originAgentCluster = @hasDecl(WindowImpl, "get_originAgentCluster"),
        .get_credentialless = false, // WindowImpl.get_credentialless is a NotImplemented stub
        .get_orientation = false, // WindowImpl.get_orientation is a NotImplemented stub
        .get_onorientationchange = true,
        .set_onorientationchange = true,
        .get_cookieStore = @hasDecl(WindowImpl, "get_cookieStore"),
        .get_crashReport = false, // WindowImpl.get_crashReport is a NotImplemented stub
        .get_viewport = false, // WindowImpl.get_viewport is a NotImplemented stub
        .set_viewport = false, // hidden: WindowImpl.get_viewport is a NotImplemented stub
        .get_screen = @hasDecl(WindowImpl, "get_screen"),
        .set_screen = @hasDecl(WindowImpl, "get_screen"),
        .get_visualViewport = @hasDecl(WindowImpl, "get_visualViewport"),
        .set_visualViewport = @hasDecl(WindowImpl, "get_visualViewport"),
        .get_innerWidth = @hasDecl(WindowImpl, "get_innerWidth"),
        .set_innerWidth = @hasDecl(WindowImpl, "get_innerWidth"),
        .get_innerHeight = @hasDecl(WindowImpl, "get_innerHeight"),
        .set_innerHeight = @hasDecl(WindowImpl, "get_innerHeight"),
        .get_scrollX = @hasDecl(WindowImpl, "get_scrollX"),
        .set_scrollX = @hasDecl(WindowImpl, "get_scrollX"),
        .get_pageXOffset = @hasDecl(WindowImpl, "get_pageXOffset"),
        .set_pageXOffset = @hasDecl(WindowImpl, "get_pageXOffset"),
        .get_scrollY = @hasDecl(WindowImpl, "get_scrollY"),
        .set_scrollY = @hasDecl(WindowImpl, "get_scrollY"),
        .get_pageYOffset = @hasDecl(WindowImpl, "get_pageYOffset"),
        .set_pageYOffset = @hasDecl(WindowImpl, "get_pageYOffset"),
        .get_screenX = @hasDecl(WindowImpl, "get_screenX"),
        .set_screenX = @hasDecl(WindowImpl, "get_screenX"),
        .get_screenLeft = @hasDecl(WindowImpl, "get_screenLeft"),
        .set_screenLeft = @hasDecl(WindowImpl, "get_screenLeft"),
        .get_screenY = @hasDecl(WindowImpl, "get_screenY"),
        .set_screenY = @hasDecl(WindowImpl, "get_screenY"),
        .get_screenTop = @hasDecl(WindowImpl, "get_screenTop"),
        .set_screenTop = @hasDecl(WindowImpl, "get_screenTop"),
        .get_outerWidth = @hasDecl(WindowImpl, "get_outerWidth"),
        .set_outerWidth = @hasDecl(WindowImpl, "get_outerWidth"),
        .get_outerHeight = @hasDecl(WindowImpl, "get_outerHeight"),
        .set_outerHeight = @hasDecl(WindowImpl, "get_outerHeight"),
        .get_devicePixelRatio = @hasDecl(WindowImpl, "get_devicePixelRatio"),
        .set_devicePixelRatio = @hasDecl(WindowImpl, "get_devicePixelRatio"),
        .get_documentPictureInPicture = false, // WindowImpl.get_documentPictureInPicture is a NotImplemented stub
        .get_event = @hasDecl(WindowImpl, "get_event"),
        .set_event = @hasDecl(WindowImpl, "get_event"),
        .get_fence = @hasDecl(WindowImpl, "get_fence"),
        .get_external = @hasDecl(WindowImpl, "get_external"),
        .set_external = @hasDecl(WindowImpl, "get_external"),
        .get_onappinstalled = true,
        .set_onappinstalled = true,
        .get_onbeforeinstallprompt = true,
        .set_onbeforeinstallprompt = true,
        .get_ondeviceorientation = true,
        .set_ondeviceorientation = true,
        .get_ondeviceorientationabsolute = true,
        .set_ondeviceorientationabsolute = true,
        .get_ondevicemotion = true,
        .set_ondevicemotion = true,
        .get_portalHost = @hasDecl(WindowImpl, "get_portalHost"),
        .get_speechSynthesis = false, // WindowImpl.get_speechSynthesis is a NotImplemented stub
        .get_launchQueue = false, // WindowImpl.get_launchQueue is a NotImplemented stub
        .get_onabort = mixins.GlobalEventHandlers.implemented.get_onabort,
        .set_onabort = mixins.GlobalEventHandlers.implemented.set_onabort,
        .get_onauxclick = mixins.GlobalEventHandlers.implemented.get_onauxclick,
        .set_onauxclick = mixins.GlobalEventHandlers.implemented.set_onauxclick,
        .get_onbeforeinput = mixins.GlobalEventHandlers.implemented.get_onbeforeinput,
        .set_onbeforeinput = mixins.GlobalEventHandlers.implemented.set_onbeforeinput,
        .get_onbeforematch = mixins.GlobalEventHandlers.implemented.get_onbeforematch,
        .set_onbeforematch = mixins.GlobalEventHandlers.implemented.set_onbeforematch,
        .get_onbeforetoggle = mixins.GlobalEventHandlers.implemented.get_onbeforetoggle,
        .set_onbeforetoggle = mixins.GlobalEventHandlers.implemented.set_onbeforetoggle,
        .get_onblur = mixins.GlobalEventHandlers.implemented.get_onblur,
        .set_onblur = mixins.GlobalEventHandlers.implemented.set_onblur,
        .get_oncancel = mixins.GlobalEventHandlers.implemented.get_oncancel,
        .set_oncancel = mixins.GlobalEventHandlers.implemented.set_oncancel,
        .get_oncanplay = mixins.GlobalEventHandlers.implemented.get_oncanplay,
        .set_oncanplay = mixins.GlobalEventHandlers.implemented.set_oncanplay,
        .get_oncanplaythrough = mixins.GlobalEventHandlers.implemented.get_oncanplaythrough,
        .set_oncanplaythrough = mixins.GlobalEventHandlers.implemented.set_oncanplaythrough,
        .get_onchange = mixins.GlobalEventHandlers.implemented.get_onchange,
        .set_onchange = mixins.GlobalEventHandlers.implemented.set_onchange,
        .get_onclick = mixins.GlobalEventHandlers.implemented.get_onclick,
        .set_onclick = mixins.GlobalEventHandlers.implemented.set_onclick,
        .get_onclose = mixins.GlobalEventHandlers.implemented.get_onclose,
        .set_onclose = mixins.GlobalEventHandlers.implemented.set_onclose,
        .get_oncommand = mixins.GlobalEventHandlers.implemented.get_oncommand,
        .set_oncommand = mixins.GlobalEventHandlers.implemented.set_oncommand,
        .get_oncontextlost = mixins.GlobalEventHandlers.implemented.get_oncontextlost,
        .set_oncontextlost = mixins.GlobalEventHandlers.implemented.set_oncontextlost,
        .get_oncontextmenu = mixins.GlobalEventHandlers.implemented.get_oncontextmenu,
        .set_oncontextmenu = mixins.GlobalEventHandlers.implemented.set_oncontextmenu,
        .get_oncontextrestored = mixins.GlobalEventHandlers.implemented.get_oncontextrestored,
        .set_oncontextrestored = mixins.GlobalEventHandlers.implemented.set_oncontextrestored,
        .get_oncopy = mixins.GlobalEventHandlers.implemented.get_oncopy,
        .set_oncopy = mixins.GlobalEventHandlers.implemented.set_oncopy,
        .get_oncuechange = mixins.GlobalEventHandlers.implemented.get_oncuechange,
        .set_oncuechange = mixins.GlobalEventHandlers.implemented.set_oncuechange,
        .get_oncut = mixins.GlobalEventHandlers.implemented.get_oncut,
        .set_oncut = mixins.GlobalEventHandlers.implemented.set_oncut,
        .get_ondblclick = mixins.GlobalEventHandlers.implemented.get_ondblclick,
        .set_ondblclick = mixins.GlobalEventHandlers.implemented.set_ondblclick,
        .get_ondrag = mixins.GlobalEventHandlers.implemented.get_ondrag,
        .set_ondrag = mixins.GlobalEventHandlers.implemented.set_ondrag,
        .get_ondragend = mixins.GlobalEventHandlers.implemented.get_ondragend,
        .set_ondragend = mixins.GlobalEventHandlers.implemented.set_ondragend,
        .get_ondragenter = mixins.GlobalEventHandlers.implemented.get_ondragenter,
        .set_ondragenter = mixins.GlobalEventHandlers.implemented.set_ondragenter,
        .get_ondragleave = mixins.GlobalEventHandlers.implemented.get_ondragleave,
        .set_ondragleave = mixins.GlobalEventHandlers.implemented.set_ondragleave,
        .get_ondragover = mixins.GlobalEventHandlers.implemented.get_ondragover,
        .set_ondragover = mixins.GlobalEventHandlers.implemented.set_ondragover,
        .get_ondragstart = mixins.GlobalEventHandlers.implemented.get_ondragstart,
        .set_ondragstart = mixins.GlobalEventHandlers.implemented.set_ondragstart,
        .get_ondrop = mixins.GlobalEventHandlers.implemented.get_ondrop,
        .set_ondrop = mixins.GlobalEventHandlers.implemented.set_ondrop,
        .get_ondurationchange = mixins.GlobalEventHandlers.implemented.get_ondurationchange,
        .set_ondurationchange = mixins.GlobalEventHandlers.implemented.set_ondurationchange,
        .get_onemptied = mixins.GlobalEventHandlers.implemented.get_onemptied,
        .set_onemptied = mixins.GlobalEventHandlers.implemented.set_onemptied,
        .get_onended = mixins.GlobalEventHandlers.implemented.get_onended,
        .set_onended = mixins.GlobalEventHandlers.implemented.set_onended,
        .get_onerror = mixins.GlobalEventHandlers.implemented.get_onerror,
        .set_onerror = mixins.GlobalEventHandlers.implemented.set_onerror,
        .get_onfocus = mixins.GlobalEventHandlers.implemented.get_onfocus,
        .set_onfocus = mixins.GlobalEventHandlers.implemented.set_onfocus,
        .get_onformdata = mixins.GlobalEventHandlers.implemented.get_onformdata,
        .set_onformdata = mixins.GlobalEventHandlers.implemented.set_onformdata,
        .get_oninput = mixins.GlobalEventHandlers.implemented.get_oninput,
        .set_oninput = mixins.GlobalEventHandlers.implemented.set_oninput,
        .get_oninvalid = mixins.GlobalEventHandlers.implemented.get_oninvalid,
        .set_oninvalid = mixins.GlobalEventHandlers.implemented.set_oninvalid,
        .get_onkeydown = mixins.GlobalEventHandlers.implemented.get_onkeydown,
        .set_onkeydown = mixins.GlobalEventHandlers.implemented.set_onkeydown,
        .get_onkeypress = mixins.GlobalEventHandlers.implemented.get_onkeypress,
        .set_onkeypress = mixins.GlobalEventHandlers.implemented.set_onkeypress,
        .get_onkeyup = mixins.GlobalEventHandlers.implemented.get_onkeyup,
        .set_onkeyup = mixins.GlobalEventHandlers.implemented.set_onkeyup,
        .get_onload = mixins.GlobalEventHandlers.implemented.get_onload,
        .set_onload = mixins.GlobalEventHandlers.implemented.set_onload,
        .get_onloadeddata = mixins.GlobalEventHandlers.implemented.get_onloadeddata,
        .set_onloadeddata = mixins.GlobalEventHandlers.implemented.set_onloadeddata,
        .get_onloadedmetadata = mixins.GlobalEventHandlers.implemented.get_onloadedmetadata,
        .set_onloadedmetadata = mixins.GlobalEventHandlers.implemented.set_onloadedmetadata,
        .get_onloadstart = mixins.GlobalEventHandlers.implemented.get_onloadstart,
        .set_onloadstart = mixins.GlobalEventHandlers.implemented.set_onloadstart,
        .get_onmousedown = mixins.GlobalEventHandlers.implemented.get_onmousedown,
        .set_onmousedown = mixins.GlobalEventHandlers.implemented.set_onmousedown,
        .get_onmouseenter = mixins.GlobalEventHandlers.implemented.get_onmouseenter,
        .set_onmouseenter = mixins.GlobalEventHandlers.implemented.set_onmouseenter,
        .get_onmouseleave = mixins.GlobalEventHandlers.implemented.get_onmouseleave,
        .set_onmouseleave = mixins.GlobalEventHandlers.implemented.set_onmouseleave,
        .get_onmousemove = mixins.GlobalEventHandlers.implemented.get_onmousemove,
        .set_onmousemove = mixins.GlobalEventHandlers.implemented.set_onmousemove,
        .get_onmouseout = mixins.GlobalEventHandlers.implemented.get_onmouseout,
        .set_onmouseout = mixins.GlobalEventHandlers.implemented.set_onmouseout,
        .get_onmouseover = mixins.GlobalEventHandlers.implemented.get_onmouseover,
        .set_onmouseover = mixins.GlobalEventHandlers.implemented.set_onmouseover,
        .get_onmouseup = mixins.GlobalEventHandlers.implemented.get_onmouseup,
        .set_onmouseup = mixins.GlobalEventHandlers.implemented.set_onmouseup,
        .get_onpaste = mixins.GlobalEventHandlers.implemented.get_onpaste,
        .set_onpaste = mixins.GlobalEventHandlers.implemented.set_onpaste,
        .get_onpause = mixins.GlobalEventHandlers.implemented.get_onpause,
        .set_onpause = mixins.GlobalEventHandlers.implemented.set_onpause,
        .get_onplay = mixins.GlobalEventHandlers.implemented.get_onplay,
        .set_onplay = mixins.GlobalEventHandlers.implemented.set_onplay,
        .get_onplaying = mixins.GlobalEventHandlers.implemented.get_onplaying,
        .set_onplaying = mixins.GlobalEventHandlers.implemented.set_onplaying,
        .get_onprogress = mixins.GlobalEventHandlers.implemented.get_onprogress,
        .set_onprogress = mixins.GlobalEventHandlers.implemented.set_onprogress,
        .get_onratechange = mixins.GlobalEventHandlers.implemented.get_onratechange,
        .set_onratechange = mixins.GlobalEventHandlers.implemented.set_onratechange,
        .get_onreset = mixins.GlobalEventHandlers.implemented.get_onreset,
        .set_onreset = mixins.GlobalEventHandlers.implemented.set_onreset,
        .get_onresize = mixins.GlobalEventHandlers.implemented.get_onresize,
        .set_onresize = mixins.GlobalEventHandlers.implemented.set_onresize,
        .get_onscroll = mixins.GlobalEventHandlers.implemented.get_onscroll,
        .set_onscroll = mixins.GlobalEventHandlers.implemented.set_onscroll,
        .get_onscrollend = mixins.GlobalEventHandlers.implemented.get_onscrollend,
        .set_onscrollend = mixins.GlobalEventHandlers.implemented.set_onscrollend,
        .get_onsecuritypolicyviolation = mixins.GlobalEventHandlers.implemented.get_onsecuritypolicyviolation,
        .set_onsecuritypolicyviolation = mixins.GlobalEventHandlers.implemented.set_onsecuritypolicyviolation,
        .get_onseeked = mixins.GlobalEventHandlers.implemented.get_onseeked,
        .set_onseeked = mixins.GlobalEventHandlers.implemented.set_onseeked,
        .get_onseeking = mixins.GlobalEventHandlers.implemented.get_onseeking,
        .set_onseeking = mixins.GlobalEventHandlers.implemented.set_onseeking,
        .get_onselect = mixins.GlobalEventHandlers.implemented.get_onselect,
        .set_onselect = mixins.GlobalEventHandlers.implemented.set_onselect,
        .get_onslotchange = mixins.GlobalEventHandlers.implemented.get_onslotchange,
        .set_onslotchange = mixins.GlobalEventHandlers.implemented.set_onslotchange,
        .get_onstalled = mixins.GlobalEventHandlers.implemented.get_onstalled,
        .set_onstalled = mixins.GlobalEventHandlers.implemented.set_onstalled,
        .get_onsubmit = mixins.GlobalEventHandlers.implemented.get_onsubmit,
        .set_onsubmit = mixins.GlobalEventHandlers.implemented.set_onsubmit,
        .get_onsuspend = mixins.GlobalEventHandlers.implemented.get_onsuspend,
        .set_onsuspend = mixins.GlobalEventHandlers.implemented.set_onsuspend,
        .get_ontimeupdate = mixins.GlobalEventHandlers.implemented.get_ontimeupdate,
        .set_ontimeupdate = mixins.GlobalEventHandlers.implemented.set_ontimeupdate,
        .get_ontoggle = mixins.GlobalEventHandlers.implemented.get_ontoggle,
        .set_ontoggle = mixins.GlobalEventHandlers.implemented.set_ontoggle,
        .get_onvolumechange = mixins.GlobalEventHandlers.implemented.get_onvolumechange,
        .set_onvolumechange = mixins.GlobalEventHandlers.implemented.set_onvolumechange,
        .get_onwaiting = mixins.GlobalEventHandlers.implemented.get_onwaiting,
        .set_onwaiting = mixins.GlobalEventHandlers.implemented.set_onwaiting,
        .get_onwebkitanimationend = mixins.GlobalEventHandlers.implemented.get_onwebkitanimationend,
        .set_onwebkitanimationend = mixins.GlobalEventHandlers.implemented.set_onwebkitanimationend,
        .get_onwebkitanimationiteration = mixins.GlobalEventHandlers.implemented.get_onwebkitanimationiteration,
        .set_onwebkitanimationiteration = mixins.GlobalEventHandlers.implemented.set_onwebkitanimationiteration,
        .get_onwebkitanimationstart = mixins.GlobalEventHandlers.implemented.get_onwebkitanimationstart,
        .set_onwebkitanimationstart = mixins.GlobalEventHandlers.implemented.set_onwebkitanimationstart,
        .get_onwebkittransitionend = mixins.GlobalEventHandlers.implemented.get_onwebkittransitionend,
        .set_onwebkittransitionend = mixins.GlobalEventHandlers.implemented.set_onwebkittransitionend,
        .get_onwheel = mixins.GlobalEventHandlers.implemented.get_onwheel,
        .set_onwheel = mixins.GlobalEventHandlers.implemented.set_onwheel,
        .get_onanimationstart = mixins.GlobalEventHandlers.implemented.get_onanimationstart,
        .set_onanimationstart = mixins.GlobalEventHandlers.implemented.set_onanimationstart,
        .get_onanimationiteration = mixins.GlobalEventHandlers.implemented.get_onanimationiteration,
        .set_onanimationiteration = mixins.GlobalEventHandlers.implemented.set_onanimationiteration,
        .get_onanimationend = mixins.GlobalEventHandlers.implemented.get_onanimationend,
        .set_onanimationend = mixins.GlobalEventHandlers.implemented.set_onanimationend,
        .get_onanimationcancel = mixins.GlobalEventHandlers.implemented.get_onanimationcancel,
        .set_onanimationcancel = mixins.GlobalEventHandlers.implemented.set_onanimationcancel,
        .get_onsnapchanged = mixins.GlobalEventHandlers.implemented.get_onsnapchanged,
        .set_onsnapchanged = mixins.GlobalEventHandlers.implemented.set_onsnapchanged,
        .get_onsnapchanging = mixins.GlobalEventHandlers.implemented.get_onsnapchanging,
        .set_onsnapchanging = mixins.GlobalEventHandlers.implemented.set_onsnapchanging,
        .get_ontransitionrun = mixins.GlobalEventHandlers.implemented.get_ontransitionrun,
        .set_ontransitionrun = mixins.GlobalEventHandlers.implemented.set_ontransitionrun,
        .get_ontransitionstart = mixins.GlobalEventHandlers.implemented.get_ontransitionstart,
        .set_ontransitionstart = mixins.GlobalEventHandlers.implemented.set_ontransitionstart,
        .get_ontransitionend = mixins.GlobalEventHandlers.implemented.get_ontransitionend,
        .set_ontransitionend = mixins.GlobalEventHandlers.implemented.set_ontransitionend,
        .get_ontransitioncancel = mixins.GlobalEventHandlers.implemented.get_ontransitioncancel,
        .set_ontransitioncancel = mixins.GlobalEventHandlers.implemented.set_ontransitioncancel,
        .get_onfencedtreeclick = mixins.GlobalEventHandlers.implemented.get_onfencedtreeclick,
        .set_onfencedtreeclick = mixins.GlobalEventHandlers.implemented.set_onfencedtreeclick,
        .get_oninstallresult = mixins.GlobalEventHandlers.implemented.get_oninstallresult,
        .set_oninstallresult = mixins.GlobalEventHandlers.implemented.set_oninstallresult,
        .get_onpointerover = mixins.GlobalEventHandlers.implemented.get_onpointerover,
        .set_onpointerover = mixins.GlobalEventHandlers.implemented.set_onpointerover,
        .get_onpointerenter = mixins.GlobalEventHandlers.implemented.get_onpointerenter,
        .set_onpointerenter = mixins.GlobalEventHandlers.implemented.set_onpointerenter,
        .get_onpointerdown = mixins.GlobalEventHandlers.implemented.get_onpointerdown,
        .set_onpointerdown = mixins.GlobalEventHandlers.implemented.set_onpointerdown,
        .get_onpointermove = mixins.GlobalEventHandlers.implemented.get_onpointermove,
        .set_onpointermove = mixins.GlobalEventHandlers.implemented.set_onpointermove,
        .get_onpointerrawupdate = mixins.GlobalEventHandlers.implemented.get_onpointerrawupdate,
        .set_onpointerrawupdate = mixins.GlobalEventHandlers.implemented.set_onpointerrawupdate,
        .get_onpointerup = mixins.GlobalEventHandlers.implemented.get_onpointerup,
        .set_onpointerup = mixins.GlobalEventHandlers.implemented.set_onpointerup,
        .get_onpointercancel = mixins.GlobalEventHandlers.implemented.get_onpointercancel,
        .set_onpointercancel = mixins.GlobalEventHandlers.implemented.set_onpointercancel,
        .get_onpointerout = mixins.GlobalEventHandlers.implemented.get_onpointerout,
        .set_onpointerout = mixins.GlobalEventHandlers.implemented.set_onpointerout,
        .get_onpointerleave = mixins.GlobalEventHandlers.implemented.get_onpointerleave,
        .set_onpointerleave = mixins.GlobalEventHandlers.implemented.set_onpointerleave,
        .get_ongotpointercapture = mixins.GlobalEventHandlers.implemented.get_ongotpointercapture,
        .set_ongotpointercapture = mixins.GlobalEventHandlers.implemented.set_ongotpointercapture,
        .get_onlostpointercapture = mixins.GlobalEventHandlers.implemented.get_onlostpointercapture,
        .set_onlostpointercapture = mixins.GlobalEventHandlers.implemented.set_onlostpointercapture,
        .get_onselectstart = mixins.GlobalEventHandlers.implemented.get_onselectstart,
        .set_onselectstart = mixins.GlobalEventHandlers.implemented.set_onselectstart,
        .get_onselectionchange = mixins.GlobalEventHandlers.implemented.get_onselectionchange,
        .set_onselectionchange = mixins.GlobalEventHandlers.implemented.set_onselectionchange,
        .get_ontouchstart = mixins.GlobalEventHandlers.implemented.get_ontouchstart,
        .set_ontouchstart = mixins.GlobalEventHandlers.implemented.set_ontouchstart,
        .get_ontouchend = mixins.GlobalEventHandlers.implemented.get_ontouchend,
        .set_ontouchend = mixins.GlobalEventHandlers.implemented.set_ontouchend,
        .get_ontouchmove = mixins.GlobalEventHandlers.implemented.get_ontouchmove,
        .set_ontouchmove = mixins.GlobalEventHandlers.implemented.set_ontouchmove,
        .get_ontouchcancel = mixins.GlobalEventHandlers.implemented.get_ontouchcancel,
        .set_ontouchcancel = mixins.GlobalEventHandlers.implemented.set_ontouchcancel,
        .get_onbeforexrselect = mixins.GlobalEventHandlers.implemented.get_onbeforexrselect,
        .set_onbeforexrselect = mixins.GlobalEventHandlers.implemented.set_onbeforexrselect,
        .get_onafterprint = mixins.WindowEventHandlers.implemented.get_onafterprint,
        .set_onafterprint = mixins.WindowEventHandlers.implemented.set_onafterprint,
        .get_onbeforeprint = mixins.WindowEventHandlers.implemented.get_onbeforeprint,
        .set_onbeforeprint = mixins.WindowEventHandlers.implemented.set_onbeforeprint,
        .get_onbeforeunload = mixins.WindowEventHandlers.implemented.get_onbeforeunload,
        .set_onbeforeunload = mixins.WindowEventHandlers.implemented.set_onbeforeunload,
        .get_onhashchange = mixins.WindowEventHandlers.implemented.get_onhashchange,
        .set_onhashchange = mixins.WindowEventHandlers.implemented.set_onhashchange,
        .get_onlanguagechange = mixins.WindowEventHandlers.implemented.get_onlanguagechange,
        .set_onlanguagechange = mixins.WindowEventHandlers.implemented.set_onlanguagechange,
        .get_onmessage = mixins.WindowEventHandlers.implemented.get_onmessage,
        .set_onmessage = mixins.WindowEventHandlers.implemented.set_onmessage,
        .get_onmessageerror = mixins.WindowEventHandlers.implemented.get_onmessageerror,
        .set_onmessageerror = mixins.WindowEventHandlers.implemented.set_onmessageerror,
        .get_onoffline = mixins.WindowEventHandlers.implemented.get_onoffline,
        .set_onoffline = mixins.WindowEventHandlers.implemented.set_onoffline,
        .get_ononline = mixins.WindowEventHandlers.implemented.get_ononline,
        .set_ononline = mixins.WindowEventHandlers.implemented.set_ononline,
        .get_onpagehide = mixins.WindowEventHandlers.implemented.get_onpagehide,
        .set_onpagehide = mixins.WindowEventHandlers.implemented.set_onpagehide,
        .get_onpagereveal = mixins.WindowEventHandlers.implemented.get_onpagereveal,
        .set_onpagereveal = mixins.WindowEventHandlers.implemented.set_onpagereveal,
        .get_onpageshow = mixins.WindowEventHandlers.implemented.get_onpageshow,
        .set_onpageshow = mixins.WindowEventHandlers.implemented.set_onpageshow,
        .get_onpageswap = mixins.WindowEventHandlers.implemented.get_onpageswap,
        .set_onpageswap = mixins.WindowEventHandlers.implemented.set_onpageswap,
        .get_onpopstate = mixins.WindowEventHandlers.implemented.get_onpopstate,
        .set_onpopstate = mixins.WindowEventHandlers.implemented.set_onpopstate,
        .get_onrejectionhandled = mixins.WindowEventHandlers.implemented.get_onrejectionhandled,
        .set_onrejectionhandled = mixins.WindowEventHandlers.implemented.set_onrejectionhandled,
        .get_onstorage = mixins.WindowEventHandlers.implemented.get_onstorage,
        .set_onstorage = mixins.WindowEventHandlers.implemented.set_onstorage,
        .get_onunhandledrejection = mixins.WindowEventHandlers.implemented.get_onunhandledrejection,
        .set_onunhandledrejection = mixins.WindowEventHandlers.implemented.set_onunhandledrejection,
        .get_onunload = mixins.WindowEventHandlers.implemented.get_onunload,
        .set_onunload = mixins.WindowEventHandlers.implemented.set_onunload,
        .get_ongamepadconnected = mixins.WindowEventHandlers.implemented.get_ongamepadconnected,
        .set_ongamepadconnected = mixins.WindowEventHandlers.implemented.set_ongamepadconnected,
        .get_ongamepaddisconnected = mixins.WindowEventHandlers.implemented.get_ongamepaddisconnected,
        .set_ongamepaddisconnected = mixins.WindowEventHandlers.implemented.set_ongamepaddisconnected,
        .get_onportalactivate = mixins.WindowEventHandlers.implemented.get_onportalactivate,
        .set_onportalactivate = mixins.WindowEventHandlers.implemented.set_onportalactivate,
        .get_origin = mixins.WindowOrWorkerGlobalScope.implemented.get_origin,
        .set_origin = mixins.WindowOrWorkerGlobalScope.implemented.set_origin,
        .get_isSecureContext = mixins.WindowOrWorkerGlobalScope.implemented.get_isSecureContext,
        .get_crossOriginIsolated = mixins.WindowOrWorkerGlobalScope.implemented.get_crossOriginIsolated,
        .get_indexedDB = mixins.WindowOrWorkerGlobalScope.implemented.get_indexedDB,
        .get_performance = mixins.WindowOrWorkerGlobalScope.implemented.get_performance,
        .set_performance = mixins.WindowOrWorkerGlobalScope.implemented.set_performance,
        .get_scheduler = mixins.WindowOrWorkerGlobalScope.implemented.get_scheduler,
        .set_scheduler = mixins.WindowOrWorkerGlobalScope.implemented.set_scheduler,
        .get_caches = mixins.WindowOrWorkerGlobalScope.implemented.get_caches,
        .get_trustedTypes = mixins.WindowOrWorkerGlobalScope.implemented.get_trustedTypes,
        .get_crypto = mixins.WindowOrWorkerGlobalScope.implemented.get_crypto,
        .get_sessionStorage = mixins.WindowSessionStorage.implemented.get_sessionStorage,
        .get_localStorage = mixins.WindowLocalStorage.implemented.get_localStorage,
        .get_pushManager = mixins.PushManagerAttribute.implemented.get_pushManager,
        .call_structuredClone = mixins.WindowOrWorkerGlobalScope.implemented.call_structuredClone,
        .call_requestResize = false, // WindowImpl.call_requestResize is a NotImplemented stub
        .call_atob = mixins.WindowOrWorkerGlobalScope.implemented.call_atob,
        .call_open = @hasDecl(WindowImpl, "call_open"),
        .call_moveTo = @hasDecl(WindowImpl, "call_moveTo"),
        .call_confirm = @hasDecl(WindowImpl, "call_confirm"),
        .call_requestIdleCallback = @hasDecl(WindowImpl, "call_requestIdleCallback"),
        .call_cancelIdleCallback = @hasDecl(WindowImpl, "call_cancelIdleCallback"),
        .call_clearInterval = mixins.WindowOrWorkerGlobalScope.implemented.call_clearInterval,
        .call_getScreenDetails = false, // WindowImpl.call_getScreenDetails is a NotImplemented stub
        .call_clearTimeout = mixins.WindowOrWorkerGlobalScope.implemented.call_clearTimeout,
        .call_prompt = @hasDecl(WindowImpl, "call_prompt"),
        .call_matchMedia = @hasDecl(WindowImpl, "call_matchMedia"),
        .call_alert = webidl.exposure.overloadSet("Window", "alert", .{ @hasDecl(WindowImpl, "call_alert"), @hasDecl(WindowImpl, "call_alert__1") }),
        .call_close = @hasDecl(WindowImpl, "call_close"),
        .call_moveBy = @hasDecl(WindowImpl, "call_moveBy"),
        .call_maximize = false, // WindowImpl.call_maximize is a NotImplemented stub
        .call_setInterval = mixins.WindowOrWorkerGlobalScope.implemented.call_setInterval,
        .call_createImageBitmap = mixins.WindowOrWorkerGlobalScope.implemented.call_createImageBitmap,
        .call_print = @hasDecl(WindowImpl, "call_print"),
        .call_navigate = false, // WindowImpl.call_navigate is a NotImplemented stub
        .call_showOpenFilePicker = @hasDecl(WindowImpl, "call_showOpenFilePicker"),
        .call_fetchLater = @hasDecl(WindowImpl, "call_fetchLater"),
        .call_minimize = false, // WindowImpl.call_minimize is a NotImplemented stub
        .call_scroll = webidl.exposure.overloadSet("Window", "scroll", .{ @hasDecl(WindowImpl, "call_scroll"), @hasDecl(WindowImpl, "call_scroll__1") }),
        .call_btoa = mixins.WindowOrWorkerGlobalScope.implemented.call_btoa,
        .call_reportError = mixins.WindowOrWorkerGlobalScope.implemented.call_reportError,
        .call_showSaveFilePicker = @hasDecl(WindowImpl, "call_showSaveFilePicker"),
        .call_queueMicrotask = mixins.WindowOrWorkerGlobalScope.implemented.call_queueMicrotask,
        .call_requestAnimationFrame = mixins.AnimationFrameProvider.implemented.call_requestAnimationFrame,
        .call_focus = @hasDecl(WindowImpl, "call_focus"),
        .call_getDigitalGoodsService = false, // WindowImpl.call_getDigitalGoodsService is a NotImplemented stub
        .call_setResizable = false, // WindowImpl.call_setResizable is a NotImplemented stub
        .call_find = @hasDecl(WindowImpl, "call_find"),
        .call_blur = @hasDecl(WindowImpl, "call_blur"),
        .call_captureEvents = @hasDecl(WindowImpl, "call_captureEvents"),
        .call_postMessage = webidl.exposure.overloadSet("Window", "postMessage", .{ @hasDecl(WindowImpl, "call_postMessage"), @hasDecl(WindowImpl, "call_postMessage__1") }),
        .call_scrollBy = webidl.exposure.overloadSet("Window", "scrollBy", .{ @hasDecl(WindowImpl, "call_scrollBy"), @hasDecl(WindowImpl, "call_scrollBy__1") }),
        .call_queryLocalFonts = false, // WindowImpl.call_queryLocalFonts is a NotImplemented stub
        .call_releaseEvents = @hasDecl(WindowImpl, "call_releaseEvents"),
        .call_showDirectoryPicker = @hasDecl(WindowImpl, "call_showDirectoryPicker"),
        .call_setTimeout = mixins.WindowOrWorkerGlobalScope.implemented.call_setTimeout,
        .call_scrollTo = webidl.exposure.overloadSet("Window", "scrollTo", .{ @hasDecl(WindowImpl, "call_scrollTo"), @hasDecl(WindowImpl, "call_scrollTo__1") }),
        .call_resizeTo = @hasDecl(WindowImpl, "call_resizeTo"),
        .call_fetch = mixins.WindowOrWorkerGlobalScope.implemented.call_fetch,
        .call_resizeBy = @hasDecl(WindowImpl, "call_resizeBy"),
        .call_getComputedStyle = @hasDecl(WindowImpl, "call_getComputedStyle"),
        .call_getSelection = @hasDecl(WindowImpl, "call_getSelection"),
        .call_restore = false, // WindowImpl.call_restore is a NotImplemented stub
        .call_stop = @hasDecl(WindowImpl, "call_stop"),
        .call_cancelAnimationFrame = mixins.AnimationFrameProvider.implemented.call_cancelAnimationFrame,
    };

    /// Get supported property names for named property enumeration (Reflect.ownKeys, etc.)
    /// Per WebIDL spec §3.9.3, returns names in list order for proper enumeration
    pub fn getSupportedPropertyNames(instance: *runtime.Instance, allocator: std.mem.Allocator) ![]runtime.DOMString {
        return WindowImpl.getSupportedPropertyNames(instance, allocator);
    }

    /// Whether `name` is one of the supported property names (WebIDL 3.9.7
    /// step 1, asked for one name), answered without building the list. Gated:
    /// error.NotImplemented until the impl declares it, and
    /// Meta.special_operations.supported_property_name says whether it does -
    /// without it the binding searches getSupportedPropertyNames' list.
    pub fn isSupportedPropertyName(instance: *runtime.Instance, name: runtime.DOMString) anyerror!bool {
        if (comptime @hasDecl(WindowImpl, "isSupportedPropertyName")) {
            return try WindowImpl.isSupportedPropertyName(instance, name);
        } else {
            return error.NotImplemented;
        }
    }
};
