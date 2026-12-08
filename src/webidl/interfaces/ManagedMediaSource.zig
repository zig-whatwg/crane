//! Generated from: media-source.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const ManagedMediaSourceImpl = @import("impls").ManagedMediaSource;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const MediaSource = @import("interfaces").MediaSource;
const EndOfStreamError = @import("enums").EndOfStreamError;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const DOMString = @import("typedefs").DOMString;
const MediaSourceHandle = @import("interfaces").MediaSourceHandle;
const Event = @import("interfaces").Event;
const Observable = @import("interfaces").Observable;
const SourceBufferList = @import("interfaces").SourceBufferList;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const SourceBuffer = @import("interfaces").SourceBuffer;
const EventListener = @import("interfaces").EventListener;
const ReadyState = @import("enums").ReadyState;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const EventHandler = @import("typedefs").EventHandler;

pub const ManagedMediaSource = struct {
    pub const Meta = struct {
        pub const name = "ManagedMediaSource";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = MediaSource.State;
        pub const ParentInterface = MediaSource;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "DedicatedWorker" } } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .DedicatedWorker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("ManagedMediaSource", implemented, .{
            .{ "streaming", "get_streaming", null },
            .{ "onstartstreaming", "get_onstartstreaming", "set_onstartstreaming" },
            .{ "onendstreaming", "get_onendstreaming", "set_onendstreaming" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
            "addSourceBuffer",
            "removeSourceBuffer",
            "endOfStream",
            "setLiveSeekableRange",
            "clearLiveSeekableRange",
            "isTypeSupported",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("ManagedMediaSource", implemented, .{
            .{ "streaming", "get_streaming", null },
            .{ "onstartstreaming", "get_onstartstreaming", "set_onstartstreaming" },
            .{ "onendstreaming", "get_onendstreaming", "set_onendstreaming" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("ManagedMediaSource", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*ManagedMediaSourceImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_onendstreaming = if (implemented.get_onendstreaming) &get_onendstreaming else null,
        .get_onstartstreaming = if (implemented.get_onstartstreaming) &get_onstartstreaming else null,
        .get_streaming = if (implemented.get_streaming) &get_streaming else null,

        .set_onendstreaming = if (implemented.set_onendstreaming) &set_onendstreaming else null,
        .set_onstartstreaming = if (implemented.set_onstartstreaming) &set_onstartstreaming else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("ManagedMediaSource has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(ManagedMediaSourceImpl, "init") and @hasDecl(ManagedMediaSourceImpl, "initOwn")) @compileError("ManagedMediaSourceImpl defines both init and initOwn");
        if (comptime @hasDecl(ManagedMediaSourceImpl, "init")) return ManagedMediaSourceImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(ManagedMediaSourceImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try ManagedMediaSourceImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(ManagedMediaSourceImpl, "init")) return false;
        if (comptime @hasDecl(ManagedMediaSourceImpl, "construction_args")) {
            inline for (ManagedMediaSourceImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(ManagedMediaSourceImpl, "deinit") and @hasDecl(ManagedMediaSourceImpl, "deinitOwn")) @compileError("ManagedMediaSourceImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(ManagedMediaSourceImpl, "deinit")) return ManagedMediaSourceImpl.deinit(instance);
        if (comptime @hasDecl(ManagedMediaSourceImpl, "deinitOwn")) ManagedMediaSourceImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "ManagedMediaSource")) {
            if (comptime @hasDecl(impls.ManagedMediaSource, "installHooks")) impls.ManagedMediaSource.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("ManagedMediaSourceImpl declares no call_constructor: ManagedMediaSource's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(ManagedMediaSourceImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try ManagedMediaSourceImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try ManagedMediaSourceImpl.call_constructor(ctx);
        }
    }

    pub fn get_streaming(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_streaming) @compileError("ManagedMediaSourceImpl declares no get_streaming: ManagedMediaSource.streaming is not implemented");
        return try ManagedMediaSourceImpl.get_streaming(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onstartstreaming(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(ManagedMediaSourceImpl, "get_onstartstreaming")) @compileError("ManagedMediaSourceImpl.get_onstartstreaming was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onstartstreaming");
    }

    pub fn set_onstartstreaming(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(ManagedMediaSourceImpl, "set_onstartstreaming")) @compileError("ManagedMediaSourceImpl.set_onstartstreaming was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onstartstreaming", value);
    }

    pub fn get_onendstreaming(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(ManagedMediaSourceImpl, "get_onendstreaming")) @compileError("ManagedMediaSourceImpl.get_onendstreaming was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onendstreaming");
    }

    pub fn set_onendstreaming(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(ManagedMediaSourceImpl, "set_onendstreaming")) @compileError("ManagedMediaSourceImpl.set_onendstreaming was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onendstreaming", value);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onstartstreaming", "set_onendstreaming" };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_streaming = false, // ManagedMediaSourceImpl.get_streaming is a NotImplemented stub
        .get_onstartstreaming = true,
        .set_onstartstreaming = true,
        .get_onendstreaming = true,
        .set_onendstreaming = true,
        .call_constructor = @hasDecl(ManagedMediaSourceImpl, "call_constructor"),
    };
};
