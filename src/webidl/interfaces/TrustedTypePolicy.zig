//! Generated from: trusted-types.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const TrustedTypePolicyImpl = @import("impls").TrustedTypePolicy;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const TrustedScriptURL = @import("interfaces").TrustedScriptURL;
const TrustedHTML = @import("interfaces").TrustedHTML;
const TrustedScript = @import("interfaces").TrustedScript;
const SetHTMLUnsafeOptions = @import("dictionaries").SetHTMLUnsafeOptions;
const DOMString = @import("typedefs").DOMString;
const TrustedHTMLParserOptions = @import("interfaces").TrustedHTMLParserOptions;

pub const TrustedTypePolicy = struct {
    pub const Meta = struct {
        pub const name = "TrustedTypePolicy";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("TrustedTypePolicy", implemented, .{
            .{ "name", "get_name", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "createHTML", "call_createHTML", 1 },
            .{ "createScript", "call_createScript", 1 },
            .{ "createScriptURL", "call_createScriptURL", 1 },
            .{ "createParserOptions", "call_createParserOptions", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "createHTML",
            "createScript",
            "createScriptURL",
            "createParserOptions",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("TrustedTypePolicy", implemented, .{
            .{ "name", "get_name", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("TrustedTypePolicy", implemented, .{});

        pub const has_constructor = false;
        /// Member-level [Exposed] overrides; unlisted members inherit the interface.
        pub const exposed_members = .{
            .{ "createParserOptions", .{"Window"} },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*TrustedTypePolicyImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_name = if (implemented.get_name) &get_name else null,

        .call_createHTML = if (implemented.call_createHTML) &call_createHTML else null,
        .call_createParserOptions = if (implemented.call_createParserOptions) &call_createParserOptions else null,
        .call_createScript = if (implemented.call_createScript) &call_createScript else null,
        .call_createScriptURL = if (implemented.call_createScriptURL) &call_createScriptURL else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("TrustedTypePolicy has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(TrustedTypePolicyImpl, "init") and @hasDecl(TrustedTypePolicyImpl, "initOwn")) @compileError("TrustedTypePolicyImpl defines both init and initOwn");
        if (comptime @hasDecl(TrustedTypePolicyImpl, "init")) return TrustedTypePolicyImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(TrustedTypePolicyImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try TrustedTypePolicyImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(TrustedTypePolicyImpl, "init")) return false;
        if (comptime @hasDecl(TrustedTypePolicyImpl, "construction_args")) {
            inline for (TrustedTypePolicyImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(TrustedTypePolicyImpl, "deinit") and @hasDecl(TrustedTypePolicyImpl, "deinitOwn")) @compileError("TrustedTypePolicyImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(TrustedTypePolicyImpl, "deinit")) return TrustedTypePolicyImpl.deinit(instance);
        if (comptime @hasDecl(TrustedTypePolicyImpl, "deinitOwn")) TrustedTypePolicyImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "TrustedTypePolicy")) {
            if (comptime @hasDecl(impls.TrustedTypePolicy, "installHooks")) impls.TrustedTypePolicy.installHooks();
        }
    }

    pub fn get_name(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_name) @compileError("TrustedTypePolicyImpl declares no get_name: TrustedTypePolicy.name is not implemented");
        return try TrustedTypePolicyImpl.get_name(instance);
    }

    /// Extended attributes: [Exposed=Window]
    pub fn call_createParserOptions(instance: *runtime.Instance, options: webidl.Opt(SetHTMLUnsafeOptions), arguments: []const runtime.JSValue) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createParserOptions) @compileError("TrustedTypePolicyImpl declares no call_createParserOptions: TrustedTypePolicy.createParserOptions is not implemented");

        return try TrustedTypePolicyImpl.call_createParserOptions(instance, options, arguments);
    }

    pub fn call_createHTML(instance: *runtime.Instance, input: runtime.DOMString, arguments: []const runtime.JSValue) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createHTML) @compileError("TrustedTypePolicyImpl declares no call_createHTML: TrustedTypePolicy.createHTML is not implemented");

        return try TrustedTypePolicyImpl.call_createHTML(instance, input, arguments);
    }

    pub fn call_createScript(instance: *runtime.Instance, input: runtime.DOMString, arguments: []const runtime.JSValue) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createScript) @compileError("TrustedTypePolicyImpl declares no call_createScript: TrustedTypePolicy.createScript is not implemented");

        return try TrustedTypePolicyImpl.call_createScript(instance, input, arguments);
    }

    pub fn call_createScriptURL(instance: *runtime.Instance, input: runtime.DOMString, arguments: []const runtime.JSValue) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createScriptURL) @compileError("TrustedTypePolicyImpl declares no call_createScriptURL: TrustedTypePolicy.createScriptURL is not implemented");

        return try TrustedTypePolicyImpl.call_createScriptURL(instance, input, arguments);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_name = @hasDecl(TrustedTypePolicyImpl, "get_name"),
        .call_createParserOptions = @hasDecl(TrustedTypePolicyImpl, "call_createParserOptions"),
        .call_createHTML = @hasDecl(TrustedTypePolicyImpl, "call_createHTML"),
        .call_createScript = @hasDecl(TrustedTypePolicyImpl, "call_createScript"),
        .call_createScriptURL = @hasDecl(TrustedTypePolicyImpl, "call_createScriptURL"),
    };
};
