//! WebIDL namespace: CSS
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const runtime = @import("runtime");
const webidl = @import("webidl");
const typedefs = @import("typedefs");
const dictionaries = @import("dictionaries");
const CSS_impl = @import("impls").CSS;

pub const CSS = struct {
    pub const Meta = struct {
        pub const name = "CSS";
        pub const is_namespace = true;
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };
        /// Member-level [Exposed] overrides; unlisted members inherit the interface.
        pub const exposed_members = .{
            .{ "animationWorklet", .{"Window"} },
        };
        pub const BaseType = null;
        pub const MixinTypes = &.{};

        /// Method binding hints (JS name, Zig function name, WebIDL length),
        /// only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "parseDeclarationList", "call_parseDeclarationList", 1 },
            .{ "parseCommaValueList", "call_parseCommaValueList", 1 },
            .{ "ric", "call_ric", 1 },
            .{ "lvmin", "call_lvmin", 1 },
            .{ "cqmax", "call_cqmax", 1 },
            .{ "svmin", "call_svmin", 1 },
            .{ "s", "call_s", 1 },
            .{ "ch", "call_ch", 1 },
            .{ "rcap", "call_rcap", 1 },
            .{ "vi", "call_vi", 1 },
            .{ "supports", "call_supports", 1 },
            .{ "lh", "call_lh", 1 },
            .{ "cqh", "call_cqh", 1 },
            .{ "cm", "call_cm", 1 },
            .{ "Hz", "call_Hz", 1 },
            .{ "escape", "call_escape", 1 },
            .{ "svb", "call_svb", 1 },
            .{ "svh", "call_svh", 1 },
            .{ "in", "call_in", 1 },
            .{ "vmax", "call_vmax", 1 },
            .{ "deg", "call_deg", 1 },
            .{ "dvb", "call_dvb", 1 },
            .{ "lvw", "call_lvw", 1 },
            .{ "cqb", "call_cqb", 1 },
            .{ "pt", "call_pt", 1 },
            .{ "kHz", "call_kHz", 1 },
            .{ "fr", "call_fr", 1 },
            .{ "ex", "call_ex", 1 },
            .{ "Q", "call_Q", 1 },
            .{ "dpcm", "call_dpcm", 1 },
            .{ "rch", "call_rch", 1 },
            .{ "rex", "call_rex", 1 },
            .{ "parseRuleList", "call_parseRuleList", 1 },
            .{ "rad", "call_rad", 1 },
            .{ "mm", "call_mm", 1 },
            .{ "svmax", "call_svmax", 1 },
            .{ "cqw", "call_cqw", 1 },
            .{ "percent", "call_percent", 1 },
            .{ "em", "call_em", 1 },
            .{ "grad", "call_grad", 1 },
            .{ "vmin", "call_vmin", 1 },
            .{ "dvh", "call_dvh", 1 },
            .{ "svw", "call_svw", 1 },
            .{ "vb", "call_vb", 1 },
            .{ "lvh", "call_lvh", 1 },
            .{ "rem", "call_rem", 1 },
            .{ "lvb", "call_lvb", 1 },
            .{ "svi", "call_svi", 1 },
            .{ "vw", "call_vw", 1 },
            .{ "parseRule", "call_parseRule", 1 },
            .{ "cap", "call_cap", 1 },
            .{ "dvw", "call_dvw", 1 },
            .{ "dvmax", "call_dvmax", 1 },
            .{ "dpi", "call_dpi", 1 },
            .{ "number", "call_number", 1 },
            .{ "lvmax", "call_lvmax", 1 },
            .{ "ic", "call_ic", 1 },
            .{ "rlh", "call_rlh", 1 },
            .{ "turn", "call_turn", 1 },
            .{ "px", "call_px", 1 },
            .{ "parseDeclaration", "call_parseDeclaration", 1 },
            .{ "parseStylesheet", "call_parseStylesheet", 1 },
            .{ "cqmin", "call_cqmin", 1 },
            .{ "parseValue", "call_parseValue", 1 },
            .{ "registerProperty", "call_registerProperty", 1 },
            .{ "dvi", "call_dvi", 1 },
            .{ "pc", "call_pc", 1 },
            .{ "dppx", "call_dppx", 1 },
            .{ "cqi", "call_cqi", 1 },
            .{ "ms", "call_ms", 1 },
            .{ "dvmin", "call_dvmin", 1 },
            .{ "parseValueList", "call_parseValueList", 1 },
            .{ "vh", "call_vh", 1 },
            .{ "lvi", "call_lvi", 1 },
        });

        pub const has_constructor = false;
        pub const properties = .{};

        /// Attribute binding hints (JS name, getter, implemented by the impl)
        pub const attributes = .{
            .{ "animationWorklet", "get_animationWorklet", @hasDecl(CSS_impl, "get_animationWorklet") },
            .{ "highlights", "get_highlights", @hasDecl(CSS_impl, "get_highlights") },
            .{ "elementSources", "get_elementSources", @hasDecl(CSS_impl, "get_elementSources") },
            .{ "layoutWorklet", "get_layoutWorklet", @hasDecl(CSS_impl, "get_layoutWorklet") },
            .{ "paintWorklet", "get_paintWorklet", @hasDecl(CSS_impl, "get_paintWorklet") },
        };
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each operation's impl function exists. An operation is exposed if and
    /// only if it does: Meta.methods keeps only these rows (webidl.exposure).
    pub const implemented = .{
        .call_parseDeclarationList = false, // CSS_impl.call_parseDeclarationList is a NotImplemented stub
        .call_parseCommaValueList = false, // CSS_impl.call_parseCommaValueList is a NotImplemented stub
        .call_ric = @hasDecl(CSS_impl, "call_ric"),
        .call_lvmin = @hasDecl(CSS_impl, "call_lvmin"),
        .call_cqmax = @hasDecl(CSS_impl, "call_cqmax"),
        .call_svmin = @hasDecl(CSS_impl, "call_svmin"),
        .call_s = @hasDecl(CSS_impl, "call_s"),
        .call_ch = @hasDecl(CSS_impl, "call_ch"),
        .call_rcap = @hasDecl(CSS_impl, "call_rcap"),
        .call_vi = @hasDecl(CSS_impl, "call_vi"),
        .call_supports = webidl.exposure.overloadSet("CSS", "supports", .{ @hasDecl(CSS_impl, "call_supports"), @hasDecl(CSS_impl, "call_supports__1") }),
        .call_lh = @hasDecl(CSS_impl, "call_lh"),
        .call_cqh = @hasDecl(CSS_impl, "call_cqh"),
        .call_cm = @hasDecl(CSS_impl, "call_cm"),
        .call_Hz = @hasDecl(CSS_impl, "call_Hz"),
        .call_escape = @hasDecl(CSS_impl, "call_escape"),
        .call_svb = @hasDecl(CSS_impl, "call_svb"),
        .call_svh = @hasDecl(CSS_impl, "call_svh"),
        .call_in = @hasDecl(CSS_impl, "call_in"),
        .call_vmax = @hasDecl(CSS_impl, "call_vmax"),
        .call_deg = @hasDecl(CSS_impl, "call_deg"),
        .call_dvb = @hasDecl(CSS_impl, "call_dvb"),
        .call_lvw = @hasDecl(CSS_impl, "call_lvw"),
        .call_cqb = @hasDecl(CSS_impl, "call_cqb"),
        .call_pt = @hasDecl(CSS_impl, "call_pt"),
        .call_kHz = @hasDecl(CSS_impl, "call_kHz"),
        .call_fr = @hasDecl(CSS_impl, "call_fr"),
        .call_ex = @hasDecl(CSS_impl, "call_ex"),
        .call_Q = @hasDecl(CSS_impl, "call_Q"),
        .call_dpcm = @hasDecl(CSS_impl, "call_dpcm"),
        .call_rch = @hasDecl(CSS_impl, "call_rch"),
        .call_rex = @hasDecl(CSS_impl, "call_rex"),
        .call_parseRuleList = false, // CSS_impl.call_parseRuleList is a NotImplemented stub
        .call_rad = @hasDecl(CSS_impl, "call_rad"),
        .call_mm = @hasDecl(CSS_impl, "call_mm"),
        .call_svmax = @hasDecl(CSS_impl, "call_svmax"),
        .call_cqw = @hasDecl(CSS_impl, "call_cqw"),
        .call_percent = @hasDecl(CSS_impl, "call_percent"),
        .call_em = @hasDecl(CSS_impl, "call_em"),
        .call_grad = @hasDecl(CSS_impl, "call_grad"),
        .call_vmin = @hasDecl(CSS_impl, "call_vmin"),
        .call_dvh = @hasDecl(CSS_impl, "call_dvh"),
        .call_svw = @hasDecl(CSS_impl, "call_svw"),
        .call_vb = @hasDecl(CSS_impl, "call_vb"),
        .call_lvh = @hasDecl(CSS_impl, "call_lvh"),
        .call_rem = @hasDecl(CSS_impl, "call_rem"),
        .call_lvb = @hasDecl(CSS_impl, "call_lvb"),
        .call_svi = @hasDecl(CSS_impl, "call_svi"),
        .call_vw = @hasDecl(CSS_impl, "call_vw"),
        .call_parseRule = false, // CSS_impl.call_parseRule is a NotImplemented stub
        .call_cap = @hasDecl(CSS_impl, "call_cap"),
        .call_dvw = @hasDecl(CSS_impl, "call_dvw"),
        .call_dvmax = @hasDecl(CSS_impl, "call_dvmax"),
        .call_dpi = @hasDecl(CSS_impl, "call_dpi"),
        .call_number = @hasDecl(CSS_impl, "call_number"),
        .call_lvmax = @hasDecl(CSS_impl, "call_lvmax"),
        .call_ic = @hasDecl(CSS_impl, "call_ic"),
        .call_rlh = @hasDecl(CSS_impl, "call_rlh"),
        .call_turn = @hasDecl(CSS_impl, "call_turn"),
        .call_px = @hasDecl(CSS_impl, "call_px"),
        .call_parseDeclaration = false, // CSS_impl.call_parseDeclaration is a NotImplemented stub
        .call_parseStylesheet = false, // CSS_impl.call_parseStylesheet is a NotImplemented stub
        .call_cqmin = @hasDecl(CSS_impl, "call_cqmin"),
        .call_parseValue = false, // CSS_impl.call_parseValue is a NotImplemented stub
        .call_registerProperty = @hasDecl(CSS_impl, "call_registerProperty"),
        .call_dvi = @hasDecl(CSS_impl, "call_dvi"),
        .call_pc = @hasDecl(CSS_impl, "call_pc"),
        .call_dppx = @hasDecl(CSS_impl, "call_dppx"),
        .call_cqi = @hasDecl(CSS_impl, "call_cqi"),
        .call_ms = @hasDecl(CSS_impl, "call_ms"),
        .call_dvmin = @hasDecl(CSS_impl, "call_dvmin"),
        .call_parseValueList = false, // CSS_impl.call_parseValueList is a NotImplemented stub
        .call_vh = @hasDecl(CSS_impl, "call_vh"),
        .call_lvi = @hasDecl(CSS_impl, "call_lvi"),
    };

    pub const State = struct {};

    /// WebIDL `double` and `float` (not `unrestricted`): the values NaN and
    /// the infinities throw a TypeError for (bit i = argument i; an attribute
    /// setter's value is bit 0).
    pub const restricted_floats = .{
        .{ "call_ric", 0b1 },
        .{ "call_lvmin", 0b1 },
        .{ "call_cqmax", 0b1 },
        .{ "call_svmin", 0b1 },
        .{ "call_s", 0b1 },
        .{ "call_ch", 0b1 },
        .{ "call_rcap", 0b1 },
        .{ "call_vi", 0b1 },
        .{ "call_lh", 0b1 },
        .{ "call_cqh", 0b1 },
        .{ "call_cm", 0b1 },
        .{ "call_Hz", 0b1 },
        .{ "call_svb", 0b1 },
        .{ "call_svh", 0b1 },
        .{ "call_in", 0b1 },
        .{ "call_vmax", 0b1 },
        .{ "call_deg", 0b1 },
        .{ "call_dvb", 0b1 },
        .{ "call_lvw", 0b1 },
        .{ "call_cqb", 0b1 },
        .{ "call_pt", 0b1 },
        .{ "call_kHz", 0b1 },
        .{ "call_fr", 0b1 },
        .{ "call_ex", 0b1 },
        .{ "call_Q", 0b1 },
        .{ "call_dpcm", 0b1 },
        .{ "call_rch", 0b1 },
        .{ "call_rex", 0b1 },
        .{ "call_rad", 0b1 },
        .{ "call_mm", 0b1 },
        .{ "call_svmax", 0b1 },
        .{ "call_cqw", 0b1 },
        .{ "call_percent", 0b1 },
        .{ "call_em", 0b1 },
        .{ "call_grad", 0b1 },
        .{ "call_vmin", 0b1 },
        .{ "call_dvh", 0b1 },
        .{ "call_svw", 0b1 },
        .{ "call_vb", 0b1 },
        .{ "call_lvh", 0b1 },
        .{ "call_rem", 0b1 },
        .{ "call_lvb", 0b1 },
        .{ "call_svi", 0b1 },
        .{ "call_vw", 0b1 },
        .{ "call_cap", 0b1 },
        .{ "call_dvw", 0b1 },
        .{ "call_dvmax", 0b1 },
        .{ "call_dpi", 0b1 },
        .{ "call_number", 0b1 },
        .{ "call_lvmax", 0b1 },
        .{ "call_ic", 0b1 },
        .{ "call_rlh", 0b1 },
        .{ "call_turn", 0b1 },
        .{ "call_px", 0b1 },
        .{ "call_cqmin", 0b1 },
        .{ "call_dvi", 0b1 },
        .{ "call_pc", 0b1 },
        .{ "call_dppx", 0b1 },
        .{ "call_cqi", 0b1 },
        .{ "call_ms", 0b1 },
        .{ "call_dvmin", 0b1 },
        .{ "call_vh", 0b1 },
        .{ "call_lvi", 0b1 },
    };

    pub fn call_parseDeclarationList(ctx: runtime.Context, css: typedefs.CSSStringSource, options: webidl.Opt(dictionaries.CSSParserOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_parseDeclarationList) @compileError("CSS_impl declares no call_parseDeclarationList: CSS.parseDeclarationList is not implemented");
        return try CSS_impl.call_parseDeclarationList(ctx, css, options);
    }

    pub fn call_parseCommaValueList(ctx: runtime.Context, css: runtime.DOMString) anyerror!runtime.JSValue {
        if (comptime !implemented.call_parseCommaValueList) @compileError("CSS_impl declares no call_parseCommaValueList: CSS.parseCommaValueList is not implemented");
        return try CSS_impl.call_parseCommaValueList(ctx, css);
    }

    pub fn call_ric(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_ric) @compileError("CSS_impl declares no call_ric: CSS.ric is not implemented");
        return try CSS_impl.call_ric(ctx, value);
    }

    pub fn call_lvmin(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_lvmin) @compileError("CSS_impl declares no call_lvmin: CSS.lvmin is not implemented");
        return try CSS_impl.call_lvmin(ctx, value);
    }

    pub fn call_cqmax(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_cqmax) @compileError("CSS_impl declares no call_cqmax: CSS.cqmax is not implemented");
        return try CSS_impl.call_cqmax(ctx, value);
    }

    pub fn call_svmin(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_svmin) @compileError("CSS_impl declares no call_svmin: CSS.svmin is not implemented");
        return try CSS_impl.call_svmin(ctx, value);
    }

    pub fn call_s(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_s) @compileError("CSS_impl declares no call_s: CSS.s is not implemented");
        return try CSS_impl.call_s(ctx, value);
    }

    pub fn call_ch(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_ch) @compileError("CSS_impl declares no call_ch: CSS.ch is not implemented");
        return try CSS_impl.call_ch(ctx, value);
    }

    pub fn call_rcap(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_rcap) @compileError("CSS_impl declares no call_rcap: CSS.rcap is not implemented");
        return try CSS_impl.call_rcap(ctx, value);
    }

    pub fn call_vi(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_vi) @compileError("CSS_impl declares no call_vi: CSS.vi is not implemented");
        return try CSS_impl.call_vi(ctx, value);
    }

    pub fn call_supports(ctx: runtime.Context, property: runtime.DOMString, value: runtime.DOMString) anyerror!bool {
        if (comptime !implemented.call_supports) @compileError("CSS_impl declares no call_supports: CSS.supports is not implemented");
        return try CSS_impl.call_supports(ctx, property, value);
    }

    pub fn call_supports__1(ctx: runtime.Context, conditionText: runtime.DOMString) anyerror!bool {
        if (comptime @hasDecl(CSS_impl, "call_supports__1")) {
            return try CSS_impl.call_supports__1(ctx, conditionText);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_lh(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_lh) @compileError("CSS_impl declares no call_lh: CSS.lh is not implemented");
        return try CSS_impl.call_lh(ctx, value);
    }

    pub fn call_cqh(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_cqh) @compileError("CSS_impl declares no call_cqh: CSS.cqh is not implemented");
        return try CSS_impl.call_cqh(ctx, value);
    }

    pub fn call_cm(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_cm) @compileError("CSS_impl declares no call_cm: CSS.cm is not implemented");
        return try CSS_impl.call_cm(ctx, value);
    }

    pub fn call_Hz(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_Hz) @compileError("CSS_impl declares no call_Hz: CSS.Hz is not implemented");
        return try CSS_impl.call_Hz(ctx, value);
    }

    pub fn call_escape(ctx: runtime.Context, ident: runtime.DOMString) anyerror!runtime.DOMString {
        if (comptime !implemented.call_escape) @compileError("CSS_impl declares no call_escape: CSS.escape is not implemented");
        return try CSS_impl.call_escape(ctx, ident);
    }

    pub fn call_svb(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_svb) @compileError("CSS_impl declares no call_svb: CSS.svb is not implemented");
        return try CSS_impl.call_svb(ctx, value);
    }

    pub fn call_svh(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_svh) @compileError("CSS_impl declares no call_svh: CSS.svh is not implemented");
        return try CSS_impl.call_svh(ctx, value);
    }

    pub fn call_in(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_in) @compileError("CSS_impl declares no call_in: CSS.in is not implemented");
        return try CSS_impl.call_in(ctx, value);
    }

    pub fn call_vmax(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_vmax) @compileError("CSS_impl declares no call_vmax: CSS.vmax is not implemented");
        return try CSS_impl.call_vmax(ctx, value);
    }

    pub fn call_deg(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_deg) @compileError("CSS_impl declares no call_deg: CSS.deg is not implemented");
        return try CSS_impl.call_deg(ctx, value);
    }

    pub fn call_dvb(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_dvb) @compileError("CSS_impl declares no call_dvb: CSS.dvb is not implemented");
        return try CSS_impl.call_dvb(ctx, value);
    }

    pub fn call_lvw(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_lvw) @compileError("CSS_impl declares no call_lvw: CSS.lvw is not implemented");
        return try CSS_impl.call_lvw(ctx, value);
    }

    pub fn call_cqb(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_cqb) @compileError("CSS_impl declares no call_cqb: CSS.cqb is not implemented");
        return try CSS_impl.call_cqb(ctx, value);
    }

    pub fn call_pt(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_pt) @compileError("CSS_impl declares no call_pt: CSS.pt is not implemented");
        return try CSS_impl.call_pt(ctx, value);
    }

    pub fn call_kHz(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_kHz) @compileError("CSS_impl declares no call_kHz: CSS.kHz is not implemented");
        return try CSS_impl.call_kHz(ctx, value);
    }

    pub fn call_fr(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_fr) @compileError("CSS_impl declares no call_fr: CSS.fr is not implemented");
        return try CSS_impl.call_fr(ctx, value);
    }

    pub fn call_ex(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_ex) @compileError("CSS_impl declares no call_ex: CSS.ex is not implemented");
        return try CSS_impl.call_ex(ctx, value);
    }

    pub fn call_Q(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_Q) @compileError("CSS_impl declares no call_Q: CSS.Q is not implemented");
        return try CSS_impl.call_Q(ctx, value);
    }

    pub fn call_dpcm(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_dpcm) @compileError("CSS_impl declares no call_dpcm: CSS.dpcm is not implemented");
        return try CSS_impl.call_dpcm(ctx, value);
    }

    pub fn call_rch(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_rch) @compileError("CSS_impl declares no call_rch: CSS.rch is not implemented");
        return try CSS_impl.call_rch(ctx, value);
    }

    pub fn call_rex(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_rex) @compileError("CSS_impl declares no call_rex: CSS.rex is not implemented");
        return try CSS_impl.call_rex(ctx, value);
    }

    pub fn call_parseRuleList(ctx: runtime.Context, css: typedefs.CSSStringSource, options: webidl.Opt(dictionaries.CSSParserOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_parseRuleList) @compileError("CSS_impl declares no call_parseRuleList: CSS.parseRuleList is not implemented");
        return try CSS_impl.call_parseRuleList(ctx, css, options);
    }

    pub fn call_rad(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_rad) @compileError("CSS_impl declares no call_rad: CSS.rad is not implemented");
        return try CSS_impl.call_rad(ctx, value);
    }

    pub fn call_mm(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_mm) @compileError("CSS_impl declares no call_mm: CSS.mm is not implemented");
        return try CSS_impl.call_mm(ctx, value);
    }

    pub fn call_svmax(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_svmax) @compileError("CSS_impl declares no call_svmax: CSS.svmax is not implemented");
        return try CSS_impl.call_svmax(ctx, value);
    }

    pub fn call_cqw(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_cqw) @compileError("CSS_impl declares no call_cqw: CSS.cqw is not implemented");
        return try CSS_impl.call_cqw(ctx, value);
    }

    pub fn call_percent(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_percent) @compileError("CSS_impl declares no call_percent: CSS.percent is not implemented");
        return try CSS_impl.call_percent(ctx, value);
    }

    pub fn call_em(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_em) @compileError("CSS_impl declares no call_em: CSS.em is not implemented");
        return try CSS_impl.call_em(ctx, value);
    }

    pub fn call_grad(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_grad) @compileError("CSS_impl declares no call_grad: CSS.grad is not implemented");
        return try CSS_impl.call_grad(ctx, value);
    }

    pub fn call_vmin(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_vmin) @compileError("CSS_impl declares no call_vmin: CSS.vmin is not implemented");
        return try CSS_impl.call_vmin(ctx, value);
    }

    pub fn call_dvh(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_dvh) @compileError("CSS_impl declares no call_dvh: CSS.dvh is not implemented");
        return try CSS_impl.call_dvh(ctx, value);
    }

    pub fn call_svw(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_svw) @compileError("CSS_impl declares no call_svw: CSS.svw is not implemented");
        return try CSS_impl.call_svw(ctx, value);
    }

    pub fn call_vb(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_vb) @compileError("CSS_impl declares no call_vb: CSS.vb is not implemented");
        return try CSS_impl.call_vb(ctx, value);
    }

    pub fn call_lvh(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_lvh) @compileError("CSS_impl declares no call_lvh: CSS.lvh is not implemented");
        return try CSS_impl.call_lvh(ctx, value);
    }

    pub fn call_rem(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_rem) @compileError("CSS_impl declares no call_rem: CSS.rem is not implemented");
        return try CSS_impl.call_rem(ctx, value);
    }

    pub fn call_lvb(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_lvb) @compileError("CSS_impl declares no call_lvb: CSS.lvb is not implemented");
        return try CSS_impl.call_lvb(ctx, value);
    }

    pub fn call_svi(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_svi) @compileError("CSS_impl declares no call_svi: CSS.svi is not implemented");
        return try CSS_impl.call_svi(ctx, value);
    }

    pub fn call_vw(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_vw) @compileError("CSS_impl declares no call_vw: CSS.vw is not implemented");
        return try CSS_impl.call_vw(ctx, value);
    }

    pub fn call_parseRule(ctx: runtime.Context, css: typedefs.CSSStringSource, options: webidl.Opt(dictionaries.CSSParserOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_parseRule) @compileError("CSS_impl declares no call_parseRule: CSS.parseRule is not implemented");
        return try CSS_impl.call_parseRule(ctx, css, options);
    }

    pub fn call_cap(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_cap) @compileError("CSS_impl declares no call_cap: CSS.cap is not implemented");
        return try CSS_impl.call_cap(ctx, value);
    }

    pub fn call_dvw(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_dvw) @compileError("CSS_impl declares no call_dvw: CSS.dvw is not implemented");
        return try CSS_impl.call_dvw(ctx, value);
    }

    pub fn call_dvmax(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_dvmax) @compileError("CSS_impl declares no call_dvmax: CSS.dvmax is not implemented");
        return try CSS_impl.call_dvmax(ctx, value);
    }

    pub fn call_dpi(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_dpi) @compileError("CSS_impl declares no call_dpi: CSS.dpi is not implemented");
        return try CSS_impl.call_dpi(ctx, value);
    }

    pub fn call_number(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_number) @compileError("CSS_impl declares no call_number: CSS.number is not implemented");
        return try CSS_impl.call_number(ctx, value);
    }

    pub fn call_lvmax(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_lvmax) @compileError("CSS_impl declares no call_lvmax: CSS.lvmax is not implemented");
        return try CSS_impl.call_lvmax(ctx, value);
    }

    pub fn call_ic(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_ic) @compileError("CSS_impl declares no call_ic: CSS.ic is not implemented");
        return try CSS_impl.call_ic(ctx, value);
    }

    pub fn call_rlh(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_rlh) @compileError("CSS_impl declares no call_rlh: CSS.rlh is not implemented");
        return try CSS_impl.call_rlh(ctx, value);
    }

    pub fn call_turn(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_turn) @compileError("CSS_impl declares no call_turn: CSS.turn is not implemented");
        return try CSS_impl.call_turn(ctx, value);
    }

    pub fn call_px(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_px) @compileError("CSS_impl declares no call_px: CSS.px is not implemented");
        return try CSS_impl.call_px(ctx, value);
    }

    pub fn call_parseDeclaration(ctx: runtime.Context, css: runtime.DOMString, options: webidl.Opt(dictionaries.CSSParserOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_parseDeclaration) @compileError("CSS_impl declares no call_parseDeclaration: CSS.parseDeclaration is not implemented");
        return try CSS_impl.call_parseDeclaration(ctx, css, options);
    }

    pub fn call_parseStylesheet(ctx: runtime.Context, css: typedefs.CSSStringSource, options: webidl.Opt(dictionaries.CSSParserOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_parseStylesheet) @compileError("CSS_impl declares no call_parseStylesheet: CSS.parseStylesheet is not implemented");
        return try CSS_impl.call_parseStylesheet(ctx, css, options);
    }

    pub fn call_cqmin(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_cqmin) @compileError("CSS_impl declares no call_cqmin: CSS.cqmin is not implemented");
        return try CSS_impl.call_cqmin(ctx, value);
    }

    pub fn call_parseValue(ctx: runtime.Context, css: runtime.DOMString) anyerror!typedefs.CSSToken {
        if (comptime !implemented.call_parseValue) @compileError("CSS_impl declares no call_parseValue: CSS.parseValue is not implemented");
        return try CSS_impl.call_parseValue(ctx, css);
    }

    pub fn call_registerProperty(ctx: runtime.Context, definition: dictionaries.PropertyDefinition) anyerror!void {
        if (comptime !implemented.call_registerProperty) @compileError("CSS_impl declares no call_registerProperty: CSS.registerProperty is not implemented");
        return try CSS_impl.call_registerProperty(ctx, definition);
    }

    pub fn call_dvi(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_dvi) @compileError("CSS_impl declares no call_dvi: CSS.dvi is not implemented");
        return try CSS_impl.call_dvi(ctx, value);
    }

    pub fn call_pc(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_pc) @compileError("CSS_impl declares no call_pc: CSS.pc is not implemented");
        return try CSS_impl.call_pc(ctx, value);
    }

    pub fn call_dppx(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_dppx) @compileError("CSS_impl declares no call_dppx: CSS.dppx is not implemented");
        return try CSS_impl.call_dppx(ctx, value);
    }

    pub fn call_cqi(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_cqi) @compileError("CSS_impl declares no call_cqi: CSS.cqi is not implemented");
        return try CSS_impl.call_cqi(ctx, value);
    }

    pub fn call_ms(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_ms) @compileError("CSS_impl declares no call_ms: CSS.ms is not implemented");
        return try CSS_impl.call_ms(ctx, value);
    }

    pub fn call_dvmin(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_dvmin) @compileError("CSS_impl declares no call_dvmin: CSS.dvmin is not implemented");
        return try CSS_impl.call_dvmin(ctx, value);
    }

    pub fn call_parseValueList(ctx: runtime.Context, css: runtime.DOMString) anyerror!runtime.JSValue {
        if (comptime !implemented.call_parseValueList) @compileError("CSS_impl declares no call_parseValueList: CSS.parseValueList is not implemented");
        return try CSS_impl.call_parseValueList(ctx, css);
    }

    pub fn call_vh(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_vh) @compileError("CSS_impl declares no call_vh: CSS.vh is not implemented");
        return try CSS_impl.call_vh(ctx, value);
    }

    pub fn call_lvi(ctx: runtime.Context, value: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_lvi) @compileError("CSS_impl declares no call_lvi: CSS.lvi is not implemented");
        return try CSS_impl.call_lvi(ctx, value);
    }

    /// WebIDL overload sets: every overload of each overloaded operation,
    /// in IDL order, for the overload resolution algorithm
    /// (webidl.overload_resolution). The binding is installed for the first
    /// overload and forwards to the one the arguments select.
    pub const overloads = .{
        .{ "supports", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_supports", .args = &.{ .{ .kinds = &.{.string} }, .{ .kinds = &.{.string} } } },
            .{ .function = "call_supports__1", .implemented = @hasDecl(CSS_impl, "call_supports__1"), .args = &.{.{ .kinds = &.{.string} }} },
        } },
    };

    pub fn get_animationWorklet(ctx: runtime.Context) anyerror!*runtime.Instance {
        if (comptime @hasDecl(CSS_impl, "get_animationWorklet")) {
            return try CSS_impl.get_animationWorklet(ctx);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn get_highlights(ctx: runtime.Context) anyerror!*runtime.Instance {
        if (comptime @hasDecl(CSS_impl, "get_highlights")) {
            return try CSS_impl.get_highlights(ctx);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn get_elementSources(ctx: runtime.Context) anyerror!runtime.JSValue {
        if (comptime @hasDecl(CSS_impl, "get_elementSources")) {
            return try CSS_impl.get_elementSources(ctx);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn get_layoutWorklet(ctx: runtime.Context) anyerror!*runtime.Instance {
        if (comptime @hasDecl(CSS_impl, "get_layoutWorklet")) {
            return try CSS_impl.get_layoutWorklet(ctx);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn get_paintWorklet(ctx: runtime.Context) anyerror!*runtime.Instance {
        if (comptime @hasDecl(CSS_impl, "get_paintWorklet")) {
            return try CSS_impl.get_paintWorklet(ctx);
        } else {
            return error.NotImplemented;
        }
    }
};
