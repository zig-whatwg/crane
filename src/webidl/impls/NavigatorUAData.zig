//! Implementation for NavigatorUAData interface: navigator.userAgentData,
//! User-Agent Client Hints' script view of the values the Sec-CH-UA headers
//! carry (WICG UA-CH 4; queue 247, [ruling net2-7] Q1). The values are
//! fetch.internal.user_agent's, the same ones fetch's client hints send.
//!
//! Spec: https://wicg.github.io/ua-client-hints/#interface

const std = @import("std");
const runtime = @import("runtime");
const engine = @import("engine");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const dom = @import("dom");
const user_agent = @import("fetch").internal.user_agent;
const NavigatorUAData = interfaces.NavigatorUAData;

pub const State = NavigatorUAData.State;

pub const ImplError = error{
    NotImplemented,
};

pub const InternalState = struct {};

pub fn init(
    allocator: std.mem.Allocator,
    comptime StateType: type,
    vtable: *const runtime.VTable,
    ctx: runtime.Context,
) !*runtime.Instance {
    return runtime.Instance.init(allocator, StateType, vtable, ctx);
}

pub fn deinit(instance: *runtime.Instance) void {
    _ = instance; // GC layer handles slab freeing - do NOT call runtime.Instance.deinit()
}

/// UA-CH 4.1.5: the relevant global object's brands frozen array.
pub fn get_brands(instance: *runtime.Instance) anyerror!runtime.JSValue {
    return (try frozenBrandArray(instance.ctx, brands_slot, user_agent.brands)).take();
}

/// UA-CH 4.1.5: the user agent's mobileness.
pub fn get_mobile(instance: *runtime.Instance) anyerror!bool {
    _ = instance;
    return user_agent.mobile;
}

/// UA-CH 4.1.5: the user agent's platform brand.
pub fn get_platform(instance: *runtime.Instance) anyerror!runtime.DOMString {
    _ = instance;
    return runtime.DOMString.initInterned(user_agent.platform_name);
}

/// UA-CH 4.1.6 getHighEntropyValues(hints).
pub fn call_getHighEntropyValues(instance: *runtime.Instance, hints: runtime.JSValue) anyerror!runtime.JSValue {
    const realm = engine.currentRealm() orelse instance.ctx;
    const allocator = realm.allocator;
    // The IDL argument: sequence<DOMString>.
    const list = (try engine.convertToSequenceOfDOMStrings(realm, hints, allocator)) orelse return error.TypeError;
    defer {
        for (list) |hint| allocator.free(hint);
        allocator.free(list);
    }
    var wanted: Wanted = .{};
    for (list) |hint| wanted.add(hint);
    // 1. Let p be a new promise created in the current realm.
    var capability = try engine.createPromise(realm);
    errdefer engine.releasePromiseCapability(&capability);
    const promise = try engine.retainValue(realm, capability.promiseValue().?);
    errdefer promise.release();
    // 2-8 in a task (7.9: "queue a task on the permission task source to
    // resolve p"; Chrome posts its resolution to the kPermission task runner
    // the same way, navigator_ua_data.cc). The task holds no script object:
    // it builds uaData when it runs.
    const task = try allocator.create(ValuesTask);
    task.* = .{ .allocator = allocator, .realm = realm, .capability = capability, .wanted = wanted };
    runtime.global_tasks.queueRealmGlobalTask(realm, .permissions, ValuesTask.run, task, ValuesTask.drop) catch ValuesTask.run(task);
    return promise.take();
}

/// UA-CH 4.1.7 toJSON().
pub fn call_toJSON(instance: *runtime.Instance) anyerror!dictionaries.UALowEntropyJSON {
    _ = instance;
    // 1-5. brands (the brands frozen array's entries), mobileness, platform brand.
    return .{
        .brands = &brand_dictionaries,
        .mobile = user_agent.mobile,
        .platform = runtime.DOMString.initInterned(user_agent.platform_name),
    };
}

const brand_dictionaries = blk: {
    var out: [user_agent.brands.len]dictionaries.NavigatorUABrandVersion = undefined;
    for (user_agent.brands, 0..) |entry, i| out[i] = .{
        .brand = runtime.DOMString.initInterned(entry.brand),
        .version = runtime.DOMString.initInterned(entry.version),
    };
    break :blk out;
};

/// The hints getHighEntropyValues was asked for (7.1-7.8).
const Wanted = struct {
    architecture: bool = false,
    bitness: bool = false,
    form_factors: bool = false,
    full_version_list: bool = false,
    model: bool = false,
    platform_version: bool = false,
    ua_full_version: bool = false,
    wow64: bool = false,

    fn add(self: *Wanted, hint: []const u8) void {
        const eql = std.mem.eql;
        if (eql(u8, hint, "architecture")) self.architecture = true;
        if (eql(u8, hint, "bitness")) self.bitness = true;
        if (eql(u8, hint, "formFactors")) self.form_factors = true;
        if (eql(u8, hint, "fullVersionList")) self.full_version_list = true;
        if (eql(u8, hint, "model")) self.model = true;
        if (eql(u8, hint, "platformVersion")) self.platform_version = true;
        if (eql(u8, hint, "uaFullVersion")) self.ua_full_version = true;
        if (eql(u8, hint, "wow64")) self.wow64 = true;
    }
};

const ValuesTask = struct {
    allocator: std.mem.Allocator,
    realm: runtime.Context,
    capability: engine.PromiseCapability,
    wanted: Wanted,

    fn run(data: ?*anyopaque) void {
        const self: *ValuesTask = @ptrCast(@alignCast(data.?));
        defer self.finish();
        if (!self.realm.hasEngine()) return;
        engine.runTaskInRealm(self.realm, steps, self) catch {};
    }

    fn drop(data: ?*anyopaque) void {
        const self: *ValuesTask = @ptrCast(@alignCast(data.?));
        self.finish();
    }

    fn steps(data: ?*anyopaque) void {
        const self: *ValuesTask = @ptrCast(@alignCast(data.?));
        const values = self.uaData() catch {
            engine.rejectPromise(&self.capability, runtime.JSValue.fromStringRef("getHighEntropyValues: out of memory")) catch {};
            return;
        };
        defer values.release();
        engine.resolvePromise(&self.capability, values.borrow()) catch {};
    }

    /// 2-7: uaData, a new UADataValues.
    fn uaData(self: *ValuesTask) !engine.Owned {
        const realm = self.realm;
        const w = self.wanted;
        // 3. brands: the relevant global's brands frozen array.
        const brands_owned = try frozenBrandArray(realm, brands_slot, user_agent.brands);
        defer brands_owned.release();
        var full: ?engine.Owned = null;
        defer if (full) |f| f.release();
        if (w.full_version_list) full = try frozenBrandArray(realm, full_version_slot, user_agent.full_version_list);
        var forms: ?engine.Owned = null;
        defer if (forms) |f| f.release();
        if (w.form_factors) forms = try engine.createFrozenArray(realm, &.{runtime.JSValue.fromStringRef(user_agent.form_factors)});
        var members: [11]engine.DictionaryMember = undefined;
        var n: usize = 0;
        const add = struct {
            fn member(list: *[11]engine.DictionaryMember, count: *usize, name: []const u8, value: runtime.JSValue) void {
                list[count.*] = .{ .name = name, .value = value };
                count.* += 1;
            }
        }.member;
        // In UADataValues' member order (the dictionary's lexicographic one).
        if (w.architecture) add(&members, &n, "architecture", runtime.JSValue.fromStringRef(user_agent.architecture));
        if (w.bitness) add(&members, &n, "bitness", runtime.JSValue.fromStringRef(user_agent.bitness));
        add(&members, &n, "brands", brands_owned.borrow());
        if (forms) |f| add(&members, &n, "formFactors", f.borrow());
        if (full) |f| add(&members, &n, "fullVersionList", f.borrow());
        // 4. mobile: the user agent's mobileness.
        add(&members, &n, "mobile", runtime.JSValue.fromBoolean(user_agent.mobile));
        if (w.model) add(&members, &n, "model", runtime.JSValue.fromStringRef(user_agent.model));
        // 5. platform: the platform brand.
        add(&members, &n, "platform", runtime.JSValue.fromStringRef(user_agent.platform_name));
        if (w.platform_version) add(&members, &n, "platformVersion", runtime.JSValue.fromStringRef(user_agent.platform_version));
        if (w.ua_full_version) add(&members, &n, "uaFullVersion", runtime.JSValue.fromStringRef(user_agent.full_version));
        if (w.wow64) add(&members, &n, "wow64", runtime.JSValue.fromBoolean(user_agent.wow64));
        // 6. TODO(permissions policy): "ch-ua-high-entropy-values" is not a
        //    policy-controlled feature in Crane yet; its default allowlist is
        //    "self", so a document's own script is allowed - as here.
        return engine.createDictionaryObject(realm, members[0..n]);
    }

    fn finish(self: *ValuesTask) void {
        engine.releasePromiseCapability(&self.capability);
        self.allocator.destroy(self);
    }
};

const brands_slot: engine.TracedSlot = .{ .name = "UA-CH:brands" };
const full_version_slot: engine.TracedSlot = .{ .name = "UA-CH:fullVersionList" };

/// UA-CH 4.1.1: a WindowOrWorkerGlobalScope's brands (or full version list)
/// frozen array - made the first time it is asked for and kept on the global
/// (a traced value), so every read returns the same array. A frozen array of
/// NavigatorUABrandVersion dictionaries, as a hold the caller releases (or
/// hands to the binding with `take`); the global keeps its own.
fn frozenBrandArray(realm: runtime.Context, slot: engine.TracedSlot, list: []const user_agent.BrandVersion) !engine.Owned {
    const global = dom.trusted_types.globalOf(realm) orelse return error.InvalidState;
    if (engine.tracedValue(global, slot)) |kept| return kept;
    const allocator = realm.allocator;
    const owned = try allocator.alloc(engine.Owned, list.len);
    defer allocator.free(owned);
    var made: usize = 0;
    defer for (owned[0..made]) |value| value.release();
    const values = try allocator.alloc(runtime.JSValue, list.len);
    defer allocator.free(values);
    for (list, 0..) |entry, i| {
        owned[i] = try engine.createDictionaryObject(realm, &.{
            .{ .name = "brand", .value = runtime.JSValue.fromStringRef(entry.brand) },
            .{ .name = "version", .value = runtime.JSValue.fromStringRef(entry.version) },
        });
        made += 1;
        values[i] = owned[i].borrow();
    }
    const array = try engine.createFrozenArray(realm, values);
    errdefer array.release();
    try engine.traceValueChecked(global, array.value, slot);
    return array;
}
