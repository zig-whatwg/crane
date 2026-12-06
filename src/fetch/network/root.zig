//! Network Module - WHATWG Fetch Implementation
//!
//! This module provides the network abstraction layer for Fetch.
//!
//! ## Components
//!
//! - `backend.zig` - NetworkBackend trait and MockBackend for testing
//! - `curl_ffi.zig` - FFI bindings for libcurl C API
//!
//! ## Usage
//!
//! ```zig
//! const network = @import("fetch").network;
//!
//! // Create a mock backend for testing
//! const mock = network.MockBackend.init(allocator);
//! defer mock.deinit();
//!
//! // Add canned responses
//! try mock.addResponse("https://api.example.com/data", .{
//!     .status = 200,
//!     .headers = &.{.{ .name = "Content-Type", .value = "application/json" }},
//!     .body = "{\"result\": \"success\"}",
//! });
//!
//! // Use as NetworkBackend interface
//! const backend = mock.backend();
//!
//! // Make request
//! const request = network.NetworkRequest{
//!     .url = "https://api.example.com/data",
//!     .method = "GET",
//!     .headers = &.{},
//!     .body = null,
//! };
//!
//! var response = try backend.send(allocator, &request);
//! defer response.deinit();
//! ```

const std = @import("std");

pub const backend = @import("backend.zig");
pub const curl_ffi = @import("curl_ffi.zig");
pub const curl_error = @import("curl_error.zig");
pub const curl_backend = @import("curl_backend.zig");
pub const connection_pool = @import("connection_pool.zig");
pub const streaming_source = @import("streaming_source.zig");
pub const scheduler = @import("scheduler.zig");
pub const network_context = @import("network_context.zig");
/// Chrome's wire order for a request's header fields (queue 247).
pub const wire_order = @import("wire_order.zig");
pub const header_map_order = @import("header_map_order.zig");

// Re-export main types
pub const NetworkBackend = backend.NetworkBackend;
pub const NetworkRequest = backend.NetworkRequest;
pub const NetworkResponse = backend.NetworkResponse;
pub const NetworkError = backend.NetworkError;
pub const MockBackend = backend.MockBackend;
pub const HttpVersion = backend.HttpVersion;
pub const TlsVersion = backend.TlsVersion;
pub const ProxyConfig = backend.ProxyConfig;
pub const CertVerifyOptions = backend.CertVerifyOptions;
pub const ConnectionTimingInfo = backend.ConnectionTimingInfo;

// Re-export libcurl backend
pub const LibcurlBackend = curl_backend.LibcurlBackend;
pub const globalInit = curl_backend.globalInit;
pub const globalCleanup = curl_backend.globalCleanup;
pub const Transfer = curl_backend.Transfer;

// Re-export the event loop's network scheduler
pub const NetworkScheduler = scheduler.NetworkScheduler;

// A Browser's network: its connections, TLS options and WebSocket gate.
pub const NetworkContext = network_context.NetworkContext;
/// A Browser's fetch observer (NetworkContext.observer).
pub const observer = @import("observer.zig");

// Re-export connection pool. (Its process-wide instance, which nothing
// fetched through - the curl share in curl_backend is the live pool - went
// with instances B3.)
pub const ConnectionPool = connection_pool.ConnectionPool;

// Re-export streaming types
pub const StreamingSource = streaming_source.StreamingSource;
pub const StreamingState = streaming_source.StreamingState;
pub const ChunkIterator = streaming_source.ChunkIterator;
pub const DEFAULT_CHUNK_SIZE = streaming_source.DEFAULT_CHUNK_SIZE;

test {
    std.testing.refAllDecls(@This());
}
