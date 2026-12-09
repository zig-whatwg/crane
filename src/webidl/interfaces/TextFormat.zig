//! Generated from: edit-context.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const TextFormatImpl = @import("impls").TextFormat;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const TextFormatInit = @import("dictionaries").TextFormatInit;
const UnderlineThickness = @import("enums").UnderlineThickness;
const UnderlineStyle = @import("enums").UnderlineStyle;

pub const TextFormat = struct {
    pub const Meta = struct {
        pub const name = "TextFormat";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("TextFormat", implemented, .{
            .{ "rangeStart", "get_rangeStart", null },
            .{ "rangeEnd", "get_rangeEnd", null },
            .{ "underlineStyle", "get_underlineStyle", null },
            .{ "underlineThickness", "get_underlineThickness", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("TextFormat", implemented, .{
            .{ "rangeStart", "get_rangeStart", null },
            .{ "rangeEnd", "get_rangeEnd", null },
            .{ "underlineStyle", "get_underlineStyle", null },
            .{ "underlineThickness", "get_underlineThickness", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("TextFormat", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*TextFormatImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_rangeEnd = if (implemented.get_rangeEnd) &get_rangeEnd else null,
        .get_rangeStart = if (implemented.get_rangeStart) &get_rangeStart else null,
        .get_underlineStyle = if (implemented.get_underlineStyle) &get_underlineStyle else null,
        .get_underlineThickness = if (implemented.get_underlineThickness) &get_underlineThickness else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("TextFormat has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(TextFormatImpl, "init") and @hasDecl(TextFormatImpl, "initOwn")) @compileError("TextFormatImpl defines both init and initOwn");
        if (comptime @hasDecl(TextFormatImpl, "init")) return TextFormatImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(TextFormatImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try TextFormatImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(TextFormatImpl, "init")) return false;
        if (comptime @hasDecl(TextFormatImpl, "construction_args")) {
            inline for (TextFormatImpl.construction_args) |arg| {
                if (comptime std.mem.eql(u8, arg, name)) return true;
            }
        }
        return false;
    }

    /// The vtable's destructor: the destruction chain.
    pub fn deinit(instance: *runtime.Instance) void {
        deinitChain(instance);
    }

    /// The destruction chain: the impl's own part (`deinitOwn`), then the
    /// parent interface's - construction in reverse. An impl that still
    /// defines `deinit` chains by hand.
    pub inline fn deinitChain(instance: *runtime.Instance) void {
        if (comptime @hasDecl(TextFormatImpl, "deinit") and @hasDecl(TextFormatImpl, "deinitOwn")) @compileError("TextFormatImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(TextFormatImpl, "deinit")) return TextFormatImpl.deinit(instance);
        if (comptime @hasDecl(TextFormatImpl, "deinitOwn")) TextFormatImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "TextFormat")) {
            if (comptime @hasDecl(impls.TextFormat, "installHooks")) impls.TextFormat.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, options: webidl.Opt(TextFormatInit)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("TextFormatImpl declares no call_constructor: TextFormat's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(TextFormatImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try TextFormatImpl.call_constructor(instance, options);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try TextFormatImpl.call_constructor(ctx, options);
        }
    }

    pub fn get_rangeStart(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_rangeStart) @compileError("TextFormatImpl declares no get_rangeStart: TextFormat.rangeStart is not implemented");
        return try TextFormatImpl.get_rangeStart(instance);
    }

    pub fn get_rangeEnd(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_rangeEnd) @compileError("TextFormatImpl declares no get_rangeEnd: TextFormat.rangeEnd is not implemented");
        return try TextFormatImpl.get_rangeEnd(instance);
    }

    pub fn get_underlineStyle(instance: *runtime.Instance) anyerror!UnderlineStyle {
        if (comptime !implemented.get_underlineStyle) @compileError("TextFormatImpl declares no get_underlineStyle: TextFormat.underlineStyle is not implemented");
        return try TextFormatImpl.get_underlineStyle(instance);
    }

    pub fn get_underlineThickness(instance: *runtime.Instance) anyerror!UnderlineThickness {
        if (comptime !implemented.get_underlineThickness) @compileError("TextFormatImpl declares no get_underlineThickness: TextFormat.underlineThickness is not implemented");
        return try TextFormatImpl.get_underlineThickness(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_rangeStart = false, // TextFormatImpl.get_rangeStart is a NotImplemented stub
        .get_rangeEnd = false, // TextFormatImpl.get_rangeEnd is a NotImplemented stub
        .get_underlineStyle = false, // TextFormatImpl.get_underlineStyle is a NotImplemented stub
        .get_underlineThickness = false, // TextFormatImpl.get_underlineThickness is a NotImplemented stub
        .call_constructor = @hasDecl(TextFormatImpl, "call_constructor"),
    };
};
