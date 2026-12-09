//! Generated from: dom.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const ElementImpl = @import("impls").Element;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Node = @import("interfaces").Node;
const Region = @import("mixins").Region;
const GeometryUtils = @import("mixins").GeometryUtils;
const ParentNode = @import("mixins").ParentNode;
const NonDocumentTypeChildNode = @import("mixins").NonDocumentTypeChildNode;
const ChildNode = @import("mixins").ChildNode;
const Slottable = @import("mixins").Slottable;
const ARIAMixin = @import("mixins").ARIAMixin;
const ARIANotifyMixin = @import("mixins").ARIANotifyMixin;
const Animatable = @import("mixins").Animatable;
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
const TrustedHTMLOrDOMString = @import("typedefs").TrustedHTMLOrDOMString;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const WritableStream = @import("interfaces").WritableStream;
const CSSPseudoElement = @import("interfaces").CSSPseudoElement;
const SetHTMLOptions = @import("dictionaries").SetHTMLOptions;
const CustomElementRegistry = @import("interfaces").CustomElementRegistry;
const Range = @import("interfaces").Range;
const Animation = @import("interfaces").Animation;
const Event = @import("interfaces").Event;
const TrustedTypeOrDOMString = @import("typedefs").TrustedTypeOrDOMString;
const DOMString = @import("typedefs").DOMString;
const DOMRectList = @import("interfaces").DOMRectList;
const ScrollResult = @import("dictionaries").ScrollResult;
const GetHTMLOptions = @import("dictionaries").GetHTMLOptions;
const Document = @import("interfaces").Document;
const ScrollToOptions = @import("dictionaries").ScrollToOptions;
const DOMRectReadOnly = @import("interfaces").DOMRectReadOnly;
const DOMQuad = @import("interfaces").DOMQuad;
const HTMLSlotElement = @import("interfaces").HTMLSlotElement;
const SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions = @import("typedefs").SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const StylePropertyMapReadOnly = @import("interfaces").StylePropertyMapReadOnly;
const DOMTokenList = @import("interfaces").DOMTokenList;
const DOMRect = @import("interfaces").DOMRect;
const ViewTransition = @import("interfaces").ViewTransition;
const SpatialNavigationSearchOptions = @import("dictionaries").SpatialNavigationSearchOptions;
const GetAnimationsOptions = @import("dictionaries").GetAnimationsOptions;
const EventHandler = @import("typedefs").EventHandler;
const ConvertCoordinateOptions = @import("dictionaries").ConvertCoordinateOptions;
const UnrestrictedDoubleOrKeyframeAnimationOptions = @import("typedefs").UnrestrictedDoubleOrKeyframeAnimationOptions;
const SpatialNavigationDirection = @import("enums").SpatialNavigationDirection;
const ShadowRoot = @import("interfaces").ShadowRoot;
const Attr = @import("interfaces").Attr;
const TrustedHTML = @import("interfaces").TrustedHTML;
const DOMQuadInit = @import("dictionaries").DOMQuadInit;
const FullscreenOptions = @import("dictionaries").FullscreenOptions;
const NodeList = @import("interfaces").NodeList;
const AriaNotificationOptions = @import("dictionaries").AriaNotificationOptions;
const Observable = @import("interfaces").Observable;
const DOMPoint = @import("interfaces").DOMPoint;
const BooleanOrScrollIntoViewOptions = @import("typedefs").BooleanOrScrollIntoViewOptions;
const PointerLockOptions = @import("dictionaries").PointerLockOptions;
const GetRootNodeOptions = @import("dictionaries").GetRootNodeOptions;
const ShadowRootInit = @import("dictionaries").ShadowRootInit;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;

pub const Element = struct {
    pub const Meta = struct {
        pub const name = "Element";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = Node.State;
        pub const ParentInterface = Node;
        pub const MixinTypes = &.{
            Region,
            GeometryUtils,
            ParentNode,
            NonDocumentTypeChildNode,
            ChildNode,
            Slottable,
            ARIAMixin,
            ARIANotifyMixin,
            Animatable,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("Element", implemented, .{
            .{ "namespaceURI", "get_namespaceURI", null },
            .{ "prefix", "get_prefix", null },
            .{ "localName", "get_localName", null },
            .{ "tagName", "get_tagName", null },
            .{ "id", "get_id", "set_id" },
            .{ "className", "get_className", "set_className" },
            .{ "classList", "get_classList", "set_classList" },
            .{ "slot", "get_slot", "set_slot" },
            .{ "attributes", "get_attributes", null },
            .{ "shadowRoot", "get_shadowRoot", null },
            .{ "customElementRegistry", "get_customElementRegistry", null },
            .{ "part", "get_part", "set_part" },
            .{ "activeViewTransition", "get_activeViewTransition", null },
            .{ "scrollTop", "get_scrollTop", "set_scrollTop" },
            .{ "scrollLeft", "get_scrollLeft", "set_scrollLeft" },
            .{ "scrollWidth", "get_scrollWidth", null },
            .{ "scrollHeight", "get_scrollHeight", null },
            .{ "clientTop", "get_clientTop", null },
            .{ "clientLeft", "get_clientLeft", null },
            .{ "clientWidth", "get_clientWidth", null },
            .{ "clientHeight", "get_clientHeight", null },
            .{ "currentCSSZoom", "get_currentCSSZoom", null },
            .{ "elementTiming", "get_elementTiming", "set_elementTiming" },
            .{ "onfullscreenchange", "get_onfullscreenchange", "set_onfullscreenchange" },
            .{ "onfullscreenerror", "get_onfullscreenerror", "set_onfullscreenerror" },
            .{ "innerHTML", "get_innerHTML", "set_innerHTML" },
            .{ "outerHTML", "get_outerHTML", "set_outerHTML" },
            .{ "regionOverset", "get_regionOverset", null },
            .{ "children", "get_children", null },
            .{ "firstElementChild", "get_firstElementChild", null },
            .{ "lastElementChild", "get_lastElementChild", null },
            .{ "childElementCount", "get_childElementCount", null },
            .{ "previousElementSibling", "get_previousElementSibling", null },
            .{ "nextElementSibling", "get_nextElementSibling", null },
            .{ "assignedSlot", "get_assignedSlot", null },
            .{ "role", "get_role", "set_role" },
            .{ "ariaActiveDescendantElement", "get_ariaActiveDescendantElement", "set_ariaActiveDescendantElement" },
            .{ "ariaAtomic", "get_ariaAtomic", "set_ariaAtomic" },
            .{ "ariaAutoComplete", "get_ariaAutoComplete", "set_ariaAutoComplete" },
            .{ "ariaBrailleLabel", "get_ariaBrailleLabel", "set_ariaBrailleLabel" },
            .{ "ariaBrailleRoleDescription", "get_ariaBrailleRoleDescription", "set_ariaBrailleRoleDescription" },
            .{ "ariaBusy", "get_ariaBusy", "set_ariaBusy" },
            .{ "ariaChecked", "get_ariaChecked", "set_ariaChecked" },
            .{ "ariaColCount", "get_ariaColCount", "set_ariaColCount" },
            .{ "ariaColIndex", "get_ariaColIndex", "set_ariaColIndex" },
            .{ "ariaColIndexText", "get_ariaColIndexText", "set_ariaColIndexText" },
            .{ "ariaColSpan", "get_ariaColSpan", "set_ariaColSpan" },
            .{ "ariaControlsElements", "get_ariaControlsElements", "set_ariaControlsElements" },
            .{ "ariaCurrent", "get_ariaCurrent", "set_ariaCurrent" },
            .{ "ariaDescribedByElements", "get_ariaDescribedByElements", "set_ariaDescribedByElements" },
            .{ "ariaDescription", "get_ariaDescription", "set_ariaDescription" },
            .{ "ariaDetailsElements", "get_ariaDetailsElements", "set_ariaDetailsElements" },
            .{ "ariaDisabled", "get_ariaDisabled", "set_ariaDisabled" },
            .{ "ariaErrorMessageElements", "get_ariaErrorMessageElements", "set_ariaErrorMessageElements" },
            .{ "ariaExpanded", "get_ariaExpanded", "set_ariaExpanded" },
            .{ "ariaFlowToElements", "get_ariaFlowToElements", "set_ariaFlowToElements" },
            .{ "ariaHasPopup", "get_ariaHasPopup", "set_ariaHasPopup" },
            .{ "ariaHidden", "get_ariaHidden", "set_ariaHidden" },
            .{ "ariaInvalid", "get_ariaInvalid", "set_ariaInvalid" },
            .{ "ariaKeyShortcuts", "get_ariaKeyShortcuts", "set_ariaKeyShortcuts" },
            .{ "ariaLabel", "get_ariaLabel", "set_ariaLabel" },
            .{ "ariaLabelledByElements", "get_ariaLabelledByElements", "set_ariaLabelledByElements" },
            .{ "ariaLevel", "get_ariaLevel", "set_ariaLevel" },
            .{ "ariaLive", "get_ariaLive", "set_ariaLive" },
            .{ "ariaModal", "get_ariaModal", "set_ariaModal" },
            .{ "ariaMultiLine", "get_ariaMultiLine", "set_ariaMultiLine" },
            .{ "ariaMultiSelectable", "get_ariaMultiSelectable", "set_ariaMultiSelectable" },
            .{ "ariaOrientation", "get_ariaOrientation", "set_ariaOrientation" },
            .{ "ariaOwnsElements", "get_ariaOwnsElements", "set_ariaOwnsElements" },
            .{ "ariaPlaceholder", "get_ariaPlaceholder", "set_ariaPlaceholder" },
            .{ "ariaPosInSet", "get_ariaPosInSet", "set_ariaPosInSet" },
            .{ "ariaPressed", "get_ariaPressed", "set_ariaPressed" },
            .{ "ariaReadOnly", "get_ariaReadOnly", "set_ariaReadOnly" },
            .{ "ariaRelevant", "get_ariaRelevant", "set_ariaRelevant" },
            .{ "ariaRequired", "get_ariaRequired", "set_ariaRequired" },
            .{ "ariaRoleDescription", "get_ariaRoleDescription", "set_ariaRoleDescription" },
            .{ "ariaRowCount", "get_ariaRowCount", "set_ariaRowCount" },
            .{ "ariaRowIndex", "get_ariaRowIndex", "set_ariaRowIndex" },
            .{ "ariaRowIndexText", "get_ariaRowIndexText", "set_ariaRowIndexText" },
            .{ "ariaRowSpan", "get_ariaRowSpan", "set_ariaRowSpan" },
            .{ "ariaSelected", "get_ariaSelected", "set_ariaSelected" },
            .{ "ariaSetSize", "get_ariaSetSize", "set_ariaSetSize" },
            .{ "ariaSort", "get_ariaSort", "set_ariaSort" },
            .{ "ariaValueMax", "get_ariaValueMax", "set_ariaValueMax" },
            .{ "ariaValueMin", "get_ariaValueMin", "set_ariaValueMin" },
            .{ "ariaValueNow", "get_ariaValueNow", "set_ariaValueNow" },
            .{ "ariaValueText", "get_ariaValueText", "set_ariaValueText" },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "classList",
            "attributes",
            "part",
            "children",
        };

        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and
        /// the binding gives each isolated world a frozen array of its own.
        pub const frozen_array_attributes = .{
            "ariaControlsElements",
            "ariaDescribedByElements",
            "ariaDetailsElements",
            "ariaErrorMessageElements",
            "ariaFlowToElements",
            "ariaLabelledByElements",
            "ariaOwnsElements",
        };

        /// [PutForwards] attributes: setting the attribute forwards to a property on the value
        /// Format: { "attrName", "forwardedProperty" }
        pub const put_forwards_attributes = webidl.exposure.rows(.{
            .{ implemented.get_classList, .{ "classList", "value" } },
            .{ implemented.get_part, .{ "part", "value" } },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "hasAttributes", "call_hasAttributes", 0 },
            .{ "getAttributeNames", "call_getAttributeNames", 0 },
            .{ "getAttribute", "call_getAttribute", 1 },
            .{ "getAttributeNS", "call_getAttributeNS", 2 },
            .{ "setAttribute", "call_setAttribute", 2 },
            .{ "setAttributeNS", "call_setAttributeNS", 3 },
            .{ "removeAttribute", "call_removeAttribute", 1 },
            .{ "removeAttributeNS", "call_removeAttributeNS", 2 },
            .{ "toggleAttribute", "call_toggleAttribute", 1 },
            .{ "hasAttribute", "call_hasAttribute", 1 },
            .{ "hasAttributeNS", "call_hasAttributeNS", 2 },
            .{ "getAttributeNode", "call_getAttributeNode", 1 },
            .{ "getAttributeNodeNS", "call_getAttributeNodeNS", 2 },
            .{ "setAttributeNode", "call_setAttributeNode", 1 },
            .{ "setAttributeNodeNS", "call_setAttributeNodeNS", 1 },
            .{ "removeAttributeNode", "call_removeAttributeNode", 1 },
            .{ "attachShadow", "call_attachShadow", 1 },
            .{ "closest", "call_closest", 1 },
            .{ "matches", "call_matches", 1 },
            .{ "webkitMatchesSelector", "call_webkitMatchesSelector", 1 },
            .{ "getElementsByTagName", "call_getElementsByTagName", 1 },
            .{ "getElementsByTagNameNS", "call_getElementsByTagNameNS", 2 },
            .{ "getElementsByClassName", "call_getElementsByClassName", 1 },
            .{ "insertAdjacentElement", "call_insertAdjacentElement", 2 },
            .{ "insertAdjacentText", "call_insertAdjacentText", 2 },
            .{ "getSpatialNavigationContainer", "call_getSpatialNavigationContainer", 0 },
            .{ "focusableAreas", "call_focusableAreas", 0 },
            .{ "spatialNavigationSearch", "call_spatialNavigationSearch", 1 },
            .{ "pseudo", "call_pseudo", 1 },
            .{ "computedStyleMap", "call_computedStyleMap", 0 },
            .{ "startViewTransition", "call_startViewTransition", 0 },
            .{ "getClientRects", "call_getClientRects", 0 },
            .{ "getBoundingClientRect", "call_getBoundingClientRect", 0 },
            .{ "checkVisibility", "call_checkVisibility", 0 },
            .{ "scrollIntoView", "call_scrollIntoView", 0 },
            .{ "scroll", "call_scroll", 0 },
            .{ "scrollTo", "call_scrollTo", 0 },
            .{ "scrollBy", "call_scrollBy", 0 },
            .{ "requestFullscreen", "call_requestFullscreen", 0 },
            .{ "streamHTML", "call_streamHTML", 0 },
            .{ "streamAppendHTML", "call_streamAppendHTML", 0 },
            .{ "streamPrependHTML", "call_streamPrependHTML", 0 },
            .{ "streamHTMLUnsafe", "call_streamHTMLUnsafe", 0 },
            .{ "streamAppendHTMLUnsafe", "call_streamAppendHTMLUnsafe", 0 },
            .{ "streamPrependHTMLUnsafe", "call_streamPrependHTMLUnsafe", 0 },
            .{ "setHTML", "call_setHTML", 1 },
            .{ "appendHTML", "call_appendHTML", 1 },
            .{ "prependHTML", "call_prependHTML", 1 },
            .{ "setHTMLUnsafe", "call_setHTMLUnsafe", 1 },
            .{ "appendHTMLUnsafe", "call_appendHTMLUnsafe", 1 },
            .{ "prependHTMLUnsafe", "call_prependHTMLUnsafe", 1 },
            .{ "getHTML", "call_getHTML", 0 },
            .{ "insertAdjacentHTML", "call_insertAdjacentHTML", 2 },
            .{ "setPointerCapture", "call_setPointerCapture", 1 },
            .{ "releasePointerCapture", "call_releasePointerCapture", 1 },
            .{ "hasPointerCapture", "call_hasPointerCapture", 1 },
            .{ "requestPointerLock", "call_requestPointerLock", 0 },
            .{ "getRegionFlowRanges", "call_getRegionFlowRanges", 0 },
            .{ "getBoxQuads", "call_getBoxQuads", 0 },
            .{ "convertQuadFromNode", "call_convertQuadFromNode", 2 },
            .{ "convertRectFromNode", "call_convertRectFromNode", 2 },
            .{ "convertPointFromNode", "call_convertPointFromNode", 2 },
            .{ "prepend", "call_prepend", 0 },
            .{ "append", "call_append", 0 },
            .{ "replaceChildren", "call_replaceChildren", 0 },
            .{ "moveBefore", "call_moveBefore", 2 },
            .{ "querySelector", "call_querySelector", 1 },
            .{ "querySelectorAll", "call_querySelectorAll", 1 },
            .{ "streamBeforeHTML", "call_streamBeforeHTML", 0 },
            .{ "streamAfterHTML", "call_streamAfterHTML", 0 },
            .{ "streamReplaceWithHTML", "call_streamReplaceWithHTML", 0 },
            .{ "streamBeforeHTMLUnsafe", "call_streamBeforeHTMLUnsafe", 0 },
            .{ "streamAfterHTMLUnsafe", "call_streamAfterHTMLUnsafe", 0 },
            .{ "streamReplaceWithHTMLUnsafe", "call_streamReplaceWithHTMLUnsafe", 0 },
            .{ "beforeHTML", "call_beforeHTML", 1 },
            .{ "afterHTML", "call_afterHTML", 1 },
            .{ "replaceWithHTML", "call_replaceWithHTML", 1 },
            .{ "beforeHTMLUnsafe", "call_beforeHTMLUnsafe", 1 },
            .{ "afterHTMLUnsafe", "call_afterHTMLUnsafe", 1 },
            .{ "replaceWithHTMLUnsafe", "call_replaceWithHTMLUnsafe", 1 },
            .{ "before", "call_before", 0 },
            .{ "after", "call_after", 0 },
            .{ "replaceWith", "call_replaceWith", 0 },
            .{ "remove", "call_remove", 0 },
            .{ "ariaNotify", "call_ariaNotify", 1 },
            .{ "animate", "call_animate", 1 },
            .{ "getAnimations", "call_getAnimations", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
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
            "scrollTo",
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
        pub const eager_properties = webidl.exposure.attributes("Element", implemented, .{
            .{ "namespaceURI", "get_namespaceURI", null },
            .{ "prefix", "get_prefix", null },
            .{ "localName", "get_localName", null },
            .{ "tagName", "get_tagName", null },
            .{ "id", "get_id", "set_id" },
            .{ "className", "get_className", "set_className" },
            .{ "classList", "get_classList", "set_classList" },
            .{ "slot", "get_slot", "set_slot" },
            .{ "attributes", "get_attributes", null },
            .{ "shadowRoot", "get_shadowRoot", null },
            .{ "customElementRegistry", "get_customElementRegistry", null },
            .{ "part", "get_part", "set_part" },
            .{ "activeViewTransition", "get_activeViewTransition", null },
            .{ "scrollTop", "get_scrollTop", "set_scrollTop" },
            .{ "scrollLeft", "get_scrollLeft", "set_scrollLeft" },
            .{ "scrollWidth", "get_scrollWidth", null },
            .{ "scrollHeight", "get_scrollHeight", null },
            .{ "clientTop", "get_clientTop", null },
            .{ "clientLeft", "get_clientLeft", null },
            .{ "clientWidth", "get_clientWidth", null },
            .{ "clientHeight", "get_clientHeight", null },
            .{ "currentCSSZoom", "get_currentCSSZoom", null },
            .{ "elementTiming", "get_elementTiming", "set_elementTiming" },
            .{ "onfullscreenchange", "get_onfullscreenchange", "set_onfullscreenchange" },
            .{ "onfullscreenerror", "get_onfullscreenerror", "set_onfullscreenerror" },
            .{ "innerHTML", "get_innerHTML", "set_innerHTML" },
            .{ "outerHTML", "get_outerHTML", "set_outerHTML" },
            .{ "regionOverset", "get_regionOverset", null },
            .{ "children", "get_children", null },
            .{ "firstElementChild", "get_firstElementChild", null },
            .{ "lastElementChild", "get_lastElementChild", null },
            .{ "childElementCount", "get_childElementCount", null },
            .{ "previousElementSibling", "get_previousElementSibling", null },
            .{ "nextElementSibling", "get_nextElementSibling", null },
            .{ "assignedSlot", "get_assignedSlot", null },
            .{ "role", "get_role", "set_role" },
            .{ "ariaActiveDescendantElement", "get_ariaActiveDescendantElement", "set_ariaActiveDescendantElement" },
            .{ "ariaAtomic", "get_ariaAtomic", "set_ariaAtomic" },
            .{ "ariaAutoComplete", "get_ariaAutoComplete", "set_ariaAutoComplete" },
            .{ "ariaBrailleLabel", "get_ariaBrailleLabel", "set_ariaBrailleLabel" },
            .{ "ariaBrailleRoleDescription", "get_ariaBrailleRoleDescription", "set_ariaBrailleRoleDescription" },
            .{ "ariaBusy", "get_ariaBusy", "set_ariaBusy" },
            .{ "ariaChecked", "get_ariaChecked", "set_ariaChecked" },
            .{ "ariaColCount", "get_ariaColCount", "set_ariaColCount" },
            .{ "ariaColIndex", "get_ariaColIndex", "set_ariaColIndex" },
            .{ "ariaColIndexText", "get_ariaColIndexText", "set_ariaColIndexText" },
            .{ "ariaColSpan", "get_ariaColSpan", "set_ariaColSpan" },
            .{ "ariaControlsElements", "get_ariaControlsElements", "set_ariaControlsElements" },
            .{ "ariaCurrent", "get_ariaCurrent", "set_ariaCurrent" },
            .{ "ariaDescribedByElements", "get_ariaDescribedByElements", "set_ariaDescribedByElements" },
            .{ "ariaDescription", "get_ariaDescription", "set_ariaDescription" },
            .{ "ariaDetailsElements", "get_ariaDetailsElements", "set_ariaDetailsElements" },
            .{ "ariaDisabled", "get_ariaDisabled", "set_ariaDisabled" },
            .{ "ariaErrorMessageElements", "get_ariaErrorMessageElements", "set_ariaErrorMessageElements" },
            .{ "ariaExpanded", "get_ariaExpanded", "set_ariaExpanded" },
            .{ "ariaFlowToElements", "get_ariaFlowToElements", "set_ariaFlowToElements" },
            .{ "ariaHasPopup", "get_ariaHasPopup", "set_ariaHasPopup" },
            .{ "ariaHidden", "get_ariaHidden", "set_ariaHidden" },
            .{ "ariaInvalid", "get_ariaInvalid", "set_ariaInvalid" },
            .{ "ariaKeyShortcuts", "get_ariaKeyShortcuts", "set_ariaKeyShortcuts" },
            .{ "ariaLabel", "get_ariaLabel", "set_ariaLabel" },
            .{ "ariaLabelledByElements", "get_ariaLabelledByElements", "set_ariaLabelledByElements" },
            .{ "ariaLevel", "get_ariaLevel", "set_ariaLevel" },
            .{ "ariaLive", "get_ariaLive", "set_ariaLive" },
            .{ "ariaModal", "get_ariaModal", "set_ariaModal" },
            .{ "ariaMultiLine", "get_ariaMultiLine", "set_ariaMultiLine" },
            .{ "ariaMultiSelectable", "get_ariaMultiSelectable", "set_ariaMultiSelectable" },
            .{ "ariaOrientation", "get_ariaOrientation", "set_ariaOrientation" },
            .{ "ariaOwnsElements", "get_ariaOwnsElements", "set_ariaOwnsElements" },
            .{ "ariaPlaceholder", "get_ariaPlaceholder", "set_ariaPlaceholder" },
            .{ "ariaPosInSet", "get_ariaPosInSet", "set_ariaPosInSet" },
            .{ "ariaPressed", "get_ariaPressed", "set_ariaPressed" },
            .{ "ariaReadOnly", "get_ariaReadOnly", "set_ariaReadOnly" },
            .{ "ariaRelevant", "get_ariaRelevant", "set_ariaRelevant" },
            .{ "ariaRequired", "get_ariaRequired", "set_ariaRequired" },
            .{ "ariaRoleDescription", "get_ariaRoleDescription", "set_ariaRoleDescription" },
            .{ "ariaRowCount", "get_ariaRowCount", "set_ariaRowCount" },
            .{ "ariaRowIndex", "get_ariaRowIndex", "set_ariaRowIndex" },
            .{ "ariaRowIndexText", "get_ariaRowIndexText", "set_ariaRowIndexText" },
            .{ "ariaRowSpan", "get_ariaRowSpan", "set_ariaRowSpan" },
            .{ "ariaSelected", "get_ariaSelected", "set_ariaSelected" },
            .{ "ariaSetSize", "get_ariaSetSize", "set_ariaSetSize" },
            .{ "ariaSort", "get_ariaSort", "set_ariaSort" },
            .{ "ariaValueMax", "get_ariaValueMax", "set_ariaValueMax" },
            .{ "ariaValueMin", "get_ariaValueMin", "set_ariaValueMin" },
            .{ "ariaValueNow", "get_ariaValueNow", "set_ariaValueNow" },
            .{ "ariaValueText", "get_ariaValueText", "set_ariaValueText" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("Element", implemented, .{});

        pub const has_constructor = false;

        /// Members marked with [Unscopable] extended attribute
        pub const unscopables = .{
            "slot",
            "prepend",
            "append",
            "replaceChildren",
            "before",
            "after",
            "replaceWith",
            "remove",
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*ElementImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_activeViewTransition = if (implemented.get_activeViewTransition) &get_activeViewTransition else null,
        .get_ariaActiveDescendantElement = if (implemented.get_ariaActiveDescendantElement) &get_ariaActiveDescendantElement else null,
        .get_ariaAtomic = if (implemented.get_ariaAtomic) &get_ariaAtomic else null,
        .get_ariaAutoComplete = if (implemented.get_ariaAutoComplete) &get_ariaAutoComplete else null,
        .get_ariaBrailleLabel = if (implemented.get_ariaBrailleLabel) &get_ariaBrailleLabel else null,
        .get_ariaBrailleRoleDescription = if (implemented.get_ariaBrailleRoleDescription) &get_ariaBrailleRoleDescription else null,
        .get_ariaBusy = if (implemented.get_ariaBusy) &get_ariaBusy else null,
        .get_ariaChecked = if (implemented.get_ariaChecked) &get_ariaChecked else null,
        .get_ariaColCount = if (implemented.get_ariaColCount) &get_ariaColCount else null,
        .get_ariaColIndex = if (implemented.get_ariaColIndex) &get_ariaColIndex else null,
        .get_ariaColIndexText = if (implemented.get_ariaColIndexText) &get_ariaColIndexText else null,
        .get_ariaColSpan = if (implemented.get_ariaColSpan) &get_ariaColSpan else null,
        .get_ariaControlsElements = if (implemented.get_ariaControlsElements) &get_ariaControlsElements else null,
        .get_ariaCurrent = if (implemented.get_ariaCurrent) &get_ariaCurrent else null,
        .get_ariaDescribedByElements = if (implemented.get_ariaDescribedByElements) &get_ariaDescribedByElements else null,
        .get_ariaDescription = if (implemented.get_ariaDescription) &get_ariaDescription else null,
        .get_ariaDetailsElements = if (implemented.get_ariaDetailsElements) &get_ariaDetailsElements else null,
        .get_ariaDisabled = if (implemented.get_ariaDisabled) &get_ariaDisabled else null,
        .get_ariaErrorMessageElements = if (implemented.get_ariaErrorMessageElements) &get_ariaErrorMessageElements else null,
        .get_ariaExpanded = if (implemented.get_ariaExpanded) &get_ariaExpanded else null,
        .get_ariaFlowToElements = if (implemented.get_ariaFlowToElements) &get_ariaFlowToElements else null,
        .get_ariaHasPopup = if (implemented.get_ariaHasPopup) &get_ariaHasPopup else null,
        .get_ariaHidden = if (implemented.get_ariaHidden) &get_ariaHidden else null,
        .get_ariaInvalid = if (implemented.get_ariaInvalid) &get_ariaInvalid else null,
        .get_ariaKeyShortcuts = if (implemented.get_ariaKeyShortcuts) &get_ariaKeyShortcuts else null,
        .get_ariaLabel = if (implemented.get_ariaLabel) &get_ariaLabel else null,
        .get_ariaLabelledByElements = if (implemented.get_ariaLabelledByElements) &get_ariaLabelledByElements else null,
        .get_ariaLevel = if (implemented.get_ariaLevel) &get_ariaLevel else null,
        .get_ariaLive = if (implemented.get_ariaLive) &get_ariaLive else null,
        .get_ariaModal = if (implemented.get_ariaModal) &get_ariaModal else null,
        .get_ariaMultiLine = if (implemented.get_ariaMultiLine) &get_ariaMultiLine else null,
        .get_ariaMultiSelectable = if (implemented.get_ariaMultiSelectable) &get_ariaMultiSelectable else null,
        .get_ariaOrientation = if (implemented.get_ariaOrientation) &get_ariaOrientation else null,
        .get_ariaOwnsElements = if (implemented.get_ariaOwnsElements) &get_ariaOwnsElements else null,
        .get_ariaPlaceholder = if (implemented.get_ariaPlaceholder) &get_ariaPlaceholder else null,
        .get_ariaPosInSet = if (implemented.get_ariaPosInSet) &get_ariaPosInSet else null,
        .get_ariaPressed = if (implemented.get_ariaPressed) &get_ariaPressed else null,
        .get_ariaReadOnly = if (implemented.get_ariaReadOnly) &get_ariaReadOnly else null,
        .get_ariaRelevant = if (implemented.get_ariaRelevant) &get_ariaRelevant else null,
        .get_ariaRequired = if (implemented.get_ariaRequired) &get_ariaRequired else null,
        .get_ariaRoleDescription = if (implemented.get_ariaRoleDescription) &get_ariaRoleDescription else null,
        .get_ariaRowCount = if (implemented.get_ariaRowCount) &get_ariaRowCount else null,
        .get_ariaRowIndex = if (implemented.get_ariaRowIndex) &get_ariaRowIndex else null,
        .get_ariaRowIndexText = if (implemented.get_ariaRowIndexText) &get_ariaRowIndexText else null,
        .get_ariaRowSpan = if (implemented.get_ariaRowSpan) &get_ariaRowSpan else null,
        .get_ariaSelected = if (implemented.get_ariaSelected) &get_ariaSelected else null,
        .get_ariaSetSize = if (implemented.get_ariaSetSize) &get_ariaSetSize else null,
        .get_ariaSort = if (implemented.get_ariaSort) &get_ariaSort else null,
        .get_ariaValueMax = if (implemented.get_ariaValueMax) &get_ariaValueMax else null,
        .get_ariaValueMin = if (implemented.get_ariaValueMin) &get_ariaValueMin else null,
        .get_ariaValueNow = if (implemented.get_ariaValueNow) &get_ariaValueNow else null,
        .get_ariaValueText = if (implemented.get_ariaValueText) &get_ariaValueText else null,
        .get_assignedSlot = if (implemented.get_assignedSlot) &get_assignedSlot else null,
        .get_attributes = if (implemented.get_attributes) &get_attributes else null,
        .get_childElementCount = if (implemented.get_childElementCount) &get_childElementCount else null,
        .get_children = if (implemented.get_children) &get_children else null,
        .get_classList = if (implemented.get_classList) &get_classList else null,
        .get_className = if (implemented.get_className) &get_className else null,
        .get_clientHeight = if (implemented.get_clientHeight) &get_clientHeight else null,
        .get_clientLeft = if (implemented.get_clientLeft) &get_clientLeft else null,
        .get_clientTop = if (implemented.get_clientTop) &get_clientTop else null,
        .get_clientWidth = if (implemented.get_clientWidth) &get_clientWidth else null,
        .get_currentCSSZoom = if (implemented.get_currentCSSZoom) &get_currentCSSZoom else null,
        .get_customElementRegistry = if (implemented.get_customElementRegistry) &get_customElementRegistry else null,
        .get_elementTiming = if (implemented.get_elementTiming) &get_elementTiming else null,
        .get_firstElementChild = if (implemented.get_firstElementChild) &get_firstElementChild else null,
        .get_id = if (implemented.get_id) &get_id else null,
        .get_innerHTML = if (implemented.get_innerHTML) &get_innerHTML else null,
        .get_lastElementChild = if (implemented.get_lastElementChild) &get_lastElementChild else null,
        .get_localName = if (implemented.get_localName) &get_localName else null,
        .get_namespaceURI = if (implemented.get_namespaceURI) &get_namespaceURI else null,
        .get_nextElementSibling = if (implemented.get_nextElementSibling) &get_nextElementSibling else null,
        .get_onfullscreenchange = if (implemented.get_onfullscreenchange) &get_onfullscreenchange else null,
        .get_onfullscreenerror = if (implemented.get_onfullscreenerror) &get_onfullscreenerror else null,
        .get_outerHTML = if (implemented.get_outerHTML) &get_outerHTML else null,
        .get_part = if (implemented.get_part) &get_part else null,
        .get_prefix = if (implemented.get_prefix) &get_prefix else null,
        .get_previousElementSibling = if (implemented.get_previousElementSibling) &get_previousElementSibling else null,
        .get_regionOverset = if (implemented.get_regionOverset) &get_regionOverset else null,
        .get_role = if (implemented.get_role) &get_role else null,
        .get_scrollHeight = if (implemented.get_scrollHeight) &get_scrollHeight else null,
        .get_scrollLeft = if (implemented.get_scrollLeft) &get_scrollLeft else null,
        .get_scrollTop = if (implemented.get_scrollTop) &get_scrollTop else null,
        .get_scrollWidth = if (implemented.get_scrollWidth) &get_scrollWidth else null,
        .get_shadowRoot = if (implemented.get_shadowRoot) &get_shadowRoot else null,
        .get_slot = if (implemented.get_slot) &get_slot else null,
        .get_tagName = if (implemented.get_tagName) &get_tagName else null,

        .set_ariaActiveDescendantElement = if (implemented.set_ariaActiveDescendantElement) &set_ariaActiveDescendantElement else null,
        .set_ariaAtomic = if (implemented.set_ariaAtomic) &set_ariaAtomic else null,
        .set_ariaAutoComplete = if (implemented.set_ariaAutoComplete) &set_ariaAutoComplete else null,
        .set_ariaBrailleLabel = if (implemented.set_ariaBrailleLabel) &set_ariaBrailleLabel else null,
        .set_ariaBrailleRoleDescription = if (implemented.set_ariaBrailleRoleDescription) &set_ariaBrailleRoleDescription else null,
        .set_ariaBusy = if (implemented.set_ariaBusy) &set_ariaBusy else null,
        .set_ariaChecked = if (implemented.set_ariaChecked) &set_ariaChecked else null,
        .set_ariaColCount = if (implemented.set_ariaColCount) &set_ariaColCount else null,
        .set_ariaColIndex = if (implemented.set_ariaColIndex) &set_ariaColIndex else null,
        .set_ariaColIndexText = if (implemented.set_ariaColIndexText) &set_ariaColIndexText else null,
        .set_ariaColSpan = if (implemented.set_ariaColSpan) &set_ariaColSpan else null,
        .set_ariaControlsElements = if (implemented.set_ariaControlsElements) &set_ariaControlsElements else null,
        .set_ariaCurrent = if (implemented.set_ariaCurrent) &set_ariaCurrent else null,
        .set_ariaDescribedByElements = if (implemented.set_ariaDescribedByElements) &set_ariaDescribedByElements else null,
        .set_ariaDescription = if (implemented.set_ariaDescription) &set_ariaDescription else null,
        .set_ariaDetailsElements = if (implemented.set_ariaDetailsElements) &set_ariaDetailsElements else null,
        .set_ariaDisabled = if (implemented.set_ariaDisabled) &set_ariaDisabled else null,
        .set_ariaErrorMessageElements = if (implemented.set_ariaErrorMessageElements) &set_ariaErrorMessageElements else null,
        .set_ariaExpanded = if (implemented.set_ariaExpanded) &set_ariaExpanded else null,
        .set_ariaFlowToElements = if (implemented.set_ariaFlowToElements) &set_ariaFlowToElements else null,
        .set_ariaHasPopup = if (implemented.set_ariaHasPopup) &set_ariaHasPopup else null,
        .set_ariaHidden = if (implemented.set_ariaHidden) &set_ariaHidden else null,
        .set_ariaInvalid = if (implemented.set_ariaInvalid) &set_ariaInvalid else null,
        .set_ariaKeyShortcuts = if (implemented.set_ariaKeyShortcuts) &set_ariaKeyShortcuts else null,
        .set_ariaLabel = if (implemented.set_ariaLabel) &set_ariaLabel else null,
        .set_ariaLabelledByElements = if (implemented.set_ariaLabelledByElements) &set_ariaLabelledByElements else null,
        .set_ariaLevel = if (implemented.set_ariaLevel) &set_ariaLevel else null,
        .set_ariaLive = if (implemented.set_ariaLive) &set_ariaLive else null,
        .set_ariaModal = if (implemented.set_ariaModal) &set_ariaModal else null,
        .set_ariaMultiLine = if (implemented.set_ariaMultiLine) &set_ariaMultiLine else null,
        .set_ariaMultiSelectable = if (implemented.set_ariaMultiSelectable) &set_ariaMultiSelectable else null,
        .set_ariaOrientation = if (implemented.set_ariaOrientation) &set_ariaOrientation else null,
        .set_ariaOwnsElements = if (implemented.set_ariaOwnsElements) &set_ariaOwnsElements else null,
        .set_ariaPlaceholder = if (implemented.set_ariaPlaceholder) &set_ariaPlaceholder else null,
        .set_ariaPosInSet = if (implemented.set_ariaPosInSet) &set_ariaPosInSet else null,
        .set_ariaPressed = if (implemented.set_ariaPressed) &set_ariaPressed else null,
        .set_ariaReadOnly = if (implemented.set_ariaReadOnly) &set_ariaReadOnly else null,
        .set_ariaRelevant = if (implemented.set_ariaRelevant) &set_ariaRelevant else null,
        .set_ariaRequired = if (implemented.set_ariaRequired) &set_ariaRequired else null,
        .set_ariaRoleDescription = if (implemented.set_ariaRoleDescription) &set_ariaRoleDescription else null,
        .set_ariaRowCount = if (implemented.set_ariaRowCount) &set_ariaRowCount else null,
        .set_ariaRowIndex = if (implemented.set_ariaRowIndex) &set_ariaRowIndex else null,
        .set_ariaRowIndexText = if (implemented.set_ariaRowIndexText) &set_ariaRowIndexText else null,
        .set_ariaRowSpan = if (implemented.set_ariaRowSpan) &set_ariaRowSpan else null,
        .set_ariaSelected = if (implemented.set_ariaSelected) &set_ariaSelected else null,
        .set_ariaSetSize = if (implemented.set_ariaSetSize) &set_ariaSetSize else null,
        .set_ariaSort = if (implemented.set_ariaSort) &set_ariaSort else null,
        .set_ariaValueMax = if (implemented.set_ariaValueMax) &set_ariaValueMax else null,
        .set_ariaValueMin = if (implemented.set_ariaValueMin) &set_ariaValueMin else null,
        .set_ariaValueNow = if (implemented.set_ariaValueNow) &set_ariaValueNow else null,
        .set_ariaValueText = if (implemented.set_ariaValueText) &set_ariaValueText else null,
        .set_classList = if (implemented.set_classList) &set_classList else null,
        .set_className = if (implemented.set_className) &set_className else null,
        .set_elementTiming = if (implemented.set_elementTiming) &set_elementTiming else null,
        .set_id = if (implemented.set_id) &set_id else null,
        .set_innerHTML = if (implemented.set_innerHTML) &set_innerHTML else null,
        .set_onfullscreenchange = if (implemented.set_onfullscreenchange) &set_onfullscreenchange else null,
        .set_onfullscreenerror = if (implemented.set_onfullscreenerror) &set_onfullscreenerror else null,
        .set_outerHTML = if (implemented.set_outerHTML) &set_outerHTML else null,
        .set_part = if (implemented.set_part) &set_part else null,
        .set_role = if (implemented.set_role) &set_role else null,
        .set_scrollLeft = if (implemented.set_scrollLeft) &set_scrollLeft else null,
        .set_scrollTop = if (implemented.set_scrollTop) &set_scrollTop else null,
        .set_slot = if (implemented.set_slot) &set_slot else null,

        .call_after = if (implemented.call_after) &call_after else null,
        .call_afterHTML = if (implemented.call_afterHTML) &call_afterHTML else null,
        .call_afterHTMLUnsafe = if (implemented.call_afterHTMLUnsafe) &call_afterHTMLUnsafe else null,
        .call_animate = if (implemented.call_animate) &call_animate else null,
        .call_append = if (implemented.call_append) &call_append else null,
        .call_appendHTML = if (implemented.call_appendHTML) &call_appendHTML else null,
        .call_appendHTMLUnsafe = if (implemented.call_appendHTMLUnsafe) &call_appendHTMLUnsafe else null,
        .call_ariaNotify = if (implemented.call_ariaNotify) &call_ariaNotify else null,
        .call_attachShadow = if (implemented.call_attachShadow) &call_attachShadow else null,
        .call_before = if (implemented.call_before) &call_before else null,
        .call_beforeHTML = if (implemented.call_beforeHTML) &call_beforeHTML else null,
        .call_beforeHTMLUnsafe = if (implemented.call_beforeHTMLUnsafe) &call_beforeHTMLUnsafe else null,
        .call_checkVisibility = if (implemented.call_checkVisibility) &call_checkVisibility else null,
        .call_closest = if (implemented.call_closest) &call_closest else null,
        .call_computedStyleMap = if (implemented.call_computedStyleMap) &call_computedStyleMap else null,
        .call_convertPointFromNode = if (implemented.call_convertPointFromNode) &call_convertPointFromNode else null,
        .call_convertQuadFromNode = if (implemented.call_convertQuadFromNode) &call_convertQuadFromNode else null,
        .call_convertRectFromNode = if (implemented.call_convertRectFromNode) &call_convertRectFromNode else null,
        .call_focusableAreas = if (implemented.call_focusableAreas) &call_focusableAreas else null,
        .call_getAnimations = if (implemented.call_getAnimations) &call_getAnimations else null,
        .call_getAttribute = if (implemented.call_getAttribute) &call_getAttribute else null,
        .call_getAttributeNS = if (implemented.call_getAttributeNS) &call_getAttributeNS else null,
        .call_getAttributeNames = if (implemented.call_getAttributeNames) &call_getAttributeNames else null,
        .call_getAttributeNode = if (implemented.call_getAttributeNode) &call_getAttributeNode else null,
        .call_getAttributeNodeNS = if (implemented.call_getAttributeNodeNS) &call_getAttributeNodeNS else null,
        .call_getBoundingClientRect = if (implemented.call_getBoundingClientRect) &call_getBoundingClientRect else null,
        .call_getBoxQuads = if (implemented.call_getBoxQuads) &call_getBoxQuads else null,
        .call_getClientRects = if (implemented.call_getClientRects) &call_getClientRects else null,
        .call_getElementsByClassName = if (implemented.call_getElementsByClassName) &call_getElementsByClassName else null,
        .call_getElementsByTagName = if (implemented.call_getElementsByTagName) &call_getElementsByTagName else null,
        .call_getElementsByTagNameNS = if (implemented.call_getElementsByTagNameNS) &call_getElementsByTagNameNS else null,
        .call_getHTML = if (implemented.call_getHTML) &call_getHTML else null,
        .call_getRegionFlowRanges = if (implemented.call_getRegionFlowRanges) &call_getRegionFlowRanges else null,
        .call_getSpatialNavigationContainer = if (implemented.call_getSpatialNavigationContainer) &call_getSpatialNavigationContainer else null,
        .call_hasAttribute = if (implemented.call_hasAttribute) &call_hasAttribute else null,
        .call_hasAttributeNS = if (implemented.call_hasAttributeNS) &call_hasAttributeNS else null,
        .call_hasAttributes = if (implemented.call_hasAttributes) &call_hasAttributes else null,
        .call_hasPointerCapture = if (implemented.call_hasPointerCapture) &call_hasPointerCapture else null,
        .call_insertAdjacentElement = if (implemented.call_insertAdjacentElement) &call_insertAdjacentElement else null,
        .call_insertAdjacentHTML = if (implemented.call_insertAdjacentHTML) &call_insertAdjacentHTML else null,
        .call_insertAdjacentText = if (implemented.call_insertAdjacentText) &call_insertAdjacentText else null,
        .call_matches = if (implemented.call_matches) &call_matches else null,
        .call_moveBefore = if (implemented.call_moveBefore) &call_moveBefore else null,
        .call_prepend = if (implemented.call_prepend) &call_prepend else null,
        .call_prependHTML = if (implemented.call_prependHTML) &call_prependHTML else null,
        .call_prependHTMLUnsafe = if (implemented.call_prependHTMLUnsafe) &call_prependHTMLUnsafe else null,
        .call_pseudo = if (implemented.call_pseudo) &call_pseudo else null,
        .call_querySelector = if (implemented.call_querySelector) &call_querySelector else null,
        .call_querySelectorAll = if (implemented.call_querySelectorAll) &call_querySelectorAll else null,
        .call_releasePointerCapture = if (implemented.call_releasePointerCapture) &call_releasePointerCapture else null,
        .call_remove = if (implemented.call_remove) &call_remove else null,
        .call_removeAttribute = if (implemented.call_removeAttribute) &call_removeAttribute else null,
        .call_removeAttributeNS = if (implemented.call_removeAttributeNS) &call_removeAttributeNS else null,
        .call_removeAttributeNode = if (implemented.call_removeAttributeNode) &call_removeAttributeNode else null,
        .call_replaceChildren = if (implemented.call_replaceChildren) &call_replaceChildren else null,
        .call_replaceWith = if (implemented.call_replaceWith) &call_replaceWith else null,
        .call_replaceWithHTML = if (implemented.call_replaceWithHTML) &call_replaceWithHTML else null,
        .call_replaceWithHTMLUnsafe = if (implemented.call_replaceWithHTMLUnsafe) &call_replaceWithHTMLUnsafe else null,
        .call_requestFullscreen = if (implemented.call_requestFullscreen) &call_requestFullscreen else null,
        .call_requestPointerLock = if (implemented.call_requestPointerLock) &call_requestPointerLock else null,
        .call_scroll = if (implemented.call_scroll) &call_scroll else null,
        .call_scrollBy = if (implemented.call_scrollBy) &call_scrollBy else null,
        .call_scrollIntoView = if (implemented.call_scrollIntoView) &call_scrollIntoView else null,
        .call_scrollTo = if (implemented.call_scrollTo) &call_scrollTo else null,
        .call_setAttribute = if (implemented.call_setAttribute) &call_setAttribute else null,
        .call_setAttributeNS = if (implemented.call_setAttributeNS) &call_setAttributeNS else null,
        .call_setAttributeNode = if (implemented.call_setAttributeNode) &call_setAttributeNode else null,
        .call_setAttributeNodeNS = if (implemented.call_setAttributeNodeNS) &call_setAttributeNodeNS else null,
        .call_setHTML = if (implemented.call_setHTML) &call_setHTML else null,
        .call_setHTMLUnsafe = if (implemented.call_setHTMLUnsafe) &call_setHTMLUnsafe else null,
        .call_setPointerCapture = if (implemented.call_setPointerCapture) &call_setPointerCapture else null,
        .call_spatialNavigationSearch = if (implemented.call_spatialNavigationSearch) &call_spatialNavigationSearch else null,
        .call_startViewTransition = if (implemented.call_startViewTransition) &call_startViewTransition else null,
        .call_streamAfterHTML = if (implemented.call_streamAfterHTML) &call_streamAfterHTML else null,
        .call_streamAfterHTMLUnsafe = if (implemented.call_streamAfterHTMLUnsafe) &call_streamAfterHTMLUnsafe else null,
        .call_streamAppendHTML = if (implemented.call_streamAppendHTML) &call_streamAppendHTML else null,
        .call_streamAppendHTMLUnsafe = if (implemented.call_streamAppendHTMLUnsafe) &call_streamAppendHTMLUnsafe else null,
        .call_streamBeforeHTML = if (implemented.call_streamBeforeHTML) &call_streamBeforeHTML else null,
        .call_streamBeforeHTMLUnsafe = if (implemented.call_streamBeforeHTMLUnsafe) &call_streamBeforeHTMLUnsafe else null,
        .call_streamHTML = if (implemented.call_streamHTML) &call_streamHTML else null,
        .call_streamHTMLUnsafe = if (implemented.call_streamHTMLUnsafe) &call_streamHTMLUnsafe else null,
        .call_streamPrependHTML = if (implemented.call_streamPrependHTML) &call_streamPrependHTML else null,
        .call_streamPrependHTMLUnsafe = if (implemented.call_streamPrependHTMLUnsafe) &call_streamPrependHTMLUnsafe else null,
        .call_streamReplaceWithHTML = if (implemented.call_streamReplaceWithHTML) &call_streamReplaceWithHTML else null,
        .call_streamReplaceWithHTMLUnsafe = if (implemented.call_streamReplaceWithHTMLUnsafe) &call_streamReplaceWithHTMLUnsafe else null,
        .call_toggleAttribute = if (implemented.call_toggleAttribute) &call_toggleAttribute else null,
        .call_webkitMatchesSelector = if (implemented.call_webkitMatchesSelector) &call_webkitMatchesSelector else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("Element has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(ElementImpl, "init") and @hasDecl(ElementImpl, "initOwn")) @compileError("ElementImpl defines both init and initOwn");
        if (comptime @hasDecl(ElementImpl, "init")) return ElementImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(ElementImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try ElementImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(ElementImpl, "init")) return false;
        if (comptime @hasDecl(ElementImpl, "construction_args")) {
            inline for (ElementImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(ElementImpl, "deinit") and @hasDecl(ElementImpl, "deinitOwn")) @compileError("ElementImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.endElement(instance, &.{ .{ .field = .class_list, .attribute = "classList" }, .{ .field = .part, .attribute = "part" }, .{ .field = .children, .attribute = "children" } });
        if (comptime @hasDecl(ElementImpl, "deinit")) return ElementImpl.deinit(instance);
        if (comptime @hasDecl(ElementImpl, "deinitOwn")) ElementImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "Element")) {
            if (comptime @hasDecl(impls.Element, "installHooks")) impls.Element.installHooks();
        }
    }

    pub fn get_namespaceURI(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_namespaceURI) @compileError("ElementImpl declares no get_namespaceURI: Element.namespaceURI is not implemented");
        return try ElementImpl.get_namespaceURI(instance);
    }

    pub fn get_prefix(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_prefix) @compileError("ElementImpl declares no get_prefix: Element.prefix is not implemented");
        return try ElementImpl.get_prefix(instance);
    }

    pub fn get_localName(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_localName) @compileError("ElementImpl declares no get_localName: Element.localName is not implemented");
        return try ElementImpl.get_localName(instance);
    }

    pub fn get_tagName(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_tagName) @compileError("ElementImpl declares no get_tagName: Element.tagName is not implemented");
        return try ElementImpl.get_tagName(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_id(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_id) @compileError("ElementImpl declares no get_id: Element.id is not implemented");
        return try ElementImpl.get_id(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_id(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_id) @compileError("ElementImpl declares no set_id: Element.id is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ElementImpl.set_id(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_className(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_className) @compileError("ElementImpl declares no get_className: Element.className is not implemented");
        return try ElementImpl.get_className(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_className(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_className) @compileError("ElementImpl declares no set_className: Element.className is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ElementImpl.set_className(instance, value);
    }

    /// Extended attributes: [SameObject], [PutForwards=value]
    pub fn get_classList(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_classList) @compileError("ElementImpl declares no get_classList: Element.classList is not implemented");
        // [SameObject] - Return the instance the element's rare data keeps
        if (@import("dom").same_object_cache.elementGet(instance, .class_list)) |cached| {
            return cached;
        }
        try @import("dom").same_object_cache.elementReserve(instance, .class_list);
        const value = try ElementImpl.get_classList(instance);
        try @import("dom").same_object_cache.elementMade(instance, .class_list, value, "classList", .per_miss);
        return value;
    }

    /// Extended attributes: [SameObject], [PutForwards=value]
    pub fn set_classList(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [PutForwards] - Get target object and set the forwarded property
        // Per WebIDL spec: setting 'classList' forwards to 'value' on the attribute's value
        const target = try get_classList(instance);

        // Use JavaScript [[Set]] semantics to set the forwarded property
        // This respects prototype chain and user-defined setters
        try runtime.setPropertyOnInstance(target, "value", value);
    }

    /// Extended attributes: [CEReactions], [Unscopable]
    pub fn get_slot(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_slot) @compileError("ElementImpl declares no get_slot: Element.slot is not implemented");
        return try ElementImpl.get_slot(instance);
    }

    /// Extended attributes: [CEReactions], [Unscopable]
    pub fn set_slot(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_slot) @compileError("ElementImpl declares no set_slot: Element.slot is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ElementImpl.set_slot(instance, value);
    }

    /// Extended attributes: [SameObject]
    pub fn get_attributes(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_attributes) @compileError("ElementImpl declares no get_attributes: Element.attributes is not implemented");
        return try ElementImpl.get_attributes(instance);
    }

    pub fn get_shadowRoot(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_shadowRoot) @compileError("ElementImpl declares no get_shadowRoot: Element.shadowRoot is not implemented");
        return try ElementImpl.get_shadowRoot(instance);
    }

    pub fn get_customElementRegistry(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_customElementRegistry) @compileError("ElementImpl declares no get_customElementRegistry: Element.customElementRegistry is not implemented");
        return try ElementImpl.get_customElementRegistry(instance);
    }

    /// Extended attributes: [SameObject], [PutForwards=value]
    pub fn get_part(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_part) @compileError("ElementImpl declares no get_part: Element.part is not implemented");
        // [SameObject] - Return the instance the element's rare data keeps
        if (@import("dom").same_object_cache.elementGet(instance, .part)) |cached| {
            return cached;
        }
        try @import("dom").same_object_cache.elementReserve(instance, .part);
        const value = try ElementImpl.get_part(instance);
        try @import("dom").same_object_cache.elementMade(instance, .part, value, "part", .per_miss);
        return value;
    }

    /// Extended attributes: [SameObject], [PutForwards=value]
    pub fn set_part(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [PutForwards] - Get target object and set the forwarded property
        // Per WebIDL spec: setting 'part' forwards to 'value' on the attribute's value
        const target = try get_part(instance);

        // Use JavaScript [[Set]] semantics to set the forwarded property
        // This respects prototype chain and user-defined setters
        try runtime.setPropertyOnInstance(target, "value", value);
    }

    pub fn get_activeViewTransition(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_activeViewTransition) @compileError("ElementImpl declares no get_activeViewTransition: Element.activeViewTransition is not implemented");
        return try ElementImpl.get_activeViewTransition(instance);
    }

    pub fn get_scrollTop(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_scrollTop) @compileError("ElementImpl declares no get_scrollTop: Element.scrollTop is not implemented");
        return try ElementImpl.get_scrollTop(instance);
    }

    pub fn set_scrollTop(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_scrollTop) @compileError("ElementImpl declares no set_scrollTop: Element.scrollTop is not implemented");
        try ElementImpl.set_scrollTop(instance, value);
    }

    pub fn get_scrollLeft(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_scrollLeft) @compileError("ElementImpl declares no get_scrollLeft: Element.scrollLeft is not implemented");
        return try ElementImpl.get_scrollLeft(instance);
    }

    pub fn set_scrollLeft(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_scrollLeft) @compileError("ElementImpl declares no set_scrollLeft: Element.scrollLeft is not implemented");
        try ElementImpl.set_scrollLeft(instance, value);
    }

    pub fn get_scrollWidth(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_scrollWidth) @compileError("ElementImpl declares no get_scrollWidth: Element.scrollWidth is not implemented");
        return try ElementImpl.get_scrollWidth(instance);
    }

    pub fn get_scrollHeight(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_scrollHeight) @compileError("ElementImpl declares no get_scrollHeight: Element.scrollHeight is not implemented");
        return try ElementImpl.get_scrollHeight(instance);
    }

    pub fn get_clientTop(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_clientTop) @compileError("ElementImpl declares no get_clientTop: Element.clientTop is not implemented");
        return try ElementImpl.get_clientTop(instance);
    }

    pub fn get_clientLeft(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_clientLeft) @compileError("ElementImpl declares no get_clientLeft: Element.clientLeft is not implemented");
        return try ElementImpl.get_clientLeft(instance);
    }

    pub fn get_clientWidth(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_clientWidth) @compileError("ElementImpl declares no get_clientWidth: Element.clientWidth is not implemented");
        return try ElementImpl.get_clientWidth(instance);
    }

    pub fn get_clientHeight(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_clientHeight) @compileError("ElementImpl declares no get_clientHeight: Element.clientHeight is not implemented");
        return try ElementImpl.get_clientHeight(instance);
    }

    pub fn get_currentCSSZoom(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_currentCSSZoom) @compileError("ElementImpl declares no get_currentCSSZoom: Element.currentCSSZoom is not implemented");
        return try ElementImpl.get_currentCSSZoom(instance);
    }

    const reflection = @import("dom").reflection;

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_elementTiming(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(ElementImpl, "get_elementTiming")) return try ElementImpl.get_elementTiming(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "elementtiming" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_elementTiming(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(ElementImpl, "set_elementTiming")) return try ElementImpl.set_elementTiming(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "elementtiming" }, value);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onfullscreenchange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(ElementImpl, "get_onfullscreenchange")) return try ElementImpl.get_onfullscreenchange(instance);
        return event_handlers.value(EventHandler, instance, "onfullscreenchange");
    }

    pub fn set_onfullscreenchange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(ElementImpl, "set_onfullscreenchange")) return try ElementImpl.set_onfullscreenchange(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onfullscreenchange", value);
    }

    pub fn get_onfullscreenerror(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(ElementImpl, "get_onfullscreenerror")) return try ElementImpl.get_onfullscreenerror(instance);
        return event_handlers.value(EventHandler, instance, "onfullscreenerror");
    }

    pub fn set_onfullscreenerror(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(ElementImpl, "set_onfullscreenerror")) return try ElementImpl.set_onfullscreenerror(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onfullscreenerror", value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_innerHTML(instance: *runtime.Instance) anyerror!DOMString {
        if (comptime !implemented.get_innerHTML) @compileError("ElementImpl declares no get_innerHTML: Element.innerHTML is not implemented");
        return try ElementImpl.get_innerHTML(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_innerHTML(instance: *runtime.Instance, value: typedefs.TrustedHTMLOrDOMString) anyerror!void {
        if (comptime !implemented.set_innerHTML) @compileError("ElementImpl declares no set_innerHTML: Element.innerHTML is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ElementImpl.set_innerHTML(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_outerHTML(instance: *runtime.Instance) anyerror!DOMString {
        if (comptime !implemented.get_outerHTML) @compileError("ElementImpl declares no get_outerHTML: Element.outerHTML is not implemented");
        return try ElementImpl.get_outerHTML(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_outerHTML(instance: *runtime.Instance, value: typedefs.TrustedHTMLOrDOMString) anyerror!void {
        if (comptime !implemented.set_outerHTML) @compileError("ElementImpl declares no set_outerHTML: Element.outerHTML is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ElementImpl.set_outerHTML(instance, value);
    }

    pub const get_regionOverset = mixins.Region.get_regionOverset;

    /// Extended attributes: [SameObject]
    pub fn get_children(instance: *runtime.Instance) anyerror!*runtime.Instance {
        // [SameObject] - Return the instance the element's rare data keeps
        if (@import("dom").same_object_cache.elementGet(instance, .children)) |cached| {
            return cached;
        }
        try @import("dom").same_object_cache.elementReserve(instance, .children);
        const value = try mixins.ParentNode.get_children(instance);
        try @import("dom").same_object_cache.elementMade(instance, .children, value, "children", .per_miss);
        return value;
    }

    pub const get_firstElementChild = mixins.ParentNode.get_firstElementChild;

    pub const get_lastElementChild = mixins.ParentNode.get_lastElementChild;

    pub const get_childElementCount = mixins.ParentNode.get_childElementCount;

    pub const get_previousElementSibling = mixins.NonDocumentTypeChildNode.get_previousElementSibling;

    pub const get_nextElementSibling = mixins.NonDocumentTypeChildNode.get_nextElementSibling;

    pub const get_assignedSlot = mixins.Slottable.get_assignedSlot;

    /// Extended attributes: [CEReactions], [Reflect]
    pub const get_role = mixins.ARIAMixin.get_role;
    pub const set_role = mixins.ARIAMixin.set_role;

    /// Extended attributes: [CEReactions], [Reflect="aria-activedescendant"]
    pub const get_ariaActiveDescendantElement = mixins.ARIAMixin.get_ariaActiveDescendantElement;
    pub const set_ariaActiveDescendantElement = mixins.ARIAMixin.set_ariaActiveDescendantElement;

    /// Extended attributes: [CEReactions], [Reflect="aria-atomic"]
    pub const get_ariaAtomic = mixins.ARIAMixin.get_ariaAtomic;
    pub const set_ariaAtomic = mixins.ARIAMixin.set_ariaAtomic;

    /// Extended attributes: [CEReactions], [Reflect="aria-autocomplete"]
    pub const get_ariaAutoComplete = mixins.ARIAMixin.get_ariaAutoComplete;
    pub const set_ariaAutoComplete = mixins.ARIAMixin.set_ariaAutoComplete;

    /// Extended attributes: [CEReactions], [Reflect="aria-braillelabel"]
    pub const get_ariaBrailleLabel = mixins.ARIAMixin.get_ariaBrailleLabel;
    pub const set_ariaBrailleLabel = mixins.ARIAMixin.set_ariaBrailleLabel;

    /// Extended attributes: [CEReactions], [Reflect="aria-brailleroledescription"]
    pub const get_ariaBrailleRoleDescription = mixins.ARIAMixin.get_ariaBrailleRoleDescription;
    pub const set_ariaBrailleRoleDescription = mixins.ARIAMixin.set_ariaBrailleRoleDescription;

    /// Extended attributes: [CEReactions], [Reflect="aria-busy"]
    pub const get_ariaBusy = mixins.ARIAMixin.get_ariaBusy;
    pub const set_ariaBusy = mixins.ARIAMixin.set_ariaBusy;

    /// Extended attributes: [CEReactions], [Reflect="aria-checked"]
    pub const get_ariaChecked = mixins.ARIAMixin.get_ariaChecked;
    pub const set_ariaChecked = mixins.ARIAMixin.set_ariaChecked;

    /// Extended attributes: [CEReactions], [Reflect="aria-colcount"]
    pub const get_ariaColCount = mixins.ARIAMixin.get_ariaColCount;
    pub const set_ariaColCount = mixins.ARIAMixin.set_ariaColCount;

    /// Extended attributes: [CEReactions], [Reflect="aria-colindex"]
    pub const get_ariaColIndex = mixins.ARIAMixin.get_ariaColIndex;
    pub const set_ariaColIndex = mixins.ARIAMixin.set_ariaColIndex;

    /// Extended attributes: [CEReactions], [Reflect="aria-colindextext"]
    pub const get_ariaColIndexText = mixins.ARIAMixin.get_ariaColIndexText;
    pub const set_ariaColIndexText = mixins.ARIAMixin.set_ariaColIndexText;

    /// Extended attributes: [CEReactions], [Reflect="aria-colspan"]
    pub const get_ariaColSpan = mixins.ARIAMixin.get_ariaColSpan;
    pub const set_ariaColSpan = mixins.ARIAMixin.set_ariaColSpan;

    /// Extended attributes: [CEReactions], [Reflect="aria-controls"]
    pub const get_ariaControlsElements = mixins.ARIAMixin.get_ariaControlsElements;
    pub const set_ariaControlsElements = mixins.ARIAMixin.set_ariaControlsElements;

    /// Extended attributes: [CEReactions], [Reflect="aria-current"]
    pub const get_ariaCurrent = mixins.ARIAMixin.get_ariaCurrent;
    pub const set_ariaCurrent = mixins.ARIAMixin.set_ariaCurrent;

    /// Extended attributes: [CEReactions], [Reflect="aria-describedby"]
    pub const get_ariaDescribedByElements = mixins.ARIAMixin.get_ariaDescribedByElements;
    pub const set_ariaDescribedByElements = mixins.ARIAMixin.set_ariaDescribedByElements;

    /// Extended attributes: [CEReactions], [Reflect="aria-description"]
    pub const get_ariaDescription = mixins.ARIAMixin.get_ariaDescription;
    pub const set_ariaDescription = mixins.ARIAMixin.set_ariaDescription;

    /// Extended attributes: [CEReactions], [Reflect="aria-details"]
    pub const get_ariaDetailsElements = mixins.ARIAMixin.get_ariaDetailsElements;
    pub const set_ariaDetailsElements = mixins.ARIAMixin.set_ariaDetailsElements;

    /// Extended attributes: [CEReactions], [Reflect="aria-disabled"]
    pub const get_ariaDisabled = mixins.ARIAMixin.get_ariaDisabled;
    pub const set_ariaDisabled = mixins.ARIAMixin.set_ariaDisabled;

    /// Extended attributes: [CEReactions], [Reflect="aria-errormessage"]
    pub const get_ariaErrorMessageElements = mixins.ARIAMixin.get_ariaErrorMessageElements;
    pub const set_ariaErrorMessageElements = mixins.ARIAMixin.set_ariaErrorMessageElements;

    /// Extended attributes: [CEReactions], [Reflect="aria-expanded"]
    pub const get_ariaExpanded = mixins.ARIAMixin.get_ariaExpanded;
    pub const set_ariaExpanded = mixins.ARIAMixin.set_ariaExpanded;

    /// Extended attributes: [CEReactions], [Reflect="aria-flowto"]
    pub const get_ariaFlowToElements = mixins.ARIAMixin.get_ariaFlowToElements;
    pub const set_ariaFlowToElements = mixins.ARIAMixin.set_ariaFlowToElements;

    /// Extended attributes: [CEReactions], [Reflect="aria-haspopup"]
    pub const get_ariaHasPopup = mixins.ARIAMixin.get_ariaHasPopup;
    pub const set_ariaHasPopup = mixins.ARIAMixin.set_ariaHasPopup;

    /// Extended attributes: [CEReactions], [Reflect="aria-hidden"]
    pub const get_ariaHidden = mixins.ARIAMixin.get_ariaHidden;
    pub const set_ariaHidden = mixins.ARIAMixin.set_ariaHidden;

    /// Extended attributes: [CEReactions], [Reflect="aria-invalid"]
    pub const get_ariaInvalid = mixins.ARIAMixin.get_ariaInvalid;
    pub const set_ariaInvalid = mixins.ARIAMixin.set_ariaInvalid;

    /// Extended attributes: [CEReactions], [Reflect="aria-keyshortcuts"]
    pub const get_ariaKeyShortcuts = mixins.ARIAMixin.get_ariaKeyShortcuts;
    pub const set_ariaKeyShortcuts = mixins.ARIAMixin.set_ariaKeyShortcuts;

    /// Extended attributes: [CEReactions], [Reflect="aria-label"]
    pub const get_ariaLabel = mixins.ARIAMixin.get_ariaLabel;
    pub const set_ariaLabel = mixins.ARIAMixin.set_ariaLabel;

    /// Extended attributes: [CEReactions], [Reflect="aria-labelledby"]
    pub const get_ariaLabelledByElements = mixins.ARIAMixin.get_ariaLabelledByElements;
    pub const set_ariaLabelledByElements = mixins.ARIAMixin.set_ariaLabelledByElements;

    /// Extended attributes: [CEReactions], [Reflect="aria-level"]
    pub const get_ariaLevel = mixins.ARIAMixin.get_ariaLevel;
    pub const set_ariaLevel = mixins.ARIAMixin.set_ariaLevel;

    /// Extended attributes: [CEReactions], [Reflect="aria-live"]
    pub const get_ariaLive = mixins.ARIAMixin.get_ariaLive;
    pub const set_ariaLive = mixins.ARIAMixin.set_ariaLive;

    /// Extended attributes: [CEReactions], [Reflect="aria-modal"]
    pub const get_ariaModal = mixins.ARIAMixin.get_ariaModal;
    pub const set_ariaModal = mixins.ARIAMixin.set_ariaModal;

    /// Extended attributes: [CEReactions], [Reflect="aria-multiline"]
    pub const get_ariaMultiLine = mixins.ARIAMixin.get_ariaMultiLine;
    pub const set_ariaMultiLine = mixins.ARIAMixin.set_ariaMultiLine;

    /// Extended attributes: [CEReactions], [Reflect="aria-multiselectable"]
    pub const get_ariaMultiSelectable = mixins.ARIAMixin.get_ariaMultiSelectable;
    pub const set_ariaMultiSelectable = mixins.ARIAMixin.set_ariaMultiSelectable;

    /// Extended attributes: [CEReactions], [Reflect="aria-orientation"]
    pub const get_ariaOrientation = mixins.ARIAMixin.get_ariaOrientation;
    pub const set_ariaOrientation = mixins.ARIAMixin.set_ariaOrientation;

    /// Extended attributes: [CEReactions], [Reflect="aria-owns"]
    pub const get_ariaOwnsElements = mixins.ARIAMixin.get_ariaOwnsElements;
    pub const set_ariaOwnsElements = mixins.ARIAMixin.set_ariaOwnsElements;

    /// Extended attributes: [CEReactions], [Reflect="aria-placeholder"]
    pub const get_ariaPlaceholder = mixins.ARIAMixin.get_ariaPlaceholder;
    pub const set_ariaPlaceholder = mixins.ARIAMixin.set_ariaPlaceholder;

    /// Extended attributes: [CEReactions], [Reflect="aria-posinset"]
    pub const get_ariaPosInSet = mixins.ARIAMixin.get_ariaPosInSet;
    pub const set_ariaPosInSet = mixins.ARIAMixin.set_ariaPosInSet;

    /// Extended attributes: [CEReactions], [Reflect="aria-pressed"]
    pub const get_ariaPressed = mixins.ARIAMixin.get_ariaPressed;
    pub const set_ariaPressed = mixins.ARIAMixin.set_ariaPressed;

    /// Extended attributes: [CEReactions], [Reflect="aria-readonly"]
    pub const get_ariaReadOnly = mixins.ARIAMixin.get_ariaReadOnly;
    pub const set_ariaReadOnly = mixins.ARIAMixin.set_ariaReadOnly;

    /// Extended attributes: [CEReactions], [Reflect="aria-relevant"]
    pub const get_ariaRelevant = mixins.ARIAMixin.get_ariaRelevant;
    pub const set_ariaRelevant = mixins.ARIAMixin.set_ariaRelevant;

    /// Extended attributes: [CEReactions], [Reflect="aria-required"]
    pub const get_ariaRequired = mixins.ARIAMixin.get_ariaRequired;
    pub const set_ariaRequired = mixins.ARIAMixin.set_ariaRequired;

    /// Extended attributes: [CEReactions], [Reflect="aria-roledescription"]
    pub const get_ariaRoleDescription = mixins.ARIAMixin.get_ariaRoleDescription;
    pub const set_ariaRoleDescription = mixins.ARIAMixin.set_ariaRoleDescription;

    /// Extended attributes: [CEReactions], [Reflect="aria-rowcount"]
    pub const get_ariaRowCount = mixins.ARIAMixin.get_ariaRowCount;
    pub const set_ariaRowCount = mixins.ARIAMixin.set_ariaRowCount;

    /// Extended attributes: [CEReactions], [Reflect="aria-rowindex"]
    pub const get_ariaRowIndex = mixins.ARIAMixin.get_ariaRowIndex;
    pub const set_ariaRowIndex = mixins.ARIAMixin.set_ariaRowIndex;

    /// Extended attributes: [CEReactions], [Reflect="aria-rowindextext"]
    pub const get_ariaRowIndexText = mixins.ARIAMixin.get_ariaRowIndexText;
    pub const set_ariaRowIndexText = mixins.ARIAMixin.set_ariaRowIndexText;

    /// Extended attributes: [CEReactions], [Reflect="aria-rowspan"]
    pub const get_ariaRowSpan = mixins.ARIAMixin.get_ariaRowSpan;
    pub const set_ariaRowSpan = mixins.ARIAMixin.set_ariaRowSpan;

    /// Extended attributes: [CEReactions], [Reflect="aria-selected"]
    pub const get_ariaSelected = mixins.ARIAMixin.get_ariaSelected;
    pub const set_ariaSelected = mixins.ARIAMixin.set_ariaSelected;

    /// Extended attributes: [CEReactions], [Reflect="aria-setsize"]
    pub const get_ariaSetSize = mixins.ARIAMixin.get_ariaSetSize;
    pub const set_ariaSetSize = mixins.ARIAMixin.set_ariaSetSize;

    /// Extended attributes: [CEReactions], [Reflect="aria-sort"]
    pub const get_ariaSort = mixins.ARIAMixin.get_ariaSort;
    pub const set_ariaSort = mixins.ARIAMixin.set_ariaSort;

    /// Extended attributes: [CEReactions], [Reflect="aria-valuemax"]
    pub const get_ariaValueMax = mixins.ARIAMixin.get_ariaValueMax;
    pub const set_ariaValueMax = mixins.ARIAMixin.set_ariaValueMax;

    /// Extended attributes: [CEReactions], [Reflect="aria-valuemin"]
    pub const get_ariaValueMin = mixins.ARIAMixin.get_ariaValueMin;
    pub const set_ariaValueMin = mixins.ARIAMixin.set_ariaValueMin;

    /// Extended attributes: [CEReactions], [Reflect="aria-valuenow"]
    pub const get_ariaValueNow = mixins.ARIAMixin.get_ariaValueNow;
    pub const set_ariaValueNow = mixins.ARIAMixin.set_ariaValueNow;

    /// Extended attributes: [CEReactions], [Reflect="aria-valuetext"]
    pub const get_ariaValueText = mixins.ARIAMixin.get_ariaValueText;
    pub const set_ariaValueText = mixins.ARIAMixin.set_ariaValueText;

    pub fn call_getSpatialNavigationContainer(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_getSpatialNavigationContainer) @compileError("ElementImpl declares no call_getSpatialNavigationContainer: Element.getSpatialNavigationContainer is not implemented");
        return try ElementImpl.call_getSpatialNavigationContainer(instance);
    }

    pub fn call_hasAttributes(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.call_hasAttributes) @compileError("ElementImpl declares no call_hasAttributes: Element.hasAttributes is not implemented");
        return try ElementImpl.call_hasAttributes(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_streamPrependHTML(instance: *runtime.Instance, options: webidl.Opt(SetHTMLOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_streamPrependHTML) @compileError("ElementImpl declares no call_streamPrependHTML: Element.streamPrependHTML is not implemented");
        // [NewObject] - Caller owns the returned object

        return try ElementImpl.call_streamPrependHTML(instance, options);
    }

    pub fn call_insertAdjacentText(instance: *runtime.Instance, where: runtime.DOMString, data: runtime.DOMString) anyerror!void {
        if (comptime !implemented.call_insertAdjacentText) @compileError("ElementImpl declares no call_insertAdjacentText: Element.insertAdjacentText is not implemented");

        return try ElementImpl.call_insertAdjacentText(instance, where, data);
    }

    pub const call_moveBefore = mixins.ParentNode.call_moveBefore;

    pub const call_streamBeforeHTMLUnsafe = mixins.NonDocumentTypeChildNode.call_streamBeforeHTMLUnsafe;

    pub const call_beforeHTMLUnsafe = mixins.NonDocumentTypeChildNode.call_beforeHTMLUnsafe;

    pub const call_streamAfterHTMLUnsafe = mixins.NonDocumentTypeChildNode.call_streamAfterHTMLUnsafe;

    /// Extended attributes: [CEReactions]
    pub fn call_insertAdjacentElement(instance: *runtime.Instance, where: runtime.DOMString, element: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_insertAdjacentElement) @compileError("ElementImpl declares no call_insertAdjacentElement: Element.insertAdjacentElement is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);

        const result = ElementImpl.call_insertAdjacentElement(instance, where, element) catch |err| {
            runtime.CEReactions.end(ce_scope);
            return err;
        };
        // A result the reactions freed (its realm ended) is not returned.
        const result_generation = if (result) |r| runtime.SlabAllocator.generationOf(r) else 0;
        runtime.CEReactions.end(ce_scope);
        if (result) |r| if (runtime.SlabAllocator.generationOf(r) != result_generation) return error.InvalidStateError;
        return result;
    }

    pub const call_append = mixins.ParentNode.call_append;

    pub const call_getBoxQuads = mixins.GeometryUtils.call_getBoxQuads;

    /// Extended attributes: [CEReactions]
    pub fn call_appendHTMLUnsafe(instance: *runtime.Instance, html: TrustedHTMLOrDOMString, options: webidl.Opt(SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions)) anyerror!void {
        if (comptime !implemented.call_appendHTMLUnsafe) @compileError("ElementImpl declares no call_appendHTMLUnsafe: Element.appendHTMLUnsafe is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try ElementImpl.call_appendHTMLUnsafe(instance, html, options);
    }

    pub fn call_setPointerCapture(instance: *runtime.Instance, pointerId: i32) anyerror!void {
        if (comptime !implemented.call_setPointerCapture) @compileError("ElementImpl declares no call_setPointerCapture: Element.setPointerCapture is not implemented");

        return try ElementImpl.call_setPointerCapture(instance, pointerId);
    }

    pub fn call_hasAttributeNS(instance: *runtime.Instance, namespace: ?runtime.DOMString, localName: runtime.DOMString) anyerror!bool {
        if (comptime !implemented.call_hasAttributeNS) @compileError("ElementImpl declares no call_hasAttributeNS: Element.hasAttributeNS is not implemented");

        return try ElementImpl.call_hasAttributeNS(instance, namespace, localName);
    }

    pub fn call_hasPointerCapture(instance: *runtime.Instance, pointerId: i32) anyerror!bool {
        if (comptime !implemented.call_hasPointerCapture) @compileError("ElementImpl declares no call_hasPointerCapture: Element.hasPointerCapture is not implemented");

        return try ElementImpl.call_hasPointerCapture(instance, pointerId);
    }

    pub fn call_focusableAreas(instance: *runtime.Instance, option: webidl.Opt(FocusableAreasOption)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_focusableAreas) @compileError("ElementImpl declares no call_focusableAreas: Element.focusableAreas is not implemented");

        return try ElementImpl.call_focusableAreas(instance, option);
    }

    pub const call_before = mixins.ChildNode.call_before;

    /// Extended attributes: [CEReactions]
    pub fn call_setAttributeNS(instance: *runtime.Instance, namespace: ?runtime.DOMString, qualifiedName: runtime.DOMString, value: TrustedTypeOrDOMString) anyerror!void {
        if (comptime !implemented.call_setAttributeNS) @compileError("ElementImpl declares no call_setAttributeNS: Element.setAttributeNS is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try ElementImpl.call_setAttributeNS(instance, namespace, qualifiedName, value);
    }

    pub fn call_closest(instance: *runtime.Instance, selectors: runtime.DOMString) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_closest) @compileError("ElementImpl declares no call_closest: Element.closest is not implemented");

        return try ElementImpl.call_closest(instance, selectors);
    }

    /// Extended attributes: [NewObject]
    pub fn call_getBoundingClientRect(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_getBoundingClientRect) @compileError("ElementImpl declares no call_getBoundingClientRect: Element.getBoundingClientRect is not implemented");
        // [NewObject] - Caller owns the returned object
        return try ElementImpl.call_getBoundingClientRect(instance);
    }

    pub const call_streamReplaceWithHTML = mixins.NonDocumentTypeChildNode.call_streamReplaceWithHTML;

    pub fn call_getElementsByClassName(instance: *runtime.Instance, classNames: runtime.DOMString) anyerror!*runtime.Instance {
        if (comptime !implemented.call_getElementsByClassName) @compileError("ElementImpl declares no call_getElementsByClassName: Element.getElementsByClassName is not implemented");

        return try ElementImpl.call_getElementsByClassName(instance, classNames);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_setAttributeNode(instance: *runtime.Instance, attr: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_setAttributeNode) @compileError("ElementImpl declares no call_setAttributeNode: Element.setAttributeNode is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);

        const result = ElementImpl.call_setAttributeNode(instance, attr) catch |err| {
            runtime.CEReactions.end(ce_scope);
            return err;
        };
        // A result the reactions freed (its realm ended) is not returned.
        const result_generation = if (result) |r| runtime.SlabAllocator.generationOf(r) else 0;
        runtime.CEReactions.end(ce_scope);
        if (result) |r| if (runtime.SlabAllocator.generationOf(r) != result_generation) return error.InvalidStateError;
        return result;
    }

    /// Extended attributes: [CEReactions], [NewObject]
    pub fn call_streamHTMLUnsafe(instance: *runtime.Instance, options: webidl.Opt(SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_streamHTMLUnsafe) @compileError("ElementImpl declares no call_streamHTMLUnsafe: Element.streamHTMLUnsafe is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        // [NewObject] - Caller owns the returned object

        const result = ElementImpl.call_streamHTMLUnsafe(instance, options) catch |err| {
            runtime.CEReactions.end(ce_scope);
            return err;
        };
        // A result the reactions freed (its realm ended) is not returned.
        const result_generation = runtime.SlabAllocator.generationOf(result);
        runtime.CEReactions.end(ce_scope);
        if (runtime.SlabAllocator.generationOf(result) != result_generation) return error.InvalidStateError;
        return result;
    }

    pub const call_convertQuadFromNode = mixins.GeometryUtils.call_convertQuadFromNode;

    pub const call_beforeHTML = mixins.NonDocumentTypeChildNode.call_beforeHTML;

    pub fn call_requestPointerLock(instance: *runtime.Instance, options: webidl.Opt(PointerLockOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_requestPointerLock) @compileError("ElementImpl declares no call_requestPointerLock: Element.requestPointerLock is not implemented");

        return try ElementImpl.call_requestPointerLock(instance, options);
    }

    pub const call_after = mixins.ChildNode.call_after;

    pub const call_remove = mixins.ChildNode.call_remove;

    /// Extended attributes: [CEReactions]
    pub fn call_setAttributeNodeNS(instance: *runtime.Instance, attr: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_setAttributeNodeNS) @compileError("ElementImpl declares no call_setAttributeNodeNS: Element.setAttributeNodeNS is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);

        const result = ElementImpl.call_setAttributeNodeNS(instance, attr) catch |err| {
            runtime.CEReactions.end(ce_scope);
            return err;
        };
        // A result the reactions freed (its realm ended) is not returned.
        const result_generation = if (result) |r| runtime.SlabAllocator.generationOf(r) else 0;
        runtime.CEReactions.end(ce_scope);
        if (result) |r| if (runtime.SlabAllocator.generationOf(r) != result_generation) return error.InvalidStateError;
        return result;
    }

    pub const call_replaceWithHTMLUnsafe = mixins.NonDocumentTypeChildNode.call_replaceWithHTMLUnsafe;

    pub const call_streamBeforeHTML = mixins.NonDocumentTypeChildNode.call_streamBeforeHTML;

    pub fn call_getAttributeNS(instance: *runtime.Instance, namespace: ?runtime.DOMString, localName: runtime.DOMString) anyerror!?runtime.DOMString {
        if (comptime !implemented.call_getAttributeNS) @compileError("ElementImpl declares no call_getAttributeNS: Element.getAttributeNS is not implemented");

        return try ElementImpl.call_getAttributeNS(instance, namespace, localName);
    }

    pub fn call_startViewTransition(instance: *runtime.Instance, callbackOptions: webidl.Opt(ViewTransitionUpdateCallbackOrStartViewTransitionOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_startViewTransition) @compileError("ElementImpl declares no call_startViewTransition: Element.startViewTransition is not implemented");

        return try ElementImpl.call_startViewTransition(instance, callbackOptions);
    }

    pub fn call_getAttribute(instance: *runtime.Instance, qualifiedName: runtime.DOMString) anyerror!?runtime.DOMString {
        if (comptime !implemented.call_getAttribute) @compileError("ElementImpl declares no call_getAttribute: Element.getAttribute is not implemented");

        return try ElementImpl.call_getAttribute(instance, qualifiedName);
    }

    pub fn call_getAttributeNodeNS(instance: *runtime.Instance, namespace: ?runtime.DOMString, localName: runtime.DOMString) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_getAttributeNodeNS) @compileError("ElementImpl declares no call_getAttributeNodeNS: Element.getAttributeNodeNS is not implemented");

        return try ElementImpl.call_getAttributeNodeNS(instance, namespace, localName);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_appendHTML(instance: *runtime.Instance, html: runtime.DOMString, options: webidl.Opt(SetHTMLOptions)) anyerror!void {
        if (comptime !implemented.call_appendHTML) @compileError("ElementImpl declares no call_appendHTML: Element.appendHTML is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try ElementImpl.call_appendHTML(instance, html, options);
    }

    pub fn call_scroll(instance: *runtime.Instance, options: webidl.Opt(ScrollToOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_scroll) @compileError("ElementImpl declares no call_scroll: Element.scroll is not implemented");

        return try ElementImpl.call_scroll(instance, options);
    }

    pub fn call_getElementsByTagName(instance: *runtime.Instance, qualifiedName: runtime.DOMString) anyerror!*runtime.Instance {
        if (comptime !implemented.call_getElementsByTagName) @compileError("ElementImpl declares no call_getElementsByTagName: Element.getElementsByTagName is not implemented");

        return try ElementImpl.call_getElementsByTagName(instance, qualifiedName);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_prependHTML(instance: *runtime.Instance, html: runtime.DOMString, options: webidl.Opt(SetHTMLOptions)) anyerror!void {
        if (comptime !implemented.call_prependHTML) @compileError("ElementImpl declares no call_prependHTML: Element.prependHTML is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try ElementImpl.call_prependHTML(instance, html, options);
    }

    pub fn call_spatialNavigationSearch(instance: *runtime.Instance, dir: SpatialNavigationDirection, options: webidl.Opt(SpatialNavigationSearchOptions)) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_spatialNavigationSearch) @compileError("ElementImpl declares no call_spatialNavigationSearch: Element.spatialNavigationSearch is not implemented");

        return try ElementImpl.call_spatialNavigationSearch(instance, dir, options);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_setAttribute(instance: *runtime.Instance, qualifiedName: runtime.DOMString, value: TrustedTypeOrDOMString) anyerror!void {
        if (comptime !implemented.call_setAttribute) @compileError("ElementImpl declares no call_setAttribute: Element.setAttribute is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try ElementImpl.call_setAttribute(instance, qualifiedName, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_toggleAttribute(instance: *runtime.Instance, qualifiedName: runtime.DOMString, force: webidl.Opt(bool)) anyerror!bool {
        if (comptime !implemented.call_toggleAttribute) @compileError("ElementImpl declares no call_toggleAttribute: Element.toggleAttribute is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try ElementImpl.call_toggleAttribute(instance, qualifiedName, force);
    }

    pub const call_querySelector = mixins.ParentNode.call_querySelector;

    pub const call_querySelectorAll = mixins.ParentNode.call_querySelectorAll;

    pub const call_streamReplaceWithHTMLUnsafe = mixins.NonDocumentTypeChildNode.call_streamReplaceWithHTMLUnsafe;

    /// Extended attributes: [SameObject]
    pub fn call_computedStyleMap(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_computedStyleMap) @compileError("ElementImpl declares no call_computedStyleMap: Element.computedStyleMap is not implemented");
        return try ElementImpl.call_computedStyleMap(instance);
    }

    pub const call_afterHTMLUnsafe = mixins.NonDocumentTypeChildNode.call_afterHTMLUnsafe;

    pub const call_afterHTML = mixins.NonDocumentTypeChildNode.call_afterHTML;

    pub const call_animate = mixins.Animatable.call_animate;

    /// Extended attributes: [CEReactions]
    pub fn call_prependHTMLUnsafe(instance: *runtime.Instance, html: TrustedHTMLOrDOMString, options: webidl.Opt(SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions)) anyerror!void {
        if (comptime !implemented.call_prependHTMLUnsafe) @compileError("ElementImpl declares no call_prependHTMLUnsafe: Element.prependHTMLUnsafe is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try ElementImpl.call_prependHTMLUnsafe(instance, html, options);
    }

    /// Extended attributes: [NewObject]
    pub fn call_streamAppendHTML(instance: *runtime.Instance, options: webidl.Opt(SetHTMLOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_streamAppendHTML) @compileError("ElementImpl declares no call_streamAppendHTML: Element.streamAppendHTML is not implemented");
        // [NewObject] - Caller owns the returned object

        return try ElementImpl.call_streamAppendHTML(instance, options);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_setHTMLUnsafe(instance: *runtime.Instance, html: TrustedHTMLOrDOMString, options: webidl.Opt(SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions)) anyerror!void {
        if (comptime !implemented.call_setHTMLUnsafe) @compileError("ElementImpl declares no call_setHTMLUnsafe: Element.setHTMLUnsafe is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try ElementImpl.call_setHTMLUnsafe(instance, html, options);
    }

    pub fn call_getAttributeNode(instance: *runtime.Instance, qualifiedName: runtime.DOMString) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_getAttributeNode) @compileError("ElementImpl declares no call_getAttributeNode: Element.getAttributeNode is not implemented");

        return try ElementImpl.call_getAttributeNode(instance, qualifiedName);
    }

    /// Extended attributes: [CEReactions], [NewObject]
    pub fn call_streamHTML(instance: *runtime.Instance, options: webidl.Opt(SetHTMLOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_streamHTML) @compileError("ElementImpl declares no call_streamHTML: Element.streamHTML is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        // [NewObject] - Caller owns the returned object

        const result = ElementImpl.call_streamHTML(instance, options) catch |err| {
            runtime.CEReactions.end(ce_scope);
            return err;
        };
        // A result the reactions freed (its realm ended) is not returned.
        const result_generation = runtime.SlabAllocator.generationOf(result);
        runtime.CEReactions.end(ce_scope);
        if (runtime.SlabAllocator.generationOf(result) != result_generation) return error.InvalidStateError;
        return result;
    }

    pub fn call_matches(instance: *runtime.Instance, selectors: runtime.DOMString) anyerror!bool {
        if (comptime !implemented.call_matches) @compileError("ElementImpl declares no call_matches: Element.matches is not implemented");

        return try ElementImpl.call_matches(instance, selectors);
    }

    pub fn call_getHTML(instance: *runtime.Instance, options: webidl.Opt(GetHTMLOptions)) anyerror!runtime.DOMString {
        if (comptime !implemented.call_getHTML) @compileError("ElementImpl declares no call_getHTML: Element.getHTML is not implemented");

        return try ElementImpl.call_getHTML(instance, options);
    }

    pub fn call_scrollBy(instance: *runtime.Instance, options: webidl.Opt(ScrollToOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_scrollBy) @compileError("ElementImpl declares no call_scrollBy: Element.scrollBy is not implemented");

        return try ElementImpl.call_scrollBy(instance, options);
    }

    pub fn call_getAttributeNames(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getAttributeNames) @compileError("ElementImpl declares no call_getAttributeNames: Element.getAttributeNames is not implemented");
        return try ElementImpl.call_getAttributeNames(instance);
    }

    pub const call_convertPointFromNode = mixins.GeometryUtils.call_convertPointFromNode;

    pub fn call_getElementsByTagNameNS(instance: *runtime.Instance, namespace: ?runtime.DOMString, localName: runtime.DOMString) anyerror!*runtime.Instance {
        if (comptime !implemented.call_getElementsByTagNameNS) @compileError("ElementImpl declares no call_getElementsByTagNameNS: Element.getElementsByTagNameNS is not implemented");

        return try ElementImpl.call_getElementsByTagNameNS(instance, namespace, localName);
    }

    pub fn call_webkitMatchesSelector(instance: *runtime.Instance, selectors: runtime.DOMString) anyerror!bool {
        if (comptime !implemented.call_webkitMatchesSelector) @compileError("ElementImpl declares no call_webkitMatchesSelector: Element.webkitMatchesSelector is not implemented");

        return try ElementImpl.call_webkitMatchesSelector(instance, selectors);
    }

    pub const call_replaceWith = mixins.ChildNode.call_replaceWith;

    pub const call_replaceWithHTML = mixins.NonDocumentTypeChildNode.call_replaceWithHTML;

    /// Extended attributes: [NewObject]
    pub fn call_streamAppendHTMLUnsafe(instance: *runtime.Instance, options: webidl.Opt(SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_streamAppendHTMLUnsafe) @compileError("ElementImpl declares no call_streamAppendHTMLUnsafe: Element.streamAppendHTMLUnsafe is not implemented");
        // [NewObject] - Caller owns the returned object

        return try ElementImpl.call_streamAppendHTMLUnsafe(instance, options);
    }

    pub const call_convertRectFromNode = mixins.GeometryUtils.call_convertRectFromNode;

    pub const call_ariaNotify = mixins.ARIANotifyMixin.call_ariaNotify;

    pub fn call_scrollTo(instance: *runtime.Instance, options: webidl.Opt(ScrollToOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_scrollTo) @compileError("ElementImpl declares no call_scrollTo: Element.scrollTo is not implemented");

        return try ElementImpl.call_scrollTo(instance, options);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_setHTML(instance: *runtime.Instance, html: runtime.DOMString, options: webidl.Opt(SetHTMLOptions)) anyerror!void {
        if (comptime !implemented.call_setHTML) @compileError("ElementImpl declares no call_setHTML: Element.setHTML is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try ElementImpl.call_setHTML(instance, html, options);
    }

    pub const call_replaceChildren = mixins.ParentNode.call_replaceChildren;

    pub fn call_requestFullscreen(instance: *runtime.Instance, options: webidl.Opt(FullscreenOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_requestFullscreen) @compileError("ElementImpl declares no call_requestFullscreen: Element.requestFullscreen is not implemented");

        return try ElementImpl.call_requestFullscreen(instance, options);
    }

    /// Extended attributes: [NewObject]
    pub fn call_streamPrependHTMLUnsafe(instance: *runtime.Instance, options: webidl.Opt(SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_streamPrependHTMLUnsafe) @compileError("ElementImpl declares no call_streamPrependHTMLUnsafe: Element.streamPrependHTMLUnsafe is not implemented");
        // [NewObject] - Caller owns the returned object

        return try ElementImpl.call_streamPrependHTMLUnsafe(instance, options);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_removeAttribute(instance: *runtime.Instance, qualifiedName: runtime.DOMString) anyerror!void {
        if (comptime !implemented.call_removeAttribute) @compileError("ElementImpl declares no call_removeAttribute: Element.removeAttribute is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try ElementImpl.call_removeAttribute(instance, qualifiedName);
    }

    pub const call_getRegionFlowRanges = mixins.Region.call_getRegionFlowRanges;

    /// Extended attributes: [CEReactions]
    pub fn call_removeAttributeNode(instance: *runtime.Instance, attr: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_removeAttributeNode) @compileError("ElementImpl declares no call_removeAttributeNode: Element.removeAttributeNode is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);

        const result = ElementImpl.call_removeAttributeNode(instance, attr) catch |err| {
            runtime.CEReactions.end(ce_scope);
            return err;
        };
        // A result the reactions freed (its realm ended) is not returned.
        const result_generation = runtime.SlabAllocator.generationOf(result);
        runtime.CEReactions.end(ce_scope);
        if (runtime.SlabAllocator.generationOf(result) != result_generation) return error.InvalidStateError;
        return result;
    }

    pub fn call_hasAttribute(instance: *runtime.Instance, qualifiedName: runtime.DOMString) anyerror!bool {
        if (comptime !implemented.call_hasAttribute) @compileError("ElementImpl declares no call_hasAttribute: Element.hasAttribute is not implemented");

        return try ElementImpl.call_hasAttribute(instance, qualifiedName);
    }

    pub fn call_getClientRects(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_getClientRects) @compileError("ElementImpl declares no call_getClientRects: Element.getClientRects is not implemented");
        return try ElementImpl.call_getClientRects(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_insertAdjacentHTML(instance: *runtime.Instance, position: runtime.DOMString, string: TrustedHTMLOrDOMString) anyerror!void {
        if (comptime !implemented.call_insertAdjacentHTML) @compileError("ElementImpl declares no call_insertAdjacentHTML: Element.insertAdjacentHTML is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try ElementImpl.call_insertAdjacentHTML(instance, position, string);
    }

    pub const call_prepend = mixins.ParentNode.call_prepend;

    pub fn call_scrollIntoView(instance: *runtime.Instance, arg: webidl.Opt(BooleanOrScrollIntoViewOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_scrollIntoView) @compileError("ElementImpl declares no call_scrollIntoView: Element.scrollIntoView is not implemented");

        return try ElementImpl.call_scrollIntoView(instance, arg);
    }

    pub const call_streamAfterHTML = mixins.NonDocumentTypeChildNode.call_streamAfterHTML;

    pub fn call_attachShadow(instance: *runtime.Instance, init_data: ShadowRootInit) anyerror!*runtime.Instance {
        if (comptime !implemented.call_attachShadow) @compileError("ElementImpl declares no call_attachShadow: Element.attachShadow is not implemented");

        return try ElementImpl.call_attachShadow(instance, init_data);
    }

    pub const call_getAnimations = mixins.Animatable.call_getAnimations;

    pub fn call_releasePointerCapture(instance: *runtime.Instance, pointerId: i32) anyerror!void {
        if (comptime !implemented.call_releasePointerCapture) @compileError("ElementImpl declares no call_releasePointerCapture: Element.releasePointerCapture is not implemented");

        return try ElementImpl.call_releasePointerCapture(instance, pointerId);
    }

    pub fn call_pseudo(instance: *runtime.Instance, @"type": CSSOMString) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_pseudo) @compileError("ElementImpl declares no call_pseudo: Element.pseudo is not implemented");

        return try ElementImpl.call_pseudo(instance, @"type");
    }

    /// Extended attributes: [CEReactions]
    pub fn call_removeAttributeNS(instance: *runtime.Instance, namespace: ?runtime.DOMString, localName: runtime.DOMString) anyerror!void {
        if (comptime !implemented.call_removeAttributeNS) @compileError("ElementImpl declares no call_removeAttributeNS: Element.removeAttributeNS is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try ElementImpl.call_removeAttributeNS(instance, namespace, localName);
    }

    pub fn call_checkVisibility(instance: *runtime.Instance, options: webidl.Opt(CheckVisibilityOptions)) anyerror!bool {
        if (comptime !implemented.call_checkVisibility) @compileError("ElementImpl declares no call_checkVisibility: Element.checkVisibility is not implemented");

        return try ElementImpl.call_checkVisibility(instance, options);
    }

    pub fn call_scroll__1(instance: *runtime.Instance, x: f64, y: f64) anyerror!runtime.JSValue {
        if (comptime @hasDecl(ElementImpl, "call_scroll__1")) {
            return try ElementImpl.call_scroll__1(instance, x, y);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_scrollBy__1(instance: *runtime.Instance, x: f64, y: f64) anyerror!runtime.JSValue {
        if (comptime @hasDecl(ElementImpl, "call_scrollBy__1")) {
            return try ElementImpl.call_scrollBy__1(instance, x, y);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_scrollTo__1(instance: *runtime.Instance, x: f64, y: f64) anyerror!runtime.JSValue {
        if (comptime @hasDecl(ElementImpl, "call_scrollTo__1")) {
            return try ElementImpl.call_scrollTo__1(instance, x, y);
        } else {
            return error.NotImplemented;
        }
    }

    /// WebIDL overload sets: every overload of each overloaded operation,
    /// in IDL order, for the overload resolution algorithm
    /// (webidl.overload_resolution). The binding is installed for the first
    /// overload and forwards to the one the arguments select.
    pub const overloads = .{
        .{ "scroll", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_scroll", .args = &.{.{ .kinds = &.{.dictionary}, .optionality = .optional }} },
            .{ .function = "call_scroll__1", .implemented = @hasDecl(ElementImpl, "call_scroll__1"), .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} } } },
        } },
        .{ "scrollBy", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_scrollBy", .args = &.{.{ .kinds = &.{.dictionary}, .optionality = .optional }} },
            .{ .function = "call_scrollBy__1", .implemented = @hasDecl(ElementImpl, "call_scrollBy__1"), .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} } } },
        } },
        .{ "scrollTo", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_scrollTo", .args = &.{.{ .kinds = &.{.dictionary}, .optionality = .optional }} },
            .{ .function = "call_scrollTo__1", .implemented = @hasDecl(ElementImpl, "call_scrollTo__1"), .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} } } },
        } },
    };

    /// WebIDL [LegacyNullToEmptyString]: the values null converts to "" for
    /// (bit i = argument i; an attribute setter's value is bit 0).
    pub const legacy_null_to_empty = .{
        .{ "set_innerHTML", 0b1 },
        .{ "set_outerHTML", 0b1 },
    };

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onfullscreenchange", "set_onfullscreenerror" };

    /// WebIDL `object` arguments (or sequences of `object`): a value that is
    /// not an Object throws a TypeError (bit i = argument i).
    pub const object_arguments = .{
        .{ "call_animate", 0b1 },
    };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "set_ariaActiveDescendantElement", 0, "Element" },
        .{ "set_ariaControlsElements", 0, "Element" },
        .{ "set_ariaDescribedByElements", 0, "Element" },
        .{ "set_ariaDetailsElements", 0, "Element" },
        .{ "set_ariaErrorMessageElements", 0, "Element" },
        .{ "set_ariaFlowToElements", 0, "Element" },
        .{ "set_ariaLabelledByElements", 0, "Element" },
        .{ "set_ariaOwnsElements", 0, "Element" },
        .{ "call_moveBefore", 0, "Node" },
        .{ "call_moveBefore", 1, "Node" },
        .{ "call_insertAdjacentElement", 1, "Element" },
        .{ "call_setAttributeNode", 0, "Attr" },
        .{ "call_setAttributeNodeNS", 0, "Attr" },
        .{ "call_convertRectFromNode", 0, "DOMRectReadOnly" },
        .{ "call_removeAttributeNode", 0, "Attr" },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_requestPointerLock",
        "call_scroll",
        "call_scroll__1",
        "call_scrollBy",
        "call_scrollBy__1",
        "call_scrollTo",
        "call_scrollTo__1",
        "call_requestFullscreen",
        "call_scrollIntoView",
    };

    /// WebIDL [NewObject] operations: a new platform object per call, which
    /// the binding frees itself when it cannot wrap it.
    pub const new_object_operations = .{
        "call_streamPrependHTML",
        "call_streamBeforeHTMLUnsafe",
        "call_streamAfterHTMLUnsafe",
        "call_getBoundingClientRect",
        "call_streamReplaceWithHTML",
        "call_streamHTMLUnsafe",
        "call_streamBeforeHTML",
        "call_querySelectorAll",
        "call_streamReplaceWithHTMLUnsafe",
        "call_streamAppendHTML",
        "call_streamHTML",
        "call_streamAppendHTMLUnsafe",
        "call_streamPrependHTMLUnsafe",
        "call_streamAfterHTML",
    };

    /// HTML [CEReactions]: the functions that run a custom element reactions
    /// bracket - the binding dispatches each in a catch scope, where
    /// engine.withPendingExceptionSetAside sets aside what the member leaves
    /// pending.
    pub const ce_reactions = .{
        "set_id",
        "set_className",
        "set_slot",
        "set_elementTiming",
        "set_innerHTML",
        "set_outerHTML",
        "set_role",
        "set_ariaActiveDescendantElement",
        "set_ariaAtomic",
        "set_ariaAutoComplete",
        "set_ariaBrailleLabel",
        "set_ariaBrailleRoleDescription",
        "set_ariaBusy",
        "set_ariaChecked",
        "set_ariaColCount",
        "set_ariaColIndex",
        "set_ariaColIndexText",
        "set_ariaColSpan",
        "set_ariaControlsElements",
        "set_ariaCurrent",
        "set_ariaDescribedByElements",
        "set_ariaDescription",
        "set_ariaDetailsElements",
        "set_ariaDisabled",
        "set_ariaErrorMessageElements",
        "set_ariaExpanded",
        "set_ariaFlowToElements",
        "set_ariaHasPopup",
        "set_ariaHidden",
        "set_ariaInvalid",
        "set_ariaKeyShortcuts",
        "set_ariaLabel",
        "set_ariaLabelledByElements",
        "set_ariaLevel",
        "set_ariaLive",
        "set_ariaModal",
        "set_ariaMultiLine",
        "set_ariaMultiSelectable",
        "set_ariaOrientation",
        "set_ariaOwnsElements",
        "set_ariaPlaceholder",
        "set_ariaPosInSet",
        "set_ariaPressed",
        "set_ariaReadOnly",
        "set_ariaRelevant",
        "set_ariaRequired",
        "set_ariaRoleDescription",
        "set_ariaRowCount",
        "set_ariaRowIndex",
        "set_ariaRowIndexText",
        "set_ariaRowSpan",
        "set_ariaSelected",
        "set_ariaSetSize",
        "set_ariaSort",
        "set_ariaValueMax",
        "set_ariaValueMin",
        "set_ariaValueNow",
        "set_ariaValueText",
        "call_moveBefore",
        "call_beforeHTMLUnsafe",
        "call_insertAdjacentElement",
        "call_append",
        "call_appendHTMLUnsafe",
        "call_before",
        "call_setAttributeNS",
        "call_streamReplaceWithHTML",
        "call_setAttributeNode",
        "call_streamHTMLUnsafe",
        "call_beforeHTML",
        "call_after",
        "call_remove",
        "call_setAttributeNodeNS",
        "call_replaceWithHTMLUnsafe",
        "call_appendHTML",
        "call_prependHTML",
        "call_setAttribute",
        "call_toggleAttribute",
        "call_streamReplaceWithHTMLUnsafe",
        "call_afterHTMLUnsafe",
        "call_afterHTML",
        "call_prependHTMLUnsafe",
        "call_setHTMLUnsafe",
        "call_streamHTML",
        "call_replaceWith",
        "call_replaceWithHTML",
        "call_setHTML",
        "call_replaceChildren",
        "call_removeAttribute",
        "call_removeAttributeNode",
        "call_insertAdjacentHTML",
        "call_prepend",
        "call_removeAttributeNS",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_namespaceURI = @hasDecl(ElementImpl, "get_namespaceURI"),
        .get_prefix = @hasDecl(ElementImpl, "get_prefix"),
        .get_localName = @hasDecl(ElementImpl, "get_localName"),
        .get_tagName = @hasDecl(ElementImpl, "get_tagName"),
        .get_id = @hasDecl(ElementImpl, "get_id"),
        .set_id = @hasDecl(ElementImpl, "set_id"),
        .get_className = @hasDecl(ElementImpl, "get_className"),
        .set_className = @hasDecl(ElementImpl, "set_className"),
        .get_classList = @hasDecl(ElementImpl, "get_classList"),
        .set_classList = @hasDecl(ElementImpl, "get_classList"),
        .get_slot = @hasDecl(ElementImpl, "get_slot"),
        .set_slot = @hasDecl(ElementImpl, "set_slot"),
        .get_attributes = @hasDecl(ElementImpl, "get_attributes"),
        .get_shadowRoot = @hasDecl(ElementImpl, "get_shadowRoot"),
        .get_customElementRegistry = @hasDecl(ElementImpl, "get_customElementRegistry"),
        .get_part = @hasDecl(ElementImpl, "get_part"),
        .set_part = @hasDecl(ElementImpl, "get_part"),
        .get_activeViewTransition = @hasDecl(ElementImpl, "get_activeViewTransition"),
        .get_scrollTop = @hasDecl(ElementImpl, "get_scrollTop"),
        .set_scrollTop = @hasDecl(ElementImpl, "set_scrollTop"),
        .get_scrollLeft = @hasDecl(ElementImpl, "get_scrollLeft"),
        .set_scrollLeft = @hasDecl(ElementImpl, "set_scrollLeft"),
        .get_scrollWidth = @hasDecl(ElementImpl, "get_scrollWidth"),
        .get_scrollHeight = @hasDecl(ElementImpl, "get_scrollHeight"),
        .get_clientTop = @hasDecl(ElementImpl, "get_clientTop"),
        .get_clientLeft = @hasDecl(ElementImpl, "get_clientLeft"),
        .get_clientWidth = @hasDecl(ElementImpl, "get_clientWidth"),
        .get_clientHeight = @hasDecl(ElementImpl, "get_clientHeight"),
        .get_currentCSSZoom = @hasDecl(ElementImpl, "get_currentCSSZoom"),
        .get_elementTiming = true,
        .set_elementTiming = true,
        .get_onfullscreenchange = true,
        .set_onfullscreenchange = true,
        .get_onfullscreenerror = true,
        .set_onfullscreenerror = true,
        .get_innerHTML = @hasDecl(ElementImpl, "get_innerHTML"),
        .set_innerHTML = @hasDecl(ElementImpl, "set_innerHTML"),
        .get_outerHTML = @hasDecl(ElementImpl, "get_outerHTML"),
        .set_outerHTML = @hasDecl(ElementImpl, "set_outerHTML"),
        .get_regionOverset = mixins.Region.implemented.get_regionOverset,
        .get_children = mixins.ParentNode.implemented.get_children,
        .get_firstElementChild = mixins.ParentNode.implemented.get_firstElementChild,
        .get_lastElementChild = mixins.ParentNode.implemented.get_lastElementChild,
        .get_childElementCount = mixins.ParentNode.implemented.get_childElementCount,
        .get_previousElementSibling = mixins.NonDocumentTypeChildNode.implemented.get_previousElementSibling,
        .get_nextElementSibling = mixins.NonDocumentTypeChildNode.implemented.get_nextElementSibling,
        .get_assignedSlot = mixins.Slottable.implemented.get_assignedSlot,
        .get_role = mixins.ARIAMixin.implemented.get_role,
        .set_role = mixins.ARIAMixin.implemented.set_role,
        .get_ariaActiveDescendantElement = mixins.ARIAMixin.implemented.get_ariaActiveDescendantElement,
        .set_ariaActiveDescendantElement = mixins.ARIAMixin.implemented.set_ariaActiveDescendantElement,
        .get_ariaAtomic = mixins.ARIAMixin.implemented.get_ariaAtomic,
        .set_ariaAtomic = mixins.ARIAMixin.implemented.set_ariaAtomic,
        .get_ariaAutoComplete = mixins.ARIAMixin.implemented.get_ariaAutoComplete,
        .set_ariaAutoComplete = mixins.ARIAMixin.implemented.set_ariaAutoComplete,
        .get_ariaBrailleLabel = mixins.ARIAMixin.implemented.get_ariaBrailleLabel,
        .set_ariaBrailleLabel = mixins.ARIAMixin.implemented.set_ariaBrailleLabel,
        .get_ariaBrailleRoleDescription = mixins.ARIAMixin.implemented.get_ariaBrailleRoleDescription,
        .set_ariaBrailleRoleDescription = mixins.ARIAMixin.implemented.set_ariaBrailleRoleDescription,
        .get_ariaBusy = mixins.ARIAMixin.implemented.get_ariaBusy,
        .set_ariaBusy = mixins.ARIAMixin.implemented.set_ariaBusy,
        .get_ariaChecked = mixins.ARIAMixin.implemented.get_ariaChecked,
        .set_ariaChecked = mixins.ARIAMixin.implemented.set_ariaChecked,
        .get_ariaColCount = mixins.ARIAMixin.implemented.get_ariaColCount,
        .set_ariaColCount = mixins.ARIAMixin.implemented.set_ariaColCount,
        .get_ariaColIndex = mixins.ARIAMixin.implemented.get_ariaColIndex,
        .set_ariaColIndex = mixins.ARIAMixin.implemented.set_ariaColIndex,
        .get_ariaColIndexText = mixins.ARIAMixin.implemented.get_ariaColIndexText,
        .set_ariaColIndexText = mixins.ARIAMixin.implemented.set_ariaColIndexText,
        .get_ariaColSpan = mixins.ARIAMixin.implemented.get_ariaColSpan,
        .set_ariaColSpan = mixins.ARIAMixin.implemented.set_ariaColSpan,
        .get_ariaControlsElements = mixins.ARIAMixin.implemented.get_ariaControlsElements,
        .set_ariaControlsElements = mixins.ARIAMixin.implemented.set_ariaControlsElements,
        .get_ariaCurrent = mixins.ARIAMixin.implemented.get_ariaCurrent,
        .set_ariaCurrent = mixins.ARIAMixin.implemented.set_ariaCurrent,
        .get_ariaDescribedByElements = mixins.ARIAMixin.implemented.get_ariaDescribedByElements,
        .set_ariaDescribedByElements = mixins.ARIAMixin.implemented.set_ariaDescribedByElements,
        .get_ariaDescription = mixins.ARIAMixin.implemented.get_ariaDescription,
        .set_ariaDescription = mixins.ARIAMixin.implemented.set_ariaDescription,
        .get_ariaDetailsElements = mixins.ARIAMixin.implemented.get_ariaDetailsElements,
        .set_ariaDetailsElements = mixins.ARIAMixin.implemented.set_ariaDetailsElements,
        .get_ariaDisabled = mixins.ARIAMixin.implemented.get_ariaDisabled,
        .set_ariaDisabled = mixins.ARIAMixin.implemented.set_ariaDisabled,
        .get_ariaErrorMessageElements = mixins.ARIAMixin.implemented.get_ariaErrorMessageElements,
        .set_ariaErrorMessageElements = mixins.ARIAMixin.implemented.set_ariaErrorMessageElements,
        .get_ariaExpanded = mixins.ARIAMixin.implemented.get_ariaExpanded,
        .set_ariaExpanded = mixins.ARIAMixin.implemented.set_ariaExpanded,
        .get_ariaFlowToElements = mixins.ARIAMixin.implemented.get_ariaFlowToElements,
        .set_ariaFlowToElements = mixins.ARIAMixin.implemented.set_ariaFlowToElements,
        .get_ariaHasPopup = mixins.ARIAMixin.implemented.get_ariaHasPopup,
        .set_ariaHasPopup = mixins.ARIAMixin.implemented.set_ariaHasPopup,
        .get_ariaHidden = mixins.ARIAMixin.implemented.get_ariaHidden,
        .set_ariaHidden = mixins.ARIAMixin.implemented.set_ariaHidden,
        .get_ariaInvalid = mixins.ARIAMixin.implemented.get_ariaInvalid,
        .set_ariaInvalid = mixins.ARIAMixin.implemented.set_ariaInvalid,
        .get_ariaKeyShortcuts = mixins.ARIAMixin.implemented.get_ariaKeyShortcuts,
        .set_ariaKeyShortcuts = mixins.ARIAMixin.implemented.set_ariaKeyShortcuts,
        .get_ariaLabel = mixins.ARIAMixin.implemented.get_ariaLabel,
        .set_ariaLabel = mixins.ARIAMixin.implemented.set_ariaLabel,
        .get_ariaLabelledByElements = mixins.ARIAMixin.implemented.get_ariaLabelledByElements,
        .set_ariaLabelledByElements = mixins.ARIAMixin.implemented.set_ariaLabelledByElements,
        .get_ariaLevel = mixins.ARIAMixin.implemented.get_ariaLevel,
        .set_ariaLevel = mixins.ARIAMixin.implemented.set_ariaLevel,
        .get_ariaLive = mixins.ARIAMixin.implemented.get_ariaLive,
        .set_ariaLive = mixins.ARIAMixin.implemented.set_ariaLive,
        .get_ariaModal = mixins.ARIAMixin.implemented.get_ariaModal,
        .set_ariaModal = mixins.ARIAMixin.implemented.set_ariaModal,
        .get_ariaMultiLine = mixins.ARIAMixin.implemented.get_ariaMultiLine,
        .set_ariaMultiLine = mixins.ARIAMixin.implemented.set_ariaMultiLine,
        .get_ariaMultiSelectable = mixins.ARIAMixin.implemented.get_ariaMultiSelectable,
        .set_ariaMultiSelectable = mixins.ARIAMixin.implemented.set_ariaMultiSelectable,
        .get_ariaOrientation = mixins.ARIAMixin.implemented.get_ariaOrientation,
        .set_ariaOrientation = mixins.ARIAMixin.implemented.set_ariaOrientation,
        .get_ariaOwnsElements = mixins.ARIAMixin.implemented.get_ariaOwnsElements,
        .set_ariaOwnsElements = mixins.ARIAMixin.implemented.set_ariaOwnsElements,
        .get_ariaPlaceholder = mixins.ARIAMixin.implemented.get_ariaPlaceholder,
        .set_ariaPlaceholder = mixins.ARIAMixin.implemented.set_ariaPlaceholder,
        .get_ariaPosInSet = mixins.ARIAMixin.implemented.get_ariaPosInSet,
        .set_ariaPosInSet = mixins.ARIAMixin.implemented.set_ariaPosInSet,
        .get_ariaPressed = mixins.ARIAMixin.implemented.get_ariaPressed,
        .set_ariaPressed = mixins.ARIAMixin.implemented.set_ariaPressed,
        .get_ariaReadOnly = mixins.ARIAMixin.implemented.get_ariaReadOnly,
        .set_ariaReadOnly = mixins.ARIAMixin.implemented.set_ariaReadOnly,
        .get_ariaRelevant = mixins.ARIAMixin.implemented.get_ariaRelevant,
        .set_ariaRelevant = mixins.ARIAMixin.implemented.set_ariaRelevant,
        .get_ariaRequired = mixins.ARIAMixin.implemented.get_ariaRequired,
        .set_ariaRequired = mixins.ARIAMixin.implemented.set_ariaRequired,
        .get_ariaRoleDescription = mixins.ARIAMixin.implemented.get_ariaRoleDescription,
        .set_ariaRoleDescription = mixins.ARIAMixin.implemented.set_ariaRoleDescription,
        .get_ariaRowCount = mixins.ARIAMixin.implemented.get_ariaRowCount,
        .set_ariaRowCount = mixins.ARIAMixin.implemented.set_ariaRowCount,
        .get_ariaRowIndex = mixins.ARIAMixin.implemented.get_ariaRowIndex,
        .set_ariaRowIndex = mixins.ARIAMixin.implemented.set_ariaRowIndex,
        .get_ariaRowIndexText = mixins.ARIAMixin.implemented.get_ariaRowIndexText,
        .set_ariaRowIndexText = mixins.ARIAMixin.implemented.set_ariaRowIndexText,
        .get_ariaRowSpan = mixins.ARIAMixin.implemented.get_ariaRowSpan,
        .set_ariaRowSpan = mixins.ARIAMixin.implemented.set_ariaRowSpan,
        .get_ariaSelected = mixins.ARIAMixin.implemented.get_ariaSelected,
        .set_ariaSelected = mixins.ARIAMixin.implemented.set_ariaSelected,
        .get_ariaSetSize = mixins.ARIAMixin.implemented.get_ariaSetSize,
        .set_ariaSetSize = mixins.ARIAMixin.implemented.set_ariaSetSize,
        .get_ariaSort = mixins.ARIAMixin.implemented.get_ariaSort,
        .set_ariaSort = mixins.ARIAMixin.implemented.set_ariaSort,
        .get_ariaValueMax = mixins.ARIAMixin.implemented.get_ariaValueMax,
        .set_ariaValueMax = mixins.ARIAMixin.implemented.set_ariaValueMax,
        .get_ariaValueMin = mixins.ARIAMixin.implemented.get_ariaValueMin,
        .set_ariaValueMin = mixins.ARIAMixin.implemented.set_ariaValueMin,
        .get_ariaValueNow = mixins.ARIAMixin.implemented.get_ariaValueNow,
        .set_ariaValueNow = mixins.ARIAMixin.implemented.set_ariaValueNow,
        .get_ariaValueText = mixins.ARIAMixin.implemented.get_ariaValueText,
        .set_ariaValueText = mixins.ARIAMixin.implemented.set_ariaValueText,
        .call_getSpatialNavigationContainer = false, // ElementImpl.call_getSpatialNavigationContainer is a NotImplemented stub
        .call_hasAttributes = @hasDecl(ElementImpl, "call_hasAttributes"),
        .call_streamPrependHTML = @hasDecl(ElementImpl, "call_streamPrependHTML"),
        .call_insertAdjacentText = @hasDecl(ElementImpl, "call_insertAdjacentText"),
        .call_moveBefore = mixins.ParentNode.implemented.call_moveBefore,
        .call_streamBeforeHTMLUnsafe = mixins.NonDocumentTypeChildNode.implemented.call_streamBeforeHTMLUnsafe,
        .call_beforeHTMLUnsafe = mixins.NonDocumentTypeChildNode.implemented.call_beforeHTMLUnsafe,
        .call_streamAfterHTMLUnsafe = mixins.NonDocumentTypeChildNode.implemented.call_streamAfterHTMLUnsafe,
        .call_insertAdjacentElement = @hasDecl(ElementImpl, "call_insertAdjacentElement"),
        .call_append = mixins.ParentNode.implemented.call_append,
        .call_getBoxQuads = mixins.GeometryUtils.implemented.call_getBoxQuads,
        .call_appendHTMLUnsafe = @hasDecl(ElementImpl, "call_appendHTMLUnsafe"),
        .call_setPointerCapture = @hasDecl(ElementImpl, "call_setPointerCapture"),
        .call_hasAttributeNS = @hasDecl(ElementImpl, "call_hasAttributeNS"),
        .call_hasPointerCapture = @hasDecl(ElementImpl, "call_hasPointerCapture"),
        .call_focusableAreas = @hasDecl(ElementImpl, "call_focusableAreas"),
        .call_before = mixins.ChildNode.implemented.call_before,
        .call_setAttributeNS = @hasDecl(ElementImpl, "call_setAttributeNS"),
        .call_closest = @hasDecl(ElementImpl, "call_closest"),
        .call_getBoundingClientRect = @hasDecl(ElementImpl, "call_getBoundingClientRect"),
        .call_streamReplaceWithHTML = mixins.NonDocumentTypeChildNode.implemented.call_streamReplaceWithHTML,
        .call_getElementsByClassName = @hasDecl(ElementImpl, "call_getElementsByClassName"),
        .call_setAttributeNode = @hasDecl(ElementImpl, "call_setAttributeNode"),
        .call_streamHTMLUnsafe = @hasDecl(ElementImpl, "call_streamHTMLUnsafe"),
        .call_convertQuadFromNode = mixins.GeometryUtils.implemented.call_convertQuadFromNode,
        .call_beforeHTML = mixins.NonDocumentTypeChildNode.implemented.call_beforeHTML,
        .call_requestPointerLock = @hasDecl(ElementImpl, "call_requestPointerLock"),
        .call_after = mixins.ChildNode.implemented.call_after,
        .call_remove = mixins.ChildNode.implemented.call_remove,
        .call_setAttributeNodeNS = @hasDecl(ElementImpl, "call_setAttributeNodeNS"),
        .call_replaceWithHTMLUnsafe = mixins.NonDocumentTypeChildNode.implemented.call_replaceWithHTMLUnsafe,
        .call_streamBeforeHTML = mixins.NonDocumentTypeChildNode.implemented.call_streamBeforeHTML,
        .call_getAttributeNS = @hasDecl(ElementImpl, "call_getAttributeNS"),
        .call_startViewTransition = false, // ElementImpl.call_startViewTransition is a NotImplemented stub
        .call_getAttribute = @hasDecl(ElementImpl, "call_getAttribute"),
        .call_getAttributeNodeNS = @hasDecl(ElementImpl, "call_getAttributeNodeNS"),
        .call_appendHTML = @hasDecl(ElementImpl, "call_appendHTML"),
        .call_scroll = webidl.exposure.overloadSet("Element", "scroll", .{ @hasDecl(ElementImpl, "call_scroll"), @hasDecl(ElementImpl, "call_scroll__1") }),
        .call_getElementsByTagName = @hasDecl(ElementImpl, "call_getElementsByTagName"),
        .call_prependHTML = @hasDecl(ElementImpl, "call_prependHTML"),
        .call_spatialNavigationSearch = @hasDecl(ElementImpl, "call_spatialNavigationSearch"),
        .call_setAttribute = @hasDecl(ElementImpl, "call_setAttribute"),
        .call_toggleAttribute = @hasDecl(ElementImpl, "call_toggleAttribute"),
        .call_querySelector = mixins.ParentNode.implemented.call_querySelector,
        .call_querySelectorAll = mixins.ParentNode.implemented.call_querySelectorAll,
        .call_streamReplaceWithHTMLUnsafe = mixins.NonDocumentTypeChildNode.implemented.call_streamReplaceWithHTMLUnsafe,
        .call_computedStyleMap = @hasDecl(ElementImpl, "call_computedStyleMap"),
        .call_afterHTMLUnsafe = mixins.NonDocumentTypeChildNode.implemented.call_afterHTMLUnsafe,
        .call_afterHTML = mixins.NonDocumentTypeChildNode.implemented.call_afterHTML,
        .call_animate = mixins.Animatable.implemented.call_animate,
        .call_prependHTMLUnsafe = @hasDecl(ElementImpl, "call_prependHTMLUnsafe"),
        .call_streamAppendHTML = @hasDecl(ElementImpl, "call_streamAppendHTML"),
        .call_setHTMLUnsafe = @hasDecl(ElementImpl, "call_setHTMLUnsafe"),
        .call_getAttributeNode = @hasDecl(ElementImpl, "call_getAttributeNode"),
        .call_streamHTML = @hasDecl(ElementImpl, "call_streamHTML"),
        .call_matches = @hasDecl(ElementImpl, "call_matches"),
        .call_getHTML = @hasDecl(ElementImpl, "call_getHTML"),
        .call_scrollBy = webidl.exposure.overloadSet("Element", "scrollBy", .{ @hasDecl(ElementImpl, "call_scrollBy"), @hasDecl(ElementImpl, "call_scrollBy__1") }),
        .call_getAttributeNames = @hasDecl(ElementImpl, "call_getAttributeNames"),
        .call_convertPointFromNode = mixins.GeometryUtils.implemented.call_convertPointFromNode,
        .call_getElementsByTagNameNS = @hasDecl(ElementImpl, "call_getElementsByTagNameNS"),
        .call_webkitMatchesSelector = @hasDecl(ElementImpl, "call_webkitMatchesSelector"),
        .call_replaceWith = mixins.ChildNode.implemented.call_replaceWith,
        .call_replaceWithHTML = mixins.NonDocumentTypeChildNode.implemented.call_replaceWithHTML,
        .call_streamAppendHTMLUnsafe = @hasDecl(ElementImpl, "call_streamAppendHTMLUnsafe"),
        .call_convertRectFromNode = mixins.GeometryUtils.implemented.call_convertRectFromNode,
        .call_ariaNotify = mixins.ARIANotifyMixin.implemented.call_ariaNotify,
        .call_scrollTo = webidl.exposure.overloadSet("Element", "scrollTo", .{ @hasDecl(ElementImpl, "call_scrollTo"), @hasDecl(ElementImpl, "call_scrollTo__1") }),
        .call_setHTML = @hasDecl(ElementImpl, "call_setHTML"),
        .call_replaceChildren = mixins.ParentNode.implemented.call_replaceChildren,
        .call_requestFullscreen = @hasDecl(ElementImpl, "call_requestFullscreen"),
        .call_streamPrependHTMLUnsafe = @hasDecl(ElementImpl, "call_streamPrependHTMLUnsafe"),
        .call_removeAttribute = @hasDecl(ElementImpl, "call_removeAttribute"),
        .call_getRegionFlowRanges = mixins.Region.implemented.call_getRegionFlowRanges,
        .call_removeAttributeNode = @hasDecl(ElementImpl, "call_removeAttributeNode"),
        .call_hasAttribute = @hasDecl(ElementImpl, "call_hasAttribute"),
        .call_getClientRects = @hasDecl(ElementImpl, "call_getClientRects"),
        .call_insertAdjacentHTML = @hasDecl(ElementImpl, "call_insertAdjacentHTML"),
        .call_prepend = mixins.ParentNode.implemented.call_prepend,
        .call_scrollIntoView = @hasDecl(ElementImpl, "call_scrollIntoView"),
        .call_streamAfterHTML = mixins.NonDocumentTypeChildNode.implemented.call_streamAfterHTML,
        .call_attachShadow = @hasDecl(ElementImpl, "call_attachShadow"),
        .call_getAnimations = mixins.Animatable.implemented.call_getAnimations,
        .call_releasePointerCapture = @hasDecl(ElementImpl, "call_releasePointerCapture"),
        .call_pseudo = false, // ElementImpl.call_pseudo is a NotImplemented stub
        .call_removeAttributeNS = @hasDecl(ElementImpl, "call_removeAttributeNS"),
        .call_checkVisibility = @hasDecl(ElementImpl, "call_checkVisibility"),
    };
};
