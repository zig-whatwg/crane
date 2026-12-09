//! Generated from: mediacapture-region.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const BrowserCaptureMediaStreamTrackImpl = @import("impls").BrowserCaptureMediaStreamTrack;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const MediaStreamTrack = @import("interfaces").MediaStreamTrack;
const MediaStreamTrackAudioStatsOrMediaStreamTrackVideoStats = @import("typedefs").MediaStreamTrackAudioStatsOrMediaStreamTrackVideoStats;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const CaptureHandle = @import("dictionaries").CaptureHandle;
const CropTarget = @import("interfaces").CropTarget;
const MediaTrackSettings = @import("dictionaries").MediaTrackSettings;
const RestrictionTarget = @import("interfaces").RestrictionTarget;
const MediaStreamTrackState = @import("enums").MediaStreamTrackState;
const MediaTrackConstraints = @import("dictionaries").MediaTrackConstraints;
const Event = @import("interfaces").Event;
const Observable = @import("interfaces").Observable;
const CaptureAction = @import("enums").CaptureAction;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const MediaTrackCapabilities = @import("dictionaries").MediaTrackCapabilities;
const EventListener = @import("interfaces").EventListener;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const EventHandler = @import("typedefs").EventHandler;
const DOMString = @import("typedefs").DOMString;

pub const BrowserCaptureMediaStreamTrack = struct {
    pub const Meta = struct {
        pub const name = "BrowserCaptureMediaStreamTrack";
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
        pub const properties = webidl.exposure.attributes("BrowserCaptureMediaStreamTrack", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "cropTo", "call_cropTo", 1 },
            .{ "clone", "call_clone", 0 },
            .{ "restrictTo", "call_restrictTo", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "cropTo",
            "clone",
            "restrictTo",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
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
        pub const eager_properties = webidl.exposure.attributes("BrowserCaptureMediaStreamTrack", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("BrowserCaptureMediaStreamTrack", implemented, .{});

        pub const has_constructor = false;
        /// Member-level [Exposed] overrides; unlisted members inherit the interface.
        pub const exposed_members = .{
            .{ "restrictTo", .{"Window"} },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*BrowserCaptureMediaStreamTrackImpl.InternalState = null,
        },
    );

    const delegates = .{
        .call_clone = if (implemented.call_clone) &call_clone else null,
        .call_cropTo = if (implemented.call_cropTo) &call_cropTo else null,
        .call_restrictTo = if (implemented.call_restrictTo) &call_restrictTo else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("BrowserCaptureMediaStreamTrack has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(BrowserCaptureMediaStreamTrackImpl, "init") and @hasDecl(BrowserCaptureMediaStreamTrackImpl, "initOwn")) @compileError("BrowserCaptureMediaStreamTrackImpl defines both init and initOwn");
        if (comptime @hasDecl(BrowserCaptureMediaStreamTrackImpl, "init")) return BrowserCaptureMediaStreamTrackImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(BrowserCaptureMediaStreamTrackImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try BrowserCaptureMediaStreamTrackImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(BrowserCaptureMediaStreamTrackImpl, "init")) return false;
        if (comptime @hasDecl(BrowserCaptureMediaStreamTrackImpl, "construction_args")) {
            inline for (BrowserCaptureMediaStreamTrackImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(BrowserCaptureMediaStreamTrackImpl, "deinit") and @hasDecl(BrowserCaptureMediaStreamTrackImpl, "deinitOwn")) @compileError("BrowserCaptureMediaStreamTrackImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(BrowserCaptureMediaStreamTrackImpl, "deinit")) return BrowserCaptureMediaStreamTrackImpl.deinit(instance);
        if (comptime @hasDecl(BrowserCaptureMediaStreamTrackImpl, "deinitOwn")) BrowserCaptureMediaStreamTrackImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "BrowserCaptureMediaStreamTrack")) {
            if (comptime @hasDecl(impls.BrowserCaptureMediaStreamTrack, "installHooks")) impls.BrowserCaptureMediaStreamTrack.installHooks();
        }
    }

    pub fn call_cropTo(instance: *runtime.Instance, cropTarget: ?*runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_cropTo) @compileError("BrowserCaptureMediaStreamTrackImpl declares no call_cropTo: BrowserCaptureMediaStreamTrack.cropTo is not implemented");

        return try BrowserCaptureMediaStreamTrackImpl.call_cropTo(instance, cropTarget);
    }

    /// Extended attributes: [Exposed=Window]
    pub fn call_restrictTo(instance: *runtime.Instance, restrictiontarget_param: ?*runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_restrictTo) @compileError("BrowserCaptureMediaStreamTrackImpl declares no call_restrictTo: BrowserCaptureMediaStreamTrack.restrictTo is not implemented");

        return try BrowserCaptureMediaStreamTrackImpl.call_restrictTo(instance, restrictiontarget_param);
    }

    pub fn call_clone(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_clone) @compileError("BrowserCaptureMediaStreamTrackImpl declares no call_clone: BrowserCaptureMediaStreamTrack.clone is not implemented");
        return try BrowserCaptureMediaStreamTrackImpl.call_clone(instance);
    }

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_cropTo", 0, "CropTarget" },
        .{ "call_restrictTo", 0, "RestrictionTarget" },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_cropTo",
        "call_restrictTo",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_cropTo = false, // BrowserCaptureMediaStreamTrackImpl.call_cropTo is a NotImplemented stub
        .call_restrictTo = false, // BrowserCaptureMediaStreamTrackImpl.call_restrictTo is a NotImplemented stub
        .call_clone = false, // BrowserCaptureMediaStreamTrackImpl.call_clone is a NotImplemented stub
    };
};
