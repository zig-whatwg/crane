//! Generated from: SVG.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SVGStringListImpl = @import("impls").SVGStringList;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMString = @import("typedefs").DOMString;

pub const SVGStringList = struct {
    pub const Meta = struct {
        pub const name = "SVGStringList";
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
        pub const properties = webidl.exposure.attributes("SVGStringList", implemented, .{
            .{ "length", "get_length", null },
            .{ "numberOfItems", "get_numberOfItems", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "clear", "call_clear", 0 },
            .{ "initialize", "call_initialize", 1 },
            .{ "getItem", "call_getItem", 1 },
            .{ "insertItemBefore", "call_insertItemBefore", 2 },
            .{ "replaceItem", "call_replaceItem", 2 },
            .{ "removeItem", "call_removeItem", 1 },
            .{ "appendItem", "call_appendItem", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "clear",
            "initialize",
            "getItem",
            "insertItemBefore",
            "replaceItem",
            "removeItem",
            "appendItem",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("SVGStringList", implemented, .{
            .{ "length", "get_length", null },
            .{ "numberOfItems", "get_numberOfItems", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("SVGStringList", implemented, .{});

        pub const has_constructor = false;

        /// WebIDL 2.5.6 special operations, own or inherited (the derived-most):
        /// the function that runs each. The binding installs indexed and named
        /// property handlers from this table (webidl.SpecialOperations).
        pub const special_operations: webidl.SpecialOperations = .{
            .indexed_getter = .{ .function = "call_getItem" },
            .indexed_setter = .{ .function = "call_setter", .implemented = @hasDecl(SVGStringListImpl, "call_setter") },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*SVGStringListImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_length = if (implemented.get_length) &get_length else null,
        .get_numberOfItems = if (implemented.get_numberOfItems) &get_numberOfItems else null,

        .call_appendItem = if (implemented.call_appendItem) &call_appendItem else null,
        .call_clear = if (implemented.call_clear) &call_clear else null,
        .call_getItem = if (implemented.call_getItem) &call_getItem else null,
        .call_initialize = if (implemented.call_initialize) &call_initialize else null,
        .call_insertItemBefore = if (implemented.call_insertItemBefore) &call_insertItemBefore else null,
        .call_removeItem = if (implemented.call_removeItem) &call_removeItem else null,
        .call_replaceItem = if (implemented.call_replaceItem) &call_replaceItem else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("SVGStringList has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(SVGStringListImpl, "init") and @hasDecl(SVGStringListImpl, "initOwn")) @compileError("SVGStringListImpl defines both init and initOwn");
        if (comptime @hasDecl(SVGStringListImpl, "init")) return SVGStringListImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(SVGStringListImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try SVGStringListImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(SVGStringListImpl, "init")) return false;
        if (comptime @hasDecl(SVGStringListImpl, "construction_args")) {
            inline for (SVGStringListImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(SVGStringListImpl, "deinit") and @hasDecl(SVGStringListImpl, "deinitOwn")) @compileError("SVGStringListImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(SVGStringListImpl, "deinit")) return SVGStringListImpl.deinit(instance);
        if (comptime @hasDecl(SVGStringListImpl, "deinitOwn")) SVGStringListImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "SVGStringList")) {
            if (comptime @hasDecl(impls.SVGStringList, "installHooks")) impls.SVGStringList.installHooks();
        }
    }

    pub fn get_length(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_length) @compileError("SVGStringListImpl declares no get_length: SVGStringList.length is not implemented");
        return try SVGStringListImpl.get_length(instance);
    }

    pub fn get_numberOfItems(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_numberOfItems) @compileError("SVGStringListImpl declares no get_numberOfItems: SVGStringList.numberOfItems is not implemented");
        return try SVGStringListImpl.get_numberOfItems(instance);
    }

    pub fn call_setter(instance: *runtime.Instance, index: u32, newItem: runtime.DOMString) anyerror!void {
        if (comptime @hasDecl(SVGStringListImpl, "call_setter")) {
            return try SVGStringListImpl.call_setter(instance, index, newItem);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_removeItem(instance: *runtime.Instance, index: u32) anyerror!runtime.DOMString {
        if (comptime !implemented.call_removeItem) @compileError("SVGStringListImpl declares no call_removeItem: SVGStringList.removeItem is not implemented");

        return try SVGStringListImpl.call_removeItem(instance, index);
    }

    pub fn call_clear(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_clear) @compileError("SVGStringListImpl declares no call_clear: SVGStringList.clear is not implemented");
        return try SVGStringListImpl.call_clear(instance);
    }

    pub fn call_appendItem(instance: *runtime.Instance, newItem: runtime.DOMString) anyerror!runtime.DOMString {
        if (comptime !implemented.call_appendItem) @compileError("SVGStringListImpl declares no call_appendItem: SVGStringList.appendItem is not implemented");

        return try SVGStringListImpl.call_appendItem(instance, newItem);
    }

    pub fn call_insertItemBefore(instance: *runtime.Instance, newItem: runtime.DOMString, index: u32) anyerror!runtime.DOMString {
        if (comptime !implemented.call_insertItemBefore) @compileError("SVGStringListImpl declares no call_insertItemBefore: SVGStringList.insertItemBefore is not implemented");

        return try SVGStringListImpl.call_insertItemBefore(instance, newItem, index);
    }

    pub fn call_initialize(instance: *runtime.Instance, newItem: runtime.DOMString) anyerror!runtime.DOMString {
        if (comptime !implemented.call_initialize) @compileError("SVGStringListImpl declares no call_initialize: SVGStringList.initialize is not implemented");

        return try SVGStringListImpl.call_initialize(instance, newItem);
    }

    pub fn call_getItem(instance: *runtime.Instance, index: u32) anyerror!runtime.DOMString {
        if (comptime !implemented.call_getItem) @compileError("SVGStringListImpl declares no call_getItem: SVGStringList.getItem is not implemented");

        return try SVGStringListImpl.call_getItem(instance, index);
    }

    pub fn call_replaceItem(instance: *runtime.Instance, newItem: runtime.DOMString, index: u32) anyerror!runtime.DOMString {
        if (comptime !implemented.call_replaceItem) @compileError("SVGStringListImpl declares no call_replaceItem: SVGStringList.replaceItem is not implemented");

        return try SVGStringListImpl.call_replaceItem(instance, newItem, index);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_length = @hasDecl(SVGStringListImpl, "get_length"),
        .get_numberOfItems = @hasDecl(SVGStringListImpl, "get_numberOfItems"),
        .call_removeItem = @hasDecl(SVGStringListImpl, "call_removeItem"),
        .call_clear = @hasDecl(SVGStringListImpl, "call_clear"),
        .call_appendItem = @hasDecl(SVGStringListImpl, "call_appendItem"),
        .call_insertItemBefore = @hasDecl(SVGStringListImpl, "call_insertItemBefore"),
        .call_initialize = @hasDecl(SVGStringListImpl, "call_initialize"),
        .call_getItem = @hasDecl(SVGStringListImpl, "call_getItem"),
        .call_replaceItem = @hasDecl(SVGStringListImpl, "call_replaceItem"),
    };
};
