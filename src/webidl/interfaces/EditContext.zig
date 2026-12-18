//! Generated from: edit-context.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const EditContextImpl = @import("impls").EditContext;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const Observable = @import("interfaces").Observable;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const DOMRect = @import("interfaces").DOMRect;
const Event = @import("interfaces").Event;
const HTMLElement = @import("interfaces").HTMLElement;
const EditContextInit = @import("dictionaries").EditContextInit;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const EventHandler = @import("typedefs").EventHandler;
const DOMString = @import("typedefs").DOMString;

pub const EditContext = struct {
    pub const Meta = struct {
        pub const name = "EditContext";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("EditContext", implemented, .{
            .{ "text", "get_text", null },
            .{ "selectionStart", "get_selectionStart", null },
            .{ "selectionEnd", "get_selectionEnd", null },
            .{ "characterBoundsRangeStart", "get_characterBoundsRangeStart", null },
            .{ "ontextupdate", "get_ontextupdate", "set_ontextupdate" },
            .{ "ontextformatupdate", "get_ontextformatupdate", "set_ontextformatupdate" },
            .{ "oncharacterboundsupdate", "get_oncharacterboundsupdate", "set_oncharacterboundsupdate" },
            .{ "oncompositionstart", "get_oncompositionstart", "set_oncompositionstart" },
            .{ "oncompositionend", "get_oncompositionend", "set_oncompositionend" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "updateText", "call_updateText", 3 },
            .{ "updateSelection", "call_updateSelection", 2 },
            .{ "updateControlBounds", "call_updateControlBounds", 1 },
            .{ "updateSelectionBounds", "call_updateSelectionBounds", 1 },
            .{ "updateCharacterBounds", "call_updateCharacterBounds", 2 },
            .{ "attachedElements", "call_attachedElements", 0 },
            .{ "characterBounds", "call_characterBounds", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "updateText",
            "updateSelection",
            "updateControlBounds",
            "updateSelectionBounds",
            "updateCharacterBounds",
            "attachedElements",
            "characterBounds",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("EditContext", implemented, .{
            .{ "text", "get_text", null },
            .{ "selectionStart", "get_selectionStart", null },
            .{ "selectionEnd", "get_selectionEnd", null },
            .{ "characterBoundsRangeStart", "get_characterBoundsRangeStart", null },
            .{ "ontextupdate", "get_ontextupdate", "set_ontextupdate" },
            .{ "ontextformatupdate", "get_ontextformatupdate", "set_ontextformatupdate" },
            .{ "oncharacterboundsupdate", "get_oncharacterboundsupdate", "set_oncharacterboundsupdate" },
            .{ "oncompositionstart", "get_oncompositionstart", "set_oncompositionstart" },
            .{ "oncompositionend", "get_oncompositionend", "set_oncompositionend" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("EditContext", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*EditContextImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_characterBoundsRangeStart = if (implemented.get_characterBoundsRangeStart) &get_characterBoundsRangeStart else null,
        .get_oncharacterboundsupdate = if (implemented.get_oncharacterboundsupdate) &get_oncharacterboundsupdate else null,
        .get_oncompositionend = if (implemented.get_oncompositionend) &get_oncompositionend else null,
        .get_oncompositionstart = if (implemented.get_oncompositionstart) &get_oncompositionstart else null,
        .get_ontextformatupdate = if (implemented.get_ontextformatupdate) &get_ontextformatupdate else null,
        .get_ontextupdate = if (implemented.get_ontextupdate) &get_ontextupdate else null,
        .get_selectionEnd = if (implemented.get_selectionEnd) &get_selectionEnd else null,
        .get_selectionStart = if (implemented.get_selectionStart) &get_selectionStart else null,
        .get_text = if (implemented.get_text) &get_text else null,

        .set_oncharacterboundsupdate = if (implemented.set_oncharacterboundsupdate) &set_oncharacterboundsupdate else null,
        .set_oncompositionend = if (implemented.set_oncompositionend) &set_oncompositionend else null,
        .set_oncompositionstart = if (implemented.set_oncompositionstart) &set_oncompositionstart else null,
        .set_ontextformatupdate = if (implemented.set_ontextformatupdate) &set_ontextformatupdate else null,
        .set_ontextupdate = if (implemented.set_ontextupdate) &set_ontextupdate else null,

        .call_attachedElements = if (implemented.call_attachedElements) &call_attachedElements else null,
        .call_characterBounds = if (implemented.call_characterBounds) &call_characterBounds else null,
        .call_updateCharacterBounds = if (implemented.call_updateCharacterBounds) &call_updateCharacterBounds else null,
        .call_updateControlBounds = if (implemented.call_updateControlBounds) &call_updateControlBounds else null,
        .call_updateSelection = if (implemented.call_updateSelection) &call_updateSelection else null,
        .call_updateSelectionBounds = if (implemented.call_updateSelectionBounds) &call_updateSelectionBounds else null,
        .call_updateText = if (implemented.call_updateText) &call_updateText else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("EditContext has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(EditContextImpl, "init") and @hasDecl(EditContextImpl, "initOwn")) @compileError("EditContextImpl defines both init and initOwn");
        if (comptime @hasDecl(EditContextImpl, "init")) return EditContextImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(EditContextImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try EditContextImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(EditContextImpl, "init")) return false;
        if (comptime @hasDecl(EditContextImpl, "construction_args")) {
            inline for (EditContextImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(EditContextImpl, "deinit") and @hasDecl(EditContextImpl, "deinitOwn")) @compileError("EditContextImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(EditContextImpl, "deinit")) return EditContextImpl.deinit(instance);
        if (comptime @hasDecl(EditContextImpl, "deinitOwn")) EditContextImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "EditContext")) {
            if (comptime @hasDecl(impls.EditContext, "installHooks")) impls.EditContext.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, options: webidl.Opt(EditContextInit)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("EditContextImpl declares no call_constructor: EditContext's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(EditContextImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try EditContextImpl.call_constructor(instance, options);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try EditContextImpl.call_constructor(ctx, options);
        }
    }

    pub fn get_text(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_text) @compileError("EditContextImpl declares no get_text: EditContext.text is not implemented");
        return try EditContextImpl.get_text(instance);
    }

    pub fn get_selectionStart(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_selectionStart) @compileError("EditContextImpl declares no get_selectionStart: EditContext.selectionStart is not implemented");
        return try EditContextImpl.get_selectionStart(instance);
    }

    pub fn get_selectionEnd(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_selectionEnd) @compileError("EditContextImpl declares no get_selectionEnd: EditContext.selectionEnd is not implemented");
        return try EditContextImpl.get_selectionEnd(instance);
    }

    pub fn get_characterBoundsRangeStart(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_characterBoundsRangeStart) @compileError("EditContextImpl declares no get_characterBoundsRangeStart: EditContext.characterBoundsRangeStart is not implemented");
        return try EditContextImpl.get_characterBoundsRangeStart(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_ontextupdate(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(EditContextImpl, "get_ontextupdate")) @compileError("EditContextImpl.get_ontextupdate was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "ontextupdate");
    }

    pub fn set_ontextupdate(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(EditContextImpl, "set_ontextupdate")) @compileError("EditContextImpl.set_ontextupdate was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "ontextupdate", value);
    }

    pub fn get_ontextformatupdate(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(EditContextImpl, "get_ontextformatupdate")) @compileError("EditContextImpl.get_ontextformatupdate was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "ontextformatupdate");
    }

    pub fn set_ontextformatupdate(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(EditContextImpl, "set_ontextformatupdate")) @compileError("EditContextImpl.set_ontextformatupdate was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "ontextformatupdate", value);
    }

    pub fn get_oncharacterboundsupdate(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(EditContextImpl, "get_oncharacterboundsupdate")) @compileError("EditContextImpl.get_oncharacterboundsupdate was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "oncharacterboundsupdate");
    }

    pub fn set_oncharacterboundsupdate(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(EditContextImpl, "set_oncharacterboundsupdate")) @compileError("EditContextImpl.set_oncharacterboundsupdate was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "oncharacterboundsupdate", value);
    }

    pub fn get_oncompositionstart(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(EditContextImpl, "get_oncompositionstart")) @compileError("EditContextImpl.get_oncompositionstart was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "oncompositionstart");
    }

    pub fn set_oncompositionstart(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(EditContextImpl, "set_oncompositionstart")) @compileError("EditContextImpl.set_oncompositionstart was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "oncompositionstart", value);
    }

    pub fn get_oncompositionend(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(EditContextImpl, "get_oncompositionend")) @compileError("EditContextImpl.get_oncompositionend was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "oncompositionend");
    }

    pub fn set_oncompositionend(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(EditContextImpl, "set_oncompositionend")) @compileError("EditContextImpl.set_oncompositionend was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "oncompositionend", value);
    }

    pub fn call_updateCharacterBounds(instance: *runtime.Instance, rangeStart: u32, characterBounds: []const *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_updateCharacterBounds) @compileError("EditContextImpl declares no call_updateCharacterBounds: EditContext.updateCharacterBounds is not implemented");

        return try EditContextImpl.call_updateCharacterBounds(instance, rangeStart, characterBounds);
    }

    pub fn call_updateControlBounds(instance: *runtime.Instance, controlBounds: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_updateControlBounds) @compileError("EditContextImpl declares no call_updateControlBounds: EditContext.updateControlBounds is not implemented");

        return try EditContextImpl.call_updateControlBounds(instance, controlBounds);
    }

    pub fn call_attachedElements(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_attachedElements) @compileError("EditContextImpl declares no call_attachedElements: EditContext.attachedElements is not implemented");
        return try EditContextImpl.call_attachedElements(instance);
    }

    pub fn call_updateSelectionBounds(instance: *runtime.Instance, selectionBounds: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_updateSelectionBounds) @compileError("EditContextImpl declares no call_updateSelectionBounds: EditContext.updateSelectionBounds is not implemented");

        return try EditContextImpl.call_updateSelectionBounds(instance, selectionBounds);
    }

    pub fn call_updateSelection(instance: *runtime.Instance, start: u32, end: u32) anyerror!void {
        if (comptime !implemented.call_updateSelection) @compileError("EditContextImpl declares no call_updateSelection: EditContext.updateSelection is not implemented");

        return try EditContextImpl.call_updateSelection(instance, start, end);
    }

    pub fn call_characterBounds(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_characterBounds) @compileError("EditContextImpl declares no call_characterBounds: EditContext.characterBounds is not implemented");
        return try EditContextImpl.call_characterBounds(instance);
    }

    pub fn call_updateText(instance: *runtime.Instance, rangeStart: u32, rangeEnd: u32, text: runtime.DOMString) anyerror!void {
        if (comptime !implemented.call_updateText) @compileError("EditContextImpl declares no call_updateText: EditContext.updateText is not implemented");

        return try EditContextImpl.call_updateText(instance, rangeStart, rangeEnd, text);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_ontextupdate", "set_ontextformatupdate", "set_oncharacterboundsupdate", "set_oncompositionstart", "set_oncompositionend" };

    /// WebIDL sequence arguments: the slice parameters that are one sequence
    /// argument, converted in their place, never a variadic (bit i = argument i).
    pub const sequence_arguments = .{
        .{ "call_updateCharacterBounds", 0b10 },
    };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_updateCharacterBounds", 1, "DOMRect" },
        .{ "call_updateControlBounds", 0, "DOMRect" },
        .{ "call_updateSelectionBounds", 0, "DOMRect" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_text = false, // EditContextImpl.get_text is a NotImplemented stub
        .get_selectionStart = false, // EditContextImpl.get_selectionStart is a NotImplemented stub
        .get_selectionEnd = false, // EditContextImpl.get_selectionEnd is a NotImplemented stub
        .get_characterBoundsRangeStart = false, // EditContextImpl.get_characterBoundsRangeStart is a NotImplemented stub
        .get_ontextupdate = true,
        .set_ontextupdate = true,
        .get_ontextformatupdate = true,
        .set_ontextformatupdate = true,
        .get_oncharacterboundsupdate = true,
        .set_oncharacterboundsupdate = true,
        .get_oncompositionstart = true,
        .set_oncompositionstart = true,
        .get_oncompositionend = true,
        .set_oncompositionend = true,
        .call_updateCharacterBounds = false, // EditContextImpl.call_updateCharacterBounds is a NotImplemented stub
        .call_updateControlBounds = false, // EditContextImpl.call_updateControlBounds is a NotImplemented stub
        .call_attachedElements = false, // EditContextImpl.call_attachedElements is a NotImplemented stub
        .call_updateSelectionBounds = false, // EditContextImpl.call_updateSelectionBounds is a NotImplemented stub
        .call_updateSelection = false, // EditContextImpl.call_updateSelection is a NotImplemented stub
        .call_characterBounds = false, // EditContextImpl.call_characterBounds is a NotImplemented stub
        .call_updateText = false, // EditContextImpl.call_updateText is a NotImplemented stub
        .call_constructor = @hasDecl(EditContextImpl, "call_constructor"),
    };
};
