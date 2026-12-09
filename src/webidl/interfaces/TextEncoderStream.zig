//! Generated from: encoding.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const TextEncoderStreamImpl = @import("impls").TextEncoderStream;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const TextEncoderCommon = @import("mixins").TextEncoderCommon;
const GenericTransformStream = @import("mixins").GenericTransformStream;
const ReadableStream = @import("interfaces").ReadableStream;
const WritableStream = @import("interfaces").WritableStream;
const DOMString = @import("typedefs").DOMString;

pub const TextEncoderStream = struct {
    pub const Meta = struct {
        pub const name = "TextEncoderStream";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{
            TextEncoderCommon,
            GenericTransformStream,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "*" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in_all_contexts = true;

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("TextEncoderStream", implemented, .{
            .{ "encoding", "get_encoding", null },
            .{ "readable", "get_readable", null },
            .{ "writable", "get_writable", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("TextEncoderStream", implemented, .{
            .{ "encoding", "get_encoding", null },
            .{ "readable", "get_readable", null },
            .{ "writable", "get_writable", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("TextEncoderStream", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*TextEncoderStreamImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_encoding = if (implemented.get_encoding) &get_encoding else null,
        .get_readable = if (implemented.get_readable) &get_readable else null,
        .get_writable = if (implemented.get_writable) &get_writable else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("TextEncoderStream has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(TextEncoderStreamImpl, "init") and @hasDecl(TextEncoderStreamImpl, "initOwn")) @compileError("TextEncoderStreamImpl defines both init and initOwn");
        if (comptime @hasDecl(TextEncoderStreamImpl, "init")) return TextEncoderStreamImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(TextEncoderStreamImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try TextEncoderStreamImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(TextEncoderStreamImpl, "init")) return false;
        if (comptime @hasDecl(TextEncoderStreamImpl, "construction_args")) {
            inline for (TextEncoderStreamImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(TextEncoderStreamImpl, "deinit") and @hasDecl(TextEncoderStreamImpl, "deinitOwn")) @compileError("TextEncoderStreamImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(TextEncoderStreamImpl, "deinit")) return TextEncoderStreamImpl.deinit(instance);
        if (comptime @hasDecl(TextEncoderStreamImpl, "deinitOwn")) TextEncoderStreamImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "TextEncoderStream")) {
            if (comptime @hasDecl(impls.TextEncoderStream, "installHooks")) impls.TextEncoderStream.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("TextEncoderStreamImpl declares no call_constructor: TextEncoderStream's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(TextEncoderStreamImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try TextEncoderStreamImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try TextEncoderStreamImpl.call_constructor(ctx);
        }
    }

    pub const get_encoding = mixins.TextEncoderCommon.get_encoding;

    pub const get_readable = mixins.GenericTransformStream.get_readable;

    pub const get_writable = mixins.GenericTransformStream.get_writable;

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_encoding = mixins.TextEncoderCommon.implemented.get_encoding,
        .get_readable = mixins.GenericTransformStream.implemented.get_readable,
        .get_writable = mixins.GenericTransformStream.implemented.get_writable,
        .call_constructor = @hasDecl(TextEncoderStreamImpl, "call_constructor"),
    };
};
