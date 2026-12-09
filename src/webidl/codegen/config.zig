//! Code Generation Configuration
//!
//! Configuration for the WebIDL code generator with organized directory structure.
//! Uses absolute paths for output locations.

const std = @import("std");
const overrides_mod = @import("member_overrides.zig");
const removals_mod = @import("member_removals.zig");

/// Configuration for WebIDL code generation
pub const CodegenConfig = struct {
    /// Allocator for config operations
    allocator: std.mem.Allocator,

    /// The members a supplementary file replaces and the members left out:
    /// member_overrides.zig's and member_removals.zig's live tables, unless
    /// a test's fixtures give tables of their own (ir.zig, IR.overrides and
    /// IR.removals).
    member_overrides: []const overrides_mod.Override = &overrides_mod.table,
    member_removals: []const removals_mod.Removal = &removals_mod.table,

    /// Root destination directory for all generated code
    /// All subdirectories will be created under this root
    dest_root: ?[]const u8 = null,

    /// The hand-written impls codegen reads to tell a whole-body
    /// NotImplemented stub from an implementation (GH #216, stubs.zig):
    /// `<dest_root>/impls` unless given. codegen-check regenerates into a
    /// scratch dest-root and so names the committed tree's impls here
    /// (drift.zig).
    impls_source: ?[]const u8 = null,
    cached_impls_source_path: ?[]const u8 = null,

    // Cached computed paths (allocated from dest_root)
    cached_interfaces_path: ?[]const u8 = null,
    cached_typedefs_path: ?[]const u8 = null,
    cached_dictionaries_path: ?[]const u8 = null,
    cached_enums_path: ?[]const u8 = null,
    cached_callbacks_path: ?[]const u8 = null,
    cached_namespaces_path: ?[]const u8 = null,
    cached_impls_path: ?[]const u8 = null,
    cached_mixins_path: ?[]const u8 = null,

    /// Create default configuration (generates nothing)
    pub fn default(allocator: std.mem.Allocator) CodegenConfig {
        return .{
            .allocator = allocator,
        };
    }

    /// Free all cached paths allocated during getXxxPath() calls
    pub fn deinit(self: *CodegenConfig) void {
        if (self.cached_interfaces_path) |path| self.allocator.free(path);
        if (self.cached_typedefs_path) |path| self.allocator.free(path);
        if (self.cached_dictionaries_path) |path| self.allocator.free(path);
        if (self.cached_enums_path) |path| self.allocator.free(path);
        if (self.cached_callbacks_path) |path| self.allocator.free(path);
        if (self.cached_namespaces_path) |path| self.allocator.free(path);
        if (self.cached_impls_path) |path| self.allocator.free(path);
        if (self.cached_mixins_path) |path| self.allocator.free(path);
        if (self.cached_impls_source_path) |path| self.allocator.free(path);
    }

    /// The directory of hand-written impls codegen reads for stubs
    /// (`impls_source`, else `<dest_root>/impls`); null with neither.
    pub fn getImplsSourcePath(self: *CodegenConfig) !?[]const u8 {
        if (self.impls_source) |path| return path;
        if (self.cached_impls_source_path) |path| return path;
        if (self.dest_root) |root| {
            const path = try std.fs.path.join(self.allocator, &.{ root, "impls" });
            self.cached_impls_source_path = path;
            return path;
        }
        return null;
    }

    /// Get the interfaces path from dest_root
    /// Caches the result to avoid repeated allocations
    pub fn getInterfacesPath(self: *CodegenConfig) !?[]const u8 {
        if (self.cached_interfaces_path) |path| return path;
        if (self.dest_root) |root| {
            const path = try std.fs.path.join(self.allocator, &.{ root, "interfaces" });
            self.cached_interfaces_path = path;
            return path;
        }
        return null;
    }

    /// Get the impls_tmp path for generated implementation stubs
    /// Caches the result to avoid repeated allocations
    ///
    /// NOTE: Always generates to impls_tmp/ (gitignored) - these are REFERENCE ONLY.
    /// Developers must manually migrate stubs to impls/ to preserve custom code.
    /// The impls_tmp/ directory is NOT compiled - it exists purely for reference.
    pub fn getImplsPath(self: *CodegenConfig) !?[]const u8 {
        if (self.cached_impls_path) |path| return path;
        if (self.dest_root) |root| {
            const path = try std.fs.path.join(self.allocator, &.{ root, "impls_tmp" });
            self.cached_impls_path = path;
            return path;
        }
        return null;
    }

    /// Get the typedefs path from dest_root
    /// Caches the result to avoid repeated allocations
    pub fn getTypedefsPath(self: *CodegenConfig) !?[]const u8 {
        if (self.cached_typedefs_path) |path| return path;
        if (self.dest_root) |root| {
            const path = try std.fs.path.join(self.allocator, &.{ root, "typedefs" });
            self.cached_typedefs_path = path;
            return path;
        }
        return null;
    }

    /// Get the dictionaries path from dest_root
    /// Caches the result to avoid repeated allocations
    pub fn getDictionariesPath(self: *CodegenConfig) !?[]const u8 {
        if (self.cached_dictionaries_path) |path| return path;
        if (self.dest_root) |root| {
            const path = try std.fs.path.join(self.allocator, &.{ root, "dictionaries" });
            self.cached_dictionaries_path = path;
            return path;
        }
        return null;
    }

    /// Get the enums path from dest_root
    /// Caches the result to avoid repeated allocations
    pub fn getEnumsPath(self: *CodegenConfig) !?[]const u8 {
        if (self.cached_enums_path) |path| return path;
        if (self.dest_root) |root| {
            const path = try std.fs.path.join(self.allocator, &.{ root, "enums" });
            self.cached_enums_path = path;
            return path;
        }
        return null;
    }

    /// Get the callbacks path from dest_root
    /// Caches the result to avoid repeated allocations
    pub fn getCallbacksPath(self: *CodegenConfig) !?[]const u8 {
        if (self.cached_callbacks_path) |path| return path;
        if (self.dest_root) |root| {
            const path = try std.fs.path.join(self.allocator, &.{ root, "callbacks" });
            self.cached_callbacks_path = path;
            return path;
        }
        return null;
    }

    /// Get the namespaces path from dest_root
    /// Caches the result to avoid repeated allocations
    pub fn getNamespacesPath(self: *CodegenConfig) !?[]const u8 {
        if (self.cached_namespaces_path) |path| return path;
        if (self.dest_root) |root| {
            const path = try std.fs.path.join(self.allocator, &.{ root, "namespaces" });
            self.cached_namespaces_path = path;
            return path;
        }
        return null;
    }

    /// Get the mixins path from dest_root
    /// Caches the result to avoid repeated allocations
    pub fn getMixinsPath(self: *CodegenConfig) !?[]const u8 {
        if (self.cached_mixins_path) |path| return path;
        if (self.dest_root) |root| {
            const path = try std.fs.path.join(self.allocator, &.{ root, "mixins" });
            self.cached_mixins_path = path;
            return path;
        }
        return null;
    }

    /// Check if interfaces should be generated
    pub fn shouldGenerateInterfaces(self: CodegenConfig) bool {
        return self.dest_root != null;
    }

    /// Check if impls_tmp should be generated (always true when dest_root is set)
    pub fn shouldGenerateImpls(self: CodegenConfig) bool {
        return self.dest_root != null;
    }
};
