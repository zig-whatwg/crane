//! Implementation for NavigatorUAData interface: navigator.userAgentData,
//! User-Agent Client Hints' script view of the values the Sec-CH-UA headers
//! carry (WICG UA-CH 4; queue 247, [ruling net2-7] Q1). The values are
//! fetch.internal.user_agent's, the same ones fetch's client hints send -
//! or, while a host overrides the user agent (CDP's setUserAgentOverride,
//! GH #501), the override's metadata, or the empty metadata of an override
//! that carries none, as Chrome 157 reports them.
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
const html = @import("html");
const user_agent = @import("fetch").internal.user_agent;
const NavigatorUAData = interfaces.NavigatorUAData;

pub const State = NavigatorUAData.State;

pub const ImplError = error{
    NotImplemented,
};

/// A NavigatorUAData made while its realm's user agent is overridden: the
/// values it reports, copied when it was made - as Blink's
/// NavigatorUA::userAgentData sets each NavigatorUAData's values from
/// GetUserAgentMetadata() when it makes it (core/frame/navigator_ua.cc).
/// None (`_internal` null) while it is not: Crane's own values.
pub const InternalState = struct {
    allocator: std.mem.Allocator,
    /// The override's metadata; null for an override that carries none (the
    /// empty metadata). OWNED.
    metadata: ?*user_agent.Metadata,
    /// toJSON()'s brands, over `metadata`'s strings. OWNED.
    brand_dictionaries: []dictionaries.NavigatorUABrandVersion,
};

/// The values this navigator's realm reports now: under a user agent
/// override (its tab's, or the copy a worker was made with), copied into the
/// new object's state.
pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    _ = StateType;
    _ = args;
    const reported = reportedOf(instance.ctx);
    if (reported == &user_agent.own_metadata) return;
    const metadata: ?*user_agent.Metadata = if (reported == &user_agent.empty_metadata) null else try reported.clone(allocator);
    errdefer if (metadata) |m| m.destroy(allocator);
    const brands: []const user_agent.BrandVersion = if (metadata) |m| m.brands else &.{};
    const entries = try allocator.alloc(dictionaries.NavigatorUABrandVersion, brands.len);
    errdefer allocator.free(entries);
    for (brands, entries) |entry, *out| out.* = .{
        .brand = runtime.DOMString.initInterned(entry.brand),
        .version = runtime.DOMString.initInterned(entry.version),
    };
    const internal = try allocator.create(InternalState);
    internal.* = .{ .allocator = allocator, .metadata = metadata, .brand_dictionaries = entries };
    instance.getState(State).own._internal = internal;
}

pub fn deinitOwn(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    const internal = state.own._internal orelse return;
    if (internal.metadata) |m| m.destroy(internal.allocator);
    internal.allocator.free(internal.brand_dictionaries);
    internal.allocator.destroy(internal);
    state.own._internal = null;
}

/// The metadata `realm`'s navigator reports now: its Window's tab's
/// override, or the copy its worker was made with
/// (host_overrides.UserAgentSnapshot), else Crane's own. BORROWED for the
/// step.
fn reportedOf(realm: runtime.Context) *const user_agent.Metadata {
    if (html.user_activation.windowOfRealm(realm)) |window| {
        const bc = dom.browser_state.browsingContextOf(window) orelse return &user_agent.own_metadata;
        return bc.getTop().host_overrides.reportedUserAgentMetadata();
    }
    if (html.worker_host.userAgentOverrideOfRealm(realm)) |snapshot| return snapshot.reportedUserAgentMetadata();
    return &user_agent.own_metadata;
}

/// `instance`'s InternalState: null for Crane's own values (or an object of
/// another type).
fn internalOf(instance: *runtime.Instance) ?*InternalState {
    const state = instance.stateAs(State) orelse return null;
    return state.own._internal;
}

/// The values `instance` reports (InternalState).
fn metadataOf(instance: *runtime.Instance) *const user_agent.Metadata {
    const internal = internalOf(instance) orelse return &user_agent.own_metadata;
    return internal.metadata orelse &user_agent.empty_metadata;
}

/// UA-CH 4.1.5: the relevant global object's brands frozen array - or,
/// for an object made under a user agent override, the override's brands,
/// one frozen array per object (kept on it).
pub fn get_brands(instance: *runtime.Instance) anyerror!runtime.JSValue {
    const metadata = metadataOf(instance);
    if (metadata == &user_agent.own_metadata) return (try frozenBrandArray(instance.ctx, brands_slot, user_agent.brands)).take();
    if (engine.tracedValue(instance, brands_slot)) |kept| return kept.take();
    const array = try brandArray(instance.ctx, metadata.brands);
    errdefer array.release();
    try engine.traceValueChecked(instance, array.value, brands_slot);
    return array.take();
}

/// UA-CH 4.1.5: the user agent's mobileness.
pub fn get_mobile(instance: *runtime.Instance) anyerror!bool {
    return metadataOf(instance).mobile;
}

/// UA-CH 4.1.5: the user agent's platform brand.
pub fn get_platform(instance: *runtime.Instance) anyerror!runtime.DOMString {
    return runtime.DOMString.initInterned(metadataOf(instance).platform);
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
    // The values are this object's, read now (Blink fills uaData from the
    // NavigatorUAData's values in the call, and resolves it in a task).
    const reported = metadataOf(instance);
    const owned: ?*user_agent.Metadata = if (reported == &user_agent.own_metadata or reported == &user_agent.empty_metadata) null else try reported.clone(allocator);
    errdefer if (owned) |m| m.destroy(allocator);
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
    task.* = .{ .allocator = allocator, .realm = realm, .capability = capability, .wanted = wanted, .metadata = if (owned) |m| m else reported, .owned = owned };
    runtime.global_tasks.queueRealmGlobalTask(realm, .permissions, ValuesTask.run, task, ValuesTask.drop) catch ValuesTask.run(task);
    return promise.take();
}

/// UA-CH 4.1.7 toJSON().
pub fn call_toJSON(instance: *runtime.Instance) anyerror!dictionaries.UALowEntropyJSON {
    const metadata = metadataOf(instance);
    // 1-5. brands (the brands frozen array's entries), mobileness, platform brand.
    return .{
        .brands = if (internalOf(instance)) |internal| internal.brand_dictionaries else &brand_dictionaries,
        .mobile = metadata.mobile,
        .platform = runtime.DOMString.initInterned(metadata.platform),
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
    /// The values: Crane's own, the empty metadata, or `owned`.
    metadata: *const user_agent.Metadata,
    /// A copy of an override's metadata, the task's. OWNED.
    owned: ?*user_agent.Metadata,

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
        const m = self.metadata;
        const own = m == &user_agent.own_metadata;
        // 3. brands: the relevant global's brands frozen array (an
        //    override's: a new one).
        const brands_owned = if (own) try frozenBrandArray(realm, brands_slot, m.brands) else try brandArray(realm, m.brands);
        defer brands_owned.release();
        var full: ?engine.Owned = null;
        defer if (full) |f| f.release();
        if (w.full_version_list) full = if (own) try frozenBrandArray(realm, full_version_slot, m.full_version_list) else try brandArray(realm, m.full_version_list);
        var forms: ?engine.Owned = null;
        defer if (forms) |f| f.release();
        if (w.form_factors) {
            const values = try self.allocator.alloc(runtime.JSValue, m.form_factors.len);
            defer self.allocator.free(values);
            for (m.form_factors, values) |form, *value| value.* = runtime.JSValue.fromStringRef(form);
            forms = try engine.createFrozenArray(realm, values);
        }
        var members: [11]engine.DictionaryMember = undefined;
        var n: usize = 0;
        const add = struct {
            fn member(list: *[11]engine.DictionaryMember, count: *usize, name: []const u8, value: runtime.JSValue) void {
                list[count.*] = .{ .name = name, .value = value };
                count.* += 1;
            }
        }.member;
        // In UADataValues' member order (the dictionary's lexicographic one).
        if (w.architecture) add(&members, &n, "architecture", runtime.JSValue.fromStringRef(m.architecture));
        if (w.bitness) add(&members, &n, "bitness", runtime.JSValue.fromStringRef(m.bitness));
        add(&members, &n, "brands", brands_owned.borrow());
        if (forms) |f| add(&members, &n, "formFactors", f.borrow());
        if (full) |f| add(&members, &n, "fullVersionList", f.borrow());
        // 4. mobile: the user agent's mobileness.
        add(&members, &n, "mobile", runtime.JSValue.fromBoolean(m.mobile));
        if (w.model) add(&members, &n, "model", runtime.JSValue.fromStringRef(m.model));
        // 5. platform: the platform brand.
        add(&members, &n, "platform", runtime.JSValue.fromStringRef(m.platform));
        if (w.platform_version) add(&members, &n, "platformVersion", runtime.JSValue.fromStringRef(m.platform_version));
        if (w.ua_full_version) add(&members, &n, "uaFullVersion", runtime.JSValue.fromStringRef(m.full_version));
        if (w.wow64) add(&members, &n, "wow64", runtime.JSValue.fromBoolean(m.wow64));
        // 6. TODO(permissions policy): "ch-ua-high-entropy-values" is not a
        //    policy-controlled feature in Crane yet; its default allowlist is
        //    "self", so a document's own script is allowed - as here.
        return engine.createDictionaryObject(realm, members[0..n]);
    }

    fn finish(self: *ValuesTask) void {
        if (self.owned) |m| m.destroy(self.allocator);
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
    const array = try brandArray(realm, list);
    errdefer array.release();
    try engine.traceValueChecked(global, array.value, slot);
    return array;
}

/// A new frozen array of NavigatorUABrandVersion dictionaries for `list`
/// (UA-CH 4.1.2 "create brands"), as a hold the caller releases.
fn brandArray(realm: runtime.Context, list: []const user_agent.BrandVersion) !engine.Owned {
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
    return engine.createFrozenArray(realm, values);
}
