//! Generated from: mediacapture-streams.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const MediaDeviceInfoImpl = @import("impls").MediaDeviceInfo;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const MediaDeviceKind = @import("enums").MediaDeviceKind;
const DOMString = @import("typedefs").DOMString;

pub const MediaDeviceInfo = struct {
    pub const Meta = struct {
        pub const name = "MediaDeviceInfo";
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

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("MediaDeviceInfo", implemented, .{
            .{ "deviceId", "get_deviceId", null },
            .{ "kind", "get_kind", null },
            .{ "label", "get_label", null },
            .{ "groupId", "get_groupId", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "toJSON", "call_toJSON", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "toJSON",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("MediaDeviceInfo", implemented, .{
            .{ "deviceId", "get_deviceId", null },
            .{ "kind", "get_kind", null },
            .{ "label", "get_label", null },
            .{ "groupId", "get_groupId", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("MediaDeviceInfo", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*MediaDeviceInfoImpl.InternalState = null,
        },
    );

    /// WebIDL 3.7.7.1.1, the default toJSON steps: the attributes they read, in order -
    /// identifier, the interface whose getter runs, its getter. The binding runs them.
    pub const default_to_json = webidl.exposure.rows(.{
        .{ @import("interfaces").MediaDeviceInfo.implemented.get_deviceId, .{ "deviceId", @import("interfaces").MediaDeviceInfo, "get_deviceId" } },
        .{ @import("interfaces").MediaDeviceInfo.implemented.get_kind, .{ "kind", @import("interfaces").MediaDeviceInfo, "get_kind" } },
        .{ @import("interfaces").MediaDeviceInfo.implemented.get_label, .{ "label", @import("interfaces").MediaDeviceInfo, "get_label" } },
        .{ @import("interfaces").MediaDeviceInfo.implemented.get_groupId, .{ "groupId", @import("interfaces").MediaDeviceInfo, "get_groupId" } },
    });

    const delegates = .{
        .get_deviceId = if (implemented.get_deviceId) &get_deviceId else null,
        .get_groupId = if (implemented.get_groupId) &get_groupId else null,
        .get_kind = if (implemented.get_kind) &get_kind else null,
        .get_label = if (implemented.get_label) &get_label else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("MediaDeviceInfo has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(MediaDeviceInfoImpl, "init") and @hasDecl(MediaDeviceInfoImpl, "initOwn")) @compileError("MediaDeviceInfoImpl defines both init and initOwn");
        if (comptime @hasDecl(MediaDeviceInfoImpl, "init")) return MediaDeviceInfoImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(MediaDeviceInfoImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try MediaDeviceInfoImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(MediaDeviceInfoImpl, "init")) return false;
        if (comptime @hasDecl(MediaDeviceInfoImpl, "construction_args")) {
            inline for (MediaDeviceInfoImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(MediaDeviceInfoImpl, "deinit") and @hasDecl(MediaDeviceInfoImpl, "deinitOwn")) @compileError("MediaDeviceInfoImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(MediaDeviceInfoImpl, "deinit")) return MediaDeviceInfoImpl.deinit(instance);
        if (comptime @hasDecl(MediaDeviceInfoImpl, "deinitOwn")) MediaDeviceInfoImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "MediaDeviceInfo")) {
            if (comptime @hasDecl(impls.MediaDeviceInfo, "installHooks")) impls.MediaDeviceInfo.installHooks();
        }
    }

    pub fn get_deviceId(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_deviceId) @compileError("MediaDeviceInfoImpl declares no get_deviceId: MediaDeviceInfo.deviceId is not implemented");
        return try MediaDeviceInfoImpl.get_deviceId(instance);
    }

    pub fn get_kind(instance: *runtime.Instance) anyerror!MediaDeviceKind {
        if (comptime !implemented.get_kind) @compileError("MediaDeviceInfoImpl declares no get_kind: MediaDeviceInfo.kind is not implemented");
        return try MediaDeviceInfoImpl.get_kind(instance);
    }

    pub fn get_label(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_label) @compileError("MediaDeviceInfoImpl declares no get_label: MediaDeviceInfo.label is not implemented");
        return try MediaDeviceInfoImpl.get_label(instance);
    }

    pub fn get_groupId(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_groupId) @compileError("MediaDeviceInfoImpl declares no get_groupId: MediaDeviceInfo.groupId is not implemented");
        return try MediaDeviceInfoImpl.get_groupId(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_deviceId = false, // MediaDeviceInfoImpl.get_deviceId is a NotImplemented stub
        .get_kind = false, // MediaDeviceInfoImpl.get_kind is a NotImplemented stub
        .get_label = false, // MediaDeviceInfoImpl.get_label is a NotImplemented stub
        .get_groupId = false, // MediaDeviceInfoImpl.get_groupId is a NotImplemented stub
        .call_toJSON = true,
    };
};
