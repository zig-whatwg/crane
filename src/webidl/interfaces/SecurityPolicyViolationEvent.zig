//! Generated from: CSP.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SecurityPolicyViolationEventImpl = @import("impls").SecurityPolicyViolationEvent;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Event = @import("interfaces").Event;
const SecurityPolicyViolationEventDisposition = @import("enums").SecurityPolicyViolationEventDisposition;
const SecurityPolicyViolationEventInit = @import("dictionaries").SecurityPolicyViolationEventInit;
const EventTarget = @import("interfaces").EventTarget;
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const EventInit = @import("dictionaries").EventInit;
const USVString = @import("typedefs").USVString;
const DOMString = @import("typedefs").DOMString;

pub const SecurityPolicyViolationEvent = struct {
    pub const Meta = struct {
        pub const name = "SecurityPolicyViolationEvent";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = Event.State;
        pub const ParentInterface = Event;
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
        pub const properties = webidl.exposure.attributes("SecurityPolicyViolationEvent", implemented, .{
            .{ "documentURI", "get_documentURI", null },
            .{ "referrer", "get_referrer", null },
            .{ "blockedURI", "get_blockedURI", null },
            .{ "effectiveDirective", "get_effectiveDirective", null },
            .{ "violatedDirective", "get_violatedDirective", null },
            .{ "originalPolicy", "get_originalPolicy", null },
            .{ "sourceFile", "get_sourceFile", null },
            .{ "sample", "get_sample", null },
            .{ "disposition", "get_disposition", null },
            .{ "statusCode", "get_statusCode", null },
            .{ "lineNumber", "get_lineNumber", null },
            .{ "columnNumber", "get_columnNumber", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "composedPath",
            "stopPropagation",
            "stopImmediatePropagation",
            "preventDefault",
            "initEvent",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("SecurityPolicyViolationEvent", implemented, .{
            .{ "documentURI", "get_documentURI", null },
            .{ "referrer", "get_referrer", null },
            .{ "blockedURI", "get_blockedURI", null },
            .{ "effectiveDirective", "get_effectiveDirective", null },
            .{ "violatedDirective", "get_violatedDirective", null },
            .{ "originalPolicy", "get_originalPolicy", null },
            .{ "sourceFile", "get_sourceFile", null },
            .{ "sample", "get_sample", null },
            .{ "disposition", "get_disposition", null },
            .{ "statusCode", "get_statusCode", null },
            .{ "lineNumber", "get_lineNumber", null },
            .{ "columnNumber", "get_columnNumber", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("SecurityPolicyViolationEvent", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            documentURI: runtime.USVString = undefined,
            referrer: runtime.USVString = undefined,
            blockedURI: runtime.USVString = undefined,
            effectiveDirective: runtime.DOMString = undefined,
            violatedDirective: runtime.DOMString = undefined,
            originalPolicy: runtime.DOMString = undefined,
            sourceFile: runtime.USVString = undefined,
            sample: runtime.DOMString = undefined,
            disposition: enums.SecurityPolicyViolationEventDisposition = undefined,
            statusCode: u16 = undefined,
            lineNumber: u32 = undefined,
            columnNumber: u32 = undefined,
            _internal: ?*SecurityPolicyViolationEventImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_blockedURI = if (implemented.get_blockedURI) &get_blockedURI else null,
        .get_columnNumber = if (implemented.get_columnNumber) &get_columnNumber else null,
        .get_disposition = if (implemented.get_disposition) &get_disposition else null,
        .get_documentURI = if (implemented.get_documentURI) &get_documentURI else null,
        .get_effectiveDirective = if (implemented.get_effectiveDirective) &get_effectiveDirective else null,
        .get_lineNumber = if (implemented.get_lineNumber) &get_lineNumber else null,
        .get_originalPolicy = if (implemented.get_originalPolicy) &get_originalPolicy else null,
        .get_referrer = if (implemented.get_referrer) &get_referrer else null,
        .get_sample = if (implemented.get_sample) &get_sample else null,
        .get_sourceFile = if (implemented.get_sourceFile) &get_sourceFile else null,
        .get_statusCode = if (implemented.get_statusCode) &get_statusCode else null,
        .get_violatedDirective = if (implemented.get_violatedDirective) &get_violatedDirective else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("SecurityPolicyViolationEvent has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(SecurityPolicyViolationEventImpl, "init") and @hasDecl(SecurityPolicyViolationEventImpl, "initOwn")) @compileError("SecurityPolicyViolationEventImpl defines both init and initOwn");
        if (comptime @hasDecl(SecurityPolicyViolationEventImpl, "init")) return SecurityPolicyViolationEventImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(SecurityPolicyViolationEventImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try SecurityPolicyViolationEventImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(SecurityPolicyViolationEventImpl, "init")) return false;
        if (comptime @hasDecl(SecurityPolicyViolationEventImpl, "construction_args")) {
            inline for (SecurityPolicyViolationEventImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(SecurityPolicyViolationEventImpl, "deinit") and @hasDecl(SecurityPolicyViolationEventImpl, "deinitOwn")) @compileError("SecurityPolicyViolationEventImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(SecurityPolicyViolationEventImpl, "deinit")) return SecurityPolicyViolationEventImpl.deinit(instance);
        if (comptime @hasDecl(SecurityPolicyViolationEventImpl, "deinitOwn")) SecurityPolicyViolationEventImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "SecurityPolicyViolationEvent")) {
            if (comptime @hasDecl(impls.SecurityPolicyViolationEvent, "installHooks")) impls.SecurityPolicyViolationEvent.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, @"type": runtime.DOMString, eventInitDict: webidl.Opt(SecurityPolicyViolationEventInit)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("SecurityPolicyViolationEventImpl declares no call_constructor: SecurityPolicyViolationEvent's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(SecurityPolicyViolationEventImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try SecurityPolicyViolationEventImpl.call_constructor(instance, @"type", eventInitDict);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try SecurityPolicyViolationEventImpl.call_constructor(ctx, @"type", eventInitDict);
        }
    }

    pub fn get_documentURI(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_documentURI) @compileError("SecurityPolicyViolationEventImpl declares no get_documentURI: SecurityPolicyViolationEvent.documentURI is not implemented");
        return try SecurityPolicyViolationEventImpl.get_documentURI(instance);
    }

    pub fn get_referrer(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_referrer) @compileError("SecurityPolicyViolationEventImpl declares no get_referrer: SecurityPolicyViolationEvent.referrer is not implemented");
        return try SecurityPolicyViolationEventImpl.get_referrer(instance);
    }

    pub fn get_blockedURI(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_blockedURI) @compileError("SecurityPolicyViolationEventImpl declares no get_blockedURI: SecurityPolicyViolationEvent.blockedURI is not implemented");
        return try SecurityPolicyViolationEventImpl.get_blockedURI(instance);
    }

    pub fn get_effectiveDirective(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_effectiveDirective) @compileError("SecurityPolicyViolationEventImpl declares no get_effectiveDirective: SecurityPolicyViolationEvent.effectiveDirective is not implemented");
        return try SecurityPolicyViolationEventImpl.get_effectiveDirective(instance);
    }

    pub fn get_violatedDirective(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_violatedDirective) @compileError("SecurityPolicyViolationEventImpl declares no get_violatedDirective: SecurityPolicyViolationEvent.violatedDirective is not implemented");
        return try SecurityPolicyViolationEventImpl.get_violatedDirective(instance);
    }

    pub fn get_originalPolicy(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_originalPolicy) @compileError("SecurityPolicyViolationEventImpl declares no get_originalPolicy: SecurityPolicyViolationEvent.originalPolicy is not implemented");
        return try SecurityPolicyViolationEventImpl.get_originalPolicy(instance);
    }

    pub fn get_sourceFile(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_sourceFile) @compileError("SecurityPolicyViolationEventImpl declares no get_sourceFile: SecurityPolicyViolationEvent.sourceFile is not implemented");
        return try SecurityPolicyViolationEventImpl.get_sourceFile(instance);
    }

    pub fn get_sample(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_sample) @compileError("SecurityPolicyViolationEventImpl declares no get_sample: SecurityPolicyViolationEvent.sample is not implemented");
        return try SecurityPolicyViolationEventImpl.get_sample(instance);
    }

    pub fn get_disposition(instance: *runtime.Instance) anyerror!SecurityPolicyViolationEventDisposition {
        if (comptime !implemented.get_disposition) @compileError("SecurityPolicyViolationEventImpl declares no get_disposition: SecurityPolicyViolationEvent.disposition is not implemented");
        return try SecurityPolicyViolationEventImpl.get_disposition(instance);
    }

    pub fn get_statusCode(instance: *runtime.Instance) anyerror!u16 {
        if (comptime !implemented.get_statusCode) @compileError("SecurityPolicyViolationEventImpl declares no get_statusCode: SecurityPolicyViolationEvent.statusCode is not implemented");
        return try SecurityPolicyViolationEventImpl.get_statusCode(instance);
    }

    pub fn get_lineNumber(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_lineNumber) @compileError("SecurityPolicyViolationEventImpl declares no get_lineNumber: SecurityPolicyViolationEvent.lineNumber is not implemented");
        return try SecurityPolicyViolationEventImpl.get_lineNumber(instance);
    }

    pub fn get_columnNumber(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_columnNumber) @compileError("SecurityPolicyViolationEventImpl declares no get_columnNumber: SecurityPolicyViolationEvent.columnNumber is not implemented");
        return try SecurityPolicyViolationEventImpl.get_columnNumber(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_documentURI = @hasDecl(SecurityPolicyViolationEventImpl, "get_documentURI"),
        .get_referrer = @hasDecl(SecurityPolicyViolationEventImpl, "get_referrer"),
        .get_blockedURI = @hasDecl(SecurityPolicyViolationEventImpl, "get_blockedURI"),
        .get_effectiveDirective = @hasDecl(SecurityPolicyViolationEventImpl, "get_effectiveDirective"),
        .get_violatedDirective = @hasDecl(SecurityPolicyViolationEventImpl, "get_violatedDirective"),
        .get_originalPolicy = @hasDecl(SecurityPolicyViolationEventImpl, "get_originalPolicy"),
        .get_sourceFile = @hasDecl(SecurityPolicyViolationEventImpl, "get_sourceFile"),
        .get_sample = @hasDecl(SecurityPolicyViolationEventImpl, "get_sample"),
        .get_disposition = @hasDecl(SecurityPolicyViolationEventImpl, "get_disposition"),
        .get_statusCode = @hasDecl(SecurityPolicyViolationEventImpl, "get_statusCode"),
        .get_lineNumber = @hasDecl(SecurityPolicyViolationEventImpl, "get_lineNumber"),
        .get_columnNumber = @hasDecl(SecurityPolicyViolationEventImpl, "get_columnNumber"),
        .call_constructor = @hasDecl(SecurityPolicyViolationEventImpl, "call_constructor"),
    };
};
