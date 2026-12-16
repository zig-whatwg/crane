package com.crane

import com.crane.internal.JNIBridge

/**
 * An execution context (realm/window) for running JavaScript.
 *
 * A context represents an isolated JavaScript environment with its own
 * global object and execution state. Multiple contexts can exist within
 * a single platform instance. Each is a Crane Browser with one tab
 * (include/crane.h), which runs its own event loop on a thread of its own:
 * there is no event loop to run or step from here (GitHub #519).
 *
 * ## Example Usage
 *
 * ```kotlin
 * val platform = CranePlatform()
 * val context = platform.createContext()
 *
 * // Execute JavaScript
 * val result = context.evaluate("1 + 1")
 *
 * // Clean up
 * context.close()
 * ```
 */
class CraneContext internal constructor(
    private val platform: CranePlatform
) : AutoCloseable {

    // MARK: - Properties

    /**
     * Native handle to the context.
     */
    private var nativeHandle: Long = 0

    /**
     * Whether the context has been destroyed.
     */
    var isDestroyed: Boolean = false
        private set

    init {
        nativeHandle = JNIBridge.contextCreate(platform.handle)
        if (nativeHandle == 0L) {
            throw CraneException("Failed to create execution context")
        }
    }

    // MARK: - JavaScript Execution

    /**
     * Evaluates JavaScript code in this context.
     *
     * @param script The JavaScript code to execute.
     * @return The completion value as a WebDriver BiDi script.RemoteValue in
     *   JSON, or null when the script threw.
     * @throws CraneException if evaluation fails.
     */
    fun evaluate(script: String): String? {
        checkNotDestroyed()
        return JNIBridge.contextEvaluate(nativeHandle, script)
    }

    // MARK: - Cleanup

    override fun close() {
        if (!isDestroyed && nativeHandle != 0L) {
            JNIBridge.contextDestroy(nativeHandle)
            nativeHandle = 0
            isDestroyed = true
        }
    }

    private fun checkNotDestroyed() {
        if (isDestroyed) {
            throw CraneException("Context has been destroyed")
        }
    }
}

/**
 * A realm is a JavaScript execution environment.
 *
 * In WHATWG terminology, a realm is associated with a global object
 * (like Window or WorkerGlobalScope). This type alias provides
 * semantic clarity when working with different execution contexts.
 */
typealias CraneRealm = CraneContext
