//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const VideoTrackImpl = @import("impls").VideoTrack;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const SourceBuffer = @import("interfaces").SourceBuffer;
const DOMString = @import("typedefs").DOMString;

pub const VideoTrack = struct {
    pub const Meta = struct {
        pub const name = "VideoTrack";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("VideoTrack", implemented, .{
            .{ "id", "get_id", null },
            .{ "kind", "get_kind", null },
            .{ "label", "get_label", null },
            .{ "language", "get_language", null },
            .{ "selected", "get_selected", "set_selected" },
            .{ "sourceBuffer", "get_sourceBuffer", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("VideoTrack", implemented, .{
            .{ "id", "get_id", null },
            .{ "kind", "get_kind", null },
            .{ "label", "get_label", null },
            .{ "language", "get_language", null },
            .{ "selected", "get_selected", "set_selected" },
            .{ "sourceBuffer", "get_sourceBuffer", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("VideoTrack", implemented, .{});

        pub const has_constructor = false;
        /// Member-level [Exposed] overrides; unlisted members inherit the interface.
        pub const exposed_members = .{
            .{ "sourceBuffer", .{"Window"} },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*VideoTrackImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_id = if (implemented.get_id) &get_id else null,
        .get_kind = if (implemented.get_kind) &get_kind else null,
        .get_label = if (implemented.get_label) &get_label else null,
        .get_language = if (implemented.get_language) &get_language else null,
        .get_selected = if (implemented.get_selected) &get_selected else null,
        .get_sourceBuffer = if (implemented.get_sourceBuffer) &get_sourceBuffer else null,

        .set_selected = if (implemented.set_selected) &set_selected else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("VideoTrack has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(VideoTrackImpl, "init") and @hasDecl(VideoTrackImpl, "initOwn")) @compileError("VideoTrackImpl defines both init and initOwn");
        if (comptime @hasDecl(VideoTrackImpl, "init")) return VideoTrackImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(VideoTrackImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try VideoTrackImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(VideoTrackImpl, "init")) return false;
        if (comptime @hasDecl(VideoTrackImpl, "construction_args")) {
            inline for (VideoTrackImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(VideoTrackImpl, "deinit") and @hasDecl(VideoTrackImpl, "deinitOwn")) @compileError("VideoTrackImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(VideoTrackImpl, "deinit")) return VideoTrackImpl.deinit(instance);
        if (comptime @hasDecl(VideoTrackImpl, "deinitOwn")) VideoTrackImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "VideoTrack")) {
            if (comptime @hasDecl(impls.VideoTrack, "installHooks")) impls.VideoTrack.installHooks();
        }
    }

    pub fn get_id(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_id) @compileError("VideoTrackImpl declares no get_id: VideoTrack.id is not implemented");
        return try VideoTrackImpl.get_id(instance);
    }

    pub fn get_kind(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_kind) @compileError("VideoTrackImpl declares no get_kind: VideoTrack.kind is not implemented");
        return try VideoTrackImpl.get_kind(instance);
    }

    pub fn get_label(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_label) @compileError("VideoTrackImpl declares no get_label: VideoTrack.label is not implemented");
        return try VideoTrackImpl.get_label(instance);
    }

    pub fn get_language(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_language) @compileError("VideoTrackImpl declares no get_language: VideoTrack.language is not implemented");
        return try VideoTrackImpl.get_language(instance);
    }

    pub fn get_selected(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_selected) @compileError("VideoTrackImpl declares no get_selected: VideoTrack.selected is not implemented");
        return try VideoTrackImpl.get_selected(instance);
    }

    pub fn set_selected(instance: *runtime.Instance, value: bool) anyerror!void {
        if (comptime !implemented.set_selected) @compileError("VideoTrackImpl declares no set_selected: VideoTrack.selected is not implemented");
        try VideoTrackImpl.set_selected(instance, value);
    }

    /// Extended attributes: [Exposed=Window]
    pub fn get_sourceBuffer(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_sourceBuffer) @compileError("VideoTrackImpl declares no get_sourceBuffer: VideoTrack.sourceBuffer is not implemented");
        return try VideoTrackImpl.get_sourceBuffer(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_id = false, // VideoTrackImpl.get_id is a NotImplemented stub
        .get_kind = false, // VideoTrackImpl.get_kind is a NotImplemented stub
        .get_label = false, // VideoTrackImpl.get_label is a NotImplemented stub
        .get_language = false, // VideoTrackImpl.get_language is a NotImplemented stub
        .get_selected = false, // VideoTrackImpl.get_selected is a NotImplemented stub
        .set_selected = false, // VideoTrackImpl.set_selected is a NotImplemented stub
        .get_sourceBuffer = @hasDecl(VideoTrackImpl, "get_sourceBuffer"),
    };
};
