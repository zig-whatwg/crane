//! A member is exposed if and only if its impl function exists (GH #216;
//! src/webidl/AGENTS.md, "Names are the binding map").
//!
//! The way to say "not implemented" is to have no `call_`/`get_`/`set_`
//! function - never one that answers error.NotImplemented, which feature
//! detection reads as "supported" (`'getBattery' in navigator`) while every
//! call throws. Chrome, Firefox and Safari leave a member they do not
//! implement off the object entirely: Blink's [RuntimeEnabled] members are
//! installed only when their feature is on
//! (third_party/blink/renderer/bindings/scripts/bind_gen/interface.py,
//! `make_install_properties`), Gecko's [Pref] members are dropped from the
//! prototype when the pref is off (dom/bindings/Codegen.py, the
//! `PropertyDefiner` conditions), WebKit's [EnabledBySetting] members are not
//! put on the prototype (Source/WebCore/bindings/scripts/CodeGeneratorJS.pm,
//! `GenerateImplementation`'s settings checks). Crane says it the same way,
//! in every build mode: the production and bug-finding runs expose the same
//! members.
//!
//! Each generated module - an interface, a mixin's module, a namespace -
//! declares `implemented`: for each member function it binds, whether the
//! function has steps (`.get_label = @hasDecl(GadgetImpl, "get_label")`; a
//! function whose steps the generated file writes itself is `true`; an
//! included mixin's member is the mixin module's answer). Its Meta tables go
//! through these filters, so every consumer - the template installation, the
//! snapshot's external references, the namespace binding - reads one table
//! that names only what exists.
//!
//! Every filter returns the kept rows unchanged and in order, as a tuple read
//! exactly the way the table literal it replaces was (`inline for`, `.len`,
//! `row[i]`, all at comptime).

/// The branch quota of each filter: the largest table, CSSStyleProperties'
/// attributes, has well over a thousand rows.
const eval_quota = 1_000_000;

/// The rows of `table` whose flag in `keep` is true, as a tuple.
fn Kept(comptime table: anytype, comptime keep: []const bool) type {
    @setEvalBranchQuota(eval_quota);
    var count: usize = 0;
    for (keep) |k| {
        if (k) count += 1;
    }
    var types: [count]type = undefined;
    var j: usize = 0;
    inline for (0..keep.len) |i| {
        if (keep[i]) {
            types[j] = @TypeOf(table[i]);
            j += 1;
        }
    }
    return @Tuple(&types);
}

fn keepRows(comptime table: anytype, comptime keep: []const bool) Kept(table, keep) {
    @setEvalBranchQuota(eval_quota);
    var out: Kept(table, keep) = undefined;
    comptime var j: usize = 0;
    inline for (keep, 0..) |k, i| {
        if (k) {
            out[j] = table[i];
            j += 1;
        }
    }
    return out;
}

/// Whether `implemented` says function `name` has steps. A name the table
/// lacks is codegen's bug, so it is a compile error, not "absent".
fn has(comptime implemented: anytype, comptime name: []const u8) bool {
    if (!@hasField(@TypeOf(implemented), name)) @compileError("exposure: `implemented` has no entry for " ++ name);
    return @field(implemented, name);
}

/// Why a writable attribute cannot be exposed as it is, or null: one half
/// implemented and the other not. Each is a decision - implement the other
/// half, or delete this one too - never a writable attribute made readonly
/// in silence.
pub fn attributeProblem(
    comptime interface: []const u8,
    comptime js_name: []const u8,
    comptime getter: []const u8,
    comptime setter: []const u8,
    comptime get_implemented: bool,
    comptime set_implemented: bool,
) ?[]const u8 {
    if (get_implemented and !set_implemented)
        return interface ++ "." ++ js_name ++ ": a writable attribute with " ++ getter ++ " and no " ++ setter ++ " - implement the setter, or delete the getter too";
    if (set_implemented and !get_implemented)
        return interface ++ "." ++ js_name ++ ": a writable attribute with " ++ setter ++ " and no " ++ getter ++ " - implement the getter, or delete the setter too";
    return null;
}

fn attributeMask(comptime interface: []const u8, comptime implemented: anytype, comptime table: anytype) [table.len]bool {
    @setEvalBranchQuota(eval_quota);
    var keep: [table.len]bool = undefined;
    inline for (0..table.len) |i| {
        const row = table[i];
        const get_implemented = has(implemented, row[1]);
        if (@TypeOf(row[2]) != @TypeOf(null)) {
            if (attributeProblem(interface, row[0], row[1], row[2], get_implemented, has(implemented, row[2]))) |problem| @compileError(problem);
        }
        keep[i] = get_implemented;
    }
    return keep;
}

/// An attribute table - `properties`, `eager_properties`, `lazy_properties`,
/// `static_properties`: rows `{ JS name, getter, setter or null }` - with the
/// rows whose getter is implemented. A writable attribute with one half
/// implemented is a compile error (`attributeProblem`).
pub fn attributes(comptime interface: []const u8, comptime implemented: anytype, comptime table: anytype) Kept(table, &attributeMask(interface, implemented, table)) {
    return keepRows(table, &attributeMask(interface, implemented, table));
}

fn operationMask(comptime implemented: anytype, comptime table: anytype) [table.len]bool {
    @setEvalBranchQuota(eval_quota);
    var keep: [table.len]bool = undefined;
    inline for (0..table.len) |i| keep[i] = has(implemented, table[i][1]);
    return keep;
}

/// An operation table - `methods`, `static_methods`: rows `{ JS name,
/// function, length }` - with the rows whose function is implemented.
pub fn operations(comptime implemented: anytype, comptime table: anytype) Kept(table, &operationMask(implemented, table)) {
    return keepRows(table, &operationMask(implemented, table));
}

fn flagMask(comptime table: anytype) [table.len]bool {
    @setEvalBranchQuota(eval_quota);
    var keep: [table.len]bool = undefined;
    inline for (0..table.len) |i| keep[i] = table[i][0];
    return keep;
}

fn RowsOf(comptime table: anytype) type {
    @setEvalBranchQuota(eval_quota);
    var types: [table.len]type = undefined;
    inline for (0..table.len) |i| types[i] = @TypeOf(table[i][1]);
    return @Tuple(&types);
}

fn rowsOf(comptime table: anytype) RowsOf(table) {
    @setEvalBranchQuota(eval_quota);
    var out: RowsOf(table) = undefined;
    inline for (0..table.len) |i| out[i] = table[i][1];
    return out;
}

/// Any other table: rows `{ implemented, row }`, kept as `row` where the
/// flag is true (`default_to_json`, whose attributes may be another
/// interface's).
pub fn rows(comptime table: anytype) Kept(rowsOf(table), &flagMask(table)) {
    return keepRows(rowsOf(table), &flagMask(table));
}

/// Why an overload set cannot be bound, or null: a later overload
/// implemented but not the first, for which the binding is installed and
/// which forwards to the others (writer.zig writeOverloadDelegates).
pub fn overloadProblem(comptime interface: []const u8, comptime operation: []const u8, comptime present: anytype) ?[]const u8 {
    if (present[0]) return null;
    inline for (1..present.len) |k| {
        if (present[k]) return interface ++ "." ++ operation ++ ": a later overload is implemented but its first one, call_" ++ operation ++ ", is not - the binding is installed for the first overload, which forwards to the others";
    }
    return null;
}

/// Whether an overload set is exposed: its first overload is implemented
/// (`present[k]`: overload k's function exists). A later overload the impl
/// lacks stays out of overload resolution (`Overload.implemented`).
pub fn overloadSet(comptime interface: []const u8, comptime operation: []const u8, comptime present: anytype) bool {
    if (overloadProblem(interface, operation, present)) |problem| @compileError(problem);
    return present[0];
}
