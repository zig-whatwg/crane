//! Generated from: edit-context.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const TextUpdateEventImpl = @import("impls").TextUpdateEvent;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Event = @import("interfaces").Event;
const EventTarget = @import("interfaces").EventTarget;
const TextUpdateEventInit = @import("dictionaries").TextUpdateEventInit;
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const EventInit = @import("dictionaries").EventInit;
const DOMString = @import("typedefs").DOMString;

pub const TextUpdateEvent = struct {
    pub const Meta = struct {
        pub const name = "TextUpdateEvent";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = Event.State;
        pub const ParentInterface = Event;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("TextUpdateEvent", implemented, .{
            .{ "updateRangeStart", "get_updateRangeStart", null },
            .{ "updateRangeEnd", "get_updateRangeEnd", null },
            .{ "text", "get_text", null },
            .{ "selectionStart", "get_selectionStart", null },
            .{ "selectionEnd", "get_selectionEnd", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "composedPath",
            "stopPropagation",
            "stopImmediatePropagation",
            "preventDefault",
            "initEvent",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("TextUpdateEvent", implemented, .{
            .{ "updateRangeStart", "get_updateRangeStart", null },
            .{ "updateRangeEnd", "get_updateRangeEnd", null },
            .{ "text", "get_text", null },
            .{ "selectionStart", "get_selectionStart", null },
            .{ "selectionEnd", "get_selectionEnd", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("TextUpdateEvent", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*TextUpdateEventImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_selectionEnd = if (implemented.get_selectionEnd) &get_selectionEnd else null,
        .get_selectionStart = if (implemented.get_selectionStart) &get_selectionStart else null,
        .get_text = if (implemented.get_text) &get_text else null,
        .get_updateRangeEnd = if (implemented.get_updateRangeEnd) &get_updateRangeEnd else null,
        .get_updateRangeStart = if (implemented.get_updateRangeStart) &get_updateRangeStart else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("TextUpdateEvent has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(TextUpdateEventImpl, "init") and @hasDecl(TextUpdateEventImpl, "initOwn")) @compileError("TextUpdateEventImpl defines both init and initOwn");
        if (comptime @hasDecl(TextUpdateEventImpl, "init")) return TextUpdateEventImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(TextUpdateEventImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try TextUpdateEventImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(TextUpdateEventImpl, "init")) return false;
        if (comptime @hasDecl(TextUpdateEventImpl, "construction_args")) {
            inline for (TextUpdateEventImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(TextUpdateEventImpl, "deinit") and @hasDecl(TextUpdateEventImpl, "deinitOwn")) @compileError("TextUpdateEventImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(TextUpdateEventImpl, "deinit")) return TextUpdateEventImpl.deinit(instance);
        if (comptime @hasDecl(TextUpdateEventImpl, "deinitOwn")) TextUpdateEventImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "TextUpdateEvent")) {
            if (comptime @hasDecl(impls.TextUpdateEvent, "installHooks")) impls.TextUpdateEvent.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, @"type": runtime.DOMString, options: webidl.Opt(TextUpdateEventInit)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("TextUpdateEventImpl declares no call_constructor: TextUpdateEvent's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(TextUpdateEventImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try TextUpdateEventImpl.call_constructor(instance, @"type", options);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try TextUpdateEventImpl.call_constructor(ctx, @"type", options);
        }
    }

    pub fn get_updateRangeStart(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_updateRangeStart) @compileError("TextUpdateEventImpl declares no get_updateRangeStart: TextUpdateEvent.updateRangeStart is not implemented");
        return try TextUpdateEventImpl.get_updateRangeStart(instance);
    }

    pub fn get_updateRangeEnd(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_updateRangeEnd) @compileError("TextUpdateEventImpl declares no get_updateRangeEnd: TextUpdateEvent.updateRangeEnd is not implemented");
        return try TextUpdateEventImpl.get_updateRangeEnd(instance);
    }

    pub fn get_text(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_text) @compileError("TextUpdateEventImpl declares no get_text: TextUpdateEvent.text is not implemented");
        return try TextUpdateEventImpl.get_text(instance);
    }

    pub fn get_selectionStart(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_selectionStart) @compileError("TextUpdateEventImpl declares no get_selectionStart: TextUpdateEvent.selectionStart is not implemented");
        return try TextUpdateEventImpl.get_selectionStart(instance);
    }

    pub fn get_selectionEnd(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_selectionEnd) @compileError("TextUpdateEventImpl declares no get_selectionEnd: TextUpdateEvent.selectionEnd is not implemented");
        return try TextUpdateEventImpl.get_selectionEnd(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_updateRangeStart = false, // TextUpdateEventImpl.get_updateRangeStart is a NotImplemented stub
        .get_updateRangeEnd = false, // TextUpdateEventImpl.get_updateRangeEnd is a NotImplemented stub
        .get_text = false, // TextUpdateEventImpl.get_text is a NotImplemented stub
        .get_selectionStart = false, // TextUpdateEventImpl.get_selectionStart is a NotImplemented stub
        .get_selectionEnd = false, // TextUpdateEventImpl.get_selectionEnd is a NotImplemented stub
        .call_constructor = @hasDecl(TextUpdateEventImpl, "call_constructor"),
    };
};
