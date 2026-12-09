//! Generated from: webvtt.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const VTTCueImpl = @import("impls").VTTCue;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const TextTrackCue = @import("interfaces").TextTrackCue;
const VTTRegion = @import("interfaces").VTTRegion;
const DocumentFragment = @import("interfaces").DocumentFragment;
const PositionAlignSetting = @import("enums").PositionAlignSetting;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const EventHandler = @import("typedefs").EventHandler;
const LineAlignSetting = @import("enums").LineAlignSetting;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const AlignSetting = @import("enums").AlignSetting;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const TextTrack = @import("interfaces").TextTrack;
const EventListener = @import("interfaces").EventListener;
const DirectionSetting = @import("enums").DirectionSetting;
const LineAndPositionSetting = @import("typedefs").LineAndPositionSetting;
const DOMString = @import("typedefs").DOMString;

pub const VTTCue = struct {
    pub const Meta = struct {
        pub const name = "VTTCue";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = TextTrackCue.State;
        pub const ParentInterface = TextTrackCue;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("VTTCue", implemented, .{
            .{ "region", "get_region", "set_region" },
            .{ "vertical", "get_vertical", "set_vertical" },
            .{ "snapToLines", "get_snapToLines", "set_snapToLines" },
            .{ "line", "get_line", "set_line" },
            .{ "lineAlign", "get_lineAlign", "set_lineAlign" },
            .{ "position", "get_position", "set_position" },
            .{ "positionAlign", "get_positionAlign", "set_positionAlign" },
            .{ "size", "get_size", "set_size" },
            .{ "align", "get_align", "set_align" },
            .{ "text", "get_text", "set_text" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getCueAsHTML", "call_getCueAsHTML", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getCueAsHTML",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("VTTCue", implemented, .{
            .{ "region", "get_region", "set_region" },
            .{ "vertical", "get_vertical", "set_vertical" },
            .{ "snapToLines", "get_snapToLines", "set_snapToLines" },
            .{ "line", "get_line", "set_line" },
            .{ "lineAlign", "get_lineAlign", "set_lineAlign" },
            .{ "position", "get_position", "set_position" },
            .{ "positionAlign", "get_positionAlign", "set_positionAlign" },
            .{ "size", "get_size", "set_size" },
            .{ "align", "get_align", "set_align" },
            .{ "text", "get_text", "set_text" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("VTTCue", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*VTTCueImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_align = if (implemented.get_align) &get_align else null,
        .get_line = if (implemented.get_line) &get_line else null,
        .get_lineAlign = if (implemented.get_lineAlign) &get_lineAlign else null,
        .get_position = if (implemented.get_position) &get_position else null,
        .get_positionAlign = if (implemented.get_positionAlign) &get_positionAlign else null,
        .get_region = if (implemented.get_region) &get_region else null,
        .get_size = if (implemented.get_size) &get_size else null,
        .get_snapToLines = if (implemented.get_snapToLines) &get_snapToLines else null,
        .get_text = if (implemented.get_text) &get_text else null,
        .get_vertical = if (implemented.get_vertical) &get_vertical else null,

        .set_align = if (implemented.set_align) &set_align else null,
        .set_line = if (implemented.set_line) &set_line else null,
        .set_lineAlign = if (implemented.set_lineAlign) &set_lineAlign else null,
        .set_position = if (implemented.set_position) &set_position else null,
        .set_positionAlign = if (implemented.set_positionAlign) &set_positionAlign else null,
        .set_region = if (implemented.set_region) &set_region else null,
        .set_size = if (implemented.set_size) &set_size else null,
        .set_snapToLines = if (implemented.set_snapToLines) &set_snapToLines else null,
        .set_text = if (implemented.set_text) &set_text else null,
        .set_vertical = if (implemented.set_vertical) &set_vertical else null,

        .call_getCueAsHTML = if (implemented.call_getCueAsHTML) &call_getCueAsHTML else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("VTTCue has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(VTTCueImpl, "init") and @hasDecl(VTTCueImpl, "initOwn")) @compileError("VTTCueImpl defines both init and initOwn");
        if (comptime @hasDecl(VTTCueImpl, "init")) return VTTCueImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(VTTCueImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try VTTCueImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(VTTCueImpl, "init")) return false;
        if (comptime @hasDecl(VTTCueImpl, "construction_args")) {
            inline for (VTTCueImpl.construction_args) |arg| {
                if (comptime std.mem.eql(u8, arg, name)) return true;
            }
        }
        return Meta.ParentInterface.takesConstructionArg(name);
    }

    /// The vtable's destructor: the destruction chain.
    pub fn deinit(instance: *runtime.Instance) void {
        deinitChain(instance);
    }

    /// The destruction chain: the impl's own part (`deinitOwn`), then the
    /// parent interface's - construction in reverse. An impl that still
    /// defines `deinit` chains by hand.
    pub inline fn deinitChain(instance: *runtime.Instance) void {
        if (comptime @hasDecl(VTTCueImpl, "deinit") and @hasDecl(VTTCueImpl, "deinitOwn")) @compileError("VTTCueImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(VTTCueImpl, "deinit")) return VTTCueImpl.deinit(instance);
        if (comptime @hasDecl(VTTCueImpl, "deinitOwn")) VTTCueImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "VTTCue")) {
            if (comptime @hasDecl(impls.VTTCue, "installHooks")) impls.VTTCue.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 3;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, startTime: f64, endTime: f64, text: runtime.DOMString) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("VTTCueImpl declares no call_constructor: VTTCue's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(VTTCueImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try VTTCueImpl.call_constructor(instance, startTime, endTime, text);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try VTTCueImpl.call_constructor(ctx, startTime, endTime, text);
        }
    }

    /// WebIDL `double` and `float` constructor arguments (not `unrestricted`):
    /// NaN and the infinities throw a TypeError for (ConstructorArgs variant -
    /// "" for a sole constructor -, bit i = argument i).
    pub const constructor_restricted_floats = .{
        .{ "", 0b1 },
    };

    pub fn get_region(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_region) @compileError("VTTCueImpl declares no get_region: VTTCue.region is not implemented");
        return try VTTCueImpl.get_region(instance);
    }

    pub fn set_region(instance: *runtime.Instance, value: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.set_region) @compileError("VTTCueImpl declares no set_region: VTTCue.region is not implemented");
        try VTTCueImpl.set_region(instance, value);
    }

    pub fn get_vertical(instance: *runtime.Instance) anyerror!DirectionSetting {
        if (comptime !implemented.get_vertical) @compileError("VTTCueImpl declares no get_vertical: VTTCue.vertical is not implemented");
        return try VTTCueImpl.get_vertical(instance);
    }

    pub fn set_vertical(instance: *runtime.Instance, value: DirectionSetting) anyerror!void {
        if (comptime !implemented.set_vertical) @compileError("VTTCueImpl declares no set_vertical: VTTCue.vertical is not implemented");
        try VTTCueImpl.set_vertical(instance, value);
    }

    pub fn get_snapToLines(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_snapToLines) @compileError("VTTCueImpl declares no get_snapToLines: VTTCue.snapToLines is not implemented");
        return try VTTCueImpl.get_snapToLines(instance);
    }

    pub fn set_snapToLines(instance: *runtime.Instance, value: bool) anyerror!void {
        if (comptime !implemented.set_snapToLines) @compileError("VTTCueImpl declares no set_snapToLines: VTTCue.snapToLines is not implemented");
        try VTTCueImpl.set_snapToLines(instance, value);
    }

    pub fn get_line(instance: *runtime.Instance) anyerror!LineAndPositionSetting {
        if (comptime !implemented.get_line) @compileError("VTTCueImpl declares no get_line: VTTCue.line is not implemented");
        return try VTTCueImpl.get_line(instance);
    }

    pub fn set_line(instance: *runtime.Instance, value: LineAndPositionSetting) anyerror!void {
        if (comptime !implemented.set_line) @compileError("VTTCueImpl declares no set_line: VTTCue.line is not implemented");
        try VTTCueImpl.set_line(instance, value);
    }

    pub fn get_lineAlign(instance: *runtime.Instance) anyerror!LineAlignSetting {
        if (comptime !implemented.get_lineAlign) @compileError("VTTCueImpl declares no get_lineAlign: VTTCue.lineAlign is not implemented");
        return try VTTCueImpl.get_lineAlign(instance);
    }

    pub fn set_lineAlign(instance: *runtime.Instance, value: LineAlignSetting) anyerror!void {
        if (comptime !implemented.set_lineAlign) @compileError("VTTCueImpl declares no set_lineAlign: VTTCue.lineAlign is not implemented");
        try VTTCueImpl.set_lineAlign(instance, value);
    }

    pub fn get_position(instance: *runtime.Instance) anyerror!LineAndPositionSetting {
        if (comptime !implemented.get_position) @compileError("VTTCueImpl declares no get_position: VTTCue.position is not implemented");
        return try VTTCueImpl.get_position(instance);
    }

    pub fn set_position(instance: *runtime.Instance, value: LineAndPositionSetting) anyerror!void {
        if (comptime !implemented.set_position) @compileError("VTTCueImpl declares no set_position: VTTCue.position is not implemented");
        try VTTCueImpl.set_position(instance, value);
    }

    pub fn get_positionAlign(instance: *runtime.Instance) anyerror!PositionAlignSetting {
        if (comptime !implemented.get_positionAlign) @compileError("VTTCueImpl declares no get_positionAlign: VTTCue.positionAlign is not implemented");
        return try VTTCueImpl.get_positionAlign(instance);
    }

    pub fn set_positionAlign(instance: *runtime.Instance, value: PositionAlignSetting) anyerror!void {
        if (comptime !implemented.set_positionAlign) @compileError("VTTCueImpl declares no set_positionAlign: VTTCue.positionAlign is not implemented");
        try VTTCueImpl.set_positionAlign(instance, value);
    }

    pub fn get_size(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_size) @compileError("VTTCueImpl declares no get_size: VTTCue.size is not implemented");
        return try VTTCueImpl.get_size(instance);
    }

    pub fn set_size(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_size) @compileError("VTTCueImpl declares no set_size: VTTCue.size is not implemented");
        try VTTCueImpl.set_size(instance, value);
    }

    pub fn get_align(instance: *runtime.Instance) anyerror!AlignSetting {
        if (comptime !implemented.get_align) @compileError("VTTCueImpl declares no get_align: VTTCue.align is not implemented");
        return try VTTCueImpl.get_align(instance);
    }

    pub fn set_align(instance: *runtime.Instance, value: AlignSetting) anyerror!void {
        if (comptime !implemented.set_align) @compileError("VTTCueImpl declares no set_align: VTTCue.align is not implemented");
        try VTTCueImpl.set_align(instance, value);
    }

    pub fn get_text(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_text) @compileError("VTTCueImpl declares no get_text: VTTCue.text is not implemented");
        return try VTTCueImpl.get_text(instance);
    }

    pub fn set_text(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_text) @compileError("VTTCueImpl declares no set_text: VTTCue.text is not implemented");
        try VTTCueImpl.set_text(instance, value);
    }

    pub fn call_getCueAsHTML(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_getCueAsHTML) @compileError("VTTCueImpl declares no call_getCueAsHTML: VTTCue.getCueAsHTML is not implemented");
        return try VTTCueImpl.call_getCueAsHTML(instance);
    }

    /// WebIDL `double` and `float` (not `unrestricted`): the values NaN and
    /// the infinities throw a TypeError for (bit i = argument i; an attribute
    /// setter's value is bit 0).
    pub const restricted_floats = .{
        .{ "set_size", 0b1 },
    };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "set_region", 0, "VTTRegion" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_region = @hasDecl(VTTCueImpl, "get_region"),
        .set_region = @hasDecl(VTTCueImpl, "set_region"),
        .get_vertical = @hasDecl(VTTCueImpl, "get_vertical"),
        .set_vertical = @hasDecl(VTTCueImpl, "set_vertical"),
        .get_snapToLines = @hasDecl(VTTCueImpl, "get_snapToLines"),
        .set_snapToLines = @hasDecl(VTTCueImpl, "set_snapToLines"),
        .get_line = @hasDecl(VTTCueImpl, "get_line"),
        .set_line = @hasDecl(VTTCueImpl, "set_line"),
        .get_lineAlign = @hasDecl(VTTCueImpl, "get_lineAlign"),
        .set_lineAlign = @hasDecl(VTTCueImpl, "set_lineAlign"),
        .get_position = @hasDecl(VTTCueImpl, "get_position"),
        .set_position = @hasDecl(VTTCueImpl, "set_position"),
        .get_positionAlign = @hasDecl(VTTCueImpl, "get_positionAlign"),
        .set_positionAlign = @hasDecl(VTTCueImpl, "set_positionAlign"),
        .get_size = @hasDecl(VTTCueImpl, "get_size"),
        .set_size = @hasDecl(VTTCueImpl, "set_size"),
        .get_align = @hasDecl(VTTCueImpl, "get_align"),
        .set_align = @hasDecl(VTTCueImpl, "set_align"),
        .get_text = @hasDecl(VTTCueImpl, "get_text"),
        .set_text = @hasDecl(VTTCueImpl, "set_text"),
        .call_getCueAsHTML = @hasDecl(VTTCueImpl, "call_getCueAsHTML"),
        .call_constructor = @hasDecl(VTTCueImpl, "call_constructor"),
    };
};
