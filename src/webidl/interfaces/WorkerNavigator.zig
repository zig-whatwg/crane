//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const WorkerNavigatorImpl = @import("impls").WorkerNavigator;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const NavigatorBadge = @import("mixins").NavigatorBadge;
const NavigatorCrossOriginStorage = @import("mixins").NavigatorCrossOriginStorage;
const NavigatorDeviceMemory = @import("mixins").NavigatorDeviceMemory;
const GlobalPrivacyControl = @import("mixins").GlobalPrivacyControl;
const NavigatorID = @import("mixins").NavigatorID;
const NavigatorLanguage = @import("mixins").NavigatorLanguage;
const NavigatorOnLine = @import("mixins").NavigatorOnLine;
const NavigatorConcurrentHardware = @import("mixins").NavigatorConcurrentHardware;
const NavigatorNetworkInformation = @import("mixins").NavigatorNetworkInformation;
const NavigatorStorageBuckets = @import("mixins").NavigatorStorageBuckets;
const NavigatorStorage = @import("mixins").NavigatorStorage;
const NavigatorUA = @import("mixins").NavigatorUA;
const NavigatorLocks = @import("mixins").NavigatorLocks;
const NavigatorGPU = @import("mixins").NavigatorGPU;
const NavigatorML = @import("mixins").NavigatorML;
const NetworkInformation = @import("interfaces").NetworkInformation;
const Serial = @import("interfaces").Serial;
const LockManager = @import("interfaces").LockManager;
const HID = @import("interfaces").HID;
const ML = @import("interfaces").ML;
const NavigatorUAData = @import("interfaces").NavigatorUAData;
const GPU = @import("interfaces").GPU;
const StorageBucketManager = @import("interfaces").StorageBucketManager;
const CrossOriginStorageManager = @import("interfaces").CrossOriginStorageManager;
const USB = @import("interfaces").USB;
const StorageManager = @import("interfaces").StorageManager;
const ServiceWorkerContainer = @import("interfaces").ServiceWorkerContainer;
const MediaCapabilities = @import("interfaces").MediaCapabilities;
const DOMString = @import("typedefs").DOMString;
const Permissions = @import("interfaces").Permissions;

pub const WorkerNavigator = struct {
    pub const Meta = struct {
        pub const name = "WorkerNavigator";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{
            NavigatorBadge,
            NavigatorCrossOriginStorage,
            NavigatorDeviceMemory,
            GlobalPrivacyControl,
            NavigatorID,
            NavigatorLanguage,
            NavigatorOnLine,
            NavigatorConcurrentHardware,
            NavigatorNetworkInformation,
            NavigatorStorageBuckets,
            NavigatorStorage,
            NavigatorUA,
            NavigatorLocks,
            NavigatorGPU,
            NavigatorML,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Worker" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Worker = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("WorkerNavigator", implemented, .{
            .{ "hid", "get_hid", null },
            .{ "mediaCapabilities", "get_mediaCapabilities", null },
            .{ "permissions", "get_permissions", null },
            .{ "serial", "get_serial", null },
            .{ "serviceWorker", "get_serviceWorker", null },
            .{ "usb", "get_usb", null },
            .{ "crossOriginStorage", "get_crossOriginStorage", null },
            .{ "deviceMemory", "get_deviceMemory", null },
            .{ "globalPrivacyControl", "get_globalPrivacyControl", null },
            .{ "appCodeName", "get_appCodeName", null },
            .{ "appName", "get_appName", null },
            .{ "appVersion", "get_appVersion", null },
            .{ "platform", "get_platform", null },
            .{ "product", "get_product", null },
            .{ "productSub", "get_productSub", null },
            .{ "userAgent", "get_userAgent", null },
            .{ "vendor", "get_vendor", null },
            .{ "vendorSub", "get_vendorSub", null },
            .{ "oscpu", "get_oscpu", null },
            .{ "language", "get_language", null },
            .{ "languages", "get_languages", null },
            .{ "onLine", "get_onLine", null },
            .{ "hardwareConcurrency", "get_hardwareConcurrency", null },
            .{ "connection", "get_connection", null },
            .{ "storageBuckets", "get_storageBuckets", null },
            .{ "storage", "get_storage", null },
            .{ "userAgentData", "get_userAgentData", null },
            .{ "locks", "get_locks", null },
            .{ "gpu", "get_gpu", null },
            .{ "ml", "get_ml", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "hid",
            "mediaCapabilities",
            "permissions",
            "serial",
            "serviceWorker",
            "usb",
            "crossOriginStorage",
            "connection",
            "storageBuckets",
            "storage",
            "gpu",
            "ml",
        };

        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and
        /// the binding gives each isolated world a frozen array of its own.
        pub const frozen_array_attributes = .{
            "languages",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "setAppBadge", "call_setAppBadge", 0 },
            .{ "clearAppBadge", "call_clearAppBadge", 0 },
            .{ "taintEnabled", "call_taintEnabled", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "setAppBadge",
            "clearAppBadge",
            "taintEnabled",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("WorkerNavigator", implemented, .{
            .{ "hid", "get_hid", null },
            .{ "mediaCapabilities", "get_mediaCapabilities", null },
            .{ "permissions", "get_permissions", null },
            .{ "serial", "get_serial", null },
            .{ "serviceWorker", "get_serviceWorker", null },
            .{ "usb", "get_usb", null },
            .{ "crossOriginStorage", "get_crossOriginStorage", null },
            .{ "deviceMemory", "get_deviceMemory", null },
            .{ "globalPrivacyControl", "get_globalPrivacyControl", null },
            .{ "appCodeName", "get_appCodeName", null },
            .{ "appName", "get_appName", null },
            .{ "appVersion", "get_appVersion", null },
            .{ "platform", "get_platform", null },
            .{ "product", "get_product", null },
            .{ "productSub", "get_productSub", null },
            .{ "userAgent", "get_userAgent", null },
            .{ "vendor", "get_vendor", null },
            .{ "vendorSub", "get_vendorSub", null },
            .{ "oscpu", "get_oscpu", null },
            .{ "language", "get_language", null },
            .{ "languages", "get_languages", null },
            .{ "onLine", "get_onLine", null },
            .{ "hardwareConcurrency", "get_hardwareConcurrency", null },
            .{ "connection", "get_connection", null },
            .{ "storageBuckets", "get_storageBuckets", null },
            .{ "storage", "get_storage", null },
            .{ "userAgentData", "get_userAgentData", null },
            .{ "locks", "get_locks", null },
            .{ "gpu", "get_gpu", null },
            .{ "ml", "get_ml", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("WorkerNavigator", implemented, .{});

        pub const has_constructor = false;

        /// [SecureContext] members - their own, their partial interface's or
        /// their mixin's: hidden in a realm that is not a secure context
        /// (WebIDL 3.3.13).
        pub const secure_context_members = .{
            "hid",
            "serial",
            "serviceWorker",
            "usb",
            "crossOriginStorage",
            "deviceMemory",
            "storageBuckets",
            "storage",
            "userAgentData",
            "locks",
            "gpu",
            "ml",
            "setAppBadge",
            "clearAppBadge",
        };
        /// Member-level [Exposed] overrides; unlisted members inherit the interface.
        pub const exposed_members = .{
            .{ "hid", .{ "DedicatedWorker", "ServiceWorker" } },
            .{ "mediaCapabilities", .{"Worker"} },
            .{ "permissions", .{"Worker"} },
            .{ "serial", .{"DedicatedWorker"} },
            .{ "usb", .{"Worker"} },
            .{ "deviceMemory", .{ "Window", "Worker" } },
            .{ "productSub", .{"Window"} },
            .{ "vendor", .{"Window"} },
            .{ "vendorSub", .{"Window"} },
            .{ "oscpu", .{"Window"} },
            .{ "taintEnabled", .{"Window"} },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_hid: ?*runtime.Instance = null,
            cached_mediaCapabilities: ?*runtime.Instance = null,
            cached_permissions: ?*runtime.Instance = null,
            cached_serial: ?*runtime.Instance = null,
            cached_serviceWorker: ?*runtime.Instance = null,
            cached_usb: ?*runtime.Instance = null,
            cached_crossOriginStorage: ?*runtime.Instance = null,
            cached_connection: ?*runtime.Instance = null,
            cached_storageBuckets: ?*runtime.Instance = null,
            cached_storage: ?*runtime.Instance = null,
            cached_gpu: ?*runtime.Instance = null,
            cached_ml: ?*runtime.Instance = null,
            _internal: ?*WorkerNavigatorImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_appCodeName = if (implemented.get_appCodeName) &get_appCodeName else null,
        .get_appName = if (implemented.get_appName) &get_appName else null,
        .get_appVersion = if (implemented.get_appVersion) &get_appVersion else null,
        .get_connection = if (implemented.get_connection) &get_connection else null,
        .get_crossOriginStorage = if (implemented.get_crossOriginStorage) &get_crossOriginStorage else null,
        .get_deviceMemory = if (implemented.get_deviceMemory) &get_deviceMemory else null,
        .get_globalPrivacyControl = if (implemented.get_globalPrivacyControl) &get_globalPrivacyControl else null,
        .get_gpu = if (implemented.get_gpu) &get_gpu else null,
        .get_hardwareConcurrency = if (implemented.get_hardwareConcurrency) &get_hardwareConcurrency else null,
        .get_hid = if (implemented.get_hid) &get_hid else null,
        .get_language = if (implemented.get_language) &get_language else null,
        .get_languages = if (implemented.get_languages) &get_languages else null,
        .get_locks = if (implemented.get_locks) &get_locks else null,
        .get_mediaCapabilities = if (implemented.get_mediaCapabilities) &get_mediaCapabilities else null,
        .get_ml = if (implemented.get_ml) &get_ml else null,
        .get_onLine = if (implemented.get_onLine) &get_onLine else null,
        .get_oscpu = if (implemented.get_oscpu) &get_oscpu else null,
        .get_permissions = if (implemented.get_permissions) &get_permissions else null,
        .get_platform = if (implemented.get_platform) &get_platform else null,
        .get_product = if (implemented.get_product) &get_product else null,
        .get_productSub = if (implemented.get_productSub) &get_productSub else null,
        .get_serial = if (implemented.get_serial) &get_serial else null,
        .get_serviceWorker = if (implemented.get_serviceWorker) &get_serviceWorker else null,
        .get_storage = if (implemented.get_storage) &get_storage else null,
        .get_storageBuckets = if (implemented.get_storageBuckets) &get_storageBuckets else null,
        .get_usb = if (implemented.get_usb) &get_usb else null,
        .get_userAgent = if (implemented.get_userAgent) &get_userAgent else null,
        .get_userAgentData = if (implemented.get_userAgentData) &get_userAgentData else null,
        .get_vendor = if (implemented.get_vendor) &get_vendor else null,
        .get_vendorSub = if (implemented.get_vendorSub) &get_vendorSub else null,

        .call_clearAppBadge = if (implemented.call_clearAppBadge) &call_clearAppBadge else null,
        .call_setAppBadge = if (implemented.call_setAppBadge) &call_setAppBadge else null,
        .call_taintEnabled = if (implemented.call_taintEnabled) &call_taintEnabled else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("WorkerNavigator has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(WorkerNavigatorImpl, "init") and @hasDecl(WorkerNavigatorImpl, "initOwn")) @compileError("WorkerNavigatorImpl defines both init and initOwn");
        if (comptime @hasDecl(WorkerNavigatorImpl, "init")) return WorkerNavigatorImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(WorkerNavigatorImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try WorkerNavigatorImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(WorkerNavigatorImpl, "init")) return false;
        if (comptime @hasDecl(WorkerNavigatorImpl, "construction_args")) {
            inline for (WorkerNavigatorImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(WorkerNavigatorImpl, "deinit") and @hasDecl(WorkerNavigatorImpl, "deinitOwn")) @compileError("WorkerNavigatorImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(WorkerNavigatorImpl, "deinit")) return WorkerNavigatorImpl.deinit(instance);
        if (comptime @hasDecl(WorkerNavigatorImpl, "deinitOwn")) WorkerNavigatorImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "WorkerNavigator")) {
            if (comptime @hasDecl(impls.WorkerNavigator, "installHooks")) impls.WorkerNavigator.installHooks();
        }
    }

    /// Extended attributes: [SameObject], [Exposed=(DedicatedWorker,ServiceWorker)], [SecureContext]
    pub fn get_hid(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_hid) @compileError("WorkerNavigatorImpl declares no get_hid: WorkerNavigator.hid is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_hid) |cached| {
            return cached;
        }
        const value = try WorkerNavigatorImpl.get_hid(instance);
        try @import("dom").same_object_cache.made(instance, value, "hid", .impl_keeps);
        state.own.cached_hid = value;
        return value;
    }

    /// Extended attributes: [SameObject], [Exposed=Worker]
    pub fn get_mediaCapabilities(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_mediaCapabilities) @compileError("WorkerNavigatorImpl declares no get_mediaCapabilities: WorkerNavigator.mediaCapabilities is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_mediaCapabilities) |cached| {
            return cached;
        }
        const value = try WorkerNavigatorImpl.get_mediaCapabilities(instance);
        try @import("dom").same_object_cache.made(instance, value, "mediaCapabilities", .impl_keeps);
        state.own.cached_mediaCapabilities = value;
        return value;
    }

    /// Extended attributes: [SameObject], [Exposed=(Worker)]
    pub fn get_permissions(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_permissions) @compileError("WorkerNavigatorImpl declares no get_permissions: WorkerNavigator.permissions is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_permissions) |cached| {
            return cached;
        }
        const value = try WorkerNavigatorImpl.get_permissions(instance);
        try @import("dom").same_object_cache.made(instance, value, "permissions", .per_miss);
        state.own.cached_permissions = value;
        return value;
    }

    /// Extended attributes: [SameObject], [Exposed=DedicatedWorker], [SecureContext]
    pub fn get_serial(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_serial) @compileError("WorkerNavigatorImpl declares no get_serial: WorkerNavigator.serial is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_serial) |cached| {
            return cached;
        }
        const value = try WorkerNavigatorImpl.get_serial(instance);
        try @import("dom").same_object_cache.made(instance, value, "serial", .impl_keeps);
        state.own.cached_serial = value;
        return value;
    }

    /// Extended attributes: [SecureContext], [SameObject]
    pub fn get_serviceWorker(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_serviceWorker) @compileError("WorkerNavigatorImpl declares no get_serviceWorker: WorkerNavigator.serviceWorker is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_serviceWorker) |cached| {
            return cached;
        }
        const value = try WorkerNavigatorImpl.get_serviceWorker(instance);
        try @import("dom").same_object_cache.made(instance, value, "serviceWorker", .per_miss);
        state.own.cached_serviceWorker = value;
        return value;
    }

    /// Extended attributes: [SameObject], [Exposed=Worker], [SecureContext]
    pub fn get_usb(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_usb) @compileError("WorkerNavigatorImpl declares no get_usb: WorkerNavigator.usb is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_usb) |cached| {
            return cached;
        }
        const value = try WorkerNavigatorImpl.get_usb(instance);
        try @import("dom").same_object_cache.made(instance, value, "usb", .impl_keeps);
        state.own.cached_usb = value;
        return value;
    }

    /// Extended attributes: [SameObject], [SecureContext]
    pub fn get_crossOriginStorage(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_crossOriginStorage) |cached| {
            return cached;
        }
        const value = try mixins.NavigatorCrossOriginStorage.get_crossOriginStorage(instance);
        try @import("dom").same_object_cache.made(instance, value, "crossOriginStorage", .impl_keeps);
        state.own.cached_crossOriginStorage = value;
        return value;
    }

    /// Extended attributes: [SecureContext], [Exposed=(Window,Worker)]
    pub const get_deviceMemory = mixins.NavigatorDeviceMemory.get_deviceMemory;

    pub const get_globalPrivacyControl = mixins.GlobalPrivacyControl.get_globalPrivacyControl;

    pub const get_appCodeName = mixins.NavigatorID.get_appCodeName;

    pub const get_appName = mixins.NavigatorID.get_appName;

    pub const get_appVersion = mixins.NavigatorID.get_appVersion;

    pub const get_platform = mixins.NavigatorID.get_platform;

    pub const get_product = mixins.NavigatorID.get_product;

    /// Extended attributes: [Exposed=Window]
    pub const get_productSub = mixins.NavigatorID.get_productSub;

    pub const get_userAgent = mixins.NavigatorID.get_userAgent;

    /// Extended attributes: [Exposed=Window]
    pub const get_vendor = mixins.NavigatorID.get_vendor;

    /// Extended attributes: [Exposed=Window]
    pub const get_vendorSub = mixins.NavigatorID.get_vendorSub;

    /// Extended attributes: [Exposed=Window]
    pub const get_oscpu = mixins.NavigatorID.get_oscpu;

    pub const get_language = mixins.NavigatorLanguage.get_language;

    pub const get_languages = mixins.NavigatorLanguage.get_languages;

    pub const get_onLine = mixins.NavigatorOnLine.get_onLine;

    pub const get_hardwareConcurrency = mixins.NavigatorConcurrentHardware.get_hardwareConcurrency;

    /// Extended attributes: [SameObject]
    pub fn get_connection(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_connection) |cached| {
            return cached;
        }
        const value = try mixins.NavigatorNetworkInformation.get_connection(instance);
        try @import("dom").same_object_cache.made(instance, value, "connection", .impl_keeps);
        state.own.cached_connection = value;
        return value;
    }

    /// Extended attributes: [SameObject], [SecureContext]
    pub fn get_storageBuckets(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_storageBuckets) |cached| {
            return cached;
        }
        const value = try mixins.NavigatorStorageBuckets.get_storageBuckets(instance);
        try @import("dom").same_object_cache.made(instance, value, "storageBuckets", .impl_keeps);
        state.own.cached_storageBuckets = value;
        return value;
    }

    /// Extended attributes: [SameObject], [SecureContext]
    pub fn get_storage(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_storage) |cached| {
            return cached;
        }
        const value = try mixins.NavigatorStorage.get_storage(instance);
        try @import("dom").same_object_cache.made(instance, value, "storage", .per_miss);
        state.own.cached_storage = value;
        return value;
    }

    /// Extended attributes: [SecureContext]
    pub const get_userAgentData = mixins.NavigatorUA.get_userAgentData;

    /// Extended attributes: [SecureContext]
    pub const get_locks = mixins.NavigatorLocks.get_locks;

    /// Extended attributes: [SameObject], [SecureContext]
    pub fn get_gpu(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_gpu) |cached| {
            return cached;
        }
        const value = try mixins.NavigatorGPU.get_gpu(instance);
        try @import("dom").same_object_cache.made(instance, value, "gpu", .impl_keeps);
        state.own.cached_gpu = value;
        return value;
    }

    /// Extended attributes: [SecureContext], [SameObject]
    pub fn get_ml(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_ml) |cached| {
            return cached;
        }
        const value = try mixins.NavigatorML.get_ml(instance);
        try @import("dom").same_object_cache.made(instance, value, "ml", .impl_keeps);
        state.own.cached_ml = value;
        return value;
    }

    pub const call_clearAppBadge = mixins.NavigatorBadge.call_clearAppBadge;

    pub const call_setAppBadge = mixins.NavigatorBadge.call_setAppBadge;

    pub const call_taintEnabled = mixins.NavigatorID.call_taintEnabled;

    /// WebIDL [EnforceRange]: the integer arguments and attribute values
    /// whose conversion takes that branch of ConvertToInt (bit i = argument i;
    /// an attribute setter's value is bit 0).
    pub const enforce_range = .{
        .{ "call_setAppBadge", 0b1 },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_clearAppBadge",
        "call_setAppBadge",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_hid = false, // WorkerNavigatorImpl.get_hid is a NotImplemented stub
        .get_mediaCapabilities = false, // WorkerNavigatorImpl.get_mediaCapabilities is a NotImplemented stub
        .get_permissions = @hasDecl(WorkerNavigatorImpl, "get_permissions"),
        .get_serial = false, // WorkerNavigatorImpl.get_serial is a NotImplemented stub
        .get_serviceWorker = @hasDecl(WorkerNavigatorImpl, "get_serviceWorker"),
        .get_usb = false, // WorkerNavigatorImpl.get_usb is a NotImplemented stub
        .get_crossOriginStorage = mixins.NavigatorCrossOriginStorage.implemented.get_crossOriginStorage,
        .get_deviceMemory = mixins.NavigatorDeviceMemory.implemented.get_deviceMemory,
        .get_globalPrivacyControl = mixins.GlobalPrivacyControl.implemented.get_globalPrivacyControl,
        .get_appCodeName = mixins.NavigatorID.implemented.get_appCodeName,
        .get_appName = mixins.NavigatorID.implemented.get_appName,
        .get_appVersion = mixins.NavigatorID.implemented.get_appVersion,
        .get_platform = mixins.NavigatorID.implemented.get_platform,
        .get_product = mixins.NavigatorID.implemented.get_product,
        .get_productSub = mixins.NavigatorID.implemented.get_productSub,
        .get_userAgent = mixins.NavigatorID.implemented.get_userAgent,
        .get_vendor = mixins.NavigatorID.implemented.get_vendor,
        .get_vendorSub = mixins.NavigatorID.implemented.get_vendorSub,
        .get_oscpu = mixins.NavigatorID.implemented.get_oscpu,
        .get_language = mixins.NavigatorLanguage.implemented.get_language,
        .get_languages = mixins.NavigatorLanguage.implemented.get_languages,
        .get_onLine = mixins.NavigatorOnLine.implemented.get_onLine,
        .get_hardwareConcurrency = mixins.NavigatorConcurrentHardware.implemented.get_hardwareConcurrency,
        .get_connection = mixins.NavigatorNetworkInformation.implemented.get_connection,
        .get_storageBuckets = mixins.NavigatorStorageBuckets.implemented.get_storageBuckets,
        .get_storage = mixins.NavigatorStorage.implemented.get_storage,
        .get_userAgentData = mixins.NavigatorUA.implemented.get_userAgentData,
        .get_locks = mixins.NavigatorLocks.implemented.get_locks,
        .get_gpu = mixins.NavigatorGPU.implemented.get_gpu,
        .get_ml = mixins.NavigatorML.implemented.get_ml,
        .call_clearAppBadge = mixins.NavigatorBadge.implemented.call_clearAppBadge,
        .call_setAppBadge = mixins.NavigatorBadge.implemented.call_setAppBadge,
        .call_taintEnabled = mixins.NavigatorID.implemented.call_taintEnabled,
    };
};
