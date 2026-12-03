//! lint-impls: hook for SVGLength, SVGNumber
//!
//! SVG 2's list interfaces (types.html 4.5.4): the native list behind an
//! SVGLengthList or SVGNumberList - what its IDL members do - and the state
//! an item object keeps while it is in one.
//!
//! The model is Gecko's (dom/svg/DOMSVGLengthList.h and DOMSVGLength.h,
//! MPL: read, never copied): the LIST owns the values, read from the
//! reflected attribute; item OBJECTS are made when script first asks for one
//! (getItem, a mutator's result) and the list holds them weakly. An item in
//! a list has no value of its own: it reads and writes the list's value at
//! its index. Detaching it (4.5.4 "detach": removed, truncated, or its list
//! gone) copies that value into the item, which from then on is the item's
//! own. So:
//! - getItem returns the same object for an index while that object lives
//!   (types.html "List interfaces": "the same object, for as long as that
//!   object is the element at that index"; w3c/svgwg#1183, ruling
//!   svgtyped1-3);
//! - the synchronize steps (4.5.4) keep the item objects at the indexes a
//!   same-count change keeps and give them the new values by construction:
//!   they read the list.
//!
//! Synchronizing is lazy: before any member of the list or of one of its
//! items, the attribute's text is compared with the text the values were
//! last read from or written as, and read again when it differs - the same
//! observable result as synchronizing at every change, with no
//! attribute-changed hook.
//!
//! Lifetimes. The list keeps its element (a MemberHold the list impl
//! traces). An item keeps its list: the item impl draws a traced edge to the
//! list's instance when it attaches, so an item script holds alone keeps the
//! list - and through it the element - alive, as Gecko's DOMSVGLength keeps
//! its list (mList, a RefPtr). The list's pointers to its items are weak:
//! each item takes itself out of the list when it goes (`ItemState.leave`),
//! and the list detaches every item still in it when it goes (`deinit`).
//!
//! Lane svgtyped1, batch B, #96.
const std = @import("std");
const runtime = @import("runtime");
const values = @import("svg_values.zig");
const reflection = @import("svg_reflection.zig");
const lengths = @import("svg_lengths.zig");
const node_holds = @import("node_holds.zig");
const Hook = @import("hook.zig").Hook;

const Allocator = std.mem.Allocator;

/// The value types the lists hold, each with its grammar and serialization.
pub const Kind = enum { length, number };

pub fn ValueOf(comptime kind: Kind) type {
    return switch (kind) {
        .length => values.Length,
        .number => f32,
    };
}

fn parseValues(comptime kind: Kind, allocator: Allocator, text: []const u8) Allocator.Error!?[]ValueOf(kind) {
    return switch (kind) {
        .length => values.parseList(values.Length, allocator, text, values.lengthAt),
        .number => values.parseList(f32, allocator, text, values.numberAt),
    };
}

fn appendValues(comptime kind: Kind, out: *std.ArrayList(u8), allocator: Allocator, items: []const ValueOf(kind)) Allocator.Error!void {
    switch (kind) {
        .length => try values.appendList(values.Length, out, allocator, items, values.appendLength),
        .number => try values.appendList(f32, out, allocator, items, values.appendNumber),
    }
}

/// A reflected list attribute: its local name, value type and, for a
/// length list, the directionality its lengths resolve with.
pub const Descriptor = struct {
    attribute: []const u8,
    kind: Kind,
    direction: lengths.Direction = .other,
};

/// SVG 2 text.html: text and tspan x, dx (horizontal), y, dy (vertical):
/// <length-percentage> lists; rotate: a <number> list. Filter Effects 1:
/// feColorMatrix values, the transfer functions' tableValues,
/// feConvolveMatrix kernelMatrix: <number> lists. Every initial value is
/// the empty list.
pub const text_x: Descriptor = .{ .attribute = "x", .kind = .length, .direction = .horizontal };
pub const text_y: Descriptor = .{ .attribute = "y", .kind = .length, .direction = .vertical };
pub const text_dx: Descriptor = .{ .attribute = "dx", .kind = .length, .direction = .horizontal };
pub const text_dy: Descriptor = .{ .attribute = "dy", .kind = .length, .direction = .vertical };
pub const text_rotate: Descriptor = .{ .attribute = "rotate", .kind = .number };
pub const color_matrix_values: Descriptor = .{ .attribute = "values", .kind = .number };
pub const table_values: Descriptor = .{ .attribute = "tableValues", .kind = .number };
pub const kernel_matrix: Descriptor = .{ .attribute = "kernelMatrix", .kind = .number };

/// What an item object of `kind` keeps (embedded in its impl's state): the
/// list and index it is at, or its own value when detached.
pub fn ItemState(comptime kind: Kind) type {
    return struct {
        const Self = @This();
        /// The item object this state is part of (set by its impl).
        instance: *runtime.Instance,
        list: ?*List(kind) = null,
        index: usize = 0,
        /// The value while detached.
        value: ValueOf(kind),

        /// Attach this item to `list` at `index` (4.5.4 "attach"): the list's
        /// slot names it. The impl draws its edge to `list.owner`.
        pub fn attachTo(self: *Self, list: *List(kind), index: usize) void {
            self.list = list;
            self.index = index;
            list.items.items[index] = self;
        }

        /// The item's value: the list's at its index, else its own.
        pub fn get(self: *Self) !ValueOf(kind) {
            const list = self.list orelse return self.value;
            try list.synchronize();
            // The synchronize steps may have detached this item.
            const now = self.list orelse return self.value;
            return now.values.items[self.index];
        }

        /// Set the item's value: in the list, reserialized (4.5.2 value
        /// setter step 4: "reflects an element of the base value"), else
        /// its own. An item of a read-only list is read only: the caller
        /// checks `readOnly` first.
        pub fn set(self: *Self, value: ValueOf(kind)) !void {
            const list = self.list orelse {
                self.value = value;
                return;
            };
            try list.synchronize();
            const now = self.list orelse {
                self.value = value;
                return;
            };
            now.values.items[self.index] = value;
            try now.reserialize();
        }

        /// 4.5.4 "detach": the list's value becomes the item's own.
        fn detach(self: *Self) void {
            const list = self.list orelse return;
            self.value = list.values.items[self.index];
            self.list = null;
        }

        /// Whether the item belongs to a read-only (animVal) list.
        pub fn readOnly(self: *const Self) bool {
            const list = self.list orelse return false;
            return list.read_only;
        }

        /// The element and directionality a length item resolves with
        /// (4.5.4 "attach": associated with the list's element), none when
        /// detached.
        pub fn context(self: *const Self) lengths.Context {
            const list = self.list orelse return .{};
            return .{ .element = list.element.get(), .direction = list.descriptor.direction };
        }

        /// The item is going (its impl's destructor): out of its list.
        pub fn leave(self: *Self) void {
            const list = self.list orelse return;
            if (self.index < list.items.items.len and list.items.items[self.index] == self) list.items.items[self.index] = null;
            self.list = null;
        }
    };
}

/// An item object's steps the list needs: its state, and making a new one.
/// Installed once, at process start, by the item type's impl (SVGLength,
/// SVGNumber).
pub fn ItemSteps(comptime kind: Kind) type {
    return struct {
        /// The list-item state of `item`, null when `item` is an object that
        /// is no detached or list item (a reflecting SVGLength): not
        /// detached, so a mutator copies it.
        state_of: *const fn (item: *runtime.Instance) ?*ItemState(kind),
        /// `item`'s current value, whatever its mode.
        value_of: *const fn (item: *runtime.Instance) anyerror!ValueOf(kind),
        /// A new item object attached to `list` at `index` (4.5.4 "attach"):
        /// it registers itself in `list.items` and draws its edge to
        /// `list.owner`.
        make: *const fn (list: *List(kind), index: usize) anyerror!*runtime.Instance,
        /// Attach the detached `item` to `list` at `index` (its state's list
        /// and index set, its edge to the list drawn).
        attach: *const fn (item: *runtime.Instance, list: *List(kind), index: usize) anyerror!void,
    };
}

/// Process-wide, written once at start-up (hook.zig).
var length_steps: Hook(?ItemSteps(.length)) = .init(null);
/// Process-wide, written once at start-up (hook.zig).
var number_steps: Hook(?ItemSteps(.number)) = .init(null);

/// Called by SVGLength's installHooks, once, at process start.
pub fn installLengthItems(steps: ItemSteps(.length)) void {
    length_steps.install(steps);
}

/// Called by SVGNumber's installHooks, once, at process start.
pub fn installNumberItems(steps: ItemSteps(.number)) void {
    number_steps.install(steps);
}

fn stepsOf(comptime kind: Kind) !ItemSteps(kind) {
    return switch (kind) {
        .length => length_steps.get(),
        .number => number_steps.get(),
    } orelse error.InvalidStateError;
}

/// The native list behind one SVGLengthList or SVGNumberList object.
pub fn List(comptime kind: Kind) type {
    return struct {
        const Self = @This();
        pub const Value = ValueOf(kind);

        allocator: Allocator,
        /// The list object this list is behind (its items' edges point at it).
        owner: *runtime.Instance,
        /// The element whose attribute this list reflects; taken and traced
        /// by the list impl.
        element: node_holds.MemberHold = .{},
        descriptor: *const Descriptor,
        /// animVal's list: read only, reading the animated value (ruling
        /// svgtyped1-1).
        read_only: bool,
        values: std.ArrayListUnmanaged(Value) = .empty,
        /// Each value's item object while one lives: weak.
        items: std.ArrayListUnmanaged(?*ItemState(kind)) = .empty,
        /// The attribute text the values were last read from or written as;
        /// null when the attribute was absent; `synced` false before the
        /// first read.
        synced_text: ?[]u8 = null,
        synced: bool = false,

        pub fn init(allocator: Allocator, owner: *runtime.Instance, descriptor: *const Descriptor, read_only: bool) Self {
            return .{ .allocator = allocator, .owner = owner, .descriptor = descriptor, .read_only = read_only };
        }

        /// The list is going: every item still in it is detached, keeping its
        /// value (4.5.4 "detach"), then what the list owns goes. The element
        /// hold is the impl's to release.
        pub fn deinit(self: *Self) void {
            for (self.items.items) |maybe| if (maybe) |item| item.detach();
            self.items.deinit(self.allocator);
            self.values.deinit(self.allocator);
            if (self.synced_text) |t| self.allocator.free(t);
            self.* = undefined;
        }

        fn currentText(self: *Self) ?[]const u8 {
            const element = self.element.get() orelse return null;
            return reflection.text(element, self.descriptor.attribute, if (self.read_only) .animated else .base);
        }

        fn sameText(a: ?[]const u8, b: ?[]const u8) bool {
            if (a == null or b == null) return a == null and b == null;
            return std.mem.eql(u8, a.?, b.?);
        }

        fn rememberText(self: *Self, text: ?[]const u8) Allocator.Error!void {
            const copy: ?[]u8 = if (text) |t| try self.allocator.dupe(u8, t) else null;
            if (self.synced_text) |old| self.allocator.free(old);
            self.synced_text = copy;
            self.synced = true;
        }

        /// 4.5.4 "synchronize", when the attribute's text changed since the
        /// values were last read or written.
        pub fn synchronize(self: *Self) Allocator.Error!void {
            const text = self.currentText();
            if (self.synced and sameText(text, self.synced_text)) return;
            // Step 1: the base value, the initial value (the empty list) when
            // absent or invalid.
            const parsed: []Value = if (text) |t| (try parseValues(kind, self.allocator, t)) orelse &.{} else &.{};
            defer if (parsed.len > 0) self.allocator.free(parsed);
            // Steps 2-4.1: items past the new length are detached.
            self.detachFrom(parsed.len);
            // Steps 4.2-4.4: the values; the items kept read them.
            self.values.clearRetainingCapacity();
            try self.values.appendSlice(self.allocator, parsed);
            // New slots have no item yet (`detachFrom` already dropped the
            // slots past the new length).
            const kept = self.items.items.len;
            try self.items.resize(self.allocator, parsed.len);
            if (parsed.len > kept) @memset(self.items.items[kept..], null);
            try self.rememberText(text);
        }

        /// Detach the items at `from` and after, and drop their slots.
        fn detachFrom(self: *Self, from: usize) void {
            if (from >= self.items.items.len) return;
            for (self.items.items[from..]) |maybe| if (maybe) |item| item.detach();
            self.items.shrinkRetainingCapacity(from);
        }

        /// 4.3.5 "reserialize": the values written as the attribute, and
        /// remembered as the text the list is in sync with.
        pub fn reserialize(self: *Self) !void {
            const element = self.element.get() orelse return error.InvalidStateError;
            var out: std.ArrayList(u8) = .empty;
            defer out.deinit(self.allocator);
            try appendValues(kind, &out, self.allocator, self.values.items);
            try reflection.write(element, self.descriptor.attribute, out.items);
            // The attribute now holds exactly these values: no synchronize
            // is due (and a same-text one would be a no-op).
            try self.rememberText(out.items);
        }

        /// The length and numberOfItems getters.
        pub fn length(self: *Self) !u32 {
            try self.synchronize();
            return @intCast(self.values.items.len);
        }

        fn writable(self: *Self) !void {
            // "If the list is read only, then throw a
            // NoModificationAllowedError."
            if (self.read_only) return error.NoModificationAllowedError;
        }

        /// The item object at `index`: the live one, else a new one.
        fn itemAt(self: *Self, index: usize) !*runtime.Instance {
            if (self.items.items[index]) |state| return state.instance;
            const steps = try stepsOf(kind);
            return steps.make(self, index);
        }

        /// getItem(index) steps 1-2: the item at the index, the same object
        /// while it lives.
        pub fn getItem(self: *Self, index: u32) !*runtime.Instance {
            try self.synchronize();
            if (index >= self.values.items.len) return error.IndexSizeError;
            return self.itemAt(index);
        }

        /// The value `new_item` carries, and whether it is a detached object
        /// that goes into the list as itself (mutator step "If newItem is an
        /// object type, and newItem is not a detached object, then set
        /// newItem to be a newly created object of the same type ... which
        /// has the same value").
        fn incoming(new_item: *runtime.Instance) !struct { Value, bool } {
            const steps = try stepsOf(kind);
            const value = try steps.value_of(new_item);
            const state = steps.state_of(new_item) orelse return .{ value, false };
            return .{ value, state.list == null };
        }

        /// Put `new_item` (or its copy) into the item slot at `index`.
        fn place(self: *Self, new_item: *runtime.Instance, as_itself: bool, index: usize) !*runtime.Instance {
            const steps = try stepsOf(kind);
            if (!as_itself) return steps.make(self, index);
            try steps.attach(new_item, self, index);
            return new_item;
        }

        /// Renumber the live items from `from` on after an insertion or a
        /// removal shifted them.
        fn renumber(self: *Self, from: usize) void {
            for (self.items.items[from..], from..) |maybe, i| if (maybe) |item| {
                item.index = i;
            };
        }

        /// clear() steps 1-3.
        pub fn clear(self: *Self) !void {
            try self.writable();
            try self.synchronize();
            self.detachFrom(0);
            self.values.clearRetainingCapacity();
            try self.reserialize();
        }

        /// initialize(newItem) steps 1-7.
        pub fn initialize(self: *Self, new_item: *runtime.Instance) !*runtime.Instance {
            try self.writable();
            try self.synchronize();
            const value, const as_itself = try incoming(new_item);
            self.detachFrom(0);
            self.values.clearRetainingCapacity();
            try self.values.append(self.allocator, value);
            try self.items.append(self.allocator, null);
            const result = try self.place(new_item, as_itself, 0);
            try self.reserialize();
            return result;
        }

        /// insertItemBefore(newItem, index) steps 1-7.
        pub fn insertItemBefore(self: *Self, new_item: *runtime.Instance, index: u32) !*runtime.Instance {
            try self.writable();
            try self.synchronize();
            const value, const as_itself = try incoming(new_item);
            const at = @min(@as(usize, index), self.values.items.len);
            try self.values.insert(self.allocator, at, value);
            try self.items.insert(self.allocator, at, null);
            self.renumber(at + 1);
            const result = try self.place(new_item, as_itself, at);
            try self.reserialize();
            return result;
        }

        /// replaceItem(newItem, index) steps 1-8; also the indexed setter.
        pub fn replaceItem(self: *Self, new_item: *runtime.Instance, index: u32) !*runtime.Instance {
            try self.writable();
            try self.synchronize();
            if (index >= self.values.items.len) return error.IndexSizeError;
            const value, const as_itself = try incoming(new_item);
            if (self.items.items[index]) |old| {
                old.detach();
                self.items.items[index] = null;
            }
            self.values.items[index] = value;
            const result = try self.place(new_item, as_itself, index);
            try self.reserialize();
            return result;
        }

        /// removeItem(index) steps 1-6. The browsers reserialize the
        /// attribute (Blink SVGListPropertyTearOffHelper::removeItem commits
        /// the change; Gecko DOMSVGLengthList::RemoveItem notifies its
        /// element): the spec's steps omit it, and without it the attribute
        /// would keep the removed value.
        pub fn removeItem(self: *Self, index: u32) !*runtime.Instance {
            try self.writable();
            try self.synchronize();
            if (index >= self.values.items.len) return error.IndexSizeError;
            // Step 3: the item, made if script never asked for it.
            const item = try self.itemAt(index);
            // Step 4: detach it.
            if (self.items.items[index]) |state| state.detach();
            _ = self.values.orderedRemove(index);
            _ = self.items.orderedRemove(index);
            self.renumber(index);
            try self.reserialize();
            return item;
        }

        /// appendItem(newItem) steps 1-7.
        pub fn appendItem(self: *Self, new_item: *runtime.Instance) !*runtime.Instance {
            try self.writable();
            try self.synchronize();
            const value, const as_itself = try incoming(new_item);
            try self.values.append(self.allocator, value);
            try self.items.append(self.allocator, null);
            const result = try self.place(new_item, as_itself, self.values.items.len - 1);
            try self.reserialize();
            return result;
        }
    };
}
