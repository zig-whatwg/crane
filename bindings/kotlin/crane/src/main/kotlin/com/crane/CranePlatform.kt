package com.crane

import com.crane.internal.JNIBridge
import com.crane.providers.*

/**
 * Main entry point for the Crane platform backend.
 *
 * `CranePlatform` is the unified interface for embedders to provide platform
 * capabilities to Crane. It wraps the native library and
 * provides a Kotlin-native API.
 *
 * ## Example Usage
 *
 * ```kotlin
 * val platform = CranePlatform()
 *
 * // Configure capabilities
 * platform.clipboardProvider = MyClipboardProvider()
 * platform.storageProvider = MyStorageProvider()
 *
 * // Create a context
 * val context = platform.createContext()
 *
 * // Use the context...
 * ```
 */
class CranePlatform : AutoCloseable {

    // MARK: - Properties

    /**
     * Native handle to the platform instance.
     */
    private var nativeHandle: Long = 0

    /**
     * The JavaScript engine to use.
     */
    var engine: JSEngine = JSEngine.QUICKJS

    // MARK: - Provider Properties

    /**
     * Clipboard capability provider.
     */
    var clipboardProvider: ClipboardProvider? = null

    /**
     * Timer capability provider.
     */
    var timerProvider: TimerProvider? = null

    /**
     * Network capability provider.
     */
    var networkProvider: NetworkProvider? = null

    /**
     * Storage capability provider.
     */
    var storageProvider: StorageProvider? = null

    /**
     * File system capability provider.
     */
    var fileSystemProvider: FileSystemProvider? = null

    /**
     * Geolocation capability provider.
     */
    var geolocationProvider: GeolocationProvider? = null

    /**
     * Notification capability provider.
     */
    var notificationProvider: NotificationProvider? = null

    /**
     * UI capability provider.
     */
    var uiProvider: UIProvider? = null

    // MARK: - Initialization

    /**
     * Initializes the platform with configured capabilities.
     *
     * @throws CraneException if initialization fails.
     */
    fun initialize() {
        if (nativeHandle != 0L) return

        nativeHandle = JNIBridge.platformCreate()
        if (nativeHandle == 0L) {
            throw CraneException("Failed to initialize the Crane platform")
        }

        // Configure VTables based on providers
        configureVTables()
    }

    /**
     * Creates a new execution context (realm/window).
     *
     * @return A new [CraneContext] instance.
     * @throws CraneException if context creation fails.
     */
    fun createContext(): CraneContext {
        initialize()
        return CraneContext(this)
    }

    // MARK: - Capabilities

    /**
     * Checks if a capability is available.
     *
     * @param capability The capability to check.
     * @return `true` if the capability is configured.
     */
    fun hasCapability(capability: Capability): Boolean {
        if (nativeHandle == 0L) return false
        return JNIBridge.platformHasCapability(nativeHandle, capability.value)
    }

    /**
     * Returns a list of all configured capabilities.
     */
    val configuredCapabilities: List<Capability>
        get() = Capability.entries.filter { hasCapability(it) }

    // MARK: - Internal

    internal val handle: Long
        get() = nativeHandle

    private fun configureVTables() {
        // VTable configuration will call back to providers via JNI
    }

    // MARK: - Cleanup

    override fun close() {
        if (nativeHandle != 0L) {
            JNIBridge.platformDestroy(nativeHandle)
            nativeHandle = 0
        }
    }

    companion object {
        /**
         * Returns the expected ABI version.
         */
        val abiVersion: Int
            get() = JNIBridge.expectedVersion()

        /**
         * Loads the native library: the JNI bridge (CMakeLists.txt's
         * crane-jni), which links libcrane_platform and libcrane. Until
         * GitHub #519 this loaded libwhatwg, which holds no JNI method.
         */
        init {
            System.loadLibrary("crane-jni")
        }
    }
}

/**
 * Errors that can occur when using CranePlatform.
 */
class CraneException(message: String, cause: Throwable? = null) : Exception(message, cause)

/**
 * Platform capabilities that can be provided.
 */
enum class Capability(val value: Int) {
    CLIPBOARD(0),
    TIMER(1),
    NETWORK(2),
    STORAGE(3),
    LAYOUT(4),
    UI(5),
    SCREEN(6),
    NOTIFICATION(7),
    PUSH(8),
    SHARE(9),
    FILE_SYSTEM(10),
    GEOLOCATION(11),
    BLUETOOTH(12),
    USB(13),
    SERIAL(14),
    HID(15),
    NFC(16),
    DEVICE_ORIENTATION(17),
    VIBRATION(18),
    BATTERY(19),
    WAKE_LOCK(20),
    WEBRTC(21),
    MEDIA(22),
    AUDIO(23),
    SPEECH(24),
    GAMEPAD(25),
    SENSOR(26),
    CREDENTIALS(27),
    WEBAUTHN(28),
    PERMISSIONS(29),
    PAYMENT(30);
}
