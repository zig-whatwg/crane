//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const HTMLVideoElementImpl = @import("impls").HTMLVideoElement;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const HTMLMediaElement = @import("interfaces").HTMLMediaElement;
const DOMStringMap = @import("interfaces").DOMStringMap;
const CSSOMString = @import("typedefs").CSSOMString;
const HTMLCollection = @import("interfaces").HTMLCollection;
const TextTrackKind = @import("enums").TextTrackKind;
const ViewTransitionUpdateCallbackOrStartViewTransitionOptions = @import("typedefs").ViewTransitionUpdateCallbackOrStartViewTransitionOptions;
const GeometryNode = @import("typedefs").GeometryNode;
const NamedNodeMap = @import("interfaces").NamedNodeMap;
const DOMPointInit = @import("dictionaries").DOMPointInit;
const VideoFrameRequestCallback = @import("callbacks").VideoFrameRequestCallback;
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
const Node = @import("interfaces").Node;
const CustomElementRegistry = @import("interfaces").CustomElementRegistry;
const Range = @import("interfaces").Range;
const Animation = @import("interfaces").Animation;
const Event = @import("interfaces").Event;
const FocusOptions = @import("dictionaries").FocusOptions;
const MediaProvider = @import("typedefs").MediaProvider;
const TimeRanges = @import("interfaces").TimeRanges;
const CanPlayTypeResult = @import("enums").CanPlayTypeResult;
const TextTrackList = @import("interfaces").TextTrackList;
const TogglePopoverOptionsOrBoolean = @import("typedefs").TogglePopoverOptionsOrBoolean;
const TrustedTypeOrDOMString = @import("typedefs").TrustedTypeOrDOMString;
const DOMRectList = @import("interfaces").DOMRectList;
const DOMString = @import("typedefs").DOMString;
const Document = @import("interfaces").Document;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const GetHTMLOptions = @import("dictionaries").GetHTMLOptions;
const OnErrorEventHandler = @import("typedefs").OnErrorEventHandler;
const ScrollToOptions = @import("dictionaries").ScrollToOptions;
const DOMRectReadOnly = @import("interfaces").DOMRectReadOnly;
const DOMQuad = @import("interfaces").DOMQuad;
const HTMLSlotElement = @import("interfaces").HTMLSlotElement;
const SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions = @import("typedefs").SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions;
const ScrollResult = @import("dictionaries").ScrollResult;
const StylePropertyMapReadOnly = @import("interfaces").StylePropertyMapReadOnly;
const DOMTokenList = @import("interfaces").DOMTokenList;
const EditContext = @import("interfaces").EditContext;
const PictureInPictureWindow = @import("interfaces").PictureInPictureWindow;
const DOMRect = @import("interfaces").DOMRect;
const ElementInternals = @import("interfaces").ElementInternals;
const ViewTransition = @import("interfaces").ViewTransition;
const MediaStream = @import("interfaces").MediaStream;
const VideoTrackList = @import("interfaces").VideoTrackList;
const VideoPlaybackQuality = @import("interfaces").VideoPlaybackQuality;
const SpatialNavigationSearchOptions = @import("dictionaries").SpatialNavigationSearchOptions;
const EventHandler = @import("typedefs").EventHandler;
const GetAnimationsOptions = @import("dictionaries").GetAnimationsOptions;
const ConvertCoordinateOptions = @import("dictionaries").ConvertCoordinateOptions;
const UnrestrictedDoubleOrKeyframeAnimationOptions = @import("typedefs").UnrestrictedDoubleOrKeyframeAnimationOptions;
const SpatialNavigationDirection = @import("enums").SpatialNavigationDirection;
const StylePropertyMap = @import("interfaces").StylePropertyMap;
const ShadowRoot = @import("interfaces").ShadowRoot;
const Attr = @import("interfaces").Attr;
const TrustedHTML = @import("interfaces").TrustedHTML;
const DOMQuadInit = @import("dictionaries").DOMQuadInit;
const NodeList = @import("interfaces").NodeList;
const FullscreenOptions = @import("dictionaries").FullscreenOptions;
const AriaNotificationOptions = @import("dictionaries").AriaNotificationOptions;
const AudioTrackList = @import("interfaces").AudioTrackList;
const Observable = @import("interfaces").Observable;
const DOMPoint = @import("interfaces").DOMPoint;
const MediaKeys = @import("interfaces").MediaKeys;
const RemotePlayback = @import("interfaces").RemotePlayback;
const BooleanOrScrollIntoViewOptions = @import("typedefs").BooleanOrScrollIntoViewOptions;
const PointerLockOptions = @import("dictionaries").PointerLockOptions;
const GetRootNodeOptions = @import("dictionaries").GetRootNodeOptions;
const ShadowRootInit = @import("dictionaries").ShadowRootInit;
const TextTrack = @import("interfaces").TextTrack;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const MediaError = @import("interfaces").MediaError;

pub const HTMLVideoElement = struct {
    pub const Meta = struct {
        pub const name = "HTMLVideoElement";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = HTMLMediaElement.State;
        pub const ParentInterface = HTMLMediaElement;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("HTMLVideoElement", implemented, .{
            .{ "width", "get_width", "set_width" },
            .{ "height", "get_height", "set_height" },
            .{ "videoWidth", "get_videoWidth", null },
            .{ "videoHeight", "get_videoHeight", null },
            .{ "poster", "get_poster", "set_poster" },
            .{ "playsInline", "get_playsInline", "set_playsInline" },
            .{ "onenterpictureinpicture", "get_onenterpictureinpicture", "set_onenterpictureinpicture" },
            .{ "onleavepictureinpicture", "get_onleavepictureinpicture", "set_onleavepictureinpicture" },
            .{ "disablePictureInPicture", "get_disablePictureInPicture", "set_disablePictureInPicture" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getVideoPlaybackQuality", "call_getVideoPlaybackQuality", 0 },
            .{ "requestPictureInPicture", "call_requestPictureInPicture", 0 },
            .{ "requestVideoFrameCallback", "call_requestVideoFrameCallback", 1 },
            .{ "cancelVideoFrameCallback", "call_cancelVideoFrameCallback", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getVideoPlaybackQuality",
            "requestPictureInPicture",
            "requestVideoFrameCallback",
            "cancelVideoFrameCallback",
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

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("HTMLVideoElement", implemented, .{
            .{ "width", "get_width", "set_width" },
            .{ "height", "get_height", "set_height" },
            .{ "videoWidth", "get_videoWidth", null },
            .{ "videoHeight", "get_videoHeight", null },
            .{ "poster", "get_poster", "set_poster" },
            .{ "playsInline", "get_playsInline", "set_playsInline" },
            .{ "onenterpictureinpicture", "get_onenterpictureinpicture", "set_onenterpictureinpicture" },
            .{ "onleavepictureinpicture", "get_onleavepictureinpicture", "set_onleavepictureinpicture" },
            .{ "disablePictureInPicture", "get_disablePictureInPicture", "set_disablePictureInPicture" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("HTMLVideoElement", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    /// HTML 3.2.3 [HTMLConstructor]: the constructor's steps are HTML's "HTML
    /// element constructors" - the binding runs them with
    /// engine.HostHooks.htmlConstructor.
    pub const html_constructor = true;

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*HTMLVideoElementImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_disablePictureInPicture = if (implemented.get_disablePictureInPicture) &get_disablePictureInPicture else null,
        .get_height = if (implemented.get_height) &get_height else null,
        .get_onenterpictureinpicture = if (implemented.get_onenterpictureinpicture) &get_onenterpictureinpicture else null,
        .get_onleavepictureinpicture = if (implemented.get_onleavepictureinpicture) &get_onleavepictureinpicture else null,
        .get_playsInline = if (implemented.get_playsInline) &get_playsInline else null,
        .get_poster = if (implemented.get_poster) &get_poster else null,
        .get_videoHeight = if (implemented.get_videoHeight) &get_videoHeight else null,
        .get_videoWidth = if (implemented.get_videoWidth) &get_videoWidth else null,
        .get_width = if (implemented.get_width) &get_width else null,

        .set_disablePictureInPicture = if (implemented.set_disablePictureInPicture) &set_disablePictureInPicture else null,
        .set_height = if (implemented.set_height) &set_height else null,
        .set_onenterpictureinpicture = if (implemented.set_onenterpictureinpicture) &set_onenterpictureinpicture else null,
        .set_onleavepictureinpicture = if (implemented.set_onleavepictureinpicture) &set_onleavepictureinpicture else null,
        .set_playsInline = if (implemented.set_playsInline) &set_playsInline else null,
        .set_poster = if (implemented.set_poster) &set_poster else null,
        .set_width = if (implemented.set_width) &set_width else null,

        .call_cancelVideoFrameCallback = if (implemented.call_cancelVideoFrameCallback) &call_cancelVideoFrameCallback else null,
        .call_getVideoPlaybackQuality = if (implemented.call_getVideoPlaybackQuality) &call_getVideoPlaybackQuality else null,
        .call_requestPictureInPicture = if (implemented.call_requestPictureInPicture) &call_requestPictureInPicture else null,
        .call_requestVideoFrameCallback = if (implemented.call_requestVideoFrameCallback) &call_requestVideoFrameCallback else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("HTMLVideoElement has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(HTMLVideoElementImpl, "init") and @hasDecl(HTMLVideoElementImpl, "initOwn")) @compileError("HTMLVideoElementImpl defines both init and initOwn");
        if (comptime @hasDecl(HTMLVideoElementImpl, "init")) return HTMLVideoElementImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(HTMLVideoElementImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try HTMLVideoElementImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(HTMLVideoElementImpl, "init")) return false;
        if (comptime @hasDecl(HTMLVideoElementImpl, "construction_args")) {
            inline for (HTMLVideoElementImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(HTMLVideoElementImpl, "deinit") and @hasDecl(HTMLVideoElementImpl, "deinitOwn")) @compileError("HTMLVideoElementImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(HTMLVideoElementImpl, "deinit")) return HTMLVideoElementImpl.deinit(instance);
        if (comptime @hasDecl(HTMLVideoElementImpl, "deinitOwn")) HTMLVideoElementImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "HTMLVideoElement")) {
            if (comptime @hasDecl(impls.HTMLVideoElement, "installHooks")) impls.HTMLVideoElement.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("HTMLVideoElementImpl declares no call_constructor: HTMLVideoElement's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(HTMLVideoElementImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try HTMLVideoElementImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try HTMLVideoElementImpl.call_constructor(ctx);
        }
    }

    const reflection = @import("dom").reflection;

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_width(instance: *runtime.Instance) anyerror!u32 {
        if (comptime @hasDecl(HTMLVideoElementImpl, "get_width")) return try HTMLVideoElementImpl.get_width(instance);
        return try reflection.get(u32, instance, .{ .name = "width" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_width(instance: *runtime.Instance, value: u32) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLVideoElementImpl, "set_width")) return try HTMLVideoElementImpl.set_width(instance, value);
        try reflection.set(u32, instance, .{ .name = "width" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_height(instance: *runtime.Instance) anyerror!u32 {
        if (comptime @hasDecl(HTMLVideoElementImpl, "get_height")) return try HTMLVideoElementImpl.get_height(instance);
        return try reflection.get(u32, instance, .{ .name = "height" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_height(instance: *runtime.Instance, value: u32) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLVideoElementImpl, "set_height")) return try HTMLVideoElementImpl.set_height(instance, value);
        try reflection.set(u32, instance, .{ .name = "height" }, value);
    }

    pub fn get_videoWidth(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_videoWidth) @compileError("HTMLVideoElementImpl declares no get_videoWidth: HTMLVideoElement.videoWidth is not implemented");
        return try HTMLVideoElementImpl.get_videoWidth(instance);
    }

    pub fn get_videoHeight(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_videoHeight) @compileError("HTMLVideoElementImpl declares no get_videoHeight: HTMLVideoElement.videoHeight is not implemented");
        return try HTMLVideoElementImpl.get_videoHeight(instance);
    }

    /// Extended attributes: [CEReactions], [ReflectURL]
    pub fn get_poster(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime @hasDecl(HTMLVideoElementImpl, "get_poster")) return try HTMLVideoElementImpl.get_poster(instance);
        return try reflection.get(runtime.USVString, instance, .{ .name = "poster", .url = true });
    }

    /// Extended attributes: [CEReactions], [ReflectURL]
    pub fn set_poster(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLVideoElementImpl, "set_poster")) return try HTMLVideoElementImpl.set_poster(instance, value);
        try reflection.set(runtime.USVString, instance, .{ .name = "poster", .url = true }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_playsInline(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLVideoElementImpl, "get_playsInline")) return try HTMLVideoElementImpl.get_playsInline(instance);
        return try reflection.get(bool, instance, .{ .name = "playsinline" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_playsInline(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLVideoElementImpl, "set_playsInline")) return try HTMLVideoElementImpl.set_playsInline(instance, value);
        try reflection.set(bool, instance, .{ .name = "playsinline" }, value);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onenterpictureinpicture(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(HTMLVideoElementImpl, "get_onenterpictureinpicture")) return try HTMLVideoElementImpl.get_onenterpictureinpicture(instance);
        return event_handlers.value(EventHandler, instance, "onenterpictureinpicture");
    }

    pub fn set_onenterpictureinpicture(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(HTMLVideoElementImpl, "set_onenterpictureinpicture")) return try HTMLVideoElementImpl.set_onenterpictureinpicture(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onenterpictureinpicture", value);
    }

    pub fn get_onleavepictureinpicture(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(HTMLVideoElementImpl, "get_onleavepictureinpicture")) return try HTMLVideoElementImpl.get_onleavepictureinpicture(instance);
        return event_handlers.value(EventHandler, instance, "onleavepictureinpicture");
    }

    pub fn set_onleavepictureinpicture(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(HTMLVideoElementImpl, "set_onleavepictureinpicture")) return try HTMLVideoElementImpl.set_onleavepictureinpicture(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onleavepictureinpicture", value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_disablePictureInPicture(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_disablePictureInPicture) @compileError("HTMLVideoElementImpl declares no get_disablePictureInPicture: HTMLVideoElement.disablePictureInPicture is not implemented");
        return try HTMLVideoElementImpl.get_disablePictureInPicture(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_disablePictureInPicture(instance: *runtime.Instance, value: bool) anyerror!void {
        if (comptime !implemented.set_disablePictureInPicture) @compileError("HTMLVideoElementImpl declares no set_disablePictureInPicture: HTMLVideoElement.disablePictureInPicture is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLVideoElementImpl.set_disablePictureInPicture(instance, value);
    }

    pub fn call_requestVideoFrameCallback(instance: *runtime.Instance, callback: VideoFrameRequestCallback) anyerror!u32 {
        if (comptime !implemented.call_requestVideoFrameCallback) @compileError("HTMLVideoElementImpl declares no call_requestVideoFrameCallback: HTMLVideoElement.requestVideoFrameCallback is not implemented");

        return try HTMLVideoElementImpl.call_requestVideoFrameCallback(instance, callback);
    }

    pub fn call_cancelVideoFrameCallback(instance: *runtime.Instance, handle: u32) anyerror!void {
        if (comptime !implemented.call_cancelVideoFrameCallback) @compileError("HTMLVideoElementImpl declares no call_cancelVideoFrameCallback: HTMLVideoElement.cancelVideoFrameCallback is not implemented");

        return try HTMLVideoElementImpl.call_cancelVideoFrameCallback(instance, handle);
    }

    pub fn call_getVideoPlaybackQuality(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_getVideoPlaybackQuality) @compileError("HTMLVideoElementImpl declares no call_getVideoPlaybackQuality: HTMLVideoElement.getVideoPlaybackQuality is not implemented");
        return try HTMLVideoElementImpl.call_getVideoPlaybackQuality(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_requestPictureInPicture(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_requestPictureInPicture) @compileError("HTMLVideoElementImpl declares no call_requestPictureInPicture: HTMLVideoElement.requestPictureInPicture is not implemented");
        // [NewObject] - Caller owns the returned object
        return try HTMLVideoElementImpl.call_requestPictureInPicture(instance);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onenterpictureinpicture", "set_onleavepictureinpicture" };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_requestPictureInPicture",
    };

    /// HTML [CEReactions]: the functions that run a custom element reactions
    /// bracket - the binding dispatches each in a catch scope, where
    /// engine.withPendingExceptionSetAside sets aside what the member leaves
    /// pending.
    pub const ce_reactions = .{
        "set_width",
        "set_height",
        "set_poster",
        "set_playsInline",
        "set_disablePictureInPicture",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_width = true,
        .set_width = true,
        .get_height = true,
        .set_height = true,
        .get_videoWidth = @hasDecl(HTMLVideoElementImpl, "get_videoWidth"),
        .get_videoHeight = @hasDecl(HTMLVideoElementImpl, "get_videoHeight"),
        .get_poster = true,
        .set_poster = true,
        .get_playsInline = true,
        .set_playsInline = true,
        .get_onenterpictureinpicture = true,
        .set_onenterpictureinpicture = true,
        .get_onleavepictureinpicture = true,
        .set_onleavepictureinpicture = true,
        .get_disablePictureInPicture = false, // HTMLVideoElementImpl.get_disablePictureInPicture is a NotImplemented stub
        .set_disablePictureInPicture = false, // HTMLVideoElementImpl.set_disablePictureInPicture is a NotImplemented stub
        .call_requestVideoFrameCallback = false, // HTMLVideoElementImpl.call_requestVideoFrameCallback is a NotImplemented stub
        .call_cancelVideoFrameCallback = false, // HTMLVideoElementImpl.call_cancelVideoFrameCallback is a NotImplemented stub
        .call_getVideoPlaybackQuality = false, // HTMLVideoElementImpl.call_getVideoPlaybackQuality is a NotImplemented stub
        .call_requestPictureInPicture = false, // HTMLVideoElementImpl.call_requestPictureInPicture is a NotImplemented stub
        .call_constructor = @hasDecl(HTMLVideoElementImpl, "call_constructor"),
    };
};
