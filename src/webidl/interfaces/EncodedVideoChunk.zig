//! Generated from: webcodecs.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const EncodedVideoChunkImpl = @import("impls").EncodedVideoChunk;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EncodedVideoChunkType = @import("enums").EncodedVideoChunkType;
const AllowSharedBufferSource = @import("typedefs").AllowSharedBufferSource;
const EncodedVideoChunkInit = @import("dictionaries").EncodedVideoChunkInit;

pub const EncodedVideoChunk = struct {
    pub const Meta = struct {
        pub const name = "EncodedVideoChunk";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "DedicatedWorker" } } },
            .{ .name = "Serializable" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .DedicatedWorker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("EncodedVideoChunk", implemented, .{
            .{ "type", "get_type", null },
            .{ "timestamp", "get_timestamp", null },
            .{ "duration", "get_duration", null },
            .{ "byteLength", "get_byteLength", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "copyTo", "call_copyTo", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "copyTo",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("EncodedVideoChunk", implemented, .{
            .{ "type", "get_type", null },
            .{ "timestamp", "get_timestamp", null },
            .{ "duration", "get_duration", null },
            .{ "byteLength", "get_byteLength", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("EncodedVideoChunk", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*EncodedVideoChunkImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_byteLength = if (implemented.get_byteLength) &get_byteLength else null,
        .get_duration = if (implemented.get_duration) &get_duration else null,
        .get_timestamp = if (implemented.get_timestamp) &get_timestamp else null,
        .get_type = if (implemented.get_type) &get_type else null,

        .call_copyTo = if (implemented.call_copyTo) &call_copyTo else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("EncodedVideoChunk has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(EncodedVideoChunkImpl, "init") and @hasDecl(EncodedVideoChunkImpl, "initOwn")) @compileError("EncodedVideoChunkImpl defines both init and initOwn");
        if (comptime @hasDecl(EncodedVideoChunkImpl, "init")) return EncodedVideoChunkImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(EncodedVideoChunkImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try EncodedVideoChunkImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(EncodedVideoChunkImpl, "init")) return false;
        if (comptime @hasDecl(EncodedVideoChunkImpl, "construction_args")) {
            inline for (EncodedVideoChunkImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(EncodedVideoChunkImpl, "deinit") and @hasDecl(EncodedVideoChunkImpl, "deinitOwn")) @compileError("EncodedVideoChunkImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(EncodedVideoChunkImpl, "deinit")) return EncodedVideoChunkImpl.deinit(instance);
        if (comptime @hasDecl(EncodedVideoChunkImpl, "deinitOwn")) EncodedVideoChunkImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "EncodedVideoChunk")) {
            if (comptime @hasDecl(impls.EncodedVideoChunk, "installHooks")) impls.EncodedVideoChunk.installHooks();
        }
    }

    // HTML 2.7.1 serializable objects: EncodedVideoChunk is [Serializable].

    /// EncodedVideoChunk's serialization steps, given `value` and `serialized`: its impl's.
    pub fn serializationSteps(value: *runtime.Instance, serialized: *runtime.SerializationRecord) anyerror!void {
        return @import("impls").EncodedVideoChunk.serializationSteps(value, serialized);
    }

    /// EncodedVideoChunk's deserialization steps, given `serialized`, `value` and
    /// `target_realm`: its impl's.
    pub fn deserializationSteps(serialized: *runtime.DeserializationRecord, value: *runtime.Instance, target_realm: runtime.Context) anyerror!void {
        return @import("impls").EncodedVideoChunk.deserializationSteps(serialized, value, target_realm);
    }

    /// HTML StructuredDeserialize steps 22.3 and 24.4: a new instance of
    /// EncodedVideoChunk, created in `target_realm`, set up by its deserialization steps.
    /// Unwrapped: the engine wraps it in `target_realm`.
    fn deserializeNew(serialized: *runtime.DeserializationRecord, target_realm: runtime.Context) anyerror!*runtime.Instance {
        const value = try init(target_realm.allocator, target_realm);
        const generation = runtime.SlabAllocator.generationOf(value);
        errdefer value.releaseIfUnwrapped(generation);
        try deserializationSteps(serialized, value, target_realm);
        return value;
    }

    /// EncodedVideoChunk's serialization and deserialization steps, as an engine finds
    /// them by interface identifier; null while its impl defines none.
    pub const serializable_steps: ?runtime.SerializableSteps = if (has_serializable_steps) .{
        .serialize = &serializationSteps,
        .deserialize = &deserializeNew,
    } else null;

    const has_serializable_steps = blk: {
        const impls = @import("impls");
        if (!@hasDecl(impls, "EncodedVideoChunk")) break :blk false;
        break :blk @hasDecl(impls.EncodedVideoChunk, "serializationSteps") and @hasDecl(impls.EncodedVideoChunk, "deserializationSteps");
    };

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, init_data: EncodedVideoChunkInit) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("EncodedVideoChunkImpl declares no call_constructor: EncodedVideoChunk's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(EncodedVideoChunkImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try EncodedVideoChunkImpl.call_constructor(instance, init_data);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try EncodedVideoChunkImpl.call_constructor(ctx, init_data);
        }
    }

    pub fn get_type(instance: *runtime.Instance) anyerror!EncodedVideoChunkType {
        if (comptime !implemented.get_type) @compileError("EncodedVideoChunkImpl declares no get_type: EncodedVideoChunk.type is not implemented");
        return try EncodedVideoChunkImpl.get_type(instance);
    }

    pub fn get_timestamp(instance: *runtime.Instance) anyerror!i64 {
        if (comptime !implemented.get_timestamp) @compileError("EncodedVideoChunkImpl declares no get_timestamp: EncodedVideoChunk.timestamp is not implemented");
        return try EncodedVideoChunkImpl.get_timestamp(instance);
    }

    pub fn get_duration(instance: *runtime.Instance) anyerror!?u64 {
        if (comptime !implemented.get_duration) @compileError("EncodedVideoChunkImpl declares no get_duration: EncodedVideoChunk.duration is not implemented");
        return try EncodedVideoChunkImpl.get_duration(instance);
    }

    pub fn get_byteLength(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_byteLength) @compileError("EncodedVideoChunkImpl declares no get_byteLength: EncodedVideoChunk.byteLength is not implemented");
        return try EncodedVideoChunkImpl.get_byteLength(instance);
    }

    pub fn call_copyTo(instance: *runtime.Instance, destination: AllowSharedBufferSource) anyerror!void {
        if (comptime !implemented.call_copyTo) @compileError("EncodedVideoChunkImpl declares no call_copyTo: EncodedVideoChunk.copyTo is not implemented");

        return try EncodedVideoChunkImpl.call_copyTo(instance, destination);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_type = false, // EncodedVideoChunkImpl.get_type is a NotImplemented stub
        .get_timestamp = false, // EncodedVideoChunkImpl.get_timestamp is a NotImplemented stub
        .get_duration = @hasDecl(EncodedVideoChunkImpl, "get_duration"),
        .get_byteLength = false, // EncodedVideoChunkImpl.get_byteLength is a NotImplemented stub
        .call_copyTo = false, // EncodedVideoChunkImpl.call_copyTo is a NotImplemented stub
        .call_constructor = @hasDecl(EncodedVideoChunkImpl, "call_constructor"),
    };
};
