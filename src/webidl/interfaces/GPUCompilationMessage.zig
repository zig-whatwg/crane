//! Generated from: webgpu.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const GPUCompilationMessageImpl = @import("impls").GPUCompilationMessage;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const GPUCompilationMessageType = @import("enums").GPUCompilationMessageType;
const DOMString = @import("typedefs").DOMString;

pub const GPUCompilationMessage = struct {
    pub const Meta = struct {
        pub const name = "GPUCompilationMessage";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
            .{ .name = "Serializable" },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("GPUCompilationMessage", implemented, .{
            .{ "message", "get_message", null },
            .{ "type", "get_type", null },
            .{ "lineNum", "get_lineNum", null },
            .{ "linePos", "get_linePos", null },
            .{ "offset", "get_offset", null },
            .{ "length", "get_length", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("GPUCompilationMessage", implemented, .{
            .{ "message", "get_message", null },
            .{ "type", "get_type", null },
            .{ "lineNum", "get_lineNum", null },
            .{ "linePos", "get_linePos", null },
            .{ "offset", "get_offset", null },
            .{ "length", "get_length", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("GPUCompilationMessage", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*GPUCompilationMessageImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_length = if (implemented.get_length) &get_length else null,
        .get_lineNum = if (implemented.get_lineNum) &get_lineNum else null,
        .get_linePos = if (implemented.get_linePos) &get_linePos else null,
        .get_message = if (implemented.get_message) &get_message else null,
        .get_offset = if (implemented.get_offset) &get_offset else null,
        .get_type = if (implemented.get_type) &get_type else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("GPUCompilationMessage has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(GPUCompilationMessageImpl, "init") and @hasDecl(GPUCompilationMessageImpl, "initOwn")) @compileError("GPUCompilationMessageImpl defines both init and initOwn");
        if (comptime @hasDecl(GPUCompilationMessageImpl, "init")) return GPUCompilationMessageImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(GPUCompilationMessageImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try GPUCompilationMessageImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(GPUCompilationMessageImpl, "init")) return false;
        if (comptime @hasDecl(GPUCompilationMessageImpl, "construction_args")) {
            inline for (GPUCompilationMessageImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(GPUCompilationMessageImpl, "deinit") and @hasDecl(GPUCompilationMessageImpl, "deinitOwn")) @compileError("GPUCompilationMessageImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(GPUCompilationMessageImpl, "deinit")) return GPUCompilationMessageImpl.deinit(instance);
        if (comptime @hasDecl(GPUCompilationMessageImpl, "deinitOwn")) GPUCompilationMessageImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "GPUCompilationMessage")) {
            if (comptime @hasDecl(impls.GPUCompilationMessage, "installHooks")) impls.GPUCompilationMessage.installHooks();
        }
    }

    // HTML 2.7.1 serializable objects: GPUCompilationMessage is [Serializable].

    /// GPUCompilationMessage's serialization steps, given `value` and `serialized`: its impl's.
    pub fn serializationSteps(value: *runtime.Instance, serialized: *runtime.SerializationRecord) anyerror!void {
        return @import("impls").GPUCompilationMessage.serializationSteps(value, serialized);
    }

    /// GPUCompilationMessage's deserialization steps, given `serialized`, `value` and
    /// `target_realm`: its impl's.
    pub fn deserializationSteps(serialized: *runtime.DeserializationRecord, value: *runtime.Instance, target_realm: runtime.Context) anyerror!void {
        return @import("impls").GPUCompilationMessage.deserializationSteps(serialized, value, target_realm);
    }

    /// HTML StructuredDeserialize steps 22.3 and 24.4: a new instance of
    /// GPUCompilationMessage, created in `target_realm`, set up by its deserialization steps.
    /// Unwrapped: the engine wraps it in `target_realm`.
    fn deserializeNew(serialized: *runtime.DeserializationRecord, target_realm: runtime.Context) anyerror!*runtime.Instance {
        const value = try init(target_realm.allocator, target_realm);
        const generation = runtime.SlabAllocator.generationOf(value);
        errdefer value.releaseIfUnwrapped(generation);
        try deserializationSteps(serialized, value, target_realm);
        return value;
    }

    /// GPUCompilationMessage's serialization and deserialization steps, as an engine finds
    /// them by interface identifier; null while its impl defines none.
    pub const serializable_steps: ?runtime.SerializableSteps = if (has_serializable_steps) .{
        .serialize = &serializationSteps,
        .deserialize = &deserializeNew,
    } else null;

    const has_serializable_steps = blk: {
        const impls = @import("impls");
        if (!@hasDecl(impls, "GPUCompilationMessage")) break :blk false;
        break :blk @hasDecl(impls.GPUCompilationMessage, "serializationSteps") and @hasDecl(impls.GPUCompilationMessage, "deserializationSteps");
    };

    pub fn get_message(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_message) @compileError("GPUCompilationMessageImpl declares no get_message: GPUCompilationMessage.message is not implemented");
        return try GPUCompilationMessageImpl.get_message(instance);
    }

    pub fn get_type(instance: *runtime.Instance) anyerror!GPUCompilationMessageType {
        if (comptime !implemented.get_type) @compileError("GPUCompilationMessageImpl declares no get_type: GPUCompilationMessage.type is not implemented");
        return try GPUCompilationMessageImpl.get_type(instance);
    }

    pub fn get_lineNum(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_lineNum) @compileError("GPUCompilationMessageImpl declares no get_lineNum: GPUCompilationMessage.lineNum is not implemented");
        return try GPUCompilationMessageImpl.get_lineNum(instance);
    }

    pub fn get_linePos(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_linePos) @compileError("GPUCompilationMessageImpl declares no get_linePos: GPUCompilationMessage.linePos is not implemented");
        return try GPUCompilationMessageImpl.get_linePos(instance);
    }

    pub fn get_offset(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_offset) @compileError("GPUCompilationMessageImpl declares no get_offset: GPUCompilationMessage.offset is not implemented");
        return try GPUCompilationMessageImpl.get_offset(instance);
    }

    pub fn get_length(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_length) @compileError("GPUCompilationMessageImpl declares no get_length: GPUCompilationMessage.length is not implemented");
        return try GPUCompilationMessageImpl.get_length(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_message = false, // GPUCompilationMessageImpl.get_message is a NotImplemented stub
        .get_type = false, // GPUCompilationMessageImpl.get_type is a NotImplemented stub
        .get_lineNum = false, // GPUCompilationMessageImpl.get_lineNum is a NotImplemented stub
        .get_linePos = false, // GPUCompilationMessageImpl.get_linePos is a NotImplemented stub
        .get_offset = false, // GPUCompilationMessageImpl.get_offset is a NotImplemented stub
        .get_length = false, // GPUCompilationMessageImpl.get_length is a NotImplemented stub
    };
};
