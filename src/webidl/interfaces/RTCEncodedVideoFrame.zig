//! Generated from: webrtc-encoded-transform.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const RTCEncodedVideoFrameImpl = @import("impls").RTCEncodedVideoFrame;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EncodedVideoChunkType = @import("enums").EncodedVideoChunkType;
const RTCEncodedVideoFrameMetadata = @import("dictionaries").RTCEncodedVideoFrameMetadata;
const RTCEncodedVideoFrameOptions = @import("dictionaries").RTCEncodedVideoFrameOptions;

pub const RTCEncodedVideoFrame = struct {
    pub const Meta = struct {
        pub const name = "RTCEncodedVideoFrame";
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
        pub const properties = webidl.exposure.attributes("RTCEncodedVideoFrame", implemented, .{
            .{ "type", "get_type", null },
            .{ "data", "get_data", "set_data" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getMetadata", "call_getMetadata", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getMetadata",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("RTCEncodedVideoFrame", implemented, .{
            .{ "type", "get_type", null },
            .{ "data", "get_data", "set_data" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("RTCEncodedVideoFrame", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*RTCEncodedVideoFrameImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_data = if (implemented.get_data) &get_data else null,
        .get_type = if (implemented.get_type) &get_type else null,

        .set_data = if (implemented.set_data) &set_data else null,

        .call_getMetadata = if (implemented.call_getMetadata) &call_getMetadata else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("RTCEncodedVideoFrame has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(RTCEncodedVideoFrameImpl, "init") and @hasDecl(RTCEncodedVideoFrameImpl, "initOwn")) @compileError("RTCEncodedVideoFrameImpl defines both init and initOwn");
        if (comptime @hasDecl(RTCEncodedVideoFrameImpl, "init")) return RTCEncodedVideoFrameImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(RTCEncodedVideoFrameImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try RTCEncodedVideoFrameImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(RTCEncodedVideoFrameImpl, "init")) return false;
        if (comptime @hasDecl(RTCEncodedVideoFrameImpl, "construction_args")) {
            inline for (RTCEncodedVideoFrameImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(RTCEncodedVideoFrameImpl, "deinit") and @hasDecl(RTCEncodedVideoFrameImpl, "deinitOwn")) @compileError("RTCEncodedVideoFrameImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(RTCEncodedVideoFrameImpl, "deinit")) return RTCEncodedVideoFrameImpl.deinit(instance);
        if (comptime @hasDecl(RTCEncodedVideoFrameImpl, "deinitOwn")) RTCEncodedVideoFrameImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "RTCEncodedVideoFrame")) {
            if (comptime @hasDecl(impls.RTCEncodedVideoFrame, "installHooks")) impls.RTCEncodedVideoFrame.installHooks();
        }
    }

    // HTML 2.7.1 serializable objects: RTCEncodedVideoFrame is [Serializable].

    /// RTCEncodedVideoFrame's serialization steps, given `value` and `serialized`: its impl's.
    pub fn serializationSteps(value: *runtime.Instance, serialized: *runtime.SerializationRecord) anyerror!void {
        return @import("impls").RTCEncodedVideoFrame.serializationSteps(value, serialized);
    }

    /// RTCEncodedVideoFrame's deserialization steps, given `serialized`, `value` and
    /// `target_realm`: its impl's.
    pub fn deserializationSteps(serialized: *runtime.DeserializationRecord, value: *runtime.Instance, target_realm: runtime.Context) anyerror!void {
        return @import("impls").RTCEncodedVideoFrame.deserializationSteps(serialized, value, target_realm);
    }

    /// HTML StructuredDeserialize steps 22.3 and 24.4: a new instance of
    /// RTCEncodedVideoFrame, created in `target_realm`, set up by its deserialization steps.
    /// Unwrapped: the engine wraps it in `target_realm`.
    fn deserializeNew(serialized: *runtime.DeserializationRecord, target_realm: runtime.Context) anyerror!*runtime.Instance {
        const value = try init(target_realm.allocator, target_realm);
        const generation = runtime.SlabAllocator.generationOf(value);
        errdefer value.releaseIfUnwrapped(generation);
        try deserializationSteps(serialized, value, target_realm);
        return value;
    }

    /// RTCEncodedVideoFrame's serialization and deserialization steps, as an engine finds
    /// them by interface identifier; null while its impl defines none.
    pub const serializable_steps: ?runtime.SerializableSteps = if (has_serializable_steps) .{
        .serialize = &serializationSteps,
        .deserialize = &deserializeNew,
    } else null;

    const has_serializable_steps = blk: {
        const impls = @import("impls");
        if (!@hasDecl(impls, "RTCEncodedVideoFrame")) break :blk false;
        break :blk @hasDecl(impls.RTCEncodedVideoFrame, "serializationSteps") and @hasDecl(impls.RTCEncodedVideoFrame, "deserializationSteps");
    };

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, originalFrame: *runtime.Instance, options: webidl.Opt(RTCEncodedVideoFrameOptions)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("RTCEncodedVideoFrameImpl declares no call_constructor: RTCEncodedVideoFrame's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(RTCEncodedVideoFrameImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try RTCEncodedVideoFrameImpl.call_constructor(instance, originalFrame, options);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try RTCEncodedVideoFrameImpl.call_constructor(ctx, originalFrame, options);
        }
    }

    /// WebIDL interface types: the interface each interface-typed constructor
    /// argument converts to (ConstructorArgs variant - "" for a sole
    /// constructor -, argument index, interface).
    pub const constructor_interface_arguments = .{
        .{ "", 0, "RTCEncodedVideoFrame" },
    };

    pub fn get_type(instance: *runtime.Instance) anyerror!EncodedVideoChunkType {
        if (comptime !implemented.get_type) @compileError("RTCEncodedVideoFrameImpl declares no get_type: RTCEncodedVideoFrame.type is not implemented");
        return try RTCEncodedVideoFrameImpl.get_type(instance);
    }

    pub fn get_data(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_data) @compileError("RTCEncodedVideoFrameImpl declares no get_data: RTCEncodedVideoFrame.data is not implemented");
        return try RTCEncodedVideoFrameImpl.get_data(instance);
    }

    pub fn set_data(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        if (comptime !implemented.set_data) @compileError("RTCEncodedVideoFrameImpl declares no set_data: RTCEncodedVideoFrame.data is not implemented");
        try RTCEncodedVideoFrameImpl.set_data(instance, value);
    }

    pub fn call_getMetadata(instance: *runtime.Instance) anyerror!RTCEncodedVideoFrameMetadata {
        if (comptime !implemented.call_getMetadata) @compileError("RTCEncodedVideoFrameImpl declares no call_getMetadata: RTCEncodedVideoFrame.getMetadata is not implemented");
        return try RTCEncodedVideoFrameImpl.call_getMetadata(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_type = false, // RTCEncodedVideoFrameImpl.get_type is a NotImplemented stub
        .get_data = false, // RTCEncodedVideoFrameImpl.get_data is a NotImplemented stub
        .set_data = false, // RTCEncodedVideoFrameImpl.set_data is a NotImplemented stub
        .call_getMetadata = false, // RTCEncodedVideoFrameImpl.call_getMetadata is a NotImplemented stub
        .call_constructor = @hasDecl(RTCEncodedVideoFrameImpl, "call_constructor"),
    };
};
