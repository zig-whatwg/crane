//! Generated from: mediacapture-fromelement.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CanvasCaptureMediaStreamTrackImpl = @import("impls").CanvasCaptureMediaStreamTrack;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const MediaStreamTrack = @import("interfaces").MediaStreamTrack;
const MediaStreamTrackAudioStatsOrMediaStreamTrackVideoStats = @import("typedefs").MediaStreamTrackAudioStatsOrMediaStreamTrackVideoStats;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const CaptureHandle = @import("dictionaries").CaptureHandle;
const DOMString = @import("typedefs").DOMString;
const MediaTrackSettings = @import("dictionaries").MediaTrackSettings;
const MediaStreamTrackState = @import("enums").MediaStreamTrackState;
const MediaTrackConstraints = @import("dictionaries").MediaTrackConstraints;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const CaptureAction = @import("enums").CaptureAction;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const MediaTrackCapabilities = @import("dictionaries").MediaTrackCapabilities;
const EventListener = @import("interfaces").EventListener;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const EventHandler = @import("typedefs").EventHandler;
const HTMLCanvasElement = @import("interfaces").HTMLCanvasElement;

pub const CanvasCaptureMediaStreamTrack = struct {
    pub const Meta = struct {
        pub const name = "CanvasCaptureMediaStreamTrack";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = MediaStreamTrack.State;
        pub const ParentInterface = MediaStreamTrack;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("CanvasCaptureMediaStreamTrack", implemented, .{
            .{ "canvas", "get_canvas", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "requestFrame", "call_requestFrame", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "requestFrame",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
            "clone",
            "stop",
            "getCapabilities",
            "getConstraints",
            "getSettings",
            "applyConstraints",
            "getCaptureHandle",
            "getSupportedCaptureActions",
            "sendCaptureAction",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CanvasCaptureMediaStreamTrack", implemented, .{
            .{ "canvas", "get_canvas", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CanvasCaptureMediaStreamTrack", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CanvasCaptureMediaStreamTrackImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_canvas = if (implemented.get_canvas) &get_canvas else null,

        .call_requestFrame = if (implemented.call_requestFrame) &call_requestFrame else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("CanvasCaptureMediaStreamTrack has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(CanvasCaptureMediaStreamTrackImpl, "init") and @hasDecl(CanvasCaptureMediaStreamTrackImpl, "initOwn")) @compileError("CanvasCaptureMediaStreamTrackImpl defines both init and initOwn");
        if (comptime @hasDecl(CanvasCaptureMediaStreamTrackImpl, "init")) return CanvasCaptureMediaStreamTrackImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(CanvasCaptureMediaStreamTrackImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try CanvasCaptureMediaStreamTrackImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(CanvasCaptureMediaStreamTrackImpl, "init")) return false;
        if (comptime @hasDecl(CanvasCaptureMediaStreamTrackImpl, "construction_args")) {
            inline for (CanvasCaptureMediaStreamTrackImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(CanvasCaptureMediaStreamTrackImpl, "deinit") and @hasDecl(CanvasCaptureMediaStreamTrackImpl, "deinitOwn")) @compileError("CanvasCaptureMediaStreamTrackImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(CanvasCaptureMediaStreamTrackImpl, "deinit")) return CanvasCaptureMediaStreamTrackImpl.deinit(instance);
        if (comptime @hasDecl(CanvasCaptureMediaStreamTrackImpl, "deinitOwn")) CanvasCaptureMediaStreamTrackImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CanvasCaptureMediaStreamTrack")) {
            if (comptime @hasDecl(impls.CanvasCaptureMediaStreamTrack, "installHooks")) impls.CanvasCaptureMediaStreamTrack.installHooks();
        }
    }

    pub fn get_canvas(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_canvas) @compileError("CanvasCaptureMediaStreamTrackImpl declares no get_canvas: CanvasCaptureMediaStreamTrack.canvas is not implemented");
        return try CanvasCaptureMediaStreamTrackImpl.get_canvas(instance);
    }

    pub fn call_requestFrame(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_requestFrame) @compileError("CanvasCaptureMediaStreamTrackImpl declares no call_requestFrame: CanvasCaptureMediaStreamTrack.requestFrame is not implemented");
        return try CanvasCaptureMediaStreamTrackImpl.call_requestFrame(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_canvas = false, // CanvasCaptureMediaStreamTrackImpl.get_canvas is a NotImplemented stub
        .call_requestFrame = false, // CanvasCaptureMediaStreamTrackImpl.call_requestFrame is a NotImplemented stub
    };
};
