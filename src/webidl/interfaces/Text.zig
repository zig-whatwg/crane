//! Generated from: dom.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const TextImpl = @import("impls").Text;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const CharacterData = @import("interfaces").CharacterData;
const GeometryUtils = @import("mixins").GeometryUtils;
const Slottable = @import("mixins").Slottable;
const Document = @import("interfaces").Document;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const HTMLSlotElement = @import("interfaces").HTMLSlotElement;
const DOMRectReadOnly = @import("interfaces").DOMRectReadOnly;
const DOMQuad = @import("interfaces").DOMQuad;
const SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions = @import("typedefs").SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions;
const DOMPointInit = @import("dictionaries").DOMPointInit;
const GeometryNode = @import("typedefs").GeometryNode;
const USVString = @import("typedefs").USVString;
const Element = @import("interfaces").Element;
const BoxQuadOptions = @import("dictionaries").BoxQuadOptions;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const TrustedHTMLOrDOMString = @import("typedefs").TrustedHTMLOrDOMString;
const EventListener = @import("interfaces").EventListener;
const WritableStream = @import("interfaces").WritableStream;
const ConvertCoordinateOptions = @import("dictionaries").ConvertCoordinateOptions;
const SetHTMLOptions = @import("dictionaries").SetHTMLOptions;
const DOMQuadInit = @import("dictionaries").DOMQuadInit;
const Node = @import("interfaces").Node;
const NodeList = @import("interfaces").NodeList;
const Observable = @import("interfaces").Observable;
const DOMPoint = @import("interfaces").DOMPoint;
const Event = @import("interfaces").Event;
const GetRootNodeOptions = @import("dictionaries").GetRootNodeOptions;
const DOMString = @import("typedefs").DOMString;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;

pub const Text = struct {
    pub const Meta = struct {
        pub const name = "Text";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = CharacterData.State;
        pub const ParentInterface = CharacterData;
        pub const MixinTypes = &.{
            GeometryUtils,
            Slottable,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("Text", implemented, .{
            .{ "wholeText", "get_wholeText", null },
            .{ "assignedSlot", "get_assignedSlot", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "splitText", "call_splitText", 1 },
            .{ "getBoxQuads", "call_getBoxQuads", 0 },
            .{ "convertQuadFromNode", "call_convertQuadFromNode", 2 },
            .{ "convertRectFromNode", "call_convertRectFromNode", 2 },
            .{ "convertPointFromNode", "call_convertPointFromNode", 2 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "splitText",
            "getBoxQuads",
            "convertQuadFromNode",
            "convertRectFromNode",
            "convertPointFromNode",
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
        pub const eager_properties = webidl.exposure.attributes("Text", implemented, .{
            .{ "wholeText", "get_wholeText", null },
            .{ "assignedSlot", "get_assignedSlot", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("Text", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*TextImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_assignedSlot = if (implemented.get_assignedSlot) &get_assignedSlot else null,
        .get_wholeText = if (implemented.get_wholeText) &get_wholeText else null,

        .call_convertPointFromNode = if (implemented.call_convertPointFromNode) &call_convertPointFromNode else null,
        .call_convertQuadFromNode = if (implemented.call_convertQuadFromNode) &call_convertQuadFromNode else null,
        .call_convertRectFromNode = if (implemented.call_convertRectFromNode) &call_convertRectFromNode else null,
        .call_getBoxQuads = if (implemented.call_getBoxQuads) &call_getBoxQuads else null,
        .call_splitText = if (implemented.call_splitText) &call_splitText else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("Text has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(TextImpl, "init") and @hasDecl(TextImpl, "initOwn")) @compileError("TextImpl defines both init and initOwn");
        if (comptime @hasDecl(TextImpl, "init")) return TextImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(TextImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try TextImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(TextImpl, "init")) return false;
        if (comptime @hasDecl(TextImpl, "construction_args")) {
            inline for (TextImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(TextImpl, "deinit") and @hasDecl(TextImpl, "deinitOwn")) @compileError("TextImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(TextImpl, "deinit")) return TextImpl.deinit(instance);
        if (comptime @hasDecl(TextImpl, "deinitOwn")) TextImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "Text")) {
            if (comptime @hasDecl(impls.Text, "installHooks")) impls.Text.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, data: webidl.Opt(runtime.DOMString)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("TextImpl declares no call_constructor: Text's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(TextImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try TextImpl.call_constructor(instance, data);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try TextImpl.call_constructor(ctx, data);
        }
    }

    pub fn get_wholeText(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_wholeText) @compileError("TextImpl declares no get_wholeText: Text.wholeText is not implemented");
        return try TextImpl.get_wholeText(instance);
    }

    pub const get_assignedSlot = mixins.Slottable.get_assignedSlot;

    pub const call_convertQuadFromNode = mixins.GeometryUtils.call_convertQuadFromNode;

    pub const call_convertRectFromNode = mixins.GeometryUtils.call_convertRectFromNode;

    /// Extended attributes: [NewObject]
    pub fn call_splitText(instance: *runtime.Instance, offset: u32) anyerror!*runtime.Instance {
        if (comptime !implemented.call_splitText) @compileError("TextImpl declares no call_splitText: Text.splitText is not implemented");
        // [NewObject] - Caller owns the returned object

        return try TextImpl.call_splitText(instance, offset);
    }

    pub const call_getBoxQuads = mixins.GeometryUtils.call_getBoxQuads;

    pub const call_convertPointFromNode = mixins.GeometryUtils.call_convertPointFromNode;

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_convertRectFromNode", 0, "DOMRectReadOnly" },
    };

    /// WebIDL [NewObject] operations: a new platform object per call, which
    /// the binding frees itself when it cannot wrap it.
    pub const new_object_operations = .{
        "call_splitText",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_wholeText = @hasDecl(TextImpl, "get_wholeText"),
        .get_assignedSlot = mixins.Slottable.implemented.get_assignedSlot,
        .call_convertQuadFromNode = mixins.GeometryUtils.implemented.call_convertQuadFromNode,
        .call_convertRectFromNode = mixins.GeometryUtils.implemented.call_convertRectFromNode,
        .call_splitText = @hasDecl(TextImpl, "call_splitText"),
        .call_getBoxQuads = mixins.GeometryUtils.implemented.call_getBoxQuads,
        .call_convertPointFromNode = mixins.GeometryUtils.implemented.call_convertPointFromNode,
        .call_constructor = @hasDecl(TextImpl, "call_constructor"),
    };
};
