//! Generated from: mediasession.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const MediaMetadataImpl = @import("impls").MediaMetadata;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const MediaMetadataInit = @import("dictionaries").MediaMetadataInit;
const ChapterInformation = @import("interfaces").ChapterInformation;
const DOMString = @import("typedefs").DOMString;

pub const MediaMetadata = struct {
    pub const Meta = struct {
        pub const name = "MediaMetadata";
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
        pub const properties = webidl.exposure.attributes("MediaMetadata", implemented, .{
            .{ "title", "get_title", "set_title" },
            .{ "artist", "get_artist", "set_artist" },
            .{ "album", "get_album", "set_album" },
            .{ "artwork", "get_artwork", "set_artwork" },
            .{ "chapterInfo", "get_chapterInfo", null },
        });

        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and
        /// the binding gives each isolated world a frozen array of its own.
        pub const frozen_array_attributes = .{
            "artwork",
            "chapterInfo",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("MediaMetadata", implemented, .{
            .{ "title", "get_title", "set_title" },
            .{ "artist", "get_artist", "set_artist" },
            .{ "album", "get_album", "set_album" },
            .{ "artwork", "get_artwork", "set_artwork" },
            .{ "chapterInfo", "get_chapterInfo", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("MediaMetadata", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_chapterInfo: ?runtime.JSValue = null,
            _internal: ?*MediaMetadataImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_album = if (implemented.get_album) &get_album else null,
        .get_artist = if (implemented.get_artist) &get_artist else null,
        .get_artwork = if (implemented.get_artwork) &get_artwork else null,
        .get_chapterInfo = if (implemented.get_chapterInfo) &get_chapterInfo else null,
        .get_title = if (implemented.get_title) &get_title else null,

        .set_album = if (implemented.set_album) &set_album else null,
        .set_artist = if (implemented.set_artist) &set_artist else null,
        .set_artwork = if (implemented.set_artwork) &set_artwork else null,
        .set_title = if (implemented.set_title) &set_title else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("MediaMetadata has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(MediaMetadataImpl, "init") and @hasDecl(MediaMetadataImpl, "initOwn")) @compileError("MediaMetadataImpl defines both init and initOwn");
        if (comptime @hasDecl(MediaMetadataImpl, "init")) return MediaMetadataImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(MediaMetadataImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try MediaMetadataImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(MediaMetadataImpl, "init")) return false;
        if (comptime @hasDecl(MediaMetadataImpl, "construction_args")) {
            inline for (MediaMetadataImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(MediaMetadataImpl, "deinit") and @hasDecl(MediaMetadataImpl, "deinitOwn")) @compileError("MediaMetadataImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(MediaMetadataImpl, "deinit")) return MediaMetadataImpl.deinit(instance);
        if (comptime @hasDecl(MediaMetadataImpl, "deinitOwn")) MediaMetadataImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "MediaMetadata")) {
            if (comptime @hasDecl(impls.MediaMetadata, "installHooks")) impls.MediaMetadata.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, init_data: webidl.Opt(MediaMetadataInit)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("MediaMetadataImpl declares no call_constructor: MediaMetadata's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(MediaMetadataImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try MediaMetadataImpl.call_constructor(instance, init_data);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try MediaMetadataImpl.call_constructor(ctx, init_data);
        }
    }

    pub fn get_title(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_title) @compileError("MediaMetadataImpl declares no get_title: MediaMetadata.title is not implemented");
        return try MediaMetadataImpl.get_title(instance);
    }

    pub fn set_title(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_title) @compileError("MediaMetadataImpl declares no set_title: MediaMetadata.title is not implemented");
        try MediaMetadataImpl.set_title(instance, value);
    }

    pub fn get_artist(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_artist) @compileError("MediaMetadataImpl declares no get_artist: MediaMetadata.artist is not implemented");
        return try MediaMetadataImpl.get_artist(instance);
    }

    pub fn set_artist(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_artist) @compileError("MediaMetadataImpl declares no set_artist: MediaMetadata.artist is not implemented");
        try MediaMetadataImpl.set_artist(instance, value);
    }

    pub fn get_album(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_album) @compileError("MediaMetadataImpl declares no get_album: MediaMetadata.album is not implemented");
        return try MediaMetadataImpl.get_album(instance);
    }

    pub fn set_album(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_album) @compileError("MediaMetadataImpl declares no set_album: MediaMetadata.album is not implemented");
        try MediaMetadataImpl.set_album(instance, value);
    }

    pub fn get_artwork(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_artwork) @compileError("MediaMetadataImpl declares no get_artwork: MediaMetadata.artwork is not implemented");
        return try MediaMetadataImpl.get_artwork(instance);
    }

    pub fn set_artwork(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        if (comptime !implemented.set_artwork) @compileError("MediaMetadataImpl declares no set_artwork: MediaMetadata.artwork is not implemented");
        try MediaMetadataImpl.set_artwork(instance, value);
    }

    /// Extended attributes: [SameObject]
    pub fn get_chapterInfo(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_chapterInfo) @compileError("MediaMetadataImpl declares no get_chapterInfo: MediaMetadata.chapterInfo is not implemented");
        return try MediaMetadataImpl.get_chapterInfo(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_title = false, // MediaMetadataImpl.get_title is a NotImplemented stub
        .set_title = false, // MediaMetadataImpl.set_title is a NotImplemented stub
        .get_artist = false, // MediaMetadataImpl.get_artist is a NotImplemented stub
        .set_artist = false, // MediaMetadataImpl.set_artist is a NotImplemented stub
        .get_album = false, // MediaMetadataImpl.get_album is a NotImplemented stub
        .set_album = false, // MediaMetadataImpl.set_album is a NotImplemented stub
        .get_artwork = false, // MediaMetadataImpl.get_artwork is a NotImplemented stub
        .set_artwork = false, // MediaMetadataImpl.set_artwork is a NotImplemented stub
        .get_chapterInfo = false, // MediaMetadataImpl.get_chapterInfo is a NotImplemented stub
        .call_constructor = @hasDecl(MediaMetadataImpl, "call_constructor"),
    };
};
