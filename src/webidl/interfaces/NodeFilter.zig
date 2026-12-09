//! Generated from: dom.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const NodeFilterImpl = @import("impls").NodeFilter;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Node = @import("interfaces").Node;

pub const NodeFilter = struct {
    pub const Meta = struct {
        pub const name = "NodeFilter";
        pub const is_mixin = false;
        pub const is_callback_interface = true;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("NodeFilter", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "acceptNode", "call_acceptNode", 1 },
        });

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "FILTER_ACCEPT", "get_FILTER_ACCEPT" },
            .{ "FILTER_REJECT", "get_FILTER_REJECT" },
            .{ "FILTER_SKIP", "get_FILTER_SKIP" },
            .{ "SHOW_ALL", "get_SHOW_ALL" },
            .{ "SHOW_ELEMENT", "get_SHOW_ELEMENT" },
            .{ "SHOW_ATTRIBUTE", "get_SHOW_ATTRIBUTE" },
            .{ "SHOW_TEXT", "get_SHOW_TEXT" },
            .{ "SHOW_CDATA_SECTION", "get_SHOW_CDATA_SECTION" },
            .{ "SHOW_ENTITY_REFERENCE", "get_SHOW_ENTITY_REFERENCE" },
            .{ "SHOW_ENTITY", "get_SHOW_ENTITY" },
            .{ "SHOW_PROCESSING_INSTRUCTION", "get_SHOW_PROCESSING_INSTRUCTION" },
            .{ "SHOW_COMMENT", "get_SHOW_COMMENT" },
            .{ "SHOW_DOCUMENT", "get_SHOW_DOCUMENT" },
            .{ "SHOW_DOCUMENT_TYPE", "get_SHOW_DOCUMENT_TYPE" },
            .{ "SHOW_DOCUMENT_FRAGMENT", "get_SHOW_DOCUMENT_FRAGMENT" },
            .{ "SHOW_NOTATION", "get_SHOW_NOTATION" },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "acceptNode",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("NodeFilter", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("NodeFilter", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*NodeFilterImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const unsigned short FILTER_ACCEPT = 1;
    pub fn get_FILTER_ACCEPT() u16 {
        return 1;
    }

    /// WebIDL constant: const unsigned short FILTER_REJECT = 2;
    pub fn get_FILTER_REJECT() u16 {
        return 2;
    }

    /// WebIDL constant: const unsigned short FILTER_SKIP = 3;
    pub fn get_FILTER_SKIP() u16 {
        return 3;
    }

    /// WebIDL constant: const unsigned long SHOW_ALL = 4294967295;
    pub fn get_SHOW_ALL() u32 {
        return 4294967295;
    }

    /// WebIDL constant: const unsigned long SHOW_ELEMENT = 1;
    pub fn get_SHOW_ELEMENT() u32 {
        return 1;
    }

    /// WebIDL constant: const unsigned long SHOW_ATTRIBUTE = 2;
    pub fn get_SHOW_ATTRIBUTE() u32 {
        return 2;
    }

    /// WebIDL constant: const unsigned long SHOW_TEXT = 4;
    pub fn get_SHOW_TEXT() u32 {
        return 4;
    }

    /// WebIDL constant: const unsigned long SHOW_CDATA_SECTION = 8;
    pub fn get_SHOW_CDATA_SECTION() u32 {
        return 8;
    }

    /// WebIDL constant: const unsigned long SHOW_ENTITY_REFERENCE = 16;
    pub fn get_SHOW_ENTITY_REFERENCE() u32 {
        return 16;
    }

    /// WebIDL constant: const unsigned long SHOW_ENTITY = 32;
    pub fn get_SHOW_ENTITY() u32 {
        return 32;
    }

    /// WebIDL constant: const unsigned long SHOW_PROCESSING_INSTRUCTION = 64;
    pub fn get_SHOW_PROCESSING_INSTRUCTION() u32 {
        return 64;
    }

    /// WebIDL constant: const unsigned long SHOW_COMMENT = 128;
    pub fn get_SHOW_COMMENT() u32 {
        return 128;
    }

    /// WebIDL constant: const unsigned long SHOW_DOCUMENT = 256;
    pub fn get_SHOW_DOCUMENT() u32 {
        return 256;
    }

    /// WebIDL constant: const unsigned long SHOW_DOCUMENT_TYPE = 512;
    pub fn get_SHOW_DOCUMENT_TYPE() u32 {
        return 512;
    }

    /// WebIDL constant: const unsigned long SHOW_DOCUMENT_FRAGMENT = 1024;
    pub fn get_SHOW_DOCUMENT_FRAGMENT() u32 {
        return 1024;
    }

    /// WebIDL constant: const unsigned long SHOW_NOTATION = 2048;
    pub fn get_SHOW_NOTATION() u32 {
        return 2048;
    }

    const delegates = .{
        .get_FILTER_ACCEPT = &get_FILTER_ACCEPT,
        .get_FILTER_REJECT = &get_FILTER_REJECT,
        .get_FILTER_SKIP = &get_FILTER_SKIP,
        .get_SHOW_ALL = &get_SHOW_ALL,
        .get_SHOW_ATTRIBUTE = &get_SHOW_ATTRIBUTE,
        .get_SHOW_CDATA_SECTION = &get_SHOW_CDATA_SECTION,
        .get_SHOW_COMMENT = &get_SHOW_COMMENT,
        .get_SHOW_DOCUMENT = &get_SHOW_DOCUMENT,
        .get_SHOW_DOCUMENT_FRAGMENT = &get_SHOW_DOCUMENT_FRAGMENT,
        .get_SHOW_DOCUMENT_TYPE = &get_SHOW_DOCUMENT_TYPE,
        .get_SHOW_ELEMENT = &get_SHOW_ELEMENT,
        .get_SHOW_ENTITY = &get_SHOW_ENTITY,
        .get_SHOW_ENTITY_REFERENCE = &get_SHOW_ENTITY_REFERENCE,
        .get_SHOW_NOTATION = &get_SHOW_NOTATION,
        .get_SHOW_PROCESSING_INSTRUCTION = &get_SHOW_PROCESSING_INSTRUCTION,
        .get_SHOW_TEXT = &get_SHOW_TEXT,

        .call_acceptNode = if (implemented.call_acceptNode) &call_acceptNode else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("NodeFilter has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(NodeFilterImpl, "init") and @hasDecl(NodeFilterImpl, "initOwn")) @compileError("NodeFilterImpl defines both init and initOwn");
        if (comptime @hasDecl(NodeFilterImpl, "init")) return NodeFilterImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(NodeFilterImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try NodeFilterImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(NodeFilterImpl, "init")) return false;
        if (comptime @hasDecl(NodeFilterImpl, "construction_args")) {
            inline for (NodeFilterImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(NodeFilterImpl, "deinit") and @hasDecl(NodeFilterImpl, "deinitOwn")) @compileError("NodeFilterImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(NodeFilterImpl, "deinit")) return NodeFilterImpl.deinit(instance);
        if (comptime @hasDecl(NodeFilterImpl, "deinitOwn")) NodeFilterImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "NodeFilter")) {
            if (comptime @hasDecl(impls.NodeFilter, "installHooks")) impls.NodeFilter.installHooks();
        }
    }

    pub fn call_acceptNode(instance: *runtime.Instance, node: *runtime.Instance) anyerror!u16 {
        if (comptime !implemented.call_acceptNode) @compileError("NodeFilterImpl declares no call_acceptNode: NodeFilter.acceptNode is not implemented");

        return try NodeFilterImpl.call_acceptNode(instance, node);
    }

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_acceptNode", 0, "Node" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_acceptNode = false, // NodeFilterImpl.call_acceptNode is a NotImplemented stub
    };

    const engine = @import("engine");

    /// WebIDL 3.11 "call a user object's operation" for `acceptNode`.
    pub fn invoke_acceptNode(
        realm: engine.Context,
        callback: *const engine.CallbackInterface,
        this_arg: engine.CallbackThis,
        node: *runtime.Instance,
        behavior: engine.ExceptionBehavior,
        allocator: std.mem.Allocator,
    ) engine.Error!engine.Returned(u16) {
        return engine.callUserObjectOperationAs(u16, .{ .identifier = "NodeFilter" }, realm, callback, "acceptNode", this_arg, .{node}, behavior, allocator);
    }
};
