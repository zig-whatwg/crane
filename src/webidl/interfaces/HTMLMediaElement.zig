//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const HTMLMediaElementImpl = @import("impls").HTMLMediaElement;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const HTMLElement = @import("interfaces").HTMLElement;
const DOMStringMap = @import("interfaces").DOMStringMap;
const TextTrackKind = @import("enums").TextTrackKind;
const CSSOMString = @import("typedefs").CSSOMString;
const HTMLCollection = @import("interfaces").HTMLCollection;
const ViewTransitionUpdateCallbackOrStartViewTransitionOptions = @import("typedefs").ViewTransitionUpdateCallbackOrStartViewTransitionOptions;
const GeometryNode = @import("typedefs").GeometryNode;
const NamedNodeMap = @import("interfaces").NamedNodeMap;
const DOMPointInit = @import("dictionaries").DOMPointInit;
const USVString = @import("typedefs").USVString;
const Element = @import("interfaces").Element;
const CheckVisibilityOptions = @import("dictionaries").CheckVisibilityOptions;
const BoxQuadOptions = @import("dictionaries").BoxQuadOptions;
const FocusableAreasOption = @import("dictionaries").FocusableAreasOption;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const TrustedHTMLOrDOMString = @import("typedefs").TrustedHTMLOrDOMString;
const EventListener = @import("interfaces").EventListener;
const BooleanOrUnrestrictedDoubleOrDOMString = @import("typedefs").BooleanOrUnrestrictedDoubleOrDOMString;
const CSSStyleProperties = @import("interfaces").CSSStyleProperties;
const WritableStream = @import("interfaces").WritableStream;
const CSSPseudoElement = @import("interfaces").CSSPseudoElement;
const ShowPopoverOptions = @import("dictionaries").ShowPopoverOptions;
const SetHTMLOptions = @import("dictionaries").SetHTMLOptions;
const MediaProvider = @import("typedefs").MediaProvider;
const CanPlayTypeResult = @import("enums").CanPlayTypeResult;
const Node = @import("interfaces").Node;
const TextTrackList = @import("interfaces").TextTrackList;
const TimeRanges = @import("interfaces").TimeRanges;
const CustomElementRegistry = @import("interfaces").CustomElementRegistry;
const Range = @import("interfaces").Range;
const Animation = @import("interfaces").Animation;
const Event = @import("interfaces").Event;
const FocusOptions = @import("dictionaries").FocusOptions;
const TogglePopoverOptionsOrBoolean = @import("typedefs").TogglePopoverOptionsOrBoolean;
const TrustedTypeOrDOMString = @import("typedefs").TrustedTypeOrDOMString;
const DOMRectList = @import("interfaces").DOMRectList;
const ScrollResult = @import("dictionaries").ScrollResult;
const Document = @import("interfaces").Document;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const GetHTMLOptions = @import("dictionaries").GetHTMLOptions;
const DOMString = @import("typedefs").DOMString;
const ScrollToOptions = @import("dictionaries").ScrollToOptions;
const DOMRectReadOnly = @import("interfaces").DOMRectReadOnly;
const DOMQuad = @import("interfaces").DOMQuad;
const HTMLSlotElement = @import("interfaces").HTMLSlotElement;
const SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions = @import("typedefs").SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions;
const OnErrorEventHandler = @import("typedefs").OnErrorEventHandler;
const StylePropertyMapReadOnly = @import("interfaces").StylePropertyMapReadOnly;
const DOMTokenList = @import("interfaces").DOMTokenList;
const EditContext = @import("interfaces").EditContext;
const DOMRect = @import("interfaces").DOMRect;
const ElementInternals = @import("interfaces").ElementInternals;
const MediaStream = @import("interfaces").MediaStream;
const ViewTransition = @import("interfaces").ViewTransition;
const VideoTrackList = @import("interfaces").VideoTrackList;
const SpatialNavigationSearchOptions = @import("dictionaries").SpatialNavigationSearchOptions;
const GetAnimationsOptions = @import("dictionaries").GetAnimationsOptions;
const EventHandler = @import("typedefs").EventHandler;
const ConvertCoordinateOptions = @import("dictionaries").ConvertCoordinateOptions;
const UnrestrictedDoubleOrKeyframeAnimationOptions = @import("typedefs").UnrestrictedDoubleOrKeyframeAnimationOptions;
const MediaKeys = @import("interfaces").MediaKeys;
const RemotePlayback = @import("interfaces").RemotePlayback;
const AudioTrackList = @import("interfaces").AudioTrackList;
const SpatialNavigationDirection = @import("enums").SpatialNavigationDirection;
const StylePropertyMap = @import("interfaces").StylePropertyMap;
const ShadowRoot = @import("interfaces").ShadowRoot;
const Attr = @import("interfaces").Attr;
const TrustedHTML = @import("interfaces").TrustedHTML;
const DOMQuadInit = @import("dictionaries").DOMQuadInit;
const NodeList = @import("interfaces").NodeList;
const FullscreenOptions = @import("dictionaries").FullscreenOptions;
const AriaNotificationOptions = @import("dictionaries").AriaNotificationOptions;
const Observable = @import("interfaces").Observable;
const DOMPoint = @import("interfaces").DOMPoint;
const TextTrack = @import("interfaces").TextTrack;
const BooleanOrScrollIntoViewOptions = @import("typedefs").BooleanOrScrollIntoViewOptions;
const PointerLockOptions = @import("dictionaries").PointerLockOptions;
const GetRootNodeOptions = @import("dictionaries").GetRootNodeOptions;
const ShadowRootInit = @import("dictionaries").ShadowRootInit;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const MediaError = @import("interfaces").MediaError;

pub const HTMLMediaElement = struct {
    pub const Meta = struct {
        pub const name = "HTMLMediaElement";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = HTMLElement.State;
        pub const ParentInterface = HTMLElement;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("HTMLMediaElement", implemented, .{
            .{ "error", "get_error", null },
            .{ "src", "get_src", "set_src" },
            .{ "srcObject", "get_srcObject", "set_srcObject" },
            .{ "currentSrc", "get_currentSrc", null },
            .{ "crossOrigin", "get_crossOrigin", "set_crossOrigin" },
            .{ "networkState", "get_networkState", null },
            .{ "preload", "get_preload", "set_preload" },
            .{ "buffered", "get_buffered", null },
            .{ "readyState", "get_readyState", null },
            .{ "seeking", "get_seeking", null },
            .{ "currentTime", "get_currentTime", "set_currentTime" },
            .{ "duration", "get_duration", null },
            .{ "paused", "get_paused", null },
            .{ "defaultPlaybackRate", "get_defaultPlaybackRate", "set_defaultPlaybackRate" },
            .{ "playbackRate", "get_playbackRate", "set_playbackRate" },
            .{ "preservesPitch", "get_preservesPitch", "set_preservesPitch" },
            .{ "played", "get_played", null },
            .{ "seekable", "get_seekable", null },
            .{ "ended", "get_ended", null },
            .{ "autoplay", "get_autoplay", "set_autoplay" },
            .{ "loop", "get_loop", "set_loop" },
            .{ "controls", "get_controls", "set_controls" },
            .{ "volume", "get_volume", "set_volume" },
            .{ "muted", "get_muted", "set_muted" },
            .{ "defaultMuted", "get_defaultMuted", "set_defaultMuted" },
            .{ "loading", "get_loading", "set_loading" },
            .{ "audioTracks", "get_audioTracks", null },
            .{ "videoTracks", "get_videoTracks", null },
            .{ "textTracks", "get_textTracks", null },
            .{ "sinkId", "get_sinkId", null },
            .{ "mediaKeys", "get_mediaKeys", null },
            .{ "onencrypted", "get_onencrypted", "set_onencrypted" },
            .{ "onwaitingforkey", "get_onwaitingforkey", "set_onwaitingforkey" },
            .{ "remote", "get_remote", null },
            .{ "disableRemotePlayback", "get_disableRemotePlayback", "set_disableRemotePlayback" },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "audioTracks",
            "videoTracks",
            "textTracks",
            "remote",
        };

        /// Attributes whose getter makes a new platform object per read
        /// (codegen fresh_results.zig): one the binding cannot wrap is freed.
        pub const fresh_result_attributes = .{
            "buffered",
            "played",
            "seekable",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "load", "call_load", 0 },
            .{ "canPlayType", "call_canPlayType", 1 },
            .{ "fastSeek", "call_fastSeek", 1 },
            .{ "getStartDate", "call_getStartDate", 0 },
            .{ "play", "call_play", 0 },
            .{ "pause", "call_pause", 0 },
            .{ "addTextTrack", "call_addTextTrack", 1 },
            .{ "setSinkId", "call_setSinkId", 1 },
            .{ "setMediaKeys", "call_setMediaKeys", 1 },
            .{ "captureStream", "call_captureStream", 0 },
        });

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "NETWORK_EMPTY", "get_NETWORK_EMPTY" },
            .{ "NETWORK_IDLE", "get_NETWORK_IDLE" },
            .{ "NETWORK_LOADING", "get_NETWORK_LOADING" },
            .{ "NETWORK_NO_SOURCE", "get_NETWORK_NO_SOURCE" },
            .{ "HAVE_NOTHING", "get_HAVE_NOTHING" },
            .{ "HAVE_METADATA", "get_HAVE_METADATA" },
            .{ "HAVE_CURRENT_DATA", "get_HAVE_CURRENT_DATA" },
            .{ "HAVE_FUTURE_DATA", "get_HAVE_FUTURE_DATA" },
            .{ "HAVE_ENOUGH_DATA", "get_HAVE_ENOUGH_DATA" },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "load",
            "canPlayType",
            "fastSeek",
            "getStartDate",
            "play",
            "pause",
            "addTextTrack",
            "setSinkId",
            "setMediaKeys",
            "captureStream",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
            "getRootNode",
            "hasChildNodes",
            "normalize",
            "cloneNode",
            "isEqualNode",
            "isSameNode",
            "compareDocumentPosition",
            "contains",
            "lookupPrefix",
            "lookupNamespaceURI",
            "isDefaultNamespace",
            "insertBefore",
            "appendChild",
            "replaceChild",
            "removeChild",
            "hasAttributes",
            "getAttributeNames",
            "getAttribute",
            "getAttributeNS",
            "setAttribute",
            "setAttributeNS",
            "removeAttribute",
            "removeAttributeNS",
            "toggleAttribute",
            "hasAttribute",
            "hasAttributeNS",
            "getAttributeNode",
            "getAttributeNodeNS",
            "setAttributeNode",
            "setAttributeNodeNS",
            "removeAttributeNode",
            "attachShadow",
            "closest",
            "matches",
            "webkitMatchesSelector",
            "getElementsByTagName",
            "getElementsByTagNameNS",
            "getElementsByClassName",
            "insertAdjacentElement",
            "insertAdjacentText",
            "getSpatialNavigationContainer",
            "focusableAreas",
            "spatialNavigationSearch",
            "pseudo",
            "computedStyleMap",
            "startViewTransition",
            "getClientRects",
            "getBoundingClientRect",
            "checkVisibility",
            "scrollIntoView",
            "scroll",
            "scroll",
            "scrollTo",
            "scrollTo",
            "scrollBy",
            "scrollBy",
            "requestFullscreen",
            "streamHTML",
            "streamAppendHTML",
            "streamPrependHTML",
            "streamHTMLUnsafe",
            "streamAppendHTMLUnsafe",
            "streamPrependHTMLUnsafe",
            "setHTML",
            "appendHTML",
            "prependHTML",
            "setHTMLUnsafe",
            "appendHTMLUnsafe",
            "prependHTMLUnsafe",
            "getHTML",
            "insertAdjacentHTML",
            "setPointerCapture",
            "releasePointerCapture",
            "hasPointerCapture",
            "requestPointerLock",
            "getRegionFlowRanges",
            "getBoxQuads",
            "convertQuadFromNode",
            "convertRectFromNode",
            "convertPointFromNode",
            "prepend",
            "append",
            "replaceChildren",
            "moveBefore",
            "querySelector",
            "querySelectorAll",
            "streamBeforeHTML",
            "streamAfterHTML",
            "streamReplaceWithHTML",
            "streamBeforeHTMLUnsafe",
            "streamAfterHTMLUnsafe",
            "streamReplaceWithHTMLUnsafe",
            "beforeHTML",
            "afterHTML",
            "replaceWithHTML",
            "beforeHTMLUnsafe",
            "afterHTMLUnsafe",
            "replaceWithHTMLUnsafe",
            "before",
            "after",
            "replaceWith",
            "remove",
            "ariaNotify",
            "animate",
            "getAnimations",
            "click",
            "attachInternals",
            "showPopover",
            "hidePopover",
            "togglePopover",
            "focus",
            "blur",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("HTMLMediaElement", implemented, .{
            .{ "error", "get_error", null },
            .{ "src", "get_src", "set_src" },
            .{ "srcObject", "get_srcObject", "set_srcObject" },
            .{ "currentSrc", "get_currentSrc", null },
            .{ "crossOrigin", "get_crossOrigin", "set_crossOrigin" },
            .{ "networkState", "get_networkState", null },
            .{ "preload", "get_preload", "set_preload" },
            .{ "buffered", "get_buffered", null },
            .{ "readyState", "get_readyState", null },
            .{ "seeking", "get_seeking", null },
            .{ "currentTime", "get_currentTime", "set_currentTime" },
            .{ "duration", "get_duration", null },
            .{ "paused", "get_paused", null },
            .{ "defaultPlaybackRate", "get_defaultPlaybackRate", "set_defaultPlaybackRate" },
            .{ "playbackRate", "get_playbackRate", "set_playbackRate" },
            .{ "preservesPitch", "get_preservesPitch", "set_preservesPitch" },
            .{ "played", "get_played", null },
            .{ "seekable", "get_seekable", null },
            .{ "ended", "get_ended", null },
            .{ "autoplay", "get_autoplay", "set_autoplay" },
            .{ "loop", "get_loop", "set_loop" },
            .{ "controls", "get_controls", "set_controls" },
            .{ "volume", "get_volume", "set_volume" },
            .{ "muted", "get_muted", "set_muted" },
            .{ "defaultMuted", "get_defaultMuted", "set_defaultMuted" },
            .{ "loading", "get_loading", "set_loading" },
            .{ "audioTracks", "get_audioTracks", null },
            .{ "videoTracks", "get_videoTracks", null },
            .{ "textTracks", "get_textTracks", null },
            .{ "sinkId", "get_sinkId", null },
            .{ "mediaKeys", "get_mediaKeys", null },
            .{ "onencrypted", "get_onencrypted", "set_onencrypted" },
            .{ "onwaitingforkey", "get_onwaitingforkey", "set_onwaitingforkey" },
            .{ "remote", "get_remote", null },
            .{ "disableRemotePlayback", "get_disableRemotePlayback", "set_disableRemotePlayback" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("HTMLMediaElement", implemented, .{});

        pub const has_constructor = false;

        /// [SecureContext] members - their own, their partial interface's or
        /// their mixin's: hidden in a realm that is not a secure context
        /// (WebIDL 3.3.13).
        pub const secure_context_members = .{
            "sinkId",
            "mediaKeys",
            "setSinkId",
            "setMediaKeys",
        };
        /// Member-level [Exposed] overrides; unlisted members inherit the interface.
        pub const exposed_members = .{
            .{ "mediaKeys", .{"Window"} },
            .{ "onencrypted", .{"Window"} },
            .{ "onwaitingforkey", .{"Window"} },
            .{ "setMediaKeys", .{"Window"} },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_audioTracks: ?*runtime.Instance = null,
            cached_videoTracks: ?*runtime.Instance = null,
            cached_textTracks: ?*runtime.Instance = null,
            cached_remote: ?*runtime.Instance = null,
            _internal: ?*HTMLMediaElementImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const unsigned short NETWORK_EMPTY = 0;
    pub fn get_NETWORK_EMPTY() u16 {
        return 0;
    }

    /// WebIDL constant: const unsigned short NETWORK_IDLE = 1;
    pub fn get_NETWORK_IDLE() u16 {
        return 1;
    }

    /// WebIDL constant: const unsigned short NETWORK_LOADING = 2;
    pub fn get_NETWORK_LOADING() u16 {
        return 2;
    }

    /// WebIDL constant: const unsigned short NETWORK_NO_SOURCE = 3;
    pub fn get_NETWORK_NO_SOURCE() u16 {
        return 3;
    }

    /// WebIDL constant: const unsigned short HAVE_NOTHING = 0;
    pub fn get_HAVE_NOTHING() u16 {
        return 0;
    }

    /// WebIDL constant: const unsigned short HAVE_METADATA = 1;
    pub fn get_HAVE_METADATA() u16 {
        return 1;
    }

    /// WebIDL constant: const unsigned short HAVE_CURRENT_DATA = 2;
    pub fn get_HAVE_CURRENT_DATA() u16 {
        return 2;
    }

    /// WebIDL constant: const unsigned short HAVE_FUTURE_DATA = 3;
    pub fn get_HAVE_FUTURE_DATA() u16 {
        return 3;
    }

    /// WebIDL constant: const unsigned short HAVE_ENOUGH_DATA = 4;
    pub fn get_HAVE_ENOUGH_DATA() u16 {
        return 4;
    }

    const delegates = .{
        .get_HAVE_CURRENT_DATA = &get_HAVE_CURRENT_DATA,
        .get_HAVE_ENOUGH_DATA = &get_HAVE_ENOUGH_DATA,
        .get_HAVE_FUTURE_DATA = &get_HAVE_FUTURE_DATA,
        .get_HAVE_METADATA = &get_HAVE_METADATA,
        .get_HAVE_NOTHING = &get_HAVE_NOTHING,
        .get_NETWORK_EMPTY = &get_NETWORK_EMPTY,
        .get_NETWORK_IDLE = &get_NETWORK_IDLE,
        .get_NETWORK_LOADING = &get_NETWORK_LOADING,
        .get_NETWORK_NO_SOURCE = &get_NETWORK_NO_SOURCE,
        .get_audioTracks = if (implemented.get_audioTracks) &get_audioTracks else null,
        .get_autoplay = if (implemented.get_autoplay) &get_autoplay else null,
        .get_buffered = if (implemented.get_buffered) &get_buffered else null,
        .get_controls = if (implemented.get_controls) &get_controls else null,
        .get_crossOrigin = if (implemented.get_crossOrigin) &get_crossOrigin else null,
        .get_currentSrc = if (implemented.get_currentSrc) &get_currentSrc else null,
        .get_currentTime = if (implemented.get_currentTime) &get_currentTime else null,
        .get_defaultMuted = if (implemented.get_defaultMuted) &get_defaultMuted else null,
        .get_defaultPlaybackRate = if (implemented.get_defaultPlaybackRate) &get_defaultPlaybackRate else null,
        .get_disableRemotePlayback = if (implemented.get_disableRemotePlayback) &get_disableRemotePlayback else null,
        .get_duration = if (implemented.get_duration) &get_duration else null,
        .get_ended = if (implemented.get_ended) &get_ended else null,
        .get_error = if (implemented.get_error) &get_error else null,
        .get_loading = if (implemented.get_loading) &get_loading else null,
        .get_loop = if (implemented.get_loop) &get_loop else null,
        .get_mediaKeys = if (implemented.get_mediaKeys) &get_mediaKeys else null,
        .get_muted = if (implemented.get_muted) &get_muted else null,
        .get_networkState = if (implemented.get_networkState) &get_networkState else null,
        .get_onencrypted = if (implemented.get_onencrypted) &get_onencrypted else null,
        .get_onwaitingforkey = if (implemented.get_onwaitingforkey) &get_onwaitingforkey else null,
        .get_paused = if (implemented.get_paused) &get_paused else null,
        .get_playbackRate = if (implemented.get_playbackRate) &get_playbackRate else null,
        .get_played = if (implemented.get_played) &get_played else null,
        .get_preload = if (implemented.get_preload) &get_preload else null,
        .get_preservesPitch = if (implemented.get_preservesPitch) &get_preservesPitch else null,
        .get_readyState = if (implemented.get_readyState) &get_readyState else null,
        .get_remote = if (implemented.get_remote) &get_remote else null,
        .get_seekable = if (implemented.get_seekable) &get_seekable else null,
        .get_seeking = if (implemented.get_seeking) &get_seeking else null,
        .get_sinkId = if (implemented.get_sinkId) &get_sinkId else null,
        .get_src = if (implemented.get_src) &get_src else null,
        .get_srcObject = if (implemented.get_srcObject) &get_srcObject else null,
        .get_textTracks = if (implemented.get_textTracks) &get_textTracks else null,
        .get_videoTracks = if (implemented.get_videoTracks) &get_videoTracks else null,
        .get_volume = if (implemented.get_volume) &get_volume else null,

        .set_autoplay = if (implemented.set_autoplay) &set_autoplay else null,
        .set_controls = if (implemented.set_controls) &set_controls else null,
        .set_crossOrigin = if (implemented.set_crossOrigin) &set_crossOrigin else null,
        .set_currentTime = if (implemented.set_currentTime) &set_currentTime else null,
        .set_defaultMuted = if (implemented.set_defaultMuted) &set_defaultMuted else null,
        .set_defaultPlaybackRate = if (implemented.set_defaultPlaybackRate) &set_defaultPlaybackRate else null,
        .set_disableRemotePlayback = if (implemented.set_disableRemotePlayback) &set_disableRemotePlayback else null,
        .set_loading = if (implemented.set_loading) &set_loading else null,
        .set_loop = if (implemented.set_loop) &set_loop else null,
        .set_muted = if (implemented.set_muted) &set_muted else null,
        .set_onencrypted = if (implemented.set_onencrypted) &set_onencrypted else null,
        .set_onwaitingforkey = if (implemented.set_onwaitingforkey) &set_onwaitingforkey else null,
        .set_playbackRate = if (implemented.set_playbackRate) &set_playbackRate else null,
        .set_preload = if (implemented.set_preload) &set_preload else null,
        .set_preservesPitch = if (implemented.set_preservesPitch) &set_preservesPitch else null,
        .set_src = if (implemented.set_src) &set_src else null,
        .set_srcObject = if (implemented.set_srcObject) &set_srcObject else null,
        .set_volume = if (implemented.set_volume) &set_volume else null,

        .call_addTextTrack = if (implemented.call_addTextTrack) &call_addTextTrack else null,
        .call_canPlayType = if (implemented.call_canPlayType) &call_canPlayType else null,
        .call_captureStream = if (implemented.call_captureStream) &call_captureStream else null,
        .call_fastSeek = if (implemented.call_fastSeek) &call_fastSeek else null,
        .call_getStartDate = if (implemented.call_getStartDate) &call_getStartDate else null,
        .call_load = if (implemented.call_load) &call_load else null,
        .call_pause = if (implemented.call_pause) &call_pause else null,
        .call_play = if (implemented.call_play) &call_play else null,
        .call_setMediaKeys = if (implemented.call_setMediaKeys) &call_setMediaKeys else null,
        .call_setSinkId = if (implemented.call_setSinkId) &call_setSinkId else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("HTMLMediaElement has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(HTMLMediaElementImpl, "init") and @hasDecl(HTMLMediaElementImpl, "initOwn")) @compileError("HTMLMediaElementImpl defines both init and initOwn");
        if (comptime @hasDecl(HTMLMediaElementImpl, "init")) return HTMLMediaElementImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(HTMLMediaElementImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try HTMLMediaElementImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(HTMLMediaElementImpl, "init")) return false;
        if (comptime @hasDecl(HTMLMediaElementImpl, "construction_args")) {
            inline for (HTMLMediaElementImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(HTMLMediaElementImpl, "deinit") and @hasDecl(HTMLMediaElementImpl, "deinitOwn")) @compileError("HTMLMediaElementImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(HTMLMediaElementImpl, "deinit")) return HTMLMediaElementImpl.deinit(instance);
        if (comptime @hasDecl(HTMLMediaElementImpl, "deinitOwn")) HTMLMediaElementImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "HTMLMediaElement")) {
            if (comptime @hasDecl(impls.HTMLMediaElement, "installHooks")) impls.HTMLMediaElement.installHooks();
        }
    }

    pub fn get_error(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_error) @compileError("HTMLMediaElementImpl declares no get_error: HTMLMediaElement.error is not implemented");
        return try HTMLMediaElementImpl.get_error(instance);
    }

    const reflection = @import("dom").reflection;

    /// Extended attributes: [CEReactions], [ReflectURL]
    pub fn get_src(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime @hasDecl(HTMLMediaElementImpl, "get_src")) return try HTMLMediaElementImpl.get_src(instance);
        return try reflection.get(runtime.USVString, instance, .{ .name = "src", .url = true });
    }

    /// Extended attributes: [CEReactions], [ReflectURL]
    pub fn set_src(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLMediaElementImpl, "set_src")) return try HTMLMediaElementImpl.set_src(instance, value);
        try reflection.set(runtime.USVString, instance, .{ .name = "src", .url = true }, value);
    }

    pub fn get_srcObject(instance: *runtime.Instance) anyerror!?MediaProvider {
        if (comptime !implemented.get_srcObject) @compileError("HTMLMediaElementImpl declares no get_srcObject: HTMLMediaElement.srcObject is not implemented");
        return try HTMLMediaElementImpl.get_srcObject(instance);
    }

    pub fn set_srcObject(instance: *runtime.Instance, value: ?MediaProvider) anyerror!void {
        if (comptime !implemented.set_srcObject) @compileError("HTMLMediaElementImpl declares no set_srcObject: HTMLMediaElement.srcObject is not implemented");
        try HTMLMediaElementImpl.set_srcObject(instance, value);
    }

    pub fn get_currentSrc(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_currentSrc) @compileError("HTMLMediaElementImpl declares no get_currentSrc: HTMLMediaElement.currentSrc is not implemented");
        return try HTMLMediaElementImpl.get_currentSrc(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_crossOrigin(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_crossOrigin) @compileError("HTMLMediaElementImpl declares no get_crossOrigin: HTMLMediaElement.crossOrigin is not implemented");
        return try HTMLMediaElementImpl.get_crossOrigin(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_crossOrigin(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_crossOrigin) @compileError("HTMLMediaElementImpl declares no set_crossOrigin: HTMLMediaElement.crossOrigin is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLMediaElementImpl.set_crossOrigin(instance, value);
    }

    pub fn get_networkState(instance: *runtime.Instance) anyerror!u16 {
        if (comptime !implemented.get_networkState) @compileError("HTMLMediaElementImpl declares no get_networkState: HTMLMediaElement.networkState is not implemented");
        return try HTMLMediaElementImpl.get_networkState(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_preload(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_preload) @compileError("HTMLMediaElementImpl declares no get_preload: HTMLMediaElement.preload is not implemented");
        return try HTMLMediaElementImpl.get_preload(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_preload(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_preload) @compileError("HTMLMediaElementImpl declares no set_preload: HTMLMediaElement.preload is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLMediaElementImpl.set_preload(instance, value);
    }

    pub fn get_buffered(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_buffered) @compileError("HTMLMediaElementImpl declares no get_buffered: HTMLMediaElement.buffered is not implemented");
        return try HTMLMediaElementImpl.get_buffered(instance);
    }

    pub fn get_readyState(instance: *runtime.Instance) anyerror!u16 {
        if (comptime !implemented.get_readyState) @compileError("HTMLMediaElementImpl declares no get_readyState: HTMLMediaElement.readyState is not implemented");
        return try HTMLMediaElementImpl.get_readyState(instance);
    }

    pub fn get_seeking(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_seeking) @compileError("HTMLMediaElementImpl declares no get_seeking: HTMLMediaElement.seeking is not implemented");
        return try HTMLMediaElementImpl.get_seeking(instance);
    }

    pub fn get_currentTime(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_currentTime) @compileError("HTMLMediaElementImpl declares no get_currentTime: HTMLMediaElement.currentTime is not implemented");
        return try HTMLMediaElementImpl.get_currentTime(instance);
    }

    pub fn set_currentTime(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_currentTime) @compileError("HTMLMediaElementImpl declares no set_currentTime: HTMLMediaElement.currentTime is not implemented");
        try HTMLMediaElementImpl.set_currentTime(instance, value);
    }

    pub fn get_duration(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_duration) @compileError("HTMLMediaElementImpl declares no get_duration: HTMLMediaElement.duration is not implemented");
        return try HTMLMediaElementImpl.get_duration(instance);
    }

    pub fn get_paused(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_paused) @compileError("HTMLMediaElementImpl declares no get_paused: HTMLMediaElement.paused is not implemented");
        return try HTMLMediaElementImpl.get_paused(instance);
    }

    pub fn get_defaultPlaybackRate(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_defaultPlaybackRate) @compileError("HTMLMediaElementImpl declares no get_defaultPlaybackRate: HTMLMediaElement.defaultPlaybackRate is not implemented");
        return try HTMLMediaElementImpl.get_defaultPlaybackRate(instance);
    }

    pub fn set_defaultPlaybackRate(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_defaultPlaybackRate) @compileError("HTMLMediaElementImpl declares no set_defaultPlaybackRate: HTMLMediaElement.defaultPlaybackRate is not implemented");
        try HTMLMediaElementImpl.set_defaultPlaybackRate(instance, value);
    }

    pub fn get_playbackRate(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_playbackRate) @compileError("HTMLMediaElementImpl declares no get_playbackRate: HTMLMediaElement.playbackRate is not implemented");
        return try HTMLMediaElementImpl.get_playbackRate(instance);
    }

    pub fn set_playbackRate(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_playbackRate) @compileError("HTMLMediaElementImpl declares no set_playbackRate: HTMLMediaElement.playbackRate is not implemented");
        try HTMLMediaElementImpl.set_playbackRate(instance, value);
    }

    pub fn get_preservesPitch(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_preservesPitch) @compileError("HTMLMediaElementImpl declares no get_preservesPitch: HTMLMediaElement.preservesPitch is not implemented");
        return try HTMLMediaElementImpl.get_preservesPitch(instance);
    }

    pub fn set_preservesPitch(instance: *runtime.Instance, value: bool) anyerror!void {
        if (comptime !implemented.set_preservesPitch) @compileError("HTMLMediaElementImpl declares no set_preservesPitch: HTMLMediaElement.preservesPitch is not implemented");
        try HTMLMediaElementImpl.set_preservesPitch(instance, value);
    }

    pub fn get_played(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_played) @compileError("HTMLMediaElementImpl declares no get_played: HTMLMediaElement.played is not implemented");
        return try HTMLMediaElementImpl.get_played(instance);
    }

    pub fn get_seekable(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_seekable) @compileError("HTMLMediaElementImpl declares no get_seekable: HTMLMediaElement.seekable is not implemented");
        return try HTMLMediaElementImpl.get_seekable(instance);
    }

    pub fn get_ended(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_ended) @compileError("HTMLMediaElementImpl declares no get_ended: HTMLMediaElement.ended is not implemented");
        return try HTMLMediaElementImpl.get_ended(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_autoplay(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLMediaElementImpl, "get_autoplay")) return try HTMLMediaElementImpl.get_autoplay(instance);
        return try reflection.get(bool, instance, .{ .name = "autoplay" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_autoplay(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLMediaElementImpl, "set_autoplay")) return try HTMLMediaElementImpl.set_autoplay(instance, value);
        try reflection.set(bool, instance, .{ .name = "autoplay" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_loop(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLMediaElementImpl, "get_loop")) return try HTMLMediaElementImpl.get_loop(instance);
        return try reflection.get(bool, instance, .{ .name = "loop" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_loop(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLMediaElementImpl, "set_loop")) return try HTMLMediaElementImpl.set_loop(instance, value);
        try reflection.set(bool, instance, .{ .name = "loop" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_controls(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLMediaElementImpl, "get_controls")) return try HTMLMediaElementImpl.get_controls(instance);
        return try reflection.get(bool, instance, .{ .name = "controls" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_controls(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLMediaElementImpl, "set_controls")) return try HTMLMediaElementImpl.set_controls(instance, value);
        try reflection.set(bool, instance, .{ .name = "controls" }, value);
    }

    pub fn get_volume(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_volume) @compileError("HTMLMediaElementImpl declares no get_volume: HTMLMediaElement.volume is not implemented");
        return try HTMLMediaElementImpl.get_volume(instance);
    }

    pub fn set_volume(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_volume) @compileError("HTMLMediaElementImpl declares no set_volume: HTMLMediaElement.volume is not implemented");
        try HTMLMediaElementImpl.set_volume(instance, value);
    }

    pub fn get_muted(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_muted) @compileError("HTMLMediaElementImpl declares no get_muted: HTMLMediaElement.muted is not implemented");
        return try HTMLMediaElementImpl.get_muted(instance);
    }

    pub fn set_muted(instance: *runtime.Instance, value: bool) anyerror!void {
        if (comptime !implemented.set_muted) @compileError("HTMLMediaElementImpl declares no set_muted: HTMLMediaElement.muted is not implemented");
        try HTMLMediaElementImpl.set_muted(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="muted"]
    pub fn get_defaultMuted(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLMediaElementImpl, "get_defaultMuted")) return try HTMLMediaElementImpl.get_defaultMuted(instance);
        return try reflection.get(bool, instance, .{ .name = "muted" });
    }

    /// Extended attributes: [CEReactions], [Reflect="muted"]
    pub fn set_defaultMuted(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLMediaElementImpl, "set_defaultMuted")) return try HTMLMediaElementImpl.set_defaultMuted(instance, value);
        try reflection.set(bool, instance, .{ .name = "muted" }, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_loading(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_loading) @compileError("HTMLMediaElementImpl declares no get_loading: HTMLMediaElement.loading is not implemented");
        return try HTMLMediaElementImpl.get_loading(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_loading(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_loading) @compileError("HTMLMediaElementImpl declares no set_loading: HTMLMediaElement.loading is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLMediaElementImpl.set_loading(instance, value);
    }

    /// Extended attributes: [SameObject]
    pub fn get_audioTracks(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_audioTracks) @compileError("HTMLMediaElementImpl declares no get_audioTracks: HTMLMediaElement.audioTracks is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_audioTracks) |cached| {
            return cached;
        }
        const value = try HTMLMediaElementImpl.get_audioTracks(instance);
        try @import("dom").same_object_cache.made(instance, value, "audioTracks", .impl_keeps);
        state.own.cached_audioTracks = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_videoTracks(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_videoTracks) @compileError("HTMLMediaElementImpl declares no get_videoTracks: HTMLMediaElement.videoTracks is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_videoTracks) |cached| {
            return cached;
        }
        const value = try HTMLMediaElementImpl.get_videoTracks(instance);
        try @import("dom").same_object_cache.made(instance, value, "videoTracks", .impl_keeps);
        state.own.cached_videoTracks = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_textTracks(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_textTracks) @compileError("HTMLMediaElementImpl declares no get_textTracks: HTMLMediaElement.textTracks is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_textTracks) |cached| {
            return cached;
        }
        const value = try HTMLMediaElementImpl.get_textTracks(instance);
        try @import("dom").same_object_cache.made(instance, value, "textTracks", .impl_keeps);
        state.own.cached_textTracks = value;
        return value;
    }

    /// Extended attributes: [SecureContext]
    pub fn get_sinkId(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_sinkId) @compileError("HTMLMediaElementImpl declares no get_sinkId: HTMLMediaElement.sinkId is not implemented");
        return try HTMLMediaElementImpl.get_sinkId(instance);
    }

    /// Extended attributes: [SecureContext], [Exposed=Window]
    pub fn get_mediaKeys(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_mediaKeys) @compileError("HTMLMediaElementImpl declares no get_mediaKeys: HTMLMediaElement.mediaKeys is not implemented");
        return try HTMLMediaElementImpl.get_mediaKeys(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    /// Extended attributes: [Exposed=Window]
    pub fn get_onencrypted(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(HTMLMediaElementImpl, "get_onencrypted")) return try HTMLMediaElementImpl.get_onencrypted(instance);
        return event_handlers.value(EventHandler, instance, "onencrypted");
    }

    /// Extended attributes: [Exposed=Window]
    pub fn set_onencrypted(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(HTMLMediaElementImpl, "set_onencrypted")) return try HTMLMediaElementImpl.set_onencrypted(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onencrypted", value);
    }

    /// Extended attributes: [Exposed=Window]
    pub fn get_onwaitingforkey(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(HTMLMediaElementImpl, "get_onwaitingforkey")) return try HTMLMediaElementImpl.get_onwaitingforkey(instance);
        return event_handlers.value(EventHandler, instance, "onwaitingforkey");
    }

    /// Extended attributes: [Exposed=Window]
    pub fn set_onwaitingforkey(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(HTMLMediaElementImpl, "set_onwaitingforkey")) return try HTMLMediaElementImpl.set_onwaitingforkey(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onwaitingforkey", value);
    }

    /// Extended attributes: [SameObject]
    pub fn get_remote(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_remote) @compileError("HTMLMediaElementImpl declares no get_remote: HTMLMediaElement.remote is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_remote) |cached| {
            return cached;
        }
        const value = try HTMLMediaElementImpl.get_remote(instance);
        try @import("dom").same_object_cache.made(instance, value, "remote", .impl_keeps);
        state.own.cached_remote = value;
        return value;
    }

    /// Extended attributes: [CEReactions]
    pub fn get_disableRemotePlayback(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_disableRemotePlayback) @compileError("HTMLMediaElementImpl declares no get_disableRemotePlayback: HTMLMediaElement.disableRemotePlayback is not implemented");
        return try HTMLMediaElementImpl.get_disableRemotePlayback(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_disableRemotePlayback(instance: *runtime.Instance, value: bool) anyerror!void {
        if (comptime !implemented.set_disableRemotePlayback) @compileError("HTMLMediaElementImpl declares no set_disableRemotePlayback: HTMLMediaElement.disableRemotePlayback is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLMediaElementImpl.set_disableRemotePlayback(instance, value);
    }

    pub fn call_canPlayType(instance: *runtime.Instance, @"type": runtime.DOMString) anyerror!CanPlayTypeResult {
        if (comptime !implemented.call_canPlayType) @compileError("HTMLMediaElementImpl declares no call_canPlayType: HTMLMediaElement.canPlayType is not implemented");

        return try HTMLMediaElementImpl.call_canPlayType(instance, @"type");
    }

    pub fn call_fastSeek(instance: *runtime.Instance, time: f64) anyerror!void {
        if (comptime !implemented.call_fastSeek) @compileError("HTMLMediaElementImpl declares no call_fastSeek: HTMLMediaElement.fastSeek is not implemented");

        return try HTMLMediaElementImpl.call_fastSeek(instance, time);
    }

    pub fn call_pause(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_pause) @compileError("HTMLMediaElementImpl declares no call_pause: HTMLMediaElement.pause is not implemented");
        return try HTMLMediaElementImpl.call_pause(instance);
    }

    pub fn call_captureStream(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_captureStream) @compileError("HTMLMediaElementImpl declares no call_captureStream: HTMLMediaElement.captureStream is not implemented");
        return try HTMLMediaElementImpl.call_captureStream(instance);
    }

    pub fn call_play(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_play) @compileError("HTMLMediaElementImpl declares no call_play: HTMLMediaElement.play is not implemented");
        return try HTMLMediaElementImpl.call_play(instance);
    }

    pub fn call_addTextTrack(instance: *runtime.Instance, kind: TextTrackKind, label: webidl.Opt(runtime.DOMString), language: webidl.Opt(runtime.DOMString)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_addTextTrack) @compileError("HTMLMediaElementImpl declares no call_addTextTrack: HTMLMediaElement.addTextTrack is not implemented");

        return try HTMLMediaElementImpl.call_addTextTrack(instance, kind, label, language);
    }

    pub fn call_getStartDate(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getStartDate) @compileError("HTMLMediaElementImpl declares no call_getStartDate: HTMLMediaElement.getStartDate is not implemented");
        return try HTMLMediaElementImpl.call_getStartDate(instance);
    }

    /// Extended attributes: [SecureContext]
    pub fn call_setSinkId(instance: *runtime.Instance, sinkId: runtime.DOMString) anyerror!runtime.JSValue {
        if (comptime !implemented.call_setSinkId) @compileError("HTMLMediaElementImpl declares no call_setSinkId: HTMLMediaElement.setSinkId is not implemented");

        return try HTMLMediaElementImpl.call_setSinkId(instance, sinkId);
    }

    /// Extended attributes: [SecureContext], [Exposed=Window]
    pub fn call_setMediaKeys(instance: *runtime.Instance, mediaKeys: ?*runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_setMediaKeys) @compileError("HTMLMediaElementImpl declares no call_setMediaKeys: HTMLMediaElement.setMediaKeys is not implemented");

        return try HTMLMediaElementImpl.call_setMediaKeys(instance, mediaKeys);
    }

    pub fn call_load(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_load) @compileError("HTMLMediaElementImpl declares no call_load: HTMLMediaElement.load is not implemented");
        return try HTMLMediaElementImpl.call_load(instance);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onencrypted", "set_onwaitingforkey" };

    /// WebIDL `double` and `float` (not `unrestricted`): the values NaN and
    /// the infinities throw a TypeError for (bit i = argument i; an attribute
    /// setter's value is bit 0).
    pub const restricted_floats = .{
        .{ "set_currentTime", 0b1 },
        .{ "set_defaultPlaybackRate", 0b1 },
        .{ "set_playbackRate", 0b1 },
        .{ "set_volume", 0b1 },
        .{ "call_fastSeek", 0b1 },
    };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_setMediaKeys", 0, "MediaKeys" },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_play",
        "call_setSinkId",
        "call_setMediaKeys",
    };

    /// HTML [CEReactions]: the functions that run a custom element reactions
    /// bracket - the binding dispatches each in a catch scope, where
    /// engine.withPendingExceptionSetAside sets aside what the member leaves
    /// pending.
    pub const ce_reactions = .{
        "set_src",
        "set_crossOrigin",
        "set_preload",
        "set_autoplay",
        "set_loop",
        "set_controls",
        "set_defaultMuted",
        "set_loading",
        "set_disableRemotePlayback",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_error = @hasDecl(HTMLMediaElementImpl, "get_error"),
        .get_src = true,
        .set_src = true,
        .get_srcObject = @hasDecl(HTMLMediaElementImpl, "get_srcObject"),
        .set_srcObject = @hasDecl(HTMLMediaElementImpl, "set_srcObject"),
        .get_currentSrc = @hasDecl(HTMLMediaElementImpl, "get_currentSrc"),
        .get_crossOrigin = @hasDecl(HTMLMediaElementImpl, "get_crossOrigin"),
        .set_crossOrigin = @hasDecl(HTMLMediaElementImpl, "set_crossOrigin"),
        .get_networkState = @hasDecl(HTMLMediaElementImpl, "get_networkState"),
        .get_preload = @hasDecl(HTMLMediaElementImpl, "get_preload"),
        .set_preload = @hasDecl(HTMLMediaElementImpl, "set_preload"),
        .get_buffered = @hasDecl(HTMLMediaElementImpl, "get_buffered"),
        .get_readyState = @hasDecl(HTMLMediaElementImpl, "get_readyState"),
        .get_seeking = @hasDecl(HTMLMediaElementImpl, "get_seeking"),
        .get_currentTime = @hasDecl(HTMLMediaElementImpl, "get_currentTime"),
        .set_currentTime = @hasDecl(HTMLMediaElementImpl, "set_currentTime"),
        .get_duration = @hasDecl(HTMLMediaElementImpl, "get_duration"),
        .get_paused = @hasDecl(HTMLMediaElementImpl, "get_paused"),
        .get_defaultPlaybackRate = @hasDecl(HTMLMediaElementImpl, "get_defaultPlaybackRate"),
        .set_defaultPlaybackRate = @hasDecl(HTMLMediaElementImpl, "set_defaultPlaybackRate"),
        .get_playbackRate = @hasDecl(HTMLMediaElementImpl, "get_playbackRate"),
        .set_playbackRate = @hasDecl(HTMLMediaElementImpl, "set_playbackRate"),
        .get_preservesPitch = @hasDecl(HTMLMediaElementImpl, "get_preservesPitch"),
        .set_preservesPitch = @hasDecl(HTMLMediaElementImpl, "set_preservesPitch"),
        .get_played = @hasDecl(HTMLMediaElementImpl, "get_played"),
        .get_seekable = @hasDecl(HTMLMediaElementImpl, "get_seekable"),
        .get_ended = @hasDecl(HTMLMediaElementImpl, "get_ended"),
        .get_autoplay = true,
        .set_autoplay = true,
        .get_loop = true,
        .set_loop = true,
        .get_controls = true,
        .set_controls = true,
        .get_volume = @hasDecl(HTMLMediaElementImpl, "get_volume"),
        .set_volume = @hasDecl(HTMLMediaElementImpl, "set_volume"),
        .get_muted = @hasDecl(HTMLMediaElementImpl, "get_muted"),
        .set_muted = @hasDecl(HTMLMediaElementImpl, "set_muted"),
        .get_defaultMuted = true,
        .set_defaultMuted = true,
        .get_loading = @hasDecl(HTMLMediaElementImpl, "get_loading"),
        .set_loading = @hasDecl(HTMLMediaElementImpl, "set_loading"),
        .get_audioTracks = false, // HTMLMediaElementImpl.get_audioTracks is a NotImplemented stub
        .get_videoTracks = false, // HTMLMediaElementImpl.get_videoTracks is a NotImplemented stub
        .get_textTracks = @hasDecl(HTMLMediaElementImpl, "get_textTracks"),
        .get_sinkId = false, // HTMLMediaElementImpl.get_sinkId is a NotImplemented stub
        .get_mediaKeys = @hasDecl(HTMLMediaElementImpl, "get_mediaKeys"),
        .get_onencrypted = true,
        .set_onencrypted = true,
        .get_onwaitingforkey = true,
        .set_onwaitingforkey = true,
        .get_remote = false, // HTMLMediaElementImpl.get_remote is a NotImplemented stub
        .get_disableRemotePlayback = false, // HTMLMediaElementImpl.get_disableRemotePlayback is a NotImplemented stub
        .set_disableRemotePlayback = false, // HTMLMediaElementImpl.set_disableRemotePlayback is a NotImplemented stub
        .call_canPlayType = @hasDecl(HTMLMediaElementImpl, "call_canPlayType"),
        .call_fastSeek = @hasDecl(HTMLMediaElementImpl, "call_fastSeek"),
        .call_pause = @hasDecl(HTMLMediaElementImpl, "call_pause"),
        .call_captureStream = false, // HTMLMediaElementImpl.call_captureStream is a NotImplemented stub
        .call_play = @hasDecl(HTMLMediaElementImpl, "call_play"),
        .call_addTextTrack = @hasDecl(HTMLMediaElementImpl, "call_addTextTrack"),
        .call_getStartDate = false, // HTMLMediaElementImpl.call_getStartDate is a NotImplemented stub
        .call_setSinkId = false, // HTMLMediaElementImpl.call_setSinkId is a NotImplemented stub
        .call_setMediaKeys = false, // HTMLMediaElementImpl.call_setMediaKeys is a NotImplemented stub
        .call_load = @hasDecl(HTMLMediaElementImpl, "call_load"),
    };
};
