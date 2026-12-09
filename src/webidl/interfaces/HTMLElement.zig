//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const HTMLElementImpl = @import("impls").HTMLElement;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Element = @import("interfaces").Element;
const ElementCSSInlineStyle = @import("mixins").ElementCSSInlineStyle;
const GlobalEventHandlers = @import("mixins").GlobalEventHandlers;
const ElementContentEditable = @import("mixins").ElementContentEditable;
const HTMLOrSVGOrMathMLElement = @import("mixins").HTMLOrSVGOrMathMLElement;
const DOMStringMap = @import("interfaces").DOMStringMap;
const CSSOMString = @import("typedefs").CSSOMString;
const HTMLCollection = @import("interfaces").HTMLCollection;
const ViewTransitionUpdateCallbackOrStartViewTransitionOptions = @import("typedefs").ViewTransitionUpdateCallbackOrStartViewTransitionOptions;
const GeometryNode = @import("typedefs").GeometryNode;
const NamedNodeMap = @import("interfaces").NamedNodeMap;
const DOMPointInit = @import("dictionaries").DOMPointInit;
const USVString = @import("typedefs").USVString;
const CheckVisibilityOptions = @import("dictionaries").CheckVisibilityOptions;
const BoxQuadOptions = @import("dictionaries").BoxQuadOptions;
const FocusableAreasOption = @import("dictionaries").FocusableAreasOption;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const TrustedHTMLOrDOMString = @import("typedefs").TrustedHTMLOrDOMString;
const BooleanOrUnrestrictedDoubleOrDOMString = @import("typedefs").BooleanOrUnrestrictedDoubleOrDOMString;
const EventListener = @import("interfaces").EventListener;
const CSSStyleProperties = @import("interfaces").CSSStyleProperties;
const WritableStream = @import("interfaces").WritableStream;
const CSSPseudoElement = @import("interfaces").CSSPseudoElement;
const ShowPopoverOptions = @import("dictionaries").ShowPopoverOptions;
const SetHTMLOptions = @import("dictionaries").SetHTMLOptions;
const Node = @import("interfaces").Node;
const CustomElementRegistry = @import("interfaces").CustomElementRegistry;
const Range = @import("interfaces").Range;
const FocusOptions = @import("dictionaries").FocusOptions;
const Animation = @import("interfaces").Animation;
const Event = @import("interfaces").Event;
const TogglePopoverOptionsOrBoolean = @import("typedefs").TogglePopoverOptionsOrBoolean;
const TrustedTypeOrDOMString = @import("typedefs").TrustedTypeOrDOMString;
const DOMRectList = @import("interfaces").DOMRectList;
const DOMString = @import("typedefs").DOMString;
const Document = @import("interfaces").Document;
const OnErrorEventHandler = @import("typedefs").OnErrorEventHandler;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const GetHTMLOptions = @import("dictionaries").GetHTMLOptions;
const ScrollToOptions = @import("dictionaries").ScrollToOptions;
const DOMRectReadOnly = @import("interfaces").DOMRectReadOnly;
const DOMQuad = @import("interfaces").DOMQuad;
const HTMLSlotElement = @import("interfaces").HTMLSlotElement;
const SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions = @import("typedefs").SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions;
const ScrollResult = @import("dictionaries").ScrollResult;
const StylePropertyMapReadOnly = @import("interfaces").StylePropertyMapReadOnly;
const DOMTokenList = @import("interfaces").DOMTokenList;
const EditContext = @import("interfaces").EditContext;
const ElementInternals = @import("interfaces").ElementInternals;
const DOMRect = @import("interfaces").DOMRect;
const ViewTransition = @import("interfaces").ViewTransition;
const SpatialNavigationSearchOptions = @import("dictionaries").SpatialNavigationSearchOptions;
const GetAnimationsOptions = @import("dictionaries").GetAnimationsOptions;
const EventHandler = @import("typedefs").EventHandler;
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
const Observable = @import("interfaces").Observable;
const DOMPoint = @import("interfaces").DOMPoint;
const BooleanOrScrollIntoViewOptions = @import("typedefs").BooleanOrScrollIntoViewOptions;
const PointerLockOptions = @import("dictionaries").PointerLockOptions;
const GetRootNodeOptions = @import("dictionaries").GetRootNodeOptions;
const ShadowRootInit = @import("dictionaries").ShadowRootInit;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;

pub const HTMLElement = struct {
    pub const Meta = struct {
        pub const name = "HTMLElement";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = Element.State;
        pub const ParentInterface = Element;
        pub const MixinTypes = &.{
            ElementCSSInlineStyle,
            GlobalEventHandlers,
            ElementContentEditable,
            HTMLOrSVGOrMathMLElement,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("HTMLElement", implemented, .{
            .{ "title", "get_title", "set_title" },
            .{ "lang", "get_lang", "set_lang" },
            .{ "translate", "get_translate", "set_translate" },
            .{ "dir", "get_dir", "set_dir" },
            .{ "hidden", "get_hidden", "set_hidden" },
            .{ "inert", "get_inert", "set_inert" },
            .{ "accessKey", "get_accessKey", "set_accessKey" },
            .{ "accessKeyLabel", "get_accessKeyLabel", null },
            .{ "draggable", "get_draggable", "set_draggable" },
            .{ "spellcheck", "get_spellcheck", "set_spellcheck" },
            .{ "writingSuggestions", "get_writingSuggestions", "set_writingSuggestions" },
            .{ "autocapitalize", "get_autocapitalize", "set_autocapitalize" },
            .{ "autocorrect", "get_autocorrect", "set_autocorrect" },
            .{ "innerText", "get_innerText", "set_innerText" },
            .{ "outerText", "get_outerText", "set_outerText" },
            .{ "popover", "get_popover", "set_popover" },
            .{ "headingOffset", "get_headingOffset", "set_headingOffset" },
            .{ "headingReset", "get_headingReset", "set_headingReset" },
            .{ "containerTiming", "get_containerTiming", "set_containerTiming" },
            .{ "containerTimingIgnore", "get_containerTimingIgnore", "set_containerTimingIgnore" },
            .{ "scrollParent", "get_scrollParent", null },
            .{ "offsetParent", "get_offsetParent", null },
            .{ "offsetTop", "get_offsetTop", null },
            .{ "offsetLeft", "get_offsetLeft", null },
            .{ "offsetWidth", "get_offsetWidth", null },
            .{ "offsetHeight", "get_offsetHeight", null },
            .{ "editContext", "get_editContext", "set_editContext" },
            .{ "style", "get_style", "set_style" },
            .{ "attributeStyleMap", "get_attributeStyleMap", null },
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
            .{ "contentEditable", "get_contentEditable", "set_contentEditable" },
            .{ "enterKeyHint", "get_enterKeyHint", "set_enterKeyHint" },
            .{ "isContentEditable", "get_isContentEditable", null },
            .{ "inputMode", "get_inputMode", "set_inputMode" },
            .{ "virtualKeyboardPolicy", "get_virtualKeyboardPolicy", "set_virtualKeyboardPolicy" },
            .{ "dataset", "get_dataset", null },
            .{ "nonce", "get_nonce", "set_nonce" },
            .{ "autofocus", "get_autofocus", "set_autofocus" },
            .{ "tabIndex", "get_tabIndex", "set_tabIndex" },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "style",
            "attributeStyleMap",
            "dataset",
        };

        /// [PutForwards] attributes: setting the attribute forwards to a property on the value
        /// Format: { "attrName", "forwardedProperty" }
        pub const put_forwards_attributes = webidl.exposure.rows(.{
            .{ implemented.get_style, .{ "style", "cssText" } },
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
            .{ "click", "call_click", 0 },
            .{ "attachInternals", "call_attachInternals", 0 },
            .{ "showPopover", "call_showPopover", 0 },
            .{ "hidePopover", "call_hidePopover", 0 },
            .{ "togglePopover", "call_togglePopover", 0 },
            .{ "focus", "call_focus", 0 },
            .{ "blur", "call_blur", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "click",
            "attachInternals",
            "showPopover",
            "hidePopover",
            "togglePopover",
            "focus",
            "blur",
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
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("HTMLElement", implemented, .{
            .{ "title", "get_title", "set_title" },
            .{ "lang", "get_lang", "set_lang" },
            .{ "translate", "get_translate", "set_translate" },
            .{ "dir", "get_dir", "set_dir" },
            .{ "hidden", "get_hidden", "set_hidden" },
            .{ "inert", "get_inert", "set_inert" },
            .{ "accessKey", "get_accessKey", "set_accessKey" },
            .{ "accessKeyLabel", "get_accessKeyLabel", null },
            .{ "draggable", "get_draggable", "set_draggable" },
            .{ "spellcheck", "get_spellcheck", "set_spellcheck" },
            .{ "writingSuggestions", "get_writingSuggestions", "set_writingSuggestions" },
            .{ "autocapitalize", "get_autocapitalize", "set_autocapitalize" },
            .{ "autocorrect", "get_autocorrect", "set_autocorrect" },
            .{ "innerText", "get_innerText", "set_innerText" },
            .{ "outerText", "get_outerText", "set_outerText" },
            .{ "popover", "get_popover", "set_popover" },
            .{ "headingOffset", "get_headingOffset", "set_headingOffset" },
            .{ "headingReset", "get_headingReset", "set_headingReset" },
            .{ "containerTiming", "get_containerTiming", "set_containerTiming" },
            .{ "containerTimingIgnore", "get_containerTimingIgnore", "set_containerTimingIgnore" },
            .{ "scrollParent", "get_scrollParent", null },
            .{ "offsetParent", "get_offsetParent", null },
            .{ "offsetTop", "get_offsetTop", null },
            .{ "offsetLeft", "get_offsetLeft", null },
            .{ "offsetWidth", "get_offsetWidth", null },
            .{ "offsetHeight", "get_offsetHeight", null },
            .{ "editContext", "get_editContext", "set_editContext" },
            .{ "style", "get_style", "set_style" },
            .{ "attributeStyleMap", "get_attributeStyleMap", null },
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
            .{ "contentEditable", "get_contentEditable", "set_contentEditable" },
            .{ "enterKeyHint", "get_enterKeyHint", "set_enterKeyHint" },
            .{ "isContentEditable", "get_isContentEditable", null },
            .{ "inputMode", "get_inputMode", "set_inputMode" },
            .{ "virtualKeyboardPolicy", "get_virtualKeyboardPolicy", "set_virtualKeyboardPolicy" },
            .{ "dataset", "get_dataset", null },
            .{ "nonce", "get_nonce", "set_nonce" },
            .{ "autofocus", "get_autofocus", "set_autofocus" },
            .{ "tabIndex", "get_tabIndex", "set_tabIndex" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("HTMLElement", implemented, .{});

        pub const has_constructor = implemented.call_constructor;

        /// [SecureContext] members - their own, their partial interface's or
        /// their mixin's: hidden in a realm that is not a secure context
        /// (WebIDL 3.3.13).
        pub const secure_context_members = .{
            "onpointerrawupdate",
        };
    };

    /// HTML 3.2.3 [HTMLConstructor]: the constructor's steps are HTML's "HTML
    /// element constructors" - the binding runs them with
    /// engine.HostHooks.htmlConstructor.
    pub const html_constructor = true;

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*HTMLElementImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_accessKey = if (implemented.get_accessKey) &get_accessKey else null,
        .get_accessKeyLabel = if (implemented.get_accessKeyLabel) &get_accessKeyLabel else null,
        .get_attributeStyleMap = if (implemented.get_attributeStyleMap) &get_attributeStyleMap else null,
        .get_autocapitalize = if (implemented.get_autocapitalize) &get_autocapitalize else null,
        .get_autocorrect = if (implemented.get_autocorrect) &get_autocorrect else null,
        .get_autofocus = if (implemented.get_autofocus) &get_autofocus else null,
        .get_containerTiming = if (implemented.get_containerTiming) &get_containerTiming else null,
        .get_containerTimingIgnore = if (implemented.get_containerTimingIgnore) &get_containerTimingIgnore else null,
        .get_contentEditable = if (implemented.get_contentEditable) &get_contentEditable else null,
        .get_dataset = if (implemented.get_dataset) &get_dataset else null,
        .get_dir = if (implemented.get_dir) &get_dir else null,
        .get_draggable = if (implemented.get_draggable) &get_draggable else null,
        .get_editContext = if (implemented.get_editContext) &get_editContext else null,
        .get_enterKeyHint = if (implemented.get_enterKeyHint) &get_enterKeyHint else null,
        .get_headingOffset = if (implemented.get_headingOffset) &get_headingOffset else null,
        .get_headingReset = if (implemented.get_headingReset) &get_headingReset else null,
        .get_hidden = if (implemented.get_hidden) &get_hidden else null,
        .get_inert = if (implemented.get_inert) &get_inert else null,
        .get_innerText = if (implemented.get_innerText) &get_innerText else null,
        .get_inputMode = if (implemented.get_inputMode) &get_inputMode else null,
        .get_isContentEditable = if (implemented.get_isContentEditable) &get_isContentEditable else null,
        .get_lang = if (implemented.get_lang) &get_lang else null,
        .get_nonce = if (implemented.get_nonce) &get_nonce else null,
        .get_offsetHeight = if (implemented.get_offsetHeight) &get_offsetHeight else null,
        .get_offsetLeft = if (implemented.get_offsetLeft) &get_offsetLeft else null,
        .get_offsetParent = if (implemented.get_offsetParent) &get_offsetParent else null,
        .get_offsetTop = if (implemented.get_offsetTop) &get_offsetTop else null,
        .get_offsetWidth = if (implemented.get_offsetWidth) &get_offsetWidth else null,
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
        .get_onpointermove = if (implemented.get_onpointermove) &get_onpointermove else null,
        .get_onpointerout = if (implemented.get_onpointerout) &get_onpointerout else null,
        .get_onpointerover = if (implemented.get_onpointerover) &get_onpointerover else null,
        .get_onpointerrawupdate = if (implemented.get_onpointerrawupdate) &get_onpointerrawupdate else null,
        .get_onpointerup = if (implemented.get_onpointerup) &get_onpointerup else null,
        .get_onprogress = if (implemented.get_onprogress) &get_onprogress else null,
        .get_onratechange = if (implemented.get_onratechange) &get_onratechange else null,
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
        .get_onvolumechange = if (implemented.get_onvolumechange) &get_onvolumechange else null,
        .get_onwaiting = if (implemented.get_onwaiting) &get_onwaiting else null,
        .get_onwebkitanimationend = if (implemented.get_onwebkitanimationend) &get_onwebkitanimationend else null,
        .get_onwebkitanimationiteration = if (implemented.get_onwebkitanimationiteration) &get_onwebkitanimationiteration else null,
        .get_onwebkitanimationstart = if (implemented.get_onwebkitanimationstart) &get_onwebkitanimationstart else null,
        .get_onwebkittransitionend = if (implemented.get_onwebkittransitionend) &get_onwebkittransitionend else null,
        .get_onwheel = if (implemented.get_onwheel) &get_onwheel else null,
        .get_outerText = if (implemented.get_outerText) &get_outerText else null,
        .get_popover = if (implemented.get_popover) &get_popover else null,
        .get_scrollParent = if (implemented.get_scrollParent) &get_scrollParent else null,
        .get_spellcheck = if (implemented.get_spellcheck) &get_spellcheck else null,
        .get_style = if (implemented.get_style) &get_style else null,
        .get_tabIndex = if (implemented.get_tabIndex) &get_tabIndex else null,
        .get_title = if (implemented.get_title) &get_title else null,
        .get_translate = if (implemented.get_translate) &get_translate else null,
        .get_virtualKeyboardPolicy = if (implemented.get_virtualKeyboardPolicy) &get_virtualKeyboardPolicy else null,
        .get_writingSuggestions = if (implemented.get_writingSuggestions) &get_writingSuggestions else null,

        .set_accessKey = if (implemented.set_accessKey) &set_accessKey else null,
        .set_autocapitalize = if (implemented.set_autocapitalize) &set_autocapitalize else null,
        .set_autocorrect = if (implemented.set_autocorrect) &set_autocorrect else null,
        .set_autofocus = if (implemented.set_autofocus) &set_autofocus else null,
        .set_containerTiming = if (implemented.set_containerTiming) &set_containerTiming else null,
        .set_containerTimingIgnore = if (implemented.set_containerTimingIgnore) &set_containerTimingIgnore else null,
        .set_contentEditable = if (implemented.set_contentEditable) &set_contentEditable else null,
        .set_dir = if (implemented.set_dir) &set_dir else null,
        .set_draggable = if (implemented.set_draggable) &set_draggable else null,
        .set_editContext = if (implemented.set_editContext) &set_editContext else null,
        .set_enterKeyHint = if (implemented.set_enterKeyHint) &set_enterKeyHint else null,
        .set_headingOffset = if (implemented.set_headingOffset) &set_headingOffset else null,
        .set_headingReset = if (implemented.set_headingReset) &set_headingReset else null,
        .set_hidden = if (implemented.set_hidden) &set_hidden else null,
        .set_inert = if (implemented.set_inert) &set_inert else null,
        .set_innerText = if (implemented.set_innerText) &set_innerText else null,
        .set_inputMode = if (implemented.set_inputMode) &set_inputMode else null,
        .set_lang = if (implemented.set_lang) &set_lang else null,
        .set_nonce = if (implemented.set_nonce) &set_nonce else null,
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
        .set_onpointermove = if (implemented.set_onpointermove) &set_onpointermove else null,
        .set_onpointerout = if (implemented.set_onpointerout) &set_onpointerout else null,
        .set_onpointerover = if (implemented.set_onpointerover) &set_onpointerover else null,
        .set_onpointerrawupdate = if (implemented.set_onpointerrawupdate) &set_onpointerrawupdate else null,
        .set_onpointerup = if (implemented.set_onpointerup) &set_onpointerup else null,
        .set_onprogress = if (implemented.set_onprogress) &set_onprogress else null,
        .set_onratechange = if (implemented.set_onratechange) &set_onratechange else null,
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
        .set_onvolumechange = if (implemented.set_onvolumechange) &set_onvolumechange else null,
        .set_onwaiting = if (implemented.set_onwaiting) &set_onwaiting else null,
        .set_onwebkitanimationend = if (implemented.set_onwebkitanimationend) &set_onwebkitanimationend else null,
        .set_onwebkitanimationiteration = if (implemented.set_onwebkitanimationiteration) &set_onwebkitanimationiteration else null,
        .set_onwebkitanimationstart = if (implemented.set_onwebkitanimationstart) &set_onwebkitanimationstart else null,
        .set_onwebkittransitionend = if (implemented.set_onwebkittransitionend) &set_onwebkittransitionend else null,
        .set_onwheel = if (implemented.set_onwheel) &set_onwheel else null,
        .set_outerText = if (implemented.set_outerText) &set_outerText else null,
        .set_popover = if (implemented.set_popover) &set_popover else null,
        .set_spellcheck = if (implemented.set_spellcheck) &set_spellcheck else null,
        .set_style = if (implemented.set_style) &set_style else null,
        .set_tabIndex = if (implemented.set_tabIndex) &set_tabIndex else null,
        .set_title = if (implemented.set_title) &set_title else null,
        .set_translate = if (implemented.set_translate) &set_translate else null,
        .set_virtualKeyboardPolicy = if (implemented.set_virtualKeyboardPolicy) &set_virtualKeyboardPolicy else null,
        .set_writingSuggestions = if (implemented.set_writingSuggestions) &set_writingSuggestions else null,

        .call_attachInternals = if (implemented.call_attachInternals) &call_attachInternals else null,
        .call_blur = if (implemented.call_blur) &call_blur else null,
        .call_click = if (implemented.call_click) &call_click else null,
        .call_focus = if (implemented.call_focus) &call_focus else null,
        .call_hidePopover = if (implemented.call_hidePopover) &call_hidePopover else null,
        .call_showPopover = if (implemented.call_showPopover) &call_showPopover else null,
        .call_togglePopover = if (implemented.call_togglePopover) &call_togglePopover else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("HTMLElement has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(HTMLElementImpl, "init") and @hasDecl(HTMLElementImpl, "initOwn")) @compileError("HTMLElementImpl defines both init and initOwn");
        if (comptime @hasDecl(HTMLElementImpl, "init")) return HTMLElementImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(HTMLElementImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try HTMLElementImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(HTMLElementImpl, "init")) return false;
        if (comptime @hasDecl(HTMLElementImpl, "construction_args")) {
            inline for (HTMLElementImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(HTMLElementImpl, "deinit") and @hasDecl(HTMLElementImpl, "deinitOwn")) @compileError("HTMLElementImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.endElement(instance, &.{ .{ .field = .attribute_style_map, .attribute = "attributeStyleMap" }, .{ .field = .dataset, .attribute = "dataset" } });
        if (comptime @hasDecl(HTMLElementImpl, "deinit")) return HTMLElementImpl.deinit(instance);
        if (comptime @hasDecl(HTMLElementImpl, "deinitOwn")) HTMLElementImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "HTMLElement")) {
            if (comptime @hasDecl(impls.HTMLElement, "installHooks")) impls.HTMLElement.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("HTMLElementImpl declares no call_constructor: HTMLElement's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(HTMLElementImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try HTMLElementImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try HTMLElementImpl.call_constructor(ctx);
        }
    }

    const reflection = @import("dom").reflection;

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_title(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLElementImpl, "get_title")) return try HTMLElementImpl.get_title(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "title" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_title(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLElementImpl, "set_title")) return try HTMLElementImpl.set_title(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "title" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_lang(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLElementImpl, "get_lang")) return try HTMLElementImpl.get_lang(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "lang" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_lang(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLElementImpl, "set_lang")) return try HTMLElementImpl.set_lang(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "lang" }, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_translate(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_translate) @compileError("HTMLElementImpl declares no get_translate: HTMLElement.translate is not implemented");
        return try HTMLElementImpl.get_translate(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_translate(instance: *runtime.Instance, value: bool) anyerror!void {
        if (comptime !implemented.set_translate) @compileError("HTMLElementImpl declares no set_translate: HTMLElement.translate is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLElementImpl.set_translate(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_dir(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_dir) @compileError("HTMLElementImpl declares no get_dir: HTMLElement.dir is not implemented");
        return try HTMLElementImpl.get_dir(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_dir(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_dir) @compileError("HTMLElementImpl declares no set_dir: HTMLElement.dir is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLElementImpl.set_dir(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_hidden(instance: *runtime.Instance) anyerror!?BooleanOrUnrestrictedDoubleOrDOMString {
        if (comptime !implemented.get_hidden) @compileError("HTMLElementImpl declares no get_hidden: HTMLElement.hidden is not implemented");
        return try HTMLElementImpl.get_hidden(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_hidden(instance: *runtime.Instance, value: ?BooleanOrUnrestrictedDoubleOrDOMString) anyerror!void {
        if (comptime !implemented.set_hidden) @compileError("HTMLElementImpl declares no set_hidden: HTMLElement.hidden is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLElementImpl.set_hidden(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_inert(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLElementImpl, "get_inert")) return try HTMLElementImpl.get_inert(instance);
        return try reflection.get(bool, instance, .{ .name = "inert" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_inert(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLElementImpl, "set_inert")) return try HTMLElementImpl.set_inert(instance, value);
        try reflection.set(bool, instance, .{ .name = "inert" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_accessKey(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLElementImpl, "get_accessKey")) return try HTMLElementImpl.get_accessKey(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "accesskey" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_accessKey(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLElementImpl, "set_accessKey")) return try HTMLElementImpl.set_accessKey(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "accesskey" }, value);
    }

    pub fn get_accessKeyLabel(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_accessKeyLabel) @compileError("HTMLElementImpl declares no get_accessKeyLabel: HTMLElement.accessKeyLabel is not implemented");
        return try HTMLElementImpl.get_accessKeyLabel(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_draggable(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_draggable) @compileError("HTMLElementImpl declares no get_draggable: HTMLElement.draggable is not implemented");
        return try HTMLElementImpl.get_draggable(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_draggable(instance: *runtime.Instance, value: bool) anyerror!void {
        if (comptime !implemented.set_draggable) @compileError("HTMLElementImpl declares no set_draggable: HTMLElement.draggable is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLElementImpl.set_draggable(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_spellcheck(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_spellcheck) @compileError("HTMLElementImpl declares no get_spellcheck: HTMLElement.spellcheck is not implemented");
        return try HTMLElementImpl.get_spellcheck(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_spellcheck(instance: *runtime.Instance, value: bool) anyerror!void {
        if (comptime !implemented.set_spellcheck) @compileError("HTMLElementImpl declares no set_spellcheck: HTMLElement.spellcheck is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLElementImpl.set_spellcheck(instance, value);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn get_writingSuggestions(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_writingSuggestions) @compileError("HTMLElementImpl declares no get_writingSuggestions: HTMLElement.writingSuggestions is not implemented");
        return try HTMLElementImpl.get_writingSuggestions(instance);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn set_writingSuggestions(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLElementImpl, "set_writingSuggestions")) return try HTMLElementImpl.set_writingSuggestions(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "writingsuggestions" }, value);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn get_autocapitalize(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_autocapitalize) @compileError("HTMLElementImpl declares no get_autocapitalize: HTMLElement.autocapitalize is not implemented");
        return try HTMLElementImpl.get_autocapitalize(instance);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn set_autocapitalize(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLElementImpl, "set_autocapitalize")) return try HTMLElementImpl.set_autocapitalize(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "autocapitalize" }, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_autocorrect(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_autocorrect) @compileError("HTMLElementImpl declares no get_autocorrect: HTMLElement.autocorrect is not implemented");
        return try HTMLElementImpl.get_autocorrect(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_autocorrect(instance: *runtime.Instance, value: bool) anyerror!void {
        if (comptime !implemented.set_autocorrect) @compileError("HTMLElementImpl declares no set_autocorrect: HTMLElement.autocorrect is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLElementImpl.set_autocorrect(instance, value);
    }

    /// Extended attributes: [CEReactions], [LegacyNullToEmptyString]
    pub fn get_innerText(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_innerText) @compileError("HTMLElementImpl declares no get_innerText: HTMLElement.innerText is not implemented");
        return try HTMLElementImpl.get_innerText(instance);
    }

    /// Extended attributes: [CEReactions], [LegacyNullToEmptyString]
    pub fn set_innerText(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_innerText) @compileError("HTMLElementImpl declares no set_innerText: HTMLElement.innerText is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLElementImpl.set_innerText(instance, value);
    }

    /// Extended attributes: [CEReactions], [LegacyNullToEmptyString]
    pub fn get_outerText(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_outerText) @compileError("HTMLElementImpl declares no get_outerText: HTMLElement.outerText is not implemented");
        return try HTMLElementImpl.get_outerText(instance);
    }

    /// Extended attributes: [CEReactions], [LegacyNullToEmptyString]
    pub fn set_outerText(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_outerText) @compileError("HTMLElementImpl declares no set_outerText: HTMLElement.outerText is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLElementImpl.set_outerText(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_popover(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_popover) @compileError("HTMLElementImpl declares no get_popover: HTMLElement.popover is not implemented");
        return try HTMLElementImpl.get_popover(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_popover(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_popover) @compileError("HTMLElementImpl declares no set_popover: HTMLElement.popover is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLElementImpl.set_popover(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect], [ReflectRange=(0,8)]
    pub fn get_headingOffset(instance: *runtime.Instance) anyerror!u32 {
        if (comptime @hasDecl(HTMLElementImpl, "get_headingOffset")) return try HTMLElementImpl.get_headingOffset(instance);
        return try reflection.get(u32, instance, .{ .name = "headingoffset", .range = .{ 0, 8 } });
    }

    /// Extended attributes: [CEReactions], [Reflect], [ReflectRange=(0,8)]
    pub fn set_headingOffset(instance: *runtime.Instance, value: u32) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLElementImpl, "set_headingOffset")) return try HTMLElementImpl.set_headingOffset(instance, value);
        try reflection.set(u32, instance, .{ .name = "headingoffset", .range = .{ 0, 8 } }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_headingReset(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLElementImpl, "get_headingReset")) return try HTMLElementImpl.get_headingReset(instance);
        return try reflection.get(bool, instance, .{ .name = "headingreset" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_headingReset(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLElementImpl, "set_headingReset")) return try HTMLElementImpl.set_headingReset(instance, value);
        try reflection.set(bool, instance, .{ .name = "headingreset" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_containerTiming(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLElementImpl, "get_containerTiming")) return try HTMLElementImpl.get_containerTiming(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "containertiming" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_containerTiming(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLElementImpl, "set_containerTiming")) return try HTMLElementImpl.set_containerTiming(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "containertiming" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_containerTimingIgnore(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLElementImpl, "get_containerTimingIgnore")) return try HTMLElementImpl.get_containerTimingIgnore(instance);
        return try reflection.get(bool, instance, .{ .name = "containertimingignore" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_containerTimingIgnore(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLElementImpl, "set_containerTimingIgnore")) return try HTMLElementImpl.set_containerTimingIgnore(instance, value);
        try reflection.set(bool, instance, .{ .name = "containertimingignore" }, value);
    }

    pub fn get_scrollParent(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_scrollParent) @compileError("HTMLElementImpl declares no get_scrollParent: HTMLElement.scrollParent is not implemented");
        return try HTMLElementImpl.get_scrollParent(instance);
    }

    pub fn get_offsetParent(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_offsetParent) @compileError("HTMLElementImpl declares no get_offsetParent: HTMLElement.offsetParent is not implemented");
        return try HTMLElementImpl.get_offsetParent(instance);
    }

    pub fn get_offsetTop(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_offsetTop) @compileError("HTMLElementImpl declares no get_offsetTop: HTMLElement.offsetTop is not implemented");
        return try HTMLElementImpl.get_offsetTop(instance);
    }

    pub fn get_offsetLeft(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_offsetLeft) @compileError("HTMLElementImpl declares no get_offsetLeft: HTMLElement.offsetLeft is not implemented");
        return try HTMLElementImpl.get_offsetLeft(instance);
    }

    pub fn get_offsetWidth(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_offsetWidth) @compileError("HTMLElementImpl declares no get_offsetWidth: HTMLElement.offsetWidth is not implemented");
        return try HTMLElementImpl.get_offsetWidth(instance);
    }

    pub fn get_offsetHeight(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_offsetHeight) @compileError("HTMLElementImpl declares no get_offsetHeight: HTMLElement.offsetHeight is not implemented");
        return try HTMLElementImpl.get_offsetHeight(instance);
    }

    pub fn get_editContext(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_editContext) @compileError("HTMLElementImpl declares no get_editContext: HTMLElement.editContext is not implemented");
        return try HTMLElementImpl.get_editContext(instance);
    }

    pub fn set_editContext(instance: *runtime.Instance, value: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.set_editContext) @compileError("HTMLElementImpl declares no set_editContext: HTMLElement.editContext is not implemented");
        try HTMLElementImpl.set_editContext(instance, value);
    }

    /// Extended attributes: [SameObject], [PutForwards=cssText]
    pub const get_style = mixins.ElementCSSInlineStyle.get_style;
    pub const set_style = mixins.ElementCSSInlineStyle.set_style;

    /// Extended attributes: [SameObject]
    pub fn get_attributeStyleMap(instance: *runtime.Instance) anyerror!*runtime.Instance {
        // [SameObject] - Return the instance the element's rare data keeps
        if (@import("dom").same_object_cache.elementGet(instance, .attribute_style_map)) |cached| {
            return cached;
        }
        try @import("dom").same_object_cache.elementReserve(instance, .attribute_style_map);
        const value = try mixins.ElementCSSInlineStyle.get_attributeStyleMap(instance);
        try @import("dom").same_object_cache.elementMade(instance, .attribute_style_map, value, "attributeStyleMap", .per_miss);
        return value;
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

    /// Extended attributes: [CEReactions]
    pub const get_contentEditable = mixins.ElementContentEditable.get_contentEditable;
    pub const set_contentEditable = mixins.ElementContentEditable.set_contentEditable;

    /// Extended attributes: [CEReactions]
    pub const get_enterKeyHint = mixins.ElementContentEditable.get_enterKeyHint;
    pub const set_enterKeyHint = mixins.ElementContentEditable.set_enterKeyHint;

    pub const get_isContentEditable = mixins.ElementContentEditable.get_isContentEditable;

    /// Extended attributes: [CEReactions]
    pub const get_inputMode = mixins.ElementContentEditable.get_inputMode;
    pub const set_inputMode = mixins.ElementContentEditable.set_inputMode;

    /// Extended attributes: [CEReactions]
    pub const get_virtualKeyboardPolicy = mixins.ElementContentEditable.get_virtualKeyboardPolicy;
    pub const set_virtualKeyboardPolicy = mixins.ElementContentEditable.set_virtualKeyboardPolicy;

    /// Extended attributes: [SameObject]
    pub fn get_dataset(instance: *runtime.Instance) anyerror!*runtime.Instance {
        // [SameObject] - Return the instance the element's rare data keeps
        if (@import("dom").same_object_cache.elementGet(instance, .dataset)) |cached| {
            return cached;
        }
        try @import("dom").same_object_cache.elementReserve(instance, .dataset);
        const value = try mixins.HTMLOrSVGOrMathMLElement.get_dataset(instance);
        try @import("dom").same_object_cache.elementMade(instance, .dataset, value, "dataset", .per_miss);
        return value;
    }

    pub const get_nonce = mixins.HTMLOrSVGOrMathMLElement.get_nonce;
    pub const set_nonce = mixins.HTMLOrSVGOrMathMLElement.set_nonce;

    /// Extended attributes: [CEReactions], [Reflect]
    pub const get_autofocus = mixins.HTMLOrSVGOrMathMLElement.get_autofocus;
    pub const set_autofocus = mixins.HTMLOrSVGOrMathMLElement.set_autofocus;

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub const get_tabIndex = mixins.HTMLOrSVGOrMathMLElement.get_tabIndex;
    pub const set_tabIndex = mixins.HTMLOrSVGOrMathMLElement.set_tabIndex;

    pub fn call_attachInternals(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_attachInternals) @compileError("HTMLElementImpl declares no call_attachInternals: HTMLElement.attachInternals is not implemented");
        return try HTMLElementImpl.call_attachInternals(instance);
    }

    pub fn call_click(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_click) @compileError("HTMLElementImpl declares no call_click: HTMLElement.click is not implemented");
        return try HTMLElementImpl.call_click(instance);
    }

    pub fn call_showPopover(instance: *runtime.Instance, options: webidl.Opt(ShowPopoverOptions)) anyerror!void {
        if (comptime !implemented.call_showPopover) @compileError("HTMLElementImpl declares no call_showPopover: HTMLElement.showPopover is not implemented");

        return try HTMLElementImpl.call_showPopover(instance, options);
    }

    pub const call_blur = mixins.HTMLOrSVGOrMathMLElement.call_blur;

    pub fn call_togglePopover(instance: *runtime.Instance, options: webidl.Opt(TogglePopoverOptionsOrBoolean)) anyerror!bool {
        if (comptime !implemented.call_togglePopover) @compileError("HTMLElementImpl declares no call_togglePopover: HTMLElement.togglePopover is not implemented");

        return try HTMLElementImpl.call_togglePopover(instance, options);
    }

    pub fn call_hidePopover(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_hidePopover) @compileError("HTMLElementImpl declares no call_hidePopover: HTMLElement.hidePopover is not implemented");
        return try HTMLElementImpl.call_hidePopover(instance);
    }

    pub const call_focus = mixins.HTMLOrSVGOrMathMLElement.call_focus;

    /// WebIDL [LegacyNullToEmptyString]: the values null converts to "" for
    /// (bit i = argument i; an attribute setter's value is bit 0).
    pub const legacy_null_to_empty = .{
        .{ "set_innerText", 0b1 },
        .{ "set_outerText", 0b1 },
    };

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onabort", "set_onauxclick", "set_onbeforeinput", "set_onbeforematch", "set_onbeforetoggle", "set_onblur", "set_oncancel", "set_oncanplay", "set_oncanplaythrough", "set_onchange", "set_onclick", "set_onclose", "set_oncommand", "set_oncontextlost", "set_oncontextmenu", "set_oncontextrestored", "set_oncopy", "set_oncuechange", "set_oncut", "set_ondblclick", "set_ondrag", "set_ondragend", "set_ondragenter", "set_ondragleave", "set_ondragover", "set_ondragstart", "set_ondrop", "set_ondurationchange", "set_onemptied", "set_onended", "set_onerror", "set_onfocus", "set_onformdata", "set_oninput", "set_oninvalid", "set_onkeydown", "set_onkeypress", "set_onkeyup", "set_onload", "set_onloadeddata", "set_onloadedmetadata", "set_onloadstart", "set_onmousedown", "set_onmouseenter", "set_onmouseleave", "set_onmousemove", "set_onmouseout", "set_onmouseover", "set_onmouseup", "set_onpaste", "set_onpause", "set_onplay", "set_onplaying", "set_onprogress", "set_onratechange", "set_onreset", "set_onresize", "set_onscroll", "set_onscrollend", "set_onsecuritypolicyviolation", "set_onseeked", "set_onseeking", "set_onselect", "set_onslotchange", "set_onstalled", "set_onsubmit", "set_onsuspend", "set_ontimeupdate", "set_ontoggle", "set_onvolumechange", "set_onwaiting", "set_onwebkitanimationend", "set_onwebkitanimationiteration", "set_onwebkitanimationstart", "set_onwebkittransitionend", "set_onwheel", "set_onanimationstart", "set_onanimationiteration", "set_onanimationend", "set_onanimationcancel", "set_onsnapchanged", "set_onsnapchanging", "set_ontransitionrun", "set_ontransitionstart", "set_ontransitionend", "set_ontransitioncancel", "set_onfencedtreeclick", "set_oninstallresult", "set_onpointerover", "set_onpointerenter", "set_onpointerdown", "set_onpointermove", "set_onpointerrawupdate", "set_onpointerup", "set_onpointercancel", "set_onpointerout", "set_onpointerleave", "set_ongotpointercapture", "set_onlostpointercapture", "set_onselectstart", "set_onselectionchange", "set_ontouchstart", "set_ontouchend", "set_ontouchmove", "set_ontouchcancel", "set_onbeforexrselect" };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "set_editContext", 0, "EditContext" },
    };

    /// HTML [CEReactions]: the functions that run a custom element reactions
    /// bracket - the binding dispatches each in a catch scope, where
    /// engine.withPendingExceptionSetAside sets aside what the member leaves
    /// pending.
    pub const ce_reactions = .{
        "set_title",
        "set_lang",
        "set_translate",
        "set_dir",
        "set_hidden",
        "set_inert",
        "set_accessKey",
        "set_draggable",
        "set_spellcheck",
        "set_writingSuggestions",
        "set_autocapitalize",
        "set_autocorrect",
        "set_innerText",
        "set_outerText",
        "set_popover",
        "set_headingOffset",
        "set_headingReset",
        "set_containerTiming",
        "set_containerTimingIgnore",
        "set_contentEditable",
        "set_enterKeyHint",
        "set_inputMode",
        "set_virtualKeyboardPolicy",
        "set_autofocus",
        "set_tabIndex",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_title = true,
        .set_title = true,
        .get_lang = true,
        .set_lang = true,
        .get_translate = @hasDecl(HTMLElementImpl, "get_translate"),
        .set_translate = @hasDecl(HTMLElementImpl, "set_translate"),
        .get_dir = @hasDecl(HTMLElementImpl, "get_dir"),
        .set_dir = @hasDecl(HTMLElementImpl, "set_dir"),
        .get_hidden = @hasDecl(HTMLElementImpl, "get_hidden"),
        .set_hidden = @hasDecl(HTMLElementImpl, "set_hidden"),
        .get_inert = true,
        .set_inert = true,
        .get_accessKey = true,
        .set_accessKey = true,
        .get_accessKeyLabel = @hasDecl(HTMLElementImpl, "get_accessKeyLabel"),
        .get_draggable = @hasDecl(HTMLElementImpl, "get_draggable"),
        .set_draggable = @hasDecl(HTMLElementImpl, "set_draggable"),
        .get_spellcheck = @hasDecl(HTMLElementImpl, "get_spellcheck"),
        .set_spellcheck = @hasDecl(HTMLElementImpl, "set_spellcheck"),
        .get_writingSuggestions = @hasDecl(HTMLElementImpl, "get_writingSuggestions"),
        .set_writingSuggestions = true,
        .get_autocapitalize = @hasDecl(HTMLElementImpl, "get_autocapitalize"),
        .set_autocapitalize = true,
        .get_autocorrect = @hasDecl(HTMLElementImpl, "get_autocorrect"),
        .set_autocorrect = @hasDecl(HTMLElementImpl, "set_autocorrect"),
        .get_innerText = @hasDecl(HTMLElementImpl, "get_innerText"),
        .set_innerText = @hasDecl(HTMLElementImpl, "set_innerText"),
        .get_outerText = @hasDecl(HTMLElementImpl, "get_outerText"),
        .set_outerText = @hasDecl(HTMLElementImpl, "set_outerText"),
        .get_popover = @hasDecl(HTMLElementImpl, "get_popover"),
        .set_popover = @hasDecl(HTMLElementImpl, "set_popover"),
        .get_headingOffset = true,
        .set_headingOffset = true,
        .get_headingReset = true,
        .set_headingReset = true,
        .get_containerTiming = true,
        .set_containerTiming = true,
        .get_containerTimingIgnore = true,
        .set_containerTimingIgnore = true,
        .get_scrollParent = @hasDecl(HTMLElementImpl, "get_scrollParent"),
        .get_offsetParent = @hasDecl(HTMLElementImpl, "get_offsetParent"),
        .get_offsetTop = @hasDecl(HTMLElementImpl, "get_offsetTop"),
        .get_offsetLeft = @hasDecl(HTMLElementImpl, "get_offsetLeft"),
        .get_offsetWidth = @hasDecl(HTMLElementImpl, "get_offsetWidth"),
        .get_offsetHeight = @hasDecl(HTMLElementImpl, "get_offsetHeight"),
        .get_editContext = @hasDecl(HTMLElementImpl, "get_editContext"),
        .set_editContext = @hasDecl(HTMLElementImpl, "set_editContext"),
        .get_style = mixins.ElementCSSInlineStyle.implemented.get_style,
        .set_style = mixins.ElementCSSInlineStyle.implemented.set_style,
        .get_attributeStyleMap = mixins.ElementCSSInlineStyle.implemented.get_attributeStyleMap,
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
        .get_contentEditable = mixins.ElementContentEditable.implemented.get_contentEditable,
        .set_contentEditable = mixins.ElementContentEditable.implemented.set_contentEditable,
        .get_enterKeyHint = mixins.ElementContentEditable.implemented.get_enterKeyHint,
        .set_enterKeyHint = mixins.ElementContentEditable.implemented.set_enterKeyHint,
        .get_isContentEditable = mixins.ElementContentEditable.implemented.get_isContentEditable,
        .get_inputMode = mixins.ElementContentEditable.implemented.get_inputMode,
        .set_inputMode = mixins.ElementContentEditable.implemented.set_inputMode,
        .get_virtualKeyboardPolicy = mixins.ElementContentEditable.implemented.get_virtualKeyboardPolicy,
        .set_virtualKeyboardPolicy = mixins.ElementContentEditable.implemented.set_virtualKeyboardPolicy,
        .get_dataset = mixins.HTMLOrSVGOrMathMLElement.implemented.get_dataset,
        .get_nonce = mixins.HTMLOrSVGOrMathMLElement.implemented.get_nonce,
        .set_nonce = mixins.HTMLOrSVGOrMathMLElement.implemented.set_nonce,
        .get_autofocus = mixins.HTMLOrSVGOrMathMLElement.implemented.get_autofocus,
        .set_autofocus = mixins.HTMLOrSVGOrMathMLElement.implemented.set_autofocus,
        .get_tabIndex = mixins.HTMLOrSVGOrMathMLElement.implemented.get_tabIndex,
        .set_tabIndex = mixins.HTMLOrSVGOrMathMLElement.implemented.set_tabIndex,
        .call_attachInternals = @hasDecl(HTMLElementImpl, "call_attachInternals"),
        .call_click = @hasDecl(HTMLElementImpl, "call_click"),
        .call_showPopover = @hasDecl(HTMLElementImpl, "call_showPopover"),
        .call_blur = mixins.HTMLOrSVGOrMathMLElement.implemented.call_blur,
        .call_togglePopover = @hasDecl(HTMLElementImpl, "call_togglePopover"),
        .call_hidePopover = @hasDecl(HTMLElementImpl, "call_hidePopover"),
        .call_focus = mixins.HTMLOrSVGOrMathMLElement.implemented.call_focus,
        .call_constructor = @hasDecl(HTMLElementImpl, "call_constructor"),
    };
};
