//! Generated from: wai-aria.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const ARIAMixinImpl = @import("impls").ARIAMixin;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Element = @import("interfaces").Element;
const DOMString = @import("typedefs").DOMString;

pub const ARIAMixin = struct {
    pub const Meta = struct {
        pub const name = "ARIAMixin";
        pub const is_mixin = true;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("ARIAMixin", implemented, .{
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

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("ARIAMixin", implemented, .{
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
        pub const lazy_properties = webidl.exposure.attributes("ARIAMixin", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*ARIAMixinImpl.InternalState = null,
        },
    );

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "ARIAMixin")) {
            if (comptime @hasDecl(impls.ARIAMixin, "installHooks")) impls.ARIAMixin.installHooks();
        }
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_role(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_role) @compileError("ARIAMixinImpl declares no get_role: ARIAMixin.role is not implemented");
        return try ARIAMixinImpl.get_role(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_role(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_role) @compileError("ARIAMixinImpl declares no set_role: ARIAMixin.role is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_role(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-activedescendant"]
    pub fn get_ariaActiveDescendantElement(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_ariaActiveDescendantElement) @compileError("ARIAMixinImpl declares no get_ariaActiveDescendantElement: ARIAMixin.ariaActiveDescendantElement is not implemented");
        return try ARIAMixinImpl.get_ariaActiveDescendantElement(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-activedescendant"]
    pub fn set_ariaActiveDescendantElement(instance: *runtime.Instance, value: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.set_ariaActiveDescendantElement) @compileError("ARIAMixinImpl declares no set_ariaActiveDescendantElement: ARIAMixin.ariaActiveDescendantElement is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaActiveDescendantElement(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-atomic"]
    pub fn get_ariaAtomic(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaAtomic) @compileError("ARIAMixinImpl declares no get_ariaAtomic: ARIAMixin.ariaAtomic is not implemented");
        return try ARIAMixinImpl.get_ariaAtomic(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-atomic"]
    pub fn set_ariaAtomic(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaAtomic) @compileError("ARIAMixinImpl declares no set_ariaAtomic: ARIAMixin.ariaAtomic is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaAtomic(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-autocomplete"]
    pub fn get_ariaAutoComplete(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaAutoComplete) @compileError("ARIAMixinImpl declares no get_ariaAutoComplete: ARIAMixin.ariaAutoComplete is not implemented");
        return try ARIAMixinImpl.get_ariaAutoComplete(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-autocomplete"]
    pub fn set_ariaAutoComplete(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaAutoComplete) @compileError("ARIAMixinImpl declares no set_ariaAutoComplete: ARIAMixin.ariaAutoComplete is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaAutoComplete(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-braillelabel"]
    pub fn get_ariaBrailleLabel(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaBrailleLabel) @compileError("ARIAMixinImpl declares no get_ariaBrailleLabel: ARIAMixin.ariaBrailleLabel is not implemented");
        return try ARIAMixinImpl.get_ariaBrailleLabel(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-braillelabel"]
    pub fn set_ariaBrailleLabel(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaBrailleLabel) @compileError("ARIAMixinImpl declares no set_ariaBrailleLabel: ARIAMixin.ariaBrailleLabel is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaBrailleLabel(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-brailleroledescription"]
    pub fn get_ariaBrailleRoleDescription(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaBrailleRoleDescription) @compileError("ARIAMixinImpl declares no get_ariaBrailleRoleDescription: ARIAMixin.ariaBrailleRoleDescription is not implemented");
        return try ARIAMixinImpl.get_ariaBrailleRoleDescription(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-brailleroledescription"]
    pub fn set_ariaBrailleRoleDescription(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaBrailleRoleDescription) @compileError("ARIAMixinImpl declares no set_ariaBrailleRoleDescription: ARIAMixin.ariaBrailleRoleDescription is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaBrailleRoleDescription(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-busy"]
    pub fn get_ariaBusy(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaBusy) @compileError("ARIAMixinImpl declares no get_ariaBusy: ARIAMixin.ariaBusy is not implemented");
        return try ARIAMixinImpl.get_ariaBusy(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-busy"]
    pub fn set_ariaBusy(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaBusy) @compileError("ARIAMixinImpl declares no set_ariaBusy: ARIAMixin.ariaBusy is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaBusy(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-checked"]
    pub fn get_ariaChecked(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaChecked) @compileError("ARIAMixinImpl declares no get_ariaChecked: ARIAMixin.ariaChecked is not implemented");
        return try ARIAMixinImpl.get_ariaChecked(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-checked"]
    pub fn set_ariaChecked(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaChecked) @compileError("ARIAMixinImpl declares no set_ariaChecked: ARIAMixin.ariaChecked is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaChecked(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-colcount"]
    pub fn get_ariaColCount(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaColCount) @compileError("ARIAMixinImpl declares no get_ariaColCount: ARIAMixin.ariaColCount is not implemented");
        return try ARIAMixinImpl.get_ariaColCount(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-colcount"]
    pub fn set_ariaColCount(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaColCount) @compileError("ARIAMixinImpl declares no set_ariaColCount: ARIAMixin.ariaColCount is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaColCount(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-colindex"]
    pub fn get_ariaColIndex(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaColIndex) @compileError("ARIAMixinImpl declares no get_ariaColIndex: ARIAMixin.ariaColIndex is not implemented");
        return try ARIAMixinImpl.get_ariaColIndex(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-colindex"]
    pub fn set_ariaColIndex(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaColIndex) @compileError("ARIAMixinImpl declares no set_ariaColIndex: ARIAMixin.ariaColIndex is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaColIndex(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-colindextext"]
    pub fn get_ariaColIndexText(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaColIndexText) @compileError("ARIAMixinImpl declares no get_ariaColIndexText: ARIAMixin.ariaColIndexText is not implemented");
        return try ARIAMixinImpl.get_ariaColIndexText(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-colindextext"]
    pub fn set_ariaColIndexText(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaColIndexText) @compileError("ARIAMixinImpl declares no set_ariaColIndexText: ARIAMixin.ariaColIndexText is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaColIndexText(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-colspan"]
    pub fn get_ariaColSpan(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaColSpan) @compileError("ARIAMixinImpl declares no get_ariaColSpan: ARIAMixin.ariaColSpan is not implemented");
        return try ARIAMixinImpl.get_ariaColSpan(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-colspan"]
    pub fn set_ariaColSpan(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaColSpan) @compileError("ARIAMixinImpl declares no set_ariaColSpan: ARIAMixin.ariaColSpan is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaColSpan(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-controls"]
    pub fn get_ariaControlsElements(instance: *runtime.Instance) anyerror!?runtime.JSValue {
        if (comptime !implemented.get_ariaControlsElements) @compileError("ARIAMixinImpl declares no get_ariaControlsElements: ARIAMixin.ariaControlsElements is not implemented");
        return try ARIAMixinImpl.get_ariaControlsElements(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-controls"]
    pub fn set_ariaControlsElements(instance: *runtime.Instance, value: ?runtime.JSValue) anyerror!void {
        if (comptime !implemented.set_ariaControlsElements) @compileError("ARIAMixinImpl declares no set_ariaControlsElements: ARIAMixin.ariaControlsElements is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaControlsElements(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-current"]
    pub fn get_ariaCurrent(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaCurrent) @compileError("ARIAMixinImpl declares no get_ariaCurrent: ARIAMixin.ariaCurrent is not implemented");
        return try ARIAMixinImpl.get_ariaCurrent(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-current"]
    pub fn set_ariaCurrent(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaCurrent) @compileError("ARIAMixinImpl declares no set_ariaCurrent: ARIAMixin.ariaCurrent is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaCurrent(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-describedby"]
    pub fn get_ariaDescribedByElements(instance: *runtime.Instance) anyerror!?runtime.JSValue {
        if (comptime !implemented.get_ariaDescribedByElements) @compileError("ARIAMixinImpl declares no get_ariaDescribedByElements: ARIAMixin.ariaDescribedByElements is not implemented");
        return try ARIAMixinImpl.get_ariaDescribedByElements(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-describedby"]
    pub fn set_ariaDescribedByElements(instance: *runtime.Instance, value: ?runtime.JSValue) anyerror!void {
        if (comptime !implemented.set_ariaDescribedByElements) @compileError("ARIAMixinImpl declares no set_ariaDescribedByElements: ARIAMixin.ariaDescribedByElements is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaDescribedByElements(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-description"]
    pub fn get_ariaDescription(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaDescription) @compileError("ARIAMixinImpl declares no get_ariaDescription: ARIAMixin.ariaDescription is not implemented");
        return try ARIAMixinImpl.get_ariaDescription(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-description"]
    pub fn set_ariaDescription(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaDescription) @compileError("ARIAMixinImpl declares no set_ariaDescription: ARIAMixin.ariaDescription is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaDescription(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-details"]
    pub fn get_ariaDetailsElements(instance: *runtime.Instance) anyerror!?runtime.JSValue {
        if (comptime !implemented.get_ariaDetailsElements) @compileError("ARIAMixinImpl declares no get_ariaDetailsElements: ARIAMixin.ariaDetailsElements is not implemented");
        return try ARIAMixinImpl.get_ariaDetailsElements(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-details"]
    pub fn set_ariaDetailsElements(instance: *runtime.Instance, value: ?runtime.JSValue) anyerror!void {
        if (comptime !implemented.set_ariaDetailsElements) @compileError("ARIAMixinImpl declares no set_ariaDetailsElements: ARIAMixin.ariaDetailsElements is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaDetailsElements(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-disabled"]
    pub fn get_ariaDisabled(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaDisabled) @compileError("ARIAMixinImpl declares no get_ariaDisabled: ARIAMixin.ariaDisabled is not implemented");
        return try ARIAMixinImpl.get_ariaDisabled(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-disabled"]
    pub fn set_ariaDisabled(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaDisabled) @compileError("ARIAMixinImpl declares no set_ariaDisabled: ARIAMixin.ariaDisabled is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaDisabled(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-errormessage"]
    pub fn get_ariaErrorMessageElements(instance: *runtime.Instance) anyerror!?runtime.JSValue {
        if (comptime !implemented.get_ariaErrorMessageElements) @compileError("ARIAMixinImpl declares no get_ariaErrorMessageElements: ARIAMixin.ariaErrorMessageElements is not implemented");
        return try ARIAMixinImpl.get_ariaErrorMessageElements(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-errormessage"]
    pub fn set_ariaErrorMessageElements(instance: *runtime.Instance, value: ?runtime.JSValue) anyerror!void {
        if (comptime !implemented.set_ariaErrorMessageElements) @compileError("ARIAMixinImpl declares no set_ariaErrorMessageElements: ARIAMixin.ariaErrorMessageElements is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaErrorMessageElements(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-expanded"]
    pub fn get_ariaExpanded(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaExpanded) @compileError("ARIAMixinImpl declares no get_ariaExpanded: ARIAMixin.ariaExpanded is not implemented");
        return try ARIAMixinImpl.get_ariaExpanded(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-expanded"]
    pub fn set_ariaExpanded(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaExpanded) @compileError("ARIAMixinImpl declares no set_ariaExpanded: ARIAMixin.ariaExpanded is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaExpanded(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-flowto"]
    pub fn get_ariaFlowToElements(instance: *runtime.Instance) anyerror!?runtime.JSValue {
        if (comptime !implemented.get_ariaFlowToElements) @compileError("ARIAMixinImpl declares no get_ariaFlowToElements: ARIAMixin.ariaFlowToElements is not implemented");
        return try ARIAMixinImpl.get_ariaFlowToElements(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-flowto"]
    pub fn set_ariaFlowToElements(instance: *runtime.Instance, value: ?runtime.JSValue) anyerror!void {
        if (comptime !implemented.set_ariaFlowToElements) @compileError("ARIAMixinImpl declares no set_ariaFlowToElements: ARIAMixin.ariaFlowToElements is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaFlowToElements(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-haspopup"]
    pub fn get_ariaHasPopup(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaHasPopup) @compileError("ARIAMixinImpl declares no get_ariaHasPopup: ARIAMixin.ariaHasPopup is not implemented");
        return try ARIAMixinImpl.get_ariaHasPopup(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-haspopup"]
    pub fn set_ariaHasPopup(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaHasPopup) @compileError("ARIAMixinImpl declares no set_ariaHasPopup: ARIAMixin.ariaHasPopup is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaHasPopup(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-hidden"]
    pub fn get_ariaHidden(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaHidden) @compileError("ARIAMixinImpl declares no get_ariaHidden: ARIAMixin.ariaHidden is not implemented");
        return try ARIAMixinImpl.get_ariaHidden(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-hidden"]
    pub fn set_ariaHidden(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaHidden) @compileError("ARIAMixinImpl declares no set_ariaHidden: ARIAMixin.ariaHidden is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaHidden(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-invalid"]
    pub fn get_ariaInvalid(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaInvalid) @compileError("ARIAMixinImpl declares no get_ariaInvalid: ARIAMixin.ariaInvalid is not implemented");
        return try ARIAMixinImpl.get_ariaInvalid(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-invalid"]
    pub fn set_ariaInvalid(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaInvalid) @compileError("ARIAMixinImpl declares no set_ariaInvalid: ARIAMixin.ariaInvalid is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaInvalid(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-keyshortcuts"]
    pub fn get_ariaKeyShortcuts(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaKeyShortcuts) @compileError("ARIAMixinImpl declares no get_ariaKeyShortcuts: ARIAMixin.ariaKeyShortcuts is not implemented");
        return try ARIAMixinImpl.get_ariaKeyShortcuts(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-keyshortcuts"]
    pub fn set_ariaKeyShortcuts(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaKeyShortcuts) @compileError("ARIAMixinImpl declares no set_ariaKeyShortcuts: ARIAMixin.ariaKeyShortcuts is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaKeyShortcuts(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-label"]
    pub fn get_ariaLabel(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaLabel) @compileError("ARIAMixinImpl declares no get_ariaLabel: ARIAMixin.ariaLabel is not implemented");
        return try ARIAMixinImpl.get_ariaLabel(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-label"]
    pub fn set_ariaLabel(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaLabel) @compileError("ARIAMixinImpl declares no set_ariaLabel: ARIAMixin.ariaLabel is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaLabel(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-labelledby"]
    pub fn get_ariaLabelledByElements(instance: *runtime.Instance) anyerror!?runtime.JSValue {
        if (comptime !implemented.get_ariaLabelledByElements) @compileError("ARIAMixinImpl declares no get_ariaLabelledByElements: ARIAMixin.ariaLabelledByElements is not implemented");
        return try ARIAMixinImpl.get_ariaLabelledByElements(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-labelledby"]
    pub fn set_ariaLabelledByElements(instance: *runtime.Instance, value: ?runtime.JSValue) anyerror!void {
        if (comptime !implemented.set_ariaLabelledByElements) @compileError("ARIAMixinImpl declares no set_ariaLabelledByElements: ARIAMixin.ariaLabelledByElements is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaLabelledByElements(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-level"]
    pub fn get_ariaLevel(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaLevel) @compileError("ARIAMixinImpl declares no get_ariaLevel: ARIAMixin.ariaLevel is not implemented");
        return try ARIAMixinImpl.get_ariaLevel(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-level"]
    pub fn set_ariaLevel(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaLevel) @compileError("ARIAMixinImpl declares no set_ariaLevel: ARIAMixin.ariaLevel is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaLevel(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-live"]
    pub fn get_ariaLive(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaLive) @compileError("ARIAMixinImpl declares no get_ariaLive: ARIAMixin.ariaLive is not implemented");
        return try ARIAMixinImpl.get_ariaLive(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-live"]
    pub fn set_ariaLive(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaLive) @compileError("ARIAMixinImpl declares no set_ariaLive: ARIAMixin.ariaLive is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaLive(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-modal"]
    pub fn get_ariaModal(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaModal) @compileError("ARIAMixinImpl declares no get_ariaModal: ARIAMixin.ariaModal is not implemented");
        return try ARIAMixinImpl.get_ariaModal(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-modal"]
    pub fn set_ariaModal(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaModal) @compileError("ARIAMixinImpl declares no set_ariaModal: ARIAMixin.ariaModal is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaModal(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-multiline"]
    pub fn get_ariaMultiLine(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaMultiLine) @compileError("ARIAMixinImpl declares no get_ariaMultiLine: ARIAMixin.ariaMultiLine is not implemented");
        return try ARIAMixinImpl.get_ariaMultiLine(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-multiline"]
    pub fn set_ariaMultiLine(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaMultiLine) @compileError("ARIAMixinImpl declares no set_ariaMultiLine: ARIAMixin.ariaMultiLine is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaMultiLine(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-multiselectable"]
    pub fn get_ariaMultiSelectable(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaMultiSelectable) @compileError("ARIAMixinImpl declares no get_ariaMultiSelectable: ARIAMixin.ariaMultiSelectable is not implemented");
        return try ARIAMixinImpl.get_ariaMultiSelectable(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-multiselectable"]
    pub fn set_ariaMultiSelectable(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaMultiSelectable) @compileError("ARIAMixinImpl declares no set_ariaMultiSelectable: ARIAMixin.ariaMultiSelectable is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaMultiSelectable(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-orientation"]
    pub fn get_ariaOrientation(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaOrientation) @compileError("ARIAMixinImpl declares no get_ariaOrientation: ARIAMixin.ariaOrientation is not implemented");
        return try ARIAMixinImpl.get_ariaOrientation(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-orientation"]
    pub fn set_ariaOrientation(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaOrientation) @compileError("ARIAMixinImpl declares no set_ariaOrientation: ARIAMixin.ariaOrientation is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaOrientation(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-owns"]
    pub fn get_ariaOwnsElements(instance: *runtime.Instance) anyerror!?runtime.JSValue {
        if (comptime !implemented.get_ariaOwnsElements) @compileError("ARIAMixinImpl declares no get_ariaOwnsElements: ARIAMixin.ariaOwnsElements is not implemented");
        return try ARIAMixinImpl.get_ariaOwnsElements(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-owns"]
    pub fn set_ariaOwnsElements(instance: *runtime.Instance, value: ?runtime.JSValue) anyerror!void {
        if (comptime !implemented.set_ariaOwnsElements) @compileError("ARIAMixinImpl declares no set_ariaOwnsElements: ARIAMixin.ariaOwnsElements is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaOwnsElements(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-placeholder"]
    pub fn get_ariaPlaceholder(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaPlaceholder) @compileError("ARIAMixinImpl declares no get_ariaPlaceholder: ARIAMixin.ariaPlaceholder is not implemented");
        return try ARIAMixinImpl.get_ariaPlaceholder(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-placeholder"]
    pub fn set_ariaPlaceholder(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaPlaceholder) @compileError("ARIAMixinImpl declares no set_ariaPlaceholder: ARIAMixin.ariaPlaceholder is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaPlaceholder(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-posinset"]
    pub fn get_ariaPosInSet(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaPosInSet) @compileError("ARIAMixinImpl declares no get_ariaPosInSet: ARIAMixin.ariaPosInSet is not implemented");
        return try ARIAMixinImpl.get_ariaPosInSet(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-posinset"]
    pub fn set_ariaPosInSet(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaPosInSet) @compileError("ARIAMixinImpl declares no set_ariaPosInSet: ARIAMixin.ariaPosInSet is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaPosInSet(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-pressed"]
    pub fn get_ariaPressed(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaPressed) @compileError("ARIAMixinImpl declares no get_ariaPressed: ARIAMixin.ariaPressed is not implemented");
        return try ARIAMixinImpl.get_ariaPressed(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-pressed"]
    pub fn set_ariaPressed(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaPressed) @compileError("ARIAMixinImpl declares no set_ariaPressed: ARIAMixin.ariaPressed is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaPressed(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-readonly"]
    pub fn get_ariaReadOnly(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaReadOnly) @compileError("ARIAMixinImpl declares no get_ariaReadOnly: ARIAMixin.ariaReadOnly is not implemented");
        return try ARIAMixinImpl.get_ariaReadOnly(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-readonly"]
    pub fn set_ariaReadOnly(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaReadOnly) @compileError("ARIAMixinImpl declares no set_ariaReadOnly: ARIAMixin.ariaReadOnly is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaReadOnly(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-relevant"]
    pub fn get_ariaRelevant(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaRelevant) @compileError("ARIAMixinImpl declares no get_ariaRelevant: ARIAMixin.ariaRelevant is not implemented");
        return try ARIAMixinImpl.get_ariaRelevant(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-relevant"]
    pub fn set_ariaRelevant(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaRelevant) @compileError("ARIAMixinImpl declares no set_ariaRelevant: ARIAMixin.ariaRelevant is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaRelevant(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-required"]
    pub fn get_ariaRequired(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaRequired) @compileError("ARIAMixinImpl declares no get_ariaRequired: ARIAMixin.ariaRequired is not implemented");
        return try ARIAMixinImpl.get_ariaRequired(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-required"]
    pub fn set_ariaRequired(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaRequired) @compileError("ARIAMixinImpl declares no set_ariaRequired: ARIAMixin.ariaRequired is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaRequired(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-roledescription"]
    pub fn get_ariaRoleDescription(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaRoleDescription) @compileError("ARIAMixinImpl declares no get_ariaRoleDescription: ARIAMixin.ariaRoleDescription is not implemented");
        return try ARIAMixinImpl.get_ariaRoleDescription(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-roledescription"]
    pub fn set_ariaRoleDescription(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaRoleDescription) @compileError("ARIAMixinImpl declares no set_ariaRoleDescription: ARIAMixin.ariaRoleDescription is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaRoleDescription(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-rowcount"]
    pub fn get_ariaRowCount(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaRowCount) @compileError("ARIAMixinImpl declares no get_ariaRowCount: ARIAMixin.ariaRowCount is not implemented");
        return try ARIAMixinImpl.get_ariaRowCount(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-rowcount"]
    pub fn set_ariaRowCount(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaRowCount) @compileError("ARIAMixinImpl declares no set_ariaRowCount: ARIAMixin.ariaRowCount is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaRowCount(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-rowindex"]
    pub fn get_ariaRowIndex(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaRowIndex) @compileError("ARIAMixinImpl declares no get_ariaRowIndex: ARIAMixin.ariaRowIndex is not implemented");
        return try ARIAMixinImpl.get_ariaRowIndex(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-rowindex"]
    pub fn set_ariaRowIndex(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaRowIndex) @compileError("ARIAMixinImpl declares no set_ariaRowIndex: ARIAMixin.ariaRowIndex is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaRowIndex(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-rowindextext"]
    pub fn get_ariaRowIndexText(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaRowIndexText) @compileError("ARIAMixinImpl declares no get_ariaRowIndexText: ARIAMixin.ariaRowIndexText is not implemented");
        return try ARIAMixinImpl.get_ariaRowIndexText(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-rowindextext"]
    pub fn set_ariaRowIndexText(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaRowIndexText) @compileError("ARIAMixinImpl declares no set_ariaRowIndexText: ARIAMixin.ariaRowIndexText is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaRowIndexText(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-rowspan"]
    pub fn get_ariaRowSpan(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaRowSpan) @compileError("ARIAMixinImpl declares no get_ariaRowSpan: ARIAMixin.ariaRowSpan is not implemented");
        return try ARIAMixinImpl.get_ariaRowSpan(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-rowspan"]
    pub fn set_ariaRowSpan(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaRowSpan) @compileError("ARIAMixinImpl declares no set_ariaRowSpan: ARIAMixin.ariaRowSpan is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaRowSpan(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-selected"]
    pub fn get_ariaSelected(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaSelected) @compileError("ARIAMixinImpl declares no get_ariaSelected: ARIAMixin.ariaSelected is not implemented");
        return try ARIAMixinImpl.get_ariaSelected(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-selected"]
    pub fn set_ariaSelected(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaSelected) @compileError("ARIAMixinImpl declares no set_ariaSelected: ARIAMixin.ariaSelected is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaSelected(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-setsize"]
    pub fn get_ariaSetSize(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaSetSize) @compileError("ARIAMixinImpl declares no get_ariaSetSize: ARIAMixin.ariaSetSize is not implemented");
        return try ARIAMixinImpl.get_ariaSetSize(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-setsize"]
    pub fn set_ariaSetSize(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaSetSize) @compileError("ARIAMixinImpl declares no set_ariaSetSize: ARIAMixin.ariaSetSize is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaSetSize(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-sort"]
    pub fn get_ariaSort(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaSort) @compileError("ARIAMixinImpl declares no get_ariaSort: ARIAMixin.ariaSort is not implemented");
        return try ARIAMixinImpl.get_ariaSort(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-sort"]
    pub fn set_ariaSort(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaSort) @compileError("ARIAMixinImpl declares no set_ariaSort: ARIAMixin.ariaSort is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaSort(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-valuemax"]
    pub fn get_ariaValueMax(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaValueMax) @compileError("ARIAMixinImpl declares no get_ariaValueMax: ARIAMixin.ariaValueMax is not implemented");
        return try ARIAMixinImpl.get_ariaValueMax(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-valuemax"]
    pub fn set_ariaValueMax(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaValueMax) @compileError("ARIAMixinImpl declares no set_ariaValueMax: ARIAMixin.ariaValueMax is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaValueMax(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-valuemin"]
    pub fn get_ariaValueMin(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaValueMin) @compileError("ARIAMixinImpl declares no get_ariaValueMin: ARIAMixin.ariaValueMin is not implemented");
        return try ARIAMixinImpl.get_ariaValueMin(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-valuemin"]
    pub fn set_ariaValueMin(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaValueMin) @compileError("ARIAMixinImpl declares no set_ariaValueMin: ARIAMixin.ariaValueMin is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaValueMin(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-valuenow"]
    pub fn get_ariaValueNow(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaValueNow) @compileError("ARIAMixinImpl declares no get_ariaValueNow: ARIAMixin.ariaValueNow is not implemented");
        return try ARIAMixinImpl.get_ariaValueNow(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-valuenow"]
    pub fn set_ariaValueNow(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaValueNow) @compileError("ARIAMixinImpl declares no set_ariaValueNow: ARIAMixin.ariaValueNow is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaValueNow(instance, value);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-valuetext"]
    pub fn get_ariaValueText(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_ariaValueText) @compileError("ARIAMixinImpl declares no get_ariaValueText: ARIAMixin.ariaValueText is not implemented");
        return try ARIAMixinImpl.get_ariaValueText(instance);
    }

    /// Extended attributes: [CEReactions], [Reflect="aria-valuetext"]
    pub fn set_ariaValueText(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_ariaValueText) @compileError("ARIAMixinImpl declares no set_ariaValueText: ARIAMixin.ariaValueText is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ARIAMixinImpl.set_ariaValueText(instance, value);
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
        .get_role = @hasDecl(ARIAMixinImpl, "get_role"),
        .set_role = @hasDecl(ARIAMixinImpl, "set_role"),
        .get_ariaActiveDescendantElement = @hasDecl(ARIAMixinImpl, "get_ariaActiveDescendantElement"),
        .set_ariaActiveDescendantElement = @hasDecl(ARIAMixinImpl, "set_ariaActiveDescendantElement"),
        .get_ariaAtomic = @hasDecl(ARIAMixinImpl, "get_ariaAtomic"),
        .set_ariaAtomic = @hasDecl(ARIAMixinImpl, "set_ariaAtomic"),
        .get_ariaAutoComplete = @hasDecl(ARIAMixinImpl, "get_ariaAutoComplete"),
        .set_ariaAutoComplete = @hasDecl(ARIAMixinImpl, "set_ariaAutoComplete"),
        .get_ariaBrailleLabel = @hasDecl(ARIAMixinImpl, "get_ariaBrailleLabel"),
        .set_ariaBrailleLabel = @hasDecl(ARIAMixinImpl, "set_ariaBrailleLabel"),
        .get_ariaBrailleRoleDescription = @hasDecl(ARIAMixinImpl, "get_ariaBrailleRoleDescription"),
        .set_ariaBrailleRoleDescription = @hasDecl(ARIAMixinImpl, "set_ariaBrailleRoleDescription"),
        .get_ariaBusy = @hasDecl(ARIAMixinImpl, "get_ariaBusy"),
        .set_ariaBusy = @hasDecl(ARIAMixinImpl, "set_ariaBusy"),
        .get_ariaChecked = @hasDecl(ARIAMixinImpl, "get_ariaChecked"),
        .set_ariaChecked = @hasDecl(ARIAMixinImpl, "set_ariaChecked"),
        .get_ariaColCount = @hasDecl(ARIAMixinImpl, "get_ariaColCount"),
        .set_ariaColCount = @hasDecl(ARIAMixinImpl, "set_ariaColCount"),
        .get_ariaColIndex = @hasDecl(ARIAMixinImpl, "get_ariaColIndex"),
        .set_ariaColIndex = @hasDecl(ARIAMixinImpl, "set_ariaColIndex"),
        .get_ariaColIndexText = @hasDecl(ARIAMixinImpl, "get_ariaColIndexText"),
        .set_ariaColIndexText = @hasDecl(ARIAMixinImpl, "set_ariaColIndexText"),
        .get_ariaColSpan = @hasDecl(ARIAMixinImpl, "get_ariaColSpan"),
        .set_ariaColSpan = @hasDecl(ARIAMixinImpl, "set_ariaColSpan"),
        .get_ariaControlsElements = @hasDecl(ARIAMixinImpl, "get_ariaControlsElements"),
        .set_ariaControlsElements = @hasDecl(ARIAMixinImpl, "set_ariaControlsElements"),
        .get_ariaCurrent = @hasDecl(ARIAMixinImpl, "get_ariaCurrent"),
        .set_ariaCurrent = @hasDecl(ARIAMixinImpl, "set_ariaCurrent"),
        .get_ariaDescribedByElements = @hasDecl(ARIAMixinImpl, "get_ariaDescribedByElements"),
        .set_ariaDescribedByElements = @hasDecl(ARIAMixinImpl, "set_ariaDescribedByElements"),
        .get_ariaDescription = @hasDecl(ARIAMixinImpl, "get_ariaDescription"),
        .set_ariaDescription = @hasDecl(ARIAMixinImpl, "set_ariaDescription"),
        .get_ariaDetailsElements = @hasDecl(ARIAMixinImpl, "get_ariaDetailsElements"),
        .set_ariaDetailsElements = @hasDecl(ARIAMixinImpl, "set_ariaDetailsElements"),
        .get_ariaDisabled = @hasDecl(ARIAMixinImpl, "get_ariaDisabled"),
        .set_ariaDisabled = @hasDecl(ARIAMixinImpl, "set_ariaDisabled"),
        .get_ariaErrorMessageElements = @hasDecl(ARIAMixinImpl, "get_ariaErrorMessageElements"),
        .set_ariaErrorMessageElements = @hasDecl(ARIAMixinImpl, "set_ariaErrorMessageElements"),
        .get_ariaExpanded = @hasDecl(ARIAMixinImpl, "get_ariaExpanded"),
        .set_ariaExpanded = @hasDecl(ARIAMixinImpl, "set_ariaExpanded"),
        .get_ariaFlowToElements = @hasDecl(ARIAMixinImpl, "get_ariaFlowToElements"),
        .set_ariaFlowToElements = @hasDecl(ARIAMixinImpl, "set_ariaFlowToElements"),
        .get_ariaHasPopup = @hasDecl(ARIAMixinImpl, "get_ariaHasPopup"),
        .set_ariaHasPopup = @hasDecl(ARIAMixinImpl, "set_ariaHasPopup"),
        .get_ariaHidden = @hasDecl(ARIAMixinImpl, "get_ariaHidden"),
        .set_ariaHidden = @hasDecl(ARIAMixinImpl, "set_ariaHidden"),
        .get_ariaInvalid = @hasDecl(ARIAMixinImpl, "get_ariaInvalid"),
        .set_ariaInvalid = @hasDecl(ARIAMixinImpl, "set_ariaInvalid"),
        .get_ariaKeyShortcuts = @hasDecl(ARIAMixinImpl, "get_ariaKeyShortcuts"),
        .set_ariaKeyShortcuts = @hasDecl(ARIAMixinImpl, "set_ariaKeyShortcuts"),
        .get_ariaLabel = @hasDecl(ARIAMixinImpl, "get_ariaLabel"),
        .set_ariaLabel = @hasDecl(ARIAMixinImpl, "set_ariaLabel"),
        .get_ariaLabelledByElements = @hasDecl(ARIAMixinImpl, "get_ariaLabelledByElements"),
        .set_ariaLabelledByElements = @hasDecl(ARIAMixinImpl, "set_ariaLabelledByElements"),
        .get_ariaLevel = @hasDecl(ARIAMixinImpl, "get_ariaLevel"),
        .set_ariaLevel = @hasDecl(ARIAMixinImpl, "set_ariaLevel"),
        .get_ariaLive = @hasDecl(ARIAMixinImpl, "get_ariaLive"),
        .set_ariaLive = @hasDecl(ARIAMixinImpl, "set_ariaLive"),
        .get_ariaModal = @hasDecl(ARIAMixinImpl, "get_ariaModal"),
        .set_ariaModal = @hasDecl(ARIAMixinImpl, "set_ariaModal"),
        .get_ariaMultiLine = @hasDecl(ARIAMixinImpl, "get_ariaMultiLine"),
        .set_ariaMultiLine = @hasDecl(ARIAMixinImpl, "set_ariaMultiLine"),
        .get_ariaMultiSelectable = @hasDecl(ARIAMixinImpl, "get_ariaMultiSelectable"),
        .set_ariaMultiSelectable = @hasDecl(ARIAMixinImpl, "set_ariaMultiSelectable"),
        .get_ariaOrientation = @hasDecl(ARIAMixinImpl, "get_ariaOrientation"),
        .set_ariaOrientation = @hasDecl(ARIAMixinImpl, "set_ariaOrientation"),
        .get_ariaOwnsElements = @hasDecl(ARIAMixinImpl, "get_ariaOwnsElements"),
        .set_ariaOwnsElements = @hasDecl(ARIAMixinImpl, "set_ariaOwnsElements"),
        .get_ariaPlaceholder = @hasDecl(ARIAMixinImpl, "get_ariaPlaceholder"),
        .set_ariaPlaceholder = @hasDecl(ARIAMixinImpl, "set_ariaPlaceholder"),
        .get_ariaPosInSet = @hasDecl(ARIAMixinImpl, "get_ariaPosInSet"),
        .set_ariaPosInSet = @hasDecl(ARIAMixinImpl, "set_ariaPosInSet"),
        .get_ariaPressed = @hasDecl(ARIAMixinImpl, "get_ariaPressed"),
        .set_ariaPressed = @hasDecl(ARIAMixinImpl, "set_ariaPressed"),
        .get_ariaReadOnly = @hasDecl(ARIAMixinImpl, "get_ariaReadOnly"),
        .set_ariaReadOnly = @hasDecl(ARIAMixinImpl, "set_ariaReadOnly"),
        .get_ariaRelevant = @hasDecl(ARIAMixinImpl, "get_ariaRelevant"),
        .set_ariaRelevant = @hasDecl(ARIAMixinImpl, "set_ariaRelevant"),
        .get_ariaRequired = @hasDecl(ARIAMixinImpl, "get_ariaRequired"),
        .set_ariaRequired = @hasDecl(ARIAMixinImpl, "set_ariaRequired"),
        .get_ariaRoleDescription = @hasDecl(ARIAMixinImpl, "get_ariaRoleDescription"),
        .set_ariaRoleDescription = @hasDecl(ARIAMixinImpl, "set_ariaRoleDescription"),
        .get_ariaRowCount = @hasDecl(ARIAMixinImpl, "get_ariaRowCount"),
        .set_ariaRowCount = @hasDecl(ARIAMixinImpl, "set_ariaRowCount"),
        .get_ariaRowIndex = @hasDecl(ARIAMixinImpl, "get_ariaRowIndex"),
        .set_ariaRowIndex = @hasDecl(ARIAMixinImpl, "set_ariaRowIndex"),
        .get_ariaRowIndexText = @hasDecl(ARIAMixinImpl, "get_ariaRowIndexText"),
        .set_ariaRowIndexText = @hasDecl(ARIAMixinImpl, "set_ariaRowIndexText"),
        .get_ariaRowSpan = @hasDecl(ARIAMixinImpl, "get_ariaRowSpan"),
        .set_ariaRowSpan = @hasDecl(ARIAMixinImpl, "set_ariaRowSpan"),
        .get_ariaSelected = @hasDecl(ARIAMixinImpl, "get_ariaSelected"),
        .set_ariaSelected = @hasDecl(ARIAMixinImpl, "set_ariaSelected"),
        .get_ariaSetSize = @hasDecl(ARIAMixinImpl, "get_ariaSetSize"),
        .set_ariaSetSize = @hasDecl(ARIAMixinImpl, "set_ariaSetSize"),
        .get_ariaSort = @hasDecl(ARIAMixinImpl, "get_ariaSort"),
        .set_ariaSort = @hasDecl(ARIAMixinImpl, "set_ariaSort"),
        .get_ariaValueMax = @hasDecl(ARIAMixinImpl, "get_ariaValueMax"),
        .set_ariaValueMax = @hasDecl(ARIAMixinImpl, "set_ariaValueMax"),
        .get_ariaValueMin = @hasDecl(ARIAMixinImpl, "get_ariaValueMin"),
        .set_ariaValueMin = @hasDecl(ARIAMixinImpl, "set_ariaValueMin"),
        .get_ariaValueNow = @hasDecl(ARIAMixinImpl, "get_ariaValueNow"),
        .set_ariaValueNow = @hasDecl(ARIAMixinImpl, "set_ariaValueNow"),
        .get_ariaValueText = @hasDecl(ARIAMixinImpl, "get_ariaValueText"),
        .set_ariaValueText = @hasDecl(ARIAMixinImpl, "set_ariaValueText"),
    };
};
