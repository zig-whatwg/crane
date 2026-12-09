//! Generated from: webtransport.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const WebTransportDatagramDuplexStreamImpl = @import("impls").WebTransportDatagramDuplexStream;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const WebTransportSendOptions = @import("dictionaries").WebTransportSendOptions;
const WebTransportDatagramsWritable = @import("interfaces").WebTransportDatagramsWritable;
const ReadableStream = @import("interfaces").ReadableStream;

pub const WebTransportDatagramDuplexStream = struct {
    pub const Meta = struct {
        pub const name = "WebTransportDatagramDuplexStream";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("WebTransportDatagramDuplexStream", implemented, .{
            .{ "readable", "get_readable", null },
            .{ "maxDatagramSize", "get_maxDatagramSize", null },
            .{ "incomingMaxAge", "get_incomingMaxAge", "set_incomingMaxAge" },
            .{ "outgoingMaxAge", "get_outgoingMaxAge", "set_outgoingMaxAge" },
            .{ "incomingMaxBufferedDatagrams", "get_incomingMaxBufferedDatagrams", "set_incomingMaxBufferedDatagrams" },
            .{ "outgoingMaxBufferedDatagrams", "get_outgoingMaxBufferedDatagrams", "set_outgoingMaxBufferedDatagrams" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "createWritable", "call_createWritable", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "createWritable",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("WebTransportDatagramDuplexStream", implemented, .{
            .{ "readable", "get_readable", null },
            .{ "maxDatagramSize", "get_maxDatagramSize", null },
            .{ "incomingMaxAge", "get_incomingMaxAge", "set_incomingMaxAge" },
            .{ "outgoingMaxAge", "get_outgoingMaxAge", "set_outgoingMaxAge" },
            .{ "incomingMaxBufferedDatagrams", "get_incomingMaxBufferedDatagrams", "set_incomingMaxBufferedDatagrams" },
            .{ "outgoingMaxBufferedDatagrams", "get_outgoingMaxBufferedDatagrams", "set_outgoingMaxBufferedDatagrams" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("WebTransportDatagramDuplexStream", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*WebTransportDatagramDuplexStreamImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_incomingMaxAge = if (implemented.get_incomingMaxAge) &get_incomingMaxAge else null,
        .get_incomingMaxBufferedDatagrams = if (implemented.get_incomingMaxBufferedDatagrams) &get_incomingMaxBufferedDatagrams else null,
        .get_maxDatagramSize = if (implemented.get_maxDatagramSize) &get_maxDatagramSize else null,
        .get_outgoingMaxAge = if (implemented.get_outgoingMaxAge) &get_outgoingMaxAge else null,
        .get_outgoingMaxBufferedDatagrams = if (implemented.get_outgoingMaxBufferedDatagrams) &get_outgoingMaxBufferedDatagrams else null,
        .get_readable = if (implemented.get_readable) &get_readable else null,

        .set_incomingMaxAge = if (implemented.set_incomingMaxAge) &set_incomingMaxAge else null,
        .set_incomingMaxBufferedDatagrams = if (implemented.set_incomingMaxBufferedDatagrams) &set_incomingMaxBufferedDatagrams else null,
        .set_outgoingMaxAge = if (implemented.set_outgoingMaxAge) &set_outgoingMaxAge else null,
        .set_outgoingMaxBufferedDatagrams = if (implemented.set_outgoingMaxBufferedDatagrams) &set_outgoingMaxBufferedDatagrams else null,

        .call_createWritable = if (implemented.call_createWritable) &call_createWritable else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("WebTransportDatagramDuplexStream has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(WebTransportDatagramDuplexStreamImpl, "init") and @hasDecl(WebTransportDatagramDuplexStreamImpl, "initOwn")) @compileError("WebTransportDatagramDuplexStreamImpl defines both init and initOwn");
        if (comptime @hasDecl(WebTransportDatagramDuplexStreamImpl, "init")) return WebTransportDatagramDuplexStreamImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(WebTransportDatagramDuplexStreamImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try WebTransportDatagramDuplexStreamImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(WebTransportDatagramDuplexStreamImpl, "init")) return false;
        if (comptime @hasDecl(WebTransportDatagramDuplexStreamImpl, "construction_args")) {
            inline for (WebTransportDatagramDuplexStreamImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(WebTransportDatagramDuplexStreamImpl, "deinit") and @hasDecl(WebTransportDatagramDuplexStreamImpl, "deinitOwn")) @compileError("WebTransportDatagramDuplexStreamImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(WebTransportDatagramDuplexStreamImpl, "deinit")) return WebTransportDatagramDuplexStreamImpl.deinit(instance);
        if (comptime @hasDecl(WebTransportDatagramDuplexStreamImpl, "deinitOwn")) WebTransportDatagramDuplexStreamImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "WebTransportDatagramDuplexStream")) {
            if (comptime @hasDecl(impls.WebTransportDatagramDuplexStream, "installHooks")) impls.WebTransportDatagramDuplexStream.installHooks();
        }
    }

    pub fn get_readable(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_readable) @compileError("WebTransportDatagramDuplexStreamImpl declares no get_readable: WebTransportDatagramDuplexStream.readable is not implemented");
        return try WebTransportDatagramDuplexStreamImpl.get_readable(instance);
    }

    pub fn get_maxDatagramSize(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxDatagramSize) @compileError("WebTransportDatagramDuplexStreamImpl declares no get_maxDatagramSize: WebTransportDatagramDuplexStream.maxDatagramSize is not implemented");
        return try WebTransportDatagramDuplexStreamImpl.get_maxDatagramSize(instance);
    }

    pub fn get_incomingMaxAge(instance: *runtime.Instance) anyerror!?f64 {
        if (comptime !implemented.get_incomingMaxAge) @compileError("WebTransportDatagramDuplexStreamImpl declares no get_incomingMaxAge: WebTransportDatagramDuplexStream.incomingMaxAge is not implemented");
        return try WebTransportDatagramDuplexStreamImpl.get_incomingMaxAge(instance);
    }

    pub fn set_incomingMaxAge(instance: *runtime.Instance, value: ?f64) anyerror!void {
        if (comptime !implemented.set_incomingMaxAge) @compileError("WebTransportDatagramDuplexStreamImpl declares no set_incomingMaxAge: WebTransportDatagramDuplexStream.incomingMaxAge is not implemented");
        try WebTransportDatagramDuplexStreamImpl.set_incomingMaxAge(instance, value);
    }

    pub fn get_outgoingMaxAge(instance: *runtime.Instance) anyerror!?f64 {
        if (comptime !implemented.get_outgoingMaxAge) @compileError("WebTransportDatagramDuplexStreamImpl declares no get_outgoingMaxAge: WebTransportDatagramDuplexStream.outgoingMaxAge is not implemented");
        return try WebTransportDatagramDuplexStreamImpl.get_outgoingMaxAge(instance);
    }

    pub fn set_outgoingMaxAge(instance: *runtime.Instance, value: ?f64) anyerror!void {
        if (comptime !implemented.set_outgoingMaxAge) @compileError("WebTransportDatagramDuplexStreamImpl declares no set_outgoingMaxAge: WebTransportDatagramDuplexStream.outgoingMaxAge is not implemented");
        try WebTransportDatagramDuplexStreamImpl.set_outgoingMaxAge(instance, value);
    }

    pub fn get_incomingMaxBufferedDatagrams(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_incomingMaxBufferedDatagrams) @compileError("WebTransportDatagramDuplexStreamImpl declares no get_incomingMaxBufferedDatagrams: WebTransportDatagramDuplexStream.incomingMaxBufferedDatagrams is not implemented");
        return try WebTransportDatagramDuplexStreamImpl.get_incomingMaxBufferedDatagrams(instance);
    }

    pub fn set_incomingMaxBufferedDatagrams(instance: *runtime.Instance, value: u32) anyerror!void {
        if (comptime !implemented.set_incomingMaxBufferedDatagrams) @compileError("WebTransportDatagramDuplexStreamImpl declares no set_incomingMaxBufferedDatagrams: WebTransportDatagramDuplexStream.incomingMaxBufferedDatagrams is not implemented");
        try WebTransportDatagramDuplexStreamImpl.set_incomingMaxBufferedDatagrams(instance, value);
    }

    pub fn get_outgoingMaxBufferedDatagrams(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_outgoingMaxBufferedDatagrams) @compileError("WebTransportDatagramDuplexStreamImpl declares no get_outgoingMaxBufferedDatagrams: WebTransportDatagramDuplexStream.outgoingMaxBufferedDatagrams is not implemented");
        return try WebTransportDatagramDuplexStreamImpl.get_outgoingMaxBufferedDatagrams(instance);
    }

    pub fn set_outgoingMaxBufferedDatagrams(instance: *runtime.Instance, value: u32) anyerror!void {
        if (comptime !implemented.set_outgoingMaxBufferedDatagrams) @compileError("WebTransportDatagramDuplexStreamImpl declares no set_outgoingMaxBufferedDatagrams: WebTransportDatagramDuplexStream.outgoingMaxBufferedDatagrams is not implemented");
        try WebTransportDatagramDuplexStreamImpl.set_outgoingMaxBufferedDatagrams(instance, value);
    }

    pub fn call_createWritable(instance: *runtime.Instance, options: webidl.Opt(WebTransportSendOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createWritable) @compileError("WebTransportDatagramDuplexStreamImpl declares no call_createWritable: WebTransportDatagramDuplexStream.createWritable is not implemented");

        return try WebTransportDatagramDuplexStreamImpl.call_createWritable(instance, options);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_readable = false, // WebTransportDatagramDuplexStreamImpl.get_readable is a NotImplemented stub
        .get_maxDatagramSize = false, // WebTransportDatagramDuplexStreamImpl.get_maxDatagramSize is a NotImplemented stub
        .get_incomingMaxAge = false, // hidden: WebTransportDatagramDuplexStreamImpl.set_incomingMaxAge is a NotImplemented stub
        .set_incomingMaxAge = false, // WebTransportDatagramDuplexStreamImpl.set_incomingMaxAge is a NotImplemented stub
        .get_outgoingMaxAge = false, // hidden: WebTransportDatagramDuplexStreamImpl.set_outgoingMaxAge is a NotImplemented stub
        .set_outgoingMaxAge = false, // WebTransportDatagramDuplexStreamImpl.set_outgoingMaxAge is a NotImplemented stub
        .get_incomingMaxBufferedDatagrams = false, // WebTransportDatagramDuplexStreamImpl.get_incomingMaxBufferedDatagrams is a NotImplemented stub
        .set_incomingMaxBufferedDatagrams = false, // WebTransportDatagramDuplexStreamImpl.set_incomingMaxBufferedDatagrams is a NotImplemented stub
        .get_outgoingMaxBufferedDatagrams = false, // WebTransportDatagramDuplexStreamImpl.get_outgoingMaxBufferedDatagrams is a NotImplemented stub
        .set_outgoingMaxBufferedDatagrams = false, // WebTransportDatagramDuplexStreamImpl.set_outgoingMaxBufferedDatagrams is a NotImplemented stub
        .call_createWritable = false, // WebTransportDatagramDuplexStreamImpl.call_createWritable is a NotImplemented stub
    };
};
