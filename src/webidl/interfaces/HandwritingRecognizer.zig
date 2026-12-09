//! Generated from: handwriting-recognition.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const HandwritingRecognizerImpl = @import("impls").HandwritingRecognizer;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const HandwritingDrawing = @import("interfaces").HandwritingDrawing;
const HandwritingHints = @import("dictionaries").HandwritingHints;

pub const HandwritingRecognizer = struct {
    pub const Meta = struct {
        pub const name = "HandwritingRecognizer";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Globals with no interface object for this interface (golden rule 2:
        /// src/webidl/codegen/interface_object_removals.zig); "*" is every global.
        pub const no_interface_object_in = .{"*"};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("HandwritingRecognizer", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "startDrawing", "call_startDrawing", 0 },
            .{ "finish", "call_finish", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "startDrawing",
            "finish",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("HandwritingRecognizer", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("HandwritingRecognizer", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*HandwritingRecognizerImpl.InternalState = null,
        },
    );

    const delegates = .{
        .call_finish = if (implemented.call_finish) &call_finish else null,
        .call_startDrawing = if (implemented.call_startDrawing) &call_startDrawing else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("HandwritingRecognizer has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(HandwritingRecognizerImpl, "init") and @hasDecl(HandwritingRecognizerImpl, "initOwn")) @compileError("HandwritingRecognizerImpl defines both init and initOwn");
        if (comptime @hasDecl(HandwritingRecognizerImpl, "init")) return HandwritingRecognizerImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(HandwritingRecognizerImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try HandwritingRecognizerImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(HandwritingRecognizerImpl, "init")) return false;
        if (comptime @hasDecl(HandwritingRecognizerImpl, "construction_args")) {
            inline for (HandwritingRecognizerImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(HandwritingRecognizerImpl, "deinit") and @hasDecl(HandwritingRecognizerImpl, "deinitOwn")) @compileError("HandwritingRecognizerImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(HandwritingRecognizerImpl, "deinit")) return HandwritingRecognizerImpl.deinit(instance);
        if (comptime @hasDecl(HandwritingRecognizerImpl, "deinitOwn")) HandwritingRecognizerImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "HandwritingRecognizer")) {
            if (comptime @hasDecl(impls.HandwritingRecognizer, "installHooks")) impls.HandwritingRecognizer.installHooks();
        }
    }

    pub fn call_finish(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_finish) @compileError("HandwritingRecognizerImpl declares no call_finish: HandwritingRecognizer.finish is not implemented");
        return try HandwritingRecognizerImpl.call_finish(instance);
    }

    pub fn call_startDrawing(instance: *runtime.Instance, hints: webidl.Opt(HandwritingHints)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_startDrawing) @compileError("HandwritingRecognizerImpl declares no call_startDrawing: HandwritingRecognizer.startDrawing is not implemented");

        return try HandwritingRecognizerImpl.call_startDrawing(instance, hints);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_finish = false, // HandwritingRecognizerImpl.call_finish is a NotImplemented stub
        .call_startDrawing = false, // HandwritingRecognizerImpl.call_startDrawing is a NotImplemented stub
    };
};
