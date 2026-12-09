//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const HTMLTableCellElementImpl = @import("impls").HTMLTableCellElement;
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

pub const HTMLTableCellElement = struct {
    pub const Meta = struct {
        pub const name = "HTMLTableCellElement";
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
        pub const properties = webidl.exposure.attributes("HTMLTableCellElement", implemented, .{
            .{ "colSpan", "get_colSpan", "set_colSpan" },
            .{ "rowSpan", "get_rowSpan", "set_rowSpan" },
            .{ "headers", "get_headers", "set_headers" },
            .{ "cellIndex", "get_cellIndex", null },
            .{ "scope", "get_scope", "set_scope" },
            .{ "abbr", "get_abbr", "set_abbr" },
            .{ "align", "get_align", "set_align" },
            .{ "axis", "get_axis", "set_axis" },
            .{ "height", "get_height", "set_height" },
            .{ "width", "get_width", "set_width" },
            .{ "ch", "get_ch", "set_ch" },
            .{ "chOff", "get_chOff", "set_chOff" },
            .{ "noWrap", "get_noWrap", "set_noWrap" },
            .{ "vAlign", "get_vAlign", "set_vAlign" },
            .{ "bgColor", "get_bgColor", "set_bgColor" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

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
        pub const eager_properties = webidl.exposure.attributes("HTMLTableCellElement", implemented, .{
            .{ "colSpan", "get_colSpan", "set_colSpan" },
            .{ "rowSpan", "get_rowSpan", "set_rowSpan" },
            .{ "headers", "get_headers", "set_headers" },
            .{ "cellIndex", "get_cellIndex", null },
            .{ "scope", "get_scope", "set_scope" },
            .{ "abbr", "get_abbr", "set_abbr" },
            .{ "align", "get_align", "set_align" },
            .{ "axis", "get_axis", "set_axis" },
            .{ "height", "get_height", "set_height" },
            .{ "width", "get_width", "set_width" },
            .{ "ch", "get_ch", "set_ch" },
            .{ "chOff", "get_chOff", "set_chOff" },
            .{ "noWrap", "get_noWrap", "set_noWrap" },
            .{ "vAlign", "get_vAlign", "set_vAlign" },
            .{ "bgColor", "get_bgColor", "set_bgColor" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("HTMLTableCellElement", implemented, .{});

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
            _internal: ?*HTMLTableCellElementImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_abbr = if (implemented.get_abbr) &get_abbr else null,
        .get_align = if (implemented.get_align) &get_align else null,
        .get_axis = if (implemented.get_axis) &get_axis else null,
        .get_bgColor = if (implemented.get_bgColor) &get_bgColor else null,
        .get_cellIndex = if (implemented.get_cellIndex) &get_cellIndex else null,
        .get_ch = if (implemented.get_ch) &get_ch else null,
        .get_chOff = if (implemented.get_chOff) &get_chOff else null,
        .get_colSpan = if (implemented.get_colSpan) &get_colSpan else null,
        .get_headers = if (implemented.get_headers) &get_headers else null,
        .get_height = if (implemented.get_height) &get_height else null,
        .get_noWrap = if (implemented.get_noWrap) &get_noWrap else null,
        .get_rowSpan = if (implemented.get_rowSpan) &get_rowSpan else null,
        .get_scope = if (implemented.get_scope) &get_scope else null,
        .get_vAlign = if (implemented.get_vAlign) &get_vAlign else null,
        .get_width = if (implemented.get_width) &get_width else null,

        .set_abbr = if (implemented.set_abbr) &set_abbr else null,
        .set_align = if (implemented.set_align) &set_align else null,
        .set_axis = if (implemented.set_axis) &set_axis else null,
        .set_bgColor = if (implemented.set_bgColor) &set_bgColor else null,
        .set_ch = if (implemented.set_ch) &set_ch else null,
        .set_chOff = if (implemented.set_chOff) &set_chOff else null,
        .set_colSpan = if (implemented.set_colSpan) &set_colSpan else null,
        .set_headers = if (implemented.set_headers) &set_headers else null,
        .set_height = if (implemented.set_height) &set_height else null,
        .set_noWrap = if (implemented.set_noWrap) &set_noWrap else null,
        .set_rowSpan = if (implemented.set_rowSpan) &set_rowSpan else null,
        .set_scope = if (implemented.set_scope) &set_scope else null,
        .set_vAlign = if (implemented.set_vAlign) &set_vAlign else null,
        .set_width = if (implemented.set_width) &set_width else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("HTMLTableCellElement has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(HTMLTableCellElementImpl, "init") and @hasDecl(HTMLTableCellElementImpl, "initOwn")) @compileError("HTMLTableCellElementImpl defines both init and initOwn");
        if (comptime @hasDecl(HTMLTableCellElementImpl, "init")) return HTMLTableCellElementImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(HTMLTableCellElementImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try HTMLTableCellElementImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(HTMLTableCellElementImpl, "init")) return false;
        if (comptime @hasDecl(HTMLTableCellElementImpl, "construction_args")) {
            inline for (HTMLTableCellElementImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(HTMLTableCellElementImpl, "deinit") and @hasDecl(HTMLTableCellElementImpl, "deinitOwn")) @compileError("HTMLTableCellElementImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(HTMLTableCellElementImpl, "deinit")) return HTMLTableCellElementImpl.deinit(instance);
        if (comptime @hasDecl(HTMLTableCellElementImpl, "deinitOwn")) HTMLTableCellElementImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "HTMLTableCellElement")) {
            if (comptime @hasDecl(impls.HTMLTableCellElement, "installHooks")) impls.HTMLTableCellElement.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("HTMLTableCellElementImpl declares no call_constructor: HTMLTableCellElement's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(HTMLTableCellElementImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try HTMLTableCellElementImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try HTMLTableCellElementImpl.call_constructor(ctx);
        }
    }

    const reflection = @import("dom").reflection;

    /// Extended attributes: [CEReactions], [Reflect], [ReflectDefault=1], [ReflectRange=(1,1000)]
    pub fn get_colSpan(instance: *runtime.Instance) anyerror!u32 {
        if (comptime @hasDecl(HTMLTableCellElementImpl, "get_colSpan")) return try HTMLTableCellElementImpl.get_colSpan(instance);
        return try reflection.get(u32, instance, .{ .name = "colspan", .default = 1, .range = .{ 1, 1000 } });
    }

    /// Extended attributes: [CEReactions], [Reflect], [ReflectDefault=1], [ReflectRange=(1,1000)]
    pub fn set_colSpan(instance: *runtime.Instance, value: u32) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTableCellElementImpl, "set_colSpan")) return try HTMLTableCellElementImpl.set_colSpan(instance, value);
        try reflection.set(u32, instance, .{ .name = "colspan", .default = 1, .range = .{ 1, 1000 } }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect], [ReflectDefault=1], [ReflectRange=(0,65534)]
    pub fn get_rowSpan(instance: *runtime.Instance) anyerror!u32 {
        if (comptime @hasDecl(HTMLTableCellElementImpl, "get_rowSpan")) return try HTMLTableCellElementImpl.get_rowSpan(instance);
        return try reflection.get(u32, instance, .{ .name = "rowspan", .default = 1, .range = .{ 0, 65534 } });
    }

    /// Extended attributes: [CEReactions], [Reflect], [ReflectDefault=1], [ReflectRange=(0,65534)]
    pub fn set_rowSpan(instance: *runtime.Instance, value: u32) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTableCellElementImpl, "set_rowSpan")) return try HTMLTableCellElementImpl.set_rowSpan(instance, value);
        try reflection.set(u32, instance, .{ .name = "rowspan", .default = 1, .range = .{ 0, 65534 } }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_headers(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLTableCellElementImpl, "get_headers")) return try HTMLTableCellElementImpl.get_headers(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "headers" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_headers(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTableCellElementImpl, "set_headers")) return try HTMLTableCellElementImpl.set_headers(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "headers" }, value);
    }

    pub fn get_cellIndex(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_cellIndex) @compileError("HTMLTableCellElementImpl declares no get_cellIndex: HTMLTableCellElement.cellIndex is not implemented");
        return try HTMLTableCellElementImpl.get_cellIndex(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_scope(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_scope) @compileError("HTMLTableCellElementImpl declares no get_scope: HTMLTableCellElement.scope is not implemented");
        return try HTMLTableCellElementImpl.get_scope(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_scope(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_scope) @compileError("HTMLTableCellElementImpl declares no set_scope: HTMLTableCellElement.scope is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLTableCellElementImpl.set_scope(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_abbr(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLTableCellElementImpl, "get_abbr")) return try HTMLTableCellElementImpl.get_abbr(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "abbr" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_abbr(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTableCellElementImpl, "set_abbr")) return try HTMLTableCellElementImpl.set_abbr(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "abbr" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_align(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLTableCellElementImpl, "get_align")) return try HTMLTableCellElementImpl.get_align(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "align" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_align(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTableCellElementImpl, "set_align")) return try HTMLTableCellElementImpl.set_align(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "align" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_axis(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLTableCellElementImpl, "get_axis")) return try HTMLTableCellElementImpl.get_axis(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "axis" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_axis(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTableCellElementImpl, "set_axis")) return try HTMLTableCellElementImpl.set_axis(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "axis" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_height(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLTableCellElementImpl, "get_height")) return try HTMLTableCellElementImpl.get_height(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "height" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_height(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTableCellElementImpl, "set_height")) return try HTMLTableCellElementImpl.set_height(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "height" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_width(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLTableCellElementImpl, "get_width")) return try HTMLTableCellElementImpl.get_width(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "width" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_width(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTableCellElementImpl, "set_width")) return try HTMLTableCellElementImpl.set_width(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "width" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="char"]
    pub fn get_ch(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLTableCellElementImpl, "get_ch")) return try HTMLTableCellElementImpl.get_ch(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "char" });
    }

    /// Extended attributes: [CEReactions], [Reflect="char"]
    pub fn set_ch(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTableCellElementImpl, "set_ch")) return try HTMLTableCellElementImpl.set_ch(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "char" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="charoff"]
    pub fn get_chOff(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLTableCellElementImpl, "get_chOff")) return try HTMLTableCellElementImpl.get_chOff(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "charoff" });
    }

    /// Extended attributes: [CEReactions], [Reflect="charoff"]
    pub fn set_chOff(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTableCellElementImpl, "set_chOff")) return try HTMLTableCellElementImpl.set_chOff(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "charoff" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_noWrap(instance: *runtime.Instance) anyerror!bool {
        if (comptime @hasDecl(HTMLTableCellElementImpl, "get_noWrap")) return try HTMLTableCellElementImpl.get_noWrap(instance);
        return try reflection.get(bool, instance, .{ .name = "nowrap" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_noWrap(instance: *runtime.Instance, value: bool) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTableCellElementImpl, "set_noWrap")) return try HTMLTableCellElementImpl.set_noWrap(instance, value);
        try reflection.set(bool, instance, .{ .name = "nowrap" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_vAlign(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLTableCellElementImpl, "get_vAlign")) return try HTMLTableCellElementImpl.get_vAlign(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "valign" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_vAlign(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTableCellElementImpl, "set_vAlign")) return try HTMLTableCellElementImpl.set_vAlign(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "valign" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect], [LegacyNullToEmptyString]
    pub fn get_bgColor(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLTableCellElementImpl, "get_bgColor")) return try HTMLTableCellElementImpl.get_bgColor(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "bgcolor" });
    }

    /// Extended attributes: [CEReactions], [Reflect], [LegacyNullToEmptyString]
    pub fn set_bgColor(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTableCellElementImpl, "set_bgColor")) return try HTMLTableCellElementImpl.set_bgColor(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "bgcolor" }, value);
    }

    /// WebIDL [LegacyNullToEmptyString]: the values null converts to "" for
    /// (bit i = argument i; an attribute setter's value is bit 0).
    pub const legacy_null_to_empty = .{
        .{ "set_bgColor", 0b1 },
    };

    /// HTML [CEReactions]: the functions that run a custom element reactions
    /// bracket - the binding dispatches each in a catch scope, where
    /// engine.withPendingExceptionSetAside sets aside what the member leaves
    /// pending.
    pub const ce_reactions = .{
        "set_colSpan",
        "set_rowSpan",
        "set_headers",
        "set_scope",
        "set_abbr",
        "set_align",
        "set_axis",
        "set_height",
        "set_width",
        "set_ch",
        "set_chOff",
        "set_noWrap",
        "set_vAlign",
        "set_bgColor",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_colSpan = true,
        .set_colSpan = true,
        .get_rowSpan = true,
        .set_rowSpan = true,
        .get_headers = true,
        .set_headers = true,
        .get_cellIndex = @hasDecl(HTMLTableCellElementImpl, "get_cellIndex"),
        .get_scope = @hasDecl(HTMLTableCellElementImpl, "get_scope"),
        .set_scope = @hasDecl(HTMLTableCellElementImpl, "set_scope"),
        .get_abbr = true,
        .set_abbr = true,
        .get_align = true,
        .set_align = true,
        .get_axis = true,
        .set_axis = true,
        .get_height = true,
        .set_height = true,
        .get_width = true,
        .set_width = true,
        .get_ch = true,
        .set_ch = true,
        .get_chOff = true,
        .set_chOff = true,
        .get_noWrap = true,
        .set_noWrap = true,
        .get_vAlign = true,
        .set_vAlign = true,
        .get_bgColor = true,
        .set_bgColor = true,
        .call_constructor = @hasDecl(HTMLTableCellElementImpl, "call_constructor"),
    };
};
