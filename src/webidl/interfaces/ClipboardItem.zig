//! Generated from: clipboard-apis.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const ClipboardItemImpl = @import("impls").ClipboardItem;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const ClipboardItemOptions = @import("dictionaries").ClipboardItemOptions;
const PresentationStyle = @import("enums").PresentationStyle;
const Blob = @import("interfaces").Blob;
const DOMString = @import("typedefs").DOMString;

pub const ClipboardItem = struct {
    pub const Meta = struct {
        pub const name = "ClipboardItem";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "SecureContext" },
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("ClipboardItem", implemented, .{
            .{ "presentationStyle", "get_presentationStyle", null },
            .{ "types", "get_types", null },
        });

        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and
        /// the binding gives each isolated world a frozen array of its own.
        pub const frozen_array_attributes = .{
            "types",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getType", "call_getType", 1 },
        });

        /// Static method binding hints for V8Interface (JS name, Zig function name, arity)
        pub const static_methods = webidl.exposure.operations(implemented, .{
            .{ "supports", "call_static_supports", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getType",
            "supports",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("ClipboardItem", implemented, .{
            .{ "presentationStyle", "get_presentationStyle", null },
            .{ "types", "get_types", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("ClipboardItem", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*ClipboardItemImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_presentationStyle = if (implemented.get_presentationStyle) &get_presentationStyle else null,
        .get_types = if (implemented.get_types) &get_types else null,

        .call_getType = if (implemented.call_getType) &call_getType else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("ClipboardItem has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(ClipboardItemImpl, "init") and @hasDecl(ClipboardItemImpl, "initOwn")) @compileError("ClipboardItemImpl defines both init and initOwn");
        if (comptime @hasDecl(ClipboardItemImpl, "init")) return ClipboardItemImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(ClipboardItemImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try ClipboardItemImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(ClipboardItemImpl, "init")) return false;
        if (comptime @hasDecl(ClipboardItemImpl, "construction_args")) {
            inline for (ClipboardItemImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(ClipboardItemImpl, "deinit") and @hasDecl(ClipboardItemImpl, "deinitOwn")) @compileError("ClipboardItemImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(ClipboardItemImpl, "deinit")) return ClipboardItemImpl.deinit(instance);
        if (comptime @hasDecl(ClipboardItemImpl, "deinitOwn")) ClipboardItemImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "ClipboardItem")) {
            if (comptime @hasDecl(impls.ClipboardItem, "installHooks")) impls.ClipboardItem.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, items: runtime.JSValue, options: webidl.Opt(ClipboardItemOptions)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("ClipboardItemImpl declares no call_constructor: ClipboardItem's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(ClipboardItemImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try ClipboardItemImpl.call_constructor(instance, items, options);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try ClipboardItemImpl.call_constructor(ctx, items, options);
        }
    }

    pub fn get_presentationStyle(instance: *runtime.Instance) anyerror!PresentationStyle {
        if (comptime !implemented.get_presentationStyle) @compileError("ClipboardItemImpl declares no get_presentationStyle: ClipboardItem.presentationStyle is not implemented");
        return try ClipboardItemImpl.get_presentationStyle(instance);
    }

    pub fn get_types(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_types) @compileError("ClipboardItemImpl declares no get_types: ClipboardItem.types is not implemented");
        return try ClipboardItemImpl.get_types(instance);
    }

    pub fn call_getType(instance: *runtime.Instance, @"type": runtime.DOMString) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getType) @compileError("ClipboardItemImpl declares no call_getType: ClipboardItem.getType is not implemented");

        return try ClipboardItemImpl.call_getType(instance, @"type");
    }

    pub fn call_static_supports(instance: *runtime.Instance, @"type": runtime.DOMString) anyerror!bool {
        if (comptime !implemented.call_static_supports) @compileError("ClipboardItemImpl declares no call_static_supports: ClipboardItem.supports is not implemented");

        return try ClipboardItemImpl.call_static_supports(instance, @"type");
    }

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_getType",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_presentationStyle = @hasDecl(ClipboardItemImpl, "get_presentationStyle"),
        .get_types = @hasDecl(ClipboardItemImpl, "get_types"),
        .call_getType = @hasDecl(ClipboardItemImpl, "call_getType"),
        .call_static_supports = @hasDecl(ClipboardItemImpl, "call_static_supports"),
        .call_constructor = @hasDecl(ClipboardItemImpl, "call_constructor"),
    };
};
