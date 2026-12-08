//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const ElementContentEditableImpl = @import("impls").ElementContentEditable;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMString = @import("typedefs").DOMString;

pub const ElementContentEditable = struct {
    pub const Meta = struct {
        pub const name = "ElementContentEditable";
        pub const is_mixin = true;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("ElementContentEditable", implemented, .{
            .{ "contentEditable", "get_contentEditable", "set_contentEditable" },
            .{ "enterKeyHint", "get_enterKeyHint", "set_enterKeyHint" },
            .{ "isContentEditable", "get_isContentEditable", null },
            .{ "inputMode", "get_inputMode", "set_inputMode" },
            .{ "virtualKeyboardPolicy", "get_virtualKeyboardPolicy", "set_virtualKeyboardPolicy" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("ElementContentEditable", implemented, .{
            .{ "contentEditable", "get_contentEditable", "set_contentEditable" },
            .{ "enterKeyHint", "get_enterKeyHint", "set_enterKeyHint" },
            .{ "isContentEditable", "get_isContentEditable", null },
            .{ "inputMode", "get_inputMode", "set_inputMode" },
            .{ "virtualKeyboardPolicy", "get_virtualKeyboardPolicy", "set_virtualKeyboardPolicy" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("ElementContentEditable", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*ElementContentEditableImpl.InternalState = null,
        },
    );

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "ElementContentEditable")) {
            if (comptime @hasDecl(impls.ElementContentEditable, "installHooks")) impls.ElementContentEditable.installHooks();
        }
    }

    /// Extended attributes: [CEReactions]
    pub fn get_contentEditable(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_contentEditable) @compileError("ElementContentEditableImpl declares no get_contentEditable: ElementContentEditable.contentEditable is not implemented");
        return try ElementContentEditableImpl.get_contentEditable(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_contentEditable(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_contentEditable) @compileError("ElementContentEditableImpl declares no set_contentEditable: ElementContentEditable.contentEditable is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ElementContentEditableImpl.set_contentEditable(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_enterKeyHint(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_enterKeyHint) @compileError("ElementContentEditableImpl declares no get_enterKeyHint: ElementContentEditable.enterKeyHint is not implemented");
        return try ElementContentEditableImpl.get_enterKeyHint(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_enterKeyHint(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_enterKeyHint) @compileError("ElementContentEditableImpl declares no set_enterKeyHint: ElementContentEditable.enterKeyHint is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ElementContentEditableImpl.set_enterKeyHint(instance, value);
    }

    pub fn get_isContentEditable(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_isContentEditable) @compileError("ElementContentEditableImpl declares no get_isContentEditable: ElementContentEditable.isContentEditable is not implemented");
        return try ElementContentEditableImpl.get_isContentEditable(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_inputMode(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_inputMode) @compileError("ElementContentEditableImpl declares no get_inputMode: ElementContentEditable.inputMode is not implemented");
        return try ElementContentEditableImpl.get_inputMode(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_inputMode(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_inputMode) @compileError("ElementContentEditableImpl declares no set_inputMode: ElementContentEditable.inputMode is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ElementContentEditableImpl.set_inputMode(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_virtualKeyboardPolicy(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_virtualKeyboardPolicy) @compileError("ElementContentEditableImpl declares no get_virtualKeyboardPolicy: ElementContentEditable.virtualKeyboardPolicy is not implemented");
        return try ElementContentEditableImpl.get_virtualKeyboardPolicy(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_virtualKeyboardPolicy(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_virtualKeyboardPolicy) @compileError("ElementContentEditableImpl declares no set_virtualKeyboardPolicy: ElementContentEditable.virtualKeyboardPolicy is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ElementContentEditableImpl.set_virtualKeyboardPolicy(instance, value);
    }

    /// HTML [CEReactions]: the functions that run a custom element reactions
    /// bracket - the binding dispatches each in a catch scope, where
    /// engine.withPendingExceptionSetAside sets aside what the member leaves
    /// pending.
    pub const ce_reactions = .{
        "set_contentEditable",
        "set_enterKeyHint",
        "set_inputMode",
        "set_virtualKeyboardPolicy",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_contentEditable = @hasDecl(ElementContentEditableImpl, "get_contentEditable"),
        .set_contentEditable = @hasDecl(ElementContentEditableImpl, "set_contentEditable"),
        .get_enterKeyHint = @hasDecl(ElementContentEditableImpl, "get_enterKeyHint"),
        .set_enterKeyHint = @hasDecl(ElementContentEditableImpl, "set_enterKeyHint"),
        .get_isContentEditable = @hasDecl(ElementContentEditableImpl, "get_isContentEditable"),
        .get_inputMode = @hasDecl(ElementContentEditableImpl, "get_inputMode"),
        .set_inputMode = @hasDecl(ElementContentEditableImpl, "set_inputMode"),
        .get_virtualKeyboardPolicy = @hasDecl(ElementContentEditableImpl, "get_virtualKeyboardPolicy"),
        .set_virtualKeyboardPolicy = @hasDecl(ElementContentEditableImpl, "set_virtualKeyboardPolicy"),
    };
};
