//! Generated from: streams.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const ReadableStreamImpl = @import("impls").ReadableStream;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const ReadableWritablePair = @import("dictionaries").ReadableWritablePair;
const ReadableStreamGetReaderOptions = @import("dictionaries").ReadableStreamGetReaderOptions;
const StreamPipeOptions = @import("dictionaries").StreamPipeOptions;
const QueuingStrategy = @import("dictionaries").QueuingStrategy;
const ReadableStreamIteratorOptions = @import("dictionaries").ReadableStreamIteratorOptions;
const ReadableStreamReader = @import("typedefs").ReadableStreamReader;
const WritableStream = @import("interfaces").WritableStream;

pub const ReadableStream = struct {
    pub const Meta = struct {
        pub const name = "ReadableStream";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "*" } },
            .{ .name = "Transferable" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in_all_contexts = true;

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("ReadableStream", implemented, .{
            .{ "locked", "get_locked", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "cancel", "call_cancel", 0 },
            .{ "getReader", "call_getReader", 0 },
            .{ "pipeThrough", "call_pipeThrough", 1 },
            .{ "pipeTo", "call_pipeTo", 1 },
            .{ "tee", "call_tee", 0 },
            .{ "values", "call_values", 0 },
            .{ "getAsyncIterator", "call_getAsyncIterator", 0 },
        });

        /// Static method binding hints for V8Interface (JS name, Zig function name, arity)
        pub const static_methods = webidl.exposure.operations(implemented, .{
            .{ "from", "call_static_from", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "from",
            "cancel",
            "getReader",
            "pipeThrough",
            "pipeTo",
            "tee",
            "values",
            "getAsyncIterator",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("ReadableStream", implemented, .{
            .{ "locked", "get_locked", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("ReadableStream", implemented, .{});

        pub const has_constructor = implemented.call_constructor;

        /// Async iterable declaration (for Symbol.asyncIterator support)
        pub const async_iterable = .{
            .value_type = "runtime.JSValue",
            .key_type = null,
            .options_type = "ReadableStreamIteratorOptions",
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*ReadableStreamImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_locked = if (implemented.get_locked) &get_locked else null,

        .call_cancel = if (implemented.call_cancel) &call_cancel else null,
        .call_getAsyncIterator = if (implemented.call_getAsyncIterator) &call_getAsyncIterator else null,
        .call_getReader = if (implemented.call_getReader) &call_getReader else null,
        .call_pipeThrough = if (implemented.call_pipeThrough) &call_pipeThrough else null,
        .call_pipeTo = if (implemented.call_pipeTo) &call_pipeTo else null,
        .call_tee = if (implemented.call_tee) &call_tee else null,
        .call_values = if (implemented.call_values) &call_values else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("ReadableStream has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(ReadableStreamImpl, "init") and @hasDecl(ReadableStreamImpl, "initOwn")) @compileError("ReadableStreamImpl defines both init and initOwn");
        if (comptime @hasDecl(ReadableStreamImpl, "init")) return ReadableStreamImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(ReadableStreamImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try ReadableStreamImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(ReadableStreamImpl, "init")) return false;
        if (comptime @hasDecl(ReadableStreamImpl, "construction_args")) {
            inline for (ReadableStreamImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(ReadableStreamImpl, "deinit") and @hasDecl(ReadableStreamImpl, "deinitOwn")) @compileError("ReadableStreamImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(ReadableStreamImpl, "deinit")) return ReadableStreamImpl.deinit(instance);
        if (comptime @hasDecl(ReadableStreamImpl, "deinitOwn")) ReadableStreamImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "ReadableStream")) {
            if (comptime @hasDecl(impls.ReadableStream, "installHooks")) impls.ReadableStream.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, underlyingSource: webidl.Opt(runtime.JSValue), strategy: webidl.Opt(QueuingStrategy)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("ReadableStreamImpl declares no call_constructor: ReadableStream's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(ReadableStreamImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try ReadableStreamImpl.call_constructor(instance, underlyingSource, strategy);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try ReadableStreamImpl.call_constructor(ctx, underlyingSource, strategy);
        }
    }

    pub fn get_locked(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_locked) @compileError("ReadableStreamImpl declares no get_locked: ReadableStream.locked is not implemented");
        return try ReadableStreamImpl.get_locked(instance);
    }

    pub fn call_values(instance: *runtime.Instance, options: webidl.Opt(ReadableStreamIteratorOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_values) @compileError("ReadableStreamImpl declares no call_values: ReadableStream.values is not implemented");

        return try ReadableStreamImpl.call_values(instance, options);
    }

    pub fn call_getReader(instance: *runtime.Instance, options: webidl.Opt(ReadableStreamGetReaderOptions)) anyerror!ReadableStreamReader {
        if (comptime !implemented.call_getReader) @compileError("ReadableStreamImpl declares no call_getReader: ReadableStream.getReader is not implemented");

        return try ReadableStreamImpl.call_getReader(instance, options);
    }

    pub fn call_tee(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_tee) @compileError("ReadableStreamImpl declares no call_tee: ReadableStream.tee is not implemented");
        return try ReadableStreamImpl.call_tee(instance);
    }

    pub fn call_pipeThrough(instance: *runtime.Instance, transform: ReadableWritablePair, options: webidl.Opt(StreamPipeOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_pipeThrough) @compileError("ReadableStreamImpl declares no call_pipeThrough: ReadableStream.pipeThrough is not implemented");

        return try ReadableStreamImpl.call_pipeThrough(instance, transform, options);
    }

    pub fn call_static_from(instance: *runtime.Instance, asyncIterable: runtime.JSValue) anyerror!*runtime.Instance {
        if (comptime !implemented.call_static_from) @compileError("ReadableStreamImpl declares no call_static_from: ReadableStream.from is not implemented");

        return try ReadableStreamImpl.call_static_from(instance, asyncIterable);
    }

    pub fn call_pipeTo(instance: *runtime.Instance, destination: *runtime.Instance, options: webidl.Opt(StreamPipeOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_pipeTo) @compileError("ReadableStreamImpl declares no call_pipeTo: ReadableStream.pipeTo is not implemented");

        return try ReadableStreamImpl.call_pipeTo(instance, destination, options);
    }

    pub fn call_getAsyncIterator(instance: *runtime.Instance, options: webidl.Opt(ReadableStreamIteratorOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getAsyncIterator) @compileError("ReadableStreamImpl declares no call_getAsyncIterator: ReadableStream.getAsyncIterator is not implemented");

        return try ReadableStreamImpl.call_getAsyncIterator(instance, options);
    }

    pub fn call_cancel(instance: *runtime.Instance, reason: webidl.Opt(runtime.JSValue)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_cancel) @compileError("ReadableStreamImpl declares no call_cancel: ReadableStream.cancel is not implemented");

        return try ReadableStreamImpl.call_cancel(instance, reason);
    }

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_pipeTo", 0, "WritableStream" },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_pipeTo",
        "call_cancel",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_locked = @hasDecl(ReadableStreamImpl, "get_locked"),
        .call_values = @hasDecl(ReadableStreamImpl, "call_values"),
        .call_getReader = @hasDecl(ReadableStreamImpl, "call_getReader"),
        .call_tee = @hasDecl(ReadableStreamImpl, "call_tee"),
        .call_pipeThrough = @hasDecl(ReadableStreamImpl, "call_pipeThrough"),
        .call_static_from = @hasDecl(ReadableStreamImpl, "call_static_from"),
        .call_pipeTo = @hasDecl(ReadableStreamImpl, "call_pipeTo"),
        .call_getAsyncIterator = @hasDecl(ReadableStreamImpl, "call_getAsyncIterator"),
        .call_cancel = @hasDecl(ReadableStreamImpl, "call_cancel"),
        .call_constructor = @hasDecl(ReadableStreamImpl, "call_constructor"),
    };
};
