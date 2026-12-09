//! Generated from: FileAPI.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const FileReaderImpl = @import("impls").FileReader;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const Observable = @import("interfaces").Observable;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const Event = @import("interfaces").Event;
const Blob = @import("interfaces").Blob;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const DOMStringOrArrayBuffer = @import("typedefs").DOMStringOrArrayBuffer;
const DOMException = @import("interfaces").DOMException;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const DOMString = @import("typedefs").DOMString;
const EventHandler = @import("typedefs").EventHandler;

pub const FileReader = struct {
    pub const Meta = struct {
        pub const name = "FileReader";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("FileReader", implemented, .{
            .{ "readyState", "get_readyState", null },
            .{ "result", "get_result", null },
            .{ "error", "get_error", null },
            .{ "onloadstart", "get_onloadstart", "set_onloadstart" },
            .{ "onprogress", "get_onprogress", "set_onprogress" },
            .{ "onload", "get_onload", "set_onload" },
            .{ "onabort", "get_onabort", "set_onabort" },
            .{ "onerror", "get_onerror", "set_onerror" },
            .{ "onloadend", "get_onloadend", "set_onloadend" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "readAsArrayBuffer", "call_readAsArrayBuffer", 1 },
            .{ "readAsBinaryString", "call_readAsBinaryString", 1 },
            .{ "readAsText", "call_readAsText", 1 },
            .{ "readAsDataURL", "call_readAsDataURL", 1 },
            .{ "abort", "call_abort", 0 },
        });

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "EMPTY", "get_EMPTY" },
            .{ "LOADING", "get_LOADING" },
            .{ "DONE", "get_DONE" },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "readAsArrayBuffer",
            "readAsBinaryString",
            "readAsText",
            "readAsDataURL",
            "abort",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("FileReader", implemented, .{
            .{ "readyState", "get_readyState", null },
            .{ "result", "get_result", null },
            .{ "error", "get_error", null },
            .{ "onloadstart", "get_onloadstart", "set_onloadstart" },
            .{ "onprogress", "get_onprogress", "set_onprogress" },
            .{ "onload", "get_onload", "set_onload" },
            .{ "onabort", "get_onabort", "set_onabort" },
            .{ "onerror", "get_onerror", "set_onerror" },
            .{ "onloadend", "get_onloadend", "set_onloadend" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("FileReader", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*FileReaderImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const unsigned short EMPTY = 0;
    pub fn get_EMPTY() u16 {
        return 0;
    }

    /// WebIDL constant: const unsigned short LOADING = 1;
    pub fn get_LOADING() u16 {
        return 1;
    }

    /// WebIDL constant: const unsigned short DONE = 2;
    pub fn get_DONE() u16 {
        return 2;
    }

    const delegates = .{
        .get_DONE = &get_DONE,
        .get_EMPTY = &get_EMPTY,
        .get_LOADING = &get_LOADING,
        .get_error = if (implemented.get_error) &get_error else null,
        .get_onabort = if (implemented.get_onabort) &get_onabort else null,
        .get_onerror = if (implemented.get_onerror) &get_onerror else null,
        .get_onload = if (implemented.get_onload) &get_onload else null,
        .get_onloadend = if (implemented.get_onloadend) &get_onloadend else null,
        .get_onloadstart = if (implemented.get_onloadstart) &get_onloadstart else null,
        .get_onprogress = if (implemented.get_onprogress) &get_onprogress else null,
        .get_readyState = if (implemented.get_readyState) &get_readyState else null,
        .get_result = if (implemented.get_result) &get_result else null,

        .set_onabort = if (implemented.set_onabort) &set_onabort else null,
        .set_onerror = if (implemented.set_onerror) &set_onerror else null,
        .set_onload = if (implemented.set_onload) &set_onload else null,
        .set_onloadend = if (implemented.set_onloadend) &set_onloadend else null,
        .set_onloadstart = if (implemented.set_onloadstart) &set_onloadstart else null,
        .set_onprogress = if (implemented.set_onprogress) &set_onprogress else null,

        .call_abort = if (implemented.call_abort) &call_abort else null,
        .call_readAsArrayBuffer = if (implemented.call_readAsArrayBuffer) &call_readAsArrayBuffer else null,
        .call_readAsBinaryString = if (implemented.call_readAsBinaryString) &call_readAsBinaryString else null,
        .call_readAsDataURL = if (implemented.call_readAsDataURL) &call_readAsDataURL else null,
        .call_readAsText = if (implemented.call_readAsText) &call_readAsText else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("FileReader has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(FileReaderImpl, "init") and @hasDecl(FileReaderImpl, "initOwn")) @compileError("FileReaderImpl defines both init and initOwn");
        if (comptime @hasDecl(FileReaderImpl, "init")) return FileReaderImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(FileReaderImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try FileReaderImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(FileReaderImpl, "init")) return false;
        if (comptime @hasDecl(FileReaderImpl, "construction_args")) {
            inline for (FileReaderImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(FileReaderImpl, "deinit") and @hasDecl(FileReaderImpl, "deinitOwn")) @compileError("FileReaderImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(FileReaderImpl, "deinit")) return FileReaderImpl.deinit(instance);
        if (comptime @hasDecl(FileReaderImpl, "deinitOwn")) FileReaderImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "FileReader")) {
            if (comptime @hasDecl(impls.FileReader, "installHooks")) impls.FileReader.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("FileReaderImpl declares no call_constructor: FileReader's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(FileReaderImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try FileReaderImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try FileReaderImpl.call_constructor(ctx);
        }
    }

    pub fn get_readyState(instance: *runtime.Instance) anyerror!u16 {
        if (comptime !implemented.get_readyState) @compileError("FileReaderImpl declares no get_readyState: FileReader.readyState is not implemented");
        return try FileReaderImpl.get_readyState(instance);
    }

    pub fn get_result(instance: *runtime.Instance) anyerror!?DOMStringOrArrayBuffer {
        if (comptime !implemented.get_result) @compileError("FileReaderImpl declares no get_result: FileReader.result is not implemented");
        return try FileReaderImpl.get_result(instance);
    }

    pub fn get_error(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_error) @compileError("FileReaderImpl declares no get_error: FileReader.error is not implemented");
        return try FileReaderImpl.get_error(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onloadstart(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(FileReaderImpl, "get_onloadstart")) return try FileReaderImpl.get_onloadstart(instance);
        return event_handlers.value(EventHandler, instance, "onloadstart");
    }

    pub fn set_onloadstart(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(FileReaderImpl, "set_onloadstart")) return try FileReaderImpl.set_onloadstart(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onloadstart", value);
    }

    pub fn get_onprogress(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(FileReaderImpl, "get_onprogress")) return try FileReaderImpl.get_onprogress(instance);
        return event_handlers.value(EventHandler, instance, "onprogress");
    }

    pub fn set_onprogress(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(FileReaderImpl, "set_onprogress")) return try FileReaderImpl.set_onprogress(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onprogress", value);
    }

    pub fn get_onload(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(FileReaderImpl, "get_onload")) return try FileReaderImpl.get_onload(instance);
        return event_handlers.value(EventHandler, instance, "onload");
    }

    pub fn set_onload(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(FileReaderImpl, "set_onload")) return try FileReaderImpl.set_onload(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onload", value);
    }

    pub fn get_onabort(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(FileReaderImpl, "get_onabort")) return try FileReaderImpl.get_onabort(instance);
        return event_handlers.value(EventHandler, instance, "onabort");
    }

    pub fn set_onabort(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(FileReaderImpl, "set_onabort")) return try FileReaderImpl.set_onabort(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onabort", value);
    }

    pub fn get_onerror(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(FileReaderImpl, "get_onerror")) return try FileReaderImpl.get_onerror(instance);
        return event_handlers.value(EventHandler, instance, "onerror");
    }

    pub fn set_onerror(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(FileReaderImpl, "set_onerror")) return try FileReaderImpl.set_onerror(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onerror", value);
    }

    pub fn get_onloadend(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(FileReaderImpl, "get_onloadend")) return try FileReaderImpl.get_onloadend(instance);
        return event_handlers.value(EventHandler, instance, "onloadend");
    }

    pub fn set_onloadend(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(FileReaderImpl, "set_onloadend")) return try FileReaderImpl.set_onloadend(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onloadend", value);
    }

    pub fn call_readAsDataURL(instance: *runtime.Instance, blob: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_readAsDataURL) @compileError("FileReaderImpl declares no call_readAsDataURL: FileReader.readAsDataURL is not implemented");

        return try FileReaderImpl.call_readAsDataURL(instance, blob);
    }

    pub fn call_abort(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_abort) @compileError("FileReaderImpl declares no call_abort: FileReader.abort is not implemented");
        return try FileReaderImpl.call_abort(instance);
    }

    pub fn call_readAsArrayBuffer(instance: *runtime.Instance, blob: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_readAsArrayBuffer) @compileError("FileReaderImpl declares no call_readAsArrayBuffer: FileReader.readAsArrayBuffer is not implemented");

        return try FileReaderImpl.call_readAsArrayBuffer(instance, blob);
    }

    pub fn call_readAsBinaryString(instance: *runtime.Instance, blob: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_readAsBinaryString) @compileError("FileReaderImpl declares no call_readAsBinaryString: FileReader.readAsBinaryString is not implemented");

        return try FileReaderImpl.call_readAsBinaryString(instance, blob);
    }

    pub fn call_readAsText(instance: *runtime.Instance, blob: *runtime.Instance, encoding: webidl.Opt(runtime.DOMString)) anyerror!void {
        if (comptime !implemented.call_readAsText) @compileError("FileReaderImpl declares no call_readAsText: FileReader.readAsText is not implemented");

        return try FileReaderImpl.call_readAsText(instance, blob, encoding);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onloadstart", "set_onprogress", "set_onload", "set_onabort", "set_onerror", "set_onloadend" };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_readAsDataURL", 0, "Blob" },
        .{ "call_readAsArrayBuffer", 0, "Blob" },
        .{ "call_readAsBinaryString", 0, "Blob" },
        .{ "call_readAsText", 0, "Blob" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_readyState = @hasDecl(FileReaderImpl, "get_readyState"),
        .get_result = @hasDecl(FileReaderImpl, "get_result"),
        .get_error = @hasDecl(FileReaderImpl, "get_error"),
        .get_onloadstart = true,
        .set_onloadstart = true,
        .get_onprogress = true,
        .set_onprogress = true,
        .get_onload = true,
        .set_onload = true,
        .get_onabort = true,
        .set_onabort = true,
        .get_onerror = true,
        .set_onerror = true,
        .get_onloadend = true,
        .set_onloadend = true,
        .call_readAsDataURL = @hasDecl(FileReaderImpl, "call_readAsDataURL"),
        .call_abort = @hasDecl(FileReaderImpl, "call_abort"),
        .call_readAsArrayBuffer = @hasDecl(FileReaderImpl, "call_readAsArrayBuffer"),
        .call_readAsBinaryString = @hasDecl(FileReaderImpl, "call_readAsBinaryString"),
        .call_readAsText = @hasDecl(FileReaderImpl, "call_readAsText"),
        .call_constructor = @hasDecl(FileReaderImpl, "call_constructor"),
    };
};
