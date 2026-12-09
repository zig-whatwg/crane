//! Generated from: css-fonts.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CSSFontFeatureValuesMapImpl = @import("impls").CSSFontFeatureValuesMap;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const CSSOMString = @import("typedefs").CSSOMString;
const UnsignedLongOrSequenceOfUnsignedLong = @import("typedefs").UnsignedLongOrSequenceOfUnsignedLong;

pub const CSSFontFeatureValuesMap = struct {
    pub const Meta = struct {
        pub const name = "CSSFontFeatureValuesMap";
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

        /// Globals with no interface object for this interface (golden rule 2:
        /// src/webidl/codegen/interface_object_removals.zig); "*" is every global.
        pub const no_interface_object_in = .{"*"};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("CSSFontFeatureValuesMap", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "set", "call_set", 2 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "set",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CSSFontFeatureValuesMap", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CSSFontFeatureValuesMap", implemented, .{});

        pub const has_constructor = false;

        /// Maplike declaration (WebIDL 2.5.11): the binding defines its members
        /// (3.7.11) over the impl's map entries (`maplikeEntries`).
        pub const maplike = .{ .key_type = "DOMString", .value_type = "sequence<unsigned long>", .readonly = false };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CSSFontFeatureValuesMapImpl.InternalState = null,
        },
    );

    const delegates = .{
        .call_set = if (implemented.call_set) &call_set else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("CSSFontFeatureValuesMap has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(CSSFontFeatureValuesMapImpl, "init") and @hasDecl(CSSFontFeatureValuesMapImpl, "initOwn")) @compileError("CSSFontFeatureValuesMapImpl defines both init and initOwn");
        if (comptime @hasDecl(CSSFontFeatureValuesMapImpl, "init")) return CSSFontFeatureValuesMapImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(CSSFontFeatureValuesMapImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try CSSFontFeatureValuesMapImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(CSSFontFeatureValuesMapImpl, "init")) return false;
        if (comptime @hasDecl(CSSFontFeatureValuesMapImpl, "construction_args")) {
            inline for (CSSFontFeatureValuesMapImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(CSSFontFeatureValuesMapImpl, "deinit") and @hasDecl(CSSFontFeatureValuesMapImpl, "deinitOwn")) @compileError("CSSFontFeatureValuesMapImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(CSSFontFeatureValuesMapImpl, "deinit")) return CSSFontFeatureValuesMapImpl.deinit(instance);
        if (comptime @hasDecl(CSSFontFeatureValuesMapImpl, "deinitOwn")) CSSFontFeatureValuesMapImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CSSFontFeatureValuesMap")) {
            if (comptime @hasDecl(impls.CSSFontFeatureValuesMap, "installHooks")) impls.CSSFontFeatureValuesMap.installHooks();
        }
    }

    pub fn call_set(instance: *runtime.Instance, featureValueName: CSSOMString, values: UnsignedLongOrSequenceOfUnsignedLong) anyerror!void {
        if (comptime !implemented.call_set) @compileError("CSSFontFeatureValuesMapImpl declares no call_set: CSSFontFeatureValuesMap.set is not implemented");

        return try CSSFontFeatureValuesMapImpl.call_set(instance, featureValueName, values);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_set = @hasDecl(CSSFontFeatureValuesMapImpl, "call_set"),
    };

    /// The map entries of this maplike object (WebIDL 2.5.11), for the
    /// binding's maplike members.
    pub fn maplikeEntries(instance: *runtime.Instance) ?*webidl.maplike.View([]const u8, []const u32) {
        return CSSFontFeatureValuesMapImpl.maplikeEntries(instance);
    }
};
