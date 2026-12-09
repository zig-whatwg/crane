//! Generated from: webidl.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const DOMExceptionImpl = @import("impls").DOMException;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMString = @import("typedefs").DOMString;

pub const DOMException = struct {
    pub const Meta = struct {
        pub const name = "DOMException";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "*" } },
            .{ .name = "Serializable" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in_all_contexts = true;

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("DOMException", implemented, .{
            .{ "name", "get_name", null },
            .{ "message", "get_message", null },
            .{ "code", "get_code", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "INDEX_SIZE_ERR", "get_INDEX_SIZE_ERR" },
            .{ "DOMSTRING_SIZE_ERR", "get_DOMSTRING_SIZE_ERR" },
            .{ "HIERARCHY_REQUEST_ERR", "get_HIERARCHY_REQUEST_ERR" },
            .{ "WRONG_DOCUMENT_ERR", "get_WRONG_DOCUMENT_ERR" },
            .{ "INVALID_CHARACTER_ERR", "get_INVALID_CHARACTER_ERR" },
            .{ "NO_DATA_ALLOWED_ERR", "get_NO_DATA_ALLOWED_ERR" },
            .{ "NO_MODIFICATION_ALLOWED_ERR", "get_NO_MODIFICATION_ALLOWED_ERR" },
            .{ "NOT_FOUND_ERR", "get_NOT_FOUND_ERR" },
            .{ "NOT_SUPPORTED_ERR", "get_NOT_SUPPORTED_ERR" },
            .{ "INUSE_ATTRIBUTE_ERR", "get_INUSE_ATTRIBUTE_ERR" },
            .{ "INVALID_STATE_ERR", "get_INVALID_STATE_ERR" },
            .{ "SYNTAX_ERR", "get_SYNTAX_ERR" },
            .{ "INVALID_MODIFICATION_ERR", "get_INVALID_MODIFICATION_ERR" },
            .{ "NAMESPACE_ERR", "get_NAMESPACE_ERR" },
            .{ "INVALID_ACCESS_ERR", "get_INVALID_ACCESS_ERR" },
            .{ "VALIDATION_ERR", "get_VALIDATION_ERR" },
            .{ "TYPE_MISMATCH_ERR", "get_TYPE_MISMATCH_ERR" },
            .{ "SECURITY_ERR", "get_SECURITY_ERR" },
            .{ "NETWORK_ERR", "get_NETWORK_ERR" },
            .{ "ABORT_ERR", "get_ABORT_ERR" },
            .{ "URL_MISMATCH_ERR", "get_URL_MISMATCH_ERR" },
            .{ "QUOTA_EXCEEDED_ERR", "get_QUOTA_EXCEEDED_ERR" },
            .{ "TIMEOUT_ERR", "get_TIMEOUT_ERR" },
            .{ "INVALID_NODE_TYPE_ERR", "get_INVALID_NODE_TYPE_ERR" },
            .{ "DATA_CLONE_ERR", "get_DATA_CLONE_ERR" },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("DOMException", implemented, .{
            .{ "name", "get_name", null },
            .{ "message", "get_message", null },
            .{ "code", "get_code", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("DOMException", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*DOMExceptionImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const unsigned short INDEX_SIZE_ERR = 1;
    pub fn get_INDEX_SIZE_ERR() u16 {
        return 1;
    }

    /// WebIDL constant: const unsigned short DOMSTRING_SIZE_ERR = 2;
    pub fn get_DOMSTRING_SIZE_ERR() u16 {
        return 2;
    }

    /// WebIDL constant: const unsigned short HIERARCHY_REQUEST_ERR = 3;
    pub fn get_HIERARCHY_REQUEST_ERR() u16 {
        return 3;
    }

    /// WebIDL constant: const unsigned short WRONG_DOCUMENT_ERR = 4;
    pub fn get_WRONG_DOCUMENT_ERR() u16 {
        return 4;
    }

    /// WebIDL constant: const unsigned short INVALID_CHARACTER_ERR = 5;
    pub fn get_INVALID_CHARACTER_ERR() u16 {
        return 5;
    }

    /// WebIDL constant: const unsigned short NO_DATA_ALLOWED_ERR = 6;
    pub fn get_NO_DATA_ALLOWED_ERR() u16 {
        return 6;
    }

    /// WebIDL constant: const unsigned short NO_MODIFICATION_ALLOWED_ERR = 7;
    pub fn get_NO_MODIFICATION_ALLOWED_ERR() u16 {
        return 7;
    }

    /// WebIDL constant: const unsigned short NOT_FOUND_ERR = 8;
    pub fn get_NOT_FOUND_ERR() u16 {
        return 8;
    }

    /// WebIDL constant: const unsigned short NOT_SUPPORTED_ERR = 9;
    pub fn get_NOT_SUPPORTED_ERR() u16 {
        return 9;
    }

    /// WebIDL constant: const unsigned short INUSE_ATTRIBUTE_ERR = 10;
    pub fn get_INUSE_ATTRIBUTE_ERR() u16 {
        return 10;
    }

    /// WebIDL constant: const unsigned short INVALID_STATE_ERR = 11;
    pub fn get_INVALID_STATE_ERR() u16 {
        return 11;
    }

    /// WebIDL constant: const unsigned short SYNTAX_ERR = 12;
    pub fn get_SYNTAX_ERR() u16 {
        return 12;
    }

    /// WebIDL constant: const unsigned short INVALID_MODIFICATION_ERR = 13;
    pub fn get_INVALID_MODIFICATION_ERR() u16 {
        return 13;
    }

    /// WebIDL constant: const unsigned short NAMESPACE_ERR = 14;
    pub fn get_NAMESPACE_ERR() u16 {
        return 14;
    }

    /// WebIDL constant: const unsigned short INVALID_ACCESS_ERR = 15;
    pub fn get_INVALID_ACCESS_ERR() u16 {
        return 15;
    }

    /// WebIDL constant: const unsigned short VALIDATION_ERR = 16;
    pub fn get_VALIDATION_ERR() u16 {
        return 16;
    }

    /// WebIDL constant: const unsigned short TYPE_MISMATCH_ERR = 17;
    pub fn get_TYPE_MISMATCH_ERR() u16 {
        return 17;
    }

    /// WebIDL constant: const unsigned short SECURITY_ERR = 18;
    pub fn get_SECURITY_ERR() u16 {
        return 18;
    }

    /// WebIDL constant: const unsigned short NETWORK_ERR = 19;
    pub fn get_NETWORK_ERR() u16 {
        return 19;
    }

    /// WebIDL constant: const unsigned short ABORT_ERR = 20;
    pub fn get_ABORT_ERR() u16 {
        return 20;
    }

    /// WebIDL constant: const unsigned short URL_MISMATCH_ERR = 21;
    pub fn get_URL_MISMATCH_ERR() u16 {
        return 21;
    }

    /// WebIDL constant: const unsigned short QUOTA_EXCEEDED_ERR = 22;
    pub fn get_QUOTA_EXCEEDED_ERR() u16 {
        return 22;
    }

    /// WebIDL constant: const unsigned short TIMEOUT_ERR = 23;
    pub fn get_TIMEOUT_ERR() u16 {
        return 23;
    }

    /// WebIDL constant: const unsigned short INVALID_NODE_TYPE_ERR = 24;
    pub fn get_INVALID_NODE_TYPE_ERR() u16 {
        return 24;
    }

    /// WebIDL constant: const unsigned short DATA_CLONE_ERR = 25;
    pub fn get_DATA_CLONE_ERR() u16 {
        return 25;
    }

    const delegates = .{
        .get_ABORT_ERR = &get_ABORT_ERR,
        .get_DATA_CLONE_ERR = &get_DATA_CLONE_ERR,
        .get_DOMSTRING_SIZE_ERR = &get_DOMSTRING_SIZE_ERR,
        .get_HIERARCHY_REQUEST_ERR = &get_HIERARCHY_REQUEST_ERR,
        .get_INDEX_SIZE_ERR = &get_INDEX_SIZE_ERR,
        .get_INUSE_ATTRIBUTE_ERR = &get_INUSE_ATTRIBUTE_ERR,
        .get_INVALID_ACCESS_ERR = &get_INVALID_ACCESS_ERR,
        .get_INVALID_CHARACTER_ERR = &get_INVALID_CHARACTER_ERR,
        .get_INVALID_MODIFICATION_ERR = &get_INVALID_MODIFICATION_ERR,
        .get_INVALID_NODE_TYPE_ERR = &get_INVALID_NODE_TYPE_ERR,
        .get_INVALID_STATE_ERR = &get_INVALID_STATE_ERR,
        .get_NAMESPACE_ERR = &get_NAMESPACE_ERR,
        .get_NETWORK_ERR = &get_NETWORK_ERR,
        .get_NOT_FOUND_ERR = &get_NOT_FOUND_ERR,
        .get_NOT_SUPPORTED_ERR = &get_NOT_SUPPORTED_ERR,
        .get_NO_DATA_ALLOWED_ERR = &get_NO_DATA_ALLOWED_ERR,
        .get_NO_MODIFICATION_ALLOWED_ERR = &get_NO_MODIFICATION_ALLOWED_ERR,
        .get_QUOTA_EXCEEDED_ERR = &get_QUOTA_EXCEEDED_ERR,
        .get_SECURITY_ERR = &get_SECURITY_ERR,
        .get_SYNTAX_ERR = &get_SYNTAX_ERR,
        .get_TIMEOUT_ERR = &get_TIMEOUT_ERR,
        .get_TYPE_MISMATCH_ERR = &get_TYPE_MISMATCH_ERR,
        .get_URL_MISMATCH_ERR = &get_URL_MISMATCH_ERR,
        .get_VALIDATION_ERR = &get_VALIDATION_ERR,
        .get_WRONG_DOCUMENT_ERR = &get_WRONG_DOCUMENT_ERR,
        .get_code = if (implemented.get_code) &get_code else null,
        .get_message = if (implemented.get_message) &get_message else null,
        .get_name = if (implemented.get_name) &get_name else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("DOMException has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(DOMExceptionImpl, "init") and @hasDecl(DOMExceptionImpl, "initOwn")) @compileError("DOMExceptionImpl defines both init and initOwn");
        if (comptime @hasDecl(DOMExceptionImpl, "init")) return DOMExceptionImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(DOMExceptionImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try DOMExceptionImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(DOMExceptionImpl, "init")) return false;
        if (comptime @hasDecl(DOMExceptionImpl, "construction_args")) {
            inline for (DOMExceptionImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(DOMExceptionImpl, "deinit") and @hasDecl(DOMExceptionImpl, "deinitOwn")) @compileError("DOMExceptionImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(DOMExceptionImpl, "deinit")) return DOMExceptionImpl.deinit(instance);
        if (comptime @hasDecl(DOMExceptionImpl, "deinitOwn")) DOMExceptionImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "DOMException")) {
            if (comptime @hasDecl(impls.DOMException, "installHooks")) impls.DOMException.installHooks();
        }
    }

    // HTML 2.7.1 serializable objects: DOMException is [Serializable].

    /// DOMException's serialization steps, given `value` and `serialized`: its impl's.
    pub fn serializationSteps(value: *runtime.Instance, serialized: *runtime.SerializationRecord) anyerror!void {
        return @import("impls").DOMException.serializationSteps(value, serialized);
    }

    /// DOMException's deserialization steps, given `serialized`, `value` and
    /// `target_realm`: its impl's.
    pub fn deserializationSteps(serialized: *runtime.DeserializationRecord, value: *runtime.Instance, target_realm: runtime.Context) anyerror!void {
        return @import("impls").DOMException.deserializationSteps(serialized, value, target_realm);
    }

    /// HTML StructuredDeserialize steps 22.3 and 24.4: a new instance of
    /// DOMException, created in `target_realm`, set up by its deserialization steps.
    /// Unwrapped: the engine wraps it in `target_realm`.
    fn deserializeNew(serialized: *runtime.DeserializationRecord, target_realm: runtime.Context) anyerror!*runtime.Instance {
        const value = try init(target_realm.allocator, target_realm);
        const generation = runtime.SlabAllocator.generationOf(value);
        errdefer value.releaseIfUnwrapped(generation);
        try deserializationSteps(serialized, value, target_realm);
        return value;
    }

    /// DOMException's serialization and deserialization steps, as an engine finds
    /// them by interface identifier; null while its impl defines none.
    pub const serializable_steps: ?runtime.SerializableSteps = if (has_serializable_steps) .{
        .serialize = &serializationSteps,
        .deserialize = &deserializeNew,
    } else null;

    const has_serializable_steps = blk: {
        const impls = @import("impls");
        if (!@hasDecl(impls, "DOMException")) break :blk false;
        break :blk @hasDecl(impls.DOMException, "serializationSteps") and @hasDecl(impls.DOMException, "deserializationSteps");
    };

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, message: webidl.Opt(runtime.DOMString), name: webidl.Opt(runtime.DOMString)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("DOMExceptionImpl declares no call_constructor: DOMException's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(DOMExceptionImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try DOMExceptionImpl.call_constructor(instance, message, name);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try DOMExceptionImpl.call_constructor(ctx, message, name);
        }
    }

    pub fn get_name(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_name) @compileError("DOMExceptionImpl declares no get_name: DOMException.name is not implemented");
        return try DOMExceptionImpl.get_name(instance);
    }

    pub fn get_message(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_message) @compileError("DOMExceptionImpl declares no get_message: DOMException.message is not implemented");
        return try DOMExceptionImpl.get_message(instance);
    }

    pub fn get_code(instance: *runtime.Instance) anyerror!u16 {
        if (comptime !implemented.get_code) @compileError("DOMExceptionImpl declares no get_code: DOMException.code is not implemented");
        return try DOMExceptionImpl.get_code(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_name = @hasDecl(DOMExceptionImpl, "get_name"),
        .get_message = @hasDecl(DOMExceptionImpl, "get_message"),
        .get_code = @hasDecl(DOMExceptionImpl, "get_code"),
        .call_constructor = @hasDecl(DOMExceptionImpl, "call_constructor"),
    };
};
