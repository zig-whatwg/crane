import XCTest
@testable import Crane

/// Tests for CranePlatform initialization and configuration.
final class PlatformTests: XCTestCase {
    
    // MARK: - Initialization
    
    func testPlatformCreation() {
        let platform = CranePlatform()
        XCTAssertNotNil(platform)
    }
    
    func testPlatformWithCustomEngine() {
        let platform = CranePlatform()
        platform.engine = .quickJS
        XCTAssertEqual(platform.engine, .quickJS)
    }
    
    func testDefaultEngine() {
        let platform = CranePlatform()
        // Default should be JSC on Apple platforms
        #if os(iOS) || os(macOS)
        XCTAssertEqual(platform.engine, .javaScriptCore)
        #endif
    }
    
    // MARK: - Version Info
    
    func testABIVersion() {
        let version = CranePlatform.abiVersion
        XCTAssertGreaterThan(version, 0, "ABI version should be positive")
    }
    
    // MARK: - Capability Configuration
    
    func testCapabilityEnumValues() {
        XCTAssertEqual(Capability.clipboard.rawValue, 0)
        XCTAssertEqual(Capability.timer.rawValue, 1)
        XCTAssertEqual(Capability.network.rawValue, 2)
        XCTAssertEqual(Capability.storage.rawValue, 3)
        XCTAssertEqual(Capability.layout.rawValue, 4)
        XCTAssertEqual(Capability.ui.rawValue, 5)
    }
    
    func testAllCapabilitiesCount() {
        XCTAssertEqual(Capability.allCases.count, 31)
    }
    
    func testCapabilityDisplayNames() {
        XCTAssertEqual(Capability.clipboard.displayName, "Clipboard")
        XCTAssertEqual(Capability.network.displayName, "Network")
        XCTAssertEqual(Capability.storage.displayName, "Storage")
        XCTAssertEqual(Capability.geolocation.displayName, "Geolocation")
    }
    
    // MARK: - Provider Configuration
    
    #if os(iOS) || os(macOS)
    @available(iOS 17.0, macOS 14.0, *)
    func testSetClipboardProvider() {
        let platform = CranePlatform()
        let provider = iOSClipboardProvider()
        platform.clipboardProvider = provider
        XCTAssertNotNil(platform.clipboardProvider)
    }
    
    func testSetTimerProvider() {
        let platform = CranePlatform()
        let provider = iOSTimerProvider()
        platform.timerProvider = provider
        XCTAssertNotNil(platform.timerProvider)
    }
    
    @available(iOS 17.0, macOS 14.0, *)
    func testSetNetworkProvider() {
        let platform = CranePlatform()
        let provider = iOSNetworkProvider()
        platform.networkProvider = provider
        XCTAssertNotNil(platform.networkProvider)
    }
    
    func testSetStorageProvider() {
        let platform = CranePlatform()
        let provider = iOSStorageProvider()
        platform.storageProvider = provider
        XCTAssertNotNil(platform.storageProvider)
    }
    
    @available(iOS 17.0, macOS 14.0, *)
    func testSetMultipleProviders() {
        let platform = CranePlatform()
        platform.clipboardProvider = iOSClipboardProvider()
        platform.timerProvider = iOSTimerProvider()
        platform.networkProvider = iOSNetworkProvider()
        platform.storageProvider = iOSStorageProvider()
        
        XCTAssertNotNil(platform.clipboardProvider)
        XCTAssertNotNil(platform.timerProvider)
        XCTAssertNotNil(platform.networkProvider)
        XCTAssertNotNil(platform.storageProvider)
    }
    #endif
    
    // MARK: - JS Engine Tests
    
    func testJSEngineRecommended() {
        let recommended = JSEngine.recommended
        #if os(iOS) || os(macOS) || os(tvOS) || os(watchOS)
        XCTAssertEqual(recommended, .javaScriptCore)
        #else
        XCTAssertEqual(recommended, .quickJS)
        #endif
    }
    
    func testJSEngineDisplayNames() {
        XCTAssertEqual(JSEngine.javaScriptCore.displayName, "JavaScriptCore")
        XCTAssertEqual(JSEngine.v8.displayName, "V8")
        XCTAssertEqual(JSEngine.quickJS.displayName, "QuickJS")
    }
    
    func testJSEngineAvailability() {
        #if os(iOS) || os(macOS) || os(tvOS) || os(watchOS)
        XCTAssertTrue(JSEngine.javaScriptCore.isAvailable)
        #endif
        XCTAssertTrue(JSEngine.quickJS.isAvailable)
    }
    
    // MARK: - Error Tests
    
    func testErrorDescriptions() {
        XCTAssertNotNil(CraneError.initializationFailed.errorDescription)
        XCTAssertNotNil(CraneError.contextCreationFailed.errorDescription)
        XCTAssertNotNil(CraneError.notInitialized.errorDescription)
        XCTAssertNotNil(CraneError.capabilityNotAvailable(.clipboard).errorDescription)
        XCTAssertNotNil(CraneError.operationFailed("test").errorDescription)
    }
    
    func testErrorEquality() {
        XCTAssertEqual(
            CraneError.capabilityNotAvailable(.clipboard),
            CraneError.capabilityNotAvailable(.clipboard)
        )
        XCTAssertNotEqual(
            CraneError.capabilityNotAvailable(.clipboard),
            CraneError.capabilityNotAvailable(.network)
        )
    }
}
