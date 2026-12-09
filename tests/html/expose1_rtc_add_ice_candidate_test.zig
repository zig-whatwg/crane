//! RTCPeerConnection.addIceCandidate() (webrtc-pc 4.4.2, the method's
//! steps 1-4), implemented where the hidden NotImplemented stub was (GH #216:
//! a stub is not exposed; Chrome, Firefox and Safari all ship the method, and
//! performance-timeline/not-restored-reasons/resources/test-helper.js calls
//! it to make a page ineligible for the back/forward cache; [ruling
//! expose1-17]).
//!
//! - Step 3: a candidate that is not the empty string, with sdpMid and
//!   sdpMLineIndex both null, gives a promise rejected with a TypeError.
//! - Step 4, chaining to the operations chain: a closed connection gives a
//!   promise rejected with an InvalidStateError ("chain an operation" step
//!   2), and so does a null remoteDescription (step 4.1). This engine has no
//!   setRemoteDescription yet, so remoteDescription is always null and step
//!   4.1 always applies.
//! - The result is a promise, never a synchronous throw.
const helpers = @import("edges_node_holders_helpers.zig");
const Page = helpers.Page;
const std = @import("std");
const testing = std.testing;

fn addIceCandidateRejections() !void {
    const page = try Page.open();
    defer page.close();
    try page.run(
        \\globalThis.results = [];
        \\globalThis.pc = new RTCPeerConnection();
        \\globalThis.closedPc = new RTCPeerConnection();
        \\closedPc.close();
        \\if (typeof pc.addIceCandidate !== 'function') {
        \\  results.push('absent');
        \\} else {
        \\  const record = (label, p) => p.then(() => results.push(label + ':fulfilled'), (e) => results.push(label + ':' + e.name));
        \\  // Step 3: a candidate with no sdpMid and no sdpMLineIndex.
        \\  record('a', pc.addIceCandidate({ candidate: 'candidate:1 1 udp 2122260223 192.0.2.1 9 typ host' }));
        \\  // Step 4.1: no remote description (the bfcache helper's call).
        \\  record('b', pc.addIceCandidate({ candidate: 'test', sdpMLineIndex: 0 }));
        \\  // The default candidate is the empty string: step 3 passes it on.
        \\  record('c', pc.addIceCandidate());
        \\  record('d', pc.addIceCandidate({ candidate: '', sdpMid: '0' }));
        \\  // "Chain an operation" step 2: a closed connection.
        \\  record('e', closedPc.addIceCandidate({ candidate: 'test', sdpMLineIndex: 0 }));
        \\  // Even step 3's TypeError is a rejection, not a throw.
        \\  const p = pc.addIceCandidate({ candidate: 'x' });
        \\  results.push('promise:' + (p instanceof Promise));
        \\  p.catch(() => {});
        \\}
    );
    try page.settle();
    const result = try page.evaluate("pc.close(); results.join()");
    defer testing.allocator.free(result);
    try testing.expectEqualStrings("promise:true,a:TypeError,b:InvalidStateError,c:InvalidStateError,d:InvalidStateError,e:InvalidStateError", result);
}

test "addIceCandidate rejects a candidate with no media line with a TypeError and, with no remote description or a closed connection, with an InvalidStateError" {
    try helpers.onFreshThread(addIceCandidateRejections);
}
