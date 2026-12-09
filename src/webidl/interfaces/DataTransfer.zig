//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const DataTransferImpl = @import("impls").DataTransfer;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Element = @import("interfaces").Element;
const DataTransferItemList = @import("interfaces").DataTransferItemList;
const DOMString = @import("typedefs").DOMString;
const FileList = @import("interfaces").FileList;

pub const DataTransfer = struct {
    pub const Meta = struct {
        pub const name = "DataTransfer";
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
        pub const properties = webidl.exposure.attributes("DataTransfer", implemented, .{
            .{ "dropEffect", "get_dropEffect", "set_dropEffect" },
            .{ "effectAllowed", "get_effectAllowed", "set_effectAllowed" },
            .{ "items", "get_items", null },
            .{ "types", "get_types", null },
            .{ "files", "get_files", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "items",
            "files",
        };

        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and
        /// the binding gives each isolated world a frozen array of its own.
        pub const frozen_array_attributes = .{
            "types",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "setDragImage", "call_setDragImage", 3 },
            .{ "getData", "call_getData", 1 },
            .{ "setData", "call_setData", 2 },
            .{ "clearData", "call_clearData", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "setDragImage",
            "getData",
            "setData",
            "clearData",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("DataTransfer", implemented, .{
            .{ "dropEffect", "get_dropEffect", "set_dropEffect" },
            .{ "effectAllowed", "get_effectAllowed", "set_effectAllowed" },
            .{ "items", "get_items", null },
            .{ "types", "get_types", null },
            .{ "files", "get_files", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("DataTransfer", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_items: ?*runtime.Instance = null,
            cached_files: ?*runtime.Instance = null,
            _internal: ?*DataTransferImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_dropEffect = if (implemented.get_dropEffect) &get_dropEffect else null,
        .get_effectAllowed = if (implemented.get_effectAllowed) &get_effectAllowed else null,
        .get_files = if (implemented.get_files) &get_files else null,
        .get_items = if (implemented.get_items) &get_items else null,
        .get_types = if (implemented.get_types) &get_types else null,

        .set_dropEffect = if (implemented.set_dropEffect) &set_dropEffect else null,
        .set_effectAllowed = if (implemented.set_effectAllowed) &set_effectAllowed else null,

        .call_clearData = if (implemented.call_clearData) &call_clearData else null,
        .call_getData = if (implemented.call_getData) &call_getData else null,
        .call_setData = if (implemented.call_setData) &call_setData else null,
        .call_setDragImage = if (implemented.call_setDragImage) &call_setDragImage else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("DataTransfer has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(DataTransferImpl, "init") and @hasDecl(DataTransferImpl, "initOwn")) @compileError("DataTransferImpl defines both init and initOwn");
        if (comptime @hasDecl(DataTransferImpl, "init")) return DataTransferImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(DataTransferImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try DataTransferImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(DataTransferImpl, "init")) return false;
        if (comptime @hasDecl(DataTransferImpl, "construction_args")) {
            inline for (DataTransferImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(DataTransferImpl, "deinit") and @hasDecl(DataTransferImpl, "deinitOwn")) @compileError("DataTransferImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(DataTransferImpl, "deinit")) return DataTransferImpl.deinit(instance);
        if (comptime @hasDecl(DataTransferImpl, "deinitOwn")) DataTransferImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "DataTransfer")) {
            if (comptime @hasDecl(impls.DataTransfer, "installHooks")) impls.DataTransfer.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("DataTransferImpl declares no call_constructor: DataTransfer's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(DataTransferImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try DataTransferImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try DataTransferImpl.call_constructor(ctx);
        }
    }

    pub fn get_dropEffect(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_dropEffect) @compileError("DataTransferImpl declares no get_dropEffect: DataTransfer.dropEffect is not implemented");
        return try DataTransferImpl.get_dropEffect(instance);
    }

    pub fn set_dropEffect(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_dropEffect) @compileError("DataTransferImpl declares no set_dropEffect: DataTransfer.dropEffect is not implemented");
        try DataTransferImpl.set_dropEffect(instance, value);
    }

    pub fn get_effectAllowed(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_effectAllowed) @compileError("DataTransferImpl declares no get_effectAllowed: DataTransfer.effectAllowed is not implemented");
        return try DataTransferImpl.get_effectAllowed(instance);
    }

    pub fn set_effectAllowed(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_effectAllowed) @compileError("DataTransferImpl declares no set_effectAllowed: DataTransfer.effectAllowed is not implemented");
        try DataTransferImpl.set_effectAllowed(instance, value);
    }

    /// Extended attributes: [SameObject]
    pub fn get_items(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_items) @compileError("DataTransferImpl declares no get_items: DataTransfer.items is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_items) |cached| {
            return cached;
        }
        const value = try DataTransferImpl.get_items(instance);
        try @import("dom").same_object_cache.made(instance, value, "items", .impl_keeps);
        state.own.cached_items = value;
        return value;
    }

    pub fn get_types(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_types) @compileError("DataTransferImpl declares no get_types: DataTransfer.types is not implemented");
        return try DataTransferImpl.get_types(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_files(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_files) @compileError("DataTransferImpl declares no get_files: DataTransfer.files is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_files) |cached| {
            return cached;
        }
        const value = try DataTransferImpl.get_files(instance);
        try @import("dom").same_object_cache.made(instance, value, "files", .impl_keeps);
        state.own.cached_files = value;
        return value;
    }

    pub fn call_getData(instance: *runtime.Instance, format: runtime.DOMString) anyerror!runtime.DOMString {
        if (comptime !implemented.call_getData) @compileError("DataTransferImpl declares no call_getData: DataTransfer.getData is not implemented");

        return try DataTransferImpl.call_getData(instance, format);
    }

    pub fn call_clearData(instance: *runtime.Instance, format: webidl.Opt(runtime.DOMString)) anyerror!void {
        if (comptime !implemented.call_clearData) @compileError("DataTransferImpl declares no call_clearData: DataTransfer.clearData is not implemented");

        return try DataTransferImpl.call_clearData(instance, format);
    }

    pub fn call_setData(instance: *runtime.Instance, format: runtime.DOMString, data: runtime.DOMString) anyerror!void {
        if (comptime !implemented.call_setData) @compileError("DataTransferImpl declares no call_setData: DataTransfer.setData is not implemented");

        return try DataTransferImpl.call_setData(instance, format, data);
    }

    pub fn call_setDragImage(instance: *runtime.Instance, image: *runtime.Instance, x: i32, y: i32) anyerror!void {
        if (comptime !implemented.call_setDragImage) @compileError("DataTransferImpl declares no call_setDragImage: DataTransfer.setDragImage is not implemented");

        return try DataTransferImpl.call_setDragImage(instance, image, x, y);
    }

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_setDragImage", 0, "Element" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_dropEffect = @hasDecl(DataTransferImpl, "get_dropEffect"),
        .set_dropEffect = @hasDecl(DataTransferImpl, "set_dropEffect"),
        .get_effectAllowed = @hasDecl(DataTransferImpl, "get_effectAllowed"),
        .set_effectAllowed = @hasDecl(DataTransferImpl, "set_effectAllowed"),
        .get_items = @hasDecl(DataTransferImpl, "get_items"),
        .get_types = @hasDecl(DataTransferImpl, "get_types"),
        .get_files = @hasDecl(DataTransferImpl, "get_files"),
        .call_getData = @hasDecl(DataTransferImpl, "call_getData"),
        .call_clearData = @hasDecl(DataTransferImpl, "call_clearData"),
        .call_setData = @hasDecl(DataTransferImpl, "call_setData"),
        .call_setDragImage = @hasDecl(DataTransferImpl, "call_setDragImage"),
        .call_constructor = @hasDecl(DataTransferImpl, "call_constructor"),
    };
};
