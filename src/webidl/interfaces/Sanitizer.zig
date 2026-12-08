//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SanitizerImpl = @import("impls").Sanitizer;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const SanitizerConfigOrSanitizerPresets = @import("typedefs").SanitizerConfigOrSanitizerPresets;
const SanitizerAttribute = @import("typedefs").SanitizerAttribute;
const SanitizerElementWithAttributes = @import("typedefs").SanitizerElementWithAttributes;
const SanitizerConfig = @import("dictionaries").SanitizerConfig;
const SanitizerPI = @import("typedefs").SanitizerPI;
const SanitizerElement = @import("typedefs").SanitizerElement;

pub const Sanitizer = struct {
    pub const Meta = struct {
        pub const name = "Sanitizer";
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
        pub const properties = webidl.exposure.attributes("Sanitizer", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "get", "call_get", 0 },
            .{ "allowElement", "call_allowElement", 1 },
            .{ "removeElement", "call_removeElement", 1 },
            .{ "replaceElementWithChildren", "call_replaceElementWithChildren", 1 },
            .{ "allowProcessingInstruction", "call_allowProcessingInstruction", 1 },
            .{ "removeProcessingInstruction", "call_removeProcessingInstruction", 1 },
            .{ "allowAttribute", "call_allowAttribute", 1 },
            .{ "removeAttribute", "call_removeAttribute", 1 },
            .{ "setComments", "call_setComments", 1 },
            .{ "setDataAttributes", "call_setDataAttributes", 1 },
            .{ "setJavascriptURLs", "call_setJavascriptURLs", 1 },
            .{ "removeUnsafe", "call_removeUnsafe", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "get",
            "allowElement",
            "removeElement",
            "replaceElementWithChildren",
            "allowProcessingInstruction",
            "removeProcessingInstruction",
            "allowAttribute",
            "removeAttribute",
            "setComments",
            "setDataAttributes",
            "setJavascriptURLs",
            "removeUnsafe",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("Sanitizer", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("Sanitizer", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*SanitizerImpl.InternalState = null,
        },
    );

    const delegates = .{
        .call_allowAttribute = if (implemented.call_allowAttribute) &call_allowAttribute else null,
        .call_allowElement = if (implemented.call_allowElement) &call_allowElement else null,
        .call_allowProcessingInstruction = if (implemented.call_allowProcessingInstruction) &call_allowProcessingInstruction else null,
        .call_get = if (implemented.call_get) &call_get else null,
        .call_removeAttribute = if (implemented.call_removeAttribute) &call_removeAttribute else null,
        .call_removeElement = if (implemented.call_removeElement) &call_removeElement else null,
        .call_removeProcessingInstruction = if (implemented.call_removeProcessingInstruction) &call_removeProcessingInstruction else null,
        .call_removeUnsafe = if (implemented.call_removeUnsafe) &call_removeUnsafe else null,
        .call_replaceElementWithChildren = if (implemented.call_replaceElementWithChildren) &call_replaceElementWithChildren else null,
        .call_setComments = if (implemented.call_setComments) &call_setComments else null,
        .call_setDataAttributes = if (implemented.call_setDataAttributes) &call_setDataAttributes else null,
        .call_setJavascriptURLs = if (implemented.call_setJavascriptURLs) &call_setJavascriptURLs else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("Sanitizer has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(SanitizerImpl, "init") and @hasDecl(SanitizerImpl, "initOwn")) @compileError("SanitizerImpl defines both init and initOwn");
        if (comptime @hasDecl(SanitizerImpl, "init")) return SanitizerImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(SanitizerImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try SanitizerImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(SanitizerImpl, "init")) return false;
        if (comptime @hasDecl(SanitizerImpl, "construction_args")) {
            inline for (SanitizerImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(SanitizerImpl, "deinit") and @hasDecl(SanitizerImpl, "deinitOwn")) @compileError("SanitizerImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(SanitizerImpl, "deinit")) return SanitizerImpl.deinit(instance);
        if (comptime @hasDecl(SanitizerImpl, "deinitOwn")) SanitizerImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "Sanitizer")) {
            if (comptime @hasDecl(impls.Sanitizer, "installHooks")) impls.Sanitizer.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, configuration: webidl.Opt(SanitizerConfigOrSanitizerPresets)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("SanitizerImpl declares no call_constructor: Sanitizer's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(SanitizerImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try SanitizerImpl.call_constructor(instance, configuration);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try SanitizerImpl.call_constructor(ctx, configuration);
        }
    }

    pub fn call_removeElement(instance: *runtime.Instance, element: SanitizerElement) anyerror!bool {
        if (comptime !implemented.call_removeElement) @compileError("SanitizerImpl declares no call_removeElement: Sanitizer.removeElement is not implemented");

        return try SanitizerImpl.call_removeElement(instance, element);
    }

    pub fn call_replaceElementWithChildren(instance: *runtime.Instance, element: SanitizerElement) anyerror!bool {
        if (comptime !implemented.call_replaceElementWithChildren) @compileError("SanitizerImpl declares no call_replaceElementWithChildren: Sanitizer.replaceElementWithChildren is not implemented");

        return try SanitizerImpl.call_replaceElementWithChildren(instance, element);
    }

    pub fn call_get(instance: *runtime.Instance) anyerror!SanitizerConfig {
        if (comptime !implemented.call_get) @compileError("SanitizerImpl declares no call_get: Sanitizer.get is not implemented");
        return try SanitizerImpl.call_get(instance);
    }

    pub fn call_setJavascriptURLs(instance: *runtime.Instance, allow: bool) anyerror!bool {
        if (comptime !implemented.call_setJavascriptURLs) @compileError("SanitizerImpl declares no call_setJavascriptURLs: Sanitizer.setJavascriptURLs is not implemented");

        return try SanitizerImpl.call_setJavascriptURLs(instance, allow);
    }

    pub fn call_allowElement(instance: *runtime.Instance, element: SanitizerElementWithAttributes) anyerror!bool {
        if (comptime !implemented.call_allowElement) @compileError("SanitizerImpl declares no call_allowElement: Sanitizer.allowElement is not implemented");

        return try SanitizerImpl.call_allowElement(instance, element);
    }

    pub fn call_allowProcessingInstruction(instance: *runtime.Instance, pi: SanitizerPI) anyerror!bool {
        if (comptime !implemented.call_allowProcessingInstruction) @compileError("SanitizerImpl declares no call_allowProcessingInstruction: Sanitizer.allowProcessingInstruction is not implemented");

        return try SanitizerImpl.call_allowProcessingInstruction(instance, pi);
    }

    pub fn call_allowAttribute(instance: *runtime.Instance, attribute: SanitizerAttribute) anyerror!bool {
        if (comptime !implemented.call_allowAttribute) @compileError("SanitizerImpl declares no call_allowAttribute: Sanitizer.allowAttribute is not implemented");

        return try SanitizerImpl.call_allowAttribute(instance, attribute);
    }

    pub fn call_setDataAttributes(instance: *runtime.Instance, allow: bool) anyerror!bool {
        if (comptime !implemented.call_setDataAttributes) @compileError("SanitizerImpl declares no call_setDataAttributes: Sanitizer.setDataAttributes is not implemented");

        return try SanitizerImpl.call_setDataAttributes(instance, allow);
    }

    pub fn call_setComments(instance: *runtime.Instance, allow: bool) anyerror!bool {
        if (comptime !implemented.call_setComments) @compileError("SanitizerImpl declares no call_setComments: Sanitizer.setComments is not implemented");

        return try SanitizerImpl.call_setComments(instance, allow);
    }

    pub fn call_removeUnsafe(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.call_removeUnsafe) @compileError("SanitizerImpl declares no call_removeUnsafe: Sanitizer.removeUnsafe is not implemented");
        return try SanitizerImpl.call_removeUnsafe(instance);
    }

    pub fn call_removeAttribute(instance: *runtime.Instance, attribute: SanitizerAttribute) anyerror!bool {
        if (comptime !implemented.call_removeAttribute) @compileError("SanitizerImpl declares no call_removeAttribute: Sanitizer.removeAttribute is not implemented");

        return try SanitizerImpl.call_removeAttribute(instance, attribute);
    }

    pub fn call_removeProcessingInstruction(instance: *runtime.Instance, pi: SanitizerPI) anyerror!bool {
        if (comptime !implemented.call_removeProcessingInstruction) @compileError("SanitizerImpl declares no call_removeProcessingInstruction: Sanitizer.removeProcessingInstruction is not implemented");

        return try SanitizerImpl.call_removeProcessingInstruction(instance, pi);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_removeElement = @hasDecl(SanitizerImpl, "call_removeElement"),
        .call_replaceElementWithChildren = @hasDecl(SanitizerImpl, "call_replaceElementWithChildren"),
        .call_get = @hasDecl(SanitizerImpl, "call_get"),
        .call_setJavascriptURLs = @hasDecl(SanitizerImpl, "call_setJavascriptURLs"),
        .call_allowElement = @hasDecl(SanitizerImpl, "call_allowElement"),
        .call_allowProcessingInstruction = @hasDecl(SanitizerImpl, "call_allowProcessingInstruction"),
        .call_allowAttribute = @hasDecl(SanitizerImpl, "call_allowAttribute"),
        .call_setDataAttributes = @hasDecl(SanitizerImpl, "call_setDataAttributes"),
        .call_setComments = @hasDecl(SanitizerImpl, "call_setComments"),
        .call_removeUnsafe = @hasDecl(SanitizerImpl, "call_removeUnsafe"),
        .call_removeAttribute = @hasDecl(SanitizerImpl, "call_removeAttribute"),
        .call_removeProcessingInstruction = @hasDecl(SanitizerImpl, "call_removeProcessingInstruction"),
        .call_constructor = @hasDecl(SanitizerImpl, "call_constructor"),
    };
};
