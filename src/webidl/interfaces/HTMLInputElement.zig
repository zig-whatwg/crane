//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const HTMLInputElementImpl = @import("impls").HTMLInputElement;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const HTMLElement = @import("interfaces").HTMLElement;
const PopoverTargetAttributes = @import("mixins").PopoverTargetAttributes;
const DOMStringMap = @import("interfaces").DOMStringMap;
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
const FileList = @import("interfaces").FileList;
const Node = @import("interfaces").Node;
const CustomElementRegistry = @import("interfaces").CustomElementRegistry;
const Range = @import("interfaces").Range;
const Animation = @import("interfaces").Animation;
const Event = @import("interfaces").Event;
const FocusOptions = @import("dictionaries").FocusOptions;
const TogglePopoverOptionsOrBoolean = @import("typedefs").TogglePopoverOptionsOrBoolean;
const TrustedTypeOrDOMString = @import("typedefs").TrustedTypeOrDOMString;
const ValidityState = @import("interfaces").ValidityState;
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
const SelectionMode = @import("enums").SelectionMode;
const SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions = @import("typedefs").SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions;
const StylePropertyMapReadOnly = @import("interfaces").StylePropertyMapReadOnly;
const ScrollResult = @import("dictionaries").ScrollResult;
const DOMTokenList = @import("interfaces").DOMTokenList;
const EditContext = @import("interfaces").EditContext;
const DOMRect = @import("interfaces").DOMRect;
const ElementInternals = @import("interfaces").ElementInternals;
const ViewTransition = @import("interfaces").ViewTransition;
const HTMLFormElement = @import("interfaces").HTMLFormElement;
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
const NodeList = @import("interfaces").NodeList;
const DOMQuadInit = @import("dictionaries").DOMQuadInit;
const FullscreenOptions = @import("dictionaries").FullscreenOptions;
const AriaNotificationOptions = @import("dictionaries").AriaNotificationOptions;
const Observable = @import("interfaces").Observable;
const DOMPoint = @import("interfaces").DOMPoint;
const HTMLDataListElement = @import("interfaces").HTMLDataListElement;
const BooleanOrScrollIntoViewOptions = @import("typedefs").BooleanOrScrollIntoViewOptions;
const PointerLockOptions = @import("dictionaries").PointerLockOptions;
const GetRootNodeOptions = @import("dictionaries").GetRootNodeOptions;
const ShadowRootInit = @import("dictionaries").ShadowRootInit;
const FileSystemEntry = @import("interfaces").FileSystemEntry;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;

pub const HTMLInputElement = struct {
    pub const Meta = struct {
        pub const name = "HTMLInputElement";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = HTMLElement.State;
        pub const ParentInterface = HTMLElement;
        pub const MixinTypes = &.{
            PopoverTargetAttributes,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties
        pub const properties = .{
            .{ "accept", "get_accept", "set_accept" },
            .{ "alpha", "get_alpha", "set_alpha" },
            .{ "alt", "get_alt", "set_alt" },
            .{ "autocomplete", "get_autocomplete", "set_autocomplete" },
            .{ "defaultChecked", "get_defaultChecked", "set_defaultChecked" },
            .{ "checked", "get_checked", "set_checked" },
            .{ "colorSpace", "get_colorSpace", "set_colorSpace" },
            .{ "dirName", "get_dirName", "set_dirName" },
            .{ "disabled", "get_disabled", "set_disabled" },
            .{ "form", "get_form", null },
            .{ "files", "get_files", "set_files" },
            .{ "formAction", "get_formAction", "set_formAction" },
            .{ "formEnctype", "get_formEnctype", "set_formEnctype" },
            .{ "formMethod", "get_formMethod", "set_formMethod" },
            .{ "formNoValidate", "get_formNoValidate", "set_formNoValidate" },
            .{ "formTarget", "get_formTarget", "set_formTarget" },
            .{ "height", "get_height", "set_height" },
            .{ "indeterminate", "get_indeterminate", "set_indeterminate" },
            .{ "list", "get_list", null },
            .{ "max", "get_max", "set_max" },
            .{ "maxLength", "get_maxLength", "set_maxLength" },
            .{ "min", "get_min", "set_min" },
            .{ "minLength", "get_minLength", "set_minLength" },
            .{ "multiple", "get_multiple", "set_multiple" },
            .{ "name", "get_name", "set_name" },
            .{ "pattern", "get_pattern", "set_pattern" },
            .{ "placeholder", "get_placeholder", "set_placeholder" },
            .{ "readOnly", "get_readOnly", "set_readOnly" },
            .{ "required", "get_required", "set_required" },
            .{ "size", "get_size", "set_size" },
            .{ "src", "get_src", "set_src" },
            .{ "step", "get_step", "set_step" },
            .{ "type", "get_type", "set_type" },
            .{ "defaultValue", "get_defaultValue", "set_defaultValue" },
            .{ "value", "get_value", "set_value" },
            .{ "valueAsDate", "get_valueAsDate", "set_valueAsDate" },
            .{ "valueAsNumber", "get_valueAsNumber", "set_valueAsNumber" },
            .{ "width", "get_width", "set_width" },
            .{ "willValidate", "get_willValidate", null },
            .{ "validity", "get_validity", null },
            .{ "validationMessage", "get_validationMessage", null },
            .{ "labels", "get_labels", null },
            .{ "selectionStart", "get_selectionStart", "set_selectionStart" },
            .{ "selectionEnd", "get_selectionEnd", "set_selectionEnd" },
            .{ "selectionDirection", "get_selectionDirection", "set_selectionDirection" },
            .{ "webkitdirectory", "get_webkitdirectory", "set_webkitdirectory" },
            .{ "webkitEntries", "get_webkitEntries", null },
            .{ "capture", "get_capture", "set_capture" },
            .{ "align", "get_align", "set_align" },
            .{ "useMap", "get_useMap", "set_useMap" },
            .{ "hspace", "get_hspace", "set_hspace" },
            .{ "vspace", "get_vspace", "set_vspace" },
            .{ "popoverTargetElement", "get_popoverTargetElement", "set_popoverTargetElement" },
            .{ "popoverTargetAction", "get_popoverTargetAction", "set_popoverTargetAction" },
        };

        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and
        /// the binding gives each isolated world a frozen array of its own.
        pub const frozen_array_attributes = .{
            "webkitEntries",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods
        pub const methods = .{
            .{ "stepUp", "call_stepUp", 0 },
            .{ "stepDown", "call_stepDown", 0 },
            .{ "checkValidity", "call_checkValidity", 0 },
            .{ "reportValidity", "call_reportValidity", 0 },
            .{ "setCustomValidity", "call_setCustomValidity", 1 },
            .{ "select", "call_select", 0 },
            .{ "setRangeText", "call_setRangeText", 1 },
            .{ "setSelectionRange", "call_setSelectionRange", 2 },
            .{ "showPicker", "call_showPicker", 0 },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "stepUp",
            "stepDown",
            "checkValidity",
            "reportValidity",
            "setCustomValidity",
            "select",
            "setRangeText",
            "setSelectionRange",
            "showPicker",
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
        pub const eager_properties = .{
            .{ "accept", "get_accept", "set_accept" },
            .{ "alpha", "get_alpha", "set_alpha" },
            .{ "alt", "get_alt", "set_alt" },
            .{ "autocomplete", "get_autocomplete", "set_autocomplete" },
            .{ "defaultChecked", "get_defaultChecked", "set_defaultChecked" },
            .{ "checked", "get_checked", "set_checked" },
            .{ "colorSpace", "get_colorSpace", "set_colorSpace" },
            .{ "dirName", "get_dirName", "set_dirName" },
            .{ "disabled", "get_disabled", "set_disabled" },
            .{ "form", "get_form", null },
            .{ "files", "get_files", "set_files" },
            .{ "formAction", "get_formAction", "set_formAction" },
            .{ "formEnctype", "get_formEnctype", "set_formEnctype" },
            .{ "formMethod", "get_formMethod", "set_formMethod" },
            .{ "formNoValidate", "get_formNoValidate", "set_formNoValidate" },
            .{ "formTarget", "get_formTarget", "set_formTarget" },
            .{ "height", "get_height", "set_height" },
            .{ "indeterminate", "get_indeterminate", "set_indeterminate" },
            .{ "list", "get_list", null },
            .{ "max", "get_max", "set_max" },
            .{ "maxLength", "get_maxLength", "set_maxLength" },
            .{ "min", "get_min", "set_min" },
            .{ "minLength", "get_minLength", "set_minLength" },
            .{ "multiple", "get_multiple", "set_multiple" },
            .{ "name", "get_name", "set_name" },
            .{ "pattern", "get_pattern", "set_pattern" },
            .{ "placeholder", "get_placeholder", "set_placeholder" },
            .{ "readOnly", "get_readOnly", "set_readOnly" },
            .{ "required", "get_required", "set_required" },
            .{ "size", "get_size", "set_size" },
            .{ "src", "get_src", "set_src" },
            .{ "step", "get_step", "set_step" },
            .{ "type", "get_type", "set_type" },
            .{ "defaultValue", "get_defaultValue", "set_defaultValue" },
            .{ "value", "get_value", "set_value" },
            .{ "valueAsDate", "get_valueAsDate", "set_valueAsDate" },
            .{ "valueAsNumber", "get_valueAsNumber", "set_valueAsNumber" },
            .{ "width", "get_width", "set_width" },
            .{ "willValidate", "get_willValidate", null },
            .{ "validity", "get_validity", null },
            .{ "validationMessage", "get_validationMessage", null },
            .{ "labels", "get_labels", null },
            .{ "selectionStart", "get_selectionStart", "set_selectionStart" },
            .{ "selectionEnd", "get_selectionEnd", "set_selectionEnd" },
            .{ "selectionDirection", "get_selectionDirection", "set_selectionDirection" },
            .{ "webkitdirectory", "get_webkitdirectory", "set_webkitdirectory" },
            .{ "webkitEntries", "get_webkitEntries", null },
            .{ "capture", "get_capture", "set_capture" },
            .{ "align", "get_align", "set_align" },
            .{ "useMap", "get_useMap", "set_useMap" },
            .{ "hspace", "get_hspace", "set_hspace" },
            .{ "vspace", "get_vspace", "set_vspace" },
            .{ "popoverTargetElement", "get_popoverTargetElement", "set_popoverTargetElement" },
            .{ "popoverTargetAction", "get_popoverTargetAction", "set_popoverTargetAction" },
        };

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = .{};

        pub const has_constructor = true;
    };

    /// HTML 3.2.3 [HTMLConstructor]: the constructor's steps are HTML's "HTML
    /// element constructors" - the binding runs them with
    /// engine.HostHooks.htmlConstructor.
    pub const html_constructor = true;

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*HTMLInputElementImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_accept = &get_accept,
        .get_align = &get_align,
        .get_alpha = &get_alpha,
        .get_alt = &get_alt,
        .get_autocomplete = &get_autocomplete,
        .get_capture = &get_capture,
        .get_checked = &get_checked,
        .get_colorSpace = &get_colorSpace,
        .get_defaultChecked = &get_defaultChecked,
        .get_defaultValue = &get_defaultValue,
        .get_dirName = &get_dirName,
        .get_disabled = &get_disabled,
        .get_files = &get_files,
        .get_form = &get_form,
        .get_formAction = &get_formAction,
        .get_formEnctype = &get_formEnctype,
        .get_formMethod = &get_formMethod,
        .get_formNoValidate = &get_formNoValidate,
        .get_formTarget = &get_formTarget,
        .get_height = &get_height,
        .get_hspace = &get_hspace,
        .get_indeterminate = &get_indeterminate,
        .get_labels = &get_labels,
        .get_list = &get_list,
        .get_max = &get_max,
        .get_maxLength = &get_maxLength,
        .get_min = &get_min,
        .get_minLength = &get_minLength,
        .get_multiple = &get_multiple,
        .get_name = &get_name,
        .get_pattern = &get_pattern,
        .get_placeholder = &get_placeholder,
        .get_popoverTargetAction = &get_popoverTargetAction,
        .get_popoverTargetElement = &get_popoverTargetElement,
        .get_readOnly = &get_readOnly,
        .get_required = &get_required,
        .get_selectionDirection = &get_selectionDirection,
        .get_selectionEnd = &get_selectionEnd,
        .get_selectionStart = &get_selectionStart,
        .get_size = &get_size,
        .get_src = &get_src,
        .get_step = &get_step,
        .get_type = &get_type,
        .get_useMap = &get_useMap,
        .get_validationMessage = &get_validationMessage,
        .get_validity = &get_validity,
        .get_value = &get_value,
        .get_valueAsDate = &get_valueAsDate,
        .get_valueAsNumber = &get_valueAsNumber,
        .get_vspace = &get_vspace,
        .get_webkitEntries = &get_webkitEntries,
        .get_webkitdirectory = &get_webkitdirectory,
        .get_width = &get_width,
        .get_willValidate = &get_willValidate,

        .set_accept = &set_accept,
        .set_align = &set_align,
        .set_alpha = &set_alpha,
        .set_alt = &set_alt,
        .set_autocomplete = &set_autocomplete,
        .set_capture = &set_capture,
        .set_checked = &set_checked,
        .set_colorSpace = &set_colorSpace,
        .set_defaultChecked = &set_defaultChecked,
        .set_defaultValue = &set_defaultValue,
        .set_dirName = &set_dirName,
        .set_disabled = &set_disabled,
        .set_files = &set_files,
        .set_formAction = &set_formAction,
        .set_formEnctype = &set_formEnctype,
        .set_formMethod = &set_formMethod,
        .set_formNoValidate = &set_formNoValidate,
        .set_formTarget = &set_formTarget,
        .set_height = &set_height,
        .set_hspace = &set_hspace,
        .set_indeterminate = &set_indeterminate,
        .set_max = &set_max,
        .set_maxLength = &set_maxLength,
        .set_min = &set_min,
        .set_minLength = &set_minLength,
        .set_multiple = &set_multiple,
        .set_name = &set_name,
        .set_pattern = &set_pattern,
        .set_placeholder = &set_placeholder,
        .set_popoverTargetAction = &set_popoverTargetAction,
        .set_popoverTargetElement = &set_popoverTargetElement,
        .set_readOnly = &set_readOnly,
        .set_required = &set_required,
        .set_selectionDirection = &set_selectionDirection,
        .set_selectionEnd = &set_selectionEnd,
        .set_selectionStart = &set_selectionStart,
        .set_size = &set_size,
        .set_src = &set_src,
        .set_step = &set_step,
        .set_type = &set_type,
        .set_useMap = &set_useMap,
        .set_value = &set_value,
        .set_valueAsDate = &set_valueAsDate,
        .set_valueAsNumber = &set_valueAsNumber,
        .set_vspace = &set_vspace,
        .set_webkitdirectory = &set_webkitdirectory,
        .set_width = &set_width,

        .call_checkValidity = &call_checkValidity,
        .call_reportValidity = &call_reportValidity,
        .call_select = &call_select,
        .call_setCustomValidity = &call_setCustomValidity,
        .call_setRangeText = &call_setRangeText,
        .call_setSelectionRange = &call_setSelectionRange,
        .call_showPicker = &call_showPicker,
        .call_stepDown = &call_stepDown,
        .call_stepUp = &call_stepUp,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("HTMLInputElement has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(HTMLInputElementImpl, "init") and @hasDecl(HTMLInputElementImpl, "initOwn")) @compileError("HTMLInputElementImpl defines both init and initOwn");
        if (comptime @hasDecl(HTMLInputElementImpl, "init")) return HTMLInputElementImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(HTMLInputElementImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try HTMLInputElementImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(HTMLInputElementImpl, "init")) return false;
        if (comptime @hasDecl(HTMLInputElementImpl, "construction_args")) {
            inline for (HTMLInputElementImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(HTMLInputElementImpl, "deinit") and @hasDecl(HTMLInputElementImpl, "deinitOwn")) @compileError("HTMLInputElementImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(HTMLInputElementImpl, "deinit")) return HTMLInputElementImpl.deinit(instance);
        if (comptime @hasDecl(HTMLInputElementImpl, "deinitOwn")) HTMLInputElementImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "HTMLInputElement")) {
            if (comptime @hasDecl(impls.HTMLInputElement, "installHooks")) impls.HTMLInputElement.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(HTMLInputElementImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try HTMLInputElementImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try HTMLInputElementImpl.call_constructor(ctx);
        }
    }

    const reflection = @import("dom").reflection;

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_accept(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLInputElementImpl, "get_accept")) return try HTMLInputElementImpl.get_accept(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "accept" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_accept(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLInputElementImpl, "set_accept")) return try HTMLInputElementImpl.set_accept(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "accept" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_alpha(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLInputElementImpl, "get_alpha")) return try HTMLInputElementImpl.get_alpha(instance);
        return try reflection.get(bool, instance, .{ .name = "alpha" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_alpha(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLInputElementImpl, "set_alpha")) return try HTMLInputElementImpl.set_alpha(instance, value);
        try reflection.set(bool, instance, .{ .name = "alpha" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_alt(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLInputElementImpl, "get_alt")) return try HTMLInputElementImpl.get_alt(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "alt" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_alt(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLInputElementImpl, "set_alt")) return try HTMLInputElementImpl.set_alt(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "alt" }, value);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn get_autocomplete(instance: *runtime.Instance) anyerror!runtime.DOMString {
        return try HTMLInputElementImpl.get_autocomplete(instance);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn set_autocomplete(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLInputElementImpl, "set_autocomplete")) return try HTMLInputElementImpl.set_autocomplete(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "autocomplete" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="checked"]
    pub fn get_defaultChecked(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLInputElementImpl, "get_defaultChecked")) return try HTMLInputElementImpl.get_defaultChecked(instance);
        return try reflection.get(bool, instance, .{ .name = "checked" });
    }

    /// Extended attributes: [CEReactions], [Reflect="checked"]
    pub fn set_defaultChecked(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLInputElementImpl, "set_defaultChecked")) return try HTMLInputElementImpl.set_defaultChecked(instance, value);
        try reflection.set(bool, instance, .{ .name = "checked" }, value);
    }

    pub fn get_checked(instance: *runtime.Instance) anyerror!bool {
        return try HTMLInputElementImpl.get_checked(instance);
    }

    pub fn set_checked(instance: *runtime.Instance, value: bool) anyerror!void {
        try HTMLInputElementImpl.set_checked(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_colorSpace(instance: *runtime.Instance) anyerror!runtime.DOMString {
        return try HTMLInputElementImpl.get_colorSpace(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_colorSpace(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLInputElementImpl.set_colorSpace(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_dirName(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLInputElementImpl, "get_dirName")) return try HTMLInputElementImpl.get_dirName(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "dirname" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_dirName(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLInputElementImpl, "set_dirName")) return try HTMLInputElementImpl.set_dirName(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "dirname" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_disabled(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLInputElementImpl, "get_disabled")) return try HTMLInputElementImpl.get_disabled(instance);
        return try reflection.get(bool, instance, .{ .name = "disabled" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_disabled(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLInputElementImpl, "set_disabled")) return try HTMLInputElementImpl.set_disabled(instance, value);
        try reflection.set(bool, instance, .{ .name = "disabled" }, value);
    }

    pub fn get_form(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        return try HTMLInputElementImpl.get_form(instance);
    }

    pub fn get_files(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        return try HTMLInputElementImpl.get_files(instance);
    }

    pub fn set_files(instance: *runtime.Instance, value: ?*runtime.Instance) anyerror!void {
        try HTMLInputElementImpl.set_files(instance, value);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn get_formAction(instance: *runtime.Instance) anyerror!runtime.USVString {
        return try HTMLInputElementImpl.get_formAction(instance);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn set_formAction(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLInputElementImpl, "set_formAction")) return try HTMLInputElementImpl.set_formAction(instance, value);
        try reflection.set(runtime.USVString, instance, .{ .name = "formaction" }, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_formEnctype(instance: *runtime.Instance) anyerror!runtime.DOMString {
        return try HTMLInputElementImpl.get_formEnctype(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_formEnctype(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLInputElementImpl.set_formEnctype(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_formMethod(instance: *runtime.Instance) anyerror!runtime.DOMString {
        return try HTMLInputElementImpl.get_formMethod(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_formMethod(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLInputElementImpl.set_formMethod(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_formNoValidate(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLInputElementImpl, "get_formNoValidate")) return try HTMLInputElementImpl.get_formNoValidate(instance);
        return try reflection.get(bool, instance, .{ .name = "formnovalidate" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_formNoValidate(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLInputElementImpl, "set_formNoValidate")) return try HTMLInputElementImpl.set_formNoValidate(instance, value);
        try reflection.set(bool, instance, .{ .name = "formnovalidate" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_formTarget(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLInputElementImpl, "get_formTarget")) return try HTMLInputElementImpl.get_formTarget(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "formtarget" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_formTarget(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLInputElementImpl, "set_formTarget")) return try HTMLInputElementImpl.set_formTarget(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "formtarget" }, value);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn get_height(instance: *runtime.Instance) anyerror!u32 {
        return try HTMLInputElementImpl.get_height(instance);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn set_height(instance: *runtime.Instance, value: u32) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLInputElementImpl, "set_height")) return try HTMLInputElementImpl.set_height(instance, value);
        try reflection.set(u32, instance, .{ .name = "height" }, value);
    }

    pub fn get_indeterminate(instance: *runtime.Instance) anyerror!bool {
        return try HTMLInputElementImpl.get_indeterminate(instance);
    }

    pub fn set_indeterminate(instance: *runtime.Instance, value: bool) anyerror!void {
        try HTMLInputElementImpl.set_indeterminate(instance, value);
    }

    pub fn get_list(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        return try HTMLInputElementImpl.get_list(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_max(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLInputElementImpl, "get_max")) return try HTMLInputElementImpl.get_max(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "max" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_max(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLInputElementImpl, "set_max")) return try HTMLInputElementImpl.set_max(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "max" }, value);
    }

    /// Extended attributes: [CEReactions], [ReflectNonNegative]
    pub fn get_maxLength(instance: *runtime.Instance) anyerror!i32 {
        if (comptime @hasDecl(HTMLInputElementImpl, "get_maxLength")) return try HTMLInputElementImpl.get_maxLength(instance);
        return try reflection.get(i32, instance, .{ .name = "maxlength", .limit = .non_negative });
    }

    /// Extended attributes: [CEReactions], [ReflectNonNegative]
    pub fn set_maxLength(instance: *runtime.Instance, value: i32) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLInputElementImpl, "set_maxLength")) return try HTMLInputElementImpl.set_maxLength(instance, value);
        try reflection.set(i32, instance, .{ .name = "maxlength", .limit = .non_negative }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_min(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLInputElementImpl, "get_min")) return try HTMLInputElementImpl.get_min(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "min" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_min(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLInputElementImpl, "set_min")) return try HTMLInputElementImpl.set_min(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "min" }, value);
    }

    /// Extended attributes: [CEReactions], [ReflectNonNegative]
    pub fn get_minLength(instance: *runtime.Instance) anyerror!i32 {
        if (comptime @hasDecl(HTMLInputElementImpl, "get_minLength")) return try HTMLInputElementImpl.get_minLength(instance);
        return try reflection.get(i32, instance, .{ .name = "minlength", .limit = .non_negative });
    }

    /// Extended attributes: [CEReactions], [ReflectNonNegative]
    pub fn set_minLength(instance: *runtime.Instance, value: i32) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLInputElementImpl, "set_minLength")) return try HTMLInputElementImpl.set_minLength(instance, value);
        try reflection.set(i32, instance, .{ .name = "minlength", .limit = .non_negative }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_multiple(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLInputElementImpl, "get_multiple")) return try HTMLInputElementImpl.get_multiple(instance);
        return try reflection.get(bool, instance, .{ .name = "multiple" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_multiple(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLInputElementImpl, "set_multiple")) return try HTMLInputElementImpl.set_multiple(instance, value);
        try reflection.set(bool, instance, .{ .name = "multiple" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_name(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLInputElementImpl, "get_name")) return try HTMLInputElementImpl.get_name(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "name" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_name(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLInputElementImpl, "set_name")) return try HTMLInputElementImpl.set_name(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "name" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_pattern(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLInputElementImpl, "get_pattern")) return try HTMLInputElementImpl.get_pattern(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "pattern" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_pattern(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLInputElementImpl, "set_pattern")) return try HTMLInputElementImpl.set_pattern(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "pattern" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_placeholder(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLInputElementImpl, "get_placeholder")) return try HTMLInputElementImpl.get_placeholder(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "placeholder" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_placeholder(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLInputElementImpl, "set_placeholder")) return try HTMLInputElementImpl.set_placeholder(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "placeholder" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_readOnly(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLInputElementImpl, "get_readOnly")) return try HTMLInputElementImpl.get_readOnly(instance);
        return try reflection.get(bool, instance, .{ .name = "readonly" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_readOnly(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLInputElementImpl, "set_readOnly")) return try HTMLInputElementImpl.set_readOnly(instance, value);
        try reflection.set(bool, instance, .{ .name = "readonly" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_required(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLInputElementImpl, "get_required")) return try HTMLInputElementImpl.get_required(instance);
        return try reflection.get(bool, instance, .{ .name = "required" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_required(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLInputElementImpl, "set_required")) return try HTMLInputElementImpl.set_required(instance, value);
        try reflection.set(bool, instance, .{ .name = "required" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_size(instance: *runtime.Instance) anyerror!u32 {
        if (comptime @hasDecl(HTMLInputElementImpl, "get_size")) return try HTMLInputElementImpl.get_size(instance);
        return try reflection.get(u32, instance, .{ .name = "size" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_size(instance: *runtime.Instance, value: u32) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLInputElementImpl, "set_size")) return try HTMLInputElementImpl.set_size(instance, value);
        try reflection.set(u32, instance, .{ .name = "size" }, value);
    }

    /// Extended attributes: [CEReactions], [ReflectURL]
    pub fn get_src(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime @hasDecl(HTMLInputElementImpl, "get_src")) return try HTMLInputElementImpl.get_src(instance);
        return try reflection.get(runtime.USVString, instance, .{ .name = "src", .url = true });
    }

    /// Extended attributes: [CEReactions], [ReflectURL]
    pub fn set_src(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLInputElementImpl, "set_src")) return try HTMLInputElementImpl.set_src(instance, value);
        try reflection.set(runtime.USVString, instance, .{ .name = "src", .url = true }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_step(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLInputElementImpl, "get_step")) return try HTMLInputElementImpl.get_step(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "step" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_step(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLInputElementImpl, "set_step")) return try HTMLInputElementImpl.set_step(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "step" }, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_type(instance: *runtime.Instance) anyerror!runtime.DOMString {
        return try HTMLInputElementImpl.get_type(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_type(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLInputElementImpl.set_type(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="value"]
    pub fn get_defaultValue(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLInputElementImpl, "get_defaultValue")) return try HTMLInputElementImpl.get_defaultValue(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "value" });
    }

    /// Extended attributes: [CEReactions], [Reflect="value"]
    pub fn set_defaultValue(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLInputElementImpl, "set_defaultValue")) return try HTMLInputElementImpl.set_defaultValue(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "value" }, value);
    }

    /// Extended attributes: [CEReactions], [LegacyNullToEmptyString]
    pub fn get_value(instance: *runtime.Instance) anyerror!runtime.DOMString {
        return try HTMLInputElementImpl.get_value(instance);
    }

    /// Extended attributes: [CEReactions], [LegacyNullToEmptyString]
    pub fn set_value(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLInputElementImpl.set_value(instance, value);
    }

    pub fn get_valueAsDate(instance: *runtime.Instance) anyerror!?runtime.JSValue {
        return try HTMLInputElementImpl.get_valueAsDate(instance);
    }

    pub fn set_valueAsDate(instance: *runtime.Instance, value: ?runtime.JSValue) anyerror!void {
        try HTMLInputElementImpl.set_valueAsDate(instance, value);
    }

    pub fn get_valueAsNumber(instance: *runtime.Instance) anyerror!f64 {
        return try HTMLInputElementImpl.get_valueAsNumber(instance);
    }

    pub fn set_valueAsNumber(instance: *runtime.Instance, value: f64) anyerror!void {
        try HTMLInputElementImpl.set_valueAsNumber(instance, value);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn get_width(instance: *runtime.Instance) anyerror!u32 {
        return try HTMLInputElementImpl.get_width(instance);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn set_width(instance: *runtime.Instance, value: u32) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLInputElementImpl, "set_width")) return try HTMLInputElementImpl.set_width(instance, value);
        try reflection.set(u32, instance, .{ .name = "width" }, value);
    }

    pub fn get_willValidate(instance: *runtime.Instance) anyerror!bool {
        return try HTMLInputElementImpl.get_willValidate(instance);
    }

    pub fn get_validity(instance: *runtime.Instance) anyerror!*runtime.Instance {
        return try HTMLInputElementImpl.get_validity(instance);
    }

    pub fn get_validationMessage(instance: *runtime.Instance) anyerror!runtime.DOMString {
        return try HTMLInputElementImpl.get_validationMessage(instance);
    }

    pub fn get_labels(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        return try HTMLInputElementImpl.get_labels(instance);
    }

    pub fn get_selectionStart(instance: *runtime.Instance) anyerror!?u32 {
        return try HTMLInputElementImpl.get_selectionStart(instance);
    }

    pub fn set_selectionStart(instance: *runtime.Instance, value: ?u32) anyerror!void {
        try HTMLInputElementImpl.set_selectionStart(instance, value);
    }

    pub fn get_selectionEnd(instance: *runtime.Instance) anyerror!?u32 {
        return try HTMLInputElementImpl.get_selectionEnd(instance);
    }

    pub fn set_selectionEnd(instance: *runtime.Instance, value: ?u32) anyerror!void {
        try HTMLInputElementImpl.set_selectionEnd(instance, value);
    }

    pub fn get_selectionDirection(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        return try HTMLInputElementImpl.get_selectionDirection(instance);
    }

    pub fn set_selectionDirection(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        try HTMLInputElementImpl.set_selectionDirection(instance, value);
    }

    pub fn get_webkitdirectory(instance: *runtime.Instance) anyerror!bool {
        return try HTMLInputElementImpl.get_webkitdirectory(instance);
    }

    pub fn set_webkitdirectory(instance: *runtime.Instance, value: bool) anyerror!void {
        try HTMLInputElementImpl.set_webkitdirectory(instance, value);
    }

    pub fn get_webkitEntries(instance: *runtime.Instance) anyerror!runtime.JSValue {
        return try HTMLInputElementImpl.get_webkitEntries(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_capture(instance: *runtime.Instance) anyerror!runtime.DOMString {
        return try HTMLInputElementImpl.get_capture(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_capture(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLInputElementImpl.set_capture(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_align(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLInputElementImpl, "get_align")) return try HTMLInputElementImpl.get_align(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "align" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_align(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLInputElementImpl, "set_align")) return try HTMLInputElementImpl.set_align(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "align" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_useMap(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLInputElementImpl, "get_useMap")) return try HTMLInputElementImpl.get_useMap(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "usemap" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_useMap(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLInputElementImpl, "set_useMap")) return try HTMLInputElementImpl.set_useMap(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "usemap" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_hspace(instance: *runtime.Instance) anyerror!u32 {
        if (comptime @hasDecl(HTMLInputElementImpl, "get_hspace")) return try HTMLInputElementImpl.get_hspace(instance);
        return try reflection.get(u32, instance, .{ .name = "hspace" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_hspace(instance: *runtime.Instance, value: u32) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLInputElementImpl, "set_hspace")) return try HTMLInputElementImpl.set_hspace(instance, value);
        try reflection.set(u32, instance, .{ .name = "hspace" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_vspace(instance: *runtime.Instance) anyerror!u32 {
        if (comptime @hasDecl(HTMLInputElementImpl, "get_vspace")) return try HTMLInputElementImpl.get_vspace(instance);
        return try reflection.get(u32, instance, .{ .name = "vspace" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_vspace(instance: *runtime.Instance, value: u32) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLInputElementImpl, "set_vspace")) return try HTMLInputElementImpl.set_vspace(instance, value);
        try reflection.set(u32, instance, .{ .name = "vspace" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="popovertarget"]
    pub const get_popoverTargetElement = mixins.PopoverTargetAttributes.get_popoverTargetElement;
    pub const set_popoverTargetElement = mixins.PopoverTargetAttributes.set_popoverTargetElement;

    /// Extended attributes: [CEReactions]
    pub const get_popoverTargetAction = mixins.PopoverTargetAttributes.get_popoverTargetAction;
    pub const set_popoverTargetAction = mixins.PopoverTargetAttributes.set_popoverTargetAction;

    pub fn call_stepDown(instance: *runtime.Instance, n: webidl.Opt(i32)) anyerror!void {
        return try HTMLInputElementImpl.call_stepDown(instance, n);
    }

    pub fn call_setCustomValidity(instance: *runtime.Instance, @"error": runtime.DOMString) anyerror!void {
        return try HTMLInputElementImpl.call_setCustomValidity(instance, @"error");
    }

    pub fn call_reportValidity(instance: *runtime.Instance) anyerror!bool {
        return try HTMLInputElementImpl.call_reportValidity(instance);
    }

    pub fn call_setSelectionRange(instance: *runtime.Instance, start: u32, end: u32, direction: webidl.Opt(runtime.DOMString)) anyerror!void {
        return try HTMLInputElementImpl.call_setSelectionRange(instance, start, end, direction);
    }

    pub fn call_checkValidity(instance: *runtime.Instance) anyerror!bool {
        return try HTMLInputElementImpl.call_checkValidity(instance);
    }

    pub fn call_setRangeText(instance: *runtime.Instance, replacement: runtime.DOMString) anyerror!void {
        return try HTMLInputElementImpl.call_setRangeText(instance, replacement);
    }

    pub fn call_stepUp(instance: *runtime.Instance, n: webidl.Opt(i32)) anyerror!void {
        return try HTMLInputElementImpl.call_stepUp(instance, n);
    }

    pub fn call_select(instance: *runtime.Instance) anyerror!void {
        return try HTMLInputElementImpl.call_select(instance);
    }

    pub fn call_showPicker(instance: *runtime.Instance) anyerror!void {
        return try HTMLInputElementImpl.call_showPicker(instance);
    }

    pub fn call_setRangeText__1(instance: *runtime.Instance, replacement: runtime.DOMString, start: u32, end: u32, selectionMode: webidl.Opt(SelectionMode)) anyerror!void {
        if (comptime @hasDecl(HTMLInputElementImpl, "call_setRangeText__1")) {
            return try HTMLInputElementImpl.call_setRangeText__1(instance, replacement, start, end, selectionMode);
        } else {
            return error.NotImplemented;
        }
    }

    /// WebIDL overload sets: every overload of each overloaded operation,
    /// in IDL order, for the overload resolution algorithm
    /// (webidl.overload_resolution). The binding is installed for the first
    /// overload and forwards to the one the arguments select.
    pub const overloads = .{
        .{ "setRangeText", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_setRangeText", .args = &.{.{ .kinds = &.{.string} }} },
            .{ .function = "call_setRangeText__1", .implemented = @hasDecl(HTMLInputElementImpl, "call_setRangeText__1"), .args = &.{ .{ .kinds = &.{.string} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.string}, .optionality = .optional } } },
        } },
    };

    /// WebIDL [LegacyNullToEmptyString]: the values null converts to "" for
    /// (bit i = argument i; an attribute setter's value is bit 0).
    pub const legacy_null_to_empty = .{
        .{ "set_value", 0b1 },
    };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "set_files", 0, "FileList" },
        .{ "set_popoverTargetElement", 0, "Element" },
    };

    /// HTML [CEReactions]: the functions that run a custom element reactions
    /// bracket - the binding dispatches each in a catch scope, where
    /// engine.withPendingExceptionSetAside sets aside what the member leaves
    /// pending.
    pub const ce_reactions = .{
        "set_accept",
        "set_alpha",
        "set_alt",
        "set_autocomplete",
        "set_defaultChecked",
        "set_colorSpace",
        "set_dirName",
        "set_disabled",
        "set_formAction",
        "set_formEnctype",
        "set_formMethod",
        "set_formNoValidate",
        "set_formTarget",
        "set_height",
        "set_max",
        "set_maxLength",
        "set_min",
        "set_minLength",
        "set_multiple",
        "set_name",
        "set_pattern",
        "set_placeholder",
        "set_readOnly",
        "set_required",
        "set_size",
        "set_src",
        "set_step",
        "set_type",
        "set_defaultValue",
        "set_value",
        "set_width",
        "set_capture",
        "set_align",
        "set_useMap",
        "set_hspace",
        "set_vspace",
        "set_popoverTargetElement",
        "set_popoverTargetAction",
    };
};
