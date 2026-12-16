import Foundation
import CCrane

/// An execution context (realm/window) for running JavaScript.
///
/// A context represents an isolated JavaScript environment with its own
/// global object and execution state. Multiple contexts can exist within
/// a single platform instance.
///
/// ## Example Usage
///
/// ```swift
/// let platform = CranePlatform()
/// let context = try platform.createContext()
///
/// // Execute JavaScript
/// let result = try context.evaluate("1 + 1")
///
/// // Clean up
/// context.destroy()
/// ```
///
/// - Note: Context execution is not wired yet: this binding imports only the
///   platform backend (include/crane_platform.h). Crane's host API,
///   include/crane.h, does the work - a Browser with a tab
///   (crane_browser_create, crane_tab_create, crane_tab_evaluate) - and each
///   Browser runs its own event loop on a thread of its own, so there is no
///   event loop to run or step from here (GitHub #519).
///
public final class CraneContext {
    
    // MARK: - Properties
    
    /// The platform this context belongs to.
    public private(set) weak var platform: CranePlatform?
    
    /// The underlying C context handle.
    internal var handle: OpaquePointer?
    
    /// Whether the context has been destroyed.
    public private(set) var isDestroyed: Bool = false
    
    // MARK: - Initialization
    
    /// Creates a new context within the given platform.
    ///
    /// - Parameter platform: The platform to create the context in.
    /// - Throws: `CraneError` if context creation fails.
    internal init(platform: CranePlatform) throws {
        self.platform = platform
        
        guard platform.handle != nil else {
            throw CraneError.notInitialized
        }
        
        // Not wired yet to include/crane.h (see the type's note): a context
        // without a C handle, so the Swift API can be tested meanwhile.
        self.handle = nil
    }
    
    deinit {
        destroy()
    }
    
    // MARK: - Lifecycle
    
    /// Destroys the context and releases resources.
    ///
    /// After calling this method, the context can no longer be used.
    public func destroy() {
        guard !isDestroyed else { return }
        
        // crane_browser_destroy, once the context is wired to include/crane.h.
        self.handle = nil
        isDestroyed = true
    }
    
    // MARK: - JavaScript Execution
    
    /// Evaluates JavaScript code in this context.
    ///
    /// - Parameter script: The JavaScript code to execute.
    /// - Returns: The result of the evaluation as a string representation.
    /// - Throws: `CraneError` if evaluation fails.
    ///
    /// - Note: Not wired yet to include/crane.h's crane_tab_evaluate (see
    ///   the type's note).
    public func evaluate(_ script: String) throws -> String? {
        guard !isDestroyed else {
            throw CraneError.notInitialized
        }
        
        // Not wired yet to include/crane.h's crane_tab_evaluate.
        throw CraneError.operationFailed("JavaScript evaluation not yet implemented")
    }
}

// MARK: - CraneRealm Type Alias

/// A realm is a JavaScript execution environment.
///
/// In WHATWG terminology, a realm is associated with a global object
/// (like Window or WorkerGlobalScope). This type alias provides
/// semantic clarity when working with different execution contexts.
public typealias CraneRealm = CraneContext
