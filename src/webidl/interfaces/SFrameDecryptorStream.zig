//! Generated from: webrtc-encoded-transform.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SFrameDecryptorStreamImpl = @import("impls").SFrameDecryptorStream;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const GenericTransformStream = @import("mixins").GenericTransformStream;
const SFrameDecryptorManager = @import("mixins").SFrameDecryptorManager;
const CryptoKey = @import("interfaces").CryptoKey;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const ReadableStream = @import("interfaces").ReadableStream;
const SFrameTransformOptions = @import("dictionaries").SFrameTransformOptions;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const WritableStream = @import("interfaces").WritableStream;
const CryptoKeyID = @import("typedefs").CryptoKeyID;
const DOMString = @import("typedefs").DOMString;
const EventHandler = @import("typedefs").EventHandler;

pub const SFrameDecryptorStream = struct {
    pub const Meta = struct {
        pub const name = "SFrameDecryptorStream";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{
            GenericTransformStream,
            SFrameDecryptorManager,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "DedicatedWorker" } } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .DedicatedWorker = true,
        };

        /// Globals with no interface object for this interface (golden rule 2:
        /// src/webidl/codegen/interface_object_removals.zig); "*" is every global.
        pub const no_interface_object_in = .{"*"};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("SFrameDecryptorStream", implemented, .{
            .{ "readable", "get_readable", null },
            .{ "writable", "get_writable", null },
            .{ "onerror", "get_onerror", "set_onerror" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "addDecryptionKey", "call_addDecryptionKey", 2 },
            .{ "removeDecryptionKey", "call_removeDecryptionKey", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "addDecryptionKey",
            "removeDecryptionKey",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("SFrameDecryptorStream", implemented, .{
            .{ "readable", "get_readable", null },
            .{ "writable", "get_writable", null },
            .{ "onerror", "get_onerror", "set_onerror" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("SFrameDecryptorStream", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*SFrameDecryptorStreamImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_onerror = if (implemented.get_onerror) &get_onerror else null,
        .get_readable = if (implemented.get_readable) &get_readable else null,
        .get_writable = if (implemented.get_writable) &get_writable else null,

        .set_onerror = if (implemented.set_onerror) &set_onerror else null,

        .call_addDecryptionKey = if (implemented.call_addDecryptionKey) &call_addDecryptionKey else null,
        .call_removeDecryptionKey = if (implemented.call_removeDecryptionKey) &call_removeDecryptionKey else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("SFrameDecryptorStream has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(SFrameDecryptorStreamImpl, "init") and @hasDecl(SFrameDecryptorStreamImpl, "initOwn")) @compileError("SFrameDecryptorStreamImpl defines both init and initOwn");
        if (comptime @hasDecl(SFrameDecryptorStreamImpl, "init")) return SFrameDecryptorStreamImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(SFrameDecryptorStreamImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try SFrameDecryptorStreamImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(SFrameDecryptorStreamImpl, "init")) return false;
        if (comptime @hasDecl(SFrameDecryptorStreamImpl, "construction_args")) {
            inline for (SFrameDecryptorStreamImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(SFrameDecryptorStreamImpl, "deinit") and @hasDecl(SFrameDecryptorStreamImpl, "deinitOwn")) @compileError("SFrameDecryptorStreamImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(SFrameDecryptorStreamImpl, "deinit")) return SFrameDecryptorStreamImpl.deinit(instance);
        if (comptime @hasDecl(SFrameDecryptorStreamImpl, "deinitOwn")) SFrameDecryptorStreamImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "SFrameDecryptorStream")) {
            if (comptime @hasDecl(impls.SFrameDecryptorStream, "installHooks")) impls.SFrameDecryptorStream.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, options: SFrameTransformOptions) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("SFrameDecryptorStreamImpl declares no call_constructor: SFrameDecryptorStream's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(SFrameDecryptorStreamImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try SFrameDecryptorStreamImpl.call_constructor(instance, options);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try SFrameDecryptorStreamImpl.call_constructor(ctx, options);
        }
    }

    pub const get_readable = mixins.GenericTransformStream.get_readable;

    pub const get_writable = mixins.GenericTransformStream.get_writable;

    pub const get_onerror = mixins.SFrameDecryptorManager.get_onerror;
    pub const set_onerror = mixins.SFrameDecryptorManager.set_onerror;

    pub const call_addDecryptionKey = mixins.SFrameDecryptorManager.call_addDecryptionKey;

    pub const call_removeDecryptionKey = mixins.SFrameDecryptorManager.call_removeDecryptionKey;

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{"set_onerror"};

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_addDecryptionKey", 0, "CryptoKey" },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_addDecryptionKey",
        "call_removeDecryptionKey",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_readable = mixins.GenericTransformStream.implemented.get_readable,
        .get_writable = mixins.GenericTransformStream.implemented.get_writable,
        .get_onerror = mixins.SFrameDecryptorManager.implemented.get_onerror,
        .set_onerror = mixins.SFrameDecryptorManager.implemented.set_onerror,
        .call_addDecryptionKey = mixins.SFrameDecryptorManager.implemented.call_addDecryptionKey,
        .call_removeDecryptionKey = mixins.SFrameDecryptorManager.implemented.call_removeDecryptionKey,
        .call_constructor = @hasDecl(SFrameDecryptorStreamImpl, "call_constructor"),
    };
};
