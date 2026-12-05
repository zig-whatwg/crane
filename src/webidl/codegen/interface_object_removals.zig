//! Which interface objects codegen leaves off which globals.
//!
//! An interface no browser exposes in a global (golden rule 2: Chrome,
//! Firefox and Safari agree, or the feature's one shipper decides), each
//! entry with its evidence. The interface stays exposed in WebIDL's sense -
//! its members work on any instance another member hands out - but the
//! global has no property for its interface object, which is the shape of
//! [LegacyNoInterfaceObject] (WebIDL 3.4.5), given per global. Codegen
//! writes `Meta.no_interface_object_in` for each listed interface
//! (writer.zig), the bindings subtract those globals from the globals its
//! interface object goes on (src/runtime/engines/v8/interface_bindings.zig
//! `interfaceObjectExposure`), and codegen stops on a stale entry: one that
//! names a global the interface's [Exposed] does not cover, or an interface
//! that is [LegacyNoInterfaceObject] already (ir.zig
//! `checkInterfaceObjectRemovals`).
//!
//! specs/idl is a pinned webref snapshot, never edited (specs/idl/WEBREF.md);
//! this table is the codegen means to apply golden rule 2 to an interface's
//! exposure, the way include_removals.zig is for an `includes` line and
//! alias_removals.zig for a [LegacyWindowAlias] name. An entry whose Crane
//! implementation is a NotImplemented stub says so: when the feature is
//! implemented, the entry goes and golden rule 2's newer-spec case decides
//! (integrator ruling, 2026-12-03). Lane exposure1, GitHub #30.

const std = @import("std");

pub const Removal = struct {
    /// The interface whose interface object is left off.
    interface: []const u8,
    /// The globals it is left off, by their [Exposed] names (Window,
    /// DedicatedWorker, SharedWorker, ServiceWorker ...); null for every
    /// global the interface is exposed in, worklets included.
    globals: ?[]const []const u8,
    /// The browsers' evidence.
    reason: []const u8,
};

/// Lane exposure1's probe, 2026-12-03: every own property of each global,
/// in a default profile and a secure context (http://127.0.0.1), of the
/// builds wpt.fyi's aligned stable run of 2026-12-02 (WPT 8becd6459e) ran.
const probe = "Chrome 158.0.8127.91, Firefox 161.0.1 and Safari 27.2 (the builds of wpt.fyi's aligned stable run of " ++
    "2026-12-02) have no such global property in a default profile and a secure context (lane exposure1's probe, " ++
    "2026-12-03): ";

const stub = "; Crane's implementation is a NotImplemented stub: expose when implemented (golden rule 2 newer-spec case " ++
    "applies then)";

const sensor_extra_classes = probe ++ "Blink gates the extra sensor classes behind SensorExtraClasses, \"experimental\" (runtime_enabled_features.json5, chromium d8ebd4c8ad96); wpt.fyi's Chrome passes their idlharness only because wptrunner's chrome.py enables GenericSensorExtraClasses" ++ stub;
const web_animations_2 = probe ++ "Web Animations 2's group and sequence effects: no engine implements them" ++ stub;
const attribution = probe ++ "the Attribution API (Privacy-Preserving Attribution): no engine ships it" ++ stub;
const autofill_event = probe ++ "the autofill event proposal: no engine ships it" ++ stub;
const font_metrics = probe ++ "the Font Metrics API is an unofficial draft no engine implements" ++ stub;
const bluetooth_extras = probe ++ "Web Bluetooth's scanning, advertisement and permission interfaces: Chrome, the one shipper of Web Bluetooth, exposes none of them by default" ++ stub;
const css_mixins = probe ++ "CSS mixins: Blink's CSSMixins runtime feature is \"experimental\" (runtime_enabled_features.json5, chromium d8ebd4c8ad96)" ++ stub;
const typed_om_color = probe ++ "CSS Typed OM's color classes (css-typed-om-1 5.5): no engine implements them; css/css-typed-om/stylevalue-subclasses/cssRGB.html fails all 51 subtests in all three" ++ stub;
const css_color_5 = probe ++ "@color-profile (CSS Color 5): no engine implements CSSColorProfileRule" ++ stub;
const mediaqueries_5 = probe ++ "@custom-media and navigator.preferences (Media Queries 5): Blink's CSSCustomMedia is \"test\" (runtime_enabled_features.json5, chromium d8ebd4c8ad96); no engine ships either" ++ stub;
const font_feature_values_map = probe ++ "Chrome, the one shipper of the @font-feature-values maps, hands out CSSFontFeatureValuesMap objects with no interface object (Blink core/css/css_font_feature_values_map.idl, chromium d8ebd4c8ad96, has no [Exposed]); the maps keep their members here too";
const css_parser_api = probe ++ "the CSS Parser API is an unofficial draft no engine implements" ++ stub;
const css_conditional_5 = probe ++ "CSSSupportsConditionRule (@supports-condition, CSS Conditional 5): no engine ships it" ++ stub;
const media_extras = probe ++ "Media Capture extensions no engine ships: capture handle actions, track handles, SFrame encryptors, WebRTC identity" ++ stub;
const captured_mouse_events = probe ++ "Captured Mouse Events: no engine ships it" ++ stub;
const contact_address = probe ++ "no engine exposes ContactAddress's interface object; Payment Request's shippingAddress objects keep their members here";
const android_only = probe ++ "Chrome ships it only on Android, iOS or ChromeOS (runtime_enabled_features.json5, chromium d8ebd4c8ad96: ContentIndex, ContactsManager, WebNFC, HandwritingRecognition, DigitalGoods), Firefox and Safari not at all; Crane compares against desktop Chrome, which is what wpt.fyi runs (integrator ruling, 2026-12-03)" ++ stub;
const cross_origin_storage = probe ++ "Cross-Origin Storage: no engine ships it" ++ stub;
const epub_rs = probe ++ "EPUB Reading Systems' navigator.epubReadingSystem is for EPUB reading systems, not browsers" ++ stub;
const shape_detection = probe ++ "FaceDetector and TextDetector: Blink's runtime features are \"experimental\" (runtime_enabled_features.json5, chromium d8ebd4c8ad96)" ++ stub;
const font_face_details = probe ++ "FontFace's features, variations and palettes objects (CSS Font Loading 3): no engine implements them" ++ stub;
const hid_service_worker = probe ++ "Chrome, the one shipper of WebHID, exposes it to service workers only for extensions (Blink modules/hid/hid.idl, chromium d8ebd4c8ad96: Exposed(ServiceWorker WebHIDOnServiceWorkers))" ++ stub;
const portals = probe ++ "Portals: Chrome removed its prototype; no engine ships it" ++ stub;
const built_in_ai = probe ++ "the built-in AI APIs' Writer, Rewriter, Proofreader and LanguageModel tool/params classes: no engine ships them by default" ++ stub;
const midi_workers = probe ++ "Chrome and Firefox expose Web MIDI to Window only (Blink modules/webmidi/midi_access.idl, chromium d8ebd4c8ad96: Exposed=Window); the worker exposure is newer spec text (WebAudio/web-midi-api#256, 2024-07-04)" ++ stub;
const webnn = probe ++ "WebNN: Blink's WebMachineLearningNeuralNetwork is off by default; wpt.fyi's Chrome passes webnn/idlharness only because wptrunner's chrome.py enables it" ++ stub;
const track_stats_dedicated_worker = probe ++ "Chrome, the one shipper of MediaStreamTrack stats, exposes them to Window only (Blink modules/mediastream/media_stream_track_{audio,video}_stats.idl, chromium d8ebd4c8ad96: Exposed=Window)" ++ stub;
const webmcp = probe ++ "WebMCP: no engine ships it" ++ stub;
const css_regions = probe ++ "CSS Regions: Blink and WebKit removed their implementations in 2014, Gecko never had one" ++ stub;
const css_nav = probe ++ "CSS Spatial Navigation's NavigationEvent: no engine ships it" ++ stub;
const container_timing = probe ++ "Container Timing: Blink's ContainerTiming is \"experimental\" (runtime_enabled_features.json5, chromium d8ebd4c8ad96)" ++ stub;
const pointer_animations = probe ++ "pointer-driven animations' PointerTimeline: no engine ships it" ++ stub;
const profiler_workers = probe ++ "Chrome, the one shipper of JS Self-Profiling, exposes Profiler to Window only; the worker exposure is newer spec text (WICG/js-self-profiling#88, 2026-02-18)" ++ stub;
const sensor_dedicated_worker = probe ++ "Chrome, the one shipper of Generic Sensor, exposes Sensor to Window only (Blink modules/sensor/sensor.idl and sensor_error_event.idl, chromium d8ebd4c8ad96: Exposed=Window)" ++ stub;
const svg_shadow_animation = probe ++ "SVG 2's ShadowAnimation: no engine implements it" ++ stub;
const storage_access_handle = probe ++ "Chrome, the one shipper of Storage Access beyond cookies, hands out StorageAccessHandle objects with no interface object (Blink modules/storage_access/storage_access_handle.idl, chromium d8ebd4c8ad96, has no [Exposed])";
const usb_workers = probe ++ "Chrome, the one shipper of WebUSB, exposes it to Window and DedicatedWorker only (Blink modules/webusb/usb.idl, chromium d8ebd4c8ad96: Exposed(DedicatedWorker WebUSBOnDedicatedWorkers); service workers only for extensions); USBPermissionResult nowhere" ++ stub;
const webtransport_writer = probe ++ "WebTransportWriter (WebTransport's atomic writer): no engine ships it" ++ stub;
const animation_worklet = probe ++ "Animation Worklet's WorkletAnimation: no engine ships it" ++ stub;
const webxr_extras = probe ++ "WebXR modules no engine ships: body tracking, meshing, WebGPU binding, media layers, the permission status" ++ stub;

pub const table = [_]Removal{
    .{ .interface = "AmbientLightSensor", .globals = null, .reason = sensor_extra_classes },
    .{ .interface = "AnimationNodeList", .globals = null, .reason = web_animations_2 },
    .{ .interface = "Attribution", .globals = null, .reason = attribution },
    .{ .interface = "AttributionAggregationServices", .globals = null, .reason = attribution },
    .{ .interface = "AutofillEvent", .globals = null, .reason = autofill_event },
    .{ .interface = "Baseline", .globals = null, .reason = font_metrics },
    .{ .interface = "BluetoothAdvertisingEvent", .globals = null, .reason = bluetooth_extras },
    .{ .interface = "BluetoothDataFilter", .globals = null, .reason = bluetooth_extras },
    .{ .interface = "BluetoothLEScan", .globals = null, .reason = bluetooth_extras },
    .{ .interface = "BluetoothLEScanFilter", .globals = null, .reason = bluetooth_extras },
    .{ .interface = "BluetoothLEScanPermissionResult", .globals = null, .reason = bluetooth_extras },
    .{ .interface = "BluetoothManufacturerDataFilter", .globals = null, .reason = bluetooth_extras },
    .{ .interface = "BluetoothManufacturerDataMap", .globals = null, .reason = bluetooth_extras },
    .{ .interface = "BluetoothPermissionResult", .globals = null, .reason = bluetooth_extras },
    .{ .interface = "BluetoothServiceDataFilter", .globals = null, .reason = bluetooth_extras },
    .{ .interface = "BluetoothServiceDataMap", .globals = null, .reason = bluetooth_extras },
    .{ .interface = "CSSApplyBlockRule", .globals = null, .reason = css_mixins },
    .{ .interface = "CSSApplyStatementRule", .globals = null, .reason = css_mixins },
    .{ .interface = "CSSColor", .globals = null, .reason = typed_om_color },
    .{ .interface = "CSSColorProfileRule", .globals = null, .reason = css_color_5 },
    .{ .interface = "CSSColorValue", .globals = null, .reason = typed_om_color },
    .{ .interface = "CSSContentsBlockRule", .globals = null, .reason = css_mixins },
    .{ .interface = "CSSContentsStatementRule", .globals = null, .reason = css_mixins },
    .{ .interface = "CSSCustomMediaRule", .globals = null, .reason = mediaqueries_5 },
    .{ .interface = "CSSFontFeatureValuesMap", .globals = null, .reason = font_feature_values_map },
    .{ .interface = "CSSHSL", .globals = null, .reason = typed_om_color },
    .{ .interface = "CSSHWB", .globals = null, .reason = typed_om_color },
    .{ .interface = "CSSLCH", .globals = null, .reason = typed_om_color },
    .{ .interface = "CSSLab", .globals = null, .reason = typed_om_color },
    .{ .interface = "CSSMixinRule", .globals = null, .reason = css_mixins },
    .{ .interface = "CSSOKLCH", .globals = null, .reason = typed_om_color },
    .{ .interface = "CSSOKLab", .globals = null, .reason = typed_om_color },
    .{ .interface = "CSSParserAtRule", .globals = null, .reason = css_parser_api },
    .{ .interface = "CSSParserBlock", .globals = null, .reason = css_parser_api },
    .{ .interface = "CSSParserDeclaration", .globals = null, .reason = css_parser_api },
    .{ .interface = "CSSParserFunction", .globals = null, .reason = css_parser_api },
    .{ .interface = "CSSParserQualifiedRule", .globals = null, .reason = css_parser_api },
    .{ .interface = "CSSParserRule", .globals = null, .reason = css_parser_api },
    .{ .interface = "CSSParserValue", .globals = null, .reason = css_parser_api },
    .{ .interface = "CSSRGB", .globals = null, .reason = typed_om_color },
    .{ .interface = "CSSSupportsConditionRule", .globals = null, .reason = css_conditional_5 },
    .{ .interface = "CaptureActionEvent", .globals = null, .reason = media_extras },
    .{ .interface = "CapturedMouseEvent", .globals = null, .reason = captured_mouse_events },
    .{ .interface = "ContactAddress", .globals = null, .reason = contact_address },
    .{ .interface = "ContactsManager", .globals = null, .reason = android_only },
    .{ .interface = "ContentIndex", .globals = null, .reason = android_only },
    .{ .interface = "ContentIndexEvent", .globals = null, .reason = android_only },
    .{ .interface = "CrossOriginStorageManager", .globals = null, .reason = cross_origin_storage },
    .{ .interface = "DigitalGoodsService", .globals = null, .reason = android_only },
    .{ .interface = "EpubReadingSystem", .globals = null, .reason = epub_rs },
    .{ .interface = "FaceDetector", .globals = null, .reason = shape_detection },
    .{ .interface = "Font", .globals = null, .reason = font_metrics },
    .{ .interface = "FontFaceFeatures", .globals = null, .reason = font_face_details },
    .{ .interface = "FontFacePalette", .globals = null, .reason = font_face_details },
    .{ .interface = "FontFacePalettes", .globals = null, .reason = font_face_details },
    .{ .interface = "FontFaceVariationAxis", .globals = null, .reason = font_face_details },
    .{ .interface = "FontFaceVariations", .globals = null, .reason = font_face_details },
    .{ .interface = "FontMetrics", .globals = null, .reason = font_metrics },
    .{ .interface = "GroupEffect", .globals = null, .reason = web_animations_2 },
    .{ .interface = "HID", .globals = &.{"ServiceWorker"}, .reason = hid_service_worker },
    .{ .interface = "HIDConnectionEvent", .globals = &.{"ServiceWorker"}, .reason = hid_service_worker },
    .{ .interface = "HIDDevice", .globals = &.{"ServiceWorker"}, .reason = hid_service_worker },
    .{ .interface = "HIDInputReportEvent", .globals = &.{"ServiceWorker"}, .reason = hid_service_worker },
    .{ .interface = "HTMLPortalElement", .globals = null, .reason = portals },
    .{ .interface = "HandwritingDrawing", .globals = null, .reason = android_only },
    .{ .interface = "HandwritingRecognizer", .globals = null, .reason = android_only },
    .{ .interface = "HandwritingStroke", .globals = null, .reason = android_only },
    .{ .interface = "KeyFrameRequestEvent", .globals = null, .reason = media_extras },
    .{ .interface = "LanguageModelParams", .globals = null, .reason = built_in_ai },
    .{ .interface = "LanguageModelToolCall", .globals = null, .reason = built_in_ai },
    .{ .interface = "LanguageModelToolError", .globals = null, .reason = built_in_ai },
    .{ .interface = "LanguageModelToolSuccess", .globals = null, .reason = built_in_ai },
    .{ .interface = "MIDIAccess", .globals = &.{ "DedicatedWorker", "SharedWorker", "ServiceWorker" }, .reason = midi_workers },
    .{ .interface = "MIDIConnectionEvent", .globals = &.{ "DedicatedWorker", "SharedWorker", "ServiceWorker" }, .reason = midi_workers },
    .{ .interface = "MIDIInput", .globals = &.{ "DedicatedWorker", "SharedWorker", "ServiceWorker" }, .reason = midi_workers },
    .{ .interface = "MIDIInputMap", .globals = &.{ "DedicatedWorker", "SharedWorker", "ServiceWorker" }, .reason = midi_workers },
    .{ .interface = "MIDIMessageEvent", .globals = &.{ "DedicatedWorker", "SharedWorker", "ServiceWorker" }, .reason = midi_workers },
    .{ .interface = "MIDIOutput", .globals = &.{ "DedicatedWorker", "SharedWorker", "ServiceWorker" }, .reason = midi_workers },
    .{ .interface = "MIDIOutputMap", .globals = &.{ "DedicatedWorker", "SharedWorker", "ServiceWorker" }, .reason = midi_workers },
    .{ .interface = "MIDIPort", .globals = &.{ "DedicatedWorker", "SharedWorker", "ServiceWorker" }, .reason = midi_workers },
    .{ .interface = "ML", .globals = null, .reason = webnn },
    .{ .interface = "MLContext", .globals = null, .reason = webnn },
    .{ .interface = "MLGraph", .globals = null, .reason = webnn },
    .{ .interface = "MLGraphBuilder", .globals = null, .reason = webnn },
    .{ .interface = "MLOperand", .globals = null, .reason = webnn },
    .{ .interface = "MLTensor", .globals = null, .reason = webnn },
    .{ .interface = "Magnetometer", .globals = null, .reason = sensor_extra_classes },
    .{ .interface = "MediaStreamTrackAudioStats", .globals = &.{"DedicatedWorker"}, .reason = track_stats_dedicated_worker },
    .{ .interface = "MediaStreamTrackHandle", .globals = null, .reason = media_extras },
    .{ .interface = "MediaStreamTrackVideoStats", .globals = &.{"DedicatedWorker"}, .reason = track_stats_dedicated_worker },
    .{ .interface = "ModelContext", .globals = null, .reason = webmcp },
    .{ .interface = "NDEFMessage", .globals = null, .reason = android_only },
    .{ .interface = "NDEFReader", .globals = null, .reason = android_only },
    .{ .interface = "NDEFReadingEvent", .globals = null, .reason = android_only },
    .{ .interface = "NDEFRecord", .globals = null, .reason = android_only },
    .{ .interface = "NamedFlow", .globals = null, .reason = css_regions },
    .{ .interface = "NamedFlowMap", .globals = null, .reason = css_regions },
    .{ .interface = "NavigationEvent", .globals = null, .reason = css_nav },
    .{ .interface = "PerformanceContainerTiming", .globals = null, .reason = container_timing },
    .{ .interface = "PointerTimeline", .globals = null, .reason = pointer_animations },
    .{ .interface = "PortalActivateEvent", .globals = null, .reason = portals },
    .{ .interface = "PortalHost", .globals = null, .reason = portals },
    .{ .interface = "PreferenceManager", .globals = null, .reason = mediaqueries_5 },
    .{ .interface = "PreferenceObject", .globals = null, .reason = mediaqueries_5 },
    .{ .interface = "Profiler", .globals = &.{ "DedicatedWorker", "SharedWorker", "ServiceWorker" }, .reason = profiler_workers },
    .{ .interface = "Proofreader", .globals = null, .reason = built_in_ai },
    .{ .interface = "ProximitySensor", .globals = null, .reason = sensor_extra_classes },
    .{ .interface = "RTCIdentityAssertion", .globals = null, .reason = media_extras },
    .{ .interface = "RTCRtpSFrameDecryptor", .globals = null, .reason = media_extras },
    .{ .interface = "RTCRtpSFrameEncryptor", .globals = null, .reason = media_extras },
    .{ .interface = "Rewriter", .globals = null, .reason = built_in_ai },
    .{ .interface = "SFrameDecryptorStream", .globals = null, .reason = media_extras },
    .{ .interface = "SFrameEncryptorStream", .globals = null, .reason = media_extras },
    .{ .interface = "SFrameTransformErrorEvent", .globals = null, .reason = media_extras },
    .{ .interface = "Sensor", .globals = &.{"DedicatedWorker"}, .reason = sensor_dedicated_worker },
    .{ .interface = "SensorErrorEvent", .globals = &.{"DedicatedWorker"}, .reason = sensor_dedicated_worker },
    .{ .interface = "SequenceEffect", .globals = null, .reason = web_animations_2 },
    .{ .interface = "ShadowAnimation", .globals = null, .reason = svg_shadow_animation },
    .{ .interface = "StorageAccessHandle", .globals = null, .reason = storage_access_handle },
    .{ .interface = "TextDetector", .globals = null, .reason = shape_detection },
    .{ .interface = "ToolActivatedEvent", .globals = null, .reason = webmcp },
    .{ .interface = "ToolCancelEvent", .globals = null, .reason = webmcp },
    .{ .interface = "USB", .globals = &.{ "SharedWorker", "ServiceWorker" }, .reason = usb_workers },
    .{ .interface = "USBAlternateInterface", .globals = &.{ "SharedWorker", "ServiceWorker" }, .reason = usb_workers },
    .{ .interface = "USBConfiguration", .globals = &.{ "SharedWorker", "ServiceWorker" }, .reason = usb_workers },
    .{ .interface = "USBConnectionEvent", .globals = &.{ "SharedWorker", "ServiceWorker" }, .reason = usb_workers },
    .{ .interface = "USBDevice", .globals = &.{ "SharedWorker", "ServiceWorker" }, .reason = usb_workers },
    .{ .interface = "USBEndpoint", .globals = &.{ "SharedWorker", "ServiceWorker" }, .reason = usb_workers },
    .{ .interface = "USBInTransferResult", .globals = &.{ "SharedWorker", "ServiceWorker" }, .reason = usb_workers },
    .{ .interface = "USBInterface", .globals = &.{ "SharedWorker", "ServiceWorker" }, .reason = usb_workers },
    .{ .interface = "USBIsochronousInTransferPacket", .globals = &.{ "SharedWorker", "ServiceWorker" }, .reason = usb_workers },
    .{ .interface = "USBIsochronousInTransferResult", .globals = &.{ "SharedWorker", "ServiceWorker" }, .reason = usb_workers },
    .{ .interface = "USBIsochronousOutTransferPacket", .globals = &.{ "SharedWorker", "ServiceWorker" }, .reason = usb_workers },
    .{ .interface = "USBIsochronousOutTransferResult", .globals = &.{ "SharedWorker", "ServiceWorker" }, .reason = usb_workers },
    .{ .interface = "USBOutTransferResult", .globals = &.{ "SharedWorker", "ServiceWorker" }, .reason = usb_workers },
    .{ .interface = "USBPermissionResult", .globals = null, .reason = usb_workers },
    .{ .interface = "UncalibratedMagnetometer", .globals = null, .reason = sensor_extra_classes },
    .{ .interface = "ValueEvent", .globals = null, .reason = bluetooth_extras },
    .{ .interface = "WebTransportWriter", .globals = null, .reason = webtransport_writer },
    .{ .interface = "WorkletAnimation", .globals = null, .reason = animation_worklet },
    .{ .interface = "Writer", .globals = null, .reason = built_in_ai },
    .{ .interface = "XRBody", .globals = null, .reason = webxr_extras },
    .{ .interface = "XRBodySpace", .globals = null, .reason = webxr_extras },
    .{ .interface = "XRGPUBinding", .globals = null, .reason = webxr_extras },
    .{ .interface = "XRGPUDepthInformation", .globals = null, .reason = webxr_extras },
    .{ .interface = "XRGPUSubImage", .globals = null, .reason = webxr_extras },
    .{ .interface = "XRMediaBinding", .globals = null, .reason = webxr_extras },
    .{ .interface = "XRMesh", .globals = null, .reason = webxr_extras },
    .{ .interface = "XRMeshSet", .globals = null, .reason = webxr_extras },
    .{ .interface = "XRPermissionStatus", .globals = null, .reason = webxr_extras },
};

/// The entry for `interface` in `entries`, if any.
pub fn find(entries: []const Removal, interface: []const u8) ?Removal {
    for (entries) |entry| {
        if (std.mem.eql(u8, entry.interface, interface)) return entry;
    }
    return null;
}

/// Whether [Exposed] identifier `exposed` covers global `global`: the same
/// name, `*` (every global), or Worker / Worklet for each of their kinds.
fn covers(exposed: []const u8, global: []const u8) bool {
    if (std.mem.eql(u8, exposed, "*") or std.mem.eql(u8, exposed, global)) return true;
    const workers = [_][]const u8{ "DedicatedWorker", "SharedWorker", "ServiceWorker" };
    const worklets = [_][]const u8{ "PaintWorklet", "LayoutWorklet", "AnimationWorklet", "AudioWorklet" };
    const kinds: []const []const u8 = if (std.mem.eql(u8, exposed, "Worker")) &workers else if (std.mem.eql(u8, exposed, "Worklet")) &worklets else return false;
    for (kinds) |kind| if (std.mem.eql(u8, kind, global)) return true;
    return false;
}

/// What makes `entry` stale for an interface whose [Exposed] names
/// `exposed` (and which is [LegacyNoInterfaceObject] when `no_interface_object`),
/// or null when it is not.
pub fn problem(entry: Removal, exposed: []const []const u8, no_interface_object: bool) ?[]const u8 {
    if (no_interface_object) return "the interface is [LegacyNoInterfaceObject] already";
    if (exposed.len == 0) return "the interface has no [Exposed]";
    const globals = entry.globals orelse return null;
    if (globals.len == 0) return "the entry names no global (null means every global)";
    for (globals) |global| {
        var covered = false;
        for (exposed) |name| {
            if (covers(name, global)) covered = true;
        }
        if (!covered) return "the interface is not exposed in a global the entry names";
    }
    return null;
}

test "the table names each interface once, with a reason, and never one the browsers expose" {
    for (table, 0..) |entry, i| {
        try std.testing.expect(entry.reason.len > 0);
        for (table[i + 1 ..]) |other| try std.testing.expect(!std.mem.eql(u8, entry.interface, other.interface));
    }
    // MathMLAnchorElement: newer spec (w3c/mathml-core#326) that Crane
    // implements while Chromium catches up; HTMLInstallElement: Chrome 158
    // ships it.
    try std.testing.expect(find(&table, "MathMLAnchorElement") == null);
    try std.testing.expect(find(&table, "HTMLInstallElement") == null);
}

test "Worker covers each worker kind, Worklet each worklet, * every global" {
    try std.testing.expect(covers("Worker", "SharedWorker"));
    try std.testing.expect(!covers("Worker", "Window"));
    try std.testing.expect(covers("Worklet", "PaintWorklet"));
    try std.testing.expect(covers("*", "ServiceWorker"));
    try std.testing.expect(!covers("DedicatedWorker", "SharedWorker"));
}
