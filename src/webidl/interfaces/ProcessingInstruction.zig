//! Generated from: dom.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const ProcessingInstructionImpl = @import("impls").ProcessingInstruction;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const CharacterData = @import("interfaces").CharacterData;
const LinkStyle = @import("mixins").LinkStyle;
const Document = @import("interfaces").Document;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const CSSStyleSheet = @import("interfaces").CSSStyleSheet;
const SetHTMLOptions = @import("dictionaries").SetHTMLOptions;
const SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions = @import("typedefs").SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions;
const Node = @import("interfaces").Node;
const NodeList = @import("interfaces").NodeList;
const USVString = @import("typedefs").USVString;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const Element = @import("interfaces").Element;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const TrustedHTMLOrDOMString = @import("typedefs").TrustedHTMLOrDOMString;
const EventListener = @import("interfaces").EventListener;
const GetRootNodeOptions = @import("dictionaries").GetRootNodeOptions;
const WritableStream = @import("interfaces").WritableStream;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const DOMString = @import("typedefs").DOMString;

pub const ProcessingInstruction = struct {
    pub const Meta = struct {
        pub const name = "ProcessingInstruction";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = CharacterData.State;
        pub const ParentInterface = CharacterData;
        pub const MixinTypes = &.{
            LinkStyle,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("ProcessingInstruction", implemented, .{
            .{ "target", "get_target", null },
            .{ "sheet", "get_sheet", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "hasAttributes", "call_hasAttributes", 0 },
            .{ "getAttributeNames", "call_getAttributeNames", 0 },
            .{ "getAttribute", "call_getAttribute", 1 },
            .{ "setAttribute", "call_setAttribute", 2 },
            .{ "removeAttribute", "call_removeAttribute", 1 },
            .{ "toggleAttribute", "call_toggleAttribute", 1 },
            .{ "hasAttribute", "call_hasAttribute", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "hasAttributes",
            "getAttributeNames",
            "getAttribute",
            "setAttribute",
            "removeAttribute",
            "toggleAttribute",
            "hasAttribute",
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
            "substringData",
            "appendData",
            "insertData",
            "deleteData",
            "replaceData",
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
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("ProcessingInstruction", implemented, .{
            .{ "target", "get_target", null },
            .{ "sheet", "get_sheet", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("ProcessingInstruction", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*ProcessingInstructionImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_sheet = if (implemented.get_sheet) &get_sheet else null,
        .get_target = if (implemented.get_target) &get_target else null,

        .call_getAttribute = if (implemented.call_getAttribute) &call_getAttribute else null,
        .call_getAttributeNames = if (implemented.call_getAttributeNames) &call_getAttributeNames else null,
        .call_hasAttribute = if (implemented.call_hasAttribute) &call_hasAttribute else null,
        .call_hasAttributes = if (implemented.call_hasAttributes) &call_hasAttributes else null,
        .call_removeAttribute = if (implemented.call_removeAttribute) &call_removeAttribute else null,
        .call_setAttribute = if (implemented.call_setAttribute) &call_setAttribute else null,
        .call_toggleAttribute = if (implemented.call_toggleAttribute) &call_toggleAttribute else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("ProcessingInstruction has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(ProcessingInstructionImpl, "init") and @hasDecl(ProcessingInstructionImpl, "initOwn")) @compileError("ProcessingInstructionImpl defines both init and initOwn");
        if (comptime @hasDecl(ProcessingInstructionImpl, "init")) return ProcessingInstructionImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(ProcessingInstructionImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try ProcessingInstructionImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(ProcessingInstructionImpl, "init")) return false;
        if (comptime @hasDecl(ProcessingInstructionImpl, "construction_args")) {
            inline for (ProcessingInstructionImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(ProcessingInstructionImpl, "deinit") and @hasDecl(ProcessingInstructionImpl, "deinitOwn")) @compileError("ProcessingInstructionImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(ProcessingInstructionImpl, "deinit")) return ProcessingInstructionImpl.deinit(instance);
        if (comptime @hasDecl(ProcessingInstructionImpl, "deinitOwn")) ProcessingInstructionImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "ProcessingInstruction")) {
            if (comptime @hasDecl(impls.ProcessingInstruction, "installHooks")) impls.ProcessingInstruction.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, target: runtime.DOMString, data: webidl.Opt(runtime.DOMString)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("ProcessingInstructionImpl declares no call_constructor: ProcessingInstruction's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(ProcessingInstructionImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try ProcessingInstructionImpl.call_constructor(instance, target, data);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try ProcessingInstructionImpl.call_constructor(ctx, target, data);
        }
    }

    pub fn get_target(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_target) @compileError("ProcessingInstructionImpl declares no get_target: ProcessingInstruction.target is not implemented");
        return try ProcessingInstructionImpl.get_target(instance);
    }

    pub const get_sheet = mixins.LinkStyle.get_sheet;

    pub fn call_hasAttributes(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.call_hasAttributes) @compileError("ProcessingInstructionImpl declares no call_hasAttributes: ProcessingInstruction.hasAttributes is not implemented");
        return try ProcessingInstructionImpl.call_hasAttributes(instance);
    }

    pub fn call_toggleAttribute(instance: *runtime.Instance, name: runtime.DOMString, force: webidl.Opt(bool)) anyerror!bool {
        if (comptime !implemented.call_toggleAttribute) @compileError("ProcessingInstructionImpl declares no call_toggleAttribute: ProcessingInstruction.toggleAttribute is not implemented");

        return try ProcessingInstructionImpl.call_toggleAttribute(instance, name, force);
    }

    pub fn call_hasAttribute(instance: *runtime.Instance, name: runtime.DOMString) anyerror!bool {
        if (comptime !implemented.call_hasAttribute) @compileError("ProcessingInstructionImpl declares no call_hasAttribute: ProcessingInstruction.hasAttribute is not implemented");

        return try ProcessingInstructionImpl.call_hasAttribute(instance, name);
    }

    pub fn call_getAttribute(instance: *runtime.Instance, name: runtime.DOMString) anyerror!?runtime.DOMString {
        if (comptime !implemented.call_getAttribute) @compileError("ProcessingInstructionImpl declares no call_getAttribute: ProcessingInstruction.getAttribute is not implemented");

        return try ProcessingInstructionImpl.call_getAttribute(instance, name);
    }

    pub fn call_getAttributeNames(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getAttributeNames) @compileError("ProcessingInstructionImpl declares no call_getAttributeNames: ProcessingInstruction.getAttributeNames is not implemented");
        return try ProcessingInstructionImpl.call_getAttributeNames(instance);
    }

    pub fn call_removeAttribute(instance: *runtime.Instance, name: runtime.DOMString) anyerror!void {
        if (comptime !implemented.call_removeAttribute) @compileError("ProcessingInstructionImpl declares no call_removeAttribute: ProcessingInstruction.removeAttribute is not implemented");

        return try ProcessingInstructionImpl.call_removeAttribute(instance, name);
    }

    pub fn call_setAttribute(instance: *runtime.Instance, name: runtime.DOMString, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.call_setAttribute) @compileError("ProcessingInstructionImpl declares no call_setAttribute: ProcessingInstruction.setAttribute is not implemented");

        return try ProcessingInstructionImpl.call_setAttribute(instance, name, value);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_target = @hasDecl(ProcessingInstructionImpl, "get_target"),
        .get_sheet = mixins.LinkStyle.implemented.get_sheet,
        .call_hasAttributes = @hasDecl(ProcessingInstructionImpl, "call_hasAttributes"),
        .call_toggleAttribute = @hasDecl(ProcessingInstructionImpl, "call_toggleAttribute"),
        .call_hasAttribute = @hasDecl(ProcessingInstructionImpl, "call_hasAttribute"),
        .call_getAttribute = @hasDecl(ProcessingInstructionImpl, "call_getAttribute"),
        .call_getAttributeNames = @hasDecl(ProcessingInstructionImpl, "call_getAttributeNames"),
        .call_removeAttribute = @hasDecl(ProcessingInstructionImpl, "call_removeAttribute"),
        .call_setAttribute = @hasDecl(ProcessingInstructionImpl, "call_setAttribute"),
        .call_constructor = @hasDecl(ProcessingInstructionImpl, "call_constructor"),
    };
};
