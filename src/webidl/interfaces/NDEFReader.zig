//! Generated from: web-nfc.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const NDEFReaderImpl = @import("impls").NDEFReader;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const NDEFWriteOptions = @import("dictionaries").NDEFWriteOptions;
const NDEFMessageSource = @import("typedefs").NDEFMessageSource;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const EventHandler = @import("typedefs").EventHandler;
const NDEFMakeReadOnlyOptions = @import("dictionaries").NDEFMakeReadOnlyOptions;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const DOMString = @import("typedefs").DOMString;
const NDEFScanOptions = @import("dictionaries").NDEFScanOptions;

pub const NDEFReader = struct {
    pub const Meta = struct {
        pub const name = "NDEFReader";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "SecureContext" },
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Globals with no interface object for this interface (golden rule 2:
        /// src/webidl/codegen/interface_object_removals.zig); "*" is every global.
        pub const no_interface_object_in = .{"*"};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("NDEFReader", implemented, .{
            .{ "onreading", "get_onreading", "set_onreading" },
            .{ "onreadingerror", "get_onreadingerror", "set_onreadingerror" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "scan", "call_scan", 0 },
            .{ "write", "call_write", 1 },
            .{ "makeReadOnly", "call_makeReadOnly", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "scan",
            "write",
            "makeReadOnly",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("NDEFReader", implemented, .{
            .{ "onreading", "get_onreading", "set_onreading" },
            .{ "onreadingerror", "get_onreadingerror", "set_onreadingerror" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("NDEFReader", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*NDEFReaderImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_onreading = if (implemented.get_onreading) &get_onreading else null,
        .get_onreadingerror = if (implemented.get_onreadingerror) &get_onreadingerror else null,

        .set_onreading = if (implemented.set_onreading) &set_onreading else null,
        .set_onreadingerror = if (implemented.set_onreadingerror) &set_onreadingerror else null,

        .call_makeReadOnly = if (implemented.call_makeReadOnly) &call_makeReadOnly else null,
        .call_scan = if (implemented.call_scan) &call_scan else null,
        .call_write = if (implemented.call_write) &call_write else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("NDEFReader has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(NDEFReaderImpl, "init") and @hasDecl(NDEFReaderImpl, "initOwn")) @compileError("NDEFReaderImpl defines both init and initOwn");
        if (comptime @hasDecl(NDEFReaderImpl, "init")) return NDEFReaderImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(NDEFReaderImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try NDEFReaderImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(NDEFReaderImpl, "init")) return false;
        if (comptime @hasDecl(NDEFReaderImpl, "construction_args")) {
            inline for (NDEFReaderImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(NDEFReaderImpl, "deinit") and @hasDecl(NDEFReaderImpl, "deinitOwn")) @compileError("NDEFReaderImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(NDEFReaderImpl, "deinit")) return NDEFReaderImpl.deinit(instance);
        if (comptime @hasDecl(NDEFReaderImpl, "deinitOwn")) NDEFReaderImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "NDEFReader")) {
            if (comptime @hasDecl(impls.NDEFReader, "installHooks")) impls.NDEFReader.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("NDEFReaderImpl declares no call_constructor: NDEFReader's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(NDEFReaderImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try NDEFReaderImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try NDEFReaderImpl.call_constructor(ctx);
        }
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onreading(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(NDEFReaderImpl, "get_onreading")) @compileError("NDEFReaderImpl.get_onreading was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onreading");
    }

    pub fn set_onreading(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(NDEFReaderImpl, "set_onreading")) @compileError("NDEFReaderImpl.set_onreading was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onreading", value);
    }

    pub fn get_onreadingerror(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(NDEFReaderImpl, "get_onreadingerror")) @compileError("NDEFReaderImpl.get_onreadingerror was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onreadingerror");
    }

    pub fn set_onreadingerror(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(NDEFReaderImpl, "set_onreadingerror")) @compileError("NDEFReaderImpl.set_onreadingerror was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onreadingerror", value);
    }

    pub fn call_write(instance: *runtime.Instance, message: NDEFMessageSource, options: webidl.Opt(NDEFWriteOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_write) @compileError("NDEFReaderImpl declares no call_write: NDEFReader.write is not implemented");

        return try NDEFReaderImpl.call_write(instance, message, options);
    }

    pub fn call_scan(instance: *runtime.Instance, options: webidl.Opt(NDEFScanOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_scan) @compileError("NDEFReaderImpl declares no call_scan: NDEFReader.scan is not implemented");

        return try NDEFReaderImpl.call_scan(instance, options);
    }

    pub fn call_makeReadOnly(instance: *runtime.Instance, options: webidl.Opt(NDEFMakeReadOnlyOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_makeReadOnly) @compileError("NDEFReaderImpl declares no call_makeReadOnly: NDEFReader.makeReadOnly is not implemented");

        return try NDEFReaderImpl.call_makeReadOnly(instance, options);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onreading", "set_onreadingerror" };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_write",
        "call_scan",
        "call_makeReadOnly",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_onreading = true,
        .set_onreading = true,
        .get_onreadingerror = true,
        .set_onreadingerror = true,
        .call_write = false, // NDEFReaderImpl.call_write is a NotImplemented stub
        .call_scan = false, // NDEFReaderImpl.call_scan is a NotImplemented stub
        .call_makeReadOnly = false, // NDEFReaderImpl.call_makeReadOnly is a NotImplemented stub
        .call_constructor = @hasDecl(NDEFReaderImpl, "call_constructor"),
    };
};
