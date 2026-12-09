//! Generated from: web-nfc.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const NDEFRecordImpl = @import("impls").NDEFRecord;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const USVString = @import("typedefs").USVString;
const NDEFRecordInit = @import("dictionaries").NDEFRecordInit;

pub const NDEFRecord = struct {
    pub const Meta = struct {
        pub const name = "NDEFRecord";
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

        /// Globals with no interface object for this interface (golden rule 2:
        /// src/webidl/codegen/interface_object_removals.zig); "*" is every global.
        pub const no_interface_object_in = .{"*"};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("NDEFRecord", implemented, .{
            .{ "recordType", "get_recordType", null },
            .{ "mediaType", "get_mediaType", null },
            .{ "id", "get_id", null },
            .{ "data", "get_data", null },
            .{ "encoding", "get_encoding", null },
            .{ "lang", "get_lang", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "toRecords", "call_toRecords", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "toRecords",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("NDEFRecord", implemented, .{
            .{ "recordType", "get_recordType", null },
            .{ "mediaType", "get_mediaType", null },
            .{ "id", "get_id", null },
            .{ "data", "get_data", null },
            .{ "encoding", "get_encoding", null },
            .{ "lang", "get_lang", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("NDEFRecord", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*NDEFRecordImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_data = if (implemented.get_data) &get_data else null,
        .get_encoding = if (implemented.get_encoding) &get_encoding else null,
        .get_id = if (implemented.get_id) &get_id else null,
        .get_lang = if (implemented.get_lang) &get_lang else null,
        .get_mediaType = if (implemented.get_mediaType) &get_mediaType else null,
        .get_recordType = if (implemented.get_recordType) &get_recordType else null,

        .call_toRecords = if (implemented.call_toRecords) &call_toRecords else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("NDEFRecord has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(NDEFRecordImpl, "init") and @hasDecl(NDEFRecordImpl, "initOwn")) @compileError("NDEFRecordImpl defines both init and initOwn");
        if (comptime @hasDecl(NDEFRecordImpl, "init")) return NDEFRecordImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(NDEFRecordImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try NDEFRecordImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(NDEFRecordImpl, "init")) return false;
        if (comptime @hasDecl(NDEFRecordImpl, "construction_args")) {
            inline for (NDEFRecordImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(NDEFRecordImpl, "deinit") and @hasDecl(NDEFRecordImpl, "deinitOwn")) @compileError("NDEFRecordImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(NDEFRecordImpl, "deinit")) return NDEFRecordImpl.deinit(instance);
        if (comptime @hasDecl(NDEFRecordImpl, "deinitOwn")) NDEFRecordImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "NDEFRecord")) {
            if (comptime @hasDecl(impls.NDEFRecord, "installHooks")) impls.NDEFRecord.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, recordInit: NDEFRecordInit) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("NDEFRecordImpl declares no call_constructor: NDEFRecord's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(NDEFRecordImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try NDEFRecordImpl.call_constructor(instance, recordInit);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try NDEFRecordImpl.call_constructor(ctx, recordInit);
        }
    }

    pub fn get_recordType(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_recordType) @compileError("NDEFRecordImpl declares no get_recordType: NDEFRecord.recordType is not implemented");
        return try NDEFRecordImpl.get_recordType(instance);
    }

    pub fn get_mediaType(instance: *runtime.Instance) anyerror!?runtime.USVString {
        if (comptime !implemented.get_mediaType) @compileError("NDEFRecordImpl declares no get_mediaType: NDEFRecord.mediaType is not implemented");
        return try NDEFRecordImpl.get_mediaType(instance);
    }

    pub fn get_id(instance: *runtime.Instance) anyerror!?runtime.USVString {
        if (comptime !implemented.get_id) @compileError("NDEFRecordImpl declares no get_id: NDEFRecord.id is not implemented");
        return try NDEFRecordImpl.get_id(instance);
    }

    pub fn get_data(instance: *runtime.Instance) anyerror!?runtime.JSValue {
        if (comptime !implemented.get_data) @compileError("NDEFRecordImpl declares no get_data: NDEFRecord.data is not implemented");
        return try NDEFRecordImpl.get_data(instance);
    }

    pub fn get_encoding(instance: *runtime.Instance) anyerror!?runtime.USVString {
        if (comptime !implemented.get_encoding) @compileError("NDEFRecordImpl declares no get_encoding: NDEFRecord.encoding is not implemented");
        return try NDEFRecordImpl.get_encoding(instance);
    }

    pub fn get_lang(instance: *runtime.Instance) anyerror!?runtime.USVString {
        if (comptime !implemented.get_lang) @compileError("NDEFRecordImpl declares no get_lang: NDEFRecord.lang is not implemented");
        return try NDEFRecordImpl.get_lang(instance);
    }

    pub fn call_toRecords(instance: *runtime.Instance) anyerror!?runtime.JSValue {
        if (comptime !implemented.call_toRecords) @compileError("NDEFRecordImpl declares no call_toRecords: NDEFRecord.toRecords is not implemented");
        return try NDEFRecordImpl.call_toRecords(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_recordType = false, // NDEFRecordImpl.get_recordType is a NotImplemented stub
        .get_mediaType = @hasDecl(NDEFRecordImpl, "get_mediaType"),
        .get_id = @hasDecl(NDEFRecordImpl, "get_id"),
        .get_data = @hasDecl(NDEFRecordImpl, "get_data"),
        .get_encoding = @hasDecl(NDEFRecordImpl, "get_encoding"),
        .get_lang = @hasDecl(NDEFRecordImpl, "get_lang"),
        .call_toRecords = @hasDecl(NDEFRecordImpl, "call_toRecords"),
        .call_constructor = @hasDecl(NDEFRecordImpl, "call_constructor"),
    };
};
