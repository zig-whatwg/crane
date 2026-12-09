//! Generated from: css-typed-om.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CSSMatrixComponentImpl = @import("impls").CSSMatrixComponent;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const CSSTransformComponent = @import("interfaces").CSSTransformComponent;
const DOMMatrixReadOnly = @import("interfaces").DOMMatrixReadOnly;
const CSSMatrixComponentOptions = @import("dictionaries").CSSMatrixComponentOptions;
const DOMMatrix = @import("interfaces").DOMMatrix;
const DOMString = @import("typedefs").DOMString;

pub const CSSMatrixComponent = struct {
    pub const Meta = struct {
        pub const name = "CSSMatrixComponent";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = CSSTransformComponent.State;
        pub const ParentInterface = CSSTransformComponent;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker", "PaintWorklet", "LayoutWorklet" } } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
            .PaintWorklet = true,
            .LayoutWorklet = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("CSSMatrixComponent", implemented, .{
            .{ "matrix", "get_matrix", "set_matrix" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "toMatrix",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CSSMatrixComponent", implemented, .{
            .{ "matrix", "get_matrix", "set_matrix" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CSSMatrixComponent", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CSSMatrixComponentImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_matrix = if (implemented.get_matrix) &get_matrix else null,

        .set_matrix = if (implemented.set_matrix) &set_matrix else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("CSSMatrixComponent has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(CSSMatrixComponentImpl, "init") and @hasDecl(CSSMatrixComponentImpl, "initOwn")) @compileError("CSSMatrixComponentImpl defines both init and initOwn");
        if (comptime @hasDecl(CSSMatrixComponentImpl, "init")) return CSSMatrixComponentImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(CSSMatrixComponentImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try CSSMatrixComponentImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(CSSMatrixComponentImpl, "init")) return false;
        if (comptime @hasDecl(CSSMatrixComponentImpl, "construction_args")) {
            inline for (CSSMatrixComponentImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(CSSMatrixComponentImpl, "deinit") and @hasDecl(CSSMatrixComponentImpl, "deinitOwn")) @compileError("CSSMatrixComponentImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(CSSMatrixComponentImpl, "deinit")) return CSSMatrixComponentImpl.deinit(instance);
        if (comptime @hasDecl(CSSMatrixComponentImpl, "deinitOwn")) CSSMatrixComponentImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CSSMatrixComponent")) {
            if (comptime @hasDecl(impls.CSSMatrixComponent, "installHooks")) impls.CSSMatrixComponent.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, matrix: *runtime.Instance, options: webidl.Opt(CSSMatrixComponentOptions)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("CSSMatrixComponentImpl declares no call_constructor: CSSMatrixComponent's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(CSSMatrixComponentImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try CSSMatrixComponentImpl.call_constructor(instance, matrix, options);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try CSSMatrixComponentImpl.call_constructor(ctx, matrix, options);
        }
    }

    /// WebIDL interface types: the interface each interface-typed constructor
    /// argument converts to (ConstructorArgs variant - "" for a sole
    /// constructor -, argument index, interface).
    pub const constructor_interface_arguments = .{
        .{ "", 0, "DOMMatrixReadOnly" },
    };

    pub fn get_matrix(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_matrix) @compileError("CSSMatrixComponentImpl declares no get_matrix: CSSMatrixComponent.matrix is not implemented");
        return try CSSMatrixComponentImpl.get_matrix(instance);
    }

    pub fn set_matrix(instance: *runtime.Instance, value: *runtime.Instance) anyerror!void {
        if (comptime !implemented.set_matrix) @compileError("CSSMatrixComponentImpl declares no set_matrix: CSSMatrixComponent.matrix is not implemented");
        try CSSMatrixComponentImpl.set_matrix(instance, value);
    }

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "set_matrix", 0, "DOMMatrix" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_matrix = @hasDecl(CSSMatrixComponentImpl, "get_matrix"),
        .set_matrix = @hasDecl(CSSMatrixComponentImpl, "set_matrix"),
        .call_constructor = @hasDecl(CSSMatrixComponentImpl, "call_constructor"),
    };
};
