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

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties
        pub const properties = .{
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
        };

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

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods
        pub const methods = .{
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
        };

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
            "appendHTML",
            "prependHTML",
            "streamHTML",
            "streamAppendHTML",
            "streamPrependHTML",
            "appendHTMLUnsafe",
            "prependHTMLUnsafe",
            "streamHTMLUnsafe",
            "streamAppendHTMLUnsafe",
            "streamPrependHTMLUnsafe",
            "setHTML",
            "setHTMLUnsafe",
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
            "beforeHTML",
            "afterHTML",
            "replaceWithHTML",
            "streamBeforeHTML",
            "streamAfterHTML",
            "streamReplaceWithHTML",
            "beforeHTMLUnsafe",
            "afterHTMLUnsafe",
            "replaceWithHTMLUnsafe",
            "streamBeforeHTMLUnsafe",
            "streamAfterHTMLUnsafe",
            "streamReplaceWithHTMLUnsafe",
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
        pub const eager_properties = .{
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
        };

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = .{};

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
        .get_audioTracks = &get_audioTracks,
        .get_autoplay = &get_autoplay,
        .get_buffered = &get_buffered,
        .get_controls = &get_controls,
        .get_crossOrigin = &get_crossOrigin,
        .get_currentSrc = &get_currentSrc,
        .get_currentTime = &get_currentTime,
        .get_defaultMuted = &get_defaultMuted,
        .get_defaultPlaybackRate = &get_defaultPlaybackRate,
        .get_disableRemotePlayback = &get_disableRemotePlayback,
        .get_duration = &get_duration,
        .get_ended = &get_ended,
        .get_error = &get_error,
        .get_loading = &get_loading,
        .get_loop = &get_loop,
        .get_mediaKeys = &get_mediaKeys,
        .get_muted = &get_muted,
        .get_networkState = &get_networkState,
        .get_onencrypted = &get_onencrypted,
        .get_onwaitingforkey = &get_onwaitingforkey,
        .get_paused = &get_paused,
        .get_playbackRate = &get_playbackRate,
        .get_played = &get_played,
        .get_preload = &get_preload,
        .get_preservesPitch = &get_preservesPitch,
        .get_readyState = &get_readyState,
        .get_remote = &get_remote,
        .get_seekable = &get_seekable,
        .get_seeking = &get_seeking,
        .get_sinkId = &get_sinkId,
        .get_src = &get_src,
        .get_srcObject = &get_srcObject,
        .get_textTracks = &get_textTracks,
        .get_videoTracks = &get_videoTracks,
        .get_volume = &get_volume,

        .set_autoplay = &set_autoplay,
        .set_controls = &set_controls,
        .set_crossOrigin = &set_crossOrigin,
        .set_currentTime = &set_currentTime,
        .set_defaultMuted = &set_defaultMuted,
        .set_defaultPlaybackRate = &set_defaultPlaybackRate,
        .set_disableRemotePlayback = &set_disableRemotePlayback,
        .set_loading = &set_loading,
        .set_loop = &set_loop,
        .set_muted = &set_muted,
        .set_onencrypted = &set_onencrypted,
        .set_onwaitingforkey = &set_onwaitingforkey,
        .set_playbackRate = &set_playbackRate,
        .set_preload = &set_preload,
        .set_preservesPitch = &set_preservesPitch,
        .set_src = &set_src,
        .set_srcObject = &set_srcObject,
        .set_volume = &set_volume,

        .call_addTextTrack = &call_addTextTrack,
        .call_canPlayType = &call_canPlayType,
        .call_captureStream = &call_captureStream,
        .call_fastSeek = &call_fastSeek,
        .call_getStartDate = &call_getStartDate,
        .call_load = &call_load,
        .call_pause = &call_pause,
        .call_play = &call_play,
        .call_setMediaKeys = &call_setMediaKeys,
        .call_setSinkId = &call_setSinkId,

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
        return try HTMLMediaElementImpl.get_srcObject(instance);
    }

    pub fn set_srcObject(instance: *runtime.Instance, value: ?MediaProvider) anyerror!void {
        try HTMLMediaElementImpl.set_srcObject(instance, value);
    }

    pub fn get_currentSrc(instance: *runtime.Instance) anyerror!runtime.USVString {
        return try HTMLMediaElementImpl.get_currentSrc(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_crossOrigin(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        return try HTMLMediaElementImpl.get_crossOrigin(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_crossOrigin(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLMediaElementImpl.set_crossOrigin(instance, value);
    }

    pub fn get_networkState(instance: *runtime.Instance) anyerror!u16 {
        return try HTMLMediaElementImpl.get_networkState(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_preload(instance: *runtime.Instance) anyerror!runtime.DOMString {
        return try HTMLMediaElementImpl.get_preload(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_preload(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLMediaElementImpl.set_preload(instance, value);
    }

    pub fn get_buffered(instance: *runtime.Instance) anyerror!*runtime.Instance {
        return try HTMLMediaElementImpl.get_buffered(instance);
    }

    pub fn get_readyState(instance: *runtime.Instance) anyerror!u16 {
        return try HTMLMediaElementImpl.get_readyState(instance);
    }

    pub fn get_seeking(instance: *runtime.Instance) anyerror!bool {
        return try HTMLMediaElementImpl.get_seeking(instance);
    }

    pub fn get_currentTime(instance: *runtime.Instance) anyerror!f64 {
        return try HTMLMediaElementImpl.get_currentTime(instance);
    }

    pub fn set_currentTime(instance: *runtime.Instance, value: f64) anyerror!void {
        try HTMLMediaElementImpl.set_currentTime(instance, value);
    }

    pub fn get_duration(instance: *runtime.Instance) anyerror!f64 {
        return try HTMLMediaElementImpl.get_duration(instance);
    }

    pub fn get_paused(instance: *runtime.Instance) anyerror!bool {
        return try HTMLMediaElementImpl.get_paused(instance);
    }

    pub fn get_defaultPlaybackRate(instance: *runtime.Instance) anyerror!f64 {
        return try HTMLMediaElementImpl.get_defaultPlaybackRate(instance);
    }

    pub fn set_defaultPlaybackRate(instance: *runtime.Instance, value: f64) anyerror!void {
        try HTMLMediaElementImpl.set_defaultPlaybackRate(instance, value);
    }

    pub fn get_playbackRate(instance: *runtime.Instance) anyerror!f64 {
        return try HTMLMediaElementImpl.get_playbackRate(instance);
    }

    pub fn set_playbackRate(instance: *runtime.Instance, value: f64) anyerror!void {
        try HTMLMediaElementImpl.set_playbackRate(instance, value);
    }

    pub fn get_preservesPitch(instance: *runtime.Instance) anyerror!bool {
        return try HTMLMediaElementImpl.get_preservesPitch(instance);
    }

    pub fn set_preservesPitch(instance: *runtime.Instance, value: bool) anyerror!void {
        try HTMLMediaElementImpl.set_preservesPitch(instance, value);
    }

    pub fn get_played(instance: *runtime.Instance) anyerror!*runtime.Instance {
        return try HTMLMediaElementImpl.get_played(instance);
    }

    pub fn get_seekable(instance: *runtime.Instance) anyerror!*runtime.Instance {
        return try HTMLMediaElementImpl.get_seekable(instance);
    }

    pub fn get_ended(instance: *runtime.Instance) anyerror!bool {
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
        return try HTMLMediaElementImpl.get_volume(instance);
    }

    pub fn set_volume(instance: *runtime.Instance, value: f64) anyerror!void {
        try HTMLMediaElementImpl.set_volume(instance, value);
    }

    pub fn get_muted(instance: *runtime.Instance) anyerror!bool {
        return try HTMLMediaElementImpl.get_muted(instance);
    }

    pub fn set_muted(instance: *runtime.Instance, value: bool) anyerror!void {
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
        return try HTMLMediaElementImpl.get_loading(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_loading(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLMediaElementImpl.set_loading(instance, value);
    }

    /// Extended attributes: [SameObject]
    pub fn get_audioTracks(instance: *runtime.Instance) anyerror!*runtime.Instance {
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
        return try HTMLMediaElementImpl.get_sinkId(instance);
    }

    /// Extended attributes: [SecureContext], [Exposed=Window]
    pub fn get_mediaKeys(instance: *runtime.Instance) anyerror!?*runtime.Instance {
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
        return try HTMLMediaElementImpl.get_disableRemotePlayback(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_disableRemotePlayback(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLMediaElementImpl.set_disableRemotePlayback(instance, value);
    }

    pub fn call_canPlayType(instance: *runtime.Instance, @"type": runtime.DOMString) anyerror!CanPlayTypeResult {
        return try HTMLMediaElementImpl.call_canPlayType(instance, @"type");
    }

    pub fn call_fastSeek(instance: *runtime.Instance, time: f64) anyerror!void {
        return try HTMLMediaElementImpl.call_fastSeek(instance, time);
    }

    pub fn call_pause(instance: *runtime.Instance) anyerror!void {
        return try HTMLMediaElementImpl.call_pause(instance);
    }

    pub fn call_captureStream(instance: *runtime.Instance) anyerror!*runtime.Instance {
        return try HTMLMediaElementImpl.call_captureStream(instance);
    }

    pub fn call_play(instance: *runtime.Instance) anyerror!runtime.JSValue {
        return try HTMLMediaElementImpl.call_play(instance);
    }

    pub fn call_addTextTrack(instance: *runtime.Instance, kind: TextTrackKind, label: webidl.Opt(runtime.DOMString), language: webidl.Opt(runtime.DOMString)) anyerror!*runtime.Instance {
        return try HTMLMediaElementImpl.call_addTextTrack(instance, kind, label, language);
    }

    pub fn call_getStartDate(instance: *runtime.Instance) anyerror!runtime.JSValue {
        return try HTMLMediaElementImpl.call_getStartDate(instance);
    }

    /// Extended attributes: [SecureContext]
    pub fn call_setSinkId(instance: *runtime.Instance, sinkId: runtime.DOMString) anyerror!runtime.JSValue {
        return try HTMLMediaElementImpl.call_setSinkId(instance, sinkId);
    }

    /// Extended attributes: [SecureContext], [Exposed=Window]
    pub fn call_setMediaKeys(instance: *runtime.Instance, mediaKeys: ?*runtime.Instance) anyerror!runtime.JSValue {
        return try HTMLMediaElementImpl.call_setMediaKeys(instance, mediaKeys);
    }

    pub fn call_load(instance: *runtime.Instance) anyerror!void {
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
};
