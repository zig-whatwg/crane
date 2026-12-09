//! Generated from: speech-api.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SpeechRecognitionResultImpl = @import("impls").SpeechRecognitionResult;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const SpeechRecognitionAlternative = @import("interfaces").SpeechRecognitionAlternative;

pub const SpeechRecognitionResult = struct {
    pub const Meta = struct {
        pub const name = "SpeechRecognitionResult";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "SecureContext" },
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("SpeechRecognitionResult", implemented, .{
            .{ "length", "get_length", null },
            .{ "isFinal", "get_isFinal", null },
            .{ "speechStartTime", "get_speechStartTime", null },
            .{ "speechEndTime", "get_speechEndTime", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "item", "call_item", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "item",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("SpeechRecognitionResult", implemented, .{
            .{ "length", "get_length", null },
            .{ "isFinal", "get_isFinal", null },
            .{ "speechStartTime", "get_speechStartTime", null },
            .{ "speechEndTime", "get_speechEndTime", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("SpeechRecognitionResult", implemented, .{});

        pub const has_constructor = false;

        /// WebIDL 2.5.6 special operations, own or inherited (the derived-most):
        /// the function that runs each. The binding installs indexed and named
        /// property handlers from this table (webidl.SpecialOperations).
        pub const special_operations: webidl.SpecialOperations = .{
            .indexed_getter = .{ .function = "call_item", .implemented = false },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*SpeechRecognitionResultImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_isFinal = if (implemented.get_isFinal) &get_isFinal else null,
        .get_length = if (implemented.get_length) &get_length else null,
        .get_speechEndTime = if (implemented.get_speechEndTime) &get_speechEndTime else null,
        .get_speechStartTime = if (implemented.get_speechStartTime) &get_speechStartTime else null,

        .call_item = if (implemented.call_item) &call_item else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("SpeechRecognitionResult has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(SpeechRecognitionResultImpl, "init") and @hasDecl(SpeechRecognitionResultImpl, "initOwn")) @compileError("SpeechRecognitionResultImpl defines both init and initOwn");
        if (comptime @hasDecl(SpeechRecognitionResultImpl, "init")) return SpeechRecognitionResultImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(SpeechRecognitionResultImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try SpeechRecognitionResultImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(SpeechRecognitionResultImpl, "init")) return false;
        if (comptime @hasDecl(SpeechRecognitionResultImpl, "construction_args")) {
            inline for (SpeechRecognitionResultImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(SpeechRecognitionResultImpl, "deinit") and @hasDecl(SpeechRecognitionResultImpl, "deinitOwn")) @compileError("SpeechRecognitionResultImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(SpeechRecognitionResultImpl, "deinit")) return SpeechRecognitionResultImpl.deinit(instance);
        if (comptime @hasDecl(SpeechRecognitionResultImpl, "deinitOwn")) SpeechRecognitionResultImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "SpeechRecognitionResult")) {
            if (comptime @hasDecl(impls.SpeechRecognitionResult, "installHooks")) impls.SpeechRecognitionResult.installHooks();
        }
    }

    pub fn get_length(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_length) @compileError("SpeechRecognitionResultImpl declares no get_length: SpeechRecognitionResult.length is not implemented");
        return try SpeechRecognitionResultImpl.get_length(instance);
    }

    pub fn get_isFinal(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_isFinal) @compileError("SpeechRecognitionResultImpl declares no get_isFinal: SpeechRecognitionResult.isFinal is not implemented");
        return try SpeechRecognitionResultImpl.get_isFinal(instance);
    }

    pub fn get_speechStartTime(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_speechStartTime) @compileError("SpeechRecognitionResultImpl declares no get_speechStartTime: SpeechRecognitionResult.speechStartTime is not implemented");
        return try SpeechRecognitionResultImpl.get_speechStartTime(instance);
    }

    pub fn get_speechEndTime(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_speechEndTime) @compileError("SpeechRecognitionResultImpl declares no get_speechEndTime: SpeechRecognitionResult.speechEndTime is not implemented");
        return try SpeechRecognitionResultImpl.get_speechEndTime(instance);
    }

    pub fn call_item(instance: *runtime.Instance, index: u32) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_item) @compileError("SpeechRecognitionResultImpl declares no call_item: SpeechRecognitionResult.item is not implemented");

        return try SpeechRecognitionResultImpl.call_item(instance, index);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_length = false, // SpeechRecognitionResultImpl.get_length is a NotImplemented stub
        .get_isFinal = false, // SpeechRecognitionResultImpl.get_isFinal is a NotImplemented stub
        .get_speechStartTime = false, // SpeechRecognitionResultImpl.get_speechStartTime is a NotImplemented stub
        .get_speechEndTime = false, // SpeechRecognitionResultImpl.get_speechEndTime is a NotImplemented stub
        .call_item = false, // SpeechRecognitionResultImpl.call_item is a NotImplemented stub
    };
};
