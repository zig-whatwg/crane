//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const ElementInternalsImpl = @import("impls").ElementInternals;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const ARIAMixin = @import("mixins").ARIAMixin;
const Element = @import("interfaces").Element;
const HTMLElement = @import("interfaces").HTMLElement;
const HTMLFormElement = @import("interfaces").HTMLFormElement;
const ShadowRoot = @import("interfaces").ShadowRoot;
const FileOrUSVStringOrFormData = @import("typedefs").FileOrUSVStringOrFormData;
const ValidityStateFlags = @import("dictionaries").ValidityStateFlags;
const NodeList = @import("interfaces").NodeList;
const ValidityState = @import("interfaces").ValidityState;
const CustomStateSet = @import("interfaces").CustomStateSet;
const DOMString = @import("typedefs").DOMString;

pub const ElementInternals = struct {
    pub const Meta = struct {
        pub const name = "ElementInternals";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{
            ARIAMixin,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("ElementInternals", implemented, .{
            .{ "shadowRoot", "get_shadowRoot", null },
            .{ "form", "get_form", null },
            .{ "willValidate", "get_willValidate", null },
            .{ "validity", "get_validity", null },
            .{ "validationMessage", "get_validationMessage", null },
            .{ "labels", "get_labels", null },
            .{ "states", "get_states", null },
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
            "states",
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

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "setFormValue", "call_setFormValue", 1 },
            .{ "setValidity", "call_setValidity", 0 },
            .{ "checkValidity", "call_checkValidity", 0 },
            .{ "reportValidity", "call_reportValidity", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "setFormValue",
            "setValidity",
            "checkValidity",
            "reportValidity",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("ElementInternals", implemented, .{
            .{ "shadowRoot", "get_shadowRoot", null },
            .{ "form", "get_form", null },
            .{ "willValidate", "get_willValidate", null },
            .{ "validity", "get_validity", null },
            .{ "validationMessage", "get_validationMessage", null },
            .{ "labels", "get_labels", null },
            .{ "states", "get_states", null },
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
        pub const lazy_properties = webidl.exposure.attributes("ElementInternals", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            role: ?runtime.DOMString = null,
            ariaAtomic: ?runtime.DOMString = null,
            ariaAutoComplete: ?runtime.DOMString = null,
            ariaBrailleLabel: ?runtime.DOMString = null,
            ariaBrailleRoleDescription: ?runtime.DOMString = null,
            ariaBusy: ?runtime.DOMString = null,
            ariaChecked: ?runtime.DOMString = null,
            ariaColCount: ?runtime.DOMString = null,
            ariaColIndex: ?runtime.DOMString = null,
            ariaColIndexText: ?runtime.DOMString = null,
            ariaColSpan: ?runtime.DOMString = null,
            ariaCurrent: ?runtime.DOMString = null,
            ariaDescription: ?runtime.DOMString = null,
            ariaDisabled: ?runtime.DOMString = null,
            ariaExpanded: ?runtime.DOMString = null,
            ariaHasPopup: ?runtime.DOMString = null,
            ariaHidden: ?runtime.DOMString = null,
            ariaInvalid: ?runtime.DOMString = null,
            ariaKeyShortcuts: ?runtime.DOMString = null,
            ariaLabel: ?runtime.DOMString = null,
            ariaLevel: ?runtime.DOMString = null,
            ariaLive: ?runtime.DOMString = null,
            ariaModal: ?runtime.DOMString = null,
            ariaMultiLine: ?runtime.DOMString = null,
            ariaMultiSelectable: ?runtime.DOMString = null,
            ariaOrientation: ?runtime.DOMString = null,
            ariaPlaceholder: ?runtime.DOMString = null,
            ariaPosInSet: ?runtime.DOMString = null,
            ariaPressed: ?runtime.DOMString = null,
            ariaReadOnly: ?runtime.DOMString = null,
            ariaRelevant: ?runtime.DOMString = null,
            ariaRequired: ?runtime.DOMString = null,
            ariaRoleDescription: ?runtime.DOMString = null,
            ariaRowCount: ?runtime.DOMString = null,
            ariaRowIndex: ?runtime.DOMString = null,
            ariaRowIndexText: ?runtime.DOMString = null,
            ariaRowSpan: ?runtime.DOMString = null,
            ariaSelected: ?runtime.DOMString = null,
            ariaSetSize: ?runtime.DOMString = null,
            ariaSort: ?runtime.DOMString = null,
            ariaValueMax: ?runtime.DOMString = null,
            ariaValueMin: ?runtime.DOMString = null,
            ariaValueNow: ?runtime.DOMString = null,
            ariaValueText: ?runtime.DOMString = null,
            cached_states: ?*runtime.Instance = null,
            _internal: ?*ElementInternalsImpl.InternalState = null,
        },
    );

    const delegates = .{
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
        .get_form = if (implemented.get_form) &get_form else null,
        .get_labels = if (implemented.get_labels) &get_labels else null,
        .get_role = if (implemented.get_role) &get_role else null,
        .get_shadowRoot = if (implemented.get_shadowRoot) &get_shadowRoot else null,
        .get_states = if (implemented.get_states) &get_states else null,
        .get_validationMessage = if (implemented.get_validationMessage) &get_validationMessage else null,
        .get_validity = if (implemented.get_validity) &get_validity else null,
        .get_willValidate = if (implemented.get_willValidate) &get_willValidate else null,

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
        .set_role = if (implemented.set_role) &set_role else null,

        .call_checkValidity = if (implemented.call_checkValidity) &call_checkValidity else null,
        .call_reportValidity = if (implemented.call_reportValidity) &call_reportValidity else null,
        .call_setFormValue = if (implemented.call_setFormValue) &call_setFormValue else null,
        .call_setValidity = if (implemented.call_setValidity) &call_setValidity else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("ElementInternals has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(ElementInternalsImpl, "init") and @hasDecl(ElementInternalsImpl, "initOwn")) @compileError("ElementInternalsImpl defines both init and initOwn");
        if (comptime @hasDecl(ElementInternalsImpl, "init")) return ElementInternalsImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(ElementInternalsImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try ElementInternalsImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(ElementInternalsImpl, "init")) return false;
        if (comptime @hasDecl(ElementInternalsImpl, "construction_args")) {
            inline for (ElementInternalsImpl.construction_args) |arg| {
                if (comptime std.mem.eql(u8, arg, name)) return true;
            }
        }
        return false;
    }

    /// The vtable's destructor: the destruction chain.
    pub fn deinit(instance: *runtime.Instance) void {
        deinitChain(instance);
    }

    /// The destruction chain: the impl's own part (`deinitOwn`), then the
    /// parent interface's - construction in reverse. An impl that still
    /// defines `deinit` chains by hand.
    pub inline fn deinitChain(instance: *runtime.Instance) void {
        if (comptime @hasDecl(ElementInternalsImpl, "deinit") and @hasDecl(ElementInternalsImpl, "deinitOwn")) @compileError("ElementInternalsImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(ElementInternalsImpl, "deinit")) return ElementInternalsImpl.deinit(instance);
        if (comptime @hasDecl(ElementInternalsImpl, "deinitOwn")) ElementInternalsImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "ElementInternals")) {
            if (comptime @hasDecl(impls.ElementInternals, "installHooks")) impls.ElementInternals.installHooks();
        }
    }

    pub fn get_shadowRoot(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_shadowRoot) @compileError("ElementInternalsImpl declares no get_shadowRoot: ElementInternals.shadowRoot is not implemented");
        return try ElementInternalsImpl.get_shadowRoot(instance);
    }

    pub fn get_form(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_form) @compileError("ElementInternalsImpl declares no get_form: ElementInternals.form is not implemented");
        return try ElementInternalsImpl.get_form(instance);
    }

    pub fn get_willValidate(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_willValidate) @compileError("ElementInternalsImpl declares no get_willValidate: ElementInternals.willValidate is not implemented");
        return try ElementInternalsImpl.get_willValidate(instance);
    }

    pub fn get_validity(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_validity) @compileError("ElementInternalsImpl declares no get_validity: ElementInternals.validity is not implemented");
        return try ElementInternalsImpl.get_validity(instance);
    }

    pub fn get_validationMessage(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_validationMessage) @compileError("ElementInternalsImpl declares no get_validationMessage: ElementInternals.validationMessage is not implemented");
        return try ElementInternalsImpl.get_validationMessage(instance);
    }

    pub fn get_labels(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_labels) @compileError("ElementInternalsImpl declares no get_labels: ElementInternals.labels is not implemented");
        return try ElementInternalsImpl.get_labels(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_states(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_states) @compileError("ElementInternalsImpl declares no get_states: ElementInternals.states is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_states) |cached| {
            return cached;
        }
        const value = try ElementInternalsImpl.get_states(instance);
        try @import("dom").same_object_cache.made(instance, value, "states", .impl_keeps);
        state.own.cached_states = value;
        return value;
    }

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

    pub fn call_checkValidity(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.call_checkValidity) @compileError("ElementInternalsImpl declares no call_checkValidity: ElementInternals.checkValidity is not implemented");
        return try ElementInternalsImpl.call_checkValidity(instance);
    }

    pub fn call_setValidity(instance: *runtime.Instance, flags: webidl.Opt(ValidityStateFlags), message: webidl.Opt(runtime.DOMString), anchor: webidl.Opt(*runtime.Instance)) anyerror!void {
        if (comptime !implemented.call_setValidity) @compileError("ElementInternalsImpl declares no call_setValidity: ElementInternals.setValidity is not implemented");

        return try ElementInternalsImpl.call_setValidity(instance, flags, message, anchor);
    }

    pub fn call_reportValidity(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.call_reportValidity) @compileError("ElementInternalsImpl declares no call_reportValidity: ElementInternals.reportValidity is not implemented");
        return try ElementInternalsImpl.call_reportValidity(instance);
    }

    pub fn call_setFormValue(instance: *runtime.Instance, value: ?FileOrUSVStringOrFormData, state: webidl.Opt(?FileOrUSVStringOrFormData)) anyerror!void {
        if (comptime !implemented.call_setFormValue) @compileError("ElementInternalsImpl declares no call_setFormValue: ElementInternals.setFormValue is not implemented");

        return try ElementInternalsImpl.call_setFormValue(instance, value, state);
    }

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
        .{ "call_setValidity", 2, "HTMLElement" },
    };

    /// HTML [CEReactions]: the functions that run a custom element reactions
    /// bracket - the binding dispatches each in a catch scope, where
    /// engine.withPendingExceptionSetAside sets aside what the member leaves
    /// pending.
    pub const ce_reactions = .{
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
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_shadowRoot = @hasDecl(ElementInternalsImpl, "get_shadowRoot"),
        .get_form = @hasDecl(ElementInternalsImpl, "get_form"),
        .get_willValidate = @hasDecl(ElementInternalsImpl, "get_willValidate"),
        .get_validity = @hasDecl(ElementInternalsImpl, "get_validity"),
        .get_validationMessage = @hasDecl(ElementInternalsImpl, "get_validationMessage"),
        .get_labels = @hasDecl(ElementInternalsImpl, "get_labels"),
        .get_states = @hasDecl(ElementInternalsImpl, "get_states"),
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
        .call_checkValidity = @hasDecl(ElementInternalsImpl, "call_checkValidity"),
        .call_setValidity = @hasDecl(ElementInternalsImpl, "call_setValidity"),
        .call_reportValidity = @hasDecl(ElementInternalsImpl, "call_reportValidity"),
        .call_setFormValue = @hasDecl(ElementInternalsImpl, "call_setFormValue"),
    };
};
