//! Generated from: encoding.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const TextDecoderCommonImpl = @import("impls").TextDecoderCommon;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMString = @import("typedefs").DOMString;

pub const TextDecoderCommon = struct {
    pub const Meta = struct {
        pub const name = "TextDecoderCommon";
        pub const is_mixin = true;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("TextDecoderCommon", implemented, .{
            .{ "encoding", "get_encoding", null },
            .{ "fatal", "get_fatal", null },
            .{ "ignoreBOM", "get_ignoreBOM", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("TextDecoderCommon", implemented, .{
            .{ "encoding", "get_encoding", null },
            .{ "fatal", "get_fatal", null },
            .{ "ignoreBOM", "get_ignoreBOM", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("TextDecoderCommon", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*TextDecoderCommonImpl.InternalState = null,
        },
    );

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "TextDecoderCommon")) {
            if (comptime @hasDecl(impls.TextDecoderCommon, "installHooks")) impls.TextDecoderCommon.installHooks();
        }
    }

    pub fn get_encoding(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_encoding) @compileError("TextDecoderCommonImpl declares no get_encoding: TextDecoderCommon.encoding is not implemented");
        return try TextDecoderCommonImpl.get_encoding(instance);
    }

    pub fn get_fatal(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_fatal) @compileError("TextDecoderCommonImpl declares no get_fatal: TextDecoderCommon.fatal is not implemented");
        return try TextDecoderCommonImpl.get_fatal(instance);
    }

    pub fn get_ignoreBOM(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_ignoreBOM) @compileError("TextDecoderCommonImpl declares no get_ignoreBOM: TextDecoderCommon.ignoreBOM is not implemented");
        return try TextDecoderCommonImpl.get_ignoreBOM(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_encoding = @hasDecl(TextDecoderCommonImpl, "get_encoding"),
        .get_fatal = @hasDecl(TextDecoderCommonImpl, "get_fatal"),
        .get_ignoreBOM = @hasDecl(TextDecoderCommonImpl, "get_ignoreBOM"),
    };
};
