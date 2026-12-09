//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const HTMLButtonElementImpl = @import("impls").HTMLButtonElement;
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

pub const HTMLButtonElement = struct {
    pub const Meta = struct {
        pub const name = "HTMLButtonElement";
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

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("HTMLButtonElement", implemented, .{
            .{ "command", "get_command", "set_command" },
            .{ "commandForElement", "get_commandForElement", "set_commandForElement" },
            .{ "disabled", "get_disabled", "set_disabled" },
            .{ "form", "get_form", null },
            .{ "formAction", "get_formAction", "set_formAction" },
            .{ "formEnctype", "get_formEnctype", "set_formEnctype" },
            .{ "formMethod", "get_formMethod", "set_formMethod" },
            .{ "formNoValidate", "get_formNoValidate", "set_formNoValidate" },
            .{ "formTarget", "get_formTarget", "set_formTarget" },
            .{ "name", "get_name", "set_name" },
            .{ "type", "get_type", "set_type" },
            .{ "value", "get_value", "set_value" },
            .{ "willValidate", "get_willValidate", null },
            .{ "validity", "get_validity", null },
            .{ "validationMessage", "get_validationMessage", null },
            .{ "labels", "get_labels", null },
            .{ "popoverTargetElement", "get_popoverTargetElement", "set_popoverTargetElement" },
            .{ "popoverTargetAction", "get_popoverTargetAction", "set_popoverTargetAction" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "checkValidity", "call_checkValidity", 0 },
            .{ "reportValidity", "call_reportValidity", 0 },
            .{ "setCustomValidity", "call_setCustomValidity", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "checkValidity",
            "reportValidity",
            "setCustomValidity",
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
        pub const eager_properties = webidl.exposure.attributes("HTMLButtonElement", implemented, .{
            .{ "command", "get_command", "set_command" },
            .{ "commandForElement", "get_commandForElement", "set_commandForElement" },
            .{ "disabled", "get_disabled", "set_disabled" },
            .{ "form", "get_form", null },
            .{ "formAction", "get_formAction", "set_formAction" },
            .{ "formEnctype", "get_formEnctype", "set_formEnctype" },
            .{ "formMethod", "get_formMethod", "set_formMethod" },
            .{ "formNoValidate", "get_formNoValidate", "set_formNoValidate" },
            .{ "formTarget", "get_formTarget", "set_formTarget" },
            .{ "name", "get_name", "set_name" },
            .{ "type", "get_type", "set_type" },
            .{ "value", "get_value", "set_value" },
            .{ "willValidate", "get_willValidate", null },
            .{ "validity", "get_validity", null },
            .{ "validationMessage", "get_validationMessage", null },
            .{ "labels", "get_labels", null },
            .{ "popoverTargetElement", "get_popoverTargetElement", "set_popoverTargetElement" },
            .{ "popoverTargetAction", "get_popoverTargetAction", "set_popoverTargetAction" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("HTMLButtonElement", implemented, .{});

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
            _internal: ?*HTMLButtonElementImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_command = if (implemented.get_command) &get_command else null,
        .get_commandForElement = if (implemented.get_commandForElement) &get_commandForElement else null,
        .get_disabled = if (implemented.get_disabled) &get_disabled else null,
        .get_form = if (implemented.get_form) &get_form else null,
        .get_formAction = if (implemented.get_formAction) &get_formAction else null,
        .get_formEnctype = if (implemented.get_formEnctype) &get_formEnctype else null,
        .get_formMethod = if (implemented.get_formMethod) &get_formMethod else null,
        .get_formNoValidate = if (implemented.get_formNoValidate) &get_formNoValidate else null,
        .get_formTarget = if (implemented.get_formTarget) &get_formTarget else null,
        .get_labels = if (implemented.get_labels) &get_labels else null,
        .get_name = if (implemented.get_name) &get_name else null,
        .get_popoverTargetAction = if (implemented.get_popoverTargetAction) &get_popoverTargetAction else null,
        .get_popoverTargetElement = if (implemented.get_popoverTargetElement) &get_popoverTargetElement else null,
        .get_type = if (implemented.get_type) &get_type else null,
        .get_validationMessage = if (implemented.get_validationMessage) &get_validationMessage else null,
        .get_validity = if (implemented.get_validity) &get_validity else null,
        .get_value = if (implemented.get_value) &get_value else null,
        .get_willValidate = if (implemented.get_willValidate) &get_willValidate else null,

        .set_command = if (implemented.set_command) &set_command else null,
        .set_commandForElement = if (implemented.set_commandForElement) &set_commandForElement else null,
        .set_disabled = if (implemented.set_disabled) &set_disabled else null,
        .set_formAction = if (implemented.set_formAction) &set_formAction else null,
        .set_formEnctype = if (implemented.set_formEnctype) &set_formEnctype else null,
        .set_formMethod = if (implemented.set_formMethod) &set_formMethod else null,
        .set_formNoValidate = if (implemented.set_formNoValidate) &set_formNoValidate else null,
        .set_formTarget = if (implemented.set_formTarget) &set_formTarget else null,
        .set_name = if (implemented.set_name) &set_name else null,
        .set_popoverTargetAction = if (implemented.set_popoverTargetAction) &set_popoverTargetAction else null,
        .set_popoverTargetElement = if (implemented.set_popoverTargetElement) &set_popoverTargetElement else null,
        .set_type = if (implemented.set_type) &set_type else null,
        .set_value = if (implemented.set_value) &set_value else null,

        .call_checkValidity = if (implemented.call_checkValidity) &call_checkValidity else null,
        .call_reportValidity = if (implemented.call_reportValidity) &call_reportValidity else null,
        .call_setCustomValidity = if (implemented.call_setCustomValidity) &call_setCustomValidity else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("HTMLButtonElement has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(HTMLButtonElementImpl, "init") and @hasDecl(HTMLButtonElementImpl, "initOwn")) @compileError("HTMLButtonElementImpl defines both init and initOwn");
        if (comptime @hasDecl(HTMLButtonElementImpl, "init")) return HTMLButtonElementImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(HTMLButtonElementImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try HTMLButtonElementImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(HTMLButtonElementImpl, "init")) return false;
        if (comptime @hasDecl(HTMLButtonElementImpl, "construction_args")) {
            inline for (HTMLButtonElementImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(HTMLButtonElementImpl, "deinit") and @hasDecl(HTMLButtonElementImpl, "deinitOwn")) @compileError("HTMLButtonElementImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(HTMLButtonElementImpl, "deinit")) return HTMLButtonElementImpl.deinit(instance);
        if (comptime @hasDecl(HTMLButtonElementImpl, "deinitOwn")) HTMLButtonElementImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "HTMLButtonElement")) {
            if (comptime @hasDecl(impls.HTMLButtonElement, "installHooks")) impls.HTMLButtonElement.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("HTMLButtonElementImpl declares no call_constructor: HTMLButtonElement's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(HTMLButtonElementImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try HTMLButtonElementImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try HTMLButtonElementImpl.call_constructor(ctx);
        }
    }

    const reflection = @import("dom").reflection;

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn get_command(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_command) @compileError("HTMLButtonElementImpl declares no get_command: HTMLButtonElement.command is not implemented");
        return try HTMLButtonElementImpl.get_command(instance);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn set_command(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLButtonElementImpl, "set_command")) return try HTMLButtonElementImpl.set_command(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "command" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="commandfor"]
    pub fn get_commandForElement(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_commandForElement) @compileError("HTMLButtonElementImpl declares no get_commandForElement: HTMLButtonElement.commandForElement is not implemented");
        return try HTMLButtonElementImpl.get_commandForElement(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="commandfor"]
    pub fn set_commandForElement(instance: *runtime.Instance, value: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.set_commandForElement) @compileError("HTMLButtonElementImpl declares no set_commandForElement: HTMLButtonElement.commandForElement is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLButtonElementImpl.set_commandForElement(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_disabled(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLButtonElementImpl, "get_disabled")) return try HTMLButtonElementImpl.get_disabled(instance);
        return try reflection.get(bool, instance, .{ .name = "disabled" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_disabled(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLButtonElementImpl, "set_disabled")) return try HTMLButtonElementImpl.set_disabled(instance, value);
        try reflection.set(bool, instance, .{ .name = "disabled" }, value);
    }

    pub fn get_form(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_form) @compileError("HTMLButtonElementImpl declares no get_form: HTMLButtonElement.form is not implemented");
        return try HTMLButtonElementImpl.get_form(instance);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn get_formAction(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_formAction) @compileError("HTMLButtonElementImpl declares no get_formAction: HTMLButtonElement.formAction is not implemented");
        return try HTMLButtonElementImpl.get_formAction(instance);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn set_formAction(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLButtonElementImpl, "set_formAction")) return try HTMLButtonElementImpl.set_formAction(instance, value);
        try reflection.set(runtime.USVString, instance, .{ .name = "formaction" }, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_formEnctype(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_formEnctype) @compileError("HTMLButtonElementImpl declares no get_formEnctype: HTMLButtonElement.formEnctype is not implemented");
        return try HTMLButtonElementImpl.get_formEnctype(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_formEnctype(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_formEnctype) @compileError("HTMLButtonElementImpl declares no set_formEnctype: HTMLButtonElement.formEnctype is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLButtonElementImpl.set_formEnctype(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_formMethod(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_formMethod) @compileError("HTMLButtonElementImpl declares no get_formMethod: HTMLButtonElement.formMethod is not implemented");
        return try HTMLButtonElementImpl.get_formMethod(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_formMethod(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_formMethod) @compileError("HTMLButtonElementImpl declares no set_formMethod: HTMLButtonElement.formMethod is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLButtonElementImpl.set_formMethod(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_formNoValidate(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLButtonElementImpl, "get_formNoValidate")) return try HTMLButtonElementImpl.get_formNoValidate(instance);
        return try reflection.get(bool, instance, .{ .name = "formnovalidate" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_formNoValidate(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLButtonElementImpl, "set_formNoValidate")) return try HTMLButtonElementImpl.set_formNoValidate(instance, value);
        try reflection.set(bool, instance, .{ .name = "formnovalidate" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_formTarget(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLButtonElementImpl, "get_formTarget")) return try HTMLButtonElementImpl.get_formTarget(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "formtarget" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_formTarget(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLButtonElementImpl, "set_formTarget")) return try HTMLButtonElementImpl.set_formTarget(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "formtarget" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_name(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLButtonElementImpl, "get_name")) return try HTMLButtonElementImpl.get_name(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "name" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_name(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLButtonElementImpl, "set_name")) return try HTMLButtonElementImpl.set_name(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "name" }, value);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn get_type(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_type) @compileError("HTMLButtonElementImpl declares no get_type: HTMLButtonElement.type is not implemented");
        return try HTMLButtonElementImpl.get_type(instance);
    }

    /// Extended attributes: [CEReactions], [ReflectSetter]
    pub fn set_type(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLButtonElementImpl, "set_type")) return try HTMLButtonElementImpl.set_type(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "type" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_value(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLButtonElementImpl, "get_value")) return try HTMLButtonElementImpl.get_value(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "value" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_value(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLButtonElementImpl, "set_value")) return try HTMLButtonElementImpl.set_value(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "value" }, value);
    }

    pub fn get_willValidate(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_willValidate) @compileError("HTMLButtonElementImpl declares no get_willValidate: HTMLButtonElement.willValidate is not implemented");
        return try HTMLButtonElementImpl.get_willValidate(instance);
    }

    pub fn get_validity(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_validity) @compileError("HTMLButtonElementImpl declares no get_validity: HTMLButtonElement.validity is not implemented");
        return try HTMLButtonElementImpl.get_validity(instance);
    }

    pub fn get_validationMessage(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_validationMessage) @compileError("HTMLButtonElementImpl declares no get_validationMessage: HTMLButtonElement.validationMessage is not implemented");
        return try HTMLButtonElementImpl.get_validationMessage(instance);
    }

    pub fn get_labels(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_labels) @compileError("HTMLButtonElementImpl declares no get_labels: HTMLButtonElement.labels is not implemented");
        return try HTMLButtonElementImpl.get_labels(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="popovertarget"]
    pub const get_popoverTargetElement = mixins.PopoverTargetAttributes.get_popoverTargetElement;
    pub const set_popoverTargetElement = mixins.PopoverTargetAttributes.set_popoverTargetElement;

    /// Extended attributes: [CEReactions]
    pub const get_popoverTargetAction = mixins.PopoverTargetAttributes.get_popoverTargetAction;
    pub const set_popoverTargetAction = mixins.PopoverTargetAttributes.set_popoverTargetAction;

    pub fn call_setCustomValidity(instance: *runtime.Instance, @"error": runtime.DOMString) anyerror!void {
        if (comptime !implemented.call_setCustomValidity) @compileError("HTMLButtonElementImpl declares no call_setCustomValidity: HTMLButtonElement.setCustomValidity is not implemented");

        return try HTMLButtonElementImpl.call_setCustomValidity(instance, @"error");
    }

    pub fn call_reportValidity(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.call_reportValidity) @compileError("HTMLButtonElementImpl declares no call_reportValidity: HTMLButtonElement.reportValidity is not implemented");
        return try HTMLButtonElementImpl.call_reportValidity(instance);
    }

    pub fn call_checkValidity(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.call_checkValidity) @compileError("HTMLButtonElementImpl declares no call_checkValidity: HTMLButtonElement.checkValidity is not implemented");
        return try HTMLButtonElementImpl.call_checkValidity(instance);
    }

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "set_commandForElement", 0, "Element" },
        .{ "set_popoverTargetElement", 0, "Element" },
    };

    /// HTML [CEReactions]: the functions that run a custom element reactions
    /// bracket - the binding dispatches each in a catch scope, where
    /// engine.withPendingExceptionSetAside sets aside what the member leaves
    /// pending.
    pub const ce_reactions = .{
        "set_command",
        "set_commandForElement",
        "set_disabled",
        "set_formAction",
        "set_formEnctype",
        "set_formMethod",
        "set_formNoValidate",
        "set_formTarget",
        "set_name",
        "set_type",
        "set_value",
        "set_popoverTargetElement",
        "set_popoverTargetAction",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_command = @hasDecl(HTMLButtonElementImpl, "get_command"),
        .set_command = true,
        .get_commandForElement = @hasDecl(HTMLButtonElementImpl, "get_commandForElement"),
        .set_commandForElement = @hasDecl(HTMLButtonElementImpl, "set_commandForElement"),
        .get_disabled = true,
        .set_disabled = true,
        .get_form = @hasDecl(HTMLButtonElementImpl, "get_form"),
        .get_formAction = @hasDecl(HTMLButtonElementImpl, "get_formAction"),
        .set_formAction = true,
        .get_formEnctype = @hasDecl(HTMLButtonElementImpl, "get_formEnctype"),
        .set_formEnctype = @hasDecl(HTMLButtonElementImpl, "set_formEnctype"),
        .get_formMethod = @hasDecl(HTMLButtonElementImpl, "get_formMethod"),
        .set_formMethod = @hasDecl(HTMLButtonElementImpl, "set_formMethod"),
        .get_formNoValidate = true,
        .set_formNoValidate = true,
        .get_formTarget = true,
        .set_formTarget = true,
        .get_name = true,
        .set_name = true,
        .get_type = @hasDecl(HTMLButtonElementImpl, "get_type"),
        .set_type = true,
        .get_value = true,
        .set_value = true,
        .get_willValidate = @hasDecl(HTMLButtonElementImpl, "get_willValidate"),
        .get_validity = @hasDecl(HTMLButtonElementImpl, "get_validity"),
        .get_validationMessage = @hasDecl(HTMLButtonElementImpl, "get_validationMessage"),
        .get_labels = @hasDecl(HTMLButtonElementImpl, "get_labels"),
        .get_popoverTargetElement = mixins.PopoverTargetAttributes.implemented.get_popoverTargetElement,
        .set_popoverTargetElement = mixins.PopoverTargetAttributes.implemented.set_popoverTargetElement,
        .get_popoverTargetAction = mixins.PopoverTargetAttributes.implemented.get_popoverTargetAction,
        .set_popoverTargetAction = mixins.PopoverTargetAttributes.implemented.set_popoverTargetAction,
        .call_setCustomValidity = @hasDecl(HTMLButtonElementImpl, "call_setCustomValidity"),
        .call_reportValidity = @hasDecl(HTMLButtonElementImpl, "call_reportValidity"),
        .call_checkValidity = @hasDecl(HTMLButtonElementImpl, "call_checkValidity"),
        .call_constructor = @hasDecl(HTMLButtonElementImpl, "call_constructor"),
    };
};
