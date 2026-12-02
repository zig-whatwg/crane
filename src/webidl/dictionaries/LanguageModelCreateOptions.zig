//! WebIDL dictionary: LanguageModelCreateOptions
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const runtime = @import("runtime");
const LanguageModelMessage = @import("LanguageModelMessage.zig").LanguageModelMessage;
const callbacks = @import("callbacks");
const LanguageModelCreateCoreOptions = @import("LanguageModelCreateCoreOptions.zig").LanguageModelCreateCoreOptions;

pub const LanguageModelCreateOptions = struct {
    /// A WebIDL dictionary (the binding's dictionary rules read this marker).
    pub const webidl_dictionary = true;
    // Inherited from LanguageModelCreateCoreOptions
    base: LanguageModelCreateCoreOptions,

    signal: ?*runtime.Instance = null,
    monitor: ?callbacks.CreateMonitorCallback = null,
    initialPrompts: ?[]const LanguageModelMessage = null,

    /// Optional members' IDL default values: a member the value leaves
    /// unset is written with its default when converted to script.
    pub const member_defaults = .{
        .{ "initialPrompts", .empty_sequence },
    };

    /// WebIDL interface types: the interface each interface-typed member
    /// converts to - a TypeError unless the value implements it.
    pub const interface_members = .{
        .{ "signal", "AbortSignal" },
    };
};
