//! Generated from: dom.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const XPathResultImpl = @import("impls").XPathResult;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Node = @import("interfaces").Node;
const DOMString = @import("typedefs").DOMString;

pub const XPathResult = struct {
    pub const Meta = struct {
        pub const name = "XPathResult";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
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
        pub const properties = webidl.exposure.attributes("XPathResult", implemented, .{
            .{ "resultType", "get_resultType", null },
            .{ "numberValue", "get_numberValue", null },
            .{ "stringValue", "get_stringValue", null },
            .{ "booleanValue", "get_booleanValue", null },
            .{ "singleNodeValue", "get_singleNodeValue", null },
            .{ "invalidIteratorState", "get_invalidIteratorState", null },
            .{ "snapshotLength", "get_snapshotLength", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "iterateNext", "call_iterateNext", 0 },
            .{ "snapshotItem", "call_snapshotItem", 1 },
        });

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "ANY_TYPE", "get_ANY_TYPE" },
            .{ "NUMBER_TYPE", "get_NUMBER_TYPE" },
            .{ "STRING_TYPE", "get_STRING_TYPE" },
            .{ "BOOLEAN_TYPE", "get_BOOLEAN_TYPE" },
            .{ "UNORDERED_NODE_ITERATOR_TYPE", "get_UNORDERED_NODE_ITERATOR_TYPE" },
            .{ "ORDERED_NODE_ITERATOR_TYPE", "get_ORDERED_NODE_ITERATOR_TYPE" },
            .{ "UNORDERED_NODE_SNAPSHOT_TYPE", "get_UNORDERED_NODE_SNAPSHOT_TYPE" },
            .{ "ORDERED_NODE_SNAPSHOT_TYPE", "get_ORDERED_NODE_SNAPSHOT_TYPE" },
            .{ "ANY_UNORDERED_NODE_TYPE", "get_ANY_UNORDERED_NODE_TYPE" },
            .{ "FIRST_ORDERED_NODE_TYPE", "get_FIRST_ORDERED_NODE_TYPE" },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "iterateNext",
            "snapshotItem",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("XPathResult", implemented, .{
            .{ "resultType", "get_resultType", null },
            .{ "numberValue", "get_numberValue", null },
            .{ "stringValue", "get_stringValue", null },
            .{ "booleanValue", "get_booleanValue", null },
            .{ "singleNodeValue", "get_singleNodeValue", null },
            .{ "invalidIteratorState", "get_invalidIteratorState", null },
            .{ "snapshotLength", "get_snapshotLength", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("XPathResult", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*XPathResultImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const unsigned short ANY_TYPE = 0;
    pub fn get_ANY_TYPE() u16 {
        return 0;
    }

    /// WebIDL constant: const unsigned short NUMBER_TYPE = 1;
    pub fn get_NUMBER_TYPE() u16 {
        return 1;
    }

    /// WebIDL constant: const unsigned short STRING_TYPE = 2;
    pub fn get_STRING_TYPE() u16 {
        return 2;
    }

    /// WebIDL constant: const unsigned short BOOLEAN_TYPE = 3;
    pub fn get_BOOLEAN_TYPE() u16 {
        return 3;
    }

    /// WebIDL constant: const unsigned short UNORDERED_NODE_ITERATOR_TYPE = 4;
    pub fn get_UNORDERED_NODE_ITERATOR_TYPE() u16 {
        return 4;
    }

    /// WebIDL constant: const unsigned short ORDERED_NODE_ITERATOR_TYPE = 5;
    pub fn get_ORDERED_NODE_ITERATOR_TYPE() u16 {
        return 5;
    }

    /// WebIDL constant: const unsigned short UNORDERED_NODE_SNAPSHOT_TYPE = 6;
    pub fn get_UNORDERED_NODE_SNAPSHOT_TYPE() u16 {
        return 6;
    }

    /// WebIDL constant: const unsigned short ORDERED_NODE_SNAPSHOT_TYPE = 7;
    pub fn get_ORDERED_NODE_SNAPSHOT_TYPE() u16 {
        return 7;
    }

    /// WebIDL constant: const unsigned short ANY_UNORDERED_NODE_TYPE = 8;
    pub fn get_ANY_UNORDERED_NODE_TYPE() u16 {
        return 8;
    }

    /// WebIDL constant: const unsigned short FIRST_ORDERED_NODE_TYPE = 9;
    pub fn get_FIRST_ORDERED_NODE_TYPE() u16 {
        return 9;
    }

    const delegates = .{
        .get_ANY_TYPE = &get_ANY_TYPE,
        .get_ANY_UNORDERED_NODE_TYPE = &get_ANY_UNORDERED_NODE_TYPE,
        .get_BOOLEAN_TYPE = &get_BOOLEAN_TYPE,
        .get_FIRST_ORDERED_NODE_TYPE = &get_FIRST_ORDERED_NODE_TYPE,
        .get_NUMBER_TYPE = &get_NUMBER_TYPE,
        .get_ORDERED_NODE_ITERATOR_TYPE = &get_ORDERED_NODE_ITERATOR_TYPE,
        .get_ORDERED_NODE_SNAPSHOT_TYPE = &get_ORDERED_NODE_SNAPSHOT_TYPE,
        .get_STRING_TYPE = &get_STRING_TYPE,
        .get_UNORDERED_NODE_ITERATOR_TYPE = &get_UNORDERED_NODE_ITERATOR_TYPE,
        .get_UNORDERED_NODE_SNAPSHOT_TYPE = &get_UNORDERED_NODE_SNAPSHOT_TYPE,
        .get_booleanValue = if (implemented.get_booleanValue) &get_booleanValue else null,
        .get_invalidIteratorState = if (implemented.get_invalidIteratorState) &get_invalidIteratorState else null,
        .get_numberValue = if (implemented.get_numberValue) &get_numberValue else null,
        .get_resultType = if (implemented.get_resultType) &get_resultType else null,
        .get_singleNodeValue = if (implemented.get_singleNodeValue) &get_singleNodeValue else null,
        .get_snapshotLength = if (implemented.get_snapshotLength) &get_snapshotLength else null,
        .get_stringValue = if (implemented.get_stringValue) &get_stringValue else null,

        .call_iterateNext = if (implemented.call_iterateNext) &call_iterateNext else null,
        .call_snapshotItem = if (implemented.call_snapshotItem) &call_snapshotItem else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("XPathResult has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(XPathResultImpl, "init") and @hasDecl(XPathResultImpl, "initOwn")) @compileError("XPathResultImpl defines both init and initOwn");
        if (comptime @hasDecl(XPathResultImpl, "init")) return XPathResultImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(XPathResultImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try XPathResultImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(XPathResultImpl, "init")) return false;
        if (comptime @hasDecl(XPathResultImpl, "construction_args")) {
            inline for (XPathResultImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(XPathResultImpl, "deinit") and @hasDecl(XPathResultImpl, "deinitOwn")) @compileError("XPathResultImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(XPathResultImpl, "deinit")) return XPathResultImpl.deinit(instance);
        if (comptime @hasDecl(XPathResultImpl, "deinitOwn")) XPathResultImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "XPathResult")) {
            if (comptime @hasDecl(impls.XPathResult, "installHooks")) impls.XPathResult.installHooks();
        }
    }

    pub fn get_resultType(instance: *runtime.Instance) anyerror!u16 {
        if (comptime !implemented.get_resultType) @compileError("XPathResultImpl declares no get_resultType: XPathResult.resultType is not implemented");
        return try XPathResultImpl.get_resultType(instance);
    }

    pub fn get_numberValue(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_numberValue) @compileError("XPathResultImpl declares no get_numberValue: XPathResult.numberValue is not implemented");
        return try XPathResultImpl.get_numberValue(instance);
    }

    pub fn get_stringValue(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_stringValue) @compileError("XPathResultImpl declares no get_stringValue: XPathResult.stringValue is not implemented");
        return try XPathResultImpl.get_stringValue(instance);
    }

    pub fn get_booleanValue(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_booleanValue) @compileError("XPathResultImpl declares no get_booleanValue: XPathResult.booleanValue is not implemented");
        return try XPathResultImpl.get_booleanValue(instance);
    }

    pub fn get_singleNodeValue(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_singleNodeValue) @compileError("XPathResultImpl declares no get_singleNodeValue: XPathResult.singleNodeValue is not implemented");
        return try XPathResultImpl.get_singleNodeValue(instance);
    }

    pub fn get_invalidIteratorState(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_invalidIteratorState) @compileError("XPathResultImpl declares no get_invalidIteratorState: XPathResult.invalidIteratorState is not implemented");
        return try XPathResultImpl.get_invalidIteratorState(instance);
    }

    pub fn get_snapshotLength(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_snapshotLength) @compileError("XPathResultImpl declares no get_snapshotLength: XPathResult.snapshotLength is not implemented");
        return try XPathResultImpl.get_snapshotLength(instance);
    }

    pub fn call_iterateNext(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_iterateNext) @compileError("XPathResultImpl declares no call_iterateNext: XPathResult.iterateNext is not implemented");
        return try XPathResultImpl.call_iterateNext(instance);
    }

    pub fn call_snapshotItem(instance: *runtime.Instance, index: u32) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_snapshotItem) @compileError("XPathResultImpl declares no call_snapshotItem: XPathResult.snapshotItem is not implemented");

        return try XPathResultImpl.call_snapshotItem(instance, index);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_resultType = @hasDecl(XPathResultImpl, "get_resultType"),
        .get_numberValue = @hasDecl(XPathResultImpl, "get_numberValue"),
        .get_stringValue = @hasDecl(XPathResultImpl, "get_stringValue"),
        .get_booleanValue = @hasDecl(XPathResultImpl, "get_booleanValue"),
        .get_singleNodeValue = @hasDecl(XPathResultImpl, "get_singleNodeValue"),
        .get_invalidIteratorState = @hasDecl(XPathResultImpl, "get_invalidIteratorState"),
        .get_snapshotLength = @hasDecl(XPathResultImpl, "get_snapshotLength"),
        .call_iterateNext = @hasDecl(XPathResultImpl, "call_iterateNext"),
        .call_snapshotItem = @hasDecl(XPathResultImpl, "call_snapshotItem"),
    };
};
