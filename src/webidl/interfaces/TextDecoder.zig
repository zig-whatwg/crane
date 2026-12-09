//! Generated from: encoding.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const TextDecoderImpl = @import("impls").TextDecoder;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const TextDecoderCommon = @import("mixins").TextDecoderCommon;
const AllowSharedBufferSource = @import("typedefs").AllowSharedBufferSource;
const TextDecoderOptions = @import("dictionaries").TextDecoderOptions;
const TextDecodeOptions = @import("dictionaries").TextDecodeOptions;
const USVString = @import("typedefs").USVString;
const DOMString = @import("typedefs").DOMString;

pub const TextDecoder = struct {
    pub const Meta = struct {
        pub const name = "TextDecoder";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{
            TextDecoderCommon,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "*" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in_all_contexts = true;

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("TextDecoder", implemented, .{
            .{ "encoding", "get_encoding", null },
            .{ "fatal", "get_fatal", null },
            .{ "ignoreBOM", "get_ignoreBOM", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "decode", "call_decode", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "decode",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("TextDecoder", implemented, .{
            .{ "encoding", "get_encoding", null },
            .{ "fatal", "get_fatal", null },
            .{ "ignoreBOM", "get_ignoreBOM", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("TextDecoder", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            encoding: runtime.DOMString = undefined,
            fatal: bool = undefined,
            ignoreBOM: bool = undefined,
            _internal: ?*TextDecoderImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_encoding = if (implemented.get_encoding) &get_encoding else null,
        .get_fatal = if (implemented.get_fatal) &get_fatal else null,
        .get_ignoreBOM = if (implemented.get_ignoreBOM) &get_ignoreBOM else null,

        .call_decode = if (implemented.call_decode) &call_decode else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("TextDecoder has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(TextDecoderImpl, "init") and @hasDecl(TextDecoderImpl, "initOwn")) @compileError("TextDecoderImpl defines both init and initOwn");
        if (comptime @hasDecl(TextDecoderImpl, "init")) return TextDecoderImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(TextDecoderImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try TextDecoderImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(TextDecoderImpl, "init")) return false;
        if (comptime @hasDecl(TextDecoderImpl, "construction_args")) {
            inline for (TextDecoderImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(TextDecoderImpl, "deinit") and @hasDecl(TextDecoderImpl, "deinitOwn")) @compileError("TextDecoderImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(TextDecoderImpl, "deinit")) return TextDecoderImpl.deinit(instance);
        if (comptime @hasDecl(TextDecoderImpl, "deinitOwn")) TextDecoderImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "TextDecoder")) {
            if (comptime @hasDecl(impls.TextDecoder, "installHooks")) impls.TextDecoder.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, label: webidl.Opt(runtime.DOMString), options: webidl.Opt(TextDecoderOptions)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("TextDecoderImpl declares no call_constructor: TextDecoder's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(TextDecoderImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try TextDecoderImpl.call_constructor(instance, label, options);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try TextDecoderImpl.call_constructor(ctx, label, options);
        }
    }

    pub const get_encoding = mixins.TextDecoderCommon.get_encoding;

    pub const get_fatal = mixins.TextDecoderCommon.get_fatal;

    pub const get_ignoreBOM = mixins.TextDecoderCommon.get_ignoreBOM;

    pub fn call_decode(instance: *runtime.Instance, input: webidl.Opt(AllowSharedBufferSource), options: webidl.Opt(TextDecodeOptions)) anyerror!runtime.USVString {
        if (comptime !implemented.call_decode) @compileError("TextDecoderImpl declares no call_decode: TextDecoder.decode is not implemented");

        return try TextDecoderImpl.call_decode(instance, input, options);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_encoding = mixins.TextDecoderCommon.implemented.get_encoding,
        .get_fatal = mixins.TextDecoderCommon.implemented.get_fatal,
        .get_ignoreBOM = mixins.TextDecoderCommon.implemented.get_ignoreBOM,
        .call_decode = @hasDecl(TextDecoderImpl, "call_decode"),
        .call_constructor = @hasDecl(TextDecoderImpl, "call_constructor"),
    };
};
