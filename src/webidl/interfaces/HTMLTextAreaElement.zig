//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const HTMLTextAreaElementImpl = @import("impls").HTMLTextAreaElement;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const HTMLElement = @import("interfaces").HTMLElement;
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
const DOMTokenList = @import("interfaces").DOMTokenList;
const EditContext = @import("interfaces").EditContext;
const ScrollResult = @import("dictionaries").ScrollResult;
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
const BooleanOrScrollIntoViewOptions = @import("typedefs").BooleanOrScrollIntoViewOptions;
const PointerLockOptions = @import("dictionaries").PointerLockOptions;
const GetRootNodeOptions = @import("dictionaries").GetRootNodeOptions;
const ShadowRootInit = @import("dictionaries").ShadowRootInit;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;

pub const HTMLTextAreaElement = struct {
    pub const Meta = struct {
        pub const name = "HTMLTextAreaElement";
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
            .{ "autocomplete", "get_autocomplete", "set_autocomplete" },
            .{ "cols", "get_cols", "set_cols" },
            .{ "dirName", "get_dirName", "set_dirName" },
            .{ "disabled", "get_disabled", "set_disabled" },
            .{ "form", "get_form", null },
            .{ "maxLength", "get_maxLength", "set_maxLength" },
            .{ "minLength", "get_minLength", "set_minLength" },
            .{ "name", "get_name", "set_name" },
            .{ "placeholder", "get_placeholder", "set_placeholder" },
            .{ "readOnly", "get_readOnly", "set_readOnly" },
            .{ "required", "get_required", "set_required" },
            .{ "rows", "get_rows", "set_rows" },
            .{ "wrap", "get_wrap", "set_wrap" },
            .{ "type", "get_type", null },
            .{ "defaultValue", "get_defaultValue", "set_defaultValue" },
            .{ "value", "get_value", "set_value" },
            .{ "textLength", "get_textLength", null },
            .{ "willValidate", "get_willValidate", null },
            .{ "validity", "get_validity", null },
            .{ "validationMessage", "get_validationMessage", null },
            .{ "labels", "get_labels", null },
            .{ "selectionStart", "get_selectionStart", "set_selectionStart" },
            .{ "selectionEnd", "get_selectionEnd", "set_selectionEnd" },
            .{ "selectionDirection", "get_selectionDirection", "set_selectionDirection" },
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods
        pub const methods = .{
            .{ "checkValidity", "call_checkValidity", 0 },
            .{ "reportValidity", "call_reportValidity", 0 },
            .{ "setCustomValidity", "call_setCustomValidity", 1 },
            .{ "select", "call_select", 0 },
            .{ "setRangeText", "call_setRangeText", 1 },
            .{ "setSelectionRange", "call_setSelectionRange", 2 },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "checkValidity",
            "reportValidity",
            "setCustomValidity",
            "select",
            "setRangeText",
            "setSelectionRange",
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
            .{ "autocomplete", "get_autocomplete", "set_autocomplete" },
            .{ "cols", "get_cols", "set_cols" },
            .{ "dirName", "get_dirName", "set_dirName" },
            .{ "disabled", "get_disabled", "set_disabled" },
            .{ "form", "get_form", null },
            .{ "maxLength", "get_maxLength", "set_maxLength" },
            .{ "minLength", "get_minLength", "set_minLength" },
            .{ "name", "get_name", "set_name" },
            .{ "placeholder", "get_placeholder", "set_placeholder" },
            .{ "readOnly", "get_readOnly", "set_readOnly" },
            .{ "required", "get_required", "set_required" },
            .{ "rows", "get_rows", "set_rows" },
            .{ "wrap", "get_wrap", "set_wrap" },
            .{ "type", "get_type", null },
            .{ "defaultValue", "get_defaultValue", "set_defaultValue" },
            .{ "value", "get_value", "set_value" },
            .{ "textLength", "get_textLength", null },
            .{ "willValidate", "get_willValidate", null },
            .{ "validity", "get_validity", null },
            .{ "validationMessage", "get_validationMessage", null },
            .{ "labels", "get_labels", null },
            .{ "selectionStart", "get_selectionStart", "set_selectionStart" },
            .{ "selectionEnd", "get_selectionEnd", "set_selectionEnd" },
            .{ "selectionDirection", "get_selectionDirection", "set_selectionDirection" },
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
            _internal: ?*HTMLTextAreaElementImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_autocomplete = &get_autocomplete,
        .get_cols = &get_cols,
        .get_defaultValue = &get_defaultValue,
        .get_dirName = &get_dirName,
        .get_disabled = &get_disabled,
        .get_form = &get_form,
        .get_labels = &get_labels,
        .get_maxLength = &get_maxLength,
        .get_minLength = &get_minLength,
        .get_name = &get_name,
        .get_placeholder = &get_placeholder,
        .get_readOnly = &get_readOnly,
        .get_required = &get_required,
        .get_rows = &get_rows,
        .get_selectionDirection = &get_selectionDirection,
        .get_selectionEnd = &get_selectionEnd,
        .get_selectionStart = &get_selectionStart,
        .get_textLength = &get_textLength,
        .get_type = &get_type,
        .get_validationMessage = &get_validationMessage,
        .get_validity = &get_validity,
        .get_value = &get_value,
        .get_willValidate = &get_willValidate,
        .get_wrap = &get_wrap,

        .set_autocomplete = &set_autocomplete,
        .set_cols = &set_cols,
        .set_defaultValue = &set_defaultValue,
        .set_dirName = &set_dirName,
        .set_disabled = &set_disabled,
        .set_maxLength = &set_maxLength,
        .set_minLength = &set_minLength,
        .set_name = &set_name,
        .set_placeholder = &set_placeholder,
        .set_readOnly = &set_readOnly,
        .set_required = &set_required,
        .set_rows = &set_rows,
        .set_selectionDirection = &set_selectionDirection,
        .set_selectionEnd = &set_selectionEnd,
        .set_selectionStart = &set_selectionStart,
        .set_value = &set_value,
        .set_wrap = &set_wrap,

        .call_checkValidity = &call_checkValidity,
        .call_reportValidity = &call_reportValidity,
        .call_select = &call_select,
        .call_setCustomValidity = &call_setCustomValidity,
        .call_setRangeText = &call_setRangeText,
        .call_setSelectionRange = &call_setSelectionRange,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("HTMLTextAreaElement has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(HTMLTextAreaElementImpl, "init") and @hasDecl(HTMLTextAreaElementImpl, "initOwn")) @compileError("HTMLTextAreaElementImpl defines both init and initOwn");
        if (comptime @hasDecl(HTMLTextAreaElementImpl, "init")) return HTMLTextAreaElementImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(HTMLTextAreaElementImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try HTMLTextAreaElementImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(HTMLTextAreaElementImpl, "init")) return false;
        if (comptime @hasDecl(HTMLTextAreaElementImpl, "construction_args")) {
            inline for (HTMLTextAreaElementImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(HTMLTextAreaElementImpl, "deinit") and @hasDecl(HTMLTextAreaElementImpl, "deinitOwn")) @compileError("HTMLTextAreaElementImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(HTMLTextAreaElementImpl, "deinit")) return HTMLTextAreaElementImpl.deinit(instance);
        if (comptime @hasDecl(HTMLTextAreaElementImpl, "deinitOwn")) HTMLTextAreaElementImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "HTMLTextAreaElement")) {
            if (comptime @hasDecl(impls.HTMLTextAreaElement, "installHooks")) impls.HTMLTextAreaElement.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(HTMLTextAreaElementImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try HTMLTextAreaElementImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try HTMLTextAreaElementImpl.call_constructor(ctx);
        }
    }

    const reflection = @import("dom").reflection;

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn get_autocomplete(instance: *runtime.Instance) anyerror!runtime.DOMString {
        return try HTMLTextAreaElementImpl.get_autocomplete(instance);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn set_autocomplete(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTextAreaElementImpl, "set_autocomplete")) return try HTMLTextAreaElementImpl.set_autocomplete(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "autocomplete" }, value);
    }

    /// Extended attributes: [CEReactions], [ReflectPositiveWithFallback], [ReflectDefault=20]
    pub fn get_cols(instance: *runtime.Instance) anyerror!u32 {
        if (comptime @hasDecl(HTMLTextAreaElementImpl, "get_cols")) return try HTMLTextAreaElementImpl.get_cols(instance);
        return try reflection.get(u32, instance, .{ .name = "cols", .limit = .positive_with_fallback, .default = 20 });
    }

    /// Extended attributes: [CEReactions], [ReflectPositiveWithFallback], [ReflectDefault=20]
    pub fn set_cols(instance: *runtime.Instance, value: u32) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTextAreaElementImpl, "set_cols")) return try HTMLTextAreaElementImpl.set_cols(instance, value);
        try reflection.set(u32, instance, .{ .name = "cols", .limit = .positive_with_fallback, .default = 20 }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_dirName(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLTextAreaElementImpl, "get_dirName")) return try HTMLTextAreaElementImpl.get_dirName(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "dirname" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_dirName(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTextAreaElementImpl, "set_dirName")) return try HTMLTextAreaElementImpl.set_dirName(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "dirname" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_disabled(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLTextAreaElementImpl, "get_disabled")) return try HTMLTextAreaElementImpl.get_disabled(instance);
        return try reflection.get(bool, instance, .{ .name = "disabled" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_disabled(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTextAreaElementImpl, "set_disabled")) return try HTMLTextAreaElementImpl.set_disabled(instance, value);
        try reflection.set(bool, instance, .{ .name = "disabled" }, value);
    }

    pub fn get_form(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        return try HTMLTextAreaElementImpl.get_form(instance);
    }

    /// Extended attributes: [CEReactions], [ReflectNonNegative]
    pub fn get_maxLength(instance: *runtime.Instance) anyerror!i32 {
        if (comptime @hasDecl(HTMLTextAreaElementImpl, "get_maxLength")) return try HTMLTextAreaElementImpl.get_maxLength(instance);
        return try reflection.get(i32, instance, .{ .name = "maxlength", .limit = .non_negative });
    }

    /// Extended attributes: [CEReactions], [ReflectNonNegative]
    pub fn set_maxLength(instance: *runtime.Instance, value: i32) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTextAreaElementImpl, "set_maxLength")) return try HTMLTextAreaElementImpl.set_maxLength(instance, value);
        try reflection.set(i32, instance, .{ .name = "maxlength", .limit = .non_negative }, value);
    }

    /// Extended attributes: [CEReactions], [ReflectNonNegative]
    pub fn get_minLength(instance: *runtime.Instance) anyerror!i32 {
        if (comptime @hasDecl(HTMLTextAreaElementImpl, "get_minLength")) return try HTMLTextAreaElementImpl.get_minLength(instance);
        return try reflection.get(i32, instance, .{ .name = "minlength", .limit = .non_negative });
    }

    /// Extended attributes: [CEReactions], [ReflectNonNegative]
    pub fn set_minLength(instance: *runtime.Instance, value: i32) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTextAreaElementImpl, "set_minLength")) return try HTMLTextAreaElementImpl.set_minLength(instance, value);
        try reflection.set(i32, instance, .{ .name = "minlength", .limit = .non_negative }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_name(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLTextAreaElementImpl, "get_name")) return try HTMLTextAreaElementImpl.get_name(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "name" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_name(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTextAreaElementImpl, "set_name")) return try HTMLTextAreaElementImpl.set_name(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "name" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_placeholder(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLTextAreaElementImpl, "get_placeholder")) return try HTMLTextAreaElementImpl.get_placeholder(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "placeholder" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_placeholder(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTextAreaElementImpl, "set_placeholder")) return try HTMLTextAreaElementImpl.set_placeholder(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "placeholder" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_readOnly(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLTextAreaElementImpl, "get_readOnly")) return try HTMLTextAreaElementImpl.get_readOnly(instance);
        return try reflection.get(bool, instance, .{ .name = "readonly" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_readOnly(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTextAreaElementImpl, "set_readOnly")) return try HTMLTextAreaElementImpl.set_readOnly(instance, value);
        try reflection.set(bool, instance, .{ .name = "readonly" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_required(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLTextAreaElementImpl, "get_required")) return try HTMLTextAreaElementImpl.get_required(instance);
        return try reflection.get(bool, instance, .{ .name = "required" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_required(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTextAreaElementImpl, "set_required")) return try HTMLTextAreaElementImpl.set_required(instance, value);
        try reflection.set(bool, instance, .{ .name = "required" }, value);
    }

    /// Extended attributes: [CEReactions], [ReflectPositiveWithFallback], [ReflectDefault=2]
    pub fn get_rows(instance: *runtime.Instance) anyerror!u32 {
        if (comptime @hasDecl(HTMLTextAreaElementImpl, "get_rows")) return try HTMLTextAreaElementImpl.get_rows(instance);
        return try reflection.get(u32, instance, .{ .name = "rows", .limit = .positive_with_fallback, .default = 2 });
    }

    /// Extended attributes: [CEReactions], [ReflectPositiveWithFallback], [ReflectDefault=2]
    pub fn set_rows(instance: *runtime.Instance, value: u32) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTextAreaElementImpl, "set_rows")) return try HTMLTextAreaElementImpl.set_rows(instance, value);
        try reflection.set(u32, instance, .{ .name = "rows", .limit = .positive_with_fallback, .default = 2 }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_wrap(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLTextAreaElementImpl, "get_wrap")) return try HTMLTextAreaElementImpl.get_wrap(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "wrap" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_wrap(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTextAreaElementImpl, "set_wrap")) return try HTMLTextAreaElementImpl.set_wrap(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "wrap" }, value);
    }

    pub fn get_type(instance: *runtime.Instance) anyerror!runtime.DOMString {
        return try HTMLTextAreaElementImpl.get_type(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_defaultValue(instance: *runtime.Instance) anyerror!runtime.DOMString {
        return try HTMLTextAreaElementImpl.get_defaultValue(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_defaultValue(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLTextAreaElementImpl.set_defaultValue(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_value(instance: *runtime.Instance) anyerror!runtime.DOMString {
        return try HTMLTextAreaElementImpl.get_value(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_value(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        try HTMLTextAreaElementImpl.set_value(instance, value);
    }

    pub fn get_textLength(instance: *runtime.Instance) anyerror!u32 {
        return try HTMLTextAreaElementImpl.get_textLength(instance);
    }

    pub fn get_willValidate(instance: *runtime.Instance) anyerror!bool {
        return try HTMLTextAreaElementImpl.get_willValidate(instance);
    }

    pub fn get_validity(instance: *runtime.Instance) anyerror!*runtime.Instance {
        return try HTMLTextAreaElementImpl.get_validity(instance);
    }

    pub fn get_validationMessage(instance: *runtime.Instance) anyerror!runtime.DOMString {
        return try HTMLTextAreaElementImpl.get_validationMessage(instance);
    }

    pub fn get_labels(instance: *runtime.Instance) anyerror!*runtime.Instance {
        return try HTMLTextAreaElementImpl.get_labels(instance);
    }

    pub fn get_selectionStart(instance: *runtime.Instance) anyerror!u32 {
        return try HTMLTextAreaElementImpl.get_selectionStart(instance);
    }

    pub fn set_selectionStart(instance: *runtime.Instance, value: u32) anyerror!void {
        try HTMLTextAreaElementImpl.set_selectionStart(instance, value);
    }

    pub fn get_selectionEnd(instance: *runtime.Instance) anyerror!u32 {
        return try HTMLTextAreaElementImpl.get_selectionEnd(instance);
    }

    pub fn set_selectionEnd(instance: *runtime.Instance, value: u32) anyerror!void {
        try HTMLTextAreaElementImpl.set_selectionEnd(instance, value);
    }

    pub fn get_selectionDirection(instance: *runtime.Instance) anyerror!runtime.DOMString {
        return try HTMLTextAreaElementImpl.get_selectionDirection(instance);
    }

    pub fn set_selectionDirection(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        try HTMLTextAreaElementImpl.set_selectionDirection(instance, value);
    }

    pub fn call_setRangeText(instance: *runtime.Instance, replacement: runtime.DOMString) anyerror!void {
        return try HTMLTextAreaElementImpl.call_setRangeText(instance, replacement);
    }

    pub fn call_select(instance: *runtime.Instance) anyerror!void {
        return try HTMLTextAreaElementImpl.call_select(instance);
    }

    pub fn call_setCustomValidity(instance: *runtime.Instance, @"error": runtime.DOMString) anyerror!void {
        return try HTMLTextAreaElementImpl.call_setCustomValidity(instance, @"error");
    }

    pub fn call_reportValidity(instance: *runtime.Instance) anyerror!bool {
        return try HTMLTextAreaElementImpl.call_reportValidity(instance);
    }

    pub fn call_setSelectionRange(instance: *runtime.Instance, start: u32, end: u32, direction: webidl.Opt(runtime.DOMString)) anyerror!void {
        return try HTMLTextAreaElementImpl.call_setSelectionRange(instance, start, end, direction);
    }

    pub fn call_checkValidity(instance: *runtime.Instance) anyerror!bool {
        return try HTMLTextAreaElementImpl.call_checkValidity(instance);
    }

    pub fn call_setRangeText__1(instance: *runtime.Instance, replacement: runtime.DOMString, start: u32, end: u32, selectionMode: webidl.Opt(SelectionMode)) anyerror!void {
        if (comptime @hasDecl(HTMLTextAreaElementImpl, "call_setRangeText__1")) {
            return try HTMLTextAreaElementImpl.call_setRangeText__1(instance, replacement, start, end, selectionMode);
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
            .{ .function = "call_setRangeText__1", .implemented = @hasDecl(HTMLTextAreaElementImpl, "call_setRangeText__1"), .args = &.{ .{ .kinds = &.{.string} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.string}, .optionality = .optional } } },
        } },
    };

    /// WebIDL [LegacyNullToEmptyString]: the values null converts to "" for
    /// (bit i = argument i; an attribute setter's value is bit 0).
    pub const legacy_null_to_empty = .{
        .{ "set_value", 0b1 },
    };

    /// HTML [CEReactions]: the functions that run a custom element reactions
    /// bracket - the binding dispatches each in a catch scope, where
    /// engine.withPendingExceptionSetAside sets aside what the member leaves
    /// pending.
    pub const ce_reactions = .{
        "set_autocomplete",
        "set_cols",
        "set_dirName",
        "set_disabled",
        "set_maxLength",
        "set_minLength",
        "set_name",
        "set_placeholder",
        "set_readOnly",
        "set_required",
        "set_rows",
        "set_wrap",
        "set_defaultValue",
    };
};
