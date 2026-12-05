# Spec Compliance: wpt.fyi's Chrome runs enable features Chrome does not ship

**Date**: 2026-12-03
**Lesson**: A Chrome PASS on wpt.fyi, even on the "stable" run, does not show that Chrome ships the feature: wptrunner starts Chrome with features turned on that are off by default. Probe a default Chrome build before you count it as a shipper.

**Why**: Golden rule 2 counts only a browser that ships the feature by default (lesson spec-compliance-a-browser-ships-a-feature-only-if-its-default-says-so). wptrunner's `tools/wptrunner/wptrunner/browsers/chrome.py` adds `--enable-features=` for GenericSensorExtraClasses (Ambient Light, Magnetometer, Proximity), WebMachineLearningNeuralNetwork (WebNN), WebAppInstallation and InstallElement, on-device Web Speech, SecurePaymentConfirmationBrowser and Device Bound Sessions, and `--enable-blink-features=MojoJS,MojoJSTest` when mojojs is on. This happens on every channel, stable included. (`--enable-experimental-web-platform-features` is the only switch it leaves off for stable.) So the stable run reports those features as passing.

**What Happened**: Lane exposure1 (#30) audited the interface objects Crane exposes that no browser exposes. wpt.fyi's aligned stable run of 2026-12-02 (Chrome 158.0.8127.91) passes webnn/idlharness 639/641, ambient-light/idlharness 12/12 and generic-sensor/idlharness 36/36, including "ML interface: existence and properties of interface object". Read that way, Chrome ships WebNN and the extra sensors. Lane exposure1 probed Object.getOwnPropertyNames(self) on the same Chrome build, headless with a default profile, on a secure origin, in a Window and in dedicated, shared and service workers. It has no ML, AmbientLightSensor, Magnetometer or ProximitySensor. Blink's runtime_enabled_features.json5 agrees: SensorExtraClasses is "experimental". The probe also caught a version step: Chrome 157 had no HTMLInstallElement, Chrome 158 ships it, so the install element stays exposed.

**Fix**:
1. Take "does Chrome ship X" from a default build of the exact version wpt.fyi ran: run a probe of the global's own properties (tmp/probes/exposure1/pages/collect.js) in headless Chrome with a throwaway profile, on an http://127.0.0.1 page so that [SecureContext] interfaces count.
2. Before you cite a wpt.fyi Chrome result as shipping evidence, grep chrome.py for the feature's flag (`--enable-features`, `--enable-blink-features`).
3. Use wpt.fyi for what it is good at: each browser's subtest results, which give the subtest cost of a change.

**Takeaway**: **wpt.fyi's Chrome is Chrome with test flags on. "Ships" comes from a default build's globals, not from a green idlharness row.**
