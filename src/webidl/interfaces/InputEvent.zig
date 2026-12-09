//! Generated from: uievents.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const InputEventImpl = @import("impls").InputEvent;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const UIEvent = @import("interfaces").UIEvent;
const Window = @import("interfaces").Window;
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const USVString = @import("typedefs").USVString;
const UIEventInit = @import("dictionaries").UIEventInit;
const InputEventInit = @import("dictionaries").InputEventInit;
const EventTarget = @import("interfaces").EventTarget;
const InputDeviceCapabilities = @import("interfaces").InputDeviceCapabilities;
const EventInit = @import("dictionaries").EventInit;
const DataTransfer = @import("interfaces").DataTransfer;
const DOMString = @import("typedefs").DOMString;
const StaticRange = @import("interfaces").StaticRange;

pub const InputEvent = struct {
    pub const Meta = struct {
        pub const name = "InputEvent";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = UIEvent.State;
        pub const ParentInterface = UIEvent;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("InputEvent", implemented, .{
            .{ "data", "get_data", null },
            .{ "isComposing", "get_isComposing", null },
            .{ "inputType", "get_inputType", null },
            .{ "dataTransfer", "get_dataTransfer", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getTargetRanges", "call_getTargetRanges", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getTargetRanges",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "composedPath",
            "stopPropagation",
            "stopImmediatePropagation",
            "preventDefault",
            "initEvent",
            "initUIEvent",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("InputEvent", implemented, .{
            .{ "data", "get_data", null },
            .{ "isComposing", "get_isComposing", null },
            .{ "inputType", "get_inputType", null },
            .{ "dataTransfer", "get_dataTransfer", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("InputEvent", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*InputEventImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_data = if (implemented.get_data) &get_data else null,
        .get_dataTransfer = if (implemented.get_dataTransfer) &get_dataTransfer else null,
        .get_inputType = if (implemented.get_inputType) &get_inputType else null,
        .get_isComposing = if (implemented.get_isComposing) &get_isComposing else null,

        .call_getTargetRanges = if (implemented.call_getTargetRanges) &call_getTargetRanges else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("InputEvent has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(InputEventImpl, "init") and @hasDecl(InputEventImpl, "initOwn")) @compileError("InputEventImpl defines both init and initOwn");
        if (comptime @hasDecl(InputEventImpl, "init")) return InputEventImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(InputEventImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try InputEventImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(InputEventImpl, "init")) return false;
        if (comptime @hasDecl(InputEventImpl, "construction_args")) {
            inline for (InputEventImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(InputEventImpl, "deinit") and @hasDecl(InputEventImpl, "deinitOwn")) @compileError("InputEventImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(InputEventImpl, "deinit")) return InputEventImpl.deinit(instance);
        if (comptime @hasDecl(InputEventImpl, "deinitOwn")) InputEventImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "InputEvent")) {
            if (comptime @hasDecl(impls.InputEvent, "installHooks")) impls.InputEvent.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, @"type": runtime.DOMString, eventInitDict: webidl.Opt(InputEventInit)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("InputEventImpl declares no call_constructor: InputEvent's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(InputEventImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try InputEventImpl.call_constructor(instance, @"type", eventInitDict);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try InputEventImpl.call_constructor(ctx, @"type", eventInitDict);
        }
    }

    pub fn get_data(instance: *runtime.Instance) anyerror!?runtime.USVString {
        if (comptime !implemented.get_data) @compileError("InputEventImpl declares no get_data: InputEvent.data is not implemented");
        return try InputEventImpl.get_data(instance);
    }

    pub fn get_isComposing(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_isComposing) @compileError("InputEventImpl declares no get_isComposing: InputEvent.isComposing is not implemented");
        return try InputEventImpl.get_isComposing(instance);
    }

    pub fn get_inputType(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_inputType) @compileError("InputEventImpl declares no get_inputType: InputEvent.inputType is not implemented");
        return try InputEventImpl.get_inputType(instance);
    }

    pub fn get_dataTransfer(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_dataTransfer) @compileError("InputEventImpl declares no get_dataTransfer: InputEvent.dataTransfer is not implemented");
        return try InputEventImpl.get_dataTransfer(instance);
    }

    pub fn call_getTargetRanges(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getTargetRanges) @compileError("InputEventImpl declares no call_getTargetRanges: InputEvent.getTargetRanges is not implemented");
        return try InputEventImpl.call_getTargetRanges(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_data = @hasDecl(InputEventImpl, "get_data"),
        .get_isComposing = @hasDecl(InputEventImpl, "get_isComposing"),
        .get_inputType = @hasDecl(InputEventImpl, "get_inputType"),
        .get_dataTransfer = @hasDecl(InputEventImpl, "get_dataTransfer"),
        .call_getTargetRanges = @hasDecl(InputEventImpl, "call_getTargetRanges"),
        .call_constructor = @hasDecl(InputEventImpl, "call_constructor"),
    };
};
