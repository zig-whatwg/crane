//! Generated from: css-parser-api.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CSSParserQualifiedRuleImpl = @import("impls").CSSParserQualifiedRule;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const CSSParserRule = @import("interfaces").CSSParserRule;
const CSSToken = @import("typedefs").CSSToken;
const CSSParserValue = @import("interfaces").CSSParserValue;
const DOMString = @import("typedefs").DOMString;

pub const CSSParserQualifiedRule = struct {
    pub const Meta = struct {
        pub const name = "CSSParserQualifiedRule";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = CSSParserRule.State;
        pub const ParentInterface = CSSParserRule;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Globals with no interface object for this interface (golden rule 2:
        /// src/webidl/codegen/interface_object_removals.zig); "*" is every global.
        pub const no_interface_object_in = .{"*"};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("CSSParserQualifiedRule", implemented, .{
            .{ "prelude", "get_prelude", null },
            .{ "body", "get_body", null },
        });

        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and
        /// the binding gives each isolated world a frozen array of its own.
        pub const frozen_array_attributes = .{
            "prelude",
            "body",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "toString", "serialize", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "toString",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CSSParserQualifiedRule", implemented, .{
            .{ "prelude", "get_prelude", null },
            .{ "body", "get_body", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CSSParserQualifiedRule", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CSSParserQualifiedRuleImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_body = if (implemented.get_body) &get_body else null,
        .get_prelude = if (implemented.get_prelude) &get_prelude else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("CSSParserQualifiedRule has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(CSSParserQualifiedRuleImpl, "init") and @hasDecl(CSSParserQualifiedRuleImpl, "initOwn")) @compileError("CSSParserQualifiedRuleImpl defines both init and initOwn");
        if (comptime @hasDecl(CSSParserQualifiedRuleImpl, "init")) return CSSParserQualifiedRuleImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(CSSParserQualifiedRuleImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try CSSParserQualifiedRuleImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(CSSParserQualifiedRuleImpl, "init")) return false;
        if (comptime @hasDecl(CSSParserQualifiedRuleImpl, "construction_args")) {
            inline for (CSSParserQualifiedRuleImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(CSSParserQualifiedRuleImpl, "deinit") and @hasDecl(CSSParserQualifiedRuleImpl, "deinitOwn")) @compileError("CSSParserQualifiedRuleImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(CSSParserQualifiedRuleImpl, "deinit")) return CSSParserQualifiedRuleImpl.deinit(instance);
        if (comptime @hasDecl(CSSParserQualifiedRuleImpl, "deinitOwn")) CSSParserQualifiedRuleImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CSSParserQualifiedRule")) {
            if (comptime @hasDecl(impls.CSSParserQualifiedRule, "installHooks")) impls.CSSParserQualifiedRule.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, prelude: runtime.JSValue, body: webidl.Opt(?runtime.JSValue)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("CSSParserQualifiedRuleImpl declares no call_constructor: CSSParserQualifiedRule's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(CSSParserQualifiedRuleImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try CSSParserQualifiedRuleImpl.call_constructor(instance, prelude, body);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try CSSParserQualifiedRuleImpl.call_constructor(ctx, prelude, body);
        }
    }

    /// WebIDL interface types: the interface each interface-typed constructor
    /// argument converts to (ConstructorArgs variant - "" for a sole
    /// constructor -, argument index, interface).
    pub const constructor_interface_arguments = .{
        .{ "", 1, "CSSParserRule" },
    };

    pub fn get_prelude(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_prelude) @compileError("CSSParserQualifiedRuleImpl declares no get_prelude: CSSParserQualifiedRule.prelude is not implemented");
        return try CSSParserQualifiedRuleImpl.get_prelude(instance);
    }

    pub fn get_body(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_body) @compileError("CSSParserQualifiedRuleImpl declares no get_body: CSSParserQualifiedRule.body is not implemented");
        return try CSSParserQualifiedRuleImpl.get_body(instance);
    }

    pub fn call_stringifier(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.call_stringifier) @compileError("CSSParserQualifiedRuleImpl declares no call_stringifier: CSSParserQualifiedRule.stringifier is not implemented");
        return try CSSParserQualifiedRuleImpl.call_stringifier(instance);
    }

    /// Stringifier delegate - toString() implementation
    /// Per WebIDL spec: https://webidl.spec.whatwg.org/#es-stringifier
    pub fn serialize(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.serialize) @compileError("CSSParserQualifiedRuleImpl declares no serialize: CSSParserQualifiedRule.toString is not implemented");
        return try CSSParserQualifiedRuleImpl.serialize(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_prelude = false, // CSSParserQualifiedRuleImpl.get_prelude is a NotImplemented stub
        .get_body = false, // CSSParserQualifiedRuleImpl.get_body is a NotImplemented stub
        .serialize = @hasDecl(CSSParserQualifiedRuleImpl, "serialize"),
        .call_constructor = @hasDecl(CSSParserQualifiedRuleImpl, "call_constructor"),
    };
};
