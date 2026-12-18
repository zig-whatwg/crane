//! Generated from: FileAPI.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const FileImpl = @import("impls").File;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Blob = @import("interfaces").Blob;
const FilePropertyBag = @import("dictionaries").FilePropertyBag;
const BlobPart = @import("typedefs").BlobPart;
const ReadableStream = @import("interfaces").ReadableStream;
const USVString = @import("typedefs").USVString;
const DOMString = @import("typedefs").DOMString;
const BlobPropertyBag = @import("dictionaries").BlobPropertyBag;

pub const File = struct {
    pub const Meta = struct {
        pub const name = "File";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = Blob.State;
        pub const ParentInterface = Blob;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
            .{ .name = "Serializable" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("File", implemented, .{
            .{ "name", "get_name", null },
            .{ "lastModified", "get_lastModified", null },
            .{ "webkitRelativePath", "get_webkitRelativePath", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "slice",
            "stream",
            "text",
            "arrayBuffer",
            "textStream",
            "bytes",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("File", implemented, .{
            .{ "name", "get_name", null },
            .{ "lastModified", "get_lastModified", null },
            .{ "webkitRelativePath", "get_webkitRelativePath", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("File", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*FileImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_lastModified = if (implemented.get_lastModified) &get_lastModified else null,
        .get_name = if (implemented.get_name) &get_name else null,
        .get_webkitRelativePath = if (implemented.get_webkitRelativePath) &get_webkitRelativePath else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("File has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(FileImpl, "init") and @hasDecl(FileImpl, "initOwn")) @compileError("FileImpl defines both init and initOwn");
        if (comptime @hasDecl(FileImpl, "init")) return FileImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(FileImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try FileImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(FileImpl, "init")) return false;
        if (comptime @hasDecl(FileImpl, "construction_args")) {
            inline for (FileImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(FileImpl, "deinit") and @hasDecl(FileImpl, "deinitOwn")) @compileError("FileImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(FileImpl, "deinit")) return FileImpl.deinit(instance);
        if (comptime @hasDecl(FileImpl, "deinitOwn")) FileImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "File")) {
            if (comptime @hasDecl(impls.File, "installHooks")) impls.File.installHooks();
        }
    }

    // HTML 2.7.1 serializable objects: File is [Serializable].

    /// File's serialization steps, given `value` and `serialized`: its impl's.
    pub fn serializationSteps(value: *runtime.Instance, serialized: *runtime.SerializationRecord) anyerror!void {
        return @import("impls").File.serializationSteps(value, serialized);
    }

    /// File's deserialization steps, given `serialized`, `value` and
    /// `target_realm`: its impl's.
    pub fn deserializationSteps(serialized: *runtime.DeserializationRecord, value: *runtime.Instance, target_realm: runtime.Context) anyerror!void {
        return @import("impls").File.deserializationSteps(serialized, value, target_realm);
    }

    /// HTML StructuredDeserialize steps 22.3 and 24.4: a new instance of
    /// File, created in `target_realm`, set up by its deserialization steps.
    /// Unwrapped: the engine wraps it in `target_realm`.
    fn deserializeNew(serialized: *runtime.DeserializationRecord, target_realm: runtime.Context) anyerror!*runtime.Instance {
        const value = try init(target_realm.allocator, target_realm);
        const generation = runtime.SlabAllocator.generationOf(value);
        errdefer value.releaseIfUnwrapped(generation);
        try deserializationSteps(serialized, value, target_realm);
        return value;
    }

    /// File's serialization and deserialization steps, as an engine finds
    /// them by interface identifier; null while its impl defines none.
    pub const serializable_steps: ?runtime.SerializableSteps = if (has_serializable_steps) .{
        .serialize = &serializationSteps,
        .deserialize = &deserializeNew,
    } else null;

    const has_serializable_steps = blk: {
        const impls = @import("impls");
        if (!@hasDecl(impls, "File")) break :blk false;
        break :blk @hasDecl(impls.File, "serializationSteps") and @hasDecl(impls.File, "deserializationSteps");
    };

    pub const constructor_required_arguments: usize = 2;

    /// WebIDL sequence constructor arguments, converted in their place, never a
    /// variadic (bit i = argument i).
    pub const constructor_sequence_arguments: u32 = 0b1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, fileBits: []const BlobPart, fileName: runtime.USVString, options: webidl.Opt(FilePropertyBag)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("FileImpl declares no call_constructor: File's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(FileImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try FileImpl.call_constructor(instance, fileBits, fileName, options);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try FileImpl.call_constructor(ctx, fileBits, fileName, options);
        }
    }

    pub fn get_name(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_name) @compileError("FileImpl declares no get_name: File.name is not implemented");
        return try FileImpl.get_name(instance);
    }

    pub fn get_lastModified(instance: *runtime.Instance) anyerror!i64 {
        if (comptime !implemented.get_lastModified) @compileError("FileImpl declares no get_lastModified: File.lastModified is not implemented");
        return try FileImpl.get_lastModified(instance);
    }

    pub fn get_webkitRelativePath(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_webkitRelativePath) @compileError("FileImpl declares no get_webkitRelativePath: File.webkitRelativePath is not implemented");
        return try FileImpl.get_webkitRelativePath(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_name = @hasDecl(FileImpl, "get_name"),
        .get_lastModified = @hasDecl(FileImpl, "get_lastModified"),
        .get_webkitRelativePath = @hasDecl(FileImpl, "get_webkitRelativePath"),
        .call_constructor = @hasDecl(FileImpl, "call_constructor"),
    };
};
