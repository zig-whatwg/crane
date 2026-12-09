//! Generated from: contact-picker.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const ContactAddressImpl = @import("impls").ContactAddress;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMString = @import("typedefs").DOMString;

pub const ContactAddress = struct {
    pub const Meta = struct {
        pub const name = "ContactAddress";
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
        pub const properties = webidl.exposure.attributes("ContactAddress", implemented, .{
            .{ "city", "get_city", null },
            .{ "country", "get_country", null },
            .{ "dependentLocality", "get_dependentLocality", null },
            .{ "organization", "get_organization", null },
            .{ "phone", "get_phone", null },
            .{ "postalCode", "get_postalCode", null },
            .{ "recipient", "get_recipient", null },
            .{ "region", "get_region", null },
            .{ "sortingCode", "get_sortingCode", null },
            .{ "addressLine", "get_addressLine", null },
        });

        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and
        /// the binding gives each isolated world a frozen array of its own.
        pub const frozen_array_attributes = .{
            "addressLine",
        };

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
        pub const eager_properties = webidl.exposure.attributes("ContactAddress", implemented, .{
            .{ "city", "get_city", null },
            .{ "country", "get_country", null },
            .{ "dependentLocality", "get_dependentLocality", null },
            .{ "organization", "get_organization", null },
            .{ "phone", "get_phone", null },
            .{ "postalCode", "get_postalCode", null },
            .{ "recipient", "get_recipient", null },
            .{ "region", "get_region", null },
            .{ "sortingCode", "get_sortingCode", null },
            .{ "addressLine", "get_addressLine", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("ContactAddress", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*ContactAddressImpl.InternalState = null,
        },
    );

    /// WebIDL 3.7.7.1.1, the default toJSON steps: the attributes they read, in order -
    /// identifier, the interface whose getter runs, its getter. The binding runs them.
    pub const default_to_json = webidl.exposure.rows(.{
        .{ @import("interfaces").ContactAddress.implemented.get_city, .{ "city", @import("interfaces").ContactAddress, "get_city" } },
        .{ @import("interfaces").ContactAddress.implemented.get_country, .{ "country", @import("interfaces").ContactAddress, "get_country" } },
        .{ @import("interfaces").ContactAddress.implemented.get_dependentLocality, .{ "dependentLocality", @import("interfaces").ContactAddress, "get_dependentLocality" } },
        .{ @import("interfaces").ContactAddress.implemented.get_organization, .{ "organization", @import("interfaces").ContactAddress, "get_organization" } },
        .{ @import("interfaces").ContactAddress.implemented.get_phone, .{ "phone", @import("interfaces").ContactAddress, "get_phone" } },
        .{ @import("interfaces").ContactAddress.implemented.get_postalCode, .{ "postalCode", @import("interfaces").ContactAddress, "get_postalCode" } },
        .{ @import("interfaces").ContactAddress.implemented.get_recipient, .{ "recipient", @import("interfaces").ContactAddress, "get_recipient" } },
        .{ @import("interfaces").ContactAddress.implemented.get_region, .{ "region", @import("interfaces").ContactAddress, "get_region" } },
        .{ @import("interfaces").ContactAddress.implemented.get_sortingCode, .{ "sortingCode", @import("interfaces").ContactAddress, "get_sortingCode" } },
        .{ @import("interfaces").ContactAddress.implemented.get_addressLine, .{ "addressLine", @import("interfaces").ContactAddress, "get_addressLine" } },
    });

    const delegates = .{
        .get_addressLine = if (implemented.get_addressLine) &get_addressLine else null,
        .get_city = if (implemented.get_city) &get_city else null,
        .get_country = if (implemented.get_country) &get_country else null,
        .get_dependentLocality = if (implemented.get_dependentLocality) &get_dependentLocality else null,
        .get_organization = if (implemented.get_organization) &get_organization else null,
        .get_phone = if (implemented.get_phone) &get_phone else null,
        .get_postalCode = if (implemented.get_postalCode) &get_postalCode else null,
        .get_recipient = if (implemented.get_recipient) &get_recipient else null,
        .get_region = if (implemented.get_region) &get_region else null,
        .get_sortingCode = if (implemented.get_sortingCode) &get_sortingCode else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("ContactAddress has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(ContactAddressImpl, "init") and @hasDecl(ContactAddressImpl, "initOwn")) @compileError("ContactAddressImpl defines both init and initOwn");
        if (comptime @hasDecl(ContactAddressImpl, "init")) return ContactAddressImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(ContactAddressImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try ContactAddressImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(ContactAddressImpl, "init")) return false;
        if (comptime @hasDecl(ContactAddressImpl, "construction_args")) {
            inline for (ContactAddressImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(ContactAddressImpl, "deinit") and @hasDecl(ContactAddressImpl, "deinitOwn")) @compileError("ContactAddressImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(ContactAddressImpl, "deinit")) return ContactAddressImpl.deinit(instance);
        if (comptime @hasDecl(ContactAddressImpl, "deinitOwn")) ContactAddressImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "ContactAddress")) {
            if (comptime @hasDecl(impls.ContactAddress, "installHooks")) impls.ContactAddress.installHooks();
        }
    }

    pub fn get_city(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_city) @compileError("ContactAddressImpl declares no get_city: ContactAddress.city is not implemented");
        return try ContactAddressImpl.get_city(instance);
    }

    pub fn get_country(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_country) @compileError("ContactAddressImpl declares no get_country: ContactAddress.country is not implemented");
        return try ContactAddressImpl.get_country(instance);
    }

    pub fn get_dependentLocality(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_dependentLocality) @compileError("ContactAddressImpl declares no get_dependentLocality: ContactAddress.dependentLocality is not implemented");
        return try ContactAddressImpl.get_dependentLocality(instance);
    }

    pub fn get_organization(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_organization) @compileError("ContactAddressImpl declares no get_organization: ContactAddress.organization is not implemented");
        return try ContactAddressImpl.get_organization(instance);
    }

    pub fn get_phone(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_phone) @compileError("ContactAddressImpl declares no get_phone: ContactAddress.phone is not implemented");
        return try ContactAddressImpl.get_phone(instance);
    }

    pub fn get_postalCode(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_postalCode) @compileError("ContactAddressImpl declares no get_postalCode: ContactAddress.postalCode is not implemented");
        return try ContactAddressImpl.get_postalCode(instance);
    }

    pub fn get_recipient(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_recipient) @compileError("ContactAddressImpl declares no get_recipient: ContactAddress.recipient is not implemented");
        return try ContactAddressImpl.get_recipient(instance);
    }

    pub fn get_region(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_region) @compileError("ContactAddressImpl declares no get_region: ContactAddress.region is not implemented");
        return try ContactAddressImpl.get_region(instance);
    }

    pub fn get_sortingCode(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_sortingCode) @compileError("ContactAddressImpl declares no get_sortingCode: ContactAddress.sortingCode is not implemented");
        return try ContactAddressImpl.get_sortingCode(instance);
    }

    pub fn get_addressLine(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_addressLine) @compileError("ContactAddressImpl declares no get_addressLine: ContactAddress.addressLine is not implemented");
        return try ContactAddressImpl.get_addressLine(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_city = false, // ContactAddressImpl.get_city is a NotImplemented stub
        .get_country = false, // ContactAddressImpl.get_country is a NotImplemented stub
        .get_dependentLocality = false, // ContactAddressImpl.get_dependentLocality is a NotImplemented stub
        .get_organization = false, // ContactAddressImpl.get_organization is a NotImplemented stub
        .get_phone = false, // ContactAddressImpl.get_phone is a NotImplemented stub
        .get_postalCode = false, // ContactAddressImpl.get_postalCode is a NotImplemented stub
        .get_recipient = false, // ContactAddressImpl.get_recipient is a NotImplemented stub
        .get_region = false, // ContactAddressImpl.get_region is a NotImplemented stub
        .get_sortingCode = false, // ContactAddressImpl.get_sortingCode is a NotImplemented stub
        .get_addressLine = false, // ContactAddressImpl.get_addressLine is a NotImplemented stub
        .call_toJSON = true,
    };
};
