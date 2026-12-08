//! Generated from: dom.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const DocumentImpl = @import("impls").Document;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Node = @import("interfaces").Node;
const FontFaceSource = @import("mixins").FontFaceSource;
const GeometryUtils = @import("mixins").GeometryUtils;
const NonElementParentNode = @import("mixins").NonElementParentNode;
const DocumentOrShadowRoot = @import("mixins").DocumentOrShadowRoot;
const ParentNode = @import("mixins").ParentNode;
const XPathEvaluatorBase = @import("mixins").XPathEvaluatorBase;
const GlobalEventHandlers = @import("mixins").GlobalEventHandlers;
const ARIANotifyMixin = @import("mixins").ARIANotifyMixin;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const HTMLOrSVGScriptElement = @import("typedefs").HTMLOrSVGScriptElement;
const ModelContext = @import("interfaces").ModelContext;
const HTMLCollection = @import("interfaces").HTMLCollection;
const HTMLHeadElement = @import("interfaces").HTMLHeadElement;
const FontMetrics = @import("interfaces").FontMetrics;
const NodeIterator = @import("interfaces").NodeIterator;
const ViewTransitionUpdateCallbackOrStartViewTransitionOptions = @import("typedefs").ViewTransitionUpdateCallbackOrStartViewTransitionOptions;
const Text = @import("interfaces").Text;
const GeometryNode = @import("typedefs").GeometryNode;
const DOMPointInit = @import("dictionaries").DOMPointInit;
const USVString = @import("typedefs").USVString;
const Element = @import("interfaces").Element;
const XPathExpression = @import("interfaces").XPathExpression;
const BoxQuadOptions = @import("dictionaries").BoxQuadOptions;
const XPathResult = @import("interfaces").XPathResult;
const Location = @import("interfaces").Location;
const TrustedHTMLOrDOMString = @import("typedefs").TrustedHTMLOrDOMString;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const StyleSheetList = @import("interfaces").StyleSheetList;
const FragmentDirective = @import("interfaces").FragmentDirective;
const Comment = @import("interfaces").Comment;
const NamedFlowMap = @import("interfaces").NamedFlowMap;
const SetHTMLOptions = @import("dictionaries").SetHTMLOptions;
const CSSStyleSheet = @import("interfaces").CSSStyleSheet;
const BooleanOrImportNodeOptions = @import("typedefs").BooleanOrImportNodeOptions;
const DOMImplementation = @import("interfaces").DOMImplementation;
const CustomElementRegistry = @import("interfaces").CustomElementRegistry;
const Range = @import("interfaces").Range;
const Animation = @import("interfaces").Animation;
const Event = @import("interfaces").Event;
const DOMStringOrElementCreationOptions = @import("typedefs").DOMStringOrElementCreationOptions;
const PermissionsPolicy = @import("interfaces").PermissionsPolicy;
const XPathNSResolver = @import("interfaces").XPathNSResolver;
const DocumentType = @import("interfaces").DocumentType;
const DOMString = @import("typedefs").DOMString;
const DocumentFragment = @import("interfaces").DocumentFragment;
const OnErrorEventHandler = @import("typedefs").OnErrorEventHandler;
const ParseHTMLUnsafeOptionsOrTrustedHTMLParserOptions = @import("typedefs").ParseHTMLUnsafeOptionsOrTrustedHTMLParserOptions;
const HTMLAllCollection = @import("interfaces").HTMLAllCollection;
const FontFaceSet = @import("interfaces").FontFaceSet;
const DOMQuad = @import("interfaces").DOMQuad;
const DOMRectReadOnly = @import("interfaces").DOMRectReadOnly;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const StylePropertyMapReadOnly = @import("interfaces").StylePropertyMapReadOnly;
const CDATASection = @import("interfaces").CDATASection;
const DocumentTimeline = @import("interfaces").DocumentTimeline;
const ViewTransition = @import("interfaces").ViewTransition;
const TreeWalker = @import("interfaces").TreeWalker;
const EventHandler = @import("typedefs").EventHandler;
const DocumentReadyState = @import("enums").DocumentReadyState;
const ConvertCoordinateOptions = @import("dictionaries").ConvertCoordinateOptions;
const HTMLElement = @import("interfaces").HTMLElement;
const WindowProxy = @import("typedefs").WindowProxy;
const Attr = @import("interfaces").Attr;
const DOMQuadInit = @import("dictionaries").DOMQuadInit;
const NodeList = @import("interfaces").NodeList;
const AriaNotificationOptions = @import("dictionaries").AriaNotificationOptions;
const Observable = @import("interfaces").Observable;
const DOMPoint = @import("interfaces").DOMPoint;
const CaretPosition = @import("interfaces").CaretPosition;
const ProcessingInstruction = @import("interfaces").ProcessingInstruction;
const SVGSVGElement = @import("interfaces").SVGSVGElement;
const CaretPositionFromPointOptions = @import("dictionaries").CaretPositionFromPointOptions;
const GetRootNodeOptions = @import("dictionaries").GetRootNodeOptions;
const DocumentVisibilityState = @import("enums").DocumentVisibilityState;
const NodeFilter = @import("interfaces").NodeFilter;
const Selection = @import("interfaces").Selection;

pub const Document = struct {
    pub const Meta = struct {
        pub const name = "Document";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = Node.State;
        pub const ParentInterface = Node;
        pub const MixinTypes = &.{
            FontFaceSource,
            GeometryUtils,
            NonElementParentNode,
            DocumentOrShadowRoot,
            ParentNode,
            XPathEvaluatorBase,
            GlobalEventHandlers,
            ARIANotifyMixin,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
            .{ .name = "LegacyOverrideBuiltIns" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("Document", implemented, .{
            .{ "implementation", "get_implementation", null },
            .{ "URL", "get_URL", null },
            .{ "documentURI", "get_documentURI", null },
            .{ "compatMode", "get_compatMode", null },
            .{ "characterSet", "get_characterSet", null },
            .{ "charset", "get_charset", null },
            .{ "inputEncoding", "get_inputEncoding", null },
            .{ "contentType", "get_contentType", null },
            .{ "doctype", "get_doctype", null },
            .{ "documentElement", "get_documentElement", null },
            .{ "rootElement", "get_rootElement", null },
            .{ "namedFlows", "get_namedFlows", null },
            .{ "activeViewTransition", "get_activeViewTransition", null },
            .{ "scrollingElement", "get_scrollingElement", null },
            .{ "fullscreenEnabled", "get_fullscreenEnabled", "set_fullscreenEnabled" },
            .{ "fullscreen", "get_fullscreen", "set_fullscreen" },
            .{ "onfullscreenchange", "get_onfullscreenchange", "set_onfullscreenchange" },
            .{ "onfullscreenerror", "get_onfullscreenerror", "set_onfullscreenerror" },
            .{ "location", "get_location", "set_location" },
            .{ "domain", "get_domain", "set_domain" },
            .{ "referrer", "get_referrer", null },
            .{ "cookie", "get_cookie", "set_cookie" },
            .{ "lastModified", "get_lastModified", null },
            .{ "readyState", "get_readyState", null },
            .{ "title", "get_title", "set_title" },
            .{ "dir", "get_dir", "set_dir" },
            .{ "body", "get_body", "set_body" },
            .{ "head", "get_head", null },
            .{ "images", "get_images", null },
            .{ "embeds", "get_embeds", null },
            .{ "plugins", "get_plugins", null },
            .{ "links", "get_links", null },
            .{ "forms", "get_forms", null },
            .{ "scripts", "get_scripts", null },
            .{ "currentScript", "get_currentScript", null },
            .{ "defaultView", "get_defaultView", null },
            .{ "designMode", "get_designMode", "set_designMode" },
            .{ "hidden", "get_hidden", null },
            .{ "visibilityState", "get_visibilityState", null },
            .{ "onreadystatechange", "get_onreadystatechange", "set_onreadystatechange" },
            .{ "onvisibilitychange", "get_onvisibilitychange", "set_onvisibilitychange" },
            .{ "fgColor", "get_fgColor", "set_fgColor" },
            .{ "linkColor", "get_linkColor", "set_linkColor" },
            .{ "vlinkColor", "get_vlinkColor", "set_vlinkColor" },
            .{ "alinkColor", "get_alinkColor", "set_alinkColor" },
            .{ "bgColor", "get_bgColor", "set_bgColor" },
            .{ "anchors", "get_anchors", null },
            .{ "applets", "get_applets", null },
            .{ "all", "get_all", null },
            .{ "onfreeze", "get_onfreeze", "set_onfreeze" },
            .{ "onresume", "get_onresume", "set_onresume" },
            .{ "wasDiscarded", "get_wasDiscarded", null },
            .{ "permissionsPolicy", "get_permissionsPolicy", null },
            .{ "pictureInPictureEnabled", "get_pictureInPictureEnabled", null },
            .{ "onpointerlockchange", "get_onpointerlockchange", "set_onpointerlockchange" },
            .{ "onpointerlockerror", "get_onpointerlockerror", "set_onpointerlockerror" },
            .{ "prerendering", "get_prerendering", null },
            .{ "onprerenderingchange", "get_onprerenderingchange", "set_onprerenderingchange" },
            .{ "fragmentDirective", "get_fragmentDirective", null },
            .{ "timeline", "get_timeline", null },
            .{ "modelContext", "get_modelContext", null },
            .{ "fonts", "get_fonts", null },
            .{ "customElementRegistry", "get_customElementRegistry", null },
            .{ "styleSheets", "get_styleSheets", null },
            .{ "adoptedStyleSheets", "get_adoptedStyleSheets", "set_adoptedStyleSheets" },
            .{ "fullscreenElement", "get_fullscreenElement", "set_fullscreenElement" },
            .{ "activeElement", "get_activeElement", null },
            .{ "pictureInPictureElement", "get_pictureInPictureElement", null },
            .{ "pointerLockElement", "get_pointerLockElement", null },
            .{ "children", "get_children", null },
            .{ "firstElementChild", "get_firstElementChild", null },
            .{ "lastElementChild", "get_lastElementChild", null },
            .{ "childElementCount", "get_childElementCount", null },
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
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "implementation",
            "images",
            "embeds",
            "plugins",
            "links",
            "forms",
            "scripts",
            "anchors",
            "applets",
            "all",
            "permissionsPolicy",
            "fragmentDirective",
            "modelContext",
            "styleSheets",
            "children",
        };

        /// [PutForwards] attributes: setting the attribute forwards to a property on the value
        /// Format: { "attrName", "forwardedProperty" }
        pub const put_forwards_attributes = webidl.exposure.rows(.{
            .{ implemented.get_location, .{ "location", "href" } },
        });

        /// [LegacyLenientThis] attributes: do NOT throw TypeError on invalid this
        /// Getters return undefined, setters silently return
        pub const lenient_this_attributes = .{
            "onreadystatechange",
            "onmouseenter",
            "onmouseleave",
        };

        /// [LegacyLenientSetter] attributes: readonly with no-op setters
        /// Setters silently do nothing (don't throw, don't modify)
        pub const lenient_setter_attributes = .{
            "fullscreenEnabled",
            "fullscreen",
            "fullscreenElement",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getElementsByTagName", "call_getElementsByTagName", 1 },
            .{ "getElementsByTagNameNS", "call_getElementsByTagNameNS", 2 },
            .{ "getElementsByClassName", "call_getElementsByClassName", 1 },
            .{ "createElement", "call_createElement", 1 },
            .{ "createElementNS", "call_createElementNS", 2 },
            .{ "createDocumentFragment", "call_createDocumentFragment", 0 },
            .{ "createTextNode", "call_createTextNode", 1 },
            .{ "createCDATASection", "call_createCDATASection", 1 },
            .{ "createComment", "call_createComment", 1 },
            .{ "createProcessingInstruction", "call_createProcessingInstruction", 2 },
            .{ "importNode", "call_importNode", 1 },
            .{ "adoptNode", "call_adoptNode", 1 },
            .{ "createAttribute", "call_createAttribute", 1 },
            .{ "createAttributeNS", "call_createAttributeNS", 2 },
            .{ "createEvent", "call_createEvent", 1 },
            .{ "createRange", "call_createRange", 0 },
            .{ "createNodeIterator", "call_createNodeIterator", 1 },
            .{ "createTreeWalker", "call_createTreeWalker", 1 },
            .{ "startViewTransition", "call_startViewTransition", 0 },
            .{ "elementFromPoint", "call_elementFromPoint", 2 },
            .{ "elementsFromPoint", "call_elementsFromPoint", 2 },
            .{ "caretPositionFromPoint", "call_caretPositionFromPoint", 2 },
            .{ "measureElement", "call_measureElement", 1 },
            .{ "measureText", "call_measureText", 2 },
            .{ "exitFullscreen", "call_exitFullscreen", 0 },
            .{ "getElementsByName", "call_getElementsByName", 1 },
            .{ "open", "call_open", 0 },
            .{ "close", "call_close", 0 },
            .{ "write", "call_write", 0 },
            .{ "writeln", "call_writeln", 0 },
            .{ "hasFocus", "call_hasFocus", 0 },
            .{ "execCommand", "call_execCommand", 1 },
            .{ "queryCommandEnabled", "call_queryCommandEnabled", 1 },
            .{ "queryCommandIndeterm", "call_queryCommandIndeterm", 1 },
            .{ "queryCommandState", "call_queryCommandState", 1 },
            .{ "queryCommandSupported", "call_queryCommandSupported", 1 },
            .{ "queryCommandValue", "call_queryCommandValue", 1 },
            .{ "clear", "call_clear", 0 },
            .{ "captureEvents", "call_captureEvents", 0 },
            .{ "releaseEvents", "call_releaseEvents", 0 },
            .{ "exitPictureInPicture", "call_exitPictureInPicture", 0 },
            .{ "exitPointerLock", "call_exitPointerLock", 0 },
            .{ "hasUnpartitionedCookieAccess", "call_hasUnpartitionedCookieAccess", 0 },
            .{ "getSelection", "call_getSelection", 0 },
            .{ "hasStorageAccess", "call_hasStorageAccess", 0 },
            .{ "requestStorageAccess", "call_requestStorageAccess", 0 },
            .{ "hasPrivateToken", "call_hasPrivateToken", 1 },
            .{ "hasRedemptionRecord", "call_hasRedemptionRecord", 1 },
            .{ "getBoxQuads", "call_getBoxQuads", 0 },
            .{ "convertQuadFromNode", "call_convertQuadFromNode", 2 },
            .{ "convertRectFromNode", "call_convertRectFromNode", 2 },
            .{ "convertPointFromNode", "call_convertPointFromNode", 2 },
            .{ "getElementById", "call_getElementById", 1 },
            .{ "getAnimations", "call_getAnimations", 0 },
            .{ "prepend", "call_prepend", 0 },
            .{ "append", "call_append", 0 },
            .{ "replaceChildren", "call_replaceChildren", 0 },
            .{ "moveBefore", "call_moveBefore", 2 },
            .{ "querySelector", "call_querySelector", 1 },
            .{ "querySelectorAll", "call_querySelectorAll", 1 },
            .{ "createExpression", "call_createExpression", 1 },
            .{ "createNSResolver", "call_createNSResolver", 1 },
            .{ "evaluate", "call_evaluate", 2 },
            .{ "ariaNotify", "call_ariaNotify", 1 },
        });

        /// Static method binding hints for V8Interface (JS name, Zig function name, arity)
        pub const static_methods = webidl.exposure.operations(implemented, .{
            .{ "parseHTMLUnsafe", "call_static_parseHTMLUnsafe", 1 },
            .{ "parseHTML", "call_static_parseHTML", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getElementsByTagName",
            "getElementsByTagNameNS",
            "getElementsByClassName",
            "createElement",
            "createElementNS",
            "createDocumentFragment",
            "createTextNode",
            "createCDATASection",
            "createComment",
            "createProcessingInstruction",
            "importNode",
            "adoptNode",
            "createAttribute",
            "createAttributeNS",
            "createEvent",
            "createRange",
            "createNodeIterator",
            "createTreeWalker",
            "startViewTransition",
            "elementFromPoint",
            "elementsFromPoint",
            "caretPositionFromPoint",
            "measureElement",
            "measureText",
            "exitFullscreen",
            "parseHTMLUnsafe",
            "parseHTML",
            "getElementsByName",
            "open",
            "close",
            "write",
            "writeln",
            "hasFocus",
            "execCommand",
            "queryCommandEnabled",
            "queryCommandIndeterm",
            "queryCommandState",
            "queryCommandSupported",
            "queryCommandValue",
            "clear",
            "captureEvents",
            "releaseEvents",
            "exitPictureInPicture",
            "exitPointerLock",
            "hasUnpartitionedCookieAccess",
            "getSelection",
            "hasStorageAccess",
            "requestStorageAccess",
            "hasPrivateToken",
            "hasRedemptionRecord",
            "getBoxQuads",
            "convertQuadFromNode",
            "convertRectFromNode",
            "convertPointFromNode",
            "getElementById",
            "getAnimations",
            "prepend",
            "append",
            "replaceChildren",
            "moveBefore",
            "querySelector",
            "querySelectorAll",
            "createExpression",
            "createNSResolver",
            "evaluate",
            "ariaNotify",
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
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("Document", implemented, .{
            .{ "implementation", "get_implementation", null },
            .{ "URL", "get_URL", null },
            .{ "documentURI", "get_documentURI", null },
            .{ "compatMode", "get_compatMode", null },
            .{ "characterSet", "get_characterSet", null },
            .{ "charset", "get_charset", null },
            .{ "inputEncoding", "get_inputEncoding", null },
            .{ "contentType", "get_contentType", null },
            .{ "doctype", "get_doctype", null },
            .{ "documentElement", "get_documentElement", null },
            .{ "rootElement", "get_rootElement", null },
            .{ "namedFlows", "get_namedFlows", null },
            .{ "activeViewTransition", "get_activeViewTransition", null },
            .{ "scrollingElement", "get_scrollingElement", null },
            .{ "fullscreenEnabled", "get_fullscreenEnabled", "set_fullscreenEnabled" },
            .{ "fullscreen", "get_fullscreen", "set_fullscreen" },
            .{ "onfullscreenchange", "get_onfullscreenchange", "set_onfullscreenchange" },
            .{ "onfullscreenerror", "get_onfullscreenerror", "set_onfullscreenerror" },
            .{ "location", "get_location", "set_location" },
            .{ "domain", "get_domain", "set_domain" },
            .{ "referrer", "get_referrer", null },
            .{ "cookie", "get_cookie", "set_cookie" },
            .{ "lastModified", "get_lastModified", null },
            .{ "readyState", "get_readyState", null },
            .{ "title", "get_title", "set_title" },
            .{ "dir", "get_dir", "set_dir" },
            .{ "body", "get_body", "set_body" },
            .{ "head", "get_head", null },
            .{ "images", "get_images", null },
            .{ "embeds", "get_embeds", null },
            .{ "plugins", "get_plugins", null },
            .{ "links", "get_links", null },
            .{ "forms", "get_forms", null },
            .{ "scripts", "get_scripts", null },
            .{ "currentScript", "get_currentScript", null },
            .{ "defaultView", "get_defaultView", null },
            .{ "designMode", "get_designMode", "set_designMode" },
            .{ "hidden", "get_hidden", null },
            .{ "visibilityState", "get_visibilityState", null },
            .{ "onreadystatechange", "get_onreadystatechange", "set_onreadystatechange" },
            .{ "onvisibilitychange", "get_onvisibilitychange", "set_onvisibilitychange" },
            .{ "fgColor", "get_fgColor", "set_fgColor" },
            .{ "linkColor", "get_linkColor", "set_linkColor" },
            .{ "vlinkColor", "get_vlinkColor", "set_vlinkColor" },
            .{ "alinkColor", "get_alinkColor", "set_alinkColor" },
            .{ "bgColor", "get_bgColor", "set_bgColor" },
            .{ "anchors", "get_anchors", null },
            .{ "applets", "get_applets", null },
            .{ "all", "get_all", null },
            .{ "onfreeze", "get_onfreeze", "set_onfreeze" },
            .{ "onresume", "get_onresume", "set_onresume" },
            .{ "wasDiscarded", "get_wasDiscarded", null },
            .{ "permissionsPolicy", "get_permissionsPolicy", null },
            .{ "pictureInPictureEnabled", "get_pictureInPictureEnabled", null },
            .{ "onpointerlockchange", "get_onpointerlockchange", "set_onpointerlockchange" },
            .{ "onpointerlockerror", "get_onpointerlockerror", "set_onpointerlockerror" },
            .{ "prerendering", "get_prerendering", null },
            .{ "onprerenderingchange", "get_onprerenderingchange", "set_onprerenderingchange" },
            .{ "fragmentDirective", "get_fragmentDirective", null },
            .{ "timeline", "get_timeline", null },
            .{ "modelContext", "get_modelContext", null },
            .{ "fonts", "get_fonts", null },
            .{ "customElementRegistry", "get_customElementRegistry", null },
            .{ "styleSheets", "get_styleSheets", null },
            .{ "adoptedStyleSheets", "get_adoptedStyleSheets", "set_adoptedStyleSheets" },
            .{ "fullscreenElement", "get_fullscreenElement", "set_fullscreenElement" },
            .{ "activeElement", "get_activeElement", null },
            .{ "pictureInPictureElement", "get_pictureInPictureElement", null },
            .{ "pointerLockElement", "get_pointerLockElement", null },
            .{ "children", "get_children", null },
            .{ "firstElementChild", "get_firstElementChild", null },
            .{ "lastElementChild", "get_lastElementChild", null },
            .{ "childElementCount", "get_childElementCount", null },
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
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("Document", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
        pub const unforgeable_members = webidl.exposure.rows(.{.{ implemented.get_location, "location" }});

        /// WebIDL 2.5.6 special operations, own or inherited (the derived-most):
        /// the function that runs each. The binding installs indexed and named
        /// property handlers from this table (webidl.SpecialOperations).
        pub const special_operations: webidl.SpecialOperations = .{
            .named_getter = .{ .function = "call_getter", .implemented = @hasDecl(DocumentImpl, "call_getter") },
            .supported_property_name = .{ .function = "isSupportedPropertyName", .implemented = @hasDecl(DocumentImpl, "isSupportedPropertyName") },
            .legacy_override_built_ins = true,
        };

        /// [SecureContext] members - their own, their partial interface's or
        /// their mixin's: hidden in a realm that is not a secure context
        /// (WebIDL 3.3.13).
        pub const secure_context_members = .{
            "modelContext",
            "onpointerrawupdate",
        };

        /// Members marked with [Unscopable] extended attribute
        pub const unscopables = .{
            "fullscreen",
            "prepend",
            "append",
            "replaceChildren",
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_implementation: ?*runtime.Instance = null,
            cached_images: ?*runtime.Instance = null,
            cached_images_generation: u64 = 0,
            cached_embeds: ?*runtime.Instance = null,
            cached_embeds_generation: u64 = 0,
            cached_plugins: ?*runtime.Instance = null,
            cached_links: ?*runtime.Instance = null,
            cached_links_generation: u64 = 0,
            cached_forms: ?*runtime.Instance = null,
            cached_forms_generation: u64 = 0,
            cached_scripts: ?*runtime.Instance = null,
            cached_scripts_generation: u64 = 0,
            cached_anchors: ?*runtime.Instance = null,
            cached_anchors_generation: u64 = 0,
            cached_applets: ?*runtime.Instance = null,
            cached_all: ?*runtime.Instance = null,
            cached_permissionsPolicy: ?*runtime.Instance = null,
            cached_fragmentDirective: ?*runtime.Instance = null,
            cached_modelContext: ?*runtime.Instance = null,
            cached_styleSheets: ?*runtime.Instance = null,
            cached_children: ?*runtime.Instance = null,
            cached_children_generation: u64 = 0,
            _internal: ?*DocumentImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_URL = if (implemented.get_URL) &get_URL else null,
        .get_activeElement = if (implemented.get_activeElement) &get_activeElement else null,
        .get_activeViewTransition = if (implemented.get_activeViewTransition) &get_activeViewTransition else null,
        .get_adoptedStyleSheets = if (implemented.get_adoptedStyleSheets) &get_adoptedStyleSheets else null,
        .get_alinkColor = if (implemented.get_alinkColor) &get_alinkColor else null,
        .get_all = if (implemented.get_all) &get_all else null,
        .get_anchors = if (implemented.get_anchors) &get_anchors else null,
        .get_applets = if (implemented.get_applets) &get_applets else null,
        .get_bgColor = if (implemented.get_bgColor) &get_bgColor else null,
        .get_body = if (implemented.get_body) &get_body else null,
        .get_characterSet = if (implemented.get_characterSet) &get_characterSet else null,
        .get_charset = if (implemented.get_charset) &get_charset else null,
        .get_childElementCount = if (implemented.get_childElementCount) &get_childElementCount else null,
        .get_children = if (implemented.get_children) &get_children else null,
        .get_compatMode = if (implemented.get_compatMode) &get_compatMode else null,
        .get_contentType = if (implemented.get_contentType) &get_contentType else null,
        .get_cookie = if (implemented.get_cookie) &get_cookie else null,
        .get_currentScript = if (implemented.get_currentScript) &get_currentScript else null,
        .get_customElementRegistry = if (implemented.get_customElementRegistry) &get_customElementRegistry else null,
        .get_defaultView = if (implemented.get_defaultView) &get_defaultView else null,
        .get_designMode = if (implemented.get_designMode) &get_designMode else null,
        .get_dir = if (implemented.get_dir) &get_dir else null,
        .get_doctype = if (implemented.get_doctype) &get_doctype else null,
        .get_documentElement = if (implemented.get_documentElement) &get_documentElement else null,
        .get_documentURI = if (implemented.get_documentURI) &get_documentURI else null,
        .get_domain = if (implemented.get_domain) &get_domain else null,
        .get_embeds = if (implemented.get_embeds) &get_embeds else null,
        .get_fgColor = if (implemented.get_fgColor) &get_fgColor else null,
        .get_firstElementChild = if (implemented.get_firstElementChild) &get_firstElementChild else null,
        .get_fonts = if (implemented.get_fonts) &get_fonts else null,
        .get_forms = if (implemented.get_forms) &get_forms else null,
        .get_fragmentDirective = if (implemented.get_fragmentDirective) &get_fragmentDirective else null,
        .get_fullscreen = if (implemented.get_fullscreen) &get_fullscreen else null,
        .get_fullscreenElement = if (implemented.get_fullscreenElement) &get_fullscreenElement else null,
        .get_fullscreenEnabled = if (implemented.get_fullscreenEnabled) &get_fullscreenEnabled else null,
        .get_head = if (implemented.get_head) &get_head else null,
        .get_hidden = if (implemented.get_hidden) &get_hidden else null,
        .get_images = if (implemented.get_images) &get_images else null,
        .get_implementation = if (implemented.get_implementation) &get_implementation else null,
        .get_inputEncoding = if (implemented.get_inputEncoding) &get_inputEncoding else null,
        .get_lastElementChild = if (implemented.get_lastElementChild) &get_lastElementChild else null,
        .get_lastModified = if (implemented.get_lastModified) &get_lastModified else null,
        .get_linkColor = if (implemented.get_linkColor) &get_linkColor else null,
        .get_links = if (implemented.get_links) &get_links else null,
        .get_location = if (implemented.get_location) &get_location else null,
        .get_modelContext = if (implemented.get_modelContext) &get_modelContext else null,
        .get_namedFlows = if (implemented.get_namedFlows) &get_namedFlows else null,
        .get_onabort = if (implemented.get_onabort) &get_onabort else null,
        .get_onanimationcancel = if (implemented.get_onanimationcancel) &get_onanimationcancel else null,
        .get_onanimationend = if (implemented.get_onanimationend) &get_onanimationend else null,
        .get_onanimationiteration = if (implemented.get_onanimationiteration) &get_onanimationiteration else null,
        .get_onanimationstart = if (implemented.get_onanimationstart) &get_onanimationstart else null,
        .get_onauxclick = if (implemented.get_onauxclick) &get_onauxclick else null,
        .get_onbeforeinput = if (implemented.get_onbeforeinput) &get_onbeforeinput else null,
        .get_onbeforematch = if (implemented.get_onbeforematch) &get_onbeforematch else null,
        .get_onbeforetoggle = if (implemented.get_onbeforetoggle) &get_onbeforetoggle else null,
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
        .get_onfreeze = if (implemented.get_onfreeze) &get_onfreeze else null,
        .get_onfullscreenchange = if (implemented.get_onfullscreenchange) &get_onfullscreenchange else null,
        .get_onfullscreenerror = if (implemented.get_onfullscreenerror) &get_onfullscreenerror else null,
        .get_ongotpointercapture = if (implemented.get_ongotpointercapture) &get_ongotpointercapture else null,
        .get_oninput = if (implemented.get_oninput) &get_oninput else null,
        .get_oninstallresult = if (implemented.get_oninstallresult) &get_oninstallresult else null,
        .get_oninvalid = if (implemented.get_oninvalid) &get_oninvalid else null,
        .get_onkeydown = if (implemented.get_onkeydown) &get_onkeydown else null,
        .get_onkeypress = if (implemented.get_onkeypress) &get_onkeypress else null,
        .get_onkeyup = if (implemented.get_onkeyup) &get_onkeyup else null,
        .get_onload = if (implemented.get_onload) &get_onload else null,
        .get_onloadeddata = if (implemented.get_onloadeddata) &get_onloadeddata else null,
        .get_onloadedmetadata = if (implemented.get_onloadedmetadata) &get_onloadedmetadata else null,
        .get_onloadstart = if (implemented.get_onloadstart) &get_onloadstart else null,
        .get_onlostpointercapture = if (implemented.get_onlostpointercapture) &get_onlostpointercapture else null,
        .get_onmousedown = if (implemented.get_onmousedown) &get_onmousedown else null,
        .get_onmouseenter = if (implemented.get_onmouseenter) &get_onmouseenter else null,
        .get_onmouseleave = if (implemented.get_onmouseleave) &get_onmouseleave else null,
        .get_onmousemove = if (implemented.get_onmousemove) &get_onmousemove else null,
        .get_onmouseout = if (implemented.get_onmouseout) &get_onmouseout else null,
        .get_onmouseover = if (implemented.get_onmouseover) &get_onmouseover else null,
        .get_onmouseup = if (implemented.get_onmouseup) &get_onmouseup else null,
        .get_onpaste = if (implemented.get_onpaste) &get_onpaste else null,
        .get_onpause = if (implemented.get_onpause) &get_onpause else null,
        .get_onplay = if (implemented.get_onplay) &get_onplay else null,
        .get_onplaying = if (implemented.get_onplaying) &get_onplaying else null,
        .get_onpointercancel = if (implemented.get_onpointercancel) &get_onpointercancel else null,
        .get_onpointerdown = if (implemented.get_onpointerdown) &get_onpointerdown else null,
        .get_onpointerenter = if (implemented.get_onpointerenter) &get_onpointerenter else null,
        .get_onpointerleave = if (implemented.get_onpointerleave) &get_onpointerleave else null,
        .get_onpointerlockchange = if (implemented.get_onpointerlockchange) &get_onpointerlockchange else null,
        .get_onpointerlockerror = if (implemented.get_onpointerlockerror) &get_onpointerlockerror else null,
        .get_onpointermove = if (implemented.get_onpointermove) &get_onpointermove else null,
        .get_onpointerout = if (implemented.get_onpointerout) &get_onpointerout else null,
        .get_onpointerover = if (implemented.get_onpointerover) &get_onpointerover else null,
        .get_onpointerrawupdate = if (implemented.get_onpointerrawupdate) &get_onpointerrawupdate else null,
        .get_onpointerup = if (implemented.get_onpointerup) &get_onpointerup else null,
        .get_onprerenderingchange = if (implemented.get_onprerenderingchange) &get_onprerenderingchange else null,
        .get_onprogress = if (implemented.get_onprogress) &get_onprogress else null,
        .get_onratechange = if (implemented.get_onratechange) &get_onratechange else null,
        .get_onreadystatechange = if (implemented.get_onreadystatechange) &get_onreadystatechange else null,
        .get_onreset = if (implemented.get_onreset) &get_onreset else null,
        .get_onresize = if (implemented.get_onresize) &get_onresize else null,
        .get_onresume = if (implemented.get_onresume) &get_onresume else null,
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
        .get_onvisibilitychange = if (implemented.get_onvisibilitychange) &get_onvisibilitychange else null,
        .get_onvolumechange = if (implemented.get_onvolumechange) &get_onvolumechange else null,
        .get_onwaiting = if (implemented.get_onwaiting) &get_onwaiting else null,
        .get_onwebkitanimationend = if (implemented.get_onwebkitanimationend) &get_onwebkitanimationend else null,
        .get_onwebkitanimationiteration = if (implemented.get_onwebkitanimationiteration) &get_onwebkitanimationiteration else null,
        .get_onwebkitanimationstart = if (implemented.get_onwebkitanimationstart) &get_onwebkitanimationstart else null,
        .get_onwebkittransitionend = if (implemented.get_onwebkittransitionend) &get_onwebkittransitionend else null,
        .get_onwheel = if (implemented.get_onwheel) &get_onwheel else null,
        .get_permissionsPolicy = if (implemented.get_permissionsPolicy) &get_permissionsPolicy else null,
        .get_pictureInPictureElement = if (implemented.get_pictureInPictureElement) &get_pictureInPictureElement else null,
        .get_pictureInPictureEnabled = if (implemented.get_pictureInPictureEnabled) &get_pictureInPictureEnabled else null,
        .get_plugins = if (implemented.get_plugins) &get_plugins else null,
        .get_pointerLockElement = if (implemented.get_pointerLockElement) &get_pointerLockElement else null,
        .get_prerendering = if (implemented.get_prerendering) &get_prerendering else null,
        .get_readyState = if (implemented.get_readyState) &get_readyState else null,
        .get_referrer = if (implemented.get_referrer) &get_referrer else null,
        .get_rootElement = if (implemented.get_rootElement) &get_rootElement else null,
        .get_scripts = if (implemented.get_scripts) &get_scripts else null,
        .get_scrollingElement = if (implemented.get_scrollingElement) &get_scrollingElement else null,
        .get_styleSheets = if (implemented.get_styleSheets) &get_styleSheets else null,
        .get_timeline = if (implemented.get_timeline) &get_timeline else null,
        .get_title = if (implemented.get_title) &get_title else null,
        .get_visibilityState = if (implemented.get_visibilityState) &get_visibilityState else null,
        .get_vlinkColor = if (implemented.get_vlinkColor) &get_vlinkColor else null,
        .get_wasDiscarded = if (implemented.get_wasDiscarded) &get_wasDiscarded else null,

        .set_adoptedStyleSheets = if (implemented.set_adoptedStyleSheets) &set_adoptedStyleSheets else null,
        .set_alinkColor = if (implemented.set_alinkColor) &set_alinkColor else null,
        .set_bgColor = if (implemented.set_bgColor) &set_bgColor else null,
        .set_body = if (implemented.set_body) &set_body else null,
        .set_cookie = if (implemented.set_cookie) &set_cookie else null,
        .set_designMode = if (implemented.set_designMode) &set_designMode else null,
        .set_dir = if (implemented.set_dir) &set_dir else null,
        .set_domain = if (implemented.set_domain) &set_domain else null,
        .set_fgColor = if (implemented.set_fgColor) &set_fgColor else null,
        .set_fullscreen = if (implemented.set_fullscreen) &set_fullscreen else null,
        .set_fullscreenElement = if (implemented.set_fullscreenElement) &set_fullscreenElement else null,
        .set_fullscreenEnabled = if (implemented.set_fullscreenEnabled) &set_fullscreenEnabled else null,
        .set_linkColor = if (implemented.set_linkColor) &set_linkColor else null,
        .set_location = if (implemented.set_location) &set_location else null,
        .set_onabort = if (implemented.set_onabort) &set_onabort else null,
        .set_onanimationcancel = if (implemented.set_onanimationcancel) &set_onanimationcancel else null,
        .set_onanimationend = if (implemented.set_onanimationend) &set_onanimationend else null,
        .set_onanimationiteration = if (implemented.set_onanimationiteration) &set_onanimationiteration else null,
        .set_onanimationstart = if (implemented.set_onanimationstart) &set_onanimationstart else null,
        .set_onauxclick = if (implemented.set_onauxclick) &set_onauxclick else null,
        .set_onbeforeinput = if (implemented.set_onbeforeinput) &set_onbeforeinput else null,
        .set_onbeforematch = if (implemented.set_onbeforematch) &set_onbeforematch else null,
        .set_onbeforetoggle = if (implemented.set_onbeforetoggle) &set_onbeforetoggle else null,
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
        .set_onfreeze = if (implemented.set_onfreeze) &set_onfreeze else null,
        .set_onfullscreenchange = if (implemented.set_onfullscreenchange) &set_onfullscreenchange else null,
        .set_onfullscreenerror = if (implemented.set_onfullscreenerror) &set_onfullscreenerror else null,
        .set_ongotpointercapture = if (implemented.set_ongotpointercapture) &set_ongotpointercapture else null,
        .set_oninput = if (implemented.set_oninput) &set_oninput else null,
        .set_oninstallresult = if (implemented.set_oninstallresult) &set_oninstallresult else null,
        .set_oninvalid = if (implemented.set_oninvalid) &set_oninvalid else null,
        .set_onkeydown = if (implemented.set_onkeydown) &set_onkeydown else null,
        .set_onkeypress = if (implemented.set_onkeypress) &set_onkeypress else null,
        .set_onkeyup = if (implemented.set_onkeyup) &set_onkeyup else null,
        .set_onload = if (implemented.set_onload) &set_onload else null,
        .set_onloadeddata = if (implemented.set_onloadeddata) &set_onloadeddata else null,
        .set_onloadedmetadata = if (implemented.set_onloadedmetadata) &set_onloadedmetadata else null,
        .set_onloadstart = if (implemented.set_onloadstart) &set_onloadstart else null,
        .set_onlostpointercapture = if (implemented.set_onlostpointercapture) &set_onlostpointercapture else null,
        .set_onmousedown = if (implemented.set_onmousedown) &set_onmousedown else null,
        .set_onmouseenter = if (implemented.set_onmouseenter) &set_onmouseenter else null,
        .set_onmouseleave = if (implemented.set_onmouseleave) &set_onmouseleave else null,
        .set_onmousemove = if (implemented.set_onmousemove) &set_onmousemove else null,
        .set_onmouseout = if (implemented.set_onmouseout) &set_onmouseout else null,
        .set_onmouseover = if (implemented.set_onmouseover) &set_onmouseover else null,
        .set_onmouseup = if (implemented.set_onmouseup) &set_onmouseup else null,
        .set_onpaste = if (implemented.set_onpaste) &set_onpaste else null,
        .set_onpause = if (implemented.set_onpause) &set_onpause else null,
        .set_onplay = if (implemented.set_onplay) &set_onplay else null,
        .set_onplaying = if (implemented.set_onplaying) &set_onplaying else null,
        .set_onpointercancel = if (implemented.set_onpointercancel) &set_onpointercancel else null,
        .set_onpointerdown = if (implemented.set_onpointerdown) &set_onpointerdown else null,
        .set_onpointerenter = if (implemented.set_onpointerenter) &set_onpointerenter else null,
        .set_onpointerleave = if (implemented.set_onpointerleave) &set_onpointerleave else null,
        .set_onpointerlockchange = if (implemented.set_onpointerlockchange) &set_onpointerlockchange else null,
        .set_onpointerlockerror = if (implemented.set_onpointerlockerror) &set_onpointerlockerror else null,
        .set_onpointermove = if (implemented.set_onpointermove) &set_onpointermove else null,
        .set_onpointerout = if (implemented.set_onpointerout) &set_onpointerout else null,
        .set_onpointerover = if (implemented.set_onpointerover) &set_onpointerover else null,
        .set_onpointerrawupdate = if (implemented.set_onpointerrawupdate) &set_onpointerrawupdate else null,
        .set_onpointerup = if (implemented.set_onpointerup) &set_onpointerup else null,
        .set_onprerenderingchange = if (implemented.set_onprerenderingchange) &set_onprerenderingchange else null,
        .set_onprogress = if (implemented.set_onprogress) &set_onprogress else null,
        .set_onratechange = if (implemented.set_onratechange) &set_onratechange else null,
        .set_onreadystatechange = if (implemented.set_onreadystatechange) &set_onreadystatechange else null,
        .set_onreset = if (implemented.set_onreset) &set_onreset else null,
        .set_onresize = if (implemented.set_onresize) &set_onresize else null,
        .set_onresume = if (implemented.set_onresume) &set_onresume else null,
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
        .set_onvisibilitychange = if (implemented.set_onvisibilitychange) &set_onvisibilitychange else null,
        .set_onvolumechange = if (implemented.set_onvolumechange) &set_onvolumechange else null,
        .set_onwaiting = if (implemented.set_onwaiting) &set_onwaiting else null,
        .set_onwebkitanimationend = if (implemented.set_onwebkitanimationend) &set_onwebkitanimationend else null,
        .set_onwebkitanimationiteration = if (implemented.set_onwebkitanimationiteration) &set_onwebkitanimationiteration else null,
        .set_onwebkitanimationstart = if (implemented.set_onwebkitanimationstart) &set_onwebkitanimationstart else null,
        .set_onwebkittransitionend = if (implemented.set_onwebkittransitionend) &set_onwebkittransitionend else null,
        .set_onwheel = if (implemented.set_onwheel) &set_onwheel else null,
        .set_title = if (implemented.set_title) &set_title else null,
        .set_vlinkColor = if (implemented.set_vlinkColor) &set_vlinkColor else null,

        .call_adoptNode = if (implemented.call_adoptNode) &call_adoptNode else null,
        .call_append = if (implemented.call_append) &call_append else null,
        .call_ariaNotify = if (implemented.call_ariaNotify) &call_ariaNotify else null,
        .call_captureEvents = if (implemented.call_captureEvents) &call_captureEvents else null,
        .call_caretPositionFromPoint = if (implemented.call_caretPositionFromPoint) &call_caretPositionFromPoint else null,
        .call_clear = if (implemented.call_clear) &call_clear else null,
        .call_close = if (implemented.call_close) &call_close else null,
        .call_convertPointFromNode = if (implemented.call_convertPointFromNode) &call_convertPointFromNode else null,
        .call_convertQuadFromNode = if (implemented.call_convertQuadFromNode) &call_convertQuadFromNode else null,
        .call_convertRectFromNode = if (implemented.call_convertRectFromNode) &call_convertRectFromNode else null,
        .call_createAttribute = if (implemented.call_createAttribute) &call_createAttribute else null,
        .call_createAttributeNS = if (implemented.call_createAttributeNS) &call_createAttributeNS else null,
        .call_createCDATASection = if (implemented.call_createCDATASection) &call_createCDATASection else null,
        .call_createComment = if (implemented.call_createComment) &call_createComment else null,
        .call_createDocumentFragment = if (implemented.call_createDocumentFragment) &call_createDocumentFragment else null,
        .call_createElement = if (implemented.call_createElement) &call_createElement else null,
        .call_createElementNS = if (implemented.call_createElementNS) &call_createElementNS else null,
        .call_createEvent = if (implemented.call_createEvent) &call_createEvent else null,
        .call_createExpression = if (implemented.call_createExpression) &call_createExpression else null,
        .call_createNSResolver = if (implemented.call_createNSResolver) &call_createNSResolver else null,
        .call_createNodeIterator = if (implemented.call_createNodeIterator) &call_createNodeIterator else null,
        .call_createProcessingInstruction = if (implemented.call_createProcessingInstruction) &call_createProcessingInstruction else null,
        .call_createRange = if (implemented.call_createRange) &call_createRange else null,
        .call_createTextNode = if (implemented.call_createTextNode) &call_createTextNode else null,
        .call_createTreeWalker = if (implemented.call_createTreeWalker) &call_createTreeWalker else null,
        .call_elementFromPoint = if (implemented.call_elementFromPoint) &call_elementFromPoint else null,
        .call_elementsFromPoint = if (implemented.call_elementsFromPoint) &call_elementsFromPoint else null,
        .call_evaluate = if (implemented.call_evaluate) &call_evaluate else null,
        .call_execCommand = if (implemented.call_execCommand) &call_execCommand else null,
        .call_exitFullscreen = if (implemented.call_exitFullscreen) &call_exitFullscreen else null,
        .call_exitPictureInPicture = if (implemented.call_exitPictureInPicture) &call_exitPictureInPicture else null,
        .call_exitPointerLock = if (implemented.call_exitPointerLock) &call_exitPointerLock else null,
        .call_getAnimations = if (implemented.call_getAnimations) &call_getAnimations else null,
        .call_getBoxQuads = if (implemented.call_getBoxQuads) &call_getBoxQuads else null,
        .call_getElementById = if (implemented.call_getElementById) &call_getElementById else null,
        .call_getElementsByClassName = if (implemented.call_getElementsByClassName) &call_getElementsByClassName else null,
        .call_getElementsByName = if (implemented.call_getElementsByName) &call_getElementsByName else null,
        .call_getElementsByTagName = if (implemented.call_getElementsByTagName) &call_getElementsByTagName else null,
        .call_getElementsByTagNameNS = if (implemented.call_getElementsByTagNameNS) &call_getElementsByTagNameNS else null,
        .call_getSelection = if (implemented.call_getSelection) &call_getSelection else null,
        .call_hasFocus = if (implemented.call_hasFocus) &call_hasFocus else null,
        .call_hasPrivateToken = if (implemented.call_hasPrivateToken) &call_hasPrivateToken else null,
        .call_hasRedemptionRecord = if (implemented.call_hasRedemptionRecord) &call_hasRedemptionRecord else null,
        .call_hasStorageAccess = if (implemented.call_hasStorageAccess) &call_hasStorageAccess else null,
        .call_hasUnpartitionedCookieAccess = if (implemented.call_hasUnpartitionedCookieAccess) &call_hasUnpartitionedCookieAccess else null,
        .call_importNode = if (implemented.call_importNode) &call_importNode else null,
        .call_measureElement = if (implemented.call_measureElement) &call_measureElement else null,
        .call_measureText = if (implemented.call_measureText) &call_measureText else null,
        .call_moveBefore = if (implemented.call_moveBefore) &call_moveBefore else null,
        .call_open = if (implemented.call_open) &call_open else null,
        .call_prepend = if (implemented.call_prepend) &call_prepend else null,
        .call_queryCommandEnabled = if (implemented.call_queryCommandEnabled) &call_queryCommandEnabled else null,
        .call_queryCommandIndeterm = if (implemented.call_queryCommandIndeterm) &call_queryCommandIndeterm else null,
        .call_queryCommandState = if (implemented.call_queryCommandState) &call_queryCommandState else null,
        .call_queryCommandSupported = if (implemented.call_queryCommandSupported) &call_queryCommandSupported else null,
        .call_queryCommandValue = if (implemented.call_queryCommandValue) &call_queryCommandValue else null,
        .call_querySelector = if (implemented.call_querySelector) &call_querySelector else null,
        .call_querySelectorAll = if (implemented.call_querySelectorAll) &call_querySelectorAll else null,
        .call_releaseEvents = if (implemented.call_releaseEvents) &call_releaseEvents else null,
        .call_replaceChildren = if (implemented.call_replaceChildren) &call_replaceChildren else null,
        .call_requestStorageAccess = if (implemented.call_requestStorageAccess) &call_requestStorageAccess else null,
        .call_startViewTransition = if (implemented.call_startViewTransition) &call_startViewTransition else null,
        .call_write = if (implemented.call_write) &call_write else null,
        .call_writeln = if (implemented.call_writeln) &call_writeln else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("Document has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(DocumentImpl, "init") and @hasDecl(DocumentImpl, "initOwn")) @compileError("DocumentImpl defines both init and initOwn");
        if (comptime @hasDecl(DocumentImpl, "init")) return DocumentImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(DocumentImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try DocumentImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(DocumentImpl, "init")) return false;
        if (comptime @hasDecl(DocumentImpl, "construction_args")) {
            inline for (DocumentImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(DocumentImpl, "deinit") and @hasDecl(DocumentImpl, "deinitOwn")) @compileError("DocumentImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(DocumentImpl, "deinit")) return DocumentImpl.deinit(instance);
        if (comptime @hasDecl(DocumentImpl, "deinitOwn")) DocumentImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "Document")) {
            if (comptime @hasDecl(impls.Document, "installHooks")) impls.Document.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("DocumentImpl declares no call_constructor: Document's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(DocumentImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try DocumentImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try DocumentImpl.call_constructor(ctx);
        }
    }

    /// Extended attributes: [SameObject]
    pub fn get_implementation(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_implementation) @compileError("DocumentImpl declares no get_implementation: Document.implementation is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_implementation) |cached| {
            return cached;
        }
        const value = try DocumentImpl.get_implementation(instance);
        try @import("dom").same_object_cache.made(instance, value, "implementation", .per_miss);
        state.own.cached_implementation = value;
        return value;
    }

    pub fn get_URL(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_URL) @compileError("DocumentImpl declares no get_URL: Document.URL is not implemented");
        return try DocumentImpl.get_URL(instance);
    }

    pub fn get_documentURI(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_documentURI) @compileError("DocumentImpl declares no get_documentURI: Document.documentURI is not implemented");
        return try DocumentImpl.get_documentURI(instance);
    }

    pub fn get_compatMode(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_compatMode) @compileError("DocumentImpl declares no get_compatMode: Document.compatMode is not implemented");
        return try DocumentImpl.get_compatMode(instance);
    }

    pub fn get_characterSet(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_characterSet) @compileError("DocumentImpl declares no get_characterSet: Document.characterSet is not implemented");
        return try DocumentImpl.get_characterSet(instance);
    }

    pub fn get_charset(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_charset) @compileError("DocumentImpl declares no get_charset: Document.charset is not implemented");
        return try DocumentImpl.get_charset(instance);
    }

    pub fn get_inputEncoding(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_inputEncoding) @compileError("DocumentImpl declares no get_inputEncoding: Document.inputEncoding is not implemented");
        return try DocumentImpl.get_inputEncoding(instance);
    }

    pub fn get_contentType(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_contentType) @compileError("DocumentImpl declares no get_contentType: Document.contentType is not implemented");
        return try DocumentImpl.get_contentType(instance);
    }

    pub fn get_doctype(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_doctype) @compileError("DocumentImpl declares no get_doctype: Document.doctype is not implemented");
        return try DocumentImpl.get_doctype(instance);
    }

    pub fn get_documentElement(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_documentElement) @compileError("DocumentImpl declares no get_documentElement: Document.documentElement is not implemented");
        return try DocumentImpl.get_documentElement(instance);
    }

    pub fn get_rootElement(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_rootElement) @compileError("DocumentImpl declares no get_rootElement: Document.rootElement is not implemented");
        return try DocumentImpl.get_rootElement(instance);
    }

    pub fn get_namedFlows(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_namedFlows) @compileError("DocumentImpl declares no get_namedFlows: Document.namedFlows is not implemented");
        return try DocumentImpl.get_namedFlows(instance);
    }

    pub fn get_activeViewTransition(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_activeViewTransition) @compileError("DocumentImpl declares no get_activeViewTransition: Document.activeViewTransition is not implemented");
        return try DocumentImpl.get_activeViewTransition(instance);
    }

    pub fn get_scrollingElement(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_scrollingElement) @compileError("DocumentImpl declares no get_scrollingElement: Document.scrollingElement is not implemented");
        return try DocumentImpl.get_scrollingElement(instance);
    }

    /// Extended attributes: [LegacyLenientSetter]
    pub fn get_fullscreenEnabled(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_fullscreenEnabled) @compileError("DocumentImpl declares no get_fullscreenEnabled: Document.fullscreenEnabled is not implemented");
        return try DocumentImpl.get_fullscreenEnabled(instance);
    }

    /// Extended attributes: [LegacyLenientSetter]
    pub fn set_fullscreenEnabled(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [LegacyLenientSetter] - Silently do nothing (no-op setter)
        // Per WebIDL §4.3.10: The setter steps are to return.
        _ = instance;
        _ = value;
    }

    /// Extended attributes: [LegacyLenientSetter], [Unscopable]
    pub fn get_fullscreen(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_fullscreen) @compileError("DocumentImpl declares no get_fullscreen: Document.fullscreen is not implemented");
        return try DocumentImpl.get_fullscreen(instance);
    }

    /// Extended attributes: [LegacyLenientSetter], [Unscopable]
    pub fn set_fullscreen(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [LegacyLenientSetter] - Silently do nothing (no-op setter)
        // Per WebIDL §4.3.10: The setter steps are to return.
        _ = instance;
        _ = value;
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onfullscreenchange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(DocumentImpl, "get_onfullscreenchange")) return try DocumentImpl.get_onfullscreenchange(instance);
        return event_handlers.value(EventHandler, instance, "onfullscreenchange");
    }

    pub fn set_onfullscreenchange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(DocumentImpl, "set_onfullscreenchange")) return try DocumentImpl.set_onfullscreenchange(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onfullscreenchange", value);
    }

    pub fn get_onfullscreenerror(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(DocumentImpl, "get_onfullscreenerror")) return try DocumentImpl.get_onfullscreenerror(instance);
        return event_handlers.value(EventHandler, instance, "onfullscreenerror");
    }

    pub fn set_onfullscreenerror(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(DocumentImpl, "set_onfullscreenerror")) return try DocumentImpl.set_onfullscreenerror(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onfullscreenerror", value);
    }

    /// Extended attributes: [PutForwards=href], [LegacyUnforgeable]
    pub fn get_location(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_location) @compileError("DocumentImpl declares no get_location: Document.location is not implemented");
        return try DocumentImpl.get_location(instance);
    }

    /// Extended attributes: [PutForwards=href], [LegacyUnforgeable]
    pub fn set_location(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [PutForwards] - Get target object and set the forwarded property
        // Per WebIDL spec: setting 'location' forwards to 'href' on the attribute's value
        const target_opt = try get_location(instance);
        // Per WebIDL spec: if the target is null, throw TypeError
        const target = target_opt orelse return error.TypeError;

        // Use JavaScript [[Set]] semantics to set the forwarded property
        // This respects prototype chain and user-defined setters
        try runtime.setPropertyOnInstance(target, "href", value);
    }

    pub fn get_domain(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_domain) @compileError("DocumentImpl declares no get_domain: Document.domain is not implemented");
        return try DocumentImpl.get_domain(instance);
    }

    pub fn set_domain(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        if (comptime !implemented.set_domain) @compileError("DocumentImpl declares no set_domain: Document.domain is not implemented");
        try DocumentImpl.set_domain(instance, value);
    }

    pub fn get_referrer(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_referrer) @compileError("DocumentImpl declares no get_referrer: Document.referrer is not implemented");
        return try DocumentImpl.get_referrer(instance);
    }

    pub fn get_cookie(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_cookie) @compileError("DocumentImpl declares no get_cookie: Document.cookie is not implemented");
        return try DocumentImpl.get_cookie(instance);
    }

    pub fn set_cookie(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        if (comptime !implemented.set_cookie) @compileError("DocumentImpl declares no set_cookie: Document.cookie is not implemented");
        try DocumentImpl.set_cookie(instance, value);
    }

    pub fn get_lastModified(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_lastModified) @compileError("DocumentImpl declares no get_lastModified: Document.lastModified is not implemented");
        return try DocumentImpl.get_lastModified(instance);
    }

    pub fn get_readyState(instance: *runtime.Instance) anyerror!DocumentReadyState {
        if (comptime !implemented.get_readyState) @compileError("DocumentImpl declares no get_readyState: Document.readyState is not implemented");
        return try DocumentImpl.get_readyState(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_title(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_title) @compileError("DocumentImpl declares no get_title: Document.title is not implemented");
        return try DocumentImpl.get_title(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_title(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_title) @compileError("DocumentImpl declares no set_title: Document.title is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try DocumentImpl.set_title(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_dir(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_dir) @compileError("DocumentImpl declares no get_dir: Document.dir is not implemented");
        return try DocumentImpl.get_dir(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_dir(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_dir) @compileError("DocumentImpl declares no set_dir: Document.dir is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try DocumentImpl.set_dir(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_body(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_body) @compileError("DocumentImpl declares no get_body: Document.body is not implemented");
        return try DocumentImpl.get_body(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_body(instance: *runtime.Instance, value: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.set_body) @compileError("DocumentImpl declares no set_body: Document.body is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try DocumentImpl.set_body(instance, value);
    }

    pub fn get_head(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_head) @compileError("DocumentImpl declares no get_head: Document.head is not implemented");
        return try DocumentImpl.get_head(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_images(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_images) @compileError("DocumentImpl declares no get_images: Document.images is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_images) |cached| {
            if (@import("dom").same_object_cache.liveChild(cached, state.own.cached_images_generation)) return cached;
        }
        const value = try DocumentImpl.get_images(instance);
        try @import("dom").same_object_cache.madeCollection(instance, value, "images", .per_miss);
        state.own.cached_images = value;
        state.own.cached_images_generation = runtime.SlabAllocator.generationOf(value);
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_embeds(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_embeds) @compileError("DocumentImpl declares no get_embeds: Document.embeds is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_embeds) |cached| {
            if (@import("dom").same_object_cache.liveChild(cached, state.own.cached_embeds_generation)) return cached;
        }
        const value = try DocumentImpl.get_embeds(instance);
        try @import("dom").same_object_cache.madeCollection(instance, value, "embeds", .per_miss);
        state.own.cached_embeds = value;
        state.own.cached_embeds_generation = runtime.SlabAllocator.generationOf(value);
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_plugins(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_plugins) @compileError("DocumentImpl declares no get_plugins: Document.plugins is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_plugins) |cached| {
            return cached;
        }
        const value = try DocumentImpl.get_plugins(instance);
        try @import("dom").same_object_cache.made(instance, value, "plugins", .impl_keeps);
        state.own.cached_plugins = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_links(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_links) @compileError("DocumentImpl declares no get_links: Document.links is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_links) |cached| {
            if (@import("dom").same_object_cache.liveChild(cached, state.own.cached_links_generation)) return cached;
        }
        const value = try DocumentImpl.get_links(instance);
        try @import("dom").same_object_cache.madeCollection(instance, value, "links", .per_miss);
        state.own.cached_links = value;
        state.own.cached_links_generation = runtime.SlabAllocator.generationOf(value);
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_forms(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_forms) @compileError("DocumentImpl declares no get_forms: Document.forms is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_forms) |cached| {
            if (@import("dom").same_object_cache.liveChild(cached, state.own.cached_forms_generation)) return cached;
        }
        const value = try DocumentImpl.get_forms(instance);
        try @import("dom").same_object_cache.madeCollection(instance, value, "forms", .per_miss);
        state.own.cached_forms = value;
        state.own.cached_forms_generation = runtime.SlabAllocator.generationOf(value);
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_scripts(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_scripts) @compileError("DocumentImpl declares no get_scripts: Document.scripts is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_scripts) |cached| {
            if (@import("dom").same_object_cache.liveChild(cached, state.own.cached_scripts_generation)) return cached;
        }
        const value = try DocumentImpl.get_scripts(instance);
        try @import("dom").same_object_cache.madeCollection(instance, value, "scripts", .per_miss);
        state.own.cached_scripts = value;
        state.own.cached_scripts_generation = runtime.SlabAllocator.generationOf(value);
        return value;
    }

    pub fn get_currentScript(instance: *runtime.Instance) anyerror!?HTMLOrSVGScriptElement {
        if (comptime !implemented.get_currentScript) @compileError("DocumentImpl declares no get_currentScript: Document.currentScript is not implemented");
        return try DocumentImpl.get_currentScript(instance);
    }

    pub fn get_defaultView(instance: *runtime.Instance) anyerror!?WindowProxy {
        if (comptime !implemented.get_defaultView) @compileError("DocumentImpl declares no get_defaultView: Document.defaultView is not implemented");
        return try DocumentImpl.get_defaultView(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_designMode(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_designMode) @compileError("DocumentImpl declares no get_designMode: Document.designMode is not implemented");
        return try DocumentImpl.get_designMode(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_designMode(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_designMode) @compileError("DocumentImpl declares no set_designMode: Document.designMode is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try DocumentImpl.set_designMode(instance, value);
    }

    pub fn get_hidden(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_hidden) @compileError("DocumentImpl declares no get_hidden: Document.hidden is not implemented");
        return try DocumentImpl.get_hidden(instance);
    }

    pub fn get_visibilityState(instance: *runtime.Instance) anyerror!DocumentVisibilityState {
        if (comptime !implemented.get_visibilityState) @compileError("DocumentImpl declares no get_visibilityState: Document.visibilityState is not implemented");
        return try DocumentImpl.get_visibilityState(instance);
    }

    /// Extended attributes: [LegacyLenientThis]
    pub fn get_onreadystatechange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(DocumentImpl, "get_onreadystatechange")) return try DocumentImpl.get_onreadystatechange(instance);
        return event_handlers.value(EventHandler, instance, "onreadystatechange");
    }

    /// Extended attributes: [LegacyLenientThis]
    pub fn set_onreadystatechange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(DocumentImpl, "set_onreadystatechange")) return try DocumentImpl.set_onreadystatechange(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onreadystatechange", value);
    }

    pub fn get_onvisibilitychange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(DocumentImpl, "get_onvisibilitychange")) return try DocumentImpl.get_onvisibilitychange(instance);
        return event_handlers.value(EventHandler, instance, "onvisibilitychange");
    }

    pub fn set_onvisibilitychange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(DocumentImpl, "set_onvisibilitychange")) return try DocumentImpl.set_onvisibilitychange(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onvisibilitychange", value);
    }

    /// Extended attributes: [CEReactions], [LegacyNullToEmptyString]
    pub fn get_fgColor(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_fgColor) @compileError("DocumentImpl declares no get_fgColor: Document.fgColor is not implemented");
        return try DocumentImpl.get_fgColor(instance);
    }

    /// Extended attributes: [CEReactions], [LegacyNullToEmptyString]
    pub fn set_fgColor(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_fgColor) @compileError("DocumentImpl declares no set_fgColor: Document.fgColor is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try DocumentImpl.set_fgColor(instance, value);
    }

    /// Extended attributes: [CEReactions], [LegacyNullToEmptyString]
    pub fn get_linkColor(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_linkColor) @compileError("DocumentImpl declares no get_linkColor: Document.linkColor is not implemented");
        return try DocumentImpl.get_linkColor(instance);
    }

    /// Extended attributes: [CEReactions], [LegacyNullToEmptyString]
    pub fn set_linkColor(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_linkColor) @compileError("DocumentImpl declares no set_linkColor: Document.linkColor is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try DocumentImpl.set_linkColor(instance, value);
    }

    /// Extended attributes: [CEReactions], [LegacyNullToEmptyString]
    pub fn get_vlinkColor(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_vlinkColor) @compileError("DocumentImpl declares no get_vlinkColor: Document.vlinkColor is not implemented");
        return try DocumentImpl.get_vlinkColor(instance);
    }

    /// Extended attributes: [CEReactions], [LegacyNullToEmptyString]
    pub fn set_vlinkColor(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_vlinkColor) @compileError("DocumentImpl declares no set_vlinkColor: Document.vlinkColor is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try DocumentImpl.set_vlinkColor(instance, value);
    }

    /// Extended attributes: [CEReactions], [LegacyNullToEmptyString]
    pub fn get_alinkColor(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_alinkColor) @compileError("DocumentImpl declares no get_alinkColor: Document.alinkColor is not implemented");
        return try DocumentImpl.get_alinkColor(instance);
    }

    /// Extended attributes: [CEReactions], [LegacyNullToEmptyString]
    pub fn set_alinkColor(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_alinkColor) @compileError("DocumentImpl declares no set_alinkColor: Document.alinkColor is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try DocumentImpl.set_alinkColor(instance, value);
    }

    /// Extended attributes: [CEReactions], [LegacyNullToEmptyString]
    pub fn get_bgColor(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_bgColor) @compileError("DocumentImpl declares no get_bgColor: Document.bgColor is not implemented");
        return try DocumentImpl.get_bgColor(instance);
    }

    /// Extended attributes: [CEReactions], [LegacyNullToEmptyString]
    pub fn set_bgColor(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_bgColor) @compileError("DocumentImpl declares no set_bgColor: Document.bgColor is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try DocumentImpl.set_bgColor(instance, value);
    }

    /// Extended attributes: [SameObject]
    pub fn get_anchors(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_anchors) @compileError("DocumentImpl declares no get_anchors: Document.anchors is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_anchors) |cached| {
            if (@import("dom").same_object_cache.liveChild(cached, state.own.cached_anchors_generation)) return cached;
        }
        const value = try DocumentImpl.get_anchors(instance);
        try @import("dom").same_object_cache.madeCollection(instance, value, "anchors", .per_miss);
        state.own.cached_anchors = value;
        state.own.cached_anchors_generation = runtime.SlabAllocator.generationOf(value);
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_applets(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_applets) @compileError("DocumentImpl declares no get_applets: Document.applets is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_applets) |cached| {
            return cached;
        }
        const value = try DocumentImpl.get_applets(instance);
        try @import("dom").same_object_cache.made(instance, value, "applets", .per_miss);
        state.own.cached_applets = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_all(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_all) @compileError("DocumentImpl declares no get_all: Document.all is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_all) |cached| {
            return cached;
        }
        const value = try DocumentImpl.get_all(instance);
        try @import("dom").same_object_cache.made(instance, value, "all", .impl_keeps);
        state.own.cached_all = value;
        return value;
    }

    pub fn get_onfreeze(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(DocumentImpl, "get_onfreeze")) return try DocumentImpl.get_onfreeze(instance);
        return event_handlers.value(EventHandler, instance, "onfreeze");
    }

    pub fn set_onfreeze(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(DocumentImpl, "set_onfreeze")) return try DocumentImpl.set_onfreeze(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onfreeze", value);
    }

    pub fn get_onresume(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(DocumentImpl, "get_onresume")) return try DocumentImpl.get_onresume(instance);
        return event_handlers.value(EventHandler, instance, "onresume");
    }

    pub fn set_onresume(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(DocumentImpl, "set_onresume")) return try DocumentImpl.set_onresume(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onresume", value);
    }

    pub fn get_wasDiscarded(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_wasDiscarded) @compileError("DocumentImpl declares no get_wasDiscarded: Document.wasDiscarded is not implemented");
        return try DocumentImpl.get_wasDiscarded(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_permissionsPolicy(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_permissionsPolicy) @compileError("DocumentImpl declares no get_permissionsPolicy: Document.permissionsPolicy is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_permissionsPolicy) |cached| {
            return cached;
        }
        const value = try DocumentImpl.get_permissionsPolicy(instance);
        try @import("dom").same_object_cache.made(instance, value, "permissionsPolicy", .impl_keeps);
        state.own.cached_permissionsPolicy = value;
        return value;
    }

    pub fn get_pictureInPictureEnabled(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_pictureInPictureEnabled) @compileError("DocumentImpl declares no get_pictureInPictureEnabled: Document.pictureInPictureEnabled is not implemented");
        return try DocumentImpl.get_pictureInPictureEnabled(instance);
    }

    pub fn get_onpointerlockchange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(DocumentImpl, "get_onpointerlockchange")) return try DocumentImpl.get_onpointerlockchange(instance);
        return event_handlers.value(EventHandler, instance, "onpointerlockchange");
    }

    pub fn set_onpointerlockchange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(DocumentImpl, "set_onpointerlockchange")) return try DocumentImpl.set_onpointerlockchange(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onpointerlockchange", value);
    }

    pub fn get_onpointerlockerror(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(DocumentImpl, "get_onpointerlockerror")) return try DocumentImpl.get_onpointerlockerror(instance);
        return event_handlers.value(EventHandler, instance, "onpointerlockerror");
    }

    pub fn set_onpointerlockerror(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(DocumentImpl, "set_onpointerlockerror")) return try DocumentImpl.set_onpointerlockerror(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onpointerlockerror", value);
    }

    pub fn get_prerendering(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_prerendering) @compileError("DocumentImpl declares no get_prerendering: Document.prerendering is not implemented");
        return try DocumentImpl.get_prerendering(instance);
    }

    pub fn get_onprerenderingchange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(DocumentImpl, "get_onprerenderingchange")) return try DocumentImpl.get_onprerenderingchange(instance);
        return event_handlers.value(EventHandler, instance, "onprerenderingchange");
    }

    pub fn set_onprerenderingchange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(DocumentImpl, "set_onprerenderingchange")) return try DocumentImpl.set_onprerenderingchange(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onprerenderingchange", value);
    }

    /// Extended attributes: [SameObject]
    pub fn get_fragmentDirective(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_fragmentDirective) @compileError("DocumentImpl declares no get_fragmentDirective: Document.fragmentDirective is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_fragmentDirective) |cached| {
            return cached;
        }
        const value = try DocumentImpl.get_fragmentDirective(instance);
        try @import("dom").same_object_cache.made(instance, value, "fragmentDirective", .impl_keeps);
        state.own.cached_fragmentDirective = value;
        return value;
    }

    pub fn get_timeline(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_timeline) @compileError("DocumentImpl declares no get_timeline: Document.timeline is not implemented");
        return try DocumentImpl.get_timeline(instance);
    }

    /// Extended attributes: [SecureContext], [SameObject]
    pub fn get_modelContext(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_modelContext) @compileError("DocumentImpl declares no get_modelContext: Document.modelContext is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_modelContext) |cached| {
            return cached;
        }
        const value = try DocumentImpl.get_modelContext(instance);
        try @import("dom").same_object_cache.made(instance, value, "modelContext", .impl_keeps);
        state.own.cached_modelContext = value;
        return value;
    }

    pub const get_fonts = mixins.FontFaceSource.get_fonts;

    pub const get_customElementRegistry = mixins.DocumentOrShadowRoot.get_customElementRegistry;

    /// Extended attributes: [SameObject]
    pub fn get_styleSheets(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_styleSheets) |cached| {
            return cached;
        }
        const value = try mixins.DocumentOrShadowRoot.get_styleSheets(instance);
        try @import("dom").same_object_cache.made(instance, value, "styleSheets", .impl_keeps);
        state.own.cached_styleSheets = value;
        return value;
    }

    pub const get_adoptedStyleSheets = mixins.DocumentOrShadowRoot.get_adoptedStyleSheets;
    pub const set_adoptedStyleSheets = mixins.DocumentOrShadowRoot.set_adoptedStyleSheets;

    /// Extended attributes: [LegacyLenientSetter]
    pub const get_fullscreenElement = mixins.DocumentOrShadowRoot.get_fullscreenElement;
    pub const set_fullscreenElement = mixins.DocumentOrShadowRoot.set_fullscreenElement;

    pub const get_activeElement = mixins.DocumentOrShadowRoot.get_activeElement;

    pub const get_pictureInPictureElement = mixins.DocumentOrShadowRoot.get_pictureInPictureElement;

    pub const get_pointerLockElement = mixins.DocumentOrShadowRoot.get_pointerLockElement;

    /// Extended attributes: [SameObject]
    pub fn get_children(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_children) |cached| {
            if (@import("dom").same_object_cache.liveChild(cached, state.own.cached_children_generation)) return cached;
        }
        const value = try mixins.ParentNode.get_children(instance);
        try @import("dom").same_object_cache.madeCollection(instance, value, "children", .per_miss);
        state.own.cached_children = value;
        state.own.cached_children_generation = runtime.SlabAllocator.generationOf(value);
        return value;
    }

    pub const get_firstElementChild = mixins.ParentNode.get_firstElementChild;

    pub const get_lastElementChild = mixins.ParentNode.get_lastElementChild;

    pub const get_childElementCount = mixins.ParentNode.get_childElementCount;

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

    pub fn call_getter(instance: *runtime.Instance, name: runtime.DOMString) anyerror!runtime.JSValue {
        if (comptime @hasDecl(DocumentImpl, "call_getter")) {
            return try DocumentImpl.call_getter(instance, name);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_clear(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_clear) @compileError("DocumentImpl declares no call_clear: Document.clear is not implemented");
        return try DocumentImpl.call_clear(instance);
    }

    pub const call_getElementById = mixins.NonElementParentNode.call_getElementById;

    /// Extended attributes: [CEReactions]
    pub fn call_open(instance: *runtime.Instance, unused1: webidl.Opt(runtime.DOMString), unused2: webidl.Opt(runtime.DOMString)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_open) @compileError("DocumentImpl declares no call_open: Document.open is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);

        const result = DocumentImpl.call_open(instance, unused1, unused2) catch |err| {
            runtime.CEReactions.end(ce_scope);
            return err;
        };
        // A result the reactions freed (its realm ended) is not returned.
        const result_generation = runtime.SlabAllocator.generationOf(result);
        runtime.CEReactions.end(ce_scope);
        if (runtime.SlabAllocator.generationOf(result) != result_generation) return error.InvalidStateError;
        return result;
    }

    pub fn call_elementsFromPoint(instance: *runtime.Instance, x: f64, y: f64) anyerror!runtime.JSValue {
        if (comptime !implemented.call_elementsFromPoint) @compileError("DocumentImpl declares no call_elementsFromPoint: Document.elementsFromPoint is not implemented");

        return try DocumentImpl.call_elementsFromPoint(instance, x, y);
    }

    pub fn call_static_parseHTMLUnsafe(instance: *runtime.Instance, html: TrustedHTMLOrDOMString, options: webidl.Opt(ParseHTMLUnsafeOptionsOrTrustedHTMLParserOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_static_parseHTMLUnsafe) @compileError("DocumentImpl declares no call_static_parseHTMLUnsafe: Document.parseHTMLUnsafe is not implemented");

        return try DocumentImpl.call_static_parseHTMLUnsafe(instance, html, options);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_writeln(instance: *runtime.Instance, text: []const TrustedHTMLOrDOMString) anyerror!void {
        if (comptime !implemented.call_writeln) @compileError("DocumentImpl declares no call_writeln: Document.writeln is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try DocumentImpl.call_writeln(instance, text);
    }

    pub fn call_exitPointerLock(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_exitPointerLock) @compileError("DocumentImpl declares no call_exitPointerLock: Document.exitPointerLock is not implemented");
        return try DocumentImpl.call_exitPointerLock(instance);
    }

    pub fn call_hasFocus(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.call_hasFocus) @compileError("DocumentImpl declares no call_hasFocus: Document.hasFocus is not implemented");
        return try DocumentImpl.call_hasFocus(instance);
    }

    pub const call_append = mixins.ParentNode.call_append;

    pub fn call_queryCommandSupported(instance: *runtime.Instance, commandId: runtime.DOMString) anyerror!bool {
        if (comptime !implemented.call_queryCommandSupported) @compileError("DocumentImpl declares no call_queryCommandSupported: Document.queryCommandSupported is not implemented");

        return try DocumentImpl.call_queryCommandSupported(instance, commandId);
    }

    pub const call_getBoxQuads = mixins.GeometryUtils.call_getBoxQuads;

    /// Extended attributes: [NewObject]
    pub fn call_createTreeWalker(instance: *runtime.Instance, root: *runtime.Instance, whatToShow: webidl.Opt(u32), filter: webidl.Opt(?runtime.BorrowedCallbackInterface)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createTreeWalker) @compileError("DocumentImpl declares no call_createTreeWalker: Document.createTreeWalker is not implemented");
        // [NewObject] - Caller owns the returned object

        return try DocumentImpl.call_createTreeWalker(instance, root, whatToShow, filter);
    }

    pub fn call_static_parseHTML(instance: *runtime.Instance, html: runtime.DOMString, options: webidl.Opt(SetHTMLOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_static_parseHTML) @compileError("DocumentImpl declares no call_static_parseHTML: Document.parseHTML is not implemented");

        return try DocumentImpl.call_static_parseHTML(instance, html, options);
    }

    pub const call_createNSResolver = mixins.XPathEvaluatorBase.call_createNSResolver;

    /// Extended attributes: [CEReactions], [NewObject]
    pub fn call_createElementNS(instance: *runtime.Instance, namespace: ?runtime.DOMString, qualifiedName: runtime.DOMString, options: webidl.Opt(DOMStringOrElementCreationOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createElementNS) @compileError("DocumentImpl declares no call_createElementNS: Document.createElementNS is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        // [NewObject] - Caller owns the returned object

        const result = DocumentImpl.call_createElementNS(instance, namespace, qualifiedName, options) catch |err| {
            runtime.CEReactions.end(ce_scope);
            return err;
        };
        // A result the reactions freed (its realm ended) is not returned.
        const result_generation = runtime.SlabAllocator.generationOf(result);
        runtime.CEReactions.end(ce_scope);
        if (runtime.SlabAllocator.generationOf(result) != result_generation) return error.InvalidStateError;
        return result;
    }

    pub fn call_measureElement(instance: *runtime.Instance, element: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_measureElement) @compileError("DocumentImpl declares no call_measureElement: Document.measureElement is not implemented");

        return try DocumentImpl.call_measureElement(instance, element);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_close(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_close) @compileError("DocumentImpl declares no call_close: Document.close is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try DocumentImpl.call_close(instance);
    }

    pub fn call_getElementsByClassName(instance: *runtime.Instance, classNames: runtime.DOMString) anyerror!*runtime.Instance {
        if (comptime !implemented.call_getElementsByClassName) @compileError("DocumentImpl declares no call_getElementsByClassName: Document.getElementsByClassName is not implemented");

        return try DocumentImpl.call_getElementsByClassName(instance, classNames);
    }

    pub const call_convertQuadFromNode = mixins.GeometryUtils.call_convertQuadFromNode;

    /// Extended attributes: [NewObject]
    pub fn call_createEvent(instance: *runtime.Instance, interface: runtime.DOMString) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createEvent) @compileError("DocumentImpl declares no call_createEvent: Document.createEvent is not implemented");
        // [NewObject] - Caller owns the returned object

        return try DocumentImpl.call_createEvent(instance, interface);
    }

    /// Extended attributes: [NewObject]
    pub fn call_exitPictureInPicture(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_exitPictureInPicture) @compileError("DocumentImpl declares no call_exitPictureInPicture: Document.exitPictureInPicture is not implemented");
        // [NewObject] - Caller owns the returned object
        return try DocumentImpl.call_exitPictureInPicture(instance);
    }

    /// Extended attributes: [CEReactions], [NewObject]
    pub fn call_createElement(instance: *runtime.Instance, localName: runtime.DOMString, options: webidl.Opt(DOMStringOrElementCreationOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createElement) @compileError("DocumentImpl declares no call_createElement: Document.createElement is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        // [NewObject] - Caller owns the returned object

        const result = DocumentImpl.call_createElement(instance, localName, options) catch |err| {
            runtime.CEReactions.end(ce_scope);
            return err;
        };
        // A result the reactions freed (its realm ended) is not returned.
        const result_generation = runtime.SlabAllocator.generationOf(result);
        runtime.CEReactions.end(ce_scope);
        if (runtime.SlabAllocator.generationOf(result) != result_generation) return error.InvalidStateError;
        return result;
    }

    pub fn call_hasRedemptionRecord(instance: *runtime.Instance, issuer: runtime.USVString) anyerror!runtime.JSValue {
        if (comptime !implemented.call_hasRedemptionRecord) @compileError("DocumentImpl declares no call_hasRedemptionRecord: Document.hasRedemptionRecord is not implemented");

        return try DocumentImpl.call_hasRedemptionRecord(instance, issuer);
    }

    pub fn call_startViewTransition(instance: *runtime.Instance, callbackOptions: webidl.Opt(ViewTransitionUpdateCallbackOrStartViewTransitionOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_startViewTransition) @compileError("DocumentImpl declares no call_startViewTransition: Document.startViewTransition is not implemented");

        return try DocumentImpl.call_startViewTransition(instance, callbackOptions);
    }

    pub const call_querySelector = mixins.ParentNode.call_querySelector;

    pub fn call_getElementsByTagName(instance: *runtime.Instance, qualifiedName: runtime.DOMString) anyerror!*runtime.Instance {
        if (comptime !implemented.call_getElementsByTagName) @compileError("DocumentImpl declares no call_getElementsByTagName: Document.getElementsByTagName is not implemented");

        return try DocumentImpl.call_getElementsByTagName(instance, qualifiedName);
    }

    pub fn call_measureText(instance: *runtime.Instance, text: runtime.DOMString, styleMap: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_measureText) @compileError("DocumentImpl declares no call_measureText: Document.measureText is not implemented");

        return try DocumentImpl.call_measureText(instance, text, styleMap);
    }

    /// Extended attributes: [NewObject]
    pub fn call_createAttribute(instance: *runtime.Instance, localName: runtime.DOMString) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createAttribute) @compileError("DocumentImpl declares no call_createAttribute: Document.createAttribute is not implemented");
        // [NewObject] - Caller owns the returned object

        return try DocumentImpl.call_createAttribute(instance, localName);
    }

    /// Extended attributes: [NewObject]
    pub fn call_createComment(instance: *runtime.Instance, data: runtime.DOMString) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createComment) @compileError("DocumentImpl declares no call_createComment: Document.createComment is not implemented");
        // [NewObject] - Caller owns the returned object

        return try DocumentImpl.call_createComment(instance, data);
    }

    /// Extended attributes: [NewObject]
    pub fn call_createTextNode(instance: *runtime.Instance, data: runtime.DOMString) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createTextNode) @compileError("DocumentImpl declares no call_createTextNode: Document.createTextNode is not implemented");
        // [NewObject] - Caller owns the returned object

        return try DocumentImpl.call_createTextNode(instance, data);
    }

    pub const call_querySelectorAll = mixins.ParentNode.call_querySelectorAll;

    pub fn call_elementFromPoint(instance: *runtime.Instance, x: f64, y: f64) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_elementFromPoint) @compileError("DocumentImpl declares no call_elementFromPoint: Document.elementFromPoint is not implemented");

        return try DocumentImpl.call_elementFromPoint(instance, x, y);
    }

    pub fn call_queryCommandState(instance: *runtime.Instance, commandId: runtime.DOMString) anyerror!bool {
        if (comptime !implemented.call_queryCommandState) @compileError("DocumentImpl declares no call_queryCommandState: Document.queryCommandState is not implemented");

        return try DocumentImpl.call_queryCommandState(instance, commandId);
    }

    /// Extended attributes: [NewObject]
    pub fn call_createRange(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createRange) @compileError("DocumentImpl declares no call_createRange: Document.createRange is not implemented");
        // [NewObject] - Caller owns the returned object
        return try DocumentImpl.call_createRange(instance);
    }

    pub fn call_queryCommandEnabled(instance: *runtime.Instance, commandId: runtime.DOMString) anyerror!bool {
        if (comptime !implemented.call_queryCommandEnabled) @compileError("DocumentImpl declares no call_queryCommandEnabled: Document.queryCommandEnabled is not implemented");

        return try DocumentImpl.call_queryCommandEnabled(instance, commandId);
    }

    /// Extended attributes: [NewObject]
    pub fn call_createAttributeNS(instance: *runtime.Instance, namespace: ?runtime.DOMString, qualifiedName: runtime.DOMString) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createAttributeNS) @compileError("DocumentImpl declares no call_createAttributeNS: Document.createAttributeNS is not implemented");
        // [NewObject] - Caller owns the returned object

        return try DocumentImpl.call_createAttributeNS(instance, namespace, qualifiedName);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_adoptNode(instance: *runtime.Instance, node: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_adoptNode) @compileError("DocumentImpl declares no call_adoptNode: Document.adoptNode is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);

        const result = DocumentImpl.call_adoptNode(instance, node) catch |err| {
            runtime.CEReactions.end(ce_scope);
            return err;
        };
        // A result the reactions freed (its realm ended) is not returned.
        const result_generation = runtime.SlabAllocator.generationOf(result);
        runtime.CEReactions.end(ce_scope);
        if (runtime.SlabAllocator.generationOf(result) != result_generation) return error.InvalidStateError;
        return result;
    }

    /// Extended attributes: [CEReactions]
    pub fn call_write(instance: *runtime.Instance, text: []const TrustedHTMLOrDOMString) anyerror!void {
        if (comptime !implemented.call_write) @compileError("DocumentImpl declares no call_write: Document.write is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try DocumentImpl.call_write(instance, text);
    }

    pub fn call_hasStorageAccess(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_hasStorageAccess) @compileError("DocumentImpl declares no call_hasStorageAccess: Document.hasStorageAccess is not implemented");
        return try DocumentImpl.call_hasStorageAccess(instance);
    }

    pub fn call_caretPositionFromPoint(instance: *runtime.Instance, x: f64, y: f64, options: webidl.Opt(CaretPositionFromPointOptions)) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_caretPositionFromPoint) @compileError("DocumentImpl declares no call_caretPositionFromPoint: Document.caretPositionFromPoint is not implemented");

        return try DocumentImpl.call_caretPositionFromPoint(instance, x, y, options);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_execCommand(instance: *runtime.Instance, commandId: runtime.DOMString, showUI: webidl.Opt(bool), value: webidl.Opt(TrustedHTMLOrDOMString)) anyerror!bool {
        if (comptime !implemented.call_execCommand) @compileError("DocumentImpl declares no call_execCommand: Document.execCommand is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try DocumentImpl.call_execCommand(instance, commandId, showUI, value);
    }

    /// Extended attributes: [NewObject]
    pub fn call_createNodeIterator(instance: *runtime.Instance, root: *runtime.Instance, whatToShow: webidl.Opt(u32), filter: webidl.Opt(?runtime.BorrowedCallbackInterface)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createNodeIterator) @compileError("DocumentImpl declares no call_createNodeIterator: Document.createNodeIterator is not implemented");
        // [NewObject] - Caller owns the returned object

        return try DocumentImpl.call_createNodeIterator(instance, root, whatToShow, filter);
    }

    pub fn call_captureEvents(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_captureEvents) @compileError("DocumentImpl declares no call_captureEvents: Document.captureEvents is not implemented");
        return try DocumentImpl.call_captureEvents(instance);
    }

    pub fn call_releaseEvents(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_releaseEvents) @compileError("DocumentImpl declares no call_releaseEvents: Document.releaseEvents is not implemented");
        return try DocumentImpl.call_releaseEvents(instance);
    }

    pub fn call_requestStorageAccess(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_requestStorageAccess) @compileError("DocumentImpl declares no call_requestStorageAccess: Document.requestStorageAccess is not implemented");
        return try DocumentImpl.call_requestStorageAccess(instance);
    }

    pub fn call_exitFullscreen(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_exitFullscreen) @compileError("DocumentImpl declares no call_exitFullscreen: Document.exitFullscreen is not implemented");
        return try DocumentImpl.call_exitFullscreen(instance);
    }

    pub fn call_getElementsByTagNameNS(instance: *runtime.Instance, namespace: ?runtime.DOMString, localName: runtime.DOMString) anyerror!*runtime.Instance {
        if (comptime !implemented.call_getElementsByTagNameNS) @compileError("DocumentImpl declares no call_getElementsByTagNameNS: Document.getElementsByTagNameNS is not implemented");

        return try DocumentImpl.call_getElementsByTagNameNS(instance, namespace, localName);
    }

    pub fn call_getElementsByName(instance: *runtime.Instance, elementName: runtime.DOMString) anyerror!*runtime.Instance {
        if (comptime !implemented.call_getElementsByName) @compileError("DocumentImpl declares no call_getElementsByName: Document.getElementsByName is not implemented");

        return try DocumentImpl.call_getElementsByName(instance, elementName);
    }

    pub fn call_hasPrivateToken(instance: *runtime.Instance, issuer: runtime.USVString) anyerror!runtime.JSValue {
        if (comptime !implemented.call_hasPrivateToken) @compileError("DocumentImpl declares no call_hasPrivateToken: Document.hasPrivateToken is not implemented");

        return try DocumentImpl.call_hasPrivateToken(instance, issuer);
    }

    pub const call_convertRectFromNode = mixins.GeometryUtils.call_convertRectFromNode;

    pub fn call_queryCommandIndeterm(instance: *runtime.Instance, commandId: runtime.DOMString) anyerror!bool {
        if (comptime !implemented.call_queryCommandIndeterm) @compileError("DocumentImpl declares no call_queryCommandIndeterm: Document.queryCommandIndeterm is not implemented");

        return try DocumentImpl.call_queryCommandIndeterm(instance, commandId);
    }

    /// Extended attributes: [NewObject]
    pub fn call_createCDATASection(instance: *runtime.Instance, data: runtime.DOMString) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createCDATASection) @compileError("DocumentImpl declares no call_createCDATASection: Document.createCDATASection is not implemented");
        // [NewObject] - Caller owns the returned object

        return try DocumentImpl.call_createCDATASection(instance, data);
    }

    pub fn call_hasUnpartitionedCookieAccess(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_hasUnpartitionedCookieAccess) @compileError("DocumentImpl declares no call_hasUnpartitionedCookieAccess: Document.hasUnpartitionedCookieAccess is not implemented");
        return try DocumentImpl.call_hasUnpartitionedCookieAccess(instance);
    }

    pub const call_convertPointFromNode = mixins.GeometryUtils.call_convertPointFromNode;

    /// Extended attributes: [CEReactions], [NewObject]
    pub fn call_importNode(instance: *runtime.Instance, node: *runtime.Instance, options: webidl.Opt(BooleanOrImportNodeOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_importNode) @compileError("DocumentImpl declares no call_importNode: Document.importNode is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        // [NewObject] - Caller owns the returned object

        const result = DocumentImpl.call_importNode(instance, node, options) catch |err| {
            runtime.CEReactions.end(ce_scope);
            return err;
        };
        // A result the reactions freed (its realm ended) is not returned.
        const result_generation = runtime.SlabAllocator.generationOf(result);
        runtime.CEReactions.end(ce_scope);
        if (runtime.SlabAllocator.generationOf(result) != result_generation) return error.InvalidStateError;
        return result;
    }

    pub const call_replaceChildren = mixins.ParentNode.call_replaceChildren;

    pub const call_ariaNotify = mixins.ARIANotifyMixin.call_ariaNotify;

    pub fn call_getSelection(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_getSelection) @compileError("DocumentImpl declares no call_getSelection: Document.getSelection is not implemented");
        return try DocumentImpl.call_getSelection(instance);
    }

    pub fn call_queryCommandValue(instance: *runtime.Instance, commandId: runtime.DOMString) anyerror!runtime.DOMString {
        if (comptime !implemented.call_queryCommandValue) @compileError("DocumentImpl declares no call_queryCommandValue: Document.queryCommandValue is not implemented");

        return try DocumentImpl.call_queryCommandValue(instance, commandId);
    }

    pub const call_evaluate = mixins.XPathEvaluatorBase.call_evaluate;

    pub const call_prepend = mixins.ParentNode.call_prepend;

    pub const call_getAnimations = mixins.DocumentOrShadowRoot.call_getAnimations;

    /// Extended attributes: [NewObject]
    pub fn call_createDocumentFragment(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createDocumentFragment) @compileError("DocumentImpl declares no call_createDocumentFragment: Document.createDocumentFragment is not implemented");
        // [NewObject] - Caller owns the returned object
        return try DocumentImpl.call_createDocumentFragment(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_createProcessingInstruction(instance: *runtime.Instance, target: runtime.DOMString, data: runtime.DOMString) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createProcessingInstruction) @compileError("DocumentImpl declares no call_createProcessingInstruction: Document.createProcessingInstruction is not implemented");
        // [NewObject] - Caller owns the returned object

        return try DocumentImpl.call_createProcessingInstruction(instance, target, data);
    }

    pub const call_moveBefore = mixins.ParentNode.call_moveBefore;

    pub const call_createExpression = mixins.XPathEvaluatorBase.call_createExpression;

    pub fn call_open__1(instance: *runtime.Instance, url: runtime.USVString, name: runtime.DOMString, features: runtime.DOMString) anyerror!?WindowProxy {
        if (comptime @hasDecl(DocumentImpl, "call_open__1")) {
            return try DocumentImpl.call_open__1(instance, url, name, features);
        } else {
            return error.NotImplemented;
        }
    }

    /// WebIDL overload sets: every overload of each overloaded operation,
    /// in IDL order, for the overload resolution algorithm
    /// (webidl.overload_resolution). The binding is installed for the first
    /// overload and forwards to the one the arguments select.
    pub const overloads = .{
        .{ "open", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_open", .args = &.{ .{ .kinds = &.{.string}, .optionality = .optional }, .{ .kinds = &.{.string}, .optionality = .optional } } },
            .{ .function = "call_open__1", .implemented = @hasDecl(DocumentImpl, "call_open__1"), .args = &.{ .{ .kinds = &.{.string} }, .{ .kinds = &.{.string} }, .{ .kinds = &.{.string} } } },
        } },
    };

    /// WebIDL [LegacyNullToEmptyString]: the values null converts to "" for
    /// (bit i = argument i; an attribute setter's value is bit 0).
    pub const legacy_null_to_empty = .{
        .{ "set_fgColor", 0b1 },
        .{ "set_linkColor", 0b1 },
        .{ "set_vlinkColor", 0b1 },
        .{ "set_alinkColor", 0b1 },
        .{ "set_bgColor", 0b1 },
    };

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onfullscreenchange", "set_onfullscreenerror", "set_onreadystatechange", "set_onvisibilitychange", "set_onfreeze", "set_onresume", "set_onpointerlockchange", "set_onpointerlockerror", "set_onprerenderingchange", "set_onabort", "set_onauxclick", "set_onbeforeinput", "set_onbeforematch", "set_onbeforetoggle", "set_onblur", "set_oncancel", "set_oncanplay", "set_oncanplaythrough", "set_onchange", "set_onclick", "set_onclose", "set_oncommand", "set_oncontextlost", "set_oncontextmenu", "set_oncontextrestored", "set_oncopy", "set_oncuechange", "set_oncut", "set_ondblclick", "set_ondrag", "set_ondragend", "set_ondragenter", "set_ondragleave", "set_ondragover", "set_ondragstart", "set_ondrop", "set_ondurationchange", "set_onemptied", "set_onended", "set_onerror", "set_onfocus", "set_onformdata", "set_oninput", "set_oninvalid", "set_onkeydown", "set_onkeypress", "set_onkeyup", "set_onload", "set_onloadeddata", "set_onloadedmetadata", "set_onloadstart", "set_onmousedown", "set_onmouseenter", "set_onmouseleave", "set_onmousemove", "set_onmouseout", "set_onmouseover", "set_onmouseup", "set_onpaste", "set_onpause", "set_onplay", "set_onplaying", "set_onprogress", "set_onratechange", "set_onreset", "set_onresize", "set_onscroll", "set_onscrollend", "set_onsecuritypolicyviolation", "set_onseeked", "set_onseeking", "set_onselect", "set_onslotchange", "set_onstalled", "set_onsubmit", "set_onsuspend", "set_ontimeupdate", "set_ontoggle", "set_onvolumechange", "set_onwaiting", "set_onwebkitanimationend", "set_onwebkitanimationiteration", "set_onwebkitanimationstart", "set_onwebkittransitionend", "set_onwheel", "set_onanimationstart", "set_onanimationiteration", "set_onanimationend", "set_onanimationcancel", "set_onsnapchanged", "set_onsnapchanging", "set_ontransitionrun", "set_ontransitionstart", "set_ontransitionend", "set_ontransitioncancel", "set_onfencedtreeclick", "set_oninstallresult", "set_onpointerover", "set_onpointerenter", "set_onpointerdown", "set_onpointermove", "set_onpointerrawupdate", "set_onpointerup", "set_onpointercancel", "set_onpointerout", "set_onpointerleave", "set_ongotpointercapture", "set_onlostpointercapture", "set_onselectstart", "set_onselectionchange", "set_ontouchstart", "set_ontouchend", "set_ontouchmove", "set_ontouchcancel", "set_onbeforexrselect" };

    /// WebIDL `double` and `float` (not `unrestricted`): the values NaN and
    /// the infinities throw a TypeError for (bit i = argument i; an attribute
    /// setter's value is bit 0).
    pub const restricted_floats = .{
        .{ "call_elementsFromPoint", 0b11 },
        .{ "call_elementFromPoint", 0b11 },
        .{ "call_caretPositionFromPoint", 0b11 },
    };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "set_body", 0, "HTMLElement" },
        .{ "call_createTreeWalker", 0, "Node" },
        .{ "call_createNSResolver", 0, "Node" },
        .{ "call_measureElement", 0, "Element" },
        .{ "call_measureText", 1, "StylePropertyMapReadOnly" },
        .{ "call_adoptNode", 0, "Node" },
        .{ "call_createNodeIterator", 0, "Node" },
        .{ "call_convertRectFromNode", 0, "DOMRectReadOnly" },
        .{ "call_importNode", 0, "Node" },
        .{ "call_evaluate", 1, "Node" },
        .{ "call_evaluate", 4, "XPathResult" },
        .{ "call_moveBefore", 0, "Node" },
        .{ "call_moveBefore", 1, "Node" },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_exitPictureInPicture",
        "call_hasRedemptionRecord",
        "call_hasStorageAccess",
        "call_requestStorageAccess",
        "call_exitFullscreen",
        "call_hasPrivateToken",
        "call_hasUnpartitionedCookieAccess",
    };

    /// WebIDL [NewObject] operations: a new platform object per call, which
    /// the binding frees itself when it cannot wrap it.
    pub const new_object_operations = .{
        "call_createTreeWalker",
        "call_createElementNS",
        "call_createEvent",
        "call_createElement",
        "call_createAttribute",
        "call_createComment",
        "call_createTextNode",
        "call_querySelectorAll",
        "call_createRange",
        "call_createAttributeNS",
        "call_createNodeIterator",
        "call_createCDATASection",
        "call_importNode",
        "call_createDocumentFragment",
        "call_createProcessingInstruction",
        "call_createExpression",
    };

    /// HTML [CEReactions]: the functions that run a custom element reactions
    /// bracket - the binding dispatches each in a catch scope, where
    /// engine.withPendingExceptionSetAside sets aside what the member leaves
    /// pending.
    pub const ce_reactions = .{
        "set_title",
        "set_dir",
        "set_body",
        "set_designMode",
        "set_fgColor",
        "set_linkColor",
        "set_vlinkColor",
        "set_alinkColor",
        "set_bgColor",
        "call_open",
        "call_writeln",
        "call_append",
        "call_createElementNS",
        "call_close",
        "call_createElement",
        "call_adoptNode",
        "call_write",
        "call_execCommand",
        "call_importNode",
        "call_replaceChildren",
        "call_prepend",
        "call_moveBefore",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_implementation = @hasDecl(DocumentImpl, "get_implementation"),
        .get_URL = @hasDecl(DocumentImpl, "get_URL"),
        .get_documentURI = @hasDecl(DocumentImpl, "get_documentURI"),
        .get_compatMode = @hasDecl(DocumentImpl, "get_compatMode"),
        .get_characterSet = @hasDecl(DocumentImpl, "get_characterSet"),
        .get_charset = @hasDecl(DocumentImpl, "get_charset"),
        .get_inputEncoding = @hasDecl(DocumentImpl, "get_inputEncoding"),
        .get_contentType = @hasDecl(DocumentImpl, "get_contentType"),
        .get_doctype = @hasDecl(DocumentImpl, "get_doctype"),
        .get_documentElement = @hasDecl(DocumentImpl, "get_documentElement"),
        .get_rootElement = @hasDecl(DocumentImpl, "get_rootElement"),
        .get_namedFlows = false, // DocumentImpl.get_namedFlows is a NotImplemented stub
        .get_activeViewTransition = @hasDecl(DocumentImpl, "get_activeViewTransition"),
        .get_scrollingElement = @hasDecl(DocumentImpl, "get_scrollingElement"),
        .get_fullscreenEnabled = @hasDecl(DocumentImpl, "get_fullscreenEnabled"),
        .set_fullscreenEnabled = @hasDecl(DocumentImpl, "get_fullscreenEnabled"),
        .get_fullscreen = @hasDecl(DocumentImpl, "get_fullscreen"),
        .set_fullscreen = @hasDecl(DocumentImpl, "get_fullscreen"),
        .get_onfullscreenchange = true,
        .set_onfullscreenchange = true,
        .get_onfullscreenerror = true,
        .set_onfullscreenerror = true,
        .get_location = @hasDecl(DocumentImpl, "get_location"),
        .set_location = @hasDecl(DocumentImpl, "get_location"),
        .get_domain = @hasDecl(DocumentImpl, "get_domain"),
        .set_domain = @hasDecl(DocumentImpl, "set_domain"),
        .get_referrer = @hasDecl(DocumentImpl, "get_referrer"),
        .get_cookie = @hasDecl(DocumentImpl, "get_cookie"),
        .set_cookie = @hasDecl(DocumentImpl, "set_cookie"),
        .get_lastModified = @hasDecl(DocumentImpl, "get_lastModified"),
        .get_readyState = @hasDecl(DocumentImpl, "get_readyState"),
        .get_title = @hasDecl(DocumentImpl, "get_title"),
        .set_title = @hasDecl(DocumentImpl, "set_title"),
        .get_dir = @hasDecl(DocumentImpl, "get_dir"),
        .set_dir = @hasDecl(DocumentImpl, "set_dir"),
        .get_body = @hasDecl(DocumentImpl, "get_body"),
        .set_body = @hasDecl(DocumentImpl, "set_body"),
        .get_head = @hasDecl(DocumentImpl, "get_head"),
        .get_images = @hasDecl(DocumentImpl, "get_images"),
        .get_embeds = @hasDecl(DocumentImpl, "get_embeds"),
        .get_plugins = @hasDecl(DocumentImpl, "get_plugins"),
        .get_links = @hasDecl(DocumentImpl, "get_links"),
        .get_forms = @hasDecl(DocumentImpl, "get_forms"),
        .get_scripts = @hasDecl(DocumentImpl, "get_scripts"),
        .get_currentScript = @hasDecl(DocumentImpl, "get_currentScript"),
        .get_defaultView = @hasDecl(DocumentImpl, "get_defaultView"),
        .get_designMode = @hasDecl(DocumentImpl, "get_designMode"),
        .set_designMode = @hasDecl(DocumentImpl, "set_designMode"),
        .get_hidden = @hasDecl(DocumentImpl, "get_hidden"),
        .get_visibilityState = @hasDecl(DocumentImpl, "get_visibilityState"),
        .get_onreadystatechange = true,
        .set_onreadystatechange = true,
        .get_onvisibilitychange = true,
        .set_onvisibilitychange = true,
        .get_fgColor = @hasDecl(DocumentImpl, "get_fgColor"),
        .set_fgColor = @hasDecl(DocumentImpl, "set_fgColor"),
        .get_linkColor = @hasDecl(DocumentImpl, "get_linkColor"),
        .set_linkColor = @hasDecl(DocumentImpl, "set_linkColor"),
        .get_vlinkColor = @hasDecl(DocumentImpl, "get_vlinkColor"),
        .set_vlinkColor = @hasDecl(DocumentImpl, "set_vlinkColor"),
        .get_alinkColor = @hasDecl(DocumentImpl, "get_alinkColor"),
        .set_alinkColor = @hasDecl(DocumentImpl, "set_alinkColor"),
        .get_bgColor = @hasDecl(DocumentImpl, "get_bgColor"),
        .set_bgColor = @hasDecl(DocumentImpl, "set_bgColor"),
        .get_anchors = @hasDecl(DocumentImpl, "get_anchors"),
        .get_applets = @hasDecl(DocumentImpl, "get_applets"),
        .get_all = @hasDecl(DocumentImpl, "get_all"),
        .get_onfreeze = true,
        .set_onfreeze = true,
        .get_onresume = true,
        .set_onresume = true,
        .get_wasDiscarded = @hasDecl(DocumentImpl, "get_wasDiscarded"),
        .get_permissionsPolicy = false, // DocumentImpl.get_permissionsPolicy is a NotImplemented stub
        .get_pictureInPictureEnabled = @hasDecl(DocumentImpl, "get_pictureInPictureEnabled"),
        .get_onpointerlockchange = true,
        .set_onpointerlockchange = true,
        .get_onpointerlockerror = true,
        .set_onpointerlockerror = true,
        .get_prerendering = @hasDecl(DocumentImpl, "get_prerendering"),
        .get_onprerenderingchange = true,
        .set_onprerenderingchange = true,
        .get_fragmentDirective = false, // DocumentImpl.get_fragmentDirective is a NotImplemented stub
        .get_timeline = @hasDecl(DocumentImpl, "get_timeline"),
        .get_modelContext = false, // DocumentImpl.get_modelContext is a NotImplemented stub
        .get_fonts = mixins.FontFaceSource.implemented.get_fonts,
        .get_customElementRegistry = mixins.DocumentOrShadowRoot.implemented.get_customElementRegistry,
        .get_styleSheets = mixins.DocumentOrShadowRoot.implemented.get_styleSheets,
        .get_adoptedStyleSheets = mixins.DocumentOrShadowRoot.implemented.get_adoptedStyleSheets,
        .set_adoptedStyleSheets = mixins.DocumentOrShadowRoot.implemented.set_adoptedStyleSheets,
        .get_fullscreenElement = mixins.DocumentOrShadowRoot.implemented.get_fullscreenElement,
        .set_fullscreenElement = mixins.DocumentOrShadowRoot.implemented.set_fullscreenElement,
        .get_activeElement = mixins.DocumentOrShadowRoot.implemented.get_activeElement,
        .get_pictureInPictureElement = mixins.DocumentOrShadowRoot.implemented.get_pictureInPictureElement,
        .get_pointerLockElement = mixins.DocumentOrShadowRoot.implemented.get_pointerLockElement,
        .get_children = mixins.ParentNode.implemented.get_children,
        .get_firstElementChild = mixins.ParentNode.implemented.get_firstElementChild,
        .get_lastElementChild = mixins.ParentNode.implemented.get_lastElementChild,
        .get_childElementCount = mixins.ParentNode.implemented.get_childElementCount,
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
        .call_clear = @hasDecl(DocumentImpl, "call_clear"),
        .call_getElementById = mixins.NonElementParentNode.implemented.call_getElementById,
        .call_open = webidl.exposure.overloadSet("Document", "open", .{ @hasDecl(DocumentImpl, "call_open"), @hasDecl(DocumentImpl, "call_open__1") }),
        .call_elementsFromPoint = @hasDecl(DocumentImpl, "call_elementsFromPoint"),
        .call_static_parseHTMLUnsafe = @hasDecl(DocumentImpl, "call_static_parseHTMLUnsafe"),
        .call_writeln = @hasDecl(DocumentImpl, "call_writeln"),
        .call_exitPointerLock = @hasDecl(DocumentImpl, "call_exitPointerLock"),
        .call_hasFocus = @hasDecl(DocumentImpl, "call_hasFocus"),
        .call_append = mixins.ParentNode.implemented.call_append,
        .call_queryCommandSupported = @hasDecl(DocumentImpl, "call_queryCommandSupported"),
        .call_getBoxQuads = mixins.GeometryUtils.implemented.call_getBoxQuads,
        .call_createTreeWalker = @hasDecl(DocumentImpl, "call_createTreeWalker"),
        .call_static_parseHTML = @hasDecl(DocumentImpl, "call_static_parseHTML"),
        .call_createNSResolver = mixins.XPathEvaluatorBase.implemented.call_createNSResolver,
        .call_createElementNS = @hasDecl(DocumentImpl, "call_createElementNS"),
        .call_measureElement = false, // DocumentImpl.call_measureElement is a NotImplemented stub
        .call_close = @hasDecl(DocumentImpl, "call_close"),
        .call_getElementsByClassName = @hasDecl(DocumentImpl, "call_getElementsByClassName"),
        .call_convertQuadFromNode = mixins.GeometryUtils.implemented.call_convertQuadFromNode,
        .call_createEvent = @hasDecl(DocumentImpl, "call_createEvent"),
        .call_exitPictureInPicture = false, // DocumentImpl.call_exitPictureInPicture is a NotImplemented stub
        .call_createElement = @hasDecl(DocumentImpl, "call_createElement"),
        .call_hasRedemptionRecord = false, // DocumentImpl.call_hasRedemptionRecord is a NotImplemented stub
        .call_startViewTransition = @hasDecl(DocumentImpl, "call_startViewTransition"),
        .call_querySelector = mixins.ParentNode.implemented.call_querySelector,
        .call_getElementsByTagName = @hasDecl(DocumentImpl, "call_getElementsByTagName"),
        .call_measureText = false, // DocumentImpl.call_measureText is a NotImplemented stub
        .call_createAttribute = @hasDecl(DocumentImpl, "call_createAttribute"),
        .call_createComment = @hasDecl(DocumentImpl, "call_createComment"),
        .call_createTextNode = @hasDecl(DocumentImpl, "call_createTextNode"),
        .call_querySelectorAll = mixins.ParentNode.implemented.call_querySelectorAll,
        .call_elementFromPoint = @hasDecl(DocumentImpl, "call_elementFromPoint"),
        .call_queryCommandState = @hasDecl(DocumentImpl, "call_queryCommandState"),
        .call_createRange = @hasDecl(DocumentImpl, "call_createRange"),
        .call_queryCommandEnabled = @hasDecl(DocumentImpl, "call_queryCommandEnabled"),
        .call_createAttributeNS = @hasDecl(DocumentImpl, "call_createAttributeNS"),
        .call_adoptNode = @hasDecl(DocumentImpl, "call_adoptNode"),
        .call_write = @hasDecl(DocumentImpl, "call_write"),
        .call_hasStorageAccess = false, // DocumentImpl.call_hasStorageAccess is a NotImplemented stub
        .call_caretPositionFromPoint = @hasDecl(DocumentImpl, "call_caretPositionFromPoint"),
        .call_execCommand = @hasDecl(DocumentImpl, "call_execCommand"),
        .call_createNodeIterator = @hasDecl(DocumentImpl, "call_createNodeIterator"),
        .call_captureEvents = false, // DocumentImpl.call_captureEvents is a NotImplemented stub
        .call_releaseEvents = @hasDecl(DocumentImpl, "call_releaseEvents"),
        .call_requestStorageAccess = false, // DocumentImpl.call_requestStorageAccess is a NotImplemented stub
        .call_exitFullscreen = @hasDecl(DocumentImpl, "call_exitFullscreen"),
        .call_getElementsByTagNameNS = @hasDecl(DocumentImpl, "call_getElementsByTagNameNS"),
        .call_getElementsByName = @hasDecl(DocumentImpl, "call_getElementsByName"),
        .call_hasPrivateToken = false, // DocumentImpl.call_hasPrivateToken is a NotImplemented stub
        .call_convertRectFromNode = mixins.GeometryUtils.implemented.call_convertRectFromNode,
        .call_queryCommandIndeterm = @hasDecl(DocumentImpl, "call_queryCommandIndeterm"),
        .call_createCDATASection = @hasDecl(DocumentImpl, "call_createCDATASection"),
        .call_hasUnpartitionedCookieAccess = false, // DocumentImpl.call_hasUnpartitionedCookieAccess is a NotImplemented stub
        .call_convertPointFromNode = mixins.GeometryUtils.implemented.call_convertPointFromNode,
        .call_importNode = @hasDecl(DocumentImpl, "call_importNode"),
        .call_replaceChildren = mixins.ParentNode.implemented.call_replaceChildren,
        .call_ariaNotify = mixins.ARIANotifyMixin.implemented.call_ariaNotify,
        .call_getSelection = @hasDecl(DocumentImpl, "call_getSelection"),
        .call_queryCommandValue = @hasDecl(DocumentImpl, "call_queryCommandValue"),
        .call_evaluate = mixins.XPathEvaluatorBase.implemented.call_evaluate,
        .call_prepend = mixins.ParentNode.implemented.call_prepend,
        .call_getAnimations = mixins.DocumentOrShadowRoot.implemented.call_getAnimations,
        .call_createDocumentFragment = @hasDecl(DocumentImpl, "call_createDocumentFragment"),
        .call_createProcessingInstruction = @hasDecl(DocumentImpl, "call_createProcessingInstruction"),
        .call_moveBefore = mixins.ParentNode.implemented.call_moveBefore,
        .call_createExpression = mixins.XPathEvaluatorBase.implemented.call_createExpression,
        .call_constructor = @hasDecl(DocumentImpl, "call_constructor"),
    };

    /// Get supported property names for named property enumeration (Reflect.ownKeys, etc.)
    /// Per WebIDL spec §3.9.3, returns names in list order for proper enumeration
    pub fn getSupportedPropertyNames(instance: *runtime.Instance, allocator: std.mem.Allocator) ![]runtime.DOMString {
        return DocumentImpl.getSupportedPropertyNames(instance, allocator);
    }

    /// Whether `name` is one of the supported property names (WebIDL 3.9.7
    /// step 1, asked for one name), answered without building the list. Gated:
    /// error.NotImplemented until the impl declares it, and
    /// Meta.special_operations.supported_property_name says whether it does -
    /// without it the binding searches getSupportedPropertyNames' list.
    pub fn isSupportedPropertyName(instance: *runtime.Instance, name: runtime.DOMString) anyerror!bool {
        if (comptime @hasDecl(DocumentImpl, "isSupportedPropertyName")) {
            return try DocumentImpl.isSupportedPropertyName(instance, name);
        } else {
            return error.NotImplemented;
        }
    }
};
