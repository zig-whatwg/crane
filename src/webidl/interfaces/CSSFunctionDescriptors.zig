//! Generated from: css-mixins.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CSSFunctionDescriptorsImpl = @import("impls").CSSFunctionDescriptors;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const CSSStyleDeclaration = @import("interfaces").CSSStyleDeclaration;
const CSSOMString = @import("typedefs").CSSOMString;
const CSSRule = @import("interfaces").CSSRule;

pub const CSSFunctionDescriptors = struct {
    pub const Meta = struct {
        pub const name = "CSSFunctionDescriptors";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = CSSStyleDeclaration.State;
        pub const ParentInterface = CSSStyleDeclaration;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("CSSFunctionDescriptors", implemented, .{
            .{ "result", "get_result", "set_result" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "item",
            "getPropertyValue",
            "getPropertyPriority",
            "setProperty",
            "removeProperty",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CSSFunctionDescriptors", implemented, .{
            .{ "result", "get_result", "set_result" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CSSFunctionDescriptors", implemented, .{});

        pub const has_constructor = false;

        /// WebIDL 2.5.6 special operations, own or inherited (the derived-most):
        /// the function that runs each. The binding installs indexed and named
        /// property handlers from this table (webidl.SpecialOperations).
        pub const special_operations: webidl.SpecialOperations = .{
            .indexed_getter = .{ .function = "call_item" },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CSSFunctionDescriptorsImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_result = if (implemented.get_result) &get_result else null,

        .set_result = if (implemented.set_result) &set_result else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("CSSFunctionDescriptors has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(CSSFunctionDescriptorsImpl, "init") and @hasDecl(CSSFunctionDescriptorsImpl, "initOwn")) @compileError("CSSFunctionDescriptorsImpl defines both init and initOwn");
        if (comptime @hasDecl(CSSFunctionDescriptorsImpl, "init")) return CSSFunctionDescriptorsImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(CSSFunctionDescriptorsImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try CSSFunctionDescriptorsImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(CSSFunctionDescriptorsImpl, "init")) return false;
        if (comptime @hasDecl(CSSFunctionDescriptorsImpl, "construction_args")) {
            inline for (CSSFunctionDescriptorsImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(CSSFunctionDescriptorsImpl, "deinit") and @hasDecl(CSSFunctionDescriptorsImpl, "deinitOwn")) @compileError("CSSFunctionDescriptorsImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(CSSFunctionDescriptorsImpl, "deinit")) return CSSFunctionDescriptorsImpl.deinit(instance);
        if (comptime @hasDecl(CSSFunctionDescriptorsImpl, "deinitOwn")) CSSFunctionDescriptorsImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CSSFunctionDescriptors")) {
            if (comptime @hasDecl(impls.CSSFunctionDescriptors, "installHooks")) impls.CSSFunctionDescriptors.installHooks();
        }
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_result(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_result) @compileError("CSSFunctionDescriptorsImpl declares no get_result: CSSFunctionDescriptors.result is not implemented");
        return try CSSFunctionDescriptorsImpl.get_result(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_result(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_result) @compileError("CSSFunctionDescriptorsImpl declares no set_result: CSSFunctionDescriptors.result is not implemented");
        try CSSFunctionDescriptorsImpl.set_result(instance, value);
    }

    /// WebIDL [LegacyNullToEmptyString]: the values null converts to "" for
    /// (bit i = argument i; an attribute setter's value is bit 0).
    pub const legacy_null_to_empty = .{
        .{ "set_result", 0b1 },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_result = false, // CSSFunctionDescriptorsImpl.get_result is a NotImplemented stub
        .set_result = false, // CSSFunctionDescriptorsImpl.set_result is a NotImplemented stub
    };

    pub const call_item = CSSStyleDeclaration.call_item;

    pub const get_length = CSSStyleDeclaration.get_length;
};
