//! Generated from: webrtc-encoded-transform.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const RTCRtpSFrameDecryptorImpl = @import("impls").RTCRtpSFrameDecryptor;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const SFrameDecryptorManager = @import("mixins").SFrameDecryptorManager;
const EventHandler = @import("typedefs").EventHandler;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const CryptoKey = @import("interfaces").CryptoKey;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const SFrameTransformOptions = @import("dictionaries").SFrameTransformOptions;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const DOMString = @import("typedefs").DOMString;
const CryptoKeyID = @import("typedefs").CryptoKeyID;

pub const RTCRtpSFrameDecryptor = struct {
    pub const Meta = struct {
        pub const name = "RTCRtpSFrameDecryptor";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{
            SFrameDecryptorManager,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Globals with no interface object for this interface (golden rule 2:
        /// src/webidl/codegen/interface_object_removals.zig); "*" is every global.
        pub const no_interface_object_in = .{"*"};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("RTCRtpSFrameDecryptor", implemented, .{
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
        pub const eager_properties = webidl.exposure.attributes("RTCRtpSFrameDecryptor", implemented, .{
            .{ "onerror", "get_onerror", "set_onerror" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("RTCRtpSFrameDecryptor", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*RTCRtpSFrameDecryptorImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_onerror = if (implemented.get_onerror) &get_onerror else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("RTCRtpSFrameDecryptor has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(RTCRtpSFrameDecryptorImpl, "init") and @hasDecl(RTCRtpSFrameDecryptorImpl, "initOwn")) @compileError("RTCRtpSFrameDecryptorImpl defines both init and initOwn");
        if (comptime @hasDecl(RTCRtpSFrameDecryptorImpl, "init")) return RTCRtpSFrameDecryptorImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(RTCRtpSFrameDecryptorImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try RTCRtpSFrameDecryptorImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(RTCRtpSFrameDecryptorImpl, "init")) return false;
        if (comptime @hasDecl(RTCRtpSFrameDecryptorImpl, "construction_args")) {
            inline for (RTCRtpSFrameDecryptorImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(RTCRtpSFrameDecryptorImpl, "deinit") and @hasDecl(RTCRtpSFrameDecryptorImpl, "deinitOwn")) @compileError("RTCRtpSFrameDecryptorImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(RTCRtpSFrameDecryptorImpl, "deinit")) return RTCRtpSFrameDecryptorImpl.deinit(instance);
        if (comptime @hasDecl(RTCRtpSFrameDecryptorImpl, "deinitOwn")) RTCRtpSFrameDecryptorImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "RTCRtpSFrameDecryptor")) {
            if (comptime @hasDecl(impls.RTCRtpSFrameDecryptor, "installHooks")) impls.RTCRtpSFrameDecryptor.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, options: SFrameTransformOptions) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("RTCRtpSFrameDecryptorImpl declares no call_constructor: RTCRtpSFrameDecryptor's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(RTCRtpSFrameDecryptorImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try RTCRtpSFrameDecryptorImpl.call_constructor(instance, options);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try RTCRtpSFrameDecryptorImpl.call_constructor(ctx, options);
        }
    }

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
        .get_onerror = mixins.SFrameDecryptorManager.implemented.get_onerror,
        .set_onerror = mixins.SFrameDecryptorManager.implemented.set_onerror,
        .call_addDecryptionKey = mixins.SFrameDecryptorManager.implemented.call_addDecryptionKey,
        .call_removeDecryptionKey = mixins.SFrameDecryptorManager.implemented.call_removeDecryptionKey,
        .call_constructor = @hasDecl(RTCRtpSFrameDecryptorImpl, "call_constructor"),
    };
};
