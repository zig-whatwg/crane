//! Generated from: media-source.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const ManagedSourceBufferImpl = @import("impls").ManagedSourceBuffer;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const SourceBuffer = @import("interfaces").SourceBuffer;
const AppendMode = @import("enums").AppendMode;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const AudioTrackList = @import("interfaces").AudioTrackList;
const TextTrackList = @import("interfaces").TextTrackList;
const TimeRanges = @import("interfaces").TimeRanges;
const Event = @import("interfaces").Event;
const Observable = @import("interfaces").Observable;
const BufferSource = @import("typedefs").BufferSource;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const VideoTrackList = @import("interfaces").VideoTrackList;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const EventHandler = @import("typedefs").EventHandler;
const DOMString = @import("typedefs").DOMString;

pub const ManagedSourceBuffer = struct {
    pub const Meta = struct {
        pub const name = "ManagedSourceBuffer";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = SourceBuffer.State;
        pub const ParentInterface = SourceBuffer;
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
        pub const properties = webidl.exposure.attributes("ManagedSourceBuffer", implemented, .{
            .{ "onbufferedchange", "get_onbufferedchange", "set_onbufferedchange" },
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
            "appendBuffer",
            "abort",
            "changeType",
            "remove",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("ManagedSourceBuffer", implemented, .{
            .{ "onbufferedchange", "get_onbufferedchange", "set_onbufferedchange" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("ManagedSourceBuffer", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*ManagedSourceBufferImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_onbufferedchange = if (implemented.get_onbufferedchange) &get_onbufferedchange else null,

        .set_onbufferedchange = if (implemented.set_onbufferedchange) &set_onbufferedchange else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("ManagedSourceBuffer has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(ManagedSourceBufferImpl, "init") and @hasDecl(ManagedSourceBufferImpl, "initOwn")) @compileError("ManagedSourceBufferImpl defines both init and initOwn");
        if (comptime @hasDecl(ManagedSourceBufferImpl, "init")) return ManagedSourceBufferImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(ManagedSourceBufferImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try ManagedSourceBufferImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(ManagedSourceBufferImpl, "init")) return false;
        if (comptime @hasDecl(ManagedSourceBufferImpl, "construction_args")) {
            inline for (ManagedSourceBufferImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(ManagedSourceBufferImpl, "deinit") and @hasDecl(ManagedSourceBufferImpl, "deinitOwn")) @compileError("ManagedSourceBufferImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(ManagedSourceBufferImpl, "deinit")) return ManagedSourceBufferImpl.deinit(instance);
        if (comptime @hasDecl(ManagedSourceBufferImpl, "deinitOwn")) ManagedSourceBufferImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "ManagedSourceBuffer")) {
            if (comptime @hasDecl(impls.ManagedSourceBuffer, "installHooks")) impls.ManagedSourceBuffer.installHooks();
        }
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onbufferedchange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(ManagedSourceBufferImpl, "get_onbufferedchange")) @compileError("ManagedSourceBufferImpl.get_onbufferedchange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onbufferedchange");
    }

    pub fn set_onbufferedchange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(ManagedSourceBufferImpl, "set_onbufferedchange")) @compileError("ManagedSourceBufferImpl.set_onbufferedchange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onbufferedchange", value);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{"set_onbufferedchange"};

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_onbufferedchange = true,
        .set_onbufferedchange = true,
    };
};
