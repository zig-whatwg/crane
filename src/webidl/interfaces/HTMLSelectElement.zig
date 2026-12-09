//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const HTMLSelectElementImpl = @import("impls").HTMLSelectElement;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const HTMLElement = @import("interfaces").HTMLElement;
const DOMStringMap = @import("interfaces").DOMStringMap;
const CSSOMString = @import("typedefs").CSSOMString;
const HTMLCollection = @import("interfaces").HTMLCollection;
const ViewTransitionUpdateCallbackOrStartViewTransitionOptions = @import("typedefs").ViewTransitionUpdateCallbackOrStartViewTransitionOptions;
const HTMLOptionElement = @import("interfaces").HTMLOptionElement;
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
const HTMLOptionElementOrHTMLOptGroupElement = @import("typedefs").HTMLOptionElementOrHTMLOptGroupElement;
const SetHTMLOptions = @import("dictionaries").SetHTMLOptions;
const Node = @import("interfaces").Node;
const CustomElementRegistry = @import("interfaces").CustomElementRegistry;
const Range = @import("interfaces").Range;
const Animation = @import("interfaces").Animation;
const Event = @import("interfaces").Event;
const FocusOptions = @import("dictionaries").FocusOptions;
const TogglePopoverOptionsOrBoolean = @import("typedefs").TogglePopoverOptionsOrBoolean;
const TrustedTypeOrDOMString = @import("typedefs").TrustedTypeOrDOMString;
const HTMLElementOrLong = @import("typedefs").HTMLElementOrLong;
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
const SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions = @import("typedefs").SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions;
const ScrollResult = @import("dictionaries").ScrollResult;
const StylePropertyMapReadOnly = @import("interfaces").StylePropertyMapReadOnly;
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
const HTMLOptionsCollection = @import("interfaces").HTMLOptionsCollection;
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

pub const HTMLSelectElement = struct {
    pub const Meta = struct {
        pub const name = "HTMLSelectElement";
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
        pub const properties = webidl.exposure.attributes("HTMLSelectElement", implemented, .{
            .{ "autocomplete", "get_autocomplete", "set_autocomplete" },
            .{ "disabled", "get_disabled", "set_disabled" },
            .{ "form", "get_form", null },
            .{ "multiple", "get_multiple", "set_multiple" },
            .{ "name", "get_name", "set_name" },
            .{ "required", "get_required", "set_required" },
            .{ "size", "get_size", "set_size" },
            .{ "type", "get_type", null },
            .{ "options", "get_options", null },
            .{ "length", "get_length", "set_length" },
            .{ "selectedOptions", "get_selectedOptions", null },
            .{ "selectedIndex", "get_selectedIndex", "set_selectedIndex" },
            .{ "value", "get_value", "set_value" },
            .{ "willValidate", "get_willValidate", null },
            .{ "validity", "get_validity", null },
            .{ "validationMessage", "get_validationMessage", null },
            .{ "labels", "get_labels", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "options",
            "selectedOptions",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "item", "call_item", 1 },
            .{ "namedItem", "call_namedItem", 1 },
            .{ "add", "call_add", 1 },
            .{ "remove", "call_remove", 0 },
            .{ "checkValidity", "call_checkValidity", 0 },
            .{ "reportValidity", "call_reportValidity", 0 },
            .{ "setCustomValidity", "call_setCustomValidity", 1 },
            .{ "showPicker", "call_showPicker", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "item",
            "namedItem",
            "add",
            "remove",
            "checkValidity",
            "reportValidity",
            "setCustomValidity",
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
        pub const eager_properties = webidl.exposure.attributes("HTMLSelectElement", implemented, .{
            .{ "autocomplete", "get_autocomplete", "set_autocomplete" },
            .{ "disabled", "get_disabled", "set_disabled" },
            .{ "form", "get_form", null },
            .{ "multiple", "get_multiple", "set_multiple" },
            .{ "name", "get_name", "set_name" },
            .{ "required", "get_required", "set_required" },
            .{ "size", "get_size", "set_size" },
            .{ "type", "get_type", null },
            .{ "options", "get_options", null },
            .{ "length", "get_length", "set_length" },
            .{ "selectedOptions", "get_selectedOptions", null },
            .{ "selectedIndex", "get_selectedIndex", "set_selectedIndex" },
            .{ "value", "get_value", "set_value" },
            .{ "willValidate", "get_willValidate", null },
            .{ "validity", "get_validity", null },
            .{ "validationMessage", "get_validationMessage", null },
            .{ "labels", "get_labels", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("HTMLSelectElement", implemented, .{});

        pub const has_constructor = implemented.call_constructor;

        /// WebIDL 2.5.6 special operations, own or inherited (the derived-most):
        /// the function that runs each. The binding installs indexed and named
        /// property handlers from this table (webidl.SpecialOperations).
        pub const special_operations: webidl.SpecialOperations = .{
            .indexed_getter = .{ .function = "call_item" },
            .indexed_setter = .{ .function = "call_setter", .implemented = @hasDecl(HTMLSelectElementImpl, "call_setter") },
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
            _internal: ?*HTMLSelectElementImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_autocomplete = if (implemented.get_autocomplete) &get_autocomplete else null,
        .get_disabled = if (implemented.get_disabled) &get_disabled else null,
        .get_form = if (implemented.get_form) &get_form else null,
        .get_labels = if (implemented.get_labels) &get_labels else null,
        .get_length = if (implemented.get_length) &get_length else null,
        .get_multiple = if (implemented.get_multiple) &get_multiple else null,
        .get_name = if (implemented.get_name) &get_name else null,
        .get_options = if (implemented.get_options) &get_options else null,
        .get_required = if (implemented.get_required) &get_required else null,
        .get_selectedIndex = if (implemented.get_selectedIndex) &get_selectedIndex else null,
        .get_selectedOptions = if (implemented.get_selectedOptions) &get_selectedOptions else null,
        .get_size = if (implemented.get_size) &get_size else null,
        .get_type = if (implemented.get_type) &get_type else null,
        .get_validationMessage = if (implemented.get_validationMessage) &get_validationMessage else null,
        .get_validity = if (implemented.get_validity) &get_validity else null,
        .get_value = if (implemented.get_value) &get_value else null,
        .get_willValidate = if (implemented.get_willValidate) &get_willValidate else null,

        .set_autocomplete = if (implemented.set_autocomplete) &set_autocomplete else null,
        .set_disabled = if (implemented.set_disabled) &set_disabled else null,
        .set_length = if (implemented.set_length) &set_length else null,
        .set_multiple = if (implemented.set_multiple) &set_multiple else null,
        .set_name = if (implemented.set_name) &set_name else null,
        .set_required = if (implemented.set_required) &set_required else null,
        .set_selectedIndex = if (implemented.set_selectedIndex) &set_selectedIndex else null,
        .set_size = if (implemented.set_size) &set_size else null,
        .set_value = if (implemented.set_value) &set_value else null,

        .call_add = if (implemented.call_add) &call_add else null,
        .call_checkValidity = if (implemented.call_checkValidity) &call_checkValidity else null,
        .call_item = if (implemented.call_item) &call_item else null,
        .call_namedItem = if (implemented.call_namedItem) &call_namedItem else null,
        .call_remove = if (implemented.call_remove) &call_remove else null,
        .call_reportValidity = if (implemented.call_reportValidity) &call_reportValidity else null,
        .call_setCustomValidity = if (implemented.call_setCustomValidity) &call_setCustomValidity else null,
        .call_showPicker = if (implemented.call_showPicker) &call_showPicker else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("HTMLSelectElement has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(HTMLSelectElementImpl, "init") and @hasDecl(HTMLSelectElementImpl, "initOwn")) @compileError("HTMLSelectElementImpl defines both init and initOwn");
        if (comptime @hasDecl(HTMLSelectElementImpl, "init")) return HTMLSelectElementImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(HTMLSelectElementImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try HTMLSelectElementImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(HTMLSelectElementImpl, "init")) return false;
        if (comptime @hasDecl(HTMLSelectElementImpl, "construction_args")) {
            inline for (HTMLSelectElementImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(HTMLSelectElementImpl, "deinit") and @hasDecl(HTMLSelectElementImpl, "deinitOwn")) @compileError("HTMLSelectElementImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(HTMLSelectElementImpl, "deinit")) return HTMLSelectElementImpl.deinit(instance);
        if (comptime @hasDecl(HTMLSelectElementImpl, "deinitOwn")) HTMLSelectElementImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "HTMLSelectElement")) {
            if (comptime @hasDecl(impls.HTMLSelectElement, "installHooks")) impls.HTMLSelectElement.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("HTMLSelectElementImpl declares no call_constructor: HTMLSelectElement's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(HTMLSelectElementImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try HTMLSelectElementImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try HTMLSelectElementImpl.call_constructor(ctx);
        }
    }

    const reflection = @import("dom").reflection;

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn get_autocomplete(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_autocomplete) @compileError("HTMLSelectElementImpl declares no get_autocomplete: HTMLSelectElement.autocomplete is not implemented");
        return try HTMLSelectElementImpl.get_autocomplete(instance);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn set_autocomplete(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLSelectElementImpl, "set_autocomplete")) return try HTMLSelectElementImpl.set_autocomplete(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "autocomplete" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_disabled(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLSelectElementImpl, "get_disabled")) return try HTMLSelectElementImpl.get_disabled(instance);
        return try reflection.get(bool, instance, .{ .name = "disabled" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_disabled(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLSelectElementImpl, "set_disabled")) return try HTMLSelectElementImpl.set_disabled(instance, value);
        try reflection.set(bool, instance, .{ .name = "disabled" }, value);
    }

    pub fn get_form(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_form) @compileError("HTMLSelectElementImpl declares no get_form: HTMLSelectElement.form is not implemented");
        return try HTMLSelectElementImpl.get_form(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_multiple(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLSelectElementImpl, "get_multiple")) return try HTMLSelectElementImpl.get_multiple(instance);
        return try reflection.get(bool, instance, .{ .name = "multiple" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_multiple(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLSelectElementImpl, "set_multiple")) return try HTMLSelectElementImpl.set_multiple(instance, value);
        try reflection.set(bool, instance, .{ .name = "multiple" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_name(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLSelectElementImpl, "get_name")) return try HTMLSelectElementImpl.get_name(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "name" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_name(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLSelectElementImpl, "set_name")) return try HTMLSelectElementImpl.set_name(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "name" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_required(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLSelectElementImpl, "get_required")) return try HTMLSelectElementImpl.get_required(instance);
        return try reflection.get(bool, instance, .{ .name = "required" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_required(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLSelectElementImpl, "set_required")) return try HTMLSelectElementImpl.set_required(instance, value);
        try reflection.set(bool, instance, .{ .name = "required" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect], [ReflectDefault=0]
    pub fn get_size(instance: *runtime.Instance) anyerror!u32 {
        if (comptime @hasDecl(HTMLSelectElementImpl, "get_size")) return try HTMLSelectElementImpl.get_size(instance);
        return try reflection.get(u32, instance, .{ .name = "size", .default = 0 });
    }

    /// Extended attributes: [CEReactions], [Reflect], [ReflectDefault=0]
    pub fn set_size(instance: *runtime.Instance, value: u32) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLSelectElementImpl, "set_size")) return try HTMLSelectElementImpl.set_size(instance, value);
        try reflection.set(u32, instance, .{ .name = "size", .default = 0 }, value);
    }

    pub fn get_type(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_type) @compileError("HTMLSelectElementImpl declares no get_type: HTMLSelectElement.type is not implemented");
        return try HTMLSelectElementImpl.get_type(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_options(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_options) @compileError("HTMLSelectElementImpl declares no get_options: HTMLSelectElement.options is not implemented");
        return try HTMLSelectElementImpl.get_options(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_length(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_length) @compileError("HTMLSelectElementImpl declares no get_length: HTMLSelectElement.length is not implemented");
        return try HTMLSelectElementImpl.get_length(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_length(instance: *runtime.Instance, value: u32) anyerror!void {
        if (comptime !implemented.set_length) @compileError("HTMLSelectElementImpl declares no set_length: HTMLSelectElement.length is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLSelectElementImpl.set_length(instance, value);
    }

    /// Extended attributes: [SameObject]
    pub fn get_selectedOptions(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_selectedOptions) @compileError("HTMLSelectElementImpl declares no get_selectedOptions: HTMLSelectElement.selectedOptions is not implemented");
        return try HTMLSelectElementImpl.get_selectedOptions(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_selectedIndex(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_selectedIndex) @compileError("HTMLSelectElementImpl declares no get_selectedIndex: HTMLSelectElement.selectedIndex is not implemented");
        return try HTMLSelectElementImpl.get_selectedIndex(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_selectedIndex(instance: *runtime.Instance, value: i32) anyerror!void {
        if (comptime !implemented.set_selectedIndex) @compileError("HTMLSelectElementImpl declares no set_selectedIndex: HTMLSelectElement.selectedIndex is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLSelectElementImpl.set_selectedIndex(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_value(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_value) @compileError("HTMLSelectElementImpl declares no get_value: HTMLSelectElement.value is not implemented");
        return try HTMLSelectElementImpl.get_value(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_value(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_value) @compileError("HTMLSelectElementImpl declares no set_value: HTMLSelectElement.value is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLSelectElementImpl.set_value(instance, value);
    }

    pub fn get_willValidate(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_willValidate) @compileError("HTMLSelectElementImpl declares no get_willValidate: HTMLSelectElement.willValidate is not implemented");
        return try HTMLSelectElementImpl.get_willValidate(instance);
    }

    pub fn get_validity(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_validity) @compileError("HTMLSelectElementImpl declares no get_validity: HTMLSelectElement.validity is not implemented");
        return try HTMLSelectElementImpl.get_validity(instance);
    }

    pub fn get_validationMessage(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_validationMessage) @compileError("HTMLSelectElementImpl declares no get_validationMessage: HTMLSelectElement.validationMessage is not implemented");
        return try HTMLSelectElementImpl.get_validationMessage(instance);
    }

    pub fn get_labels(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_labels) @compileError("HTMLSelectElementImpl declares no get_labels: HTMLSelectElement.labels is not implemented");
        return try HTMLSelectElementImpl.get_labels(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_setter(instance: *runtime.Instance, index: u32, option: ?*runtime.Instance) anyerror!void {
        if (comptime @hasDecl(HTMLSelectElementImpl, "call_setter")) {
            // [CEReactions] - Trigger Custom Element lifecycle callbacks
            const ce_scope = runtime.CEReactions.begin(instance);
            defer runtime.CEReactions.end(ce_scope);

            return try HTMLSelectElementImpl.call_setter(instance, index, option);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_item(instance: *runtime.Instance, index: u32) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_item) @compileError("HTMLSelectElementImpl declares no call_item: HTMLSelectElement.item is not implemented");

        return try HTMLSelectElementImpl.call_item(instance, index);
    }

    pub fn call_namedItem(instance: *runtime.Instance, name: runtime.DOMString) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_namedItem) @compileError("HTMLSelectElementImpl declares no call_namedItem: HTMLSelectElement.namedItem is not implemented");

        return try HTMLSelectElementImpl.call_namedItem(instance, name);
    }

    pub fn call_setCustomValidity(instance: *runtime.Instance, @"error": runtime.DOMString) anyerror!void {
        if (comptime !implemented.call_setCustomValidity) @compileError("HTMLSelectElementImpl declares no call_setCustomValidity: HTMLSelectElement.setCustomValidity is not implemented");

        return try HTMLSelectElementImpl.call_setCustomValidity(instance, @"error");
    }

    pub fn call_reportValidity(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.call_reportValidity) @compileError("HTMLSelectElementImpl declares no call_reportValidity: HTMLSelectElement.reportValidity is not implemented");
        return try HTMLSelectElementImpl.call_reportValidity(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_remove(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_remove) @compileError("HTMLSelectElementImpl declares no call_remove: HTMLSelectElement.remove is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try HTMLSelectElementImpl.call_remove(instance);
    }

    pub fn call_checkValidity(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.call_checkValidity) @compileError("HTMLSelectElementImpl declares no call_checkValidity: HTMLSelectElement.checkValidity is not implemented");
        return try HTMLSelectElementImpl.call_checkValidity(instance);
    }

    pub fn call_showPicker(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_showPicker) @compileError("HTMLSelectElementImpl declares no call_showPicker: HTMLSelectElement.showPicker is not implemented");
        return try HTMLSelectElementImpl.call_showPicker(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_add(instance: *runtime.Instance, element: HTMLOptionElementOrHTMLOptGroupElement, before: webidl.Opt(?HTMLElementOrLong)) anyerror!void {
        if (comptime !implemented.call_add) @compileError("HTMLSelectElementImpl declares no call_add: HTMLSelectElement.add is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try HTMLSelectElementImpl.call_add(instance, element, before);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_remove__1(instance: *runtime.Instance, index: i32) anyerror!void {
        if (comptime @hasDecl(HTMLSelectElementImpl, "call_remove__1")) {
            // [CEReactions] - Trigger Custom Element lifecycle callbacks
            const ce_scope = runtime.CEReactions.begin(instance);
            defer runtime.CEReactions.end(ce_scope);

            return try HTMLSelectElementImpl.call_remove__1(instance, index);
        } else {
            return error.NotImplemented;
        }
    }

    /// WebIDL overload sets: every overload of each overloaded operation,
    /// in IDL order, for the overload resolution algorithm
    /// (webidl.overload_resolution). The binding is installed for the first
    /// overload and forwards to the one the arguments select.
    pub const overloads = .{
        .{ "remove", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_remove", .args = &.{} },
            .{ .function = "call_remove__1", .implemented = @hasDecl(HTMLSelectElementImpl, "call_remove__1"), .args = &.{.{ .kinds = &.{.numeric} }} },
        } },
    };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_setter", 1, "HTMLOptionElement" },
    };

    /// HTML [CEReactions]: the functions that run a custom element reactions
    /// bracket - the binding dispatches each in a catch scope, where
    /// engine.withPendingExceptionSetAside sets aside what the member leaves
    /// pending.
    pub const ce_reactions = .{
        "set_autocomplete",
        "set_disabled",
        "set_multiple",
        "set_name",
        "set_required",
        "set_size",
        "set_length",
        "set_selectedIndex",
        "set_value",
        "call_setter",
        "call_remove",
        "call_add",
        "call_remove__1",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_autocomplete = @hasDecl(HTMLSelectElementImpl, "get_autocomplete"),
        .set_autocomplete = true,
        .get_disabled = true,
        .set_disabled = true,
        .get_form = @hasDecl(HTMLSelectElementImpl, "get_form"),
        .get_multiple = true,
        .set_multiple = true,
        .get_name = true,
        .set_name = true,
        .get_required = true,
        .set_required = true,
        .get_size = true,
        .set_size = true,
        .get_type = @hasDecl(HTMLSelectElementImpl, "get_type"),
        .get_options = @hasDecl(HTMLSelectElementImpl, "get_options"),
        .get_length = @hasDecl(HTMLSelectElementImpl, "get_length"),
        .set_length = @hasDecl(HTMLSelectElementImpl, "set_length"),
        .get_selectedOptions = @hasDecl(HTMLSelectElementImpl, "get_selectedOptions"),
        .get_selectedIndex = @hasDecl(HTMLSelectElementImpl, "get_selectedIndex"),
        .set_selectedIndex = @hasDecl(HTMLSelectElementImpl, "set_selectedIndex"),
        .get_value = @hasDecl(HTMLSelectElementImpl, "get_value"),
        .set_value = @hasDecl(HTMLSelectElementImpl, "set_value"),
        .get_willValidate = @hasDecl(HTMLSelectElementImpl, "get_willValidate"),
        .get_validity = @hasDecl(HTMLSelectElementImpl, "get_validity"),
        .get_validationMessage = @hasDecl(HTMLSelectElementImpl, "get_validationMessage"),
        .get_labels = @hasDecl(HTMLSelectElementImpl, "get_labels"),
        .call_item = @hasDecl(HTMLSelectElementImpl, "call_item"),
        .call_namedItem = @hasDecl(HTMLSelectElementImpl, "call_namedItem"),
        .call_setCustomValidity = @hasDecl(HTMLSelectElementImpl, "call_setCustomValidity"),
        .call_reportValidity = @hasDecl(HTMLSelectElementImpl, "call_reportValidity"),
        .call_remove = webidl.exposure.overloadSet("HTMLSelectElement", "remove", .{ @hasDecl(HTMLSelectElementImpl, "call_remove"), @hasDecl(HTMLSelectElementImpl, "call_remove__1") }),
        .call_checkValidity = @hasDecl(HTMLSelectElementImpl, "call_checkValidity"),
        .call_showPicker = @hasDecl(HTMLSelectElementImpl, "call_showPicker"),
        .call_add = @hasDecl(HTMLSelectElementImpl, "call_add"),
        .call_constructor = @hasDecl(HTMLSelectElementImpl, "call_constructor"),
    };
};
