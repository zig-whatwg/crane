//! Generated from: FileAPI.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const BlobImpl = @import("impls").Blob;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const ReadableStream = @import("interfaces").ReadableStream;
const BlobPart = @import("typedefs").BlobPart;
const USVString = @import("typedefs").USVString;
const BlobPropertyBag = @import("dictionaries").BlobPropertyBag;
const DOMString = @import("typedefs").DOMString;

pub const Blob = struct {
    pub const Meta = struct {
        pub const name = "Blob";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
            .{ .name = "Serializable" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("Blob", implemented, .{
            .{ "size", "get_size", null },
            .{ "type", "get_type", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "slice", "call_slice", 0 },
            .{ "stream", "call_stream", 0 },
            .{ "text", "call_text", 0 },
            .{ "arrayBuffer", "call_arrayBuffer", 0 },
            .{ "textStream", "call_textStream", 0 },
            .{ "bytes", "call_bytes", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "slice",
            "stream",
            "text",
            "arrayBuffer",
            "textStream",
            "bytes",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("Blob", implemented, .{
            .{ "size", "get_size", null },
            .{ "type", "get_type", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("Blob", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*BlobImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_size = if (implemented.get_size) &get_size else null,
        .get_type = if (implemented.get_type) &get_type else null,

        .call_arrayBuffer = if (implemented.call_arrayBuffer) &call_arrayBuffer else null,
        .call_bytes = if (implemented.call_bytes) &call_bytes else null,
        .call_slice = if (implemented.call_slice) &call_slice else null,
        .call_stream = if (implemented.call_stream) &call_stream else null,
        .call_text = if (implemented.call_text) &call_text else null,
        .call_textStream = if (implemented.call_textStream) &call_textStream else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("Blob has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(BlobImpl, "init") and @hasDecl(BlobImpl, "initOwn")) @compileError("BlobImpl defines both init and initOwn");
        if (comptime @hasDecl(BlobImpl, "init")) return BlobImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(BlobImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try BlobImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(BlobImpl, "init")) return false;
        if (comptime @hasDecl(BlobImpl, "construction_args")) {
            inline for (BlobImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(BlobImpl, "deinit") and @hasDecl(BlobImpl, "deinitOwn")) @compileError("BlobImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(BlobImpl, "deinit")) return BlobImpl.deinit(instance);
        if (comptime @hasDecl(BlobImpl, "deinitOwn")) BlobImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "Blob")) {
            if (comptime @hasDecl(impls.Blob, "installHooks")) impls.Blob.installHooks();
        }
    }

    // HTML 2.7.1 serializable objects: Blob is [Serializable].

    /// Blob's serialization steps, given `value` and `serialized`: its impl's.
    pub fn serializationSteps(value: *runtime.Instance, serialized: *runtime.SerializationRecord) anyerror!void {
        return @import("impls").Blob.serializationSteps(value, serialized);
    }

    /// Blob's deserialization steps, given `serialized`, `value` and
    /// `target_realm`: its impl's.
    pub fn deserializationSteps(serialized: *runtime.DeserializationRecord, value: *runtime.Instance, target_realm: runtime.Context) anyerror!void {
        return @import("impls").Blob.deserializationSteps(serialized, value, target_realm);
    }

    /// HTML StructuredDeserialize steps 22.3 and 24.4: a new instance of
    /// Blob, created in `target_realm`, set up by its deserialization steps.
    /// Unwrapped: the engine wraps it in `target_realm`.
    fn deserializeNew(serialized: *runtime.DeserializationRecord, target_realm: runtime.Context) anyerror!*runtime.Instance {
        const value = try init(target_realm.allocator, target_realm);
        const generation = runtime.SlabAllocator.generationOf(value);
        errdefer value.releaseIfUnwrapped(generation);
        try deserializationSteps(serialized, value, target_realm);
        return value;
    }

    /// Blob's serialization and deserialization steps, as an engine finds
    /// them by interface identifier; null while its impl defines none.
    pub const serializable_steps: ?runtime.SerializableSteps = if (has_serializable_steps) .{
        .serialize = &serializationSteps,
        .deserialize = &deserializeNew,
    } else null;

    const has_serializable_steps = blk: {
        const impls = @import("impls");
        if (!@hasDecl(impls, "Blob")) break :blk false;
        break :blk @hasDecl(impls.Blob, "serializationSteps") and @hasDecl(impls.Blob, "deserializationSteps");
    };

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL sequence constructor arguments, converted in their place, never a
    /// variadic (bit i = argument i).
    pub const constructor_sequence_arguments: u32 = 0b1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, blobParts: webidl.Opt([]const BlobPart), options: webidl.Opt(BlobPropertyBag)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("BlobImpl declares no call_constructor: Blob's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(BlobImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try BlobImpl.call_constructor(instance, blobParts, options);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try BlobImpl.call_constructor(ctx, blobParts, options);
        }
    }

    pub fn get_size(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_size) @compileError("BlobImpl declares no get_size: Blob.size is not implemented");
        return try BlobImpl.get_size(instance);
    }

    pub fn get_type(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_type) @compileError("BlobImpl declares no get_type: Blob.type is not implemented");
        return try BlobImpl.get_type(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_arrayBuffer(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_arrayBuffer) @compileError("BlobImpl declares no call_arrayBuffer: Blob.arrayBuffer is not implemented");
        // [NewObject] - Caller owns the returned object
        return try BlobImpl.call_arrayBuffer(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_text(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_text) @compileError("BlobImpl declares no call_text: Blob.text is not implemented");
        // [NewObject] - Caller owns the returned object
        return try BlobImpl.call_text(instance);
    }

    pub fn call_slice(instance: *runtime.Instance, start: webidl.Opt(i64), end: webidl.Opt(i64), contentType: webidl.Opt(runtime.DOMString)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_slice) @compileError("BlobImpl declares no call_slice: Blob.slice is not implemented");

        return try BlobImpl.call_slice(instance, start, end, contentType);
    }

    /// Extended attributes: [NewObject]
    pub fn call_textStream(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_textStream) @compileError("BlobImpl declares no call_textStream: Blob.textStream is not implemented");
        // [NewObject] - Caller owns the returned object
        return try BlobImpl.call_textStream(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_stream(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_stream) @compileError("BlobImpl declares no call_stream: Blob.stream is not implemented");
        // [NewObject] - Caller owns the returned object
        return try BlobImpl.call_stream(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_bytes(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_bytes) @compileError("BlobImpl declares no call_bytes: Blob.bytes is not implemented");
        // [NewObject] - Caller owns the returned object
        return try BlobImpl.call_bytes(instance);
    }

    /// WebIDL [Clamp]: the integer arguments and attribute values
    /// whose conversion takes that branch of ConvertToInt (bit i = argument i;
    /// an attribute setter's value is bit 0).
    pub const clamp = .{
        .{ "call_slice", 0b11 },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_arrayBuffer",
        "call_text",
        "call_bytes",
    };

    /// WebIDL [NewObject] operations: a new platform object per call, which
    /// the binding frees itself when it cannot wrap it.
    pub const new_object_operations = .{
        "call_textStream",
        "call_stream",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_size = @hasDecl(BlobImpl, "get_size"),
        .get_type = @hasDecl(BlobImpl, "get_type"),
        .call_arrayBuffer = @hasDecl(BlobImpl, "call_arrayBuffer"),
        .call_text = @hasDecl(BlobImpl, "call_text"),
        .call_slice = @hasDecl(BlobImpl, "call_slice"),
        .call_textStream = @hasDecl(BlobImpl, "call_textStream"),
        .call_stream = @hasDecl(BlobImpl, "call_stream"),
        .call_bytes = @hasDecl(BlobImpl, "call_bytes"),
        .call_constructor = @hasDecl(BlobImpl, "call_constructor"),
    };
};
