//! Generated from: json-ld-api.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const RemoteDocumentImpl = @import("impls").RemoteDocument;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const USVString = @import("typedefs").USVString;

pub const RemoteDocument = struct {
    pub const Meta = struct {
        pub const name = "RemoteDocument";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "JsonLd" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .JsonLd = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("RemoteDocument", implemented, .{
            .{ "contentType", "get_contentType", null },
            .{ "contextUrl", "get_contextUrl", null },
            .{ "document", "get_document", "set_document" },
            .{ "documentUrl", "get_documentUrl", null },
            .{ "profile", "get_profile", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("RemoteDocument", implemented, .{
            .{ "contentType", "get_contentType", null },
            .{ "contextUrl", "get_contextUrl", null },
            .{ "document", "get_document", "set_document" },
            .{ "documentUrl", "get_documentUrl", null },
            .{ "profile", "get_profile", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("RemoteDocument", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*RemoteDocumentImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_contentType = if (implemented.get_contentType) &get_contentType else null,
        .get_contextUrl = if (implemented.get_contextUrl) &get_contextUrl else null,
        .get_document = if (implemented.get_document) &get_document else null,
        .get_documentUrl = if (implemented.get_documentUrl) &get_documentUrl else null,
        .get_profile = if (implemented.get_profile) &get_profile else null,

        .set_document = if (implemented.set_document) &set_document else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("RemoteDocument has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(RemoteDocumentImpl, "init") and @hasDecl(RemoteDocumentImpl, "initOwn")) @compileError("RemoteDocumentImpl defines both init and initOwn");
        if (comptime @hasDecl(RemoteDocumentImpl, "init")) return RemoteDocumentImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(RemoteDocumentImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try RemoteDocumentImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(RemoteDocumentImpl, "init")) return false;
        if (comptime @hasDecl(RemoteDocumentImpl, "construction_args")) {
            inline for (RemoteDocumentImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(RemoteDocumentImpl, "deinit") and @hasDecl(RemoteDocumentImpl, "deinitOwn")) @compileError("RemoteDocumentImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(RemoteDocumentImpl, "deinit")) return RemoteDocumentImpl.deinit(instance);
        if (comptime @hasDecl(RemoteDocumentImpl, "deinitOwn")) RemoteDocumentImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "RemoteDocument")) {
            if (comptime @hasDecl(impls.RemoteDocument, "installHooks")) impls.RemoteDocument.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("RemoteDocumentImpl declares no call_constructor: RemoteDocument's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(RemoteDocumentImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try RemoteDocumentImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try RemoteDocumentImpl.call_constructor(ctx);
        }
    }

    pub fn get_contentType(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_contentType) @compileError("RemoteDocumentImpl declares no get_contentType: RemoteDocument.contentType is not implemented");
        return try RemoteDocumentImpl.get_contentType(instance);
    }

    pub fn get_contextUrl(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_contextUrl) @compileError("RemoteDocumentImpl declares no get_contextUrl: RemoteDocument.contextUrl is not implemented");
        return try RemoteDocumentImpl.get_contextUrl(instance);
    }

    pub fn get_document(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_document) @compileError("RemoteDocumentImpl declares no get_document: RemoteDocument.document is not implemented");
        return try RemoteDocumentImpl.get_document(instance);
    }

    pub fn set_document(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        if (comptime !implemented.set_document) @compileError("RemoteDocumentImpl declares no set_document: RemoteDocument.document is not implemented");
        try RemoteDocumentImpl.set_document(instance, value);
    }

    pub fn get_documentUrl(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_documentUrl) @compileError("RemoteDocumentImpl declares no get_documentUrl: RemoteDocument.documentUrl is not implemented");
        return try RemoteDocumentImpl.get_documentUrl(instance);
    }

    pub fn get_profile(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_profile) @compileError("RemoteDocumentImpl declares no get_profile: RemoteDocument.profile is not implemented");
        return try RemoteDocumentImpl.get_profile(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_contentType = false, // RemoteDocumentImpl.get_contentType is a NotImplemented stub
        .get_contextUrl = false, // RemoteDocumentImpl.get_contextUrl is a NotImplemented stub
        .get_document = false, // RemoteDocumentImpl.get_document is a NotImplemented stub
        .set_document = false, // RemoteDocumentImpl.set_document is a NotImplemented stub
        .get_documentUrl = false, // RemoteDocumentImpl.get_documentUrl is a NotImplemented stub
        .get_profile = false, // RemoteDocumentImpl.get_profile is a NotImplemented stub
        .call_constructor = @hasDecl(RemoteDocumentImpl, "call_constructor"),
    };
};
