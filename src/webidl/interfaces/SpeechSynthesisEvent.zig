//! Generated from: speech-api.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SpeechSynthesisEventImpl = @import("impls").SpeechSynthesisEvent;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Event = @import("interfaces").Event;
const EventTarget = @import("interfaces").EventTarget;
const SpeechSynthesisEventInit = @import("dictionaries").SpeechSynthesisEventInit;
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const EventInit = @import("dictionaries").EventInit;
const SpeechSynthesisUtterance = @import("interfaces").SpeechSynthesisUtterance;
const DOMString = @import("typedefs").DOMString;

pub const SpeechSynthesisEvent = struct {
    pub const Meta = struct {
        pub const name = "SpeechSynthesisEvent";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = Event.State;
        pub const ParentInterface = Event;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("SpeechSynthesisEvent", implemented, .{
            .{ "utterance", "get_utterance", null },
            .{ "charIndex", "get_charIndex", null },
            .{ "charLength", "get_charLength", null },
            .{ "elapsedTime", "get_elapsedTime", null },
            .{ "name", "get_name", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "composedPath",
            "stopPropagation",
            "stopImmediatePropagation",
            "preventDefault",
            "initEvent",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("SpeechSynthesisEvent", implemented, .{
            .{ "utterance", "get_utterance", null },
            .{ "charIndex", "get_charIndex", null },
            .{ "charLength", "get_charLength", null },
            .{ "elapsedTime", "get_elapsedTime", null },
            .{ "name", "get_name", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("SpeechSynthesisEvent", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*SpeechSynthesisEventImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_charIndex = if (implemented.get_charIndex) &get_charIndex else null,
        .get_charLength = if (implemented.get_charLength) &get_charLength else null,
        .get_elapsedTime = if (implemented.get_elapsedTime) &get_elapsedTime else null,
        .get_name = if (implemented.get_name) &get_name else null,
        .get_utterance = if (implemented.get_utterance) &get_utterance else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("SpeechSynthesisEvent has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(SpeechSynthesisEventImpl, "init") and @hasDecl(SpeechSynthesisEventImpl, "initOwn")) @compileError("SpeechSynthesisEventImpl defines both init and initOwn");
        if (comptime @hasDecl(SpeechSynthesisEventImpl, "init")) return SpeechSynthesisEventImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(SpeechSynthesisEventImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try SpeechSynthesisEventImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(SpeechSynthesisEventImpl, "init")) return false;
        if (comptime @hasDecl(SpeechSynthesisEventImpl, "construction_args")) {
            inline for (SpeechSynthesisEventImpl.construction_args) |arg| {
                if (comptime std.mem.eql(u8, arg, name)) return true;
            }
        }
        return Meta.ParentInterface.takesConstructionArg(name);
    }

    /// The vtable's destructor: the destruction chain.
    pub fn deinit(instance: *runtime.Instance) void {
        deinitChain(instance);
    }

    /// The destruction chain: the impl's own part (`deinitOwn`), then the
    /// parent interface's - construction in reverse. An impl that still
    /// defines `deinit` chains by hand.
    pub inline fn deinitChain(instance: *runtime.Instance) void {
        if (comptime @hasDecl(SpeechSynthesisEventImpl, "deinit") and @hasDecl(SpeechSynthesisEventImpl, "deinitOwn")) @compileError("SpeechSynthesisEventImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(SpeechSynthesisEventImpl, "deinit")) return SpeechSynthesisEventImpl.deinit(instance);
        if (comptime @hasDecl(SpeechSynthesisEventImpl, "deinitOwn")) SpeechSynthesisEventImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "SpeechSynthesisEvent")) {
            if (comptime @hasDecl(impls.SpeechSynthesisEvent, "installHooks")) impls.SpeechSynthesisEvent.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 2;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, @"type": runtime.DOMString, eventInitDict: SpeechSynthesisEventInit) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("SpeechSynthesisEventImpl declares no call_constructor: SpeechSynthesisEvent's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(SpeechSynthesisEventImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try SpeechSynthesisEventImpl.call_constructor(instance, @"type", eventInitDict);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try SpeechSynthesisEventImpl.call_constructor(ctx, @"type", eventInitDict);
        }
    }

    pub fn get_utterance(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_utterance) @compileError("SpeechSynthesisEventImpl declares no get_utterance: SpeechSynthesisEvent.utterance is not implemented");
        return try SpeechSynthesisEventImpl.get_utterance(instance);
    }

    pub fn get_charIndex(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_charIndex) @compileError("SpeechSynthesisEventImpl declares no get_charIndex: SpeechSynthesisEvent.charIndex is not implemented");
        return try SpeechSynthesisEventImpl.get_charIndex(instance);
    }

    pub fn get_charLength(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_charLength) @compileError("SpeechSynthesisEventImpl declares no get_charLength: SpeechSynthesisEvent.charLength is not implemented");
        return try SpeechSynthesisEventImpl.get_charLength(instance);
    }

    pub fn get_elapsedTime(instance: *runtime.Instance) anyerror!f32 {
        if (comptime !implemented.get_elapsedTime) @compileError("SpeechSynthesisEventImpl declares no get_elapsedTime: SpeechSynthesisEvent.elapsedTime is not implemented");
        return try SpeechSynthesisEventImpl.get_elapsedTime(instance);
    }

    pub fn get_name(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_name) @compileError("SpeechSynthesisEventImpl declares no get_name: SpeechSynthesisEvent.name is not implemented");
        return try SpeechSynthesisEventImpl.get_name(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_utterance = false, // SpeechSynthesisEventImpl.get_utterance is a NotImplemented stub
        .get_charIndex = false, // SpeechSynthesisEventImpl.get_charIndex is a NotImplemented stub
        .get_charLength = false, // SpeechSynthesisEventImpl.get_charLength is a NotImplemented stub
        .get_elapsedTime = false, // SpeechSynthesisEventImpl.get_elapsedTime is a NotImplemented stub
        .get_name = false, // SpeechSynthesisEventImpl.get_name is a NotImplemented stub
        .call_constructor = @hasDecl(SpeechSynthesisEventImpl, "call_constructor"),
    };
};
