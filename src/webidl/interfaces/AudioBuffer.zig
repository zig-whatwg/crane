//! Generated from: webaudio.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const AudioBufferImpl = @import("impls").AudioBuffer;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const AudioBufferOptions = @import("dictionaries").AudioBufferOptions;

pub const AudioBuffer = struct {
    pub const Meta = struct {
        pub const name = "AudioBuffer";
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
        pub const properties = webidl.exposure.attributes("AudioBuffer", implemented, .{
            .{ "sampleRate", "get_sampleRate", null },
            .{ "length", "get_length", null },
            .{ "duration", "get_duration", null },
            .{ "numberOfChannels", "get_numberOfChannels", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getChannelData", "call_getChannelData", 1 },
            .{ "copyFromChannel", "call_copyFromChannel", 2 },
            .{ "copyToChannel", "call_copyToChannel", 2 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getChannelData",
            "copyFromChannel",
            "copyToChannel",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("AudioBuffer", implemented, .{
            .{ "sampleRate", "get_sampleRate", null },
            .{ "length", "get_length", null },
            .{ "duration", "get_duration", null },
            .{ "numberOfChannels", "get_numberOfChannels", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("AudioBuffer", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*AudioBufferImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_duration = if (implemented.get_duration) &get_duration else null,
        .get_length = if (implemented.get_length) &get_length else null,
        .get_numberOfChannels = if (implemented.get_numberOfChannels) &get_numberOfChannels else null,
        .get_sampleRate = if (implemented.get_sampleRate) &get_sampleRate else null,

        .call_copyFromChannel = if (implemented.call_copyFromChannel) &call_copyFromChannel else null,
        .call_copyToChannel = if (implemented.call_copyToChannel) &call_copyToChannel else null,
        .call_getChannelData = if (implemented.call_getChannelData) &call_getChannelData else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("AudioBuffer has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(AudioBufferImpl, "init") and @hasDecl(AudioBufferImpl, "initOwn")) @compileError("AudioBufferImpl defines both init and initOwn");
        if (comptime @hasDecl(AudioBufferImpl, "init")) return AudioBufferImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(AudioBufferImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try AudioBufferImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(AudioBufferImpl, "init")) return false;
        if (comptime @hasDecl(AudioBufferImpl, "construction_args")) {
            inline for (AudioBufferImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(AudioBufferImpl, "deinit") and @hasDecl(AudioBufferImpl, "deinitOwn")) @compileError("AudioBufferImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(AudioBufferImpl, "deinit")) return AudioBufferImpl.deinit(instance);
        if (comptime @hasDecl(AudioBufferImpl, "deinitOwn")) AudioBufferImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "AudioBuffer")) {
            if (comptime @hasDecl(impls.AudioBuffer, "installHooks")) impls.AudioBuffer.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, options: AudioBufferOptions) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("AudioBufferImpl declares no call_constructor: AudioBuffer's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(AudioBufferImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try AudioBufferImpl.call_constructor(instance, options);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try AudioBufferImpl.call_constructor(ctx, options);
        }
    }

    pub fn get_sampleRate(instance: *runtime.Instance) anyerror!f32 {
        if (comptime !implemented.get_sampleRate) @compileError("AudioBufferImpl declares no get_sampleRate: AudioBuffer.sampleRate is not implemented");
        return try AudioBufferImpl.get_sampleRate(instance);
    }

    pub fn get_length(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_length) @compileError("AudioBufferImpl declares no get_length: AudioBuffer.length is not implemented");
        return try AudioBufferImpl.get_length(instance);
    }

    pub fn get_duration(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_duration) @compileError("AudioBufferImpl declares no get_duration: AudioBuffer.duration is not implemented");
        return try AudioBufferImpl.get_duration(instance);
    }

    pub fn get_numberOfChannels(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_numberOfChannels) @compileError("AudioBufferImpl declares no get_numberOfChannels: AudioBuffer.numberOfChannels is not implemented");
        return try AudioBufferImpl.get_numberOfChannels(instance);
    }

    pub fn call_getChannelData(instance: *runtime.Instance, channel: u32) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getChannelData) @compileError("AudioBufferImpl declares no call_getChannelData: AudioBuffer.getChannelData is not implemented");

        return try AudioBufferImpl.call_getChannelData(instance, channel);
    }

    pub fn call_copyToChannel(instance: *runtime.Instance, source: runtime.JSValue, channelNumber: u32, bufferOffset: webidl.Opt(u32)) anyerror!void {
        if (comptime !implemented.call_copyToChannel) @compileError("AudioBufferImpl declares no call_copyToChannel: AudioBuffer.copyToChannel is not implemented");

        return try AudioBufferImpl.call_copyToChannel(instance, source, channelNumber, bufferOffset);
    }

    pub fn call_copyFromChannel(instance: *runtime.Instance, destination: runtime.JSValue, channelNumber: u32, bufferOffset: webidl.Opt(u32)) anyerror!void {
        if (comptime !implemented.call_copyFromChannel) @compileError("AudioBufferImpl declares no call_copyFromChannel: AudioBuffer.copyFromChannel is not implemented");

        return try AudioBufferImpl.call_copyFromChannel(instance, destination, channelNumber, bufferOffset);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_sampleRate = false, // AudioBufferImpl.get_sampleRate is a NotImplemented stub
        .get_length = false, // AudioBufferImpl.get_length is a NotImplemented stub
        .get_duration = false, // AudioBufferImpl.get_duration is a NotImplemented stub
        .get_numberOfChannels = false, // AudioBufferImpl.get_numberOfChannels is a NotImplemented stub
        .call_getChannelData = false, // AudioBufferImpl.call_getChannelData is a NotImplemented stub
        .call_copyToChannel = false, // AudioBufferImpl.call_copyToChannel is a NotImplemented stub
        .call_copyFromChannel = false, // AudioBufferImpl.call_copyFromChannel is a NotImplemented stub
        .call_constructor = @hasDecl(AudioBufferImpl, "call_constructor"),
    };
};
