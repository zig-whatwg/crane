//! V8 JavaScript Engine FFI Bindings
//!
//! This module provides Zig bindings to the V8 C++ API for JavaScript execution.
//! All types and functions here map directly to V8's public API.
//!
//! **TYPE SAFETY NOTE**: All `anyopaque` usage in this file is LEGITIMATE and should
//! NOT be refactored. This is an FFI boundary where C interop requires opaque pointers.
//! See docs/type-safety.md for details.
//!
//! Reference: https://v8.github.io/api/head/

const std = @import("std");
/// RUNTIME_V8_FLAGS: the flags v8_Isolate_New starts V8 with (startForIsolate).
const snapshot_loader = @import("snapshot_loader.zig");

/// V8 Isolate - Represents an isolated instance of the V8 JavaScript engine
pub const Isolate = opaque {};

/// V8 Context - Represents a JavaScript execution context
pub const Context = opaque {};

/// V8 MicrotaskQueue - Per-context queue for microtask execution
pub const MicrotaskQueue = opaque {};

/// V8 Value - Base type for all JavaScript values
pub const Value = opaque {};

/// V8 Object - JavaScript object
pub const Object = opaque {};

/// V8 String - JavaScript string
pub const String = opaque {};

/// V8 Name - Base type for String and Symbol (used in property accessors)
pub const Name = opaque {};

/// V8 Symbol - JavaScript symbol
pub const Symbol = opaque {};

/// V8 Number - JavaScript number
pub const Number = opaque {};

/// V8 Boolean - JavaScript boolean
pub const Boolean = opaque {};

/// V8 Array - JavaScript array
pub const Array = opaque {};

/// V8 Function - JavaScript function
pub const Function = opaque {};

/// V8 Promise - JavaScript Promise object
pub const Promise = opaque {};

/// V8 PromiseResolver - Creates and resolves/rejects Promises
pub const PromiseResolver = opaque {};

/// V8 ArrayBuffer - JavaScript ArrayBuffer object
pub const ArrayBuffer = opaque {};

/// V8 FunctionTemplate - Template for creating JavaScript functions
pub const FunctionTemplate = opaque {};

/// V8 ObjectTemplate - Template for creating JavaScript objects
pub const ObjectTemplate = opaque {};

/// V8 Template - Base template type
pub const Template = opaque {};

/// V8 External - Wraps C++ pointers for storage in V8
pub const External = opaque {};

/// V8 Script - Compiled JavaScript code
pub const Script = opaque {};

/// V8 Module - ES Module
pub const Module = opaque {};

/// Property attributes (flags for property descriptors)
/// These match V8's PropertyAttribute enum
pub const PropertyAttribute = struct {
    pub const None: c_int = 0;
    pub const ReadOnly: c_int = 1 << 0;
    pub const DontEnum: c_int = 1 << 1;
    pub const DontDelete: c_int = 1 << 2;
};

/// What `v8_FunctionCallbackInfo_ReadArgument` read of an argument, with no
/// handle: the C++ side's `ArgumentRead`, field for field (perf3 phase 1b,
/// call_frame.zig).
pub const ArgumentRead = extern struct {
    kind: Kind,
    /// A string's UTF-8 (WTF-8) length in bytes: what was written when
    /// `fits`, else what a buffer must hold
    /// (`v8_FunctionCallbackInfo_ReadArgumentString`).
    length: i32,
    /// A Number's value.
    number: f64,
    /// ToBoolean of the value, whatever its kind (it runs no script).
    boolean: bool,
    /// The whole string is in the buffer.
    fits: bool,
    /// An object's internal field 0, its instance (through a legacy platform
    /// object's proxy, as `this` is read); null when it has none, and for a
    /// function. A wrapper has no other field (lane v8up A0).
    instance: ?*anyopaque,

    pub const Kind = enum(i32) {
        missing = 0,
        undefined = 1,
        null = 2,
        boolean = 3,
        number = 4,
        string = 5,
        object = 6,
        /// A Symbol, a BigInt: the general conversion decides.
        other = 7,
        _,
    };
};

/// sizeof the C++ side's ArgumentRead: a test pins `ArgumentRead`'s layout
/// against it (tests/v8/v8up_a0_wrapper_field_test.zig).
pub extern fn v8_ArgumentRead_Size() usize;

/// FunctionCallbackInfo - Encapsulates information about a function call from JavaScript
pub const FunctionCallbackInfo = opaque {
    /// Get the V8 isolate for this callback
    pub extern fn v8_FunctionCallbackInfo_GetIsolate(self: *const FunctionCallbackInfo) *Isolate;

    /// Get the number of arguments passed to the function
    pub extern fn v8_FunctionCallbackInfo_Length(self: *const FunctionCallbackInfo) c_int;

    /// Get the argument at the specified index
    pub extern fn v8_FunctionCallbackInfo_GetArgument(self: *const FunctionCallbackInfo, index: c_int) *Value;

    /// Get the 'this' object for the function call
    pub extern fn v8_FunctionCallbackInfo_This(self: *const FunctionCallbackInfo) *Object;

    /// The instance the receiver reaches (v8_Object_Instance's rule: its
    /// platform anchor's, looked through a legacy platform object's proxy; a
    /// node's; a realm's global's field); null for a receiver that is no
    /// wrapper, a severed one, or one that is not an object. Makes no handle.
    /// The brand check is the instance's state ancestry (`conv.implements`).
    pub extern fn v8_FunctionCallbackInfo_ThisInstance(self: *const FunctionCallbackInfo) ?*anyopaque;

    /// The receiver's node wrapper slot (Object::Unwrap under the node
    /// anchors' tag, the anchor's slot), for a member of a node interface;
    /// null for a receiver that is no node wrapper or one severed. Makes no
    /// handle.
    pub extern fn v8_FunctionCallbackInfo_ThisNodeSlot(self: *const FunctionCallbackInfo) ?*anyopaque;

    /// Window's window, self and frames on the getter's own global: when
    /// `this` is the current context's global, it is set as the return value
    /// and the context's Crane id (v8_Context_GetRawAddress's number, the key
    /// of context_manager's realm registry) is answered; 0 for any other
    /// receiver. An id, NOT an allocation - nothing to free (the exception to
    /// "every v8_* call returning a pointer allocates", hence a usize). No
    /// handle: Locals in the callback's own HandleScope.
    pub extern fn v8_FunctionCallbackInfo_ReturnThisIfCurrentGlobal(self: *const FunctionCallbackInfo) usize;

    /// When `this` is the current context's global, the context's Crane id
    /// (context_manager.getByKey's key); 0 for any other receiver. An id, NOT
    /// an allocation - nothing to free. No handle: Locals in the callback's
    /// own HandleScope.
    pub extern fn v8_FunctionCallbackInfo_ContextIdIfThisIsCurrentGlobal(self: *const FunctionCallbackInfo) usize;

    /// A primitive return value, written into the return slot: no handle.
    pub extern fn v8_FunctionCallbackInfo_SetReturnValueDouble(self: *const FunctionCallbackInfo, value: f64) void;
    pub extern fn v8_FunctionCallbackInfo_SetReturnValueInt32(self: *const FunctionCallbackInfo, value: i32) void;
    pub extern fn v8_FunctionCallbackInfo_SetReturnValueUint32(self: *const FunctionCallbackInfo, value: u32) void;
    pub extern fn v8_FunctionCallbackInfo_SetReturnValueBool(self: *const FunctionCallbackInfo, value: bool) void;

    /// Check if this is a constructor call (called with 'new')
    pub extern fn v8_FunctionCallbackInfo_IsConstructCall(self: *const FunctionCallbackInfo) bool;

    /// Get the holder object (the object on which the function is defined)
    pub extern fn v8_FunctionCallbackInfo_Holder(self: *const FunctionCallbackInfo) *Object;

    /// Set the return value for the function (takes Global<Value>* - DEPRECATED)
    /// DEPRECATED: Use v8_FunctionCallbackInfo_SetReturnValueLocal for Local values
    pub extern fn v8_FunctionCallbackInfo_SetReturnValue(self: *const FunctionCallbackInfo, value: *Value) void;

    /// Set the return value from a Local<Value> internal pointer
    /// This accepts the raw pointer from Local values (from v8_Global_Get, v8_Number_New, etc.)
    pub extern fn v8_FunctionCallbackInfo_SetReturnValueLocal(self: *const FunctionCallbackInfo, local_ptr: ?*anyopaque) void;

    /// Set the return value from a Global<Value>* handle
    /// This properly converts the Global to a Local before setting.
    /// Use this for values from v8_String_NewFromUtf8, v8_Number_New, etc. which return Global handles.
    pub extern fn v8_FunctionCallbackInfo_SetReturnValueGlobal(self: *const FunctionCallbackInfo, global_ptr: ?*anyopaque) void;

    /// Set the return value to `arr[index]`, read in the current context,
    /// making no handle; undefined when it cannot be read.
    pub extern fn v8_FunctionCallbackInfo_SetReturnValueArrayElement(self: *const FunctionCallbackInfo, arr: *Array, index: u32) void;

    /// Get data associated with the function template
    pub extern fn v8_FunctionCallbackInfo_Data(self: *const FunctionCallbackInfo) *Value;

    /// The function template's data as an unsigned 32-bit integer, read with
    /// no handle; maxInt(u32) when it is not one.
    pub extern fn v8_FunctionCallbackInfo_DataUint32(self: *const FunctionCallbackInfo) u32;

    /// Get the creation context of the target function being called.
    /// This is critical for cross-realm support: when calling
    /// other.SomeInterface.prototype.method.call(obj), we need the context
    /// where 'method' was instantiated (the iframe's context).
    pub extern fn v8_FunctionCallbackInfo_GetFunctionCreationContext(self: *const FunctionCallbackInfo) ?*Context;

    pub inline fn getIsolate(self: *const FunctionCallbackInfo) *Isolate {
        return v8_FunctionCallbackInfo_GetIsolate(self);
    }

    pub inline fn length(self: *const FunctionCallbackInfo) c_int {
        return v8_FunctionCallbackInfo_Length(self);
    }

    pub inline fn get(self: *const FunctionCallbackInfo, index: c_int) *Value {
        return v8_FunctionCallbackInfo_GetArgument(self, index);
    }

    pub inline fn getThis(self: *const FunctionCallbackInfo) *Object {
        return v8_FunctionCallbackInfo_This(self);
    }

    pub inline fn isConstructCall(self: *const FunctionCallbackInfo) bool {
        return v8_FunctionCallbackInfo_IsConstructCall(self);
    }

    pub inline fn getHolder(self: *const FunctionCallbackInfo) *Object {
        return v8_FunctionCallbackInfo_Holder(self);
    }

    pub inline fn setReturnValue(self: *const FunctionCallbackInfo, value: *Value) void {
        // Use the Global variant - our FFI functions (v8_String_NewFromUtf8, v8_Number_New, etc.)
        // return Global<T>* handles, not Local<Value> internal pointers.
        // The Global variant properly converts Global to Local before setting.
        //
        // IMPORTANT: The value MUST be a Global<Value>* (from v8_String_NewFromUtf8, etc.)
        // NOT a Local pointer (from v8_Global_Get). If you're getting crashes here,
        // check that all code paths returning to setReturnValue go through proper
        // Global handle creation.
        v8_FunctionCallbackInfo_SetReturnValueGlobal(self, @ptrCast(value));
    }

    pub inline fn getData(self: *const FunctionCallbackInfo) *Value {
        return v8_FunctionCallbackInfo_Data(self);
    }

    /// Get the creation context of the target function being called.
    /// For cross-realm support: returns the context where the method was instantiated.
    pub inline fn getFunctionCreationContext(self: *const FunctionCallbackInfo) ?*Context {
        return v8_FunctionCallbackInfo_GetFunctionCreationContext(self);
    }

    /// A string result, `length` bytes of ASCII (`one_byte`) or well-formed
    /// UTF-8, made in the callback's own HandleScope and set into the return
    /// slot: no handle (perf3 phase 1b). Undefined when V8 refuses the length.
    pub extern fn v8_FunctionCallbackInfo_SetReturnString(self: *const FunctionCallbackInfo, bytes: [*]const u8, length: c_int, one_byte: bool) void;

    /// A null result: the root, no handle.
    pub extern fn v8_FunctionCallbackInfo_SetReturnNull(self: *const FunctionCallbackInfo) void;

    /// Argument `index`, read with no handle (`ArgumentRead`): a String's
    /// WTF-8 into `buffer` when it fits.
    pub extern fn v8_FunctionCallbackInfo_ReadArgument(self: *const FunctionCallbackInfo, index: c_int, out: *ArgumentRead, buffer: [*]u8, capacity: c_int) void;

    /// A String argument too long for ReadArgument's buffer, whole, into
    /// `buffer` of `length` bytes; the bytes written, or -1.
    pub extern fn v8_FunctionCallbackInfo_ReadArgumentString(self: *const FunctionCallbackInfo, index: c_int, buffer: [*]u8, length: c_int) c_int;

    /// Get the NewTarget for constructor calls.
    /// Returns the function that was called with 'new', which may be different from
    /// the constructor when subclassing (Reflect.construct) or using bound functions.
    /// Returns null for non-construct calls.
    pub extern fn v8_FunctionCallbackInfo_NewTarget(self: *const FunctionCallbackInfo) ?*Value;

    /// Get the NewTarget value for this constructor call.
    /// For cross-realm constructor support per WebIDL §3.7.2:
    /// - Objects should be created in GetFunctionRealm(NewTarget) realm
    /// - Returns null for non-construct calls
    pub inline fn getNewTarget(self: *const FunctionCallbackInfo) ?*Value {
        return v8_FunctionCallbackInfo_NewTarget(self);
    }
};

/// PropertyCallbackInfo - Encapsulates information about a property access from JavaScript
pub const PropertyCallbackInfo = opaque {
    /// Get the V8 isolate for this callback
    pub extern fn v8_PropertyCallbackInfo_GetIsolate(self: *const PropertyCallbackInfo) *Isolate;

    /// The object that has the interceptor or accessor - WebIDL's O. V8 >= 14
    /// gives a property callback no receiver (PropertyCallbackInfo::This() is
    /// gone, 24eb3c4ba35); v8_wrapper.cpp v8_PropertyCallbackInfo_Holder says
    /// why the holder is what the algorithms ask for.
    pub extern fn v8_PropertyCallbackInfo_Holder(self: *const PropertyCallbackInfo) ?*Object;

    /// The instance of the object that has the interceptor (V8's HolderV2) -
    /// WebIDL's O for an indexed [[Get]] or [[HasProperty]], the list for
    /// `heir[i]` too - by v8_Object_Instance's rule, or null when it reaches
    /// none. Makes no handle (the C++ side says why that matters).
    pub extern fn v8_PropertyCallbackInfo_HolderInstance(self: *const PropertyCallbackInfo) ?*anyopaque;

    /// Whether the return value set so far is undefined. Makes no handle.
    pub extern fn v8_PropertyCallbackInfo_ReturnValueIsUndefined(self: *const PropertyCallbackInfo) bool;

    /// A query interceptor's answer, the property's attributes: a Smi in the
    /// return slot, no handle.
    pub extern fn v8_PropertyCallbackInfo_SetReturnValueInt32(self: *const PropertyCallbackInfo, value: i32) void;

    /// A deleter interceptor's answer, what `delete` evaluates to: a
    /// boolean in the return slot, no handle.
    pub extern fn v8_PropertyCallbackInfo_SetReturnValueBool(self: *const PropertyCallbackInfo, value: bool) void;

    /// Set the return value for the getter
    pub extern fn v8_PropertyCallbackInfo_SetReturnValue(self: *const PropertyCallbackInfo, value: *Value) void;

    /// Set return value to undefined (for prototype property access)
    pub extern fn v8_PropertyCallbackInfo_SetUndefined(self: *const PropertyCallbackInfo) void;

    /// Get data associated with the accessor
    pub extern fn v8_PropertyCallbackInfo_Data(self: *const PropertyCallbackInfo) *Value;

    /// Whether a setter, definer or deleter interceptor should throw (strict
    /// mode). Only those ask: the C++ side reads the info as the
    /// PropertyCallbackInfo<Boolean> V8 >= 14 passes them, the only kind it
    /// answers for (a Value one says false in strict mode too).
    pub extern fn v8_PropertyCallbackInfo_ShouldThrowOnError(self: *const PropertyCallbackInfo) bool;

    pub inline fn getIsolate(self: *const PropertyCallbackInfo) *Isolate {
        return v8_PropertyCallbackInfo_GetIsolate(self);
    }

    pub inline fn getHolder(self: *const PropertyCallbackInfo) ?*Object {
        return v8_PropertyCallbackInfo_Holder(self);
    }

    pub inline fn holderInstance(self: *const PropertyCallbackInfo) ?*anyopaque {
        return v8_PropertyCallbackInfo_HolderInstance(self);
    }

    pub inline fn returnValueIsUndefined(self: *const PropertyCallbackInfo) bool {
        return v8_PropertyCallbackInfo_ReturnValueIsUndefined(self);
    }

    pub inline fn setReturnValueInt32(self: *const PropertyCallbackInfo, value: i32) void {
        v8_PropertyCallbackInfo_SetReturnValueInt32(self, value);
    }

    pub inline fn setReturnValueBool(self: *const PropertyCallbackInfo, value: bool) void {
        v8_PropertyCallbackInfo_SetReturnValueBool(self, value);
    }

    pub inline fn setReturnValue(self: *const PropertyCallbackInfo, value: *Value) void {
        v8_PropertyCallbackInfo_SetReturnValue(self, value);
    }

    pub inline fn setUndefined(self: *const PropertyCallbackInfo) void {
        v8_PropertyCallbackInfo_SetUndefined(self);
    }

    pub inline fn getData(self: *const PropertyCallbackInfo) *Value {
        return v8_PropertyCallbackInfo_Data(self);
    }

    /// Check if errors should throw (indicates strict mode)
    /// Returns true if we're in strict mode and should throw TypeError on failure
    pub inline fn shouldThrowOnError(self: *const PropertyCallbackInfo) bool {
        return v8_PropertyCallbackInfo_ShouldThrowOnError(self);
    }
};

/// Function callback signature for V8 function calls
pub const FunctionCallback = *const fn (*const FunctionCallbackInfo) callconv(.c) void;

/// Getter callback signature for V8 property access (uses Name for modern V8 API)
pub const AccessorGetterCallback = *const fn (
    property_name: *Name,
    info: *const PropertyCallbackInfo,
) callconv(.c) void;

/// Setter callback signature for V8 property modification (uses Name for modern V8 API)
pub const AccessorSetterCallback = *const fn (
    property_name: *Name,
    value: *Value,
    info: *const PropertyCallbackInfoBoolean,
) callconv(.c) void;

/// The info of a setter or definer: V8 >= 14 types it PropertyCallbackInfo<Boolean>
/// (the setter's answer is a boolean; it was <void> before, crbug 348660658).
pub const PropertyCallbackInfoBoolean = opaque {
    pub extern fn v8_PropertyCallbackInfo_Boolean_GetIsolate(self: *const PropertyCallbackInfoBoolean) *Isolate;

    /// Check if errors should throw (indicates strict mode)
    /// Returns true if we're in strict mode and should throw TypeError on failure
    pub extern fn v8_PropertyCallbackInfo_Boolean_ShouldThrowOnError(self: *const PropertyCallbackInfoBoolean) bool;

    /// The object being set or defined on (v8_PropertyCallbackInfo_Holder says why).
    pub extern fn v8_PropertyCallbackInfo_Boolean_Holder(self: *const PropertyCallbackInfoBoolean) ?*Object;

    /// A definer or setter interceptor's "return false" (WebIDL 3.9.3):
    /// Object.defineProperty's TypeError, Reflect.defineProperty's false.
    pub extern fn v8_PropertyCallbackInfo_Boolean_SetFalse(self: *const PropertyCallbackInfoBoolean) void;

    pub inline fn getIsolate(self: *const PropertyCallbackInfoBoolean) *Isolate {
        return v8_PropertyCallbackInfo_Boolean_GetIsolate(self);
    }

    pub inline fn getHolder(self: *const PropertyCallbackInfoBoolean) ?*Object {
        return v8_PropertyCallbackInfo_Boolean_Holder(self);
    }

    pub inline fn setFalse(self: *const PropertyCallbackInfoBoolean) void {
        v8_PropertyCallbackInfo_Boolean_SetFalse(self);
    }

    /// Check if errors should throw (indicates strict mode)
    /// Returns true if we're in strict mode and should throw TypeError on failure
    pub inline fn shouldThrowOnError(self: *const PropertyCallbackInfoBoolean) bool {
        return v8_PropertyCallbackInfo_Boolean_ShouldThrowOnError(self);
    }
};

// ============================================================================
// Named Property Handler Callbacks
// ============================================================================

/// Called when JavaScript accesses a named property (e.g., obj.propertyName or obj['propertyName'])
/// Should set the return value if the property exists, or do nothing to continue the lookup chain
pub const NamedPropertyGetterCallback = *const fn (
    property: *Name,
    info: *const PropertyCallbackInfo,
) callconv(.c) Intercepted;

/// Called when JavaScript sets a named property (e.g., obj.propertyName = value)
/// Should set a return value to indicate success/failure
pub const NamedPropertySetterCallback = *const fn (
    property: *Name,
    value: *Value,
    info: *const PropertyCallbackInfo,
) callconv(.c) Intercepted;

/// Called to check if a named property exists on the object
/// Should return an integer attribute value, or do nothing if property doesn't exist
pub const NamedPropertyQueryCallback = *const fn (
    property: *Name,
    info: *const PropertyCallbackInfo,
) callconv(.c) Intercepted;

/// Called when JavaScript deletes a named property (e.g., delete obj.propertyName)
/// Should set return value to true if deletion succeeds, false if it fails
pub const NamedPropertyDeleterCallback = *const fn (
    property: *Name,
    info: *const PropertyCallbackInfo,
) callconv(.c) Intercepted;

/// Called when JavaScript enumerates object properties (e.g., for...in loop, Object.keys())
/// Should set return value to an array of property names
pub const NamedPropertyEnumeratorCallback = *const fn (
    info: *const PropertyCallbackInfo,
) callconv(.c) void;

/// Called when JavaScript accesses an indexed property (e.g., obj[0], obj[1])
/// Should set the return value if the index exists, or do nothing to continue the lookup chain
pub const IndexedPropertyGetterCallback = *const fn (
    index: u32,
    info: *const PropertyCallbackInfo,
) callconv(.c) Intercepted;

/// Indexed property setter callback with Intercepted return type
/// Called when JavaScript sets an indexed property (e.g., obj[0] = value)
/// Return Intercepted::kYes if the set was handled (or rejected with exception)
/// Return Intercepted::kNo to let V8 continue normal property setting
pub const IndexedPropertySetterCallbackIntercepted = *const fn (
    index: u32,
    value: *Value,
    info: *const PropertyCallbackInfo,
) callconv(.c) Intercepted;

// ============================================================================
// V8 API Function Declarations
// ============================================================================

// ObjectTemplate functions
pub extern fn v8_ObjectTemplate_New(isolate: *Isolate) *ObjectTemplate;
pub extern fn v8_ObjectTemplate_NewInstance(self: *ObjectTemplate, context: *Context) ?*Object;
pub extern fn v8_ObjectTemplate_SetInternalFieldCount(self: *ObjectTemplate, count: c_int) void;

// Function::NewInstance - Create object via constructor (sets up prototype chain properly)
pub extern fn v8_Function_NewInstance(function: *Function, context: *Context, argc: c_int, argv: ?[*]*Value) ?*Object;

/// Mark the object template's prototype as immutable.
/// This makes Object.setPrototypeOf(obj, newProto) throw TypeError
/// when newProto !== Object.getPrototypeOf(obj).
/// Required for WebIDL global objects (Window, WorkerGlobalScope).
pub extern fn v8_ObjectTemplate_SetImmutableProto(self: *ObjectTemplate) void;

/// Mark objects created from this template as undetectable.
/// Per ECMA-262, objects with [[IsHTMLDDA]] internal slot are "undetectable":
/// - typeof returns "undefined"
/// - == null and == undefined return true
/// - ToBoolean returns false
/// This is used for document.all (HTMLAllCollection).
/// Spec: https://tc39.es/ecma262/#sec-IsHTMLDDA-internal-slot
pub extern fn v8_ObjectTemplate_MarkAsUndetectable(self: *ObjectTemplate) void;

/// Mark the template's instances code-like ([[HostDefinedIsCodeLike]], TC39
/// Dynamic Code Brand Checks): eval/Function hand them to the code generation
/// callback as code (is_code_like). TrustedScript's instances are.
pub extern fn v8_ObjectTemplate_SetCodeLike(self: *ObjectTemplate) void;

/// Set a call-as-function handler on an ObjectTemplate.
/// This allows instances to be called like functions.
/// Required for objects marked as undetectable (like document.all).
/// The callback is invoked when instances are called with ().
pub extern fn v8_ObjectTemplate_SetCallAsFunctionHandler(
    self: *ObjectTemplate,
    callback: FunctionCallback,
    data: ?*anyopaque,
) void;

pub extern fn v8_ObjectTemplate_Set(
    self: *ObjectTemplate,
    name: *String,
    value: *Value,
) void;

/// %Symbol.iterator% as %Array.prototype.values% (non-enumerable), resolved
/// from the context each object is instantiated in.
pub extern fn v8_ObjectTemplate_SetIteratorToArrayValues(self: *ObjectTemplate) void;
pub extern fn v8_ObjectTemplate_SetValueIteratorToArrayMethods(self: *ObjectTemplate) void;

pub extern fn v8_ObjectTemplate_SetWithAttributes(
    self: *ObjectTemplate,
    name: *String,
    value: *Value,
    attributes: c_int,
) void;

/// Set a FunctionTemplate property on the ObjectTemplate with attributes.
/// Used by GlobalTemplateRegistry to attach interface constructors to the global template.
/// This is the correct way to attach FunctionTemplates (vs SetWithAttributes which expects Values).
pub extern fn v8_ObjectTemplate_SetFunctionTemplate(
    self: *ObjectTemplate,
    name: *String,
    func_tpl: *FunctionTemplate,
    attributes: c_int,
) void;

pub extern fn v8_ObjectTemplate_SetAccessor(
    self: *ObjectTemplate,
    name: *String,
    getter: ?AccessorGetterCallback,
    setter: ?AccessorSetterCallback,
    data: ?*Value,
) void;

/// Set an accessor property on the ObjectTemplate (creates visible descriptor)
/// Unlike SetAccessor, this creates property descriptors visible to Object.getOwnPropertyDescriptor
/// with { get: [Function], set: [Function] }
///
/// Uses FunctionCallback signatures (same as methods) - the getter receives no arguments,
/// the setter receives the new value as first argument. Both can access 'this' via info.getThis().
pub extern fn v8_ObjectTemplate_SetAccessorProperty(
    self: *ObjectTemplate,
    name: *String,
    getter: ?FunctionCallback,
    setter: ?FunctionCallback,
) void;

/// CSSOM 6.6.2's CSS property attributes: `count` accessors on `self`, the
/// i-th named names[i] (lengths[i] bytes), all sharing `getter` and `setter`,
/// each function's data the Integer i (v8_wrapper.cpp).
pub extern fn v8_ObjectTemplate_SetIndexedAccessorProperties(
    self: *ObjectTemplate,
    names: [*]const [*]const u8,
    lengths: [*]const usize,
    count: usize,
    getter: FunctionCallback,
    setter: FunctionCallback,
) void;

/// Set a named property handler on the ObjectTemplate
/// This intercepts all property access operations that aren't explicitly defined
pub extern fn v8_ObjectTemplate_SetNamedPropertyHandler(
    self: *ObjectTemplate,
    getter: ?NamedPropertyGetterCallback,
    setter: ?NamedPropertySetterCallback,
    query: ?NamedPropertyQueryCallback,
    deleter: ?NamedPropertyDeleterCallback,
    enumerator: ?NamedPropertyEnumeratorCallback,
    data: ?*Value,
) void;

/// Named property query callback with Intercepted return type
/// Returns Intercepted::kYes if property exists, Intercepted::kNo otherwise
pub const NamedPropertyQueryCallbackIntercepted = *const fn (
    property: *Name,
    info: *const PropertyCallbackInfo,
) callconv(.c) Intercepted;

/// Named property descriptor callback with Intercepted return type
/// Should set return value to a property descriptor object with value/writable/enumerable/configurable
/// Returns Intercepted::kYes if property exists and descriptor was set, Intercepted::kNo otherwise
pub const NamedPropertyDescriptorCallback = *const fn (
    property: *Name,
    info: *const PropertyCallbackInfo,
) callconv(.c) Intercepted;

/// V8 PropertyHandlerFlags for named property handlers
/// Must match v8-template.h PropertyHandlerFlags enum values
/// These are bit flags that can be combined (e.g., kNonMasking | kOnlyInterceptStrings = 3)
pub const PropertyHandlerFlags = enum(c_int) {
    kNone = 0,
    kNonMasking = 1, // 1 << 0 = 1 - Only intercept properties not on prototype
    kOnlyInterceptStrings = 2, // 1 << 1 = 2 - Only intercept string keys (not symbols)
    kNonMaskingAndOnlyInterceptStrings = 3, // kNonMasking | kOnlyInterceptStrings
    kHasNoSideEffect = 4, // 1 << 2 = 4
};

/// Set a named property handler with full support for legacy platform objects
/// This enables proper behavior for:
/// - obj.name (getter)
/// - Object.getOwnPropertyDescriptor(obj, name) (descriptor)
/// - Reflect.ownKeys(obj) (enumerator)
/// - 'name' in obj (query)
pub extern fn v8_ObjectTemplate_SetNamedPropertyHandlerFull(
    self: *ObjectTemplate,
    getter: ?NamedPropertyGetterCallback,
    setter: ?NamedPropertySetterCallback,
    query: ?NamedPropertyQueryCallbackIntercepted,
    deleter: ?NamedPropertyDeleterCallback,
    enumerator: ?NamedPropertyEnumeratorCallback,
    descriptor: ?NamedPropertyDescriptorCallback,
    flags: PropertyHandlerFlags,
) void;

pub const NamedPropertyDefinerCallback = *const fn (
    property: *Name,
    desc: *const PropertyDescriptor,
    info: *const PropertyCallbackInfoBoolean,
) callconv(.c) Intercepted;

pub extern fn v8_ObjectTemplate_SetNamedPropertyHandlerWithDefiner(
    self: *ObjectTemplate,
    getter: ?NamedPropertyGetterCallback,
    setter: ?NamedPropertySetterCallback,
    query: ?NamedPropertyQueryCallbackIntercepted,
    deleter: ?NamedPropertyDeleterCallback,
    enumerator: ?NamedPropertyEnumeratorCallback,
    definer: ?NamedPropertyDefinerCallback,
    descriptor: ?NamedPropertyDescriptorCallback,
    flags: PropertyHandlerFlags,
) void;

/// Set an indexed property handler on the ObjectTemplate
/// This intercepts indexed property access (e.g., obj[0], obj[1], etc.)
pub extern fn v8_ObjectTemplate_SetIndexedPropertyHandler(
    self: *ObjectTemplate,
    getter: IndexedPropertyGetterCallback,
) void;

/// Indexed property enumerator callback for Reflect.ownKeys and for...in enumeration
/// Should return an array of indices that exist on the object
pub const IndexedPropertyEnumeratorCallback = *const fn (
    info: *const PropertyCallbackInfo,
) callconv(.c) void;

/// V8's v8::Intercepted, which every interceptor callback returns by value:
/// kNo = not intercepted, V8 continues the ordinary lookup; kYes = intercepted,
/// the return value (or the exception) is the answer. V8's own definition at
/// 15.7 (include/v8-template.h): `enum class Intercepted : uint32_t { kNo = 1,
/// kYes = 0 }` - V8 8f35dec9947 (2026-01-30) changed it from 13.1's
/// `uint8_t { kNo = 0, kYes = 1 }` so that kNo is the IC's
/// kNotInterceptedSentinel. With 13.1's values every "not mine" read as
/// "intercepted, undefined" (`new Document().implementation` was undefined
/// behind Document's masking named interceptor). Pinned against V8's by
/// v8_Intercepted_Value / _Size (tests/v8/v8up_interceptor_contract_test.zig).
pub const Intercepted = enum(u32) {
    kNo = 1,
    kYes = 0,
};

/// V8's own v8::Intercepted: the value of kYes (`yes`) or kNo, and the enum's
/// size - the pin for `Intercepted` above (v8_wrapper.cpp).
pub extern fn v8_Intercepted_Value(yes: bool) u32;
pub extern fn v8_Intercepted_Size() usize;

/// Indexed property query callback for Object.getOwnPropertyDescriptor attribute queries
/// Should return property attributes (None=0, ReadOnly=1, DontEnum=2, DontDelete=4)
/// Return value via info.GetReturnValue().Set(v8::Integer::New(isolate, attributes))
/// Returns Intercepted::kYes if property exists, Intercepted::kNo otherwise
pub const IndexedPropertyQueryCallback = *const fn (
    index: u32,
    info: *const PropertyCallbackInfo,
) callconv(.c) Intercepted;

/// Indexed property descriptor callback for Object.getOwnPropertyDescriptor
/// Should set return value to a property descriptor object with value/writable/enumerable/configurable
/// Returns Intercepted::kYes if property exists and descriptor was set, Intercepted::kNo otherwise
pub const IndexedPropertyDescriptorCallback = *const fn (
    index: u32,
    info: *const PropertyCallbackInfo,
) callconv(.c) Intercepted;

/// Set an indexed property handler with enumerator support on the ObjectTemplate
/// This intercepts indexed property access and enables Reflect.ownKeys enumeration
pub extern fn v8_ObjectTemplate_SetIndexedPropertyHandlerWithEnumerator(
    self: *ObjectTemplate,
    getter: IndexedPropertyGetterCallback,
    enumerator: IndexedPropertyEnumeratorCallback,
) void;

/// Set an indexed property handler with full support (getter, setter, query, enumerator, descriptor)
/// This enables proper behavior for:
/// - obj[index] (getter)
/// - obj[index] = value (setter - throws TypeError in strict mode if read-only)
/// - Object.getOwnPropertyDescriptor(obj, index) (descriptor)
/// - Reflect.ownKeys(obj) (enumerator)
/// - 'index' in obj (query)
pub extern fn v8_ObjectTemplate_SetIndexedPropertyHandlerFull(
    self: *ObjectTemplate,
    getter: IndexedPropertyGetterCallback,
    setter: ?IndexedPropertySetterCallbackIntercepted,
    query: ?IndexedPropertyQueryCallback,
    enumerator: ?IndexedPropertyEnumeratorCallback,
    descriptor: ?IndexedPropertyDescriptorCallback,
) void;

/// V8 PropertyDescriptor - represents a property descriptor from Object.defineProperty
/// This is an opaque type; use helper functions to extract fields
pub const PropertyDescriptor = opaque {};

/// Indexed property definer callback for Object.defineProperty() interception
/// This handles [[DefineOwnProperty]] per WebIDL spec
/// Returns Intercepted::kYes if the define was handled, Intercepted::kNo otherwise
pub const IndexedPropertyDefinerCallback = *const fn (
    index: u32,
    desc: *const PropertyDescriptor,
    info: *const PropertyCallbackInfoBoolean,
) callconv(.c) Intercepted;

/// Check if PropertyDescriptor is an accessor descriptor (has get or set)
pub extern fn v8_PropertyDescriptor_IsAccessorDescriptor(desc: *const PropertyDescriptor) bool;

/// Check if PropertyDescriptor is a data descriptor (has value)
pub extern fn v8_PropertyDescriptor_IsDataDescriptor(desc: *const PropertyDescriptor) bool;

/// Get the value from a data PropertyDescriptor (returns null if not present)
pub extern fn v8_PropertyDescriptor_GetValue(desc: *const PropertyDescriptor) ?*Value;

/// Check if PropertyDescriptor has a configurable field specified
pub extern fn v8_PropertyDescriptor_HasConfigurable(desc: *const PropertyDescriptor) bool;

/// Get the configurable value from PropertyDescriptor (only valid if HasConfigurable returns true)
pub extern fn v8_PropertyDescriptor_Configurable(desc: *const PropertyDescriptor) bool;

/// Check if PropertyDescriptor has an enumerable field specified
pub extern fn v8_PropertyDescriptor_HasEnumerable(desc: *const PropertyDescriptor) bool;

/// Get the enumerable value from PropertyDescriptor (only valid if HasEnumerable returns true)
pub extern fn v8_PropertyDescriptor_Enumerable(desc: *const PropertyDescriptor) bool;

/// Check if PropertyDescriptor has a writable field specified
pub extern fn v8_PropertyDescriptor_HasWritable(desc: *const PropertyDescriptor) bool;

/// Get the writable value from PropertyDescriptor (only valid if HasWritable returns true)
pub extern fn v8_PropertyDescriptor_Writable(desc: *const PropertyDescriptor) bool;

/// Set indexed property handler with definer support for [[DefineOwnProperty]]
/// This enables proper behavior for:
/// - obj[index] (getter)
/// - obj[index] = value (setter) - throws TypeError in strict mode if no setter defined
/// - Object.defineProperty(obj, index, desc) (definer) - handles [[DefineOwnProperty]]
/// - Object.getOwnPropertyDescriptor(obj, index) (descriptor)
/// - Reflect.ownKeys(obj) (enumerator)
/// - 'index' in obj (query)
pub extern fn v8_ObjectTemplate_SetIndexedPropertyHandlerWithDefiner(
    self: *ObjectTemplate,
    getter: IndexedPropertyGetterCallback,
    setter: ?IndexedPropertySetterCallbackIntercepted,
    query: ?IndexedPropertyQueryCallback,
    deleter: ?IndexedPropertyDeleterCallback,
    enumerator: ?IndexedPropertyEnumeratorCallback,
    definer: ?IndexedPropertyDefinerCallback,
    descriptor: ?IndexedPropertyDescriptorCallback,
) void;

/// Called for `delete obj[index]` (WebIDL 3.9.4 [[Delete]] step 1): sets a
/// boolean return value (setReturnValueBool) and answers kYes, or kNo for an
/// ordinary delete.
pub const IndexedPropertyDeleterCallback = *const fn (
    index: u32,
    info: *const PropertyCallbackInfo,
) callconv(.c) Intercepted;

/// WebIDL 3.9.7 named property visibility algorithm steps 2 and 4-5, for an
/// interceptor's holder (O): bit 0 - O has a real own property named
/// `units` (UTF-16, `count` code units); bit 1 - a prototype on its chain
/// does. Interceptors' properties count for neither.
pub extern fn v8_LegacyPlatformObject_NamedPropertyState(info: *const anyopaque, units: [*]const u16, count: c_int) u8;

// ============================================================================
// OLD API REMOVED - See unified API below
// ============================================================================

// ============================================================================
// Unified V8 C API - MixedCase Naming Convention
// All functions use Global<T>* handles for cross-scope persistence
// ============================================================================

// Platform initialization

/// v8_Platform_Start's answer.
pub const PlatformStart = enum(c_int) {
    /// v8_Platform_Dispose ran: V8 cannot start again in this process.
    disposed = -2,
    /// V8 had started with other flags, which stay in effect: the caller's
    /// are NOT, since V8's flags freeze when it starts. The caller reports it.
    started_with_other_flags = -1,
    /// V8 had started, with the caller's flags, or the caller named none.
    already_started = 0,
    /// This call started V8, with the caller's flags applied first.
    started_now = 1,
};

/// Start V8 - `flags` (null: none), ICU's default locale (the platform's
/// preferred language: snapshot_loader.icuDefaultLocale), then its platform
/// - unless it has started: exactly once per process, from any thread, by
/// whichever caller is first. A caller that comes while the start is under
/// way waits for it, so every caller returns with V8 started. V8 itself
/// FATALs on a second or concurrent start (13.1.203 src/init/v8.cc
/// AdvanceStartupState). The locale is a fact of every start, never a
/// caller's choice: ICU's default is the process's (v8_wrapper.cpp
/// setIcuDefaultLocale). The platform is asked only while V8 has not
/// started: once it has, the C side only compares the flags and ignores the
/// locale (and every v8_Isolate_New comes here).
pub fn v8_Platform_Start(flags: ?[*:0]const u8) PlatformStart {
    if (v8_Platform_IsInitialized()) return v8_Platform_StartWithDefaultLocale(flags, null);
    var tag: snapshot_loader.LocaleTag = undefined;
    return v8_Platform_StartWithDefaultLocale(flags, snapshot_loader.icuDefaultLocale(&tag));
}
/// v8_Platform_Start's C side: `default_locale` is a BCP 47 tag, null for
/// ICU's own default.
extern fn v8_Platform_StartWithDefaultLocale(flags: ?[*:0]const u8, default_locale: ?[*:0]const u8) PlatformStart;
/// The engine protocol's initializeBeforeThreadCreation: V8's platform -
/// and the memory protection key of its thread isolation - made on the
/// calling thread, first in a process's main, before it creates any thread;
/// V8 starts later (v8_Platform_Start). Nothing once a platform exists.
pub extern fn v8_Platform_InitializeBeforeThreadCreation() void;
/// Whether V8 runs, or will run, with thread isolation: only on a platform
/// made by v8_Platform_InitializeBeforeThreadCreation, where libplatform
/// could allocate a memory protection key (x86-64 Linux with PKU).
pub extern fn v8_Platform_HasThreadIsolation() bool;
/// The flags V8's start applied ("" for none), or null before it started.
/// Lives as long as the process.
pub extern fn v8_Platform_StartFlags() ?[*:0]const u8;
/// V8 started the way a process starts it, unless something has started it
/// (startForIsolate, below).
pub fn v8_Platform_Initialize() void {
    _ = startForIsolate();
}
pub extern fn v8_Platform_Dispose() void;

/// Set V8 command-line flags from a string
///
/// Must be called BEFORE V8 starts for flags to take effect; after, V8
/// refuses them fatally. Prefer v8_Platform_Start(flags), which sets them as
/// part of the start, so no other thread's start can come between.
/// Example: "--hash-seed=0" for deterministic hashing (helps with snapshots)
pub extern fn v8_SetFlagsFromString(flags: [*:0]const u8) void;
/// How many times v8_SetFlagsFromString has set flags in this process (a
/// start's own flags are not counted). Diagnostics only.
pub extern fn v8_Platform_FlagWrites() i64;
/// v8::V8::GetVersion: the linked V8's version ("13.1.203.24"), a static
/// string V8 owns - never freed.
pub extern fn v8_V8_GetVersion() [*:0]const u8;

// Isolate management

/// The C entries that make an isolate. Every caller reaches them through
/// v8_Isolate_New and v8_Isolate_NewFromSnapshot below, which start V8
/// first.
const isolate_entries = struct {
    extern fn v8_Isolate_New() ?*Isolate;
    extern fn v8_Isolate_NewFromSnapshot(snapshot_data: [*]const u8, snapshot_size: c_int, external_references: ?[*]const isize) ?*Isolate;
    extern fn v8_Isolate_NewWithOptions(options: ?*const IsolateOptions) ?*Isolate;
    extern fn v8_Isolate_NewFromSnapshotWithOptions(snapshot_data: [*]const u8, snapshot_size: c_int, external_references: ?[*]const isize, options: ?*const IsolateOptions) ?*Isolate;
};

/// What an agent asks of its isolate before it initializes (v8_wrapper.cpp
/// CraneIsolateOptions): engine.AgentOptions.random_seed and .clock, and the
/// build's limit for the young generation (young_generation.zig). The
/// default - nothing seeded, no clock, no ceiling - is an isolate exactly as
/// v8_Isolate_New makes one.
pub const IsolateOptions = extern struct {
    /// Whether `random_seed` seeds the isolate's random number generator,
    /// and so each context's Math.random (craneEntropySource).
    seeded: bool = false,
    random_seed: u64 = 0,
    /// The host's wall clock Date reads in this isolate (ns since the
    /// epoch); null: V8's platform's. `clock_context` is BORROWED until the
    /// isolate is disposed.
    clock_context: ?*anyopaque = null,
    clock_wall_now: ?*const fn (context: ?*anyopaque) callconv(.c) i64 = null,
    /// The isolate's ResourceConstraints max_young_generation_size_in_bytes
    /// (young_generation.zig computes it from the build's limit,
    /// -Dv8-young-generation-mb); 0: none, V8's own ceiling.
    max_young_generation_bytes: usize = 0,
    /// The isolate's ResourceConstraints max_old_generation_size_in_bytes:
    /// the agent's memory limit (engine.AgentOptions.memory_limit; GH #418);
    /// 0: none, V8's own ceiling.
    max_old_generation_bytes: usize = 0,
};

/// v8_Isolate_New, with `options` applied before the isolate initializes.
/// OWNED: v8_Isolate_Dispose.
pub fn v8_Isolate_NewWithOptions(options: *const IsolateOptions) ?*Isolate {
    if (!startForIsolate()) return null;
    return isolate_entries.v8_Isolate_NewWithOptions(options);
}

/// v8_Isolate_NewFromSnapshot, with `options` applied before the isolate
/// initializes. `snapshot_data` BORROWED until the isolate is disposed, as
/// there. OWNED: v8_Isolate_Dispose.
pub fn v8_Isolate_NewFromSnapshotWithOptions(
    snapshot_data: [*]const u8,
    snapshot_size: c_int,
    external_references: ?[*]const isize,
    options: *const IsolateOptions,
) ?*Isolate {
    if (!startForIsolate()) return null;
    return isolate_entries.v8_Isolate_NewFromSnapshotWithOptions(snapshot_data, snapshot_size, external_references, options);
}

/// V8 started the way a process starts it - with the runtime flags,
/// snapshot_loader.RUNTIME_V8_FLAGS, as engine.initializeEngine applies
/// them - for a caller that makes an isolate before anything started V8: a
/// test, a tool. A later initializeEngine then finds the flags it asks for,
/// and which flags a test runs with does not depend on which test made its
/// process's first isolate. When V8 has started, with whatever flags,
/// nothing is done: this caller needs an isolate, not particular flags.
/// False only once V8 was disposed.
fn startForIsolate() bool {
    return v8_Platform_Start(snapshot_loader.RUNTIME_V8_FLAGS) != .disposed;
}

/// A new isolate, V8 started first if nothing has started it
/// (startForIsolate). OWNED: v8_Isolate_Dispose.
pub fn v8_Isolate_New() ?*Isolate {
    if (!startForIsolate()) return null;
    return isolate_entries.v8_Isolate_New();
}
pub extern fn v8_Isolate_Dispose(isolate: *Isolate) void;

/// What the process's live isolates' read-only heap came from, as seen by an
/// isolate that would restore `blob` (null: V8's built-in snapshot). V8 keeps
/// ONE read-only heap per process, made by the first live isolate from its
/// snapshot (v8_wrapper.cpp, g_read_only_heap): a restore from a blob that did
/// not make it is refused (v8_Isolate_NewFromSnapshot answers null).
pub const ReadOnlyHeapOrigin = enum(c_int) {
    /// No isolate is alive: the next one makes the heap.
    none = 0,
    /// From the same snapshot.
    same = 1,
    /// From V8's built-in snapshot, and `blob` is Crane's.
    builtin = 2,
    /// From another blob than `blob` (Crane's, when `blob` is null).
    other_blob = 3,
    _,
};
extern fn v8_Process_ReadOnlyHeapOrigin(blob: ?[*]const u8, blob_size: c_int) c_int;
/// The origin of the live isolates' read-only heap for `blob`: for a
/// message, and for tests - another thread may change it at once.
pub fn readOnlyHeapOrigin(blob: ?[]const u8) ReadOnlyHeapOrigin {
    return @fromBackingInt(@intCast(v8_Process_ReadOnlyHeapOrigin(if (blob) |b| b.ptr else null, if (blob) |b| @intCast(b.len) else 0)));
}
/// How many isolates made through these entries are alive in the process,
/// for tests that must make the process's first isolate.
pub extern fn v8_Process_LiveIsolates() usize;
/// Whether `isolate` was restored from a snapshot (v8_Isolate_NewFromSnapshot).
pub extern fn v8_Isolate_IsFromSnapshot(isolate: *Isolate) bool;
/// Isolate::GetDataFromSnapshotOnce<FunctionTemplate>(index): the template
/// the snapshot generator attached at `index`
/// (`v8_SnapshotCreator_AddFunctionTemplate`), OWNED - or null when the blob
/// has none there, or it was taken already (V8 forgets it once taken). On
/// the isolate's thread; enters the isolate itself.
pub extern fn v8_Isolate_TakeFunctionTemplateFromSnapshot(isolate: *Isolate, index: usize) ?*FunctionTemplate;
/// The bytes V8 restores `isolate` from (its StartupData's data) and their
/// size; null, size 0, for an isolate made afresh. For tests.
pub extern fn v8_Isolate_SnapshotBlob(isolate: *Isolate, out_size: *usize) ?[*]const u8;
/// How many of `isolate`'s JSON (and default-export) modules wait for
/// evaluation - the adapter's per-isolate record holds their parsed values
/// until then. For tests.
pub extern fn v8_Isolate_PendingSyntheticModuleCount(isolate: *Isolate) usize;
/// `isolate`'s null, BORROWED for the isolate's life (its record keeps it):
/// never disposed by the caller. Null for the snapshot creator's isolate.
pub extern fn v8_Isolate_BorrowedNull(isolate: *Isolate) ?*Value;
pub extern fn v8_Isolate_Enter(isolate: *Isolate) void;
pub extern fn v8_Isolate_Exit(isolate: *Isolate) void;
pub extern fn v8_Isolate_GetCurrentContext(isolate: *Isolate) ?*Context;
pub extern fn v8_Isolate_GetEnteredOrMicrotaskContext(isolate: *Isolate) ?*Context;
pub extern fn v8_Isolate_GetCurrent() ?*Isolate;

/// V8's own heap accounting, for telling a leak apart from an unreturned
/// reservation. See the C++ side for why resident memory alone cannot.
/// Live `Global<String>` handles: created minus disposed.
///
/// Each is a C++ heap allocation plus a slot in V8's global handle table, which
/// sits OUTSIDE `used_heap_size` - so leaking them is invisible to
/// `GetHeapStatistics` and plainly visible in RSS.
pub extern fn v8_Debug_LiveStringGlobals() i64;

/// Live `Global<Context>` handles: created by `v8_Isolate_GetCurrentContext`
/// minus disposed. Flat across a create/discard loop means contexts are not
/// leaking per element, whatever the cumulative creation count says.
pub extern fn v8_Debug_LiveContextGlobals() i64;

/// Live `Global<Object>` handles from the per-element entry points.
pub extern fn v8_Debug_LiveObjectGlobals() i64;

/// Live weak-arm records: `v8_Global_SetWeak` calls minus arms ended.
///
/// Each record holds a raw pointer to the `Global<T>` it was armed on, so it
/// must not outlive that handle - the arm ends at `v8_Global_ClearWeak` or at
/// the handle's disposal, whichever comes first. This counter is what makes that
/// rule checkable; see `tests/v8/weak_callback_ownership_test.zig`.
pub extern fn v8_Debug_LiveWeakCallbackData() i64;

/// Per-entry-point Global<Object> creation counts, indexed 0..5.
pub extern fn v8_Debug_ObjSrc(i: c_int) i64;

/// Every `Global<T>` handed to Zig, CUMULATIVE creations - not a live count.
/// 139 of the 158 allocation sites funnel through `trackHandle`, so this covers
/// nearly all of them. Read it as a rate: N per element on a create-and-discard
/// loop is N leaked per element.
///
/// Always 0 unless the wrapper is built with -DCRANE_TRACK_GLOBALS=1, and only
/// gc_bench is. A test asserting that nothing leaked wants
/// `v8_Isolate_GetGlobalHandleBytes`, which every build has.
pub extern fn v8_Debug_CreatedGlobals() i64;

pub extern fn v8_Isolate_GetHeapUsage(
    isolate: *Isolate,
    used: ?*usize,
    total: ?*usize,
    external: ?*usize,
) void;
/// `isolate`'s full collections so far (mark-compacts), their longest pause
/// and the 95th percentile of the most recent 1,024, in microseconds - a pause
/// being the GC prologue to the GC epilogue (v8_wrapper.cpp GCPauses). All 0
/// for a null isolate or one the adapter did not make. In every build.
pub extern fn v8_Debug_FullGCPauses(isolate: ?*Isolate, count: *u64, max_us: *u64, p95_us: *u64) void;
/// `isolate`'s young-generation collections so far - scavenges and minor
/// mark-sweeps, counted at their prologue (v8_wrapper.cpp GCPauses::
/// minor_count). 0 for a null isolate or one the adapter did not make.
pub extern fn v8_Debug_MinorGCCount(isolate: ?*Isolate) u64;
/// `isolate`'s node anchors and where its full collections' atomic pauses go
/// (v8_wrapper.cpp GCPhaseStats); mirrors CraneNodeAnchorStats. Each `_max`
/// is the largest of one full collection so far.
pub const NodeAnchorStats = extern struct {
    /// Anchors in the agent's registry: their wrapper may live.
    registered: u64 = 0,
    /// Anchors whose wrapper a scavenge dropped, waiting for their free.
    dropped_waiting: u64 = 0,
    /// Anchors freed after a scavenge dropped their wrapper, so far.
    freed: u64 = 0,
    /// Frees cppgc refused so far - its heap was collecting - each anchor
    /// counted once per refusal.
    frees_deferred: u64 = 0,
    /// The anchors' weak processing (NodeWrapperRegistry::ProcessWeak): its
    /// walk over the slots, and the slots.
    weak_ns_max: u64 = 0,
    weak_slots_max: u64 = 0,
    /// The atomic pause's phases as V8 reports them (metrics::Recorder's
    /// GarbageCollectionFullCycle): the whole heap's, then the C++ heap's.
    /// gc_bench's build only (v8_wrapper.cpp CRANE_GC_PHASE_METRICS); 0 in
    /// every other.
    atomic_us_max: i64 = 0,
    atomic_mark_us_max: i64 = 0,
    atomic_weak_us_max: i64 = 0,
    atomic_compact_us_max: i64 = 0,
    atomic_sweep_us_max: i64 = 0,
    cpp_us_max: i64 = 0,
    cpp_mark_us_max: i64 = 0,
    cpp_weak_us_max: i64 = 0,
    cpp_compact_us_max: i64 = 0,
    cpp_sweep_us_max: i64 = 0,
};
/// All 0 for a null isolate or one the adapter did not make. On the
/// isolate's thread.
pub extern fn v8_Debug_NodeAnchorStats(isolate: ?*Isolate, out: *NodeAnchorStats) void;
/// The bytes V8 holds as external memory for the CppHeapPointerTable entries
/// of node wrappers dropped since the last full collection began: 8 a
/// wrapper, reported at the agent's drain and taken back in a full
/// collection's prologue (v8_wrapper.cpp `reportDroppedTableEntries`). 0 for
/// a null isolate or one the adapter did not make.
pub extern fn v8_Debug_NodeWrapperTableBytes(isolate: ?*Isolate) u64;
/// Bytes of V8's global handle table in use - every live `Global<T>`, counted
/// by V8 and updated as each is created or reset. In every build: the measure
/// for a test asserting that an operation leaves no handle behind.
pub extern fn v8_Isolate_GetGlobalHandleBytes(isolate: *Isolate) usize;

/// The bytes of every block V8's global handle table holds for `isolate`, in
/// use or not: it never falls while the isolate lives (V8 frees a block only
/// with the table), so it is the most Globals alive at one moment so far, to
/// the next block of 256.
pub extern fn v8_Isolate_GetGlobalHandleCapacityBytes(isolate: *Isolate) usize;
/// Whether `isolate` has a C++ heap (cppgc): every isolate v8_wrapper.cpp
/// makes has one (the wrapper redesign's P3, IsolateData::cpp_heap).
pub extern fn v8_Isolate_HasCppHeap(isolate: *Isolate) bool;
/// The bytes of the objects on `isolate`'s C++ heap (its allocated object
/// size, read from counters - nothing is swept); 0 with no heap. The
/// diagnostics tier's `cpp_heap_used_bytes`.
pub extern fn v8_Isolate_CppHeapUsedBytes(isolate: *Isolate) usize;
/// `sizeof(cppgc::Member<T>)` as v8_wrapper.cpp is compiled: 4 with the
/// archive's CPPGC_POINTER_COMPRESSION. For tests/v8/cpp_heap_test.zig.
pub extern fn v8_test_CppgcMemberSize() usize;
/// How many C++ heaps the process has alive (cppgc's heap registry; each
/// heap registers when made and unregisters when freed). TEST-ONLY, and a
/// V8-INTERNAL read: cppgc::internal::HeapRegistry::GetRegisteredHeapsForTesting,
/// exported by the archive but not in include/, declared in v8_wrapper.cpp as
/// 13.1.203's src/heap/cppgc/process-heap.h has it - pinned to that version
/// (IsolateData::cpp_heap's static_assert). Unlocked, for a test that has its
/// process to itself (build.zig v8_alone).
pub extern fn v8_test_CppgcLiveHeaps() usize;
/// tests/v8/cpp_heap_test.zig's probe on an isolate's C++ heap: a holder
/// rooted by a cppgc::Persistent holding a leaf through a cppgc::Member
/// (v8_wrapper.cpp says what it answers).
pub const CppHeapProbe = opaque {};
/// What the probe saw; mirrors v8_wrapper.cpp's CraneCppHeapProbeState.
pub const CppHeapProbeState = extern struct {
    holder_alive: bool,
    leaf_alive: bool,
    /// The holder's Member reads back the leaf it was given.
    member_matches: bool,
    /// The holder's Trace calls; those on another thread than the probe's;
    /// those outside a mark-compact's GC prologue..epilogue.
    traces: u32,
    traces_off_thread: u32,
    traces_outside_pause: u32,
};
/// The probe, made on the agent's thread with its isolate entered; null when
/// the isolate has no C++ heap. OWNED: v8_test_CppHeapProbe_Delete, before
/// the agent ends.
pub extern fn v8_test_CppHeapProbe_New(isolate: *Isolate) ?*CppHeapProbe;
/// A full collection of the probe's isolate, with no conservative stack scan.
pub extern fn v8_test_CppHeapProbe_Collect(probe: *CppHeapProbe) void;
/// The holder is rooted no more.
pub extern fn v8_test_CppHeapProbe_DropRoot(probe: *CppHeapProbe) void;
pub extern fn v8_test_CppHeapProbe_State(probe: *CppHeapProbe, out: *CppHeapProbeState) void;
pub extern fn v8_test_CppHeapProbe_Delete(probe: *CppHeapProbe) void;
/// Native contexts alive in the heap, and how many of those V8 counts as
/// detached. A page whose contexts outlive it shows here exactly.
pub extern fn v8_Isolate_GetContextCounts(
    isolate: *Isolate,
    native_contexts: ?*usize,
    detached_contexts: ?*usize,
) void;
pub extern fn v8_Isolate_ThrowException(isolate: *Isolate, exception: *Value) void;
/// A v8::ExternalMemoryAccounter: one agent's report of the host memory its
/// objects keep alive (external_memory.zig), on the C++ heap. Made with
/// `_New`, moved with `_Update`, ended with `_Delete` (which takes back what
/// is still reported).
pub const ExternalMemoryAccounter = opaque {};
pub extern fn v8_ExternalMemoryAccounter_New() ?*ExternalMemoryAccounter;
/// ExternalMemoryAccounter::Update: the external memory the isolate's
/// objects keep alive changed by `change_in_bytes`. A rise past V8's
/// re-check step checks its allocation limits and may start incremental
/// marking, or collect, before it returns (V8 15.7 Heap::UpdateExternalMemory);
/// a fall never does. On the isolate's thread, with it entered.
pub extern fn v8_ExternalMemoryAccounter_Update(accounter: *ExternalMemoryAccounter, isolate: *Isolate, change_in_bytes: i64) void;
/// `v8_ExternalMemoryAccounter_Update` with NO drain of the agent's
/// finalizer queue after it: the report inside a callback (lane mem1;
/// external_memory.zig `reportInCallback`). What a collection it starts or
/// finishes queues runs by the fresh rule at the next binding return. On the
/// isolate's thread, with it entered; ask `v8_Isolate_InCallbackReportOpen`
/// first.
pub extern fn v8_ExternalMemoryAccounter_UpdateNoDrain(accounter: *ExternalMemoryAccounter, isolate: *Isolate, change_in_bytes: i64) void;
/// Whether the report inside a callback may be made at this binding's
/// return: no finalizer running, no exception pending.
pub extern fn v8_Isolate_InCallbackReportOpen(isolate: *Isolate) bool;
/// ExternalMemoryAccounter::Decrease of `bytes` and nothing else: it starts
/// no collection and runs no finalizer, so it may be called inside a
/// collection's pause (external_memory.zig `endOfMarking`).
pub extern fn v8_ExternalMemoryAccounter_Decrease(accounter: *ExternalMemoryAccounter, isolate: *Isolate, bytes: u64) void;
/// ExternalMemoryAccounter::Decrease of `reported` (what the accounter still
/// reports), then the accounter freed. On the isolate's thread, entered.
pub extern fn v8_ExternalMemoryAccounter_Delete(accounter: *ExternalMemoryAccounter, isolate: *Isolate, reported: u64) void;
/// Every byte of external memory V8 counts toward its collections - backing
/// stores and what the host reported (HeapStatistics' external is backing
/// stores alone). Starts nothing.
pub extern fn v8_Isolate_GetExternalMemory(isolate: *Isolate) usize;

// Isolate embedder data (for storing per-isolate state)
pub extern fn v8_Isolate_SetData(isolate: *Isolate, slot: c_int, data: ?*anyopaque) void;
pub extern fn v8_Isolate_GetData(isolate: *Isolate, slot: c_int) ?*anyopaque;

// Garbage collection (for WHATWG TestUtils Standard)
// NOTE: Only for testing, not for production use
pub extern fn v8_Isolate_RequestGarbageCollection(isolate: *Isolate) void;
/// The collection v8_Isolate_RequestGarbageCollection makes, WITHOUT its
/// drain: for a collection asked for while a DOM algorithm is on the agent's
/// stack (engine.requestGarbageCollection), whose finalizers the agent's
/// queue owes to the outermost binding exit (DeferredTeardown.
/// oweRequestedCollection; `v8_Isolate_RunEveryQueuedFinalizer`). On the
/// isolate's thread.
pub extern fn v8_Isolate_RequestGarbageCollectionOwing(isolate: *Isolate) void;

// Context management
pub extern fn v8_Context_New(isolate: *Isolate) ?*Context;
pub extern fn v8_Context_NewWithGlobalTemplate(isolate: *Isolate, global_template: *ObjectTemplate, microtask_queue: ?*MicrotaskQueue) ?*Context;
/// Create a context using a FunctionTemplate's InstanceTemplate as the global.
/// This ensures that the global object inherits from the FunctionTemplate's prototype,
/// which is necessary for cross-realm Window support.
pub extern fn v8_Context_NewWithGlobalConstructor(isolate: *Isolate, global_constructor: *FunctionTemplate) ?*Context;
pub extern fn v8_Context_Dispose(context: *Context) void;
pub extern fn v8_Context_Enter(context: *Context) void;
pub extern fn v8_Context_Exit(context: *Context) void;

// Context disposal functions (Chrome-style lifecycle management)
/// Detach the global object from the context.
/// Per Chrome's WindowProxy lifecycle, this is called during navigation to break
/// the link between the context and its global proxy.
pub extern fn v8_Context_DetachGlobal(context: *Context) void;

/// Isolate::ContextDisposedNotification, as Blink sends it when a frame's
/// context goes (V8GCForContextDispose::NotifyContextDisposed):
/// `has_dependants` is false for a main frame's context (kNoDependants: V8
/// resets its allocation limits and tells its memory reducer) and true for a
/// child frame's (kSomeDependants: a young collection by task). It collects
/// nothing by itself. `disposed`, the context being disposed and still alive,
/// is entered for the call, as Blink's DisposeContext is inside it: V8 takes
/// the current context for the disposed one, and aborts its WebAssembly
/// compilations. Nothing is sent for a context the collector already took.
pub extern fn v8_Isolate_ContextDisposedNotification(isolate: *Isolate, disposed: *Context, has_dependants: bool) void;
/// `isolate`'s context disposals so far, by what V8 was told: a main frame's
/// (no dependants) and a child frame's. A diagnostic for tests; 0 for an
/// isolate the adapter did not make.
pub extern fn v8_Debug_ContextDisposals(isolate: ?*Isolate, main_frame: *u64, child_frame: *u64) void;
/// navigation_collection.zig: a navigation replaced a main frame's document
/// of `isolate`; its next engine-task step looks at the heap. On the
/// isolate's thread.
pub extern fn v8_Isolate_OweNavigationCollection(isolate: *Isolate) void;
/// Whether that was owed - and it is not any more. One field of the
/// isolate's record, no lock: asked at every engine-task step.
pub extern fn v8_Isolate_TakeNavigationCollectionOwed(isolate: *Isolate) bool;
/// v8::MemoryPressureLevel.
pub const MemoryPressureLevel = enum(c_int) { none = 0, moderate = 1, critical = 2 };
/// Isolate::MemoryPressureNotification, the signal Blink sends when the
/// system is short of memory (BlinkIsolatesPressureListener::OnReleaseMemory):
/// on the isolate's thread, moderate starts an incremental collection that
/// reduces the footprint, and critical collects everything before it returns.
/// Before a critical notice the isolate's background optimizing compiles are
/// ended, waiting for the running ones, so that no compile job keeps a page
/// alive through the collection (v8_wrapper.cpp endConcurrentCompiles, GitHub
/// #546).
pub extern fn v8_Isolate_MemoryPressureNotification(isolate: *Isolate, level: MemoryPressureLevel) void;
/// `v8_Isolate_MemoryPressureNotification` WITHOUT the drain after it: for a
/// critical notice while a DOM algorithm is on the agent's stack, whose
/// finalizers the agent's queue owes to the outermost binding exit
/// (DeferredTeardown.oweRequestedCollection). On the isolate's thread.
pub extern fn v8_Isolate_MemoryPressureNotificationOwing(isolate: *Isolate, level: MemoryPressureLevel) void;
/// How many times a critical notice began to end `isolate`'s background
/// compiles; it is counted before the wait. Any thread. A diagnostic for
/// tests: one that holds a compile job lets it go once the count moves.
pub extern fn v8_Debug_ConcurrentCompileEnds(isolate: *Isolate) u64;

pub extern fn v8_Context_Global(context: *Context) ?*Object;
/// The context's registry key: a never-reused id kept in its embedder data,
/// stable across compacting GCs (despite the name, not an address - see the
/// C++ side). Opaque; compare for equality only.
pub extern fn v8_Context_GetRawAddress(context: *Context) ?*anyopaque;
pub extern fn v8_Context_SetSecurityToken(context: *Context, token: *Value) void;
pub extern fn v8_Context_GetSecurityToken(context: *Context) ?*Value;
/// Give `to` the security token of `from` (both BORROWED); makes no handle.
pub extern fn v8_Context_InheritSecurityToken(to: *Context, from: *Context) void;
pub extern fn v8_Context_UseDefaultSecurityToken(context: *Context) void;
pub extern fn v8_Context_AllowCodeGenerationFromStrings(context: *Context, allow: bool) void;
pub extern fn v8_Context_GetMicrotaskQueue(context: *Context) ?*MicrotaskQueue;
pub extern fn v8_Context_NewFromSnapshotAtWithMicrotaskQueue(isolate: *Isolate, context_index: usize, microtask_queue: ?*MicrotaskQueue) ?*Context;
pub extern fn v8_Context_NewWithMicrotaskQueue(isolate: *Isolate, microtask_queue: ?*MicrotaskQueue) ?*Context;

// String management
pub extern fn v8_String_NewFromUtf8(isolate: *Isolate, data: [*]const u8, length: c_int) ?*String;
pub extern fn v8_String_Utf8Length(str: *String) c_int;
pub extern fn v8_String_WriteUtf8(str: *String, buffer: [*]u8, length: c_int) c_int;
pub extern fn v8_String_Dispose(str: *String) void;
pub extern fn v8_String_Empty(isolate: *Isolate) ?*String;

// Value operations
pub extern fn v8_Value_IsUndefined(value: *Value) bool;
pub extern fn v8_Value_IsNull(value: *Value) bool;
pub extern fn v8_Value_IsNullOrUndefined(value: *Value) bool;
pub extern fn v8_Value_IsBoolean(value: *Value) bool;
pub extern fn v8_Value_IsNumber(value: *Value) bool;
pub extern fn v8_Value_IsString(value: *Value) bool;
pub extern fn v8_Value_IsSymbol(value: *Value) bool;
pub extern fn v8_Value_IsBigInt(value: *Value) bool;

// Symbol operations
pub extern fn v8_Symbol_GetToStringTag(isolate: *Isolate) ?*Symbol;
pub extern fn v8_Symbol_GetIterator(isolate: *Isolate) ?*Symbol;
pub extern fn v8_Symbol_GetAsyncIterator(isolate: *Isolate) ?*Symbol;
pub extern fn v8_Symbol_GetUnscopables(isolate: *Isolate) ?*Symbol;
pub extern fn v8_Symbol_Dispose(symbol: *Symbol) void;

// ============================================================================
// Value Type Checking
// ============================================================================
//
// All these functions take Global<Value>* handles (the pointer type matches *Value
// in Zig's perspective). The C++ implementations dereference the Global to get
// a Local<Value> and then perform type checking.

pub extern fn v8_Value_IsObject(value: *Value) bool;
pub extern fn v8_Value_IsFunction(value: *Value) bool;
/// ECMAScript IsConstructor: an object with [[Construct]]; false otherwise.
pub extern fn v8_Value_IsConstructor(value: *Value) bool;

pub extern fn v8_Value_IsArray(value: *Value) bool;
pub extern fn v8_Value_IsArrayBuffer(value: *Value) bool;
/// IsSharedArrayBuffer(V): a SharedArrayBuffer (never a view over one).
pub extern fn v8_Value_IsSharedArrayBuffer(value: *Value) bool;
/// IsFixedLengthArrayBuffer(V) is false, for V an ArrayBuffer or a
/// SharedArrayBuffer: a resizable or growable one (false for anything else).
pub extern fn v8_Value_IsResizableBuffer(value: *Value) bool;
pub extern fn v8_Value_IsArrayBufferView(value: *Value) bool;
pub extern fn v8_Value_IsDate(value: *Value) bool;

// Date operations
pub extern fn v8_Value_IsDate_Local(value_ptr: *anyopaque) bool;
pub extern fn v8_Date_New(isolate: *Isolate, context: *Context, time: f64) ?*Value;
pub extern fn v8_Date_ValueOf(date_value: *Value) f64;

// RegExp operations
pub extern fn v8_Value_IsRegExp(value: *Value) bool;
pub extern fn v8_RegExp_GetSource(regexp: *Value) ?*String;
pub extern fn v8_RegExp_GetFlags(regexp: *Value) c_int;
pub extern fn v8_RegExp_New(isolate: *Isolate, context: *Context, pattern: *String, flags: c_int) ?*Value;

// ArrayBuffer operations (for structuredClone)
pub extern fn v8_ArrayBuffer_IsDetachedValue(value: *Value) bool;
pub extern fn v8_ArrayBuffer_GetByteLength_Value(value: *Value) usize;
pub extern fn v8_ArrayBuffer_GetData_Value(value: *Value) ?*anyopaque;
pub extern fn v8_ArrayBuffer_NewWithData(isolate: *Isolate, context: *Context, data: ?*anyopaque, byte_length: usize) ?*Value;

// Map operations (for structuredClone)
pub extern fn v8_Value_IsMap(value: *Value) bool;
pub extern fn v8_Map_GetSize(value: *Value) usize;
pub extern fn v8_Map_AsArray(value: *Value) ?*Array;
pub extern fn v8_Map_New(isolate: *Isolate) ?*Value;
pub extern fn v8_Map_Set(map: *Value, key: *Value, value: *Value) bool;

// Set operations (for structuredClone)
pub extern fn v8_Value_IsSet(value: *Value) bool;
pub extern fn v8_Set_GetSize(value: *Value) usize;
pub extern fn v8_Set_AsArray(value: *Value) ?*Array;
pub extern fn v8_Set_New(isolate: *Isolate) ?*Value;
pub extern fn v8_Set_Add(set: *Value, value: *Value) bool;

// Structured Clone (using V8 ValueSerializer/ValueDeserializer)
// Performs a full structured clone, handling circular references, Date, RegExp, Map, Set, etc.
pub extern fn v8_Value_StructuredClone(value: *Value) ?*Value;

// Structured Clone with Transfer - clones value and transfers ArrayBuffers
// Per HTML spec StructuredSerializeWithTransfer, this:
// - Transfers ArrayBuffers from source to clone (original gets detached)
// - Throws DataCloneError if duplicate ArrayBuffers in transfer list
// - Throws DataCloneError if transfer list contains non-ArrayBuffer
// Parameters:
//   value: The value to clone
//   transfer_list: Array of Value* (ArrayBuffers) to transfer
//   transfer_count: Number of items in transfer_list
//   error_code: Pointer to receive error code (0=success, 1=DataCloneError, 2=other,
//               3=a TypeError is pending: a buffer that cannot be detached)
pub extern fn v8_Value_StructuredCloneWithTransfer(
    value: *Value,
    transfer_list: [*]*Value,
    transfer_count: usize,
    error_code: *c_int,
) ?*Value;

// Cross-Isolate Structured Clone (for Worker transfer)
// These functions support transferring ArrayBuffers between V8 isolates.
// Unlike v8_Value_StructuredCloneWithTransfer (which serializes+deserializes in the same isolate),
// these functions separate the serialize and deserialize steps for cross-isolate transfer.

/// Data structure for ArrayBuffer transfer (passed across isolate boundary)
pub const ArrayBufferTransferData = extern struct {
    data: ?*anyopaque,
    size: usize,
};

/// Serialize a V8 value with ArrayBuffer transfer, returning raw bytes.
/// This copies ArrayBuffer data, serializes the value, then detaches original ArrayBuffers.
/// Parameters:
///   value: The value to serialize
///   transfer_list: Array of ArrayBuffer Value* to transfer
///   transfer_count: Number of ArrayBuffers to transfer
///   out_size: OUTPUT - Size of serialized data
///   out_arraybuffer_data: OUTPUT - Array of ArrayBufferTransferData (caller provides, transfer_count
///     entries): on success each transferred buffer's copied bytes, OWNED by the caller
///     (v8_Free_ArrayBufferTransferData); after a failure every entry is null - the copies are
///     freed inside, and there is nothing to free
///   error_code: OUTPUT - 0=success, 1=DataCloneError, 2=other error, 3=a
///     TypeError is pending (a buffer that cannot be detached - nothing was
///     detached)
/// Returns: Pointer to serialized data (caller must free with v8_Free_SerializedBuffer)
pub extern fn v8_Value_SerializeWithTransfer_CrossIsolate(
    value: *Value,
    transfer_list: [*]*Value,
    transfer_count: usize,
    out_size: *usize,
    out_arraybuffer_data: [*]ArrayBufferTransferData,
    error_code: *c_int,
) ?[*]u8;

/// HTML StructuredSerializeWithTransfer: the same bytes as
/// `v8_Value_SerializeWithTransfer_CrossIsolate`, with the spec's exceptions.
/// error_code 3 means an exception is PENDING - a "DataCloneError"
/// DOMException, whatever script threw during serialization, or the
/// TypeError for a transferred buffer that cannot be detached (a
/// WebAssembly.Memory's; nothing was detached) - so the caller
/// returns `error.ExceptionPending` rather than throwing a second one. Code 1 (a
/// bad transfer list) has thrown nothing. Free the result with
/// `v8_Free_SerializedBuffer`; `v8_Value_DeserializeWithTransfer_CrossIsolate`
/// reads it.
///
/// `host` (nullable): how a platform object is serialized - its interface's
/// serialization steps (HostObjectSteps.write). With none, every platform
/// object throws DataCloneError.
///
/// `options`: forStorage (a WebAssembly.Module then throws DataCloneError),
/// and the current realm's agent cluster, which a module's record keeps.
pub extern fn v8_Value_StructuredSerializeWithTransfer(
    value: *Value,
    transfer_list: [*]*Value,
    transfer_count: usize,
    out_size: *usize,
    out_arraybuffer_data: [*]ArrayBufferTransferData,
    error_code: *c_int,
    host: ?*const HostObjectSteps,
    options: *const StructuredSerializeOptions,
) ?[*]u8;

/// What a structured serialization needs beyond the value: HTML's
/// forStorage, and the current realm's agent cluster (the host's
/// HostHooks.agentClusterOf; 0 when the host keeps none).
pub const StructuredSerializeOptions = extern struct {
    for_storage: bool,
    agent_cluster: u64,
    cross_origin_isolated: bool = false,
};

/// Adapter-owned shared_ptr<BackingStore> sidecar. Never a V8 handle.
pub const SharedMemory = opaque {};
pub extern fn v8_SharedMemory_Retain(memory: *SharedMemory) void;
pub extern fn v8_SharedMemory_Release(memory: *SharedMemory) void;
pub extern fn v8_test_SharedMemory_RefCount(memory: *const SharedMemory) usize;

/// Success transfers one sidecar reference through out_shared_memory; failure
/// leaves it null and releases every store retained during serialization.
pub extern fn v8_Value_StructuredSerializeWithSharedMemory(
    value: *Value,
    transfer_list: [*]*Value,
    transfer_count: usize,
    out_size: *usize,
    out_arraybuffer_data: [*]ArrayBufferTransferData,
    error_code: *c_int,
    host: ?*const HostObjectSteps,
    options: *const StructuredSerializeOptions,
    out_shared_memory: *?*SharedMemory,
) ?[*]u8;

/// The sidecar is BORROWED for deserialization; the resulting objects take
/// their own backing-store references. Target isolation and cluster are checked.
pub extern fn v8_Value_DeserializeWithSharedMemory(
    serialized_data: [*]const u8,
    serialized_size: usize,
    arraybuffer_data: [*]const ArrayBufferTransferData,
    arraybuffer_count: usize,
    error_code: *c_int,
    host: ?*const HostObjectSteps,
    agent_cluster: u64,
    shared_memory: ?*const SharedMemory,
    cross_origin_isolated: bool,
) ?*Value;

/// Deserialize V8 structured clone data with ArrayBuffer transfer.
/// This is called in the DESTINATION isolate to recreate values.
/// Parameters:
///   serialized_data: The serialized bytes from v8_Value_SerializeWithTransfer_CrossIsolate
///   serialized_size: Size of serialized data
///   arraybuffer_data: Array of ArrayBuffer data to recreate
///   arraybuffer_count: Number of ArrayBuffers to recreate
///   error_code: OUTPUT - 0=success, 1=DataCloneError, 2=other error
///   host: nullable - how a platform object is deserialized (its interface's
///         deserialization steps, HostObjectSteps.read); with none, a
///         serialized platform object fails
///   agent_cluster: the target realm's agent cluster (0: none known), which a
///         WebAssembly.Module's record must name
/// Returns: Global<Value>* to the deserialized value in current isolate
pub extern fn v8_Value_DeserializeWithTransfer_CrossIsolate(
    serialized_data: [*]const u8,
    serialized_size: usize,
    arraybuffer_data: [*]const ArrayBufferTransferData,
    arraybuffer_count: usize,
    error_code: *c_int,
    host: ?*const HostObjectSteps,
    agent_cluster: u64,
) ?*Value;

/// Free serialized buffer from v8_Value_SerializeWithTransfer_CrossIsolate
pub extern fn v8_Free_SerializedBuffer(buffer: [*]u8) void;

/// Free ArrayBuffer transfer data (the copied data from source isolate)
pub extern fn v8_Free_ArrayBufferTransferData(data: [*]ArrayBufferTransferData, count: usize) void;

// ---- lane: serializable ----
/// V8's ValueSerializer and ValueDeserializer, as a HostObjectSteps callback
/// sees them: only to write or read the platform object it was given.
pub const ValueSerializer = opaque {};
pub const ValueDeserializer = opaque {};

/// The host's half of structured serialization for platform objects (HTML
/// 2.7.1): V8's serializer delegate calls `write` for each platform object
/// (its wrapper, BORROWED), its deserializer delegate calls `read` where one
/// was written. `write` returns false, and `read` null, with an exception
/// pending. `read` returns the new object's wrapper as a Global the caller
/// disposes. `data` is handed back to both.
pub const HostObjectSteps = extern struct {
    write: *const fn (data: ?*anyopaque, object: *Value, serializer: *ValueSerializer) callconv(.c) bool,
    read: *const fn (data: ?*anyopaque, deserializer: *ValueDeserializer) callconv(.c) ?*Value,
    data: ?*anyopaque,
};

// The primitives HostObjectSteps write and read a record with - only inside
// `write` / `read`. WriteValue / ReadValue are HTML's sub-serialization and
// sub-deserialization: the same serializer, the same memory. ReadValue's
// result is OWNED; ReadRawBytes' bytes are BORROWED until the
// deserialization ends. A false or null result leaves an exception pending
// (WriteValue, ReadValue) or means the record ended early (the reads).
pub extern fn v8_ValueSerializer_WriteUint32(serializer: *ValueSerializer, value: u32) void;
pub extern fn v8_ValueSerializer_WriteUint64(serializer: *ValueSerializer, value: u64) void;
pub extern fn v8_ValueSerializer_WriteDouble(serializer: *ValueSerializer, value: f64) void;
pub extern fn v8_ValueSerializer_WriteRawBytes(serializer: *ValueSerializer, source: ?*const anyopaque, length: usize) void;
pub extern fn v8_ValueSerializer_WriteValue(serializer: *ValueSerializer, value: *Value) bool;
pub extern fn v8_ValueDeserializer_ReadUint32(deserializer: *ValueDeserializer, value: *u32) bool;
pub extern fn v8_ValueDeserializer_ReadUint64(deserializer: *ValueDeserializer, value: *u64) bool;
pub extern fn v8_ValueDeserializer_ReadDouble(deserializer: *ValueDeserializer, value: *f64) bool;
pub extern fn v8_ValueDeserializer_ReadRawBytes(deserializer: *ValueDeserializer, length: usize, data: *?*const anyopaque) bool;
pub extern fn v8_ValueDeserializer_ReadValue(deserializer: *ValueDeserializer) ?*Value;
/// Throw a "DataCloneError" DOMException with `message` in the current
/// context. Serialization only: it runs the DOMException constructor.
pub extern fn v8_ThrowDataCloneError(message: [*]const u8, length: usize) void;
/// Abort a deserialization with `message`, running no script (V8
/// deserializes inside a DisallowJavascriptExecutionScope); the caller of the
/// deserialization reports the failure.
pub extern fn v8_ThrowDeserializationError(message: [*]const u8, length: usize) void;
// ---- end lane: serializable ----

// Local-handle versions (take raw internal pointer from Local<Value>)
pub extern fn v8_Value_IsObject_Local(value_ptr: *anyopaque) bool;
pub extern fn v8_Value_IsFunction_Local(value_ptr: *anyopaque) bool;
pub extern fn v8_Value_IsArray_Local(value_ptr: *anyopaque) bool;
pub extern fn v8_Value_IsNullOrUndefined_Local(value_ptr: *anyopaque) bool;
pub extern fn v8_Value_IsSymbol_Local(value_ptr: *anyopaque) bool;
pub extern fn v8_Value_IsString_Local(value_ptr: *anyopaque) bool;
pub extern fn v8_Value_ToString_Local(value_ptr: *anyopaque, context: *Context) ?*String;
pub extern fn v8_Value_IsPromise(value: *Value) bool;

/// Check if a value has [[IsHTMLDDA]] internal slot (document.all).
/// Per ECMA-262, these "undetectable" objects are falsy despite being objects.
/// Used for WebIDL this-value validation - document.all should throw TypeError
/// when used as 'this' for incompatible operations.
pub extern fn v8_Value_IsUndetectable(value: *Value) bool;

/// Version for Local handle internal pointers (raw V8 tagged pointer)
pub extern fn v8_Value_IsUndetectable_Local(value_ptr: *anyopaque) bool;

/// Check if a value is a bound function (created via Function.prototype.bind).
/// Used for implementing GetFunctionRealm algorithm per ECMA-262 §7.3.22.
pub extern fn v8_Value_IsBoundFunction(value: *Value) bool;

pub extern fn v8_Value_BooleanValue(value: *Value, isolate: *Isolate) bool;
pub extern fn v8_Value_NumberValue(value: *Value, context: *Context) f64;
pub extern fn v8_Value_Int32Value(value: *Value, context: *Context) i32;
/// ToInt32 (WebIDL `long`). False when ToNumber threw; the exception is left
/// pending, so a native callback returning at once rethrows it to script.
pub extern fn v8_Value_ToInt32(value: *Value, context: *Context, out: *i32) bool;
pub extern fn v8_Value_ToNumber(value: *Value, context: *Context, out: *f64) bool;
/// ToNumeric (ECMA-262 7.1.3): returns an owned Global holding a Number or BigInt,
/// or null with the exception left pending.
pub extern fn v8_Value_ToNumeric(value: *Value, context: *Context) ?*Value;
/// ToBigInt (ECMA-262 7.1.15): returns an owned Global holding a BigInt,
/// or null with the exception left pending.
pub extern fn v8_Value_ToBigInt(value: *Value, context: *Context) ?*Value;
pub extern fn v8_Value_Uint32Value(value: *Value, context: *Context) u32;
pub extern fn v8_Value_IntegerValue(value: *Value, context: *Context) i64;
pub extern fn v8_Value_ToString(value: *Value, context: *Context) ?*String;
pub extern fn v8_Value_StrictEquals(value1: *Value, value2: *Value) bool;
pub extern fn v8_Value_Dispose(value: *Value) void;

// Name Functions
pub extern fn v8_Name_IsString(name: *Name) bool;

// String Functions (for raw pointers from callbacks)
pub extern fn v8_String_Utf8Length_Raw(str: *const String) c_int;
pub extern fn v8_String_WriteUtf8_Raw(str: *const String, buffer: [*]u8, length: c_int) c_int;
/// A property key's WTF-8 in ONE pass when it fits `buffer` (lane qperf1,
/// GitHub #551): 1 and its byte count in `length`; else 0 and the byte
/// count it needs in `length` (write it with v8_String_WriteUtf8_Raw).
pub extern fn v8_String_ReadWtf8_Raw(str: *const String, buffer: [*]u8, capacity: c_int, length: *c_int) c_int;

// Number value extraction for raw pointers (from callbacks/anyopaque)
pub extern fn v8_Value_NumberValue_Raw(value: *const anyopaque) f64;

// String value extraction for raw pointers (from callbacks/anyopaque)
// Returns -1 if not a string, otherwise UTF-8 byte length
pub extern fn v8_Value_StringLength_Raw(value: *const anyopaque) c_int;
// Writes UTF-8 to buffer, returns bytes written
pub extern fn v8_Value_StringWriteUtf8_Raw(value: *const anyopaque, buffer: [*]u8, buffer_len: c_int) c_int;

// Object operations
pub extern fn v8_Object_New(isolate: *Isolate) ?*Object;
pub extern fn v8_Object_NewWithNullPrototype(context: *Context) ?*Object;

/// Create a plain object {} in a specific context (for cross-realm support).
/// The object's prototype will be the target context's Object.prototype,
/// which is essential for correct cross-realm toJSON behavior per WebIDL spec.
///
/// Example: When calling other.DOMRectReadOnly.prototype.toJSON.call(rect),
/// the result object must have other's Object.prototype, not the caller's.
pub extern fn v8_Object_NewInContext(context: *Context) ?*Object;

/// Create an array [] in a specific context (for cross-realm support).
/// The array's prototype will be the target context's Array.prototype.
pub extern fn v8_Array_NewInContext(context: *Context, length: c_int) ?*Array;

pub extern fn v8_Object_Set(object: *Object, context: *Context, key: *Value, value: *Value) bool;
pub extern fn v8_Object_Delete(object: *Object, context: *Context, key: *Value) bool;
pub extern fn v8_Object_CreateDataProperty(object: *Object, context: *Context, key: *String, value: *Value) bool;
pub extern fn v8_Object_Get(object: *Object, context: *Context, key: *Value) ?*Value;
pub extern fn v8_Object_HasOwnProperty(object: *Object, context: *Context, key: *Value) bool;
/// ECMAScript HasOwnProperty(O, P) with its throw reported: 1 or 0, or -1 when
/// [[GetOwnProperty]] threw (the exception left pending) or the key is no Name.
pub extern fn v8_Object_HasOwnPropertyOrThrow(object: *Object, context: *Context, key: *Value) c_int;
/// The bytes an AllowSharedBufferSource holds: an ArrayBuffer's (none when
/// detached), a SharedArrayBuffer's, or a view's window over either. False
/// when `value` is none of those. The pointer is valid until script next runs
/// or the buffer is detached.
pub extern fn v8_AllowSharedBufferSource_Bytes(value: *Value, data: *?*anyopaque, byte_length: *usize) bool;
/// The bytes a buffer source over a NON-shared buffer holds: an ArrayBuffer's
/// (none when detached) or a view's window over an ArrayBuffer. False for a
/// SharedArrayBuffer, a view over one, and anything else. Valid until script
/// next runs or the buffer is detached.
pub extern fn v8_BufferSource_UnsharedBytes(value: *Value, data: *?*anyopaque, byte_length: *usize) bool;
pub extern fn v8_Object_GetOwnPropertyDescriptor(object: *Object, context: *Context, key: *Value) ?*Value;
pub extern fn v8_Object_GetOwnPropertyNames(context: *Context, obj: *Object) ?*Array;
pub extern fn v8_Object_GetOwnPropertyNamesAsStrings(context: *Context, obj: *Object) ?*Array;
pub extern fn v8_Object_GetOwnPropertySymbols(context: *Context, obj: *Object) ?*Array;
pub extern fn v8_Object_GetPropertyNames(context: *Context, obj: *Object) ?*Array;
/// Internal fields: a realm's global keeps one, field 0, its instance
/// (realm_global.zig); no other wrapper has any since lane wrap1 b2 - a
/// platform object's instance is its anchor's (v8_Object_Instance).
/// `value` may be null: clearing field 0 is how a discarded Window is severed
/// from its global proxy (realm_global.clearInstance).
pub extern fn v8_Object_SetAlignedPointerInInternalField(object: *Object, index: c_int, value: ?*anyopaque) void;
/// The object's internal field count - of a legacy platform object's proxy,
/// its target's.
pub extern fn v8_Object_InternalFieldCount(object: *Object) c_int;
/// The aligned pointer in internal field `index` (a proxy's target's), or
/// null when the object has no such field. A field read and nothing else:
/// the instance a wrapper reaches is v8_Object_Instance.
pub extern fn v8_Object_GetAlignedPointerFromInternalField(object: *Object, index: c_int) ?*anyopaque;
/// The instance `object` reaches, or null - the binding's ONE read of a
/// platform object's instance (v8_wrapper.cpp instanceOfObject; Blink's
/// ToAnyScriptWrappable): looked through a legacy platform object's proxy to
/// its target, a non-node platform object's PlatformAnchor (Object::Unwrap
/// under the platform anchors' tags; null once severed), a node's NodeAnchor
/// (its slot's node), or a realm's global's internal field 0. Null for any
/// other object. The isolate is the current one.
pub extern fn v8_Object_Instance(object: *Object) ?*anyopaque;
/// THE LINK (platform_anchor.zig `bind`; Blink's V8DOMWrapper::SetNativeInfo):
/// `box`'s object - through a legacy platform object's proxy, its target -
/// reaches `instance` from here, by a new anchor on `isolate`'s C++ heap that
/// the object is Wrapped with (v8::Object::Wrap): a HolderAnchor when
/// `holds_nodes` (once the realm's cache has taken the wrapper, a collection
/// that marks it calls the record's `trace_holder`: the wrapper redesign's
/// P6), a PlatformAnchor otherwise. An object that has an internal field (a
/// realm's global) has the instance written there. False, with nothing bound,
/// for an object that is no API object.
pub extern fn v8_PlatformObject_Bind(isolate: *Isolate, box: *Object, instance: *anyopaque, holds_nodes: bool) bool;
/// `box`'s object reaches no instance from here (platform_anchor.zig `sever`;
/// Blink's V8DOMWrapper::ClearNativeInfo): its anchor is severed - or its
/// internal field 0 cleared, where it has one. Nothing for an object never
/// bound, and nothing for a wrapper its realm's cache holds (the cache severs
/// that one with its record: v8_WrapperCell_Detach). The isolate is the
/// current one.
pub extern fn v8_PlatformObject_Sever(box: *Object) void;

/// The wrapper cache's record of one non-node wrapper as v8_wrapper.cpp reads
/// it (CraneWrapperCell): wrapper_cache.zig's `Cell`.
pub const WrapperCell = opaque {};
/// The realm's cache takes the wrapper in `box` (wrapper_cache.zig `set`):
/// `cell`'s reference becomes a droppable v8::TracedReference to it and the
/// wrapper's anchor names `cell`. False, with nothing changed, when the
/// object has no platform anchor of its own instance to attach (a realm's
/// global, a plain object) or the isolate has no weak processing for it: the
/// cache then holds the wrapper by a weak Global.
pub extern fn v8_WrapperCell_Attach(isolate: *Isolate, box: *Object, cell: *WrapperCell) bool;
/// The cache lets go of the wrapper `cell` holds, outside a collection: its
/// handle is Reset - a traced reference, or an in-place weak Global with its
/// arm - and the wrapper's anchor stops naming `cell` - it
/// reaches the instance itself again when `keep_link`, nothing otherwise
/// (severed). Nothing for an empty reference. On `isolate`'s thread; it is
/// entered for the call if it is not current.
pub extern fn v8_WrapperCell_Detach(isolate: *Isolate, cell: *WrapperCell, keep_link: bool) void;
/// The cache holds `cell`'s wrapper strongly from here (`strong`: a strong
/// handle beside the record's reference, kept by the isolate's record), or
/// no more. On `isolate`'s thread; it is entered for the call if it is not
/// current.
pub extern fn v8_WrapperCell_SetStrong(isolate: *Isolate, cell: *WrapperCell, strong: bool) void;
/// The wrapper caches' two steps inside `isolate`'s collections, installed
/// once per isolate: `weak(data)` in a full collection's atomic pause after
/// its marking, `dropped(data, cell)` when a young-generation collection
/// dropped `cell`'s wrapper (its reference Reset, its anchor severed). No V8
/// call from either but v8_Isolate_QueueFinalizer. False for an isolate with
/// no record or no anchors' registry (node_wrappers.prepareHolderTracing
/// makes it).
pub extern fn v8_Isolate_SetPlatformWrapperHooks(
    isolate: *Isolate,
    data: ?*anyopaque,
    weak: *const fn (?*anyopaque) callconv(.c) void,
    dropped: *const fn (?*anyopaque, *WrapperCell) callconv(.c) void,
    changed: *const fn (?*anyopaque, *WrapperCell) callconv(.c) void,
) bool;
/// Unwrapped-owner trace hook (lane rc9): invoked inside NodeWrapperRegistry::
/// Trace during every full collection's atomic pause so unwrapped platform
/// objects holding TracedHold values survive until wrapped.
pub extern fn v8_Isolate_SetUnwrappedTracedHook(
    isolate: *Isolate,
    trace_unwrapped: ?*const fn (?*anyopaque, ?*anyopaque, ?*anyopaque) callconv(.c) void,
) void;
/// The realm's cache takes the wrapper in `box` by a weak handle
/// (wrapper_cache.zig `heldByWeakHandle`): `cell`'s word becomes a v8::Global
/// of the wrapper, in place and armed weak at once (`box` still holds the
/// wrapper), and the wrapper's anchor names `cell`. False, with nothing
/// changed, as v8_WrapperCell_Attach.
pub extern fn v8_WrapperCell_AttachWeak(isolate: *Isolate, box: *Object, cell: *WrapperCell) bool;
/// `cell`'s traced reference becomes a v8::Global of the same wrapper, in
/// place: the binding changed the wrapper. Armed weak at once when `arm`,
/// strong otherwise. False for an empty reference.
pub extern fn v8_WrapperCell_ToWeakHandle(isolate: *Isolate, cell: *WrapperCell, arm: bool) bool;
/// Arm the in-place Global of `cell` weak. Its parameter is the wrapper's
/// anchor, which names `cell`: when the wrapper dies, V8's first pass hands
/// `cell` to the caches' `dropped` hook (v8_Isolate_SetPlatformWrapperHooks)
/// - out of its cache's map, its finalizer onto the agent's queue - and, in a
/// young-generation collection, lists the anchor for its free ahead of the
/// collector. Nothing is allocated for the arm.
pub extern fn v8_WrapperCell_ArmWeak(isolate: *Isolate, cell: *WrapperCell) void;
/// The in-place Global of `cell` stops being weak: the cache holds the
/// wrapper strongly (the caller sets the record's strong bit).
pub extern fn v8_WrapperCell_Disarm(cell: *WrapperCell) void;
/// `finalize(user_data, 0)` joins `isolate`'s finalizer queue: it runs at the
/// agent's next safe point, as a collected weak Global's finalizer does.
/// Callable inside a collection. False, with nothing queued, for an isolate
/// with no record.
pub extern fn v8_Isolate_QueueFinalizer(isolate: *Isolate, finalize: WeakCallbackFn, user_data: ?*anyopaque) bool;
/// Every finalizer on `isolate`'s queue that is `finalize` and that `belongs`
/// claims leaves the queue uncalled; `taken` is then called with each one's
/// user data, oldest first (a realm's cache at its end).
pub extern fn v8_Isolate_TakeQueuedFinalizers(
    isolate: *Isolate,
    finalize: WeakCallbackFn,
    belongs: *const fn (?*anyopaque, ?*anyopaque) callconv(.c) bool,
    taken: *const fn (?*anyopaque, ?*anyopaque) callconv(.c) void,
    context: ?*anyopaque,
) void;
/// The realm's cache took a wrapper whose instance holds `bytes` of host
/// memory: they join the agent's figure of the instances behind its live
/// non-node wrappers, which V8 is told at the agent's next safe point once
/// 128 KB wait (v8_wrapper.cpp, "What the instances behind non-node wrappers
/// hold"). No V8 call here.
pub extern fn v8_Isolate_NoteWrappedInstance(isolate: *Isolate, bytes: usize) void;
/// A collection found dead the wrapper of a record that put `bytes` into that
/// figure: they leave it. Found by a young collection they stay in what V8
/// is told, as dead, until the agent's next full collection (as the object
/// behind a dropped wrapper stays on Blink's heap); a full collection tells
/// V8 for all its dead at the end of its weak processing. No V8 call here.
pub extern fn v8_Isolate_NoteWrapperDead(isolate: *Isolate, bytes: usize) void;
/// A record that put `bytes` into that figure is freed with its wrapper not
/// found dead (a remove, its realm's end): they leave the figure, and V8's
/// count at the agent's next safe point. No V8 call here.
pub extern fn v8_Isolate_NoteInstanceGone(isolate: *Isolate, bytes: usize) void;
/// The figure itself - what the instances behind the agent's live non-node
/// wrappers hold - or, with `reported`, what V8 holds of it now as external
/// memory. Diagnostics and tests.
pub extern fn v8_Debug_WrappedInstanceBytes(isolate: ?*Isolate, reported: bool) u64;
/// What V8 is still told for the instances whose wrapper died since the
/// agent's last full collection (they left the figure at their death).
/// Diagnostics and tests.
pub extern fn v8_Debug_WrappedInstanceDeadBytes(isolate: ?*Isolate) u64;
pub extern fn v8_Object_Dispose(obj: *Object) void;
pub extern fn v8_Object_DefineProperty(object: *Object, context: *Context, key: *Value, value: *Value, writable: bool, enumerable: bool, configurable: bool) bool;

/// Set an accessor property (getter/setter) on an existing V8 Object
/// This creates an own property with getter/setter functions, visible to Object.getOwnPropertyDescriptor
/// Used to make Window properties own properties of the global object for cross-realm compliance
pub extern fn v8_Object_SetAccessorProperty(
    object: *Object,
    context: *Context,
    name: *String,
    getter: ?FunctionCallback,
    setter: ?FunctionCallback,
) bool;

pub extern fn v8_Object_SetPrototype(object: *Object, context: *Context, prototype: *Value) bool;
/// Set the prototype using the newer V2 API that works properly with global objects
pub extern fn v8_Object_SetPrototypeV2(object: *Object, context: *Context, prototype: *Value) bool;
pub extern fn v8_Object_GetPrototype(object: *Object) ?*Value;
/// The prototype script sees: skips a global proxy's hidden JSGlobalObject.
pub extern fn v8_Object_GetPrototypeV2(object: *Object) ?*Value;

pub const AccessorNameGetterCallback = *const fn (property: *Name, info: *const PropertyCallbackInfo) callconv(.c) void;

/// %Error.prototype% of `context` - the realm's intrinsic. Caller owns it.
pub extern fn v8_Context_ErrorPrototype(context: *Context) ?*Object;
/// %AsyncIteratorPrototype% of `context` - the realm's intrinsic, by V8's own
/// name for it (no script is evaluated), kept per context. Caller owns it.
pub extern fn v8_Context_AsyncIteratorPrototype(isolate: *Isolate, context: *Context) ?*Value;
/// Whether two module handles name the same module.
pub extern fn v8_Module_Equals(a: *Module, b: *Module) bool;

pub extern fn v8_Object_SetLazyDataProperty(
    object: *Object,
    context: *Context,
    name: *Name,
    getter: AccessorNameGetterCallback,
    data: ?*Value,
) void;

/// `name` (UTF-8, internalized) as a lazy data property of every object V8
/// makes from `template` - a context's global, made from Window's instance
/// template: its first read calls `getter`, whose result replaces it as an
/// ordinary data property; writable, configurable, not enumerable (WebIDL
/// 3.7's interface object property). `index` is the property's data, read
/// back with `v8_PropertyCallbackInfo_DataInt32`. Blink installs every
/// exposed construct of a global this way, once per isolate
/// (IDLMemberInstaller::InstallExposedConstructs, Chromium
/// platform/bindings/idl_member_installer.cc). On the isolate's thread, the
/// isolate entered.
pub extern fn v8_ObjectTemplate_SetLazyDataPropertyIndexed(
    template: *ObjectTemplate,
    name: [*]const u8,
    name_len: c_int,
    getter: AccessorNameGetterCallback,
    index: i32,
) void;

/// The same on one object - a global made already (the per-realm
/// overload: a construct only some realms expose). False when V8 refused it.
pub extern fn v8_Object_SetLazyDataPropertyIndexed(
    object: *Object,
    context: *Context,
    name: [*]const u8,
    name_len: c_int,
    getter: AccessorNameGetterCallback,
    index: i32,
) bool;

/// The int32 a lazy data property's getter was given as its data
/// (`v8_ObjectTemplate_SetLazyDataPropertyIndexed`), or `fallback` when its
/// data is not one. No handle is made.
pub extern fn v8_PropertyCallbackInfo_DataInt32(info: *const PropertyCallbackInfo, fallback: i32) i32;

pub extern fn v8_Object_PreventExtensions(object: *Object, context: *Context) bool;
pub extern fn v8_Object_Has(context: *Context, obj: *Object, key: [*:0]const u8) bool;
pub extern fn v8_Object_GetPropertyWithSymbol(context: *Context, obj: *Object, symbol: *Symbol) ?*Value;

/// Create a property descriptor object for Object.getOwnPropertyDescriptor
/// Returns an object like: { value: <value>, writable: <bool>, enumerable: <bool>, configurable: <bool> }
/// This is the format expected by V8 when returning from descriptor callbacks
pub extern fn v8_CreateDataPropertyDescriptor(
    context: *Context,
    value: *Value,
    writable: bool,
    enumerable: bool,
    configurable: bool,
) ?*Object;

// Array operations
pub extern fn v8_Array_New(isolate: *Isolate, length: c_int) *Array;
pub extern fn v8_Array_Length(arr: *Array) u32;
pub extern fn v8_Array_Get(context: *Context, arr: *Array, index: u32) ?*Value;
/// CreateDataProperty(arr, index, value) - defines the element, never a [[Set]]
/// (no Array.prototype setter runs): for arrays the engine builds.
pub extern fn v8_Array_Set(arr: *Array, context: *Context, index: u32, value: *Value) bool;
/// arr.length = length (ArraySetLength: the elements past it deleted), making
/// no handle. False if it could not be written.
pub extern fn v8_Array_SetLength(arr: *Array, context: *Context, length: u32) bool;
/// Object.freeze(object). False if it could not be frozen.
pub extern fn v8_Object_Freeze(object: *Object, context: *Context) bool;
pub extern fn v8_Array_Dispose(arr: *Array) void;

// Script compilation and execution
pub extern fn v8_Script_Compile(context: *Context, source: *String) ?*Script;
/// Compile a script with source origin information (for error messages and source maps)
pub extern fn v8_Script_CompileWithOrigin(context: *Context, source: *String, resource_name: *String) ?*Script;
pub extern fn v8_Script_Run(context: *Context, script: *Script) ?*Value;
pub extern fn v8_Script_Dispose(script: *Script) void;

// ============================================================================
// V8 Exception Handling with TryCatch
// ============================================================================
//
// These types and functions provide detailed exception information when V8
// operations fail. The "_Safe" variants wrap operations with TryCatch to
// capture error messages, stack traces, and source location information.

/// V8 error information extracted from exceptions
/// Captures detailed exception data including message, stack trace, and source location.
/// All string fields are heap-allocated and must be freed via v8_FreeErrorInfo.
pub const V8ErrorInfo = extern struct {
    /// Whether an error occurred
    has_error: bool,
    /// Exception message (heap-allocated, null-terminated)
    message: ?[*:0]u8,
    /// Stack trace string (heap-allocated, null-terminated, may be null)
    stack_trace: ?[*:0]u8,
    /// Line number where error occurred (-1 if unknown)
    line_number: c_int,
    /// Column number where error occurred (-1 if unknown)
    column_number: c_int,
    /// Source line text (heap-allocated, null-terminated, may be null)
    source_line: ?[*:0]u8,
    /// Resource name/URL (heap-allocated, null-terminated, may be null)
    resource_name: ?[*:0]u8,
    /// The thrown value (Global<Value>*), or null when none was captured.
    /// OWNED BY THIS STRUCT: `v8_FreeErrorInfo` disposes it. A caller that
    /// needs the value after freeing the info must copy it into its own Global
    /// first (`v8_Global_Get` + `v8_Value_ToGlobal`).
    exception: ?*Value,

    /// Get the message as a Zig slice
    pub fn getMessage(self: *const V8ErrorInfo) ?[]const u8 {
        if (self.message) |msg| {
            return std.mem.sliceTo(msg, 0);
        }
        return null;
    }

    /// Get the stack trace as a Zig slice
    pub fn getStackTrace(self: *const V8ErrorInfo) ?[]const u8 {
        if (self.stack_trace) |st| {
            return std.mem.sliceTo(st, 0);
        }
        return null;
    }

    /// Get the source line as a Zig slice
    pub fn getSourceLine(self: *const V8ErrorInfo) ?[]const u8 {
        if (self.source_line) |sl| {
            return std.mem.sliceTo(sl, 0);
        }
        return null;
    }

    /// Get the resource name as a Zig slice
    pub fn getResourceName(self: *const V8ErrorInfo) ?[]const u8 {
        if (self.resource_name) |rn| {
            return std.mem.sliceTo(rn, 0);
        }
        return null;
    }
};

/// Free a V8ErrorInfo structure, its strings and its `exception` Global
pub extern fn v8_FreeErrorInfo(info: ?*V8ErrorInfo) void;

/// "Extract error information" for a thrown value that did not come through a
/// TryCatch (a rejected module evaluation promise, a stored parse error).
/// Returns a new info - free with v8_FreeErrorInfo - whose `exception` is a
/// fresh Global of the value, or null when given nothing to work with.
pub extern fn v8_Exception_GetErrorInfo(context: *Context, exception: *Value) ?*V8ErrorInfo;

/// Result of safe script compilation
pub const V8ScriptCompileResult = extern struct {
    /// Compiled script (null if compilation failed)
    script: ?*Script,
    /// Error information (null if compilation succeeded)
    error_info: ?*V8ErrorInfo,
};

/// Result of safe script execution
pub const V8ScriptRunResult = extern struct {
    /// Execution result value (null if execution failed)
    value: ?*Value,
    /// Error information (null if execution succeeded)
    error_info: ?*V8ErrorInfo,
};

/// Result of safe function calls
pub const V8FunctionCallResult = extern struct {
    /// Return value (null if call failed)
    value: ?*Value,
    /// Error information (null if call succeeded)
    error_info: ?*V8ErrorInfo,
};

/// Result of safe module compilation
pub const V8ModuleCompileResult = extern struct {
    /// Compiled module (null if compilation failed)
    module: ?*Module,
    /// Error information (null if compilation succeeded)
    error_info: ?*V8ErrorInfo,
};

/// Result of safe module evaluation
pub const V8ModuleEvaluateResult = extern struct {
    /// Evaluation result value (null if evaluation failed)
    value: ?*Value,
    /// Error information (null if evaluation succeeded)
    error_info: ?*V8ErrorInfo,
};

/// Result of safe ToString conversion (WebIDL § 3.2.1 compliant)
pub const V8ToStringResult = extern struct {
    value: ?*String,
    exception: ?*Value,
};

pub extern fn v8_Value_ToString_Safe(value: *Value, context: *Context) *V8ToStringResult;
pub extern fn v8_FreeToStringResult(result: ?*V8ToStringResult) void;

/// Compile a script with TryCatch error handling
/// Returns both the compiled script (on success) and detailed error info (on failure).
/// Caller must free the result with v8_FreeScriptCompileResult.
pub extern fn v8_Script_Compile_Safe(context: *Context, source: *String) *V8ScriptCompileResult;

/// Compile a script with origin and TryCatch error handling
pub extern fn v8_Script_CompileWithOrigin_Safe(context: *Context, source: *String, resource_name: *String) *V8ScriptCompileResult;

/// Free a V8ScriptCompileResult (does not free the script if non-null)
pub extern fn v8_FreeScriptCompileResult(result: ?*V8ScriptCompileResult) void;

/// Run a compiled script with TryCatch error handling
/// Returns both the result value (on success) and detailed error info (on failure).
/// Caller must free the result with v8_FreeScriptRunResult.
pub extern fn v8_Script_Run_Safe(context: *Context, script: *Script) *V8ScriptRunResult;

/// Free a V8ScriptRunResult (does not free the value if non-null)
pub extern fn v8_FreeScriptRunResult(result: ?*V8ScriptRunResult) void;

/// Call a JavaScript function with TryCatch error handling
/// Returns both the return value (on success) and detailed error info (on failure).
/// Caller must free the result with v8_FreeFunctionCallResult.
pub extern fn v8_Function_Call_Safe(
    function: *Value,
    context: *Context,
    recv: ?*Value,
    argc: c_int,
    argv: ?[*]*Value,
) *V8FunctionCallResult;

/// Call a function with receiver and TryCatch error handling
pub extern fn v8_Function_CallWithReceiver_Safe(
    context: *Context,
    function: *Function,
    receiver: ?*Value,
    argc: c_int,
    argv: ?[*]*Value,
) *V8FunctionCallResult;

/// Free a V8FunctionCallResult (does not free the value if non-null)
pub extern fn v8_FreeFunctionCallResult(result: ?*V8FunctionCallResult) void;

/// Call `function` with `recv` (null = undefined) under a TryCatch and return
/// the COMPLETION: the result with `threw.* == false`, or the thrown VALUE
/// with `threw.* == true` - caught, not left pending. Null (with `threw`
/// true) only when `function` is not callable or the isolate is terminating.
/// A non-null result is a new Global<Value>* the caller owns.
/// Run `body(data)` under a TryCatch. Returns whether it threw; the thrown
/// value (the caller owns it) is in `exception.*` and the exception is
/// cleared. A terminating isolate is rethrown and reports false.
pub extern fn v8_RunCatching(isolate: *Isolate, body: *const fn (?*anyopaque) callconv(.c) void, data: ?*anyopaque, exception: *?*Value) bool;

/// Run `body(data)` in a binding catch scope - what a [CEReactions] member's
/// dispatch runs in (Blink's CEReactionsScope holds a TryCatch the same way):
/// an exception the body leaves pending is held by the scope, where
/// `v8_WithBindingExceptionSetAside` can set it aside, and rethrown when it ends.
pub extern fn v8_RunInBindingCatchScope(isolate: *Isolate, body: *const fn (?*anyopaque) callconv(.c) void, data: ?*anyopaque) void;

/// Run `steps(data)` with what the innermost binding catch scope holds set
/// aside, then pending again in that scope; whatever the steps leave pending
/// is cleared. 0: ran. 1: ran, and a termination began inside the steps (it
/// stays in force; what was set aside is dropped with the script it ends).
/// -1: an exception is pending outside any binding catch scope (left pending;
/// the steps did not run). -2: the isolate is terminating (the steps did not
/// run).
pub extern fn v8_WithBindingExceptionSetAside(isolate: *Isolate, steps: *const fn (?*anyopaque) callconv(.c) void, data: ?*anyopaque) c_int;

pub extern fn v8_Function_CallCatching(
    context: *Context,
    function: *Value,
    recv: ?*Value,
    argc: c_int,
    argv: ?[*]const *Value,
    threw: *bool,
) ?*Value;

/// v8_Function_CallCatching for a Call that invokes no callback (the iterator
/// protocol of a WebIDL conversion): no kAuto microtask checkpoint follows it
/// at call depth 0 (v8_wrapper.cpp, NativeStepScope).
pub extern fn v8_Function_CallCatchingNativeStep(
    context: *Context,
    function: *Value,
    recv: ?*Value,
    argc: c_int,
    argv: ?[*]const *Value,
    threw: *bool,
) ?*Value;

/// Get(object, key) under a TryCatch: the value with `threw.* == false`, or the
/// thrown value with `threw.* == true`, caught rather than left pending. Null
/// with `threw` true only when there is nothing to report. A non-null result
/// is a new Global<Value>* the caller owns.
pub extern fn v8_Object_GetCatching(
    context: *Context,
    object: *Value,
    key: [*]const u8,
    key_len: c_int,
    threw: *bool,
) ?*Value;

/// A second, independently owned Global for the same value. Null for null/empty.
pub extern fn v8_Global_Clone(global: ?*Value) ?*Value;

/// The value `global` holds, MOVED into a Global of the caller's own: no V8
/// handle is made, and `global` is left empty, still its owner's to dispose.
/// Null for null/empty. engine.keepCallbackFunction's (and
/// keepCallbackInterface's) move.
pub extern fn v8_Global_TakeOver(global: ?*Value) ?*Value;

/// The binding's Global for a callback-function value, when its call is over:
/// deleted at once when a take emptied it, disposed otherwise.
pub extern fn v8_Global_DisposeCallbackValue(global: ?*Value) void;

/// Tests: how many Globals carry a realm tag, and whether `global` does.
pub extern fn v8_Debug_RealmTaggedHandleCount() usize;
pub extern fn v8_Debug_IsRealmTagged(global: ?*Value) bool;
/// How many weakened tagged handles the current isolate's detached realms'
/// stores keep (v8_wrapper.cpp IsolateData::retained_tags). For tests.
pub extern fn v8_Debug_RetainedTagHandleCount() usize;
/// How many of the current isolate's weakened tagged handles were disposed
/// while it was not the current isolate. For tests.
pub extern fn v8_Debug_RetainedTagMisses() usize;
/// The wrapper class id on a Global's node: the ledger's kind (low byte) and
/// the map flags (0x8000 armed, 0x4000 realm-tagged). For tests.
pub extern fn v8_Debug_HandleClassId(handle: ?*anyopaque) u16;
/// Write a Global's node class id. For tests.
pub extern fn v8_Debug_SetHandleClassId(handle: ?*anyopaque, class_id: u16) void;
/// The address of a Global's node in V8's global-handle table. For tests.
pub extern fn v8_Debug_HandleNode(handle: ?*anyopaque) ?*anyopaque;

/// Run `body(data)` with V8's automatic microtask execution suppressed
/// (Isolate::SuppressMicrotaskExecutionScope, held on the C++ stack).
pub extern fn v8_RunWithMicrotasksSuppressed(
    isolate: *Isolate,
    body: *const fn (?*anyopaque) callconv(.c) void,
    data: ?*anyopaque,
) void;

/// promise.[[PromiseIsHandled]] = true (WebIDL "mark as handled"). No-op for a non-promise.
pub extern fn v8_Promise_MarkAsHandled(promise: ?*Value) void;

/// ArrayBufferView kinds; the order is shared with v8_wrapper.cpp (CraneViewKind).
/// A new kind is appended: float16 came after data_view.
pub const ViewKind = enum(c_int) {
    int8,
    uint8,
    uint8_clamped,
    int16,
    uint16,
    int32,
    uint32,
    float32,
    float64,
    bigint64,
    biguint64,
    data_view,
    float16,

    /// Element size from the typed array constructors table (1 for DataView).
    pub fn elementSize(self: ViewKind) usize {
        return switch (self) {
            .int8, .uint8, .uint8_clamped, .data_view => 1,
            .int16, .uint16, .float16 => 2,
            .int32, .uint32, .float32 => 4,
            .float64, .bigint64, .biguint64 => 8,
        };
    }
};

pub const ViewInfo = extern struct {
    kind: ViewKind,
    byte_offset: usize,
    byte_length: usize,
    /// [[ArrayLength]], or the byte length for a DataView.
    length: usize,
    buffer_byte_length: usize,
    buffer_detached: bool,
    buffer_shared: bool,
    /// IsFixedLengthArrayBuffer([[ViewedArrayBuffer]]) is false: a resizable
    /// ArrayBuffer or a growable SharedArrayBuffer.
    buffer_resizable: bool,
};

/// Describe an ArrayBufferView. False when `view` is not one of a known kind.
pub extern fn v8_ArrayBufferView_Describe(view: *Value, out: *ViewInfo) bool;
/// view.[[ViewedArrayBuffer]] as a new owned Global.
pub extern fn v8_ArrayBufferView_Buffer(view: *Value) ?*Value;
/// Construct(ctor-of-kind, « buffer, byteOffset, length »); `length` in
/// elements (bytes for a DataView). New owned Global, or null when it does not fit.
pub extern fn v8_ArrayBufferView_New(kind: ViewKind, buffer: *Value, byte_offset: usize, length: usize) ?*Value;
/// AllocateArrayBuffer(%ArrayBuffer%, byteLength). New owned Global, or null on failure.
pub extern fn v8_ArrayBuffer_Allocate(byte_length: usize) ?*Value;
/// Streams § 8.3 CanTransferArrayBuffer(O).
pub extern fn v8_ArrayBuffer_CanTransfer(buffer: *Value) bool;
/// Streams § 8.3 TransferArrayBuffer(O): detach and return a new owned
/// ArrayBuffer over the same data block; null when it cannot be transferred.
pub extern fn v8_ArrayBuffer_Transfer(buffer: *Value) ?*Value;
/// Data pointer and byte length; false when detached or not an ArrayBuffer.
pub extern fn v8_ArrayBuffer_Bytes(buffer: *Value, data: *?*anyopaque, byte_length: *usize) bool;

/// HTML "queue a microtask" on the isolate's own queue; `callback` owns `data`.
pub const ZigMicrotaskCallback = *const fn (data: ?*anyopaque) callconv(.c) void;
pub extern fn v8_Isolate_QueueMicrotask(isolate: *Isolate, callback: ZigMicrotaskCallback, data: ?*anyopaque) void;

/// Settlement callback for `v8_Promise_React`: `value` is a new Global<Value>* the
/// callee owns, `rejected` says which way the promise settled.
pub const ZigReactionCallback = *const fn (data: ?*anyopaque, value: ?*Value, rejected: bool) callconv(.c) void;

/// WebIDL "react to" `promise`: `callback(data, value, rejected)` runs exactly
/// once, when the promise settles - unless the reaction was disarmed first
/// (`v8_Array_ClearElement(holder, reaction_data_slot)`). False (and no call,
/// ever) if `promise` is not a promise. The derived promise is marked
/// handled. `holder_out` receives the reaction's holder - the array both
/// reaction functions share as their [[data]], `data` in slot
/// `reaction_data_slot` - as a new STRONG Global the caller owns (weaken or
/// dispose it: strong, it keeps the realm alive).
pub extern fn v8_Promise_React(
    context: *Context,
    promise: *Value,
    callback: ZigReactionCallback,
    data: ?*anyopaque,
    holder_out: *?*Value,
) bool;

/// The slot of a reaction's holder that carries its `data` (v8_wrapper.cpp
/// `kReactionData`).
pub const reaction_data_slot: u32 = 0;

/// `array[index] = undefined` in the array's own creation context: how a
/// reaction's holder or an asynchronous iterator's state is disarmed. `array`
/// BORROWED; an empty handle or a non-array is left alone. Runs no script.
pub extern fn v8_Array_ClearElement(array: *Value, index: u32) void;

/// Get the [[BoundTargetFunction]] of a bound function.
/// Used for implementing GetFunctionRealm algorithm per ECMA-262 §7.3.22.
/// Returns null if the value is not a bound function.
pub extern fn v8_BoundFunction_GetBoundTargetFunction(func: *Function) ?*Function;

/// Get the creation context (realm) of a function.
/// This is the context where the function was instantiated, which is critical
/// for cross-realm constructor support per WebIDL §3.7.2.
pub extern fn v8_Function_GetCreationContext(func: *Function) ?*Context;

/// Compile an ES module with TryCatch error handling
/// Returns both the compiled module (on success) and detailed error info (on failure).
/// Caller must free the result with v8_FreeModuleCompileResult.
pub extern fn v8_Module_Compile_Safe(
    context: *Context,
    source: *String,
    resource_name: ?*String,
) *V8ModuleCompileResult;

/// Free a V8ModuleCompileResult (does not free the module if non-null)
pub extern fn v8_FreeModuleCompileResult(result: ?*V8ModuleCompileResult) void;

/// Evaluate a module with TryCatch error handling
/// Returns both the result value (on success) and detailed error info (on failure).
/// Caller must free the result with v8_FreeModuleEvaluateResult.
pub extern fn v8_Module_Evaluate_Safe(context: *Context, module: *Module) *V8ModuleEvaluateResult;

/// Free a V8ModuleEvaluateResult (does not free the value if non-null)
pub extern fn v8_FreeModuleEvaluateResult(result: ?*V8ModuleEvaluateResult) void;

// ============================================================================
// ES Module API
// ============================================================================

/// Module status values
/// Spec: https://tc39.es/ecma262/#sec-moduleevaluation
pub const ModuleStatus = enum(c_int) {
    Uninstantiated = 0,
    Instantiating = 1,
    Instantiated = 2,
    Evaluating = 3,
    Evaluated = 4,
    Errored = 5,
};

/// Compile source code as an ES Module
/// Returns null on compilation error (syntax error, etc.)
///
/// @param context - V8 context for compilation
/// @param source - Module source code as V8 String
/// @param resource_name - Module specifier/URL (for error messages and source maps)
/// @return Global<Module>* or null on error
pub extern fn v8_Module_Compile(
    context: *Context,
    source: *String,
    resource_name: ?*String,
) ?*Module;

/// Get the number of import requests in a module
/// Used to iterate over module's import statements.
///
/// @param module - The compiled module
/// @return Number of imports
pub extern fn v8_Module_GetModuleRequestsLength(module: *Module) c_int;

/// Get the module specifier (import path) at the given index
/// Caller must free the returned string with v8_FreeString.
///
/// @param module - The compiled module
/// @param index - Import index (0 to GetModuleRequestsLength-1)
/// @return Import specifier string (owned by caller) or null
pub extern fn v8_Module_GetModuleRequest(module: *Module, index: c_int) ?[*:0]u8;

/// Free a string allocated by v8_Module_GetModuleRequest
pub extern fn v8_FreeString(str: ?[*:0]u8) void;

/// The "type" import attribute of the module request at `index`, or null.
/// Free a non-null result with v8_FreeString. `status.*` is 0 (no type),
/// 1 (type returned), -1 (the request names an attribute other than "type",
/// which the host must reject) or -2 (index out of range).
pub extern fn v8_Module_GetModuleRequestType(module: *Module, index: c_int, status: *c_int) ?[*:0]u8;

/// Create a JSON module script's record: parse `source` as JSON and wrap the
/// value in a synthetic module whose only export is "default".
/// Returns the module (dispose with v8_Module_Dispose) or null with
/// `out_error.*` set (free with v8_FreeErrorInfo; its `exception` is the
/// SyntaxError JSON.parse threw).
pub extern fn v8_Module_CreateJsonModule(
    context: *Context,
    source: [*]const u8,
    source_len: c_int,
    name: [*]const u8,
    name_len: c_int,
    out_error: *?*V8ErrorInfo,
) ?*Module;
/// ECMA-262 CreateDefaultExportSyntheticModule: a synthetic module whose only
/// export, "default", is `value` once evaluated. Dispose with v8_Module_Dispose.
pub extern fn v8_Module_CreateDefaultExportSyntheticModule(context: *Context, value: *Value, name: [*]const u8, name_len: c_int) ?*Module;

/// Get the module's current status
///
/// @param module - The module to query
/// @return ModuleStatus value
pub extern fn v8_Module_GetStatus(module: *Module) c_int;

/// Evaluate the module (execute top-level code)
/// The module must be instantiated first.
/// Returns the module's completion value, or null on error.
///
/// @param context - V8 context
/// @param module - The instantiated module
/// @return Evaluation result value, or null on error
pub extern fn v8_Module_Evaluate(context: *Context, module: *Module) ?*Value;

/// Get the module's exception (if status is Errored)
/// Only valid when GetStatus returns ModuleStatus.Errored.
///
/// @param module - The errored module
/// @return Exception value, or null if not errored
pub extern fn v8_Module_GetException(module: *Module) ?*Value;

/// Get the module's namespace object (exports)
/// Returns an object with the module's exported bindings.
///
/// @param module - The evaluated module
/// @return Namespace object, or null if not yet evaluated
pub extern fn v8_Module_GetModuleNamespace(module: *Module) ?*Object;

/// Get the module's identity hash (for use as map key)
/// This is a stable identifier for the module instance.
///
/// @param module - The module
/// @return Hash value suitable for use in hash maps
pub extern fn v8_Module_GetIdentityHash(module: *Module) c_int;

/// Dispose a module handle
///
/// @param module - The module to dispose
pub extern fn v8_Module_Dispose(module: *Module) void;

/// Check if a module or any of its dependencies has top-level await
///
/// Per TC39 TLA spec, this returns true if the module graph contains
/// any async module (i.e., module with top-level await).
/// Must be called after module instantiation.
///
/// @param module - Compiled and instantiated module handle
/// @return true if the module or any dependency has TLA
pub extern fn v8_Module_IsGraphAsync(module: *Module) bool;

// ============================================================================
// Dynamic Import (import() expression) Support
// ============================================================================

/// Resolve a dynamic import promise with a module namespace
///
/// Called from Zig when module loading succeeds.
///
/// @param context - V8 Context* from callback
/// @param resolver - V8 PromiseResolver* from callback
/// @param module_namespace - V8 Object* (module namespace from v8_Module_GetModuleNamespace)
pub extern fn v8_DynamicImport_Resolve(
    context: *anyopaque,
    resolver: *anyopaque,
    module_namespace: *Object,
) void;

/// Reject a dynamic import promise with `value` (a Global<Value>* the caller
/// keeps), consuming `context` and `resolver` like Resolve and Reject.
pub extern fn v8_DynamicImport_RejectWithValue(
    context: *anyopaque,
    resolver: *anyopaque,
    value: ?*Value,
) void;

/// Reject a dynamic import promise with an error
///
/// Called from Zig when module loading fails.
///
/// @param context - V8 Context* from callback
/// @param resolver - V8 PromiseResolver* from callback
/// @param error_message - Error message string
/// @param error_message_len - Length of error message
pub extern fn v8_DynamicImport_Reject(
    context: *anyopaque,
    resolver: *anyopaque,
    error_message: [*]const u8,
    error_message_len: c_int,
) void;

/// Let go of a dynamic import's `context` and `resolver` without settling its
/// promise (engine.discardDynamicImport), consuming both like Resolve and
/// Reject. Runs no script and needs no entered context.
pub extern fn v8_DynamicImport_Discard(context: *anyopaque, resolver: *anyopaque) void;

// ShadowRealm support

/// The process's HostCreateShadowRealmContextCallback dispatcher: invoked
/// when JavaScript code executes `new ShadowRealm()` in an isolate that
/// enabled ShadowRealms, with the initiator context (a Global<Context>*,
/// readable during the call). Returns a Global<Context>* to the new
/// ShadowRealm context, or null - the C++ side then throws a TypeError if
/// nothing is pending.
pub const ShadowRealmContextDispatch = *const fn (initiator_context: ?*anyopaque) callconv(.c) ?*anyopaque;

/// Set the process's ShadowRealm dispatcher: once, while the process starts
/// (engine.initializeEngine), before any agent's thread runs.
pub extern fn v8_SetShadowRealmContextDispatcher(dispatch: ShadowRealmContextDispatch) void;

/// Let `isolate` make ShadowRealms, through the process's dispatcher.
pub extern fn v8_Isolate_EnableShadowRealms(isolate: *Isolate) void;

/// Create a Global<Context>* handle from a Context*
///
/// This is used when Zig needs to pass a context back to C++ as a Global handle.
/// The returned handle is tracked and will be cleaned up on isolate disposal.
///
/// @param isolate - V8 Isolate
/// @param context - Local context pointer (from v8_Context_New* functions)
/// @return Global<Context>* that the caller owns, or null on failure
pub extern fn v8_Context_GlobalHandle_New(isolate: *Isolate, context: *Context) ?*anyopaque;

/// Dispose a Global<Context>* handle
///
/// @param handle - Global<Context>* to dispose
pub extern fn v8_Context_GlobalHandle_Dispose(handle: ?*anyopaque) void;

// Exception handling
pub extern fn v8_Exception_TypeError(message: *String) ?*Value;
pub extern fn v8_Exception_RangeError(message: *String) ?*Value;
pub extern fn v8_Exception_SyntaxError(message: *String) ?*Value;
pub extern fn v8_Exception_Error(message: *String) ?*Value;
pub extern fn v8_TryCatch_Exception(context: *Context) ?*Value;

// Cross-realm exception handling
// These functions support throwing exceptions from a specific context/realm.
// Per WebIDL spec, when a method throws TypeError for invalid `this`, the
// TypeError must come from the method's realm (where it was defined), not
// the caller's realm.

/// Get the context in which an object was created (for cross-realm support).
/// Returns null if the object's creation context is unavailable.
pub extern fn v8_Object_GetCreationContext(obj: *Object) ?*Context;

/// Get the context in which an object was created (raw pointer version).
/// Used in callbacks where we have raw Local<Object> pointers, not Global handles.
/// Returns null if the object's creation context is unavailable.
pub extern fn v8_Object_GetCreationContext_Raw(obj_ptr: *const anyopaque) ?*Context;

/// Create TypeError in a specific context (for cross-realm errors).
/// This enters the context before creating the error, ensuring the
/// TypeError constructor comes from the correct realm.
pub extern fn v8_Exception_TypeErrorInContext(context: *Context, message: *String) ?*Value;

/// Create RangeError in a specific context (for cross-realm errors).
pub extern fn v8_Exception_RangeErrorInContext(context: *Context, message: *String) ?*Value;

/// Create SyntaxError in a specific context (for cross-realm errors).
pub extern fn v8_Exception_SyntaxErrorInContext(context: *Context, message: *String) ?*Value;

/// Create Error in a specific context (for cross-realm errors).
pub extern fn v8_Exception_ErrorInContext(context: *Context, message: *String) ?*Value;

/// A `stack` own property on `object` from the current stack, in `context`'s realm
/// (v8::Exception::CaptureStackTrace; Blink V8ThrowDOMException::AttachStackProperty). Both borrowed.
pub extern fn v8_Exception_CaptureStackTrace(context: *Context, object: *Object) bool;

/// Get the creation context of an object's prototype.
/// This walks up the prototype chain to find the context where the method/property
/// was defined, which is needed for cross-realm error handling.
pub extern fn v8_Object_GetPrototypeCreationContext(obj: *Object) ?*Context;

// Special values
pub extern fn v8_Undefined(isolate: *Isolate) ?*Value;
pub extern fn v8_Null(isolate: *Isolate) ?*Value;

// Boolean creation
pub extern fn v8_Boolean_New(isolate: *Isolate, value: bool) ?*Value;

// Value persistence - convert Local to Global
/// Persist a Local value to a Global handle.
/// Takes a Local<Value> internal pointer and creates a tracked Global<Value>*.
/// Use this to safely store/return values that came from Local handles.
pub extern fn v8_Value_Persist(isolate: *Isolate, local_ptr: ?*anyopaque) ?*Value;

// Number creation
pub extern fn v8_Number_New(isolate: *Isolate, value: f64) *Number;
pub extern fn v8_Integer_New(isolate: *Isolate, value: i32) *Number;

// FunctionTemplate (for namespace and interface bindings)
pub extern fn v8_FunctionTemplate_New(isolate: *Isolate, callback: ?FunctionCallback, data: ?*Value) ?*FunctionTemplate;
/// Create FunctionTemplate with Signature (receiver type checking)
/// The signature ensures the callback is only called when 'this' is an instance
/// of the receiver template (or a subclass via inheritance).
pub extern fn v8_FunctionTemplate_NewWithSignature(isolate: *Isolate, callback: ?FunctionCallback, data: ?*Value, receiver: *FunctionTemplate) ?*FunctionTemplate;
pub extern fn v8_FunctionTemplate_GetFunction(function_template: *FunctionTemplate, context: *Context) ?*Function;
pub extern fn v8_FunctionTemplate_Dispose(tpl: *FunctionTemplate) void;
pub extern fn v8_FunctionTemplate_SetClassName(tpl: *FunctionTemplate, name: *String) void;
/// Returns a NEWLY ALLOCATED handle, despite V8's own `InstanceTemplate()`
/// returning a borrowed `Local`. Dispose it with `v8_ObjectTemplate_Dispose`.
pub extern fn v8_FunctionTemplate_InstanceTemplate(tpl: *FunctionTemplate) *ObjectTemplate;

/// Release a handle from `v8_FunctionTemplate_InstanceTemplate`.
pub extern fn v8_ObjectTemplate_Dispose(tpl: *ObjectTemplate) void;
pub extern fn v8_FunctionTemplate_PrototypeTemplate(tpl: *FunctionTemplate) *ObjectTemplate;
/// A new wrapper object for an instance of the interface whose constructor
/// template is `template`, in `context`: its instance template's NewInstance
/// there, whose [[Prototype]] is the realm's interface prototype object (V8
/// instantiates the template's function once per context: the realm's
/// interface object; v8_wrapper.cpp says why). No name, no lookup, no script.
/// One call and one Global, the wrapper's, OWNED (v8_Object_Dispose); null
/// when the instance cannot be made. A realm whose interface objects are
/// built on first read builds this interface's first
/// (template_registry.wrapInstanceAsV8Object).
pub extern fn v8_FunctionTemplate_NewWrapper(template: *FunctionTemplate, context: *Context) ?*Object;

pub extern fn v8_FunctionTemplate_Inherit(tpl: *FunctionTemplate, parent: *FunctionTemplate) void;
pub extern fn v8_FunctionTemplate_SetPrototypeProviderTemplate(self: *FunctionTemplate, provider: *FunctionTemplate) void;
pub extern fn v8_FunctionTemplate_SetLength(tpl: *FunctionTemplate, length: c_int) void;

/// Check if an object is an instance of this FunctionTemplate.
/// Used for [LegacyLenientThis] attribute checking per WebIDL §4.3.10.
pub extern fn v8_FunctionTemplate_HasInstance(tpl: *FunctionTemplate, object: *Object) bool;

/// Mark this function template as having a read-only "prototype" property.
/// This also removes the legacy "arguments" and "caller" properties, making
/// the function behave like a strict mode ES6+ function.
/// Call this for WebIDL interface constructors.
pub extern fn v8_FunctionTemplate_ReadOnlyPrototype(tpl: *FunctionTemplate) void;

/// Remove the "prototype" property from functions created by this template.
/// Use for methods and getters which should not have a prototype property.
/// This also removes "arguments" and "caller".
pub extern fn v8_FunctionTemplate_RemovePrototype(tpl: *FunctionTemplate) void;

/// Set a call handler on a FunctionTemplate.
/// This is required for objects marked as undetectable (like document.all)
/// because V8 requires undetectable objects to be callable.
/// The callback is invoked when instances are called like functions.
pub extern fn v8_FunctionTemplate_SetCallHandler(
    tpl: *FunctionTemplate,
    callback: FunctionCallback,
    data: ?*anyopaque,
) void;

// Function
pub extern fn v8_Function_Dispose(fn_ptr: *Function) void;

/// Set the name of a function
/// This is used to set the .name property on functions for WebIDL compliance
pub extern fn v8_Function_SetName(func: *Function, name: *String) void;

/// Call a JavaScript function from native code
///
/// This enables Zig to invoke JavaScript callbacks, essential for Streams API.
///
/// @param function - The JavaScript function to call
/// @param context - The V8 context in which to execute
/// @param recv - The 'this' value (use v8_Undefined for no 'this')
/// @param argc - Number of arguments
/// @param argv - Array of argument values
/// @return Return value from function, or null if exception occurred
pub extern fn v8_Function_Call(
    function: *Function,
    context: *Context,
    recv: *Value,
    argc: c_int,
    argv: [*]*Value,
) ?*Value;

/// Call a JavaScript function with custom receiver ('this' binding)
///
/// Similar to v8_Function_Call but allows specifying custom 'this' value.
/// Used for calling iterator.next() with iterator as 'this'.
///
/// @param context - The V8 context
/// @param function - The function to call
/// @param receiver - The 'this' value (null = undefined)
/// @param argc - Number of arguments
/// @param argv - Array of argument values
/// @return Return value, or null if exception occurred
pub extern fn v8_Function_CallWithReceiver(
    context: *Context,
    function: *Function,
    receiver: ?*Value,
    argc: c_int,
    argv: ?[*]*Value,
) ?*Value;

// ============================================================================
// Promise API (Phase 2: Runtime Callback Infrastructure)
// ============================================================================

/// Create a new Promise resolver
pub extern fn v8_PromiseResolver_New(context: *Context) ?*PromiseResolver;

/// Get Promise from resolver
pub extern fn v8_PromiseResolver_GetPromise(resolver: *PromiseResolver) ?*Promise;

/// Resolve a Promise with a value
pub extern fn v8_PromiseResolver_Resolve(
    resolver: *PromiseResolver,
    context: *Context,
    value: *Value,
) bool;

/// Reject a Promise with a reason
pub extern fn v8_PromiseResolver_Reject(
    resolver: *PromiseResolver,
    context: *Context,
    reason: *Value,
) bool;

/// Chain a .then() handler to a Promise
pub extern fn v8_Promise_Then(
    promise: *Promise,
    context: *Context,
    on_fulfilled: ?*Function,
    on_rejected: ?*Function,
) ?*Promise;

/// Chain a .catch() handler to a Promise
pub extern fn v8_Promise_Catch(
    promise: *Promise,
    context: *Context,
    on_rejected: *Function,
) ?*Promise;

/// Dispose a Promise
pub extern fn v8_Promise_Dispose(promise: *Promise) void;

/// Get the state of a Promise
/// Returns: 0 = Pending, 1 = Fulfilled, 2 = Rejected
pub extern fn v8_Promise_State(promise: *Promise) c_int;

/// Get the result of a settled Promise (fulfilled value or rejection reason)
/// Returns null if the promise is still pending
pub extern fn v8_Promise_Result(promise: *Promise) ?*Value;

/// Dispose a PromiseResolver
pub extern fn v8_PromiseResolver_Dispose(resolver: *PromiseResolver) void;

/// Create a JavaScript function that resolves a PromiseResolver
///
/// Returns a Function that, when called, will resolve the PromiseResolver
/// with the first argument passed to it. Used for chaining Promises.
pub extern fn v8_PromiseResolver_CreateResolveHandler(
    context: *Context,
    resolver: *PromiseResolver,
) ?*Function;

/// Create a JavaScript function that rejects a PromiseResolver
///
/// Returns a Function that, when called, will reject the PromiseResolver
/// with the first argument passed to it. Used for chaining Promises.
pub extern fn v8_PromiseResolver_CreateRejectHandler(
    context: *Context,
    resolver: *PromiseResolver,
) ?*Function;

// ============================================================================
// Zig Callback Bridge for Promise Handlers
// ============================================================================

/// Callback type for Zig promise fulfillment handler
/// Called when a V8 Promise fulfills
/// Arguments:
///   - context: The context pointer passed when creating the handler
///   - value: The fulfillment value (as a V8 Global<Value>*), or null for undefined
pub const ZigPromiseFulfillCallback = *const fn (context: ?*anyopaque, value: ?*anyopaque) callconv(.c) void;

/// Callback type for Zig promise rejection handler
/// Called when a V8 Promise rejects
/// Arguments:
///   - context: The context pointer passed when creating the handler
///   - reason: The rejection reason (as a V8 Global<Value>*), or null for undefined
pub const ZigPromiseRejectCallback = *const fn (context: ?*anyopaque, reason: ?*anyopaque) callconv(.c) void;

/// Create a V8 Function that invokes a Zig fulfill callback when called
///
/// When the returned function is called (e.g., from Promise.then()), it will:
/// 1. Extract the first argument (or undefined)
/// 2. Call the Zig fulfill_callback with the context and argument
///
/// @param context - V8 Context
/// @param fulfill_callback - Zig function to call on fulfillment
/// @param fulfill_context - Context pointer to pass to Zig callback
/// @return Global<Function>* that invokes the Zig callback, or null on failure
pub extern fn v8_CreateZigFulfillHandler(
    context: *Context,
    fulfill_callback: ZigPromiseFulfillCallback,
    fulfill_context: ?*anyopaque,
) ?*Function;

/// Create a V8 Function that invokes a Zig reject callback when called
///
/// When the returned function is called (e.g., from Promise.catch()), it will:
/// 1. Extract the first argument (rejection reason, or undefined)
/// 2. Call the Zig reject_callback with the context and reason
///
/// @param context - V8 Context
/// @param reject_callback - Zig function to call on rejection
/// @param reject_context - Context pointer to pass to Zig callback
/// @return Global<Function>* that invokes the Zig callback, or null on failure
pub extern fn v8_CreateZigRejectHandler(
    context: *Context,
    reject_callback: ZigPromiseRejectCallback,
    reject_context: ?*anyopaque,
) ?*Function;

/// Dispose a Zig callback handler function
///
/// Frees the V8 Global<Function> and associated callback data.
/// Must be called when the handler is no longer needed.
pub extern fn v8_DisposeZigCallbackHandler(handler: *Function) void;

// ============================================================================
// ArrayBuffer API (Phase 4: Runtime Infrastructure)
// ============================================================================

/// Create a new ArrayBuffer
///
/// Allocates a V8 ArrayBuffer with the specified byte length.
/// Caller must call v8_ArrayBuffer_Dispose when done.
///
/// @param isolate - The V8 isolate
/// @param byte_length - Size of the buffer in bytes
/// @return New ArrayBuffer, or null if allocation failed
pub extern fn v8_ArrayBuffer_New(isolate: *Isolate, byte_length: usize) ?*ArrayBuffer;

/// Get ArrayBuffer backing store pointer
///
/// Returns a pointer to the raw memory backing the ArrayBuffer.
/// Valid only while the ArrayBuffer is not detached.
///
/// @param buffer - The ArrayBuffer
/// @return Pointer to backing store, or null if detached
pub extern fn v8_ArrayBuffer_Data(buffer: *ArrayBuffer) ?*anyopaque;

/// Get ArrayBuffer byte length
///
/// @param buffer - The ArrayBuffer
/// @return Size of the buffer in bytes
pub extern fn v8_ArrayBuffer_ByteLength(buffer: *ArrayBuffer) usize;

/// Check if ArrayBuffer is detached
///
/// A detached ArrayBuffer has had its backing store transferred away
/// and can no longer be used.
///
/// @param buffer - The ArrayBuffer
/// @return true if detached, false otherwise
pub extern fn v8_ArrayBuffer_IsDetached(buffer: *ArrayBuffer) bool;

/// Detach an ArrayBuffer
///
/// Transfers ownership of the backing store, making the ArrayBuffer unusable.
/// Used for transferable ArrayBuffers in postMessage and structured clone.
///
/// @param buffer - The ArrayBuffer to detach
pub extern fn v8_ArrayBuffer_Detach(buffer: *ArrayBuffer) void;

/// Dispose ArrayBuffer
///
/// Releases the V8 ArrayBuffer handle.
/// Must be called to avoid memory leaks.
///
/// @param buffer - The ArrayBuffer to dispose
pub extern fn v8_ArrayBuffer_Dispose(buffer: *ArrayBuffer) void;

// ============================================================================
// TypedArray API (Phase 4: ArrayBufferView Introspection)
// ============================================================================

/// TypedArray - Base type for all typed arrays
pub const TypedArray = opaque {};

/// Check if a Value is a Uint8Array
pub extern fn v8_Value_IsUint8Array(value: *Value) bool;

/// Check if a Value is an Int8Array
pub extern fn v8_Value_IsInt8Array(value: *Value) bool;

/// Check if a Value is a Uint16Array
pub extern fn v8_Value_IsUint16Array(value: *Value) bool;

/// Check if a Value is an Int16Array
pub extern fn v8_Value_IsInt16Array(value: *Value) bool;

/// Check if a Value is a Uint32Array
pub extern fn v8_Value_IsUint32Array(value: *Value) bool;

/// Check if a Value is an Int32Array
pub extern fn v8_Value_IsInt32Array(value: *Value) bool;

/// Check if a Value is a Float16Array
pub extern fn v8_Value_IsFloat16Array(value: *Value) bool;

/// Check if a Value is a Float32Array
pub extern fn v8_Value_IsFloat32Array(value: *Value) bool;

/// Check if a Value is a Float64Array
pub extern fn v8_Value_IsFloat64Array(value: *Value) bool;

/// Check if a Value is a Uint8ClampedArray
pub extern fn v8_Value_IsUint8ClampedArray(value: *Value) bool;

/// Check if a Value is a BigInt64Array
pub extern fn v8_Value_IsBigInt64Array(value: *Value) bool;

/// Check if a Value is a BigUint64Array
pub extern fn v8_Value_IsBigUint64Array(value: *Value) bool;

/// Check if a Value is any TypedArray
pub extern fn v8_Value_IsTypedArray(value: *Value) bool;

/// Check if a Value is a DataView
pub extern fn v8_Value_IsDataView(value: *Value) bool;

/// Get the underlying ArrayBuffer from a TypedArray
///
/// Returns a new Global<ArrayBuffer>* that must be disposed with v8_ArrayBuffer_Dispose.
///
/// @param typed_array - The TypedArray Value
/// @return ArrayBuffer handle, or null if not a TypedArray
pub extern fn v8_TypedArray_Buffer(typed_array: *Value) ?*ArrayBuffer;

/// Get the byte length of a TypedArray view
///
/// @param typed_array - The TypedArray Value
/// @return Byte length of the view, or 0 if invalid/detached
pub extern fn v8_TypedArray_ByteLength(typed_array: *Value) usize;

/// Get the byte offset of a TypedArray view
///
/// Returns the offset from the start of the underlying ArrayBuffer.
///
/// @param typed_array - The TypedArray Value
/// @return Byte offset, or 0 if invalid
pub extern fn v8_TypedArray_ByteOffset(typed_array: *Value) usize;

/// Get the element count of a TypedArray
///
/// Returns the number of elements (not bytes).
/// ByteLength = Length * ElementSize.
///
/// @param typed_array - The TypedArray Value
/// @return Element count, or 0 if invalid
pub extern fn v8_TypedArray_Length(typed_array: *Value) usize;

// ============================================================================
// TypedArray Construction
// ============================================================================

/// Create a Uint8Array view over an ArrayBuffer
///
/// @param isolate - V8 isolate
/// @param buffer - The ArrayBuffer to view
/// @param byte_offset - Offset into the buffer
/// @param length - Number of elements (bytes for Uint8Array)
/// @return Global handle to new Uint8Array, or null on error
pub extern fn v8_Uint8Array_New(isolate: *Isolate, buffer: *ArrayBuffer, byte_offset: usize, length: usize) ?*Value;

/// Create an Int8Array view over an ArrayBuffer
pub extern fn v8_Int8Array_New(isolate: *Isolate, buffer: *ArrayBuffer, byte_offset: usize, length: usize) ?*Value;

/// Create a Uint8ClampedArray view over an ArrayBuffer
pub extern fn v8_Uint8ClampedArray_New(isolate: *Isolate, buffer: *ArrayBuffer, byte_offset: usize, length: usize) ?*Value;

/// Create a Uint16Array view over an ArrayBuffer
pub extern fn v8_Uint16Array_New(isolate: *Isolate, buffer: *ArrayBuffer, byte_offset: usize, length: usize) ?*Value;

/// Create an Int16Array view over an ArrayBuffer
pub extern fn v8_Int16Array_New(isolate: *Isolate, buffer: *ArrayBuffer, byte_offset: usize, length: usize) ?*Value;

/// Create a Uint32Array view over an ArrayBuffer
pub extern fn v8_Uint32Array_New(isolate: *Isolate, buffer: *ArrayBuffer, byte_offset: usize, length: usize) ?*Value;

/// Create an Int32Array view over an ArrayBuffer
pub extern fn v8_Int32Array_New(isolate: *Isolate, buffer: *ArrayBuffer, byte_offset: usize, length: usize) ?*Value;

/// Create a Float32Array view over an ArrayBuffer
pub extern fn v8_Float32Array_New(isolate: *Isolate, buffer: *ArrayBuffer, byte_offset: usize, length: usize) ?*Value;

/// Create a Float64Array view over an ArrayBuffer
pub extern fn v8_Float64Array_New(isolate: *Isolate, buffer: *ArrayBuffer, byte_offset: usize, length: usize) ?*Value;

/// Create a BigInt64Array view over an ArrayBuffer
pub extern fn v8_BigInt64Array_New(isolate: *Isolate, buffer: *ArrayBuffer, byte_offset: usize, length: usize) ?*Value;

/// Create a BigUint64Array view over an ArrayBuffer
pub extern fn v8_BigUint64Array_New(isolate: *Isolate, buffer: *ArrayBuffer, byte_offset: usize, length: usize) ?*Value;

/// Create a DataView over an ArrayBuffer
pub extern fn v8_DataView_New(isolate: *Isolate, buffer: *ArrayBuffer, byte_offset: usize, byte_length: usize) ?*Value;

// ============================================================================
// Microtask Functions (Event Loop Integration)
// ============================================================================

/// Microtasks policy for isolate
pub const MicrotasksPolicy = enum(c_int) {
    /// Microtasks must be explicitly run via PerformMicrotaskCheckpoint
    Explicit = 0,
    /// Microtasks run automatically at the end of each MicrotasksScope
    Scoped = 1,
    /// Microtasks run automatically (deprecated, use Scoped)
    Auto = 2,
};

/// Enqueue a microtask callback
///
/// The callback will be invoked with the provided data pointer.
/// Caller is responsible for managing the lifetime of data.
///
/// Callback signature: void (*callback)(void* data)
pub extern fn v8_Isolate_EnqueueMicrotask(
    isolate: *Isolate,
    callback: ?*const anyopaque, // Function pointer passed as opaque
    data: ?*anyopaque,
) void;

/// Perform a microtask checkpoint
///
/// Runs all pending microtasks to completion.
pub extern fn v8_Isolate_PerformMicrotaskCheckpoint(isolate: *Isolate) void;

/// [window_agent_microtask_queues] One similar-origin window agent's
/// microtask queue, as the adapter holds it (v8_wrapper.cpp
/// WindowAgentQueueHolder: a cppgc::Persistent, made and deleted on the
/// isolate's thread, deleted before the isolate is disposed).
pub const WindowAgentQueueHolder = opaque {};
pub extern fn v8_WindowAgentQueue_New(isolate: *Isolate) ?*WindowAgentQueueHolder;
/// The queue the holder keeps, BORROWED while the holder lives.
pub extern fn v8_WindowAgentQueue_Get(holder: *WindowAgentQueueHolder) ?*MicrotaskQueue;
pub extern fn v8_WindowAgentQueue_Delete(holder: *WindowAgentQueueHolder) void;
/// MicrotaskQueue::PerformCheckpoint, for any of the isolate's queues.
pub extern fn v8_MicrotaskQueue_PerformCheckpoint(isolate: *Isolate, queue: *MicrotaskQueue) void;
pub extern fn v8_MicrotaskQueue_IsRunningMicrotasks(queue: *MicrotaskQueue) bool;
pub extern fn v8_MicrotaskQueue_EnqueueMicrotask(isolate: *Isolate, queue: *MicrotaskQueue, callback: *const fn (?*anyopaque) callconv(.c) void, data: ?*anyopaque) void;
pub extern fn v8_MicrotaskQueue_AddMicrotasksCompletedCallback(queue: *MicrotaskQueue, callback: *const fn (*Isolate, ?*anyopaque) callconv(.c) void, data: ?*anyopaque) void;
pub extern fn v8_MicrotaskQueue_RemoveMicrotasksCompletedCallback(queue: *MicrotaskQueue, callback: *const fn (*Isolate, ?*anyopaque) callconv(.c) void, data: ?*anyopaque) void;
/// The current context's queue; null with no context current, or one whose
/// global was detached.
pub extern fn v8_Isolate_CurrentContextMicrotaskQueue(isolate: *Isolate) ?*MicrotaskQueue;
/// Whether a checkpoint of any of the isolate's queues runs now - the
/// default's or a window agent's (the isolate's record lists them).
pub extern fn v8_Isolate_AnyMicrotaskQueueRunning(isolate: *Isolate) bool;
/// The host's checkpoint gate in one call: no adapter suppression scope
/// (NativeStepScope, v8_RunWithMicrotasksSuppressed, the callback call
/// helpers) is open, and no queue of the isolate runs a checkpoint.
pub extern fn v8_Isolate_HostCheckpointAllowed(isolate: *Isolate) bool;

/// Run one foreground task V8 has posted to the platform for `isolate`, if
/// one is due. Returns whether a task ran. Never blocks; call with `isolate`
/// entered.
/// OWNED sink on success only. All callbacks are thread-safe.
pub extern fn v8_Isolate_AttachForegroundTaskSink(isolate: *Isolate, sink: *anyopaque, wake: *const fn (?*anyopaque) callconv(.c) void, release: *const fn (?*anyopaque) callconv(.c) void) bool;
pub extern fn v8_Isolate_CloseForegroundTasks(isolate: *Isolate) void;
pub extern fn v8_Isolate_NextForegroundTaskDelay(isolate: *Isolate, nanoseconds: *u64) bool;
/// Test-only shared_ptr<TaskRunner>, safe to post after the isolate is gone.
pub const TestTaskRunner = opaque {};
pub extern fn v8_test_ForegroundTaskRunner(isolate: *Isolate) ?*TestTaskRunner;
pub extern fn v8_test_TaskRunner_Release(runner: *TestTaskRunner) void;
pub extern fn v8_test_TaskRunner_Post(runner: *TestTaskRunner, run: *const fn (?*anyopaque) callconv(.c) void, drop: *const fn (?*anyopaque) callconv(.c) void, data: ?*anyopaque, delay_seconds: f64) void;

/// One platform task V8 posted for `isolate`, if one is due, then one slice
/// of the agent's queued finalizers (at most 5 ms): whether either ran.
pub extern fn v8_Platform_PumpMessageLoop(isolate: *Isolate) bool;
/// One platform task alone: what a collection it finished queued waits for
/// the slice the caller runs after its tasks
/// (`v8_Isolate_RunFinalizerSliceBetweenTasks`). Whether a task ran.
pub extern fn v8_Platform_RunPlatformTask(isolate: *Isolate) bool;
/// Whether V8 has background work for `isolate` that will post a foreground
/// task when it ends (d8's CompleteMessageLoop waits on it).
pub extern fn v8_Isolate_HasPendingBackgroundTasks(isolate: *Isolate) bool;

/// Whether `Atomics.wait()` may block on `isolate` - HTML's [[CanBlock]] for
/// the agent it hosts. V8's default is true.
pub extern fn v8_Isolate_SetAllowAtomicsWait(isolate: *Isolate, allow: bool) void;

/// Write a heap snapshot of `isolate` to `path` as DevTools JSON. Diagnosis
/// only: it walks the whole heap.
pub extern fn v8_Debug_WriteHeapSnapshot(isolate: *Isolate, path: [*:0]const u8) bool;

/// Set the microtasks policy for the isolate
pub extern fn v8_Isolate_SetMicrotasksPolicy(isolate: *Isolate, policy: c_int) void;

// ============================================================================
// Promise Rejection Tracking
// ============================================================================

/// Promise reject event types (from V8 PromiseRejectEvent enum)
pub const PromiseRejectEvent = enum(c_int) {
    /// Promise rejected, no handler attached
    kPromiseRejectWithNoHandler = 0,
    /// Handler added to previously-rejected promise (rejectionhandled event)
    kPromiseHandlerAddedAfterReject = 1,
    /// Promise rejected after already resolved (usually ignored)
    kPromiseRejectAfterResolved = 2,
    /// Promise resolved after already resolved (usually ignored)
    kPromiseResolveAfterResolved = 3,
};

/// promise.[[PromiseIsHandled]]. False for a non-promise. Takes a Global.
pub extern fn v8_Promise_HasHandler(promise: ?*Value) bool;

/// Call `callback(isolate, data)` after every microtask checkpoint on the
/// isolate's default queue, automatic and explicit alike.
pub extern fn v8_Isolate_AddMicrotasksCompletedCallback(
    isolate: *Isolate,
    callback: *const fn (*Isolate, ?*anyopaque) callconv(.c) void,
    data: ?*anyopaque,
) void;

pub extern fn v8_Isolate_RemoveMicrotasksCompletedCallback(
    isolate: *Isolate,
    callback: *const fn (*Isolate, ?*anyopaque) callconv(.c) void,
    data: ?*anyopaque,
) void;

// ============================================================================
// External - Wrap C pointers for storage in V8
// ============================================================================

/// Create a new External value that wraps a C pointer
///
/// External values allow you to store arbitrary C pointers in V8 objects.
/// This is commonly used for callback user data.
///
/// Arguments:
///   isolate: The V8 isolate
///   value: Pointer to wrap (can be any C pointer)
///
/// Returns: External value, or null on failure
pub extern fn v8_External_New(isolate: *Isolate, value: ?*anyopaque) ?*External;

/// Extract the wrapped pointer from an External value
///
/// Arguments:
///   external: The External value
///
/// Returns: The wrapped pointer
pub extern fn v8_External_Value(external: *External) ?*anyopaque;

/// Dispose of an External value
pub extern fn v8_External_Dispose(external: *External) void;

// ============================================================================
// Weak Callbacks / Finalizers
// ============================================================================

/// Weak callback type for finalizers
///
/// Called when a V8 object is garbage collected. Used to clean up associated
/// native resources (like CallbackUserData).
///
/// Parameters:
///   data: User data pointer passed to SetWeak
///   length_in_bytes: Size estimate (unused in our case)
pub const WeakCallbackFn = *const fn (data: ?*anyopaque, length_in_bytes: usize) callconv(.c) void;

/// Make a Global handle weak with a FIRST-PASS callback.
///
/// When the V8 object is garbage collected, `callback(data)` runs inside the
/// collection - V8's first pass, after the handle is Reset - where no V8 API
/// may be called ("No v8 other api calls may be called in the first
/// callback", v8-weak-callback-info.h): other handles of the same collection
/// may still hold the 0xCA11 zap value. Bookkeeping only. Anything that
/// touches the engine - an instance's teardown above all - is a finalizer:
/// `v8_Global_SetWeakFinalizer`.
///
/// Note: The handle can be any Global<T>* since they're all opaque pointers
pub extern fn v8_Global_SetWeak(
    handle: *anyopaque,
    data: ?*anyopaque,
    callback: WeakCallbackFn,
) void;

/// Make a Global handle weak with a finalizer that runs after the collection.
///
/// `unlink(data)` (optional) runs in V8's first pass, under the same rule as
/// v8_Global_SetWeak's callback - no V8 API - so that nothing can reach what
/// is being finalized: the wrapper cache drops its entry there. `finalize(data)`
/// NEVER runs inside the collector, V8's second pass included: both passes run
/// under DisallowJSObjectModification on V8 15.7 (a write to a JS object there
/// is a fatal CHECK). The first pass queues the finalizer on its agent, which
/// runs it at the agent's next safe point - `v8_Platform_PumpMessageLoop`,
/// after the task it ran and before the event loop's microtask checkpoint;
/// `v8_Isolate_RequestGarbageCollection` /
/// `v8_Isolate_MemoryPressureNotification`, before a forced collection
/// returns; or, inside a task, a binding's return into script at
/// DOM-algorithm depth zero (`v8_Isolate_RunQueuedFinalizers`) - where it
/// may do any engine work, in the order V8's first pass found the objects
/// dead. Disposing the handle before then cancels `finalize`; an agent's end
/// runs what is queued in its last forced collections, and v8_Isolate_Dispose
/// drops the rest uncalled (v8_wrapper.cpp `runQueuedFinalizers`, "Why the
/// first pass queues").
pub extern fn v8_Global_SetWeakFinalizer(
    handle: *anyopaque,
    data: ?*anyopaque,
    unlink: ?WeakCallbackFn,
    finalize: WeakCallbackFn,
) void;

/// Whether this thread is inside V8's first-pass weak callbacks - for tests
/// that a finalizer runs after the collection, never inside it.
pub extern fn v8_Debug_InFirstPassWeakCallback() bool;

/// The bytes `isolate`'s heap has committed to the space V8 names `name`
/// ("new_space", "old_space", ...: Isolate::GetHeapSpaceStatistics'
/// space_size), 0 for no such space. Counters only. For tests of the heap's
/// configuration (the young generation's ceiling).
pub extern fn v8_Debug_HeapSpaceCommittedBytes(isolate: *Isolate, name: [*:0]const u8) usize;

/// Finalizers a collection's first pass has queued on `isolate`'s agent and
/// its safe point has not run yet, not counting cancelled ones (tests).
pub extern fn v8_Debug_QueuedFinalizers(isolate: *Isolate) usize;

/// What a slice of an agent's queued finalizers may take (v8_wrapper.cpp
/// "The finalizers' slices", lane finpace1). The defaults are the
/// adapter's: a binding's return into script runs at most `in_script_ns`,
/// then none until `gap_ns` has passed (the queue skips `skip_exits` binding
/// exits between two looks at the clock); a pump between tasks runs at most
/// `task_ns`. `max_records` (tests only; 0: none) ends a slice after that
/// many records whatever the time.
pub const FinalizerSlicing = extern struct {
    in_script_ns: i64 = 500 * std.time.ns_per_us,
    gap_ns: i64 = 250 * std.time.ns_per_us,
    task_ns: i64 = 5 * std.time.ns_per_ms,
    max_records: u32 = 0,
    skip_exits: u32 = 32,
};

/// Set `isolate`'s slicing (tests only: a slice of a known size; the
/// defaults again with `.{}`). On the isolate's thread.
pub extern fn v8_test_SetFinalizerSlicing(isolate: *Isolate, slicing: *const FinalizerSlicing) void;

/// How `isolate`'s queued finalizers have run, in slices (tests,
/// diagnostics; v8_wrapper.cpp CraneFinalizerSliceStats mirrors it).
pub const FinalizerSliceStats = extern struct {
    /// Slices a binding's return into script ran (at depth zero, or the
    /// fresh ones inside a callback), and the longest, in ns.
    in_script_slices: u64,
    longest_in_script_ns: u64,
    /// Slices a pump between tasks ran, and the longest.
    task_slices: u64,
    longest_task_ns: u64,
    /// Drains that ran every finalizer: a requested collection, a critical
    /// memory-pressure signal.
    full_drains: u64,
    /// Safe points that ran every record an earlier collection had queued
    /// (the bound), and the most records one of them ran.
    forced_finishes: u64,
    forced_records_max: u64,
    /// The most records an earlier collection queued that a slice left
    /// waiting where it could have run them: 0 while the bound holds.
    older_left_max: u64,
    /// Records the latest collection that queued any queued and that wait
    /// now, and records of earlier collections that wait now.
    latest_batch: u64,
    older_waiting: u64,
    /// Finalizers that ran at a binding's return into a callback's script
    /// because the agent had passed a depth-zero safe point since their
    /// collection (v8_wrapper.cpp `IsolateData::cleared_epoch`; lane
    /// finpile1).
    cleared_in_callback: u64,
};

comptime {
    std.debug.assert(@sizeOf(FinalizerSliceStats) == 11 * @sizeOf(u64));
}

/// `isolate`'s FinalizerSliceStats now; all 0 for an isolate with no record.
pub extern fn v8_Debug_FinalizerSlices(isolate: *Isolate, out: *FinalizerSliceStats) void;

/// Whether what a full collection's end of marking predicted dead may be
/// settled now: no finalizer that collection, or one before it, queued
/// still waits - a dead holder's reference goes with its finalizer. False
/// owes the settle: the drain that runs the last of them owes the node
/// wrappers' drain again, whose end asks again (external_memory.zig
/// `releasesDone`). On the isolate's thread.
pub extern fn v8_Isolate_PredictionSettleOpen(isolate: *Isolate) bool;

/// Where `isolate`'s collections say that finalizers wait: `word`, a byte
/// of the agent's - what its deferred teardown queue owes
/// (runtime.gc.DeferredTeardown.owedWord) - that stays valid until this is
/// called again, and two bits of it: `mask`, "finalizers wait", and
/// `fresh_mask`, "some have not been looked at by a callback's exit". The
/// first pass stores the bits and calls nothing; a drain that leaves none waiting
/// clears them. Null withdraws it: the agent's end, before its queue can go.
/// On the isolate's thread.
pub extern fn v8_Isolate_SetFinalizersOwed(isolate: *Isolate, word: ?*u8, mask: u8, fresh_mask: u8, batch_mask: u8) void;

/// The stamp of the object a queued finalizer is for, asked by
/// `v8_Isolate_RunFreshFinalizers` of each one it looks at: `finalize` and
/// `data` as the finalizer was armed. 0: never fresh.
pub const FreshStampFn = *const fn (finalize: WeakCallbackFn, data: ?*anyopaque) callconv(.c) u32;

/// The agent's safe point INSIDE A CALLBACK: a binding returned into the
/// script of the innermost callback invocation on the stack
/// (finalizer_safe_point.zig). Of the finalizers no callback's exit has
/// looked at yet, and those that waited for an outer callback: one stamped
/// (`stamp_of`) at or after `innermost` runs now; one stamped at or after
/// `outermost` waits where it is; every other joins those that wait for
/// depth zero - for one slice, oldest first: what it had no time for stays
/// owed a look. `waiting` gets the newest stamp left waiting (0: none), and
/// `skip` the binding exits the queue may let pass before it asks again (a
/// slice ran out of time, or its pacing gap runs). False when nothing was
/// looked at because this is no place to run a finalizer (as
/// `v8_Isolate_RunQueuedFinalizerSlice`) or the pacing gap runs. On the
/// isolate's thread, the isolate entered.
pub extern fn v8_Isolate_RunFreshFinalizers(isolate: *Isolate, innermost: u32, outermost: u32, stamp_of: FreshStampFn, waiting: *u32, skip: *u32) bool;

/// The agent's safe point for queued finalizers INSIDE a task: a binding
/// returned into script at DOM-algorithm depth zero and the agent's queue
/// owes finalizers (finalizer_safe_point.zig). Runs a SLICE of them
/// (v8_wrapper.cpp "The finalizers' slices": at most 500 us, then none for
/// the pacing gap, unless a collection queued more). False when some still
/// wait: the slice ran out of time, its pacing gap runs (`skip`: the
/// binding exits the queue may let pass before it asks again), a finalizer
/// is already on the stack (no drain runs beneath itself), or the returning
/// binding left an exception pending, which a finalizer's engine work would
/// clear. On the isolate's thread, the isolate entered.
pub extern fn v8_Isolate_RunQueuedFinalizerSlice(isolate: *Isolate, skip: *u32) bool;

/// Tests: the depth-zero safe point as it was before the slices - EVERY
/// queued finalizer runs, under the same two rules. False when they still
/// wait.
pub extern fn v8_Isolate_RunQueuedFinalizers(isolate: *Isolate) bool;

/// The agent's queue owes a WHOLE drain (DeferredTeardown.Owed.whole: a
/// collection asked for inside a DOM algorithm found these dead) and a
/// binding returned into script at DOM-algorithm depth zero: the depth-zero
/// safe point (every record queued so far is cleared, as at
/// `v8_Isolate_RunQueuedFinalizerSlice`), then EVERY queued finalizer and the
/// node wrappers' releases - no slice, no pacing - under the slice's two
/// rules: not beneath a running finalizer, not with the returning binding's
/// exception pending. False when they still wait. On the isolate's thread,
/// the isolate entered.
pub extern fn v8_Isolate_RunEveryQueuedFinalizer(isolate: *Isolate) bool;

/// A slice of the agent's queued finalizers between tasks: at most 5 ms
/// (Chrome's IncrementalSweepTask). Whether it made progress. The event
/// loop's pump calls it after the platform tasks of its turn
/// (event_loop.zig pumpPlatformTasks). On the isolate's thread, the isolate
/// entered.
pub extern fn v8_Isolate_RunFinalizerSliceBetweenTasks(isolate: *Isolate) bool;

/// One platform task WITHOUT the agent's safe point: what a collection it
/// finished queued stays queued. For tests of the finalizer queue only; the engine
/// pumps with `v8_Platform_PumpMessageLoop`.
pub extern fn v8_Debug_PumpMessageLoopHoldingFinalizers(isolate: *Isolate) bool;

/// A full collection WITHOUT the agent's safe point after it - V8's own
/// collection of last resort (Heap::CollectAllAvailableGarbage), whose second
/// pass runs before it returns: what it found dead stays queued. For tests of
/// the finalizer queue only; the engine collects with
/// `v8_Isolate_RequestGarbageCollection`.
pub extern fn v8_Debug_CollectHoldingFinalizers(isolate: *Isolate) void;

// ---- Node wrappers on the agent's C++ heap (the wrapper redesign's P4;
// node_wrappers.zig, v8_wrapper.cpp "Node wrappers on the agent's C++ heap") ----

/// The isolate's node wrapper registry (node_wrappers.Registry), or null
/// before its first node wrap and for an isolate v8_wrapper.cpp did not make.
pub extern fn v8_Isolate_NodeWrappers(isolate: *Isolate) ?*anyopaque;

/// The isolate's record takes `registry` over, and its node anchors'
/// registry is made on its C++ heap: `collected` is told the slot of each
/// node wrapper whose anchor a collection found dead (in its atomic pause:
/// it writes the slot empty and records the release), `drain` releases what
/// was recorded (after the collection), `end` is the registry's end at the
/// start of v8_Isolate_Dispose, `instance_of` the instance of the node whose
/// slot it is given (a node wrapper's unwrap). False for an isolate with no
/// record or no C++ heap.
pub extern fn v8_Isolate_SetNodeWrappers(
    isolate: *Isolate,
    registry: *anyopaque,
    collected: *const fn (registry: ?*anyopaque, slot: ?*anyopaque) callconv(.c) void,
    drain: *const fn (registry: ?*anyopaque) callconv(.c) void,
    end: *const fn (registry: ?*anyopaque) callconv(.c) void,
    instance_of: *const fn (slot: ?*anyopaque) callconv(.c) ?*anyopaque,
) bool;

/// Whether `box`'s object is an API object a node's anchor can be Wrapped
/// onto (the binding's wrappers always are).
pub extern fn v8_NodeWrapper_Wrappable(isolate: *Isolate, box: *Object) bool;

/// The node wrap's steps 3-6 (design 4.2): an anchor for the empty node slot
/// `slot`, the wrapper `box` holds (no internal field) Wrapped with it, the
/// slot made a TracedReference to it - `droppable`: one V8 may reclaim in a
/// young-generation collection while the wrapper is an unmodified API object
/// nothing reaches; else a root there - the anchor registered. `box` stays
/// the caller's: it holds the wrapper strongly until the caller disposes it.
pub extern fn v8_NodeWrapper_Attach(isolate: *Isolate, box: *Object, slot: *anyopaque, droppable: bool) void;
/// The non-empty traced reference `slot` - a node's slot, or a wrapper cache
/// record's word - is made again as a default TracedReference (`keep`): young-
/// generation collections keep its wrapper from here
/// (engine.keepWrapperInYoungCollections); or, `keep` false, as a droppable
/// one again. On the isolate's thread, outside a collection.
pub extern fn v8_NodeWrapper_KeepInYoungCollections(isolate: *Isolate, slot: *anyopaque, keep: bool) void;

/// A traced root for a kept node's wrapper (a cppgc::Persistent on its
/// anchor), OWNED until v8_NodeWrapper_Unroot; null for an empty slot.
pub extern fn v8_NodeWrapper_Root(isolate: *Isolate, slot: *anyopaque) ?*anyopaque;

/// The root v8_NodeWrapper_Root made goes.
pub extern fn v8_NodeWrapper_Unroot(root: *anyopaque) void;

/// End the slot's wrapper outside a collection: its anchor lets go of the
/// slot (the wrapper reaches no node from here) and the slot is Reset, empty.
pub extern fn v8_NodeWrapper_End(isolate: ?*Isolate, slot: *anyopaque) void;

/// The agent's end: every live anchor lets go of its slot, which is Reset,
/// and `ended` is told each slot.
pub extern fn v8_NodeWrappers_EndAll(
    isolate: *Isolate,
    registry: *anyopaque,
    ended: *const fn (registry: ?*anyopaque, slot: ?*anyopaque) callconv(.c) void,
) void;

/// tests/v8/node_anchor_test.zig: what v8_test_NodeWrapper_Probe saw of the
/// wrapper in a node slot; mirrors v8_wrapper.cpp's CraneNodeWrapperProbe.
pub const NodeWrapperProbe = extern struct {
    has_wrapper: bool,
    api_wrapper: bool,
    internal_fields: i32,
    anchor: ?*anyopaque,
    anchor_slot: ?*anyopaque,
    registered_anchors: u64,
    anchor_capacity: u64,
};
pub extern fn v8_test_NodeWrapper_Probe(isolate: *Isolate, slot: *anyopaque, out: *NodeWrapperProbe) void;

/// tests/v8: `callback(data)` at the end of every full collection of
/// `isolate`, until v8_test_FullGCEpilogueProbe_Delete.
pub const FullGCEpilogueProbe = opaque {};
pub extern fn v8_test_FullGCEpilogueProbe_New(isolate: *Isolate, callback: *const fn (?*anyopaque) callconv(.c) void, data: ?*anyopaque) *FullGCEpilogueProbe;
pub extern fn v8_test_FullGCEpilogueProbe_Delete(probe: *FullGCEpilogueProbe) void;

/// tests/v8: a full collection with no conservative stack scan and no safe
/// point at its end (what it collected waits for the agent's next one).
pub extern fn v8_test_Isolate_CollectWithoutDrain(isolate: *Isolate) void;

/// tests/v8: a full collection WITH the conservative scan of the stack (a
/// frame's word that holds an anchor's address keeps the anchor) and no safe
/// point at its end.
pub extern fn v8_test_Isolate_CollectScanningStack(isolate: *Isolate) void;

/// tests/v8/wrap1_platform_anchor_test.zig: a weak look at the platform
/// anchor of the wrapper `handle` holds (a wrapper cache's borrowed handle);
/// null for an object with none. OWNED: v8_test_PlatformAnchorWatch_Delete.
pub const PlatformAnchorWatch = opaque {};
pub extern fn v8_test_PlatformAnchorWatch_New(isolate: *Isolate, handle: *Object) ?*PlatformAnchorWatch;
/// The anchor's address, or 0 once a collection took it.
pub extern fn v8_test_PlatformAnchorWatch_Address(watch: *PlatformAnchorWatch) usize;
/// -1: a collection took the anchor; 0: it names nothing (severed); 1: an
/// instance; 2: a wrapper cache's record.
pub extern fn v8_test_PlatformAnchorWatch_Names(watch: *PlatformAnchorWatch) c_int;
pub extern fn v8_test_PlatformAnchorWatch_Delete(watch: *PlatformAnchorWatch) void;

/// tests/v8: the node wrappers V8 dropped in `isolate`'s young-generation
/// collections so far (the EmbedderRootsHandler's ResetRoot, design 4.11).
pub extern fn v8_test_NodeWrappers_Dropped(isolate: *Isolate) u64;

/// tests/v8: how many times V8 called `isolate`'s roots handler's
/// TryResetRoot - from any thread - so far. It answers false and touches no
/// node (v8_wrapper.cpp NodeWrapperRootsHandler); the linked V8 never calls it.
pub extern fn v8_test_NodeWrappers_TryResetRootCalls(isolate: *Isolate) u64;

/// tests/v8: at least `n` young-generation collections of `isolate`
/// (entered), by filling its young generation with unreachable arrays.
pub extern fn v8_test_Isolate_MinorGC(isolate: *Isolate, n: u32) void;
/// tests/v8/wr8_anchor_free_test.zig: a full collection V8 does not force
/// (critical memory pressure), after which the C++ heap sweeps lazily; whether
/// the C++ heap is still collecting when it returns.
pub extern fn v8_test_Isolate_CollectUnforced(isolate: *Isolate) bool;
/// tests/v8/wr8_anchor_free_test.zig: the bytes of the objects alive on the
/// isolate's C++ heap, object by object (cppgc's detailed statistics; it
/// finishes a running sweep and gives back the allocation buffers first).
pub extern fn v8_test_CppHeap_LiveBytes(isolate: ?*Isolate) usize;

/// tests/v8: whether V8 drops in a scavenge an unreachable object made from
/// `tpl`'s instance template - with `prototype` set as its prototype when
/// given, a private property when `add_private`, and script's `apply(object)`
/// when given (then the job's end: ClearKeptObjects) - Wrapped with a
/// C++-heap object and held by a droppable TracedReference only. 1 dropped,
/// 0 kept, -1 inconclusive.
pub extern fn v8_test_NodeTemplateWrapperDroppable(isolate: *Isolate, context: *Context, tpl: *FunctionTemplate, prototype: ?*Object, add_private: bool, apply: ?*Value) c_int;

// ---- The walk (the wrapper redesign's P5, design 4.4; node_wrappers.zig
// "The walk") ----

/// The walk's callbacks, beside the node wrappers' (v8_Isolate_SetNodeWrappers
/// first), in the isolate's record: `trace_anchor(registry, slot, visitor)`
/// from a node anchor's Trace in a collection's atomic pause (the record
/// found as the current isolate's, checked); `trace_keeps(registry,
/// visitor)` from the anchors' registry's Trace in a collection's atomic
/// pause - the kept nodes' trees; `marked(registry)` at the end of each
/// marking, from its weak processing - the per-collection sets end;
/// `check` (null unless -Dv8-wrapper-trace-check) in the same weak processing
/// before any slot is emptied, with the slots of the live and of the dead
/// anchors. False for an isolate with no record.
pub extern fn v8_Isolate_SetNodeWrapperTracing(
    isolate: *Isolate,
    trace_anchor: *const fn (registry: ?*anyopaque, slot: ?*anyopaque, visitor: ?*anyopaque) callconv(.c) void,
    trace_keeps: *const fn (registry: ?*anyopaque, visitor: ?*anyopaque) callconv(.c) void,
    marked: *const fn (registry: ?*anyopaque) callconv(.c) void,
    check: ?*const fn (registry: ?*anyopaque, live: ?[*]const ?*anyopaque, live_len: usize, dead: ?[*]const ?*anyopaque, dead_len: usize) callconv(.c) void,
    trace_holder: *const fn (registry: ?*anyopaque, instance: ?*anyopaque, generation: u64, visitor: ?*anyopaque) callconv(.c) void,
) bool;

/// engine.traceNodeWrapper on V8: `visitor` (a cppgc::Visitor in a
/// collection's atomic pause, the walk's) traces the TracedReference in the
/// non-empty node slot `slot` - Blink's ScriptWrappable::Trace of its
/// `wrapper_`.
pub extern fn v8_NodeTracer_TraceSlot(visitor: *anyopaque, slot: *anyopaque) void;

/// engine.TracedHold on V8 (v8_wrapper.cpp, "engine.TracedHold"): a cell of
/// the current isolate's hold slab with one TracedReference<Value> of
/// `source`'s value (BORROWED) - no root in a full collection, a root in a
/// young one - or null.
pub extern fn v8_TracedHold_New(source: *Value) ?*anyopaque;
/// The hold ends: on the agent's thread, outside a collection - or after its
/// agent's end, when it only gives its cell back.
pub extern fn v8_TracedHold_Dispose(hold: ?*anyopaque) void;
/// Whether the hold reads no value: a full collection in which nothing
/// traced it took it (written empty in that collection's pause), or its
/// agent ended.
pub extern fn v8_TracedHold_IsEmpty(hold: ?*anyopaque) bool;
/// engine.traceHeld: the visitor of a collection's atomic pause keeps the
/// hold's value, and the hold's cell is stamped with that collection's
/// number - what its pause's sweep reads.
pub extern fn v8_Tracer_TraceHeld(visitor: *anyopaque, hold: ?*anyopaque) void;
/// tests/v8: `isolate`'s hold slab - cells in use, chunks mapped, and the
/// references its sweeps wrote empty so far.
pub extern fn v8_test_TracedHolds_Stats(isolate: *Isolate, live: ?*u64, chunks: ?*u64, swept: ?*u64) void;
/// tests/v8: how many cells a chunk of a hold slab has.
pub extern fn v8_test_TracedHolds_ChunkCells() u32;

/// tests/v8: the MarkingType newAgentCppHeap gives every agent's C++ heap
/// (cppgc::Heap::MarkingType: 0 kAtomic, 1 kIncremental, 2
/// kIncrementalAndConcurrent) - kAtomic, which keeps every C++ Trace, and so
/// the walk, inside the atomic pause.
pub extern fn v8_test_AgentCppHeapMarkingSupport() u8;

/// tests/v8: start V8's incremental marking on `isolate` (entered), as a
/// moderate memory pressure notification does (13.1 Heap::
/// CheckMemoryPressure), and answer whether its C++ heap is marking now
/// (cppgc::subtle::HeapState::IsMarking).
pub extern fn v8_test_Isolate_StartIncrementalMarking(isolate: *Isolate) bool;

/// tests/v8: whether `isolate`'s C++ heap is marking now.
pub extern fn v8_test_Isolate_CppHeapIsMarking(isolate: *Isolate) bool;

/// tests/v8: `isolate`'s concurrent optimizing compiles have ended and are
/// disposed (Isolate::ClearCachesForTesting): no compile job in flight holds a
/// function, or its context, through its persistent handles (GitHub #542).
/// A critical memory-pressure notice does the same before it collects
/// (GitHub #546). Never called from product code. On the isolate's thread,
/// entered.
pub extern fn v8_test_Isolate_FinishConcurrentCompiles(isolate: *Isolate) void;

/// tests/v8 only [ruling gcjob1-1]: V8's own synchronization points (15.7
/// src/common/synchronization-point-support.h; v8_wrapper.cpp says how they
/// are reached). Arm `name` - e.g. "TurbofanEarlyGraphTrimming", the start of
/// a TurboFan job's first optimization phase on its worker thread - so a
/// thread that reaches it blocks until it is resumed or `timeout_ms` passes.
/// Never called from product code.
pub extern fn v8_test_CompileSyncPoint_BlockAt(name: [*:0]const u8, timeout_ms: u32) void;
/// tests/v8 only: whether a thread is blocked at the armed point `name`,
/// waiting up to `timeout_ms` for one; the caller's V8 heap is parked while
/// it waits.
pub extern fn v8_test_CompileSyncPoint_WaitUntilBlocked(name: [*:0]const u8, timeout_ms: u32) bool;
/// tests/v8 only: disarm `name` and wake the threads blocked there; false
/// when it was not armed.
pub extern fn v8_test_CompileSyncPoint_Resume(name: [*:0]const u8) bool;

/// Clear weak reference and restore strong reference
///
/// Arguments:
///   handle: The Global handle to make strong again
pub extern fn v8_Global_ClearWeak(handle: *anyopaque) void;

/// Check if a Global handle is weak
///
/// A weak handle allows V8 GC to collect the value when no strong references exist.
/// When collected, the weak callback registered via SetWeak is invoked.
///
/// Arguments:
///   handle: The Global handle to check
///
/// Returns:
///   true if the handle is weak, false if strong or null
pub extern fn v8_Global_IsWeak(handle: ?*anyopaque) bool;

/// Create a weak Global<Value> handle from a Local<Value>
///
/// This creates a Global handle that is immediately weak. When V8 GC collects
/// the value (no more strong references), the callback is invoked with user_data.
/// This is more efficient than calling v8_Value_ToGlobal followed by v8_Global_SetWeak.
///
/// Arguments:
///   isolate: Current V8 isolate
///   local: Local value pointer (from within an active HandleScope)
///   user_data: User data to pass to callback on GC (can be null)
///   callback: Function to call when value is garbage collected (can be null for weak without callback)
///
/// Returns:
///   New weak Global<Value>* or null if local is empty
pub extern fn v8_Value_ToWeakGlobal(
    isolate: *Isolate,
    local: *anyopaque,
    user_data: ?*anyopaque,
    callback: ?WeakCallbackFn,
) ?*Value;

// engine.WeakHold (lane rejprom1, ruling rejprom1-1): a heap cell holding a
// v8::Global made weak with NO callback - a phantom handle V8 resets in the
// collection that finds its value dead - counted on its agent's record. No
// Crane code runs inside the collection; the owner reads the cell when it
// needs it. Every call is on the agent's thread, while the agent lives.

/// A new weak hold of `value`'s value (a Global the caller keeps): the cell,
/// null when `value` is empty.
pub extern fn v8_WeakHold_New(isolate: *Isolate, value: *Value) ?*anyopaque;
/// Whether the collector reset the cell's handle.
pub extern fn v8_WeakHold_IsEmpty(cell: *anyopaque) bool;
/// A new STRONG Global of the cell's value (OWNED, trackHandle'd), or null
/// once the collector reset it.
pub extern fn v8_WeakHold_Get(isolate: *Isolate, cell: *anyopaque) ?*Value;
/// SameValue(the cell's value, `value`'s): false once reset. Makes no strong
/// handle of the cell's value.
pub extern fn v8_WeakHold_Is(isolate: *Isolate, cell: *anyopaque, value: *Value) bool;
/// Reset the cell's handle (nothing for one the collector reset) and free it.
pub extern fn v8_WeakHold_Dispose(cell: *anyopaque) void;
/// The weak holds of `isolate`'s agent not yet disposed (tests).
pub extern fn v8_Debug_LiveWeakHolds(isolate: *Isolate) i64;
/// `value`'s Object::GetIdentityHash into `out`; false for a value that is
/// not an object.
pub extern fn v8_Object_IdentityHash(isolate: *Isolate, value: *Value, out: *u32) bool;

// ============================================================================
// Global Handle Conversion API
// ============================================================================
//
// These functions enable converting Local handles to Global handles for
// cross-scope persistence. This is critical for storing JavaScript callbacks
// (like stream start/write/close callbacks) that need to survive past the
// HandleScope that created them.
//
// V8 Handle Lifecycle:
// - Local<T>: Stack-bound, invalid after HandleScope ends
// - Global<T>: Heap-allocated, persists until explicitly Reset()

/// Convert a Local<Value> to a heap-allocated Global<Value>
///
/// The Local value comes from the current HandleScope. The returned Global
/// pointer persists independently of any HandleScope and must be disposed
/// with v8_Global_Dispose().
///
/// @param isolate - Current V8 isolate
/// @param local - Local value pointer (from callback or conversion)
/// @return New Global<Value>* or null if local is empty
pub extern fn v8_Value_ToGlobal(isolate: *Isolate, local: *anyopaque) ?*Value;

/// Dispose a Global<Value> handle
///
/// Releases the persistent reference, allowing the V8 value to be garbage
/// collected if no other references exist.
///
/// @param global - Global handle to dispose (null-safe)
pub extern fn v8_Global_Dispose(global: ?*Value) void;

/// Check if a Global handle is empty or null
///
/// @param global - Global handle to check
/// @return true if null or empty, false if valid
pub extern fn v8_Global_IsEmpty(global: ?*Value) bool;

/// Get a Local<Value> from a Global<Value>
///
/// Creates a new Local handle in the current HandleScope. The returned
/// Local is valid only within the current HandleScope.
///
/// @param isolate - Current V8 isolate
/// @param global - Global handle to dereference
/// @return Local value pointer or null if global is empty
pub extern fn v8_Global_Get(isolate: *Isolate, global: ?*Value) ?*anyopaque;

/// Convert a Global<Value> to a Global<Function> if it contains a function
///
/// @param global - Global value handle
/// @return The same pointer cast to Global<Function>* if it's a function, null otherwise
pub extern fn v8_Global_ToFunction(global: ?*Value) ?*Function;

// ============================================================================
// V8 Snapshot API - Build-Time Heap Serialization
// ============================================================================
//
// This API enables creating V8 heap snapshots that include pre-registered
// WebIDL interfaces. At runtime, loading a snapshot is ~100-1000x faster
// than re-registering all interfaces via FFI calls.
//
// Usage Pattern:
//   Build Time:
//     1. Create SnapshotCreator with external references
//     2. Get the isolate, register all WebIDL interfaces
//     3. Set default context with registered interfaces
//     4. Create blob - returns snapshot data
//     5. Save blob to file
//
//   Runtime:
//     1. Load blob from file
//     2. Create isolate from snapshot with same external references
//     3. Create context from snapshot - interfaces are already registered!
//
// CRITICAL: External references (C++ callback pointers) MUST be provided in
// the SAME ORDER at snapshot creation time and loading time.

/// V8 SnapshotCreator - Opaque handle for snapshot creation
/// Created by v8_SnapshotCreator_New, disposed by v8_SnapshotCreator_Dispose
pub const SnapshotCreator = opaque {};

/// Create a new SnapshotCreator for heap serialization
///
/// The SnapshotCreator owns an isolate that is set up for serialization.
/// The isolate is automatically entered when created.
///
/// @param external_references - Null-terminated array of external reference pointers.
///                              These are C++ callback function pointers that will be
///                              called from snapshotted code. MUST be in same order
///                              at snapshot creation and loading time.
/// @return Opaque pointer to SnapshotCreator (caller owns, must call Dispose)
pub extern fn v8_SnapshotCreator_New(external_references: ?[*]const isize) ?*SnapshotCreator;

/// Get the isolate from a SnapshotCreator
///
/// Use this isolate to set up the global object, register interfaces, etc.
/// The isolate is already entered when returned.
///
/// @param creator - SnapshotCreator handle
/// @return The isolate managed by this SnapshotCreator
pub extern fn v8_SnapshotCreator_GetIsolate(creator: *SnapshotCreator) ?*Isolate;

/// Set the default context for the snapshot
///
/// The snapshot will contain this context's state. When loading the snapshot,
/// contexts created will start with this state.
///
/// IMPORTANT: The context should be fully set up with all interfaces registered.
///
/// @param creator - SnapshotCreator handle
/// @param context - Global handle to the context to snapshot
pub extern fn v8_SnapshotCreator_SetDefaultContext(creator: *SnapshotCreator, context: *Context) void;

/// tests/v8/wrap1_platform_anchor_test.zig: whether the snapshot generator refuses to write an API object whose
/// CppHeap pointer is `cpp_heap_pointer` into a blob (a platform object's anchor cannot be in one).
pub extern fn v8_test_SnapshotRefusesApiWrapper(cpp_heap_pointer: ?*anyopaque) bool;

/// Create a context and set it as default for snapshot
///
/// This function creates a new context using Local handles (not Global) and
/// immediately sets it as the default context for the snapshot. Using Local
/// handles avoids the "global handle not serialized" error during CreateBlob.
///
/// @param creator - SnapshotCreator handle
/// @return true on success, false on failure
pub extern fn v8_SnapshotCreator_CreateAndSetDefaultContext(creator: *SnapshotCreator) bool;

/// Create a context and add it to snapshot at index
///
/// This function creates a new context using Local handles (not Global) and
/// immediately adds it to the snapshot's context array. Using Local handles
/// avoids the "global handle not serialized" error during CreateBlob.
///
/// @param creator - SnapshotCreator handle
/// @return The index at which the context was added, or maxInt on failure
pub extern fn v8_SnapshotCreator_CreateAndAddContext(creator: *SnapshotCreator) usize;

/// Add context to snapshot at specific index
///
/// This adds a context that can be retrieved via Context::FromSnapshot(isolate, index)
/// after deserialization. The first call returns index 0, second returns 1, etc.
///
/// @param creator - SnapshotCreator handle
/// @param context - Global handle to the context to snapshot
/// @return The index at which the context was added (0-based), or maxInt on error
pub extern fn v8_SnapshotCreator_AddContext(creator: *SnapshotCreator, context: *Context) usize;

/// SnapshotCreator::AddData(template): the isolate snapshot keeps
/// `template`, and an isolate restored from the blob takes it back - the same
/// TemplateInfo, which the snapshot's contexts were made from - with
/// `v8_Isolate_TakeFunctionTemplateFromSnapshot(index)` (Blink:
/// V8ContextSnapshotImpl's TakeSnapshotForWorld AddData and
/// InstallInterfaceTemplates GetDataFromSnapshotOnce,
/// bindings/modules/v8/v8_context_snapshot_impl.cc). The index, or maxInt.
pub extern fn v8_SnapshotCreator_AddFunctionTemplate(creator: *SnapshotCreator, template: *FunctionTemplate) usize;

/// FunctionCodeHandling for snapshot creation
pub const FunctionCodeHandling = enum(c_int) {
    /// Clear compiled function code (smaller snapshot, slower first execution)
    Clear = 0,
    /// Keep compiled function code (larger snapshot, faster first execution)
    Keep = 1,
};

/// Create the snapshot blob
///
/// Serializes the V8 heap including the default context.
///
/// @param creator - SnapshotCreator handle
/// @param function_code_handling - 0 = clear function code, 1 = keep function code
/// @param out_data - Output: pointer to snapshot data (caller must free with v8_Snapshot_FreeData)
/// @param out_size - Output: size of snapshot data in bytes
/// @return true on success, false on failure
pub extern fn v8_SnapshotCreator_CreateBlob(
    creator: *SnapshotCreator,
    function_code_handling: c_int,
    out_data: *?[*]const u8,
    out_size: *c_int,
) bool;

/// Dispose a SnapshotCreator
///
/// This also disposes the isolate owned by the SnapshotCreator.
/// Must be called after CreateBlob.
///
/// @param creator - SnapshotCreator handle to dispose
pub extern fn v8_SnapshotCreator_Dispose(creator: *SnapshotCreator) void;

/// Free snapshot data allocated by v8_SnapshotCreator_CreateBlob
///
/// @param data - Pointer returned in out_data from CreateBlob
pub extern fn v8_Snapshot_FreeData(data: ?[*]const u8) void;

/// Enable snapshot mode - track Global handles for later cleanup
///
/// When enabled, all Global handles created by the wrapper will be tracked
/// so they can be disposed before calling SnapshotCreator_CreateBlob.
/// V8 requires that there be no outstanding Global handles when creating a snapshot.
pub extern fn v8_Snapshot_EnableMode() void;

/// Disable snapshot mode
///
/// Clears the tracked handles and disables tracking.
pub extern fn v8_Snapshot_DisableMode() void;

/// Clear all tracked Global handles before CreateBlob
///
/// This disposes all Global handles created since EnableMode was called.
/// MUST be called before v8_SnapshotCreator_CreateBlob to avoid
/// "CheckGlobalAndEternalHandles failed" error.
pub extern fn v8_Snapshot_ClearGlobalHandles() void;

/// Create a new isolate from a snapshot blob
///
/// This is the runtime counterpart to SnapshotCreator. The isolate
/// starts with the heap state from the snapshot, so all interfaces
/// that were registered at snapshot time are already available.
///
/// CRITICAL: external_references MUST be the same array (same order)
/// as was used when creating the snapshot.
///
/// The blob is read in place, never copied: V8 reads it again for every
/// context restored from it, so `snapshot_data` is BORROWED until
/// v8_Isolate_Dispose of the returned isolate returns (v8_wrapper.cpp says
/// why every caller's blob outlives its isolates).
///
/// @param snapshot_data - Snapshot blob data, BORROWED for the isolate's life
/// @param snapshot_size - Size of snapshot blob in bytes
/// @param external_references - Null-terminated array of external references
///                              (must match snapshot creation order exactly)
/// V8 is started first if nothing has started it, as for v8_Isolate_New.
///
/// @return New isolate with snapshot state, or null on failure
pub fn v8_Isolate_NewFromSnapshot(
    snapshot_data: [*]const u8,
    snapshot_size: c_int,
    external_references: ?[*]const isize,
) ?*Isolate {
    if (!startForIsolate()) return null;
    return isolate_entries.v8_Isolate_NewFromSnapshot(snapshot_data, snapshot_size, external_references);
}

/// Create a context from the snapshot's default context
///
/// This creates a new context based on the default context that was
/// set in the snapshot. The context starts with all the state
/// (including registered interfaces) from snapshot creation time.
///
/// @param isolate - Isolate created from v8_Isolate_NewFromSnapshot
/// @return New context with snapshot state
pub extern fn v8_Context_NewFromSnapshot(isolate: *Isolate, microtask_queue: ?*MicrotaskQueue) ?*Context;

/// Create a context from the snapshot's context 0 around an existing,
/// detached global proxy (v8_Context_DetachGlobal), which keeps its identity:
/// a navigable's WindowProxy across the Windows its navigations create
/// (Blink's LocalWindowProxy::CreateContext). The returned context is the
/// caller's; `global_proxy` is not consumed.
pub extern fn v8_Context_NewFromSnapshotWithGlobal(isolate: *Isolate, global_proxy: *Object, microtask_queue: ?*MicrotaskQueue) ?*Context;

/// Create a NEW context for an isolate that was created from a snapshot
///
/// Unlike v8_Context_NewFromSnapshot which restores a specific context from the
/// snapshot by index, this creates a completely new context. The new context will
/// have all the V8 builtins from the snapshot's default context as a template.
///
/// @param isolate - Isolate created from v8_Isolate_NewFromSnapshot
/// @return New context (fresh, not from snapshot state)
pub extern fn v8_Context_NewFromSnapshotDefault(isolate: *Isolate) ?*Context;

/// Create a context from a specific indexed context in the snapshot
///
/// During snapshot creation, multiple contexts can be added via AddContext().
/// Each context is assigned an index (0, 1, 2, ...). This function restores
/// the context at the specified index.
///
/// Use this for multi-context snapshots where different scope types
/// (Window, Worker, ServiceWorker, etc.) have different pre-registered interfaces.
///
/// @param isolate - Isolate created from v8_Isolate_NewFromSnapshot
/// @param context_index - Index of the context to restore (0-based)
/// @return Context at that index, or null if index is out of range
pub extern fn v8_Context_NewFromSnapshotAt(isolate: *Isolate, context_index: usize) ?*Context;

/// Get the number of indexed contexts stored in the snapshot
///
/// Returns the count of contexts that were added via AddContext() during
/// snapshot creation. Valid indices are 0 to (count - 1).
///
/// @param snapshot_data - Pointer to snapshot blob data
/// @param snapshot_size - Size of snapshot blob in bytes
/// @return Number of indexed contexts in the snapshot
pub extern fn v8_Snapshot_GetContextCount(
    snapshot_data: [*]const u8,
    snapshot_size: c_int,
) usize;

/// Check if a snapshot blob is valid
///
/// Validates that the snapshot data can be used with the current V8 version.
///
/// @param snapshot_data - Pointer to snapshot blob data
/// @param snapshot_size - Size of snapshot blob in bytes
/// @return true if valid, false if invalid or corrupted
pub extern fn v8_Snapshot_IsValid(
    snapshot_data: [*]const u8,
    snapshot_size: c_int,
) bool;

/// Check if a snapshot blob can be rehashed during deserialization
///
/// If CanBeRehashed() returns false, the snapshot can only be loaded by an
/// isolate with the same hash seed that was used during snapshot creation.
///
/// @param snapshot_data - Pointer to snapshot blob data
/// @param snapshot_size - Size of snapshot blob in bytes
/// @return true if rehashable, false if not
pub extern fn v8_Snapshot_CanBeRehashed(
    snapshot_data: [*]const u8,
    snapshot_size: c_int,
) bool;

// ============================================================================
// C++ Callback Pointers for External References
// ============================================================================
//
// These functions return pointers to C++ callbacks that are used by V8
// FunctionTemplates. For V8 snapshots to work correctly, ALL callback
// function pointers must be registered in the external references array.

/// Get pointer to AsyncIteratorNextCallback
///
/// This callback is used when creating async iterator objects via
/// v8_CreateAsyncIterator. It wraps the Zig next function and handles
/// the V8-specific Promise wrapping.
///
/// @return Function pointer to AsyncIteratorNextCallback
pub extern fn v8_GetAsyncIteratorNextCallback() FunctionCallback;

/// Get pointer to AsyncIteratorReturnCallback
///
/// This callback is used when creating async iterator objects via
/// v8_CreateAsyncIterator. It wraps the Zig return function and handles
/// the V8-specific Promise wrapping.
///
/// @return Function pointer to AsyncIteratorReturnCallback
pub extern fn v8_GetAsyncIteratorReturnCallback() FunctionCallback;

/// Get pointer to AsyncIteratorSelfCallback
///
/// This callback is used for Symbol.asyncIterator on async iterator objects.
/// It simply returns 'this', making the iterator both an iterator and iterable.
///
/// @return Function pointer to AsyncIteratorSelfCallback
pub extern fn v8_GetAsyncIteratorSelfCallback() FunctionCallback;

// ============================================================================
// V8 Locker/Unlocker API - Thread Safety for Multi-Threaded Access
// ============================================================================
//
// V8 isolates are NOT thread-safe. When multiple threads need to access
// the same isolate, they MUST use v8::Locker to acquire exclusive access.
//
// DESIGN NOTE: Locker and Unlocker are typed opaque types rather than
// *anyopaque to provide compile-time type safety at FFI boundaries.
// This follows the same pattern as other V8 types (Isolate, Context, etc.).

/// V8 Locker - Provides exclusive thread access to an isolate
///
/// When created, the locker acquires exclusive access to the isolate.
/// When disposed, the lock is released allowing other threads to acquire it.
/// V8 Lockers are recursive - the same thread can acquire multiple lockers.
pub const Locker = opaque {};

/// V8 Unlocker - Temporarily releases isolate lock for blocking operations
///
/// Used within a locked section to temporarily release the lock so other
/// threads can access the isolate while the current thread performs I/O
/// or other blocking operations that don't require V8 access.
pub const Unlocker = opaque {};

/// Create a new Locker for exclusive isolate access
///
/// This blocks if another thread holds the lock.
/// Returns a typed Locker pointer that must be passed to v8_Locker_Dispose.
///
/// @param isolate - The isolate to lock
/// @return Locker pointer (caller must dispose), or null on failure
pub extern fn v8_Locker_New(isolate: *Isolate) ?*Locker;

/// Dispose a Locker and release the lock
///
/// After calling this, other threads can acquire the lock.
///
/// @param locker - Locker pointer from v8_Locker_New
pub extern fn v8_Locker_Dispose(locker: ?*Locker) void;

/// Check if the current thread holds a lock on the isolate
///
/// @param isolate - The isolate to check
/// @return true if current thread holds the lock
pub extern fn v8_Locker_IsLocked(isolate: *Isolate) bool;

/// Create a new Unlocker to temporarily release the isolate lock
///
/// Use this when performing blocking operations that don't need V8 access.
/// The lock is automatically reacquired when the Unlocker is disposed.
///
/// IMPORTANT: Only call this when you already hold the lock (via Locker).
///
/// @param isolate - The isolate to temporarily unlock
/// @return Unlocker pointer (caller must dispose), or null on failure
pub extern fn v8_Unlocker_New(isolate: *Isolate) ?*Unlocker;

/// Dispose an Unlocker and reacquire the lock
///
/// This blocks if another thread acquired the lock while unlocked.
///
/// @param unlocker - Unlocker pointer from v8_Unlocker_New
pub extern fn v8_Unlocker_Dispose(unlocker: ?*Unlocker) void;

// ============================================================================
// JSON Serialization for Cross-Isolate Message Passing
// ============================================================================
//
// These functions enable serializing V8 values to JSON strings and back,
// which is useful for passing messages between worker isolates and the main
// thread when full structured clone is not available.

/// Serialize a V8 value to JSON string and copy to buffer
///
/// This function uses V8's JSON.stringify to convert a value to its JSON
/// representation, then copies the UTF-8 string to the provided buffer.
///
/// @param context - Raw V8 Context pointer
/// @param value - Raw V8 Value pointer (from callback)
/// @param buffer - Output buffer for UTF-8 JSON string
/// @param buffer_len - Size of output buffer
/// @return Number of bytes written, or -1 on error, or required size if buffer too small
pub extern fn v8_JSON_Stringify_ToBuffer(
    context: *Context,
    value: *Value,
    buffer: [*]u8,
    buffer_len: c_int,
) c_int;

/// Parse JSON string from buffer and return V8 value
///
/// This function uses V8's JSON.parse to convert a JSON string to a V8 value.
///
/// @param context - Raw V8 Context pointer
/// @param json_str - UTF-8 JSON string
/// @param json_len - Length of JSON string
/// @return New Global<Value>* with parsed value or nullptr on error
pub extern fn v8_JSON_Parse_FromBuffer(
    context: *Context,
    json_str: [*]const u8,
    json_len: c_int,
) ?*Value;

// ============================================================================
// HandleScope API for Zig Timer Callbacks
// ============================================================================
//
// V8 requires a HandleScope to be active when creating Local handles.
// When Zig timer callbacks fire from libuv, there's no active HandleScope.
// These functions allow Zig code to create and dispose HandleScopes.
//
// Usage pattern:
//   const scope = v8_HandleScope_New(isolate);
//   defer v8_HandleScope_Dispose(scope);
//   // ... V8 operations that create Local handles ...

/// Opaque HandleScope wrapper
pub const HandleScope = opaque {};

/// Create a new HandleScope for the given isolate
///
/// This must be called before any V8 operation that creates Local handles
/// when called from a non-V8 context (e.g., libuv timer callbacks).
///
/// @param isolate - The V8 isolate
/// @return Opaque pointer to HandleScope wrapper, or null on failure
pub extern fn v8_HandleScope_New(isolate: *Isolate) ?*HandleScope;

/// Dispose a HandleScope created by v8_HandleScope_New
///
/// This must be called when done with V8 operations to properly clean up.
/// Typically used with defer in Zig.
///
/// @param scope - Pointer from v8_HandleScope_New
pub extern fn v8_HandleScope_Dispose(scope: ?*HandleScope) void;

// ============================================================================
// V8 Proxy API - For ObservableArray Exotic Objects
// ============================================================================
//
// The Proxy API allows creating JavaScript Proxy objects from native code.
// This is required for implementing WebIDL ObservableArray which is specified
// as an exotic object backed by a Proxy.
//
// Spec: https://webidl.spec.whatwg.org/#idl-observable-array
//       https://webidl.spec.whatwg.org/#es-observable-array
//
// Key Requirements:
// - Proxy internals (target, handler) must NOT leak to JavaScript
// - An observable array's eight traps (WebIDL 3.10) are made by
//   v8_ObservableArray_New (lane oarray2, below)

/// Create a new V8 Proxy object
///
/// Creates a JavaScript Proxy with the specified target and handler.
///
/// @param context - The V8 context
/// @param target - The target object the proxy wraps
/// @param handler - The handler object with trap functions
/// @return Global handle to new Proxy object, or null on error
pub extern fn v8_Proxy_New(context: *Context, target: *Object, handler: *Object) ?*Object;

/// Check if a value is a Proxy
///
/// @param value - The value to check
/// @return true if the value is a Proxy, false otherwise
pub extern fn v8_Value_IsProxy(value: *Value) bool;

/// Get the target of a Proxy
///
/// @param proxy - The Proxy object
/// @return Global handle to the target, or null if not a Proxy
pub extern fn v8_Proxy_GetTarget(proxy: *Object) ?*Value;

/// Get the handler of a Proxy
///
/// @param proxy - The Proxy object
/// @return Global handle to the handler, or null if not a Proxy
pub extern fn v8_Proxy_GetHandler(proxy: *Object) ?*Value;

/// Revoke a Proxy (make it unusable)
///
/// After revocation, any operation on the Proxy will throw TypeError.
///
/// @param proxy - The Proxy object to revoke
pub extern fn v8_Proxy_Revoke(proxy: *Object) void;

/// Check if a Proxy has been revoked
///
/// @param proxy - The Proxy object to check
/// @return true if revoked, false otherwise or if not a Proxy
pub extern fn v8_Proxy_IsRevoked(proxy: *Object) bool;

/// The object's kind by its internal slots, numbered as engine.ObjectKind
/// (WebDriver BiDi "serialize as a remote value" step 6's order); 0 for none.
pub extern fn v8_Value_ObjectKind(value: *Value) c_int;

/// Create a transparent Proxy for legacy platform objects with WebIDL-compliant
/// [[OwnPropertyKeys]] enumeration order: indexed → named → own → symbols
/// A strong edge, invisible to script, from `holder` to `value` (a private
/// property keyed `key`): `value` lives as long as `holder`. Neither handle is
/// taken over.
pub extern fn v8_Object_SetPrivateRef(holder: *Object, key: [*]const u8, key_len: c_int, value: *Value) void;

pub extern fn v8_CreateLegacyPlatformObjectProxy(context: *Context, target: *Object, named_setter: bool) ?*Object;

// Lane regions for additive FFI (AGENTS.md "The engine boundary"): each lane adds
// its functions only inside its own region, so parallel lanes never edit the same lines.
// ---- lane: engine-boundary ----
// The steps of WebIDL's record<K, V> conversion (3.2.23) that run script, each
// under a TryCatch: on a throw the thrown value (caught, not pending) with
// `threw.*` true - null only for a terminating isolate. Every non-null result
// is a new Global the caller owns.

/// O.[[OwnPropertyKeys]](): an Array of every own key - Symbols included,
/// integer indices as Strings - in order (a Proxy's ownKeys trap, unfiltered).
pub extern fn v8_Object_OwnPropertyKeysCatching(context: *Context, object: *Value, threw: *bool) ?*Value;

/// O.[[GetOwnProperty]](key): `enumerable.*` is whether the property exists
/// and is enumerable. Returns the thrown value when script threw, else null.
pub extern fn v8_Object_IsOwnEnumerableCatching(context: *Context, object: *Value, key: *Value, enumerable: *bool, threw: *bool) ?*Value;

/// Get(O, key) for a String or Symbol `key` (the key itself, not its UTF-8).
pub extern fn v8_Object_GetByKeyCatching(context: *Context, object: *Value, key: *Value, threw: *bool) ?*Value;

/// A String of `length` UTF-16 code units, lone surrogates kept. A new
/// Global the caller owns, as a Value (v8_Global_Dispose); null when V8
/// refuses it (too long).
pub extern fn v8_Value_StringFromTwoByte(isolate: *Isolate, data: [*]const u16, length: c_int) ?*Value;
// ---- end lane: engine-boundary ----
// ---- lane: page-realm ----

/// ECMAScript GetFunctionRealm(value). OWNED: v8_Context_Dispose. Null for a
/// non-object, and with `revoked_proxy` set at a revoked proxy.
pub extern fn v8_Value_GetFunctionRealm(value: *Value, revoked_proxy: *bool) ?*Context;

/// A context from `global_template` around the detached `global_proxy`.
/// OWNED: v8_Context_Dispose.
pub extern fn v8_Context_NewWithGlobalTemplateAndProxy(isolate: *Isolate, global_template: *ObjectTemplate, global_proxy: *Object, microtask_queue: ?*MicrotaskQueue) ?*Context;

/// Whether JavaScript frames are on the isolate's stack.
pub extern fn v8_Isolate_HasJavaScriptOnStack(isolate: *Isolate) bool;

/// Compile an event handler content attribute's value into its function
/// (HTML "getting the current value of the event handler" step 3.9), with
/// the parameter names given. `scopes` are scope objects, OUTERMOST first
/// ([document, form owner, element] for an element's handler; none for a
/// Window's), at most 8; each may be a weak cache handle (read before
/// anything allocates; an empty one fails the compile). The body is compiled
/// in a resource named `resource_name` (the document's URL; len 0: none) at
/// the 0-based `line_offset` / `column_offset`, with no host-defined options.
/// The function is OWNED (a Global<Value>*); on a SyntaxError null, with
/// `out_error` set (v8_FreeErrorInfo).
pub extern fn v8_CompileEventHandlerWithParameters(
    context: *Context,
    name: [*]const u8,
    name_len: c_int,
    body: [*]const u8,
    body_len: c_int,
    parameter_names: [*]const [*:0]const u8,
    parameter_count: c_int,
    scopes: [*]const ?*Object,
    scope_count: c_int,
    resource_name: [*]const u8,
    resource_name_len: c_int,
    line_offset: c_int,
    column_offset: c_int,
    out_error: *?*V8ErrorInfo,
) ?*Value;

/// Compile a classic script whose ScriptOrigin names `resource_name` (null:
/// ""), puts it at the 0-based `line_offset` / `column_offset` (an inline
/// script's start in its document; the column only on the first line) and
/// carries `host_defined` (null: none). Free the result with
/// v8_FreeScriptCompileResult; its script is OWNED.
pub extern fn v8_Script_CompileWithHostDefined_Safe(context: *Context, source: *String, resource_name: ?*String, line_offset: c_int, column_offset: c_int, host_defined: ?*anyopaque, muted_errors: bool) *V8ScriptCompileResult;
/// HostPromiseRejectionTracker step 2: the running script's muted-errors
/// flag, read from its host-defined options. No handles leave this query.
pub extern fn v8_Isolate_CurrentScriptHasMutedErrors(isolate: *Isolate) bool;
/// HTML "run a classic script" with rethrow errors true: compile and run, and
/// on an abrupt completion TryCatch::ReThrow (the original message kept).
/// 0 normal; 1 the exception is pending again; 2 it was muted and cleared;
/// -1 the isolate is terminating.
pub extern fn v8_Script_RunRethrowingErrors(context: *Context, source: *String, resource_name: ?*String, line_offset: c_int, column_offset: c_int, host_defined: ?*anyopaque, muted_errors: bool) c_int;

/// Whether V8's platform is initialized in this process.
pub extern fn v8_Platform_IsInitialized() bool;

/// The protocol's HostPromiseRejectionTracker dispatcher:
/// `dispatch(isolate, event, promise, reason)`, `event` a PromiseRejectEvent,
/// the promise and the reason (null when V8 gives none) Globals the
/// dispatcher OWNS.
pub const ProtocolPromiseRejectDispatch = *const fn (isolate: *Isolate, event: c_int, promise: *Value, reason: ?*Value) callconv(.c) void;

/// The process's HostPromiseRejectionTracker dispatcher: once, while the
/// process starts (protocol_agents.initializeEngine), never per agent.
pub extern fn v8_SetProtocolPromiseRejectDispatcher(dispatch: ?ProtocolPromiseRejectDispatch) void;

/// Install HostPromiseRejectionTracker on `isolate` alone, dispatched to the
/// process's dispatcher.
pub extern fn v8_Isolate_SetProtocolPromiseRejectCallback(isolate: *Isolate) void;
/// Error.isError for an API wrapper: `predicate` answers whether the platform
/// object behind it (its instance) has [[ErrorData]]; null removes it.
pub extern fn v8_Isolate_SetNativeErrorInstancePredicate(isolate: *Isolate, predicate: ?*const fn (instance: *anyopaque) callconv(.c) bool) void;

/// Remove HostPromiseRejectionTracker from `isolate` alone.
pub extern fn v8_Isolate_ClearProtocolPromiseRejectCallback(isolate: *Isolate) void;

/// ECMAScript ParseModule: compile `source` as a module whose ScriptOrigin
/// names `resource_name` (null: ""), puts it at the 0-based `line_offset` /
/// `column_offset`, and carries `host_defined` (null: none) as a module's.
/// Free with v8_FreeModuleCompileResult; its module is OWNED.
pub extern fn v8_Module_CompileWithHostDefined_Safe(context: *Context, source: *String, resource_name: ?*String, line_offset: c_int, column_offset: c_int, host_defined: ?*anyopaque) *V8ModuleCompileResult;

/// The host's answer for one module request during a Link: the resolved
/// module (the host keeps it), or null. `referrer` is BORROWED for the call.
pub const ProtocolResolveModule = *const fn (
    data: ?*anyopaque,
    referrer: *Module,
    specifier: [*]const u8,
    specifier_len: c_int,
    type_attribute: ?[*:0]const u8,
) callconv(.c) ?*Module;

/// ECMAScript Link() with each request resolved by `resolve`. False with
/// `exception` the error (OWNED; null when nothing was thrown).
pub extern fn v8_Module_LinkWithResolver(context: *Context, module: *Module, resolve: ProtocolResolveModule, data: ?*anyopaque, exception: *?*Value) bool;

/// ECMAScript Evaluate(): 0 fulfilled, 1 rejected (`value` the reason), 2
/// pending (`value` the promise), -1 nothing (terminating). `value` OWNED.
pub extern fn v8_Module_EvaluateForProtocol(context: *Context, module: *Module, value: *?*Value) c_int;

/// ContinueDynamicImport for an import() whose module the host loaded.
/// Consumes `context` and `resolver`; `module` stays the caller's.
pub extern fn v8_DynamicImport_ContinueWithModule(context: *anyopaque, resolver: *anyopaque, module: *Module) void;

/// The protocol's import() dispatcher: `context` and `resolver` OWNED by it
/// until the import is finished; `referrer_kind` 0 script, 1 module, -1
/// none; the strings BORROWED for the call.
pub const ProtocolDynamicImportDispatch = *const fn (
    isolate: *Isolate,
    context: *Context,
    referrer_kind: c_int,
    referrer: ?*anyopaque,
    specifier: [*]const u8,
    specifier_len: c_int,
    type_attribute: ?[*:0]const u8,
    resolver: *anyopaque,
) callconv(.c) void;

/// The protocol's import.meta.url dispatcher: the URL's bytes, BORROWED for
/// the call, or null. `module` is BORROWED.
pub const ProtocolImportMetaUrlDispatch = *const fn (isolate: *Isolate, module: *Module, identity_hash: c_int, len: *usize) callconv(.c) ?[*]const u8;

/// The protocol's import.meta.resolve dispatcher (HostGetImportMetaProperties
/// step 4.2): the serialized URL (malloc'd, the caller frees it) or null.
pub const ProtocolImportMetaResolveDispatch = *const fn (isolate: *Isolate, context: *Context, base_url: [*]const u8, base_url_len: usize, specifier: [*]const u8, specifier_len: usize, len: *usize) callconv(.c) ?[*]u8;

/// The process's import() and import.meta dispatchers: once, while the process
/// starts (protocol_agents.initializeEngine), never per agent.
pub extern fn v8_SetProtocolModuleDispatchers(dynamic_import: ?ProtocolDynamicImportDispatch, import_meta_url: ?ProtocolImportMetaUrlDispatch, import_meta_resolve: ?ProtocolImportMetaResolveDispatch) void;

/// Install the protocol's import() and import.meta hooks on `isolate` alone,
/// each only when asked (import.meta.resolve only beside import.meta.url).
pub extern fn v8_Isolate_SetProtocolModuleHooks(isolate: *Isolate, dynamic_import: bool, import_meta_url: bool, import_meta_resolve: bool) void;

// ---- end lane: page-realm ----
// ---- lane: runtime-impls ----
/// Create ReferenceError in a specific context (for cross-realm errors).
pub extern fn v8_Exception_ReferenceErrorInContext(context: *Context, message: *String) ?*Value;
/// WebIDL "write" `length` bytes into an ArrayBufferView, `starting_offset`
/// bytes into the view, an ArrayBuffer or SharedArrayBuffer alike. False when
/// `view` is not an ArrayBufferView, is detached, or the bytes do not fit.
pub extern fn v8_ArrayBufferView_WriteBytes(view: *Value, bytes: [*]const u8, length: usize, starting_offset: usize) bool;
// ---- end lane: runtime-impls ----
// ---- lane: protocol ----
// The engine protocol's additive FFI (engine-protocol-design.md, decision 11).

/// HTML "prepare to run a callback": run `body(data)` with `incumbent` on the
/// backup incumbent settings object stack (v8::Context::BackupIncumbentScope,
/// held on the C++ stack around the body). Null `incumbent`: nothing pushed.
pub extern fn v8_RunWithBackupIncumbent(isolate: *Isolate, incumbent: ?*Context, body: *const fn (?*anyopaque) callconv(.c) void, data: ?*anyopaque) void;

/// Test-only: callback data is borrowed until all hooks are cleared.
pub extern fn v8_test_Isolate_SetPromiseHook(isolate: *Isolate, hook: ?*const fn (kind: c_int, data: ?*anyopaque) callconv(.c) void, data: ?*anyopaque) bool;

/// HTML's incumbent realm here (Isolate::GetIncumbentContext). A new Global
/// the caller disposes with v8_Context_Dispose; null when no context is
/// entered.
pub extern fn v8_Isolate_GetIncumbentContext(isolate: *Isolate) ?*Context;

/// A function of `context` running `callback` with `data` as its [[data]]:
/// Function::New - not cached per context, unlike a FunctionTemplate. Not a
/// constructor. A new Global<Value> the caller owns; null on failure.
pub extern fn v8_Function_NewWithData(context: *Context, callback: FunctionCallback, data: ?*Value, length: c_int) ?*Value;
/// PerformPromiseThen(promise, onFulfilled, onRejected, capability), a null
/// handler being undefined (V8's one-handler Then, or Catch): the derived
/// promise, a new Global<Value> the caller owns; null on failure or when both
/// handlers are null. Unlike v8_Promise_Then, safe with a null handler.
pub extern fn v8_Promise_ThenWithOptionalHandlers(context: *Context, promise: *Value, on_fulfilled: ?*Value, on_rejected: ?*Value) ?*Value;
/// ECMAScript ToObject(value): the object itself, or a primitive's wrapper
/// object of `context`'s realm. Null for undefined and null (ToObject's
/// TypeError, for the caller to throw; nothing is thrown) or on failure. A new
/// Global the caller owns.
pub extern fn v8_Value_ToObject(context: *Context, value: *Value) ?*Value;
/// v8_Function_CallCatching, and on a throw `site.*` is the error information
/// of where it was thrown - the catching TryCatch's message: script, line,
/// column - or null. Free it with v8_FreeErrorInfo; its `exception` is null.
/// HTML "extract error information" for what a callback threw: a thrown
/// value that is not an Error carries no position of its own.
pub extern fn v8_Function_CallCatchingWithSite(context: *Context, function: *Value, recv: ?*Value, argc: c_int, argv: ?[*]const *Value, threw: *bool, site: *?*V8ErrorInfo) ?*Value;

pub extern fn v8_RunCatchingWithSite(
    isolate: *Isolate,
    context: *Context,
    body: *const fn (?*anyopaque) callconv(.c) void,
    data: ?*anyopaque,
    exception: *?*Value,
    site: *?*V8ErrorInfo,
    terminated: *bool,
) bool;
/// ECMAScript Construct(function, argv) - newTarget the function - under a
/// TryCatch: the result with `threw.*` false, or the thrown value with
/// `threw.*` true and `site.*` where it was thrown. Null (threw true) only
/// for a non-constructor or a terminating isolate. A non-null result is a new
/// Global<Value>* the caller owns.
pub extern fn v8_Function_ConstructCatchingWithSite(context: *Context, function: *Value, argc: c_int, argv: ?[*]const *Value, threw: *bool, site: *?*V8ErrorInfo) ?*Value;
/// v8_Object_GetCatching, and the throw site as v8_Function_CallCatchingWithSite.
pub extern fn v8_Object_GetCatchingWithSite(context: *Context, object: *Value, key: [*]const u8, key_len: c_int, threw: *bool, site: *?*V8ErrorInfo) ?*Value;
// ---- end lane: protocol ----
// ---- lane: networking ----

/// Infra "serialize a JavaScript value to a JSON string", steps 1-2: ?
/// Call(%JSON.stringify%, undefined, « value ») in `context`'s realm, through
/// JSON::Stringify - the intrinsic, whatever script did to the global JSON.
/// A new Global<String> the caller owns. Null with `no_representation.*`
/// true: JSON.stringify returned undefined, and nothing is thrown. Null with
/// it false: what the serializer threw is pending (or the isolate is
/// terminating).
pub extern fn v8_JSON_StringifyValue(context: *Context, value: *Value, no_representation: *bool) ?*Value;
// ---- end lane: networking ----
// ---- lane: realms ----
/// End the edge `v8_Object_SetPrivateRef` drew from `holder` under `key`: the
/// private property is deleted (the engine protocol's forgetTracedChild). A
/// no-op when there is none; needs an entered context.
pub extern fn v8_Object_DeletePrivateRef(holder: *Object, key: [*]const u8, key_len: c_int) void;
/// The value `v8_Object_SetPrivateRef` keeps on `holder` under `key` (an
/// owned Global), or null when there is none (the engine protocol's
/// tracedValue). Needs an entered context.
pub extern fn v8_Object_GetPrivateRef(holder: *Object, key: [*]const u8, key_len: c_int) ?*Value;
/// Keep `value` alive exactly as long as `holder` (an object - a detached
/// realm's retained store, which its global's GlobalAnchor traces): appended
/// to an array in a private property (`key`) of it - an edge, never a root.
/// Runs in the holder's creation context. A no-op for an empty (collected)
/// holder.
pub extern fn v8_Object_RetainInPrivateArray(holder: *Value, key: [*]const u8, key_len: c_int, value: *Value) void;
/// Set `holder`'s private property `key` to `value`, or delete it when
/// `value` is null: an edge, never a root - a node's wrapper keeping its
/// parent's. Runs in the holder's creation context.
pub extern fn v8_Object_PrivateRefUpdate(holder: *Value, key: [*]const u8, key_len: c_int, value: ?*Value) void;
/// Add `member` to (`add`), or remove it from, the JS Set in `holder`'s
/// private property `key` (made on the first add): an edge, never a root -
/// a parent node's wrapper keeping its children's. Runs in the holder's
/// creation context; a no-op for empty handles.
pub extern fn v8_Object_PrivateSetUpdate(holder: *Value, key: [*]const u8, key_len: c_int, member: *Value, add: bool) void;
/// Make `context`'s handle weak; `callback(user_data, 0)` runs once the
/// collector takes the context (first pass: the handle is reset by then).
/// v8_Context_Dispose ends the arm.
pub extern fn v8_Context_SetWeak(context: *Context, user_data: ?*anyopaque, callback: WeakCallbackFn) void;
/// Tag `global` with the key of the realm whose API stored it (a listener, an
/// event handler); a dispose untags it.
pub extern fn v8_Global_TagRealm(global: *Value, realm_key: usize) void;
/// A detached realm (`realm_key`): every handle tagged with it is kept from
/// `holder`, its retained store (an array in private `key`), and made weak.
/// Returns how many.
pub extern fn v8_Object_WeakenTaggedHandles(holder: *Value, realm_key: usize, key: [*]const u8, key_len: c_int) c_int;
/// Zig's reference to a realm global's GlobalAnchor (v8_wrapper.cpp): a
/// cppgc::WeakPersistent, which cppgc clears in the collection that finds the
/// anchor - and the global object holding it - dead. Disposed at the realm's
/// end, on its agent's thread (v8_GlobalAnchor_Dispose).
pub const GlobalAnchorRef = opaque {};
/// THE attach function for a realm's global (realm_global.attach): `instance`
/// in the global proxy's field 0 and a new GlobalAnchor on the proxy and its
/// hidden global (Object::WrapGlobal). Null when the isolate has no C++ heap.
pub extern fn v8_GlobalAnchor_Attach(context: *Context, instance: ?*anyopaque) ?*GlobalAnchorRef;
/// A navigation hands `context`'s WindowProxy on: clear the PROXY's anchor
/// (Blink ClearNativeInfo), before DetachGlobal.
pub extern fn v8_GlobalAnchor_ClearProxy(context: *Context) void;
/// Wrap `object` (a WindowProperties object) with the realm's anchor.
pub extern fn v8_GlobalAnchor_WrapObject(ref: *GlobalAnchorRef, object: *Object) void;
/// The anchor's instance is about to be freed: every object wrapped with it
/// finds none from now on.
pub extern fn v8_GlobalAnchor_Clear(ref: *GlobalAnchorRef) void;
/// Whether the anchor (so the global object holding it) is alive.
pub extern fn v8_GlobalAnchor_IsAlive(ref: *GlobalAnchorRef) bool;
/// The realm's retained store, an owned Global (v8_Global_Dispose); null once
/// the anchor is gone.
pub extern fn v8_GlobalAnchor_Retained(ref: *GlobalAnchorRef) ?*Value;
/// Zig's reference ends.
pub extern fn v8_GlobalAnchor_Dispose(ref: *GlobalAnchorRef) void;
/// The instance of the anchor an interceptor's holder is wrapped with - only
/// for a holder Crane wrapped (WindowProperties).
pub extern fn v8_PropertyCallbackInfo_HolderGlobalAnchorInstance(info: *const PropertyCallbackInfo) ?*anyopaque;
/// Tests: the instance of the anchor a global proxy or a WindowProperties
/// object (BORROWED) carries; with `check_global` (an ATTACHED proxy only),
/// after V8's CheckGlobalWrappable (proxy and hidden global agree; fatal if
/// not).
pub extern fn v8_Debug_GlobalAnchorInstanceOf(object: *Object, check_global: bool) ?*anyopaque;
/// Tests: whether a global proxy carries any GlobalAnchor.
pub extern fn v8_Debug_HasGlobalAnchor(proxy: *Object) bool;
// ---- end lane: realms ----
// ---- lane: speed ----
/// Isolate::TerminateExecution: any thread, no lock (engine.abortRunningScript).
pub extern fn v8_Isolate_TerminateExecution(isolate: *Isolate) void;
/// Isolate::CancelTerminateExecution, on the isolate's thread (engine.resumeScripts).
pub extern fn v8_Isolate_CancelTerminateExecution(isolate: *Isolate) void;
/// Isolate::IsExecutionTerminating.
pub extern fn v8_Isolate_IsExecutionTerminating(isolate: *Isolate) bool;
/// V8's NearHeapLimitCallback: (data, current_heap_limit, initial_heap_limit)
/// -> the new limit; one above the current is applied and the process is not
/// ended (memory_limit.zig).
pub const NearHeapLimitCallback = *const fn (data: ?*anyopaque, current_heap_limit: usize, initial_heap_limit: usize) callconv(.c) usize;
/// Isolate::AddNearHeapLimitCallback, on the isolate's thread: V8 calls the
/// newest one only (memory_limit.zig; GH #418).
pub extern fn v8_Isolate_AddNearHeapLimitCallback(isolate: *Isolate, callback: NearHeapLimitCallback, data: ?*anyopaque) void;
/// Isolate::RemoveNearHeapLimitCallback; `heap_limit` 0 restores nothing.
pub extern fn v8_Isolate_RemoveNearHeapLimitCallback(isolate: *Isolate, callback: NearHeapLimitCallback, heap_limit: usize) void;
/// [memory_limit] The cage budget's figures of an isolate (cage_budget.zig;
/// GH #422), on its thread: V8's heap_size_limit (Heap::MaxReserved: the
/// young generation's most and the old generation's ceiling) and
/// used_heap_size.
pub extern fn v8_Isolate_HeapSizeLimit(isolate: *Isolate, heap_size_limit: *usize, used: *usize) void;
/// [memory_limit] The new space's capacity: a semispace's allocatable bytes
/// at its current size (HeapSpaceStatistics of "new_space", used plus
/// available). On the isolate's thread.
pub extern fn v8_Isolate_YoungSemispace(isolate: *Isolate) usize;
/// V8's GCCallbackWithData: (isolate, GCType, GCCallbackFlags, data).
pub const CollectionEpilogue = *const fn (isolate: *Isolate, gc_type: c_int, flags: c_int, data: ?*anyopaque) callconv(.c) void;
/// GCType kGCTypeMarkSweepCompact (include/v8-callbacks.h).
pub const gc_type_mark_sweep_compact: c_int = 1 << 2;
/// [memory_limit] Isolate::AddGCEpilogueCallback for scavenges, minor
/// mark-sweeps and full collections; Remove takes off the one with the same
/// callback and data. On the isolate's thread.
pub extern fn v8_Isolate_AddCollectionEpilogue(isolate: *Isolate, callback: CollectionEpilogue, data: ?*anyopaque) void;
pub extern fn v8_Isolate_RemoveCollectionEpilogue(isolate: *Isolate, callback: CollectionEpilogue, data: ?*anyopaque) void;
/// [memory_limit] The cage budget's nudge: Isolate::MemoryPressureNotification
/// (kModerate) from ANY thread, with no current-thread scope (protocol_agents
/// nudgeAgents; v8_wrapper.cpp says why it may be called so).
pub extern fn v8_Isolate_NudgeMemoryPressure(isolate: *Isolate) void;
/// Isolate::RequestInterrupt: any thread, no lock (engine.requestInterrupt).
/// `callback` is V8's InterruptCallback: (Isolate*, void* data).
pub extern fn v8_Isolate_RequestInterrupt(isolate: *Isolate, callback: *const fn (isolate: *Isolate, data: ?*anyopaque) callconv(.c) void, data: ?*anyopaque) void;
/// Isolate::AddCallCompletedCallback / RemoveCallCompletedCallback: run
/// `callback` each time the outermost API call into script returns
/// (engine.abortInterruptedScript).
pub extern fn v8_Isolate_AddCallCompletedCallback(isolate: *Isolate, callback: *const fn (isolate: *Isolate) callconv(.c) void) void;
pub extern fn v8_Isolate_RemoveCallCompletedCallback(isolate: *Isolate, callback: *const fn (isolate: *Isolate) callconv(.c) void) void;
/// MicrotasksScope::IsRunningMicrotasks: the default queue runs a checkpoint
/// (engine.interruptedInMicrotask).
pub extern fn v8_Isolate_IsRunningMicrotasks(isolate: *Isolate) bool;
// ---- end lane: speed ----
// ---- lane: cspenforce ----
/// The code generation checks' strings dispatcher (v8_wrapper.cpp): 0
/// blocked, 1 allowed as given, 2 allowed with `code.*` (malloc'd, freed by
/// the caller) as the source. `source` is the UTF-8 source when it is a
/// string, else null and `object` the value, borrowed.
pub const ProtocolCodeGenerationDispatch = *const fn (
    isolate: *Isolate,
    context: *Context,
    source: ?[*]const u8,
    source_len: usize,
    object: ?*Value,
    is_code_like: bool,
    code: *?[*]u8,
    code_len: *usize,
) callconv(.c) c_int;
/// The WebAssembly compilation dispatcher: whether `context` may compile.
pub const ProtocolWasmCodeGenerationDispatch = *const fn (isolate: *Isolate, context: *Context) callconv(.c) bool;
/// The process's two code generation dispatchers: once, at process start
/// (initializeEngine).
pub extern fn v8_SetProtocolCodeGenerationDispatchers(strings: ?ProtocolCodeGenerationDispatch, wasm: ?ProtocolWasmCodeGenerationDispatch) void;
/// Isolate::SetModifyCodeGenerationFromStringsCallback and
/// SetAllowWasmCodeGenerationCallback on `isolate`, each only when asked.
pub extern fn v8_Isolate_SetProtocolCodeGenerationHooks(isolate: *Isolate, strings: bool, wasm: bool) void;
/// Context::IsCodeGenerationFromStringsAllowed.
pub extern fn v8_Context_IsCodeGenerationFromStringsAllowed(context: *Context) bool;
// ---- end lane: cspenforce ----
// ---- lane: wasmh ----
/// Adapt `context`'s WebAssembly constructors to WebIDL's NewTarget-realm
/// prototype fallback, preserving the native interface objects' shape.
/// Memory/Table translate `address` to V8 13.1's old `index` spelling;
/// Global.value converts an absent setter argument as undefined; JSPI wraps
/// normal JS import returns with the import realm's intrinsic PromiseResolve.
/// Exception exposes its captured stack through a branded prototype getter.
/// Called once per realm before script to capture pristine helpers and arm
/// lazy data properties on the namespace and cloneable prototype constructors.
/// Adapter construction waits for first use, including
/// indirect use of an untouched realm's intrinsics after namespace deletion.
/// All retained values are GC-traced realm-owned objects; no native owning
/// handles are created. On V8 upgrade,
/// remove address translation at >= 13.3 and separately recheck realm fallback.
pub extern fn v8_WebAssembly_InstallAddressDescriptors(isolate: *Isolate, context: *Context) void;
// ---- end lane: wasmh ----
// ---- lane: csp2 ----
/// The top frame of the current stack trace (StackTrace::CurrentStackTrace,
/// one frame): its GetScriptNameOrSourceURL as UTF-8 in `url.*` (malloc'd,
/// freed by the caller; null for none) and its 1-based line and column (0:
/// unknown). False when the stack has no frame. `isolate` must be the
/// current one.
pub extern fn v8_Isolate_RunningScriptLocation(isolate: *Isolate, url: *?[*]u8, url_len: *usize, line: *c_int, column: *c_int) bool;
// ---- end lane: csp2 ----
// ---- lane: loaf1 ----
/// Where function `value` was defined, through bound functions (engine.
/// functionDefinitionLocation): `url.*` and `name.*` malloc'd UTF-8 (freed
/// by the caller; null for none), `muted.*` the script origin's opaque flag
/// and, when not muted, the 0-based start position and 1-based line and
/// column (-1: unknown or muted). False when `value` is not a function or
/// was defined in no script. `isolate` is the current one; `context` is
/// entered for the call.
pub extern fn v8_Function_DefinitionLocation(context: *Context, value: *Value, url: *?[*]u8, url_len: *usize, name: *?[*]u8, name_len: *usize, muted: *bool, char_position: *c_int, line: *c_int, column: *c_int) bool;
// ---- end lane: loaf1 ----
// ---- lane: cxsupport ----
/// The regexp operations' per-agent state (v8_wrapper.cpp):
/// engine.matchesPatternAttribute's, regExpCreateCheck's and
/// regExpBuiltinExecCaptures' one utility context and bounded cache of
/// compiled regexps. Owned by the
/// agent's AgentRecord; deleted at the agent's end, before its isolate is
/// disposed. Used only on the agent's own thread.
pub const PatternMatcher = opaque {};
pub extern fn v8_PatternMatcher_New() *PatternMatcher;
pub extern fn v8_PatternMatcher_Delete(matcher: ?*PatternMatcher) void;
/// How often `matcher`'s cache missed: the regexps it compiled (a pattern
/// attribute's two regexps are one) and the utility contexts it made - what
/// tests/v8 pins "compiled once per agent" with, a count and not a time. 0
/// and 0 for a null matcher.
pub extern fn v8_PatternMatcher_Counts(matcher: ?*const PatternMatcher, compiles: *u64, contexts: *u64) void;
/// HTML 4.10.5.3.6, the pattern attribute (engine.matchesPatternAttribute),
/// matched with the built-in RegExp of `matcher`'s utility context (a new
/// context for the call when `matcher` is null), as v8_wrapper.cpp says why:
/// 1 matches, 0 does not, -1 the pattern is invalid standalone
/// (RegExpCreate(pattern, "v") threw), -2 no context could be made. Both
/// strings are UTF-16 code units, lone surrogates kept. A native step: no
/// kAuto microtask checkpoint.
pub extern fn v8_MatchesPatternAttribute(isolate: *Isolate, matcher: ?*PatternMatcher, pattern: [*]const u16, pattern_len: c_int, value: [*]const u16, value_len: c_int) c_int;
// ---- end lane: cxsupport ----
// ---- lane: xorigin2 (HTML 7.2.1 cross-origin objects) ----
/// One entry of CrossOriginProperties (v8_wrapper.cpp's CrossOriginMember):
/// the member's name and the binding's own steps for it.
pub const CrossOriginMember = extern struct {
    name: [*]const u8,
    name_len: usize,
    method: ?FunctionCallback = null,
    getter: ?FunctionCallback = null,
    setter: ?FunctionCallback = null,
    length: c_int = 0,
};

/// The adapter's Zig half of the cross-origin checks (cross_origin.zig), as
/// v8_wrapper.cpp's CrossOriginDispatch declares it.
pub const CrossOriginDispatch = extern struct {
    same_origin: *const fn (isolate: *Isolate, current_realm: ?*anyopaque, object: ?*anyopaque) callconv(.c) bool,
    throw_security_error: *const fn (isolate: *Isolate, kind: i32, access: i32, name: [*]const u8, name_len: usize) callconv(.c) void,
    child_at: *const fn (index: u32, info: *const PropertyCallbackInfo) callconv(.c) Intercepted,
    child_count: *const fn (window: ?*anyopaque) callconv(.c) u32,
    child_named: *const fn (isolate: *Isolate, window: ?*anyopaque, name: [*]const u8, name_len: usize) callconv(.c) ?*Value,
    window_members: [*]const CrossOriginMember,
    window_member_count: usize,
    location_members: [*]const CrossOriginMember,
    location_member_count: usize,
};

/// The process's cross-origin dispatch, once, at process start.
pub extern fn v8_SetCrossOriginDispatch(dispatch: *const CrossOriginDispatch) void;
/// The cross-origin access check and interceptors on `tpl` (kind 0: a Window
/// global template, 1: Location's instance template).
pub extern fn v8_ObjectTemplate_SetCrossOriginAccessCheck(tpl: *ObjectTemplate, kind: c_int) void;
/// The current function realm's security check for its unwrapped receiver.
/// Local handles only; call after identifying it as a Window or Location.
pub extern fn v8_FunctionCallbackInfo_ReceiverIsAccessible(info: *const FunctionCallbackInfo) bool;
/// The isolate's failed-access-check callback: a SecurityError.
pub extern fn v8_Isolate_SetCrossOriginFailedAccessCheck(isolate: *Isolate) void;
/// FunctionTemplate::SetAcceptAnyReceiver: false runs WebIDL's security check.
pub extern fn v8_FunctionTemplate_SetAcceptAnyReceiver(tpl: *FunctionTemplate, value: bool) void;
/// v8_ObjectTemplate_SetAccessorProperty with each function's receiver check.
pub extern fn v8_ObjectTemplate_SetAccessorPropertyChecked(
    self: *ObjectTemplate,
    name: *String,
    getter: ?FunctionCallback,
    setter: ?FunctionCallback,
    getter_accepts_any_receiver: bool,
    setter_accepts_any_receiver: bool,
    attributes: c_int,
) void;
/// HTML "Location object setup" steps 3-4: own valueOf (%Object.prototype.valueOf%)
/// and %Symbol.toPrimitive% (undefined), read-only, non-enumerable, non-configurable.
/// Borrow target, return the owned HTML Location exotic object identity.
pub extern fn v8_CreateLocationObject(context: *Context, target: *Object) ?*Object;

pub extern fn v8_ObjectTemplate_SetLocationValueOfAndToPrimitive(tpl: *ObjectTemplate) void;
/// v8_Object_SetAccessorProperty with each function's receiver check.
pub extern fn v8_Object_SetAccessorPropertyChecked(
    object: *Object,
    context: *Context,
    name: *String,
    getter: ?FunctionCallback,
    setter: ?FunctionCallback,
    getter_accepts_any_receiver: bool,
    setter_accepts_any_receiver: bool,
    attributes: c_int,
) bool;
/// The cross-origin template callbacks, for the snapshot's external
/// references: writes up to `capacity`, answers the count.
pub extern fn v8_CrossOrigin_ExternalReferences(out: [*]usize, capacity: usize) usize;
// ---- end lane: xorigin2 ----

// ---- lane: regexop ----
/// engine.regExpCreateCheck: RegExpCreate(pattern, "v" or "vi") in
/// `matcher`'s utility context (a new context for the call when null), the
/// regexp cached for v8_RegExpBuiltinExecCaptures. 1 compiled, -1 it threw
/// (a SyntaxError), -2 no context or string could be made, -3 terminating.
/// `pattern` is UTF-16 code units, lone surrogates kept. A native step.
pub extern fn v8_RegExpCreateCheck(isolate: *Isolate, matcher: ?*PatternMatcher, pattern: [*]const u16, pattern_len: c_int, ignore_case: bool) c_int;
/// engine.regExpBuiltinExecCaptures: RegExpBuiltinExec on that regexp. 1
/// matched: `out` is a malloc'd buffer of `out_len` bytes (free with
/// std.c.free) holding a u32 element count, then per element an i32 byte
/// length (-1: undefined) and its WTF-8 bytes, unaligned, native byte order.
/// 0 no match (or past the backtrack limit), -1 the pattern is invalid, -2
/// out of memory, -3 terminating. A native step.
pub extern fn v8_RegExpBuiltinExecCaptures(isolate: *Isolate, matcher: ?*PatternMatcher, pattern: [*]const u16, pattern_len: c_int, ignore_case: bool, input: [*]const u16, input_len: c_int, out: *?[*]u8, out_len: *usize) c_int;
// ---- end lane: regexop ----

// ---- lane: orb1 ----
/// engine.parseTextAsScript: ECMAScript ParseText(`source`, Script), the
/// source `source_len` bytes of UTF-8 (WTF-8), in `matcher`'s utility context
/// (a new context for the call when null). 1 a Parse Node; 0 a list of errors
/// (a SyntaxError, discarded); -2 no context or string could be made; -3 the
/// isolate is terminating. A native step.
pub extern fn v8_ParseTextAsScript(isolate: *Isolate, matcher: ?*PatternMatcher, source: [*]const u8, source_len: c_int) c_int;

/// engine.scriptStream*: one streaming parse (v8_wrapper.cpp
/// CraneScriptStream), OWNED: v8_ScriptStream_Delete, once its parse stopped
/// and its thread is joined - or it never ran.
pub const ScriptStream = opaque {};
/// A streaming parse in `isolate` (entered). `status`: 1 made; -1 busy (the
/// process's four slots are held); -2 out of memory.
pub extern fn v8_ScriptStream_New(isolate: *Isolate, status: *c_int) ?*ScriptStream;
/// The parse, start to stop, on its own thread - never the agent's.
pub extern fn v8_ScriptStream_Run(stream: *ScriptStream) void;
/// More text, copied. 1 queued (or dropped: the input ended); -2 out of memory.
pub extern fn v8_ScriptStream_Push(stream: *ScriptStream, data: [*]const u8, len: usize) c_int;
/// The input's end after what was queued; `drop_queued`: at once, the text V8
/// has not taken dropped (a cancel).
pub extern fn v8_ScriptStream_EndInput(stream: *ScriptStream, drop_queued: bool) void;
/// 0 parsing; 1 rejected; 2 ended.
pub extern fn v8_ScriptStream_State(stream: *ScriptStream) c_int;
/// Whether the parse stopped, waiting up to `ms` for it.
pub extern fn v8_ScriptStream_WaitReturned(stream: *ScriptStream, ms: u32) bool;
/// Once ended: 1 a Script; 0 a list of errors; -2 no context or string; -3
/// the isolate is terminating. A native step.
pub extern fn v8_ScriptStream_Finish(isolate: *Isolate, matcher: ?*PatternMatcher, stream: *ScriptStream, source: [*]const u8, source_len: c_int) c_int;
pub extern fn v8_ScriptStream_Delete(stream: *ScriptStream) void;
/// The process's slots held (tests).
pub extern fn v8_ScriptStream_SlotsInUse() c_int;
// ---- end lane: orb1 ----

// ---- lane: wasmweb1 (WebAssembly Web API 2: compileStreaming, instantiateStreaming) ----

/// One compilation V8 handed the embedder (v8_wrapper.cpp
/// CraneWasmResponseCompilation: the WasmStreaming). Deleted by
/// v8_WasmResponseCompilation_Finish and _Abort, exactly one of which ends it.
pub const WasmResponseCompilation = opaque {};
/// The WebAssembly streaming dispatcher: hand `source` (borrowed for the call)
/// and `compilation` (owned from here) to the host of `isolate`'s agent; false
/// when there is none, and the caller then rejects and deletes it.
pub const ProtocolWasmStreamingDispatch = *const fn (isolate: *Isolate, context: *Context, source: *Value, compilation: *WasmResponseCompilation) callconv(.c) bool;
/// The process's dispatcher: once, at process start (initializeEngine).
pub extern fn v8_SetProtocolWasmStreamingDispatcher(dispatch: ?ProtocolWasmStreamingDispatch) void;
/// Isolate::SetWasmStreamingCallback: every context made in `isolate` from then
/// on has WebAssembly.compileStreaming and instantiateStreaming.
pub extern fn v8_Isolate_SetProtocolWasmStreaming(isolate: *Isolate) void;
/// WasmStreaming::OnBytesReceived; `bytes` copied.
pub extern fn v8_WasmResponseCompilation_Append(compilation: *WasmResponseCompilation, bytes: [*]const u8, length: usize) void;
/// WasmStreaming::SetUrl (a non-empty `url`) and Finish; deletes `compilation`.
pub extern fn v8_WasmResponseCompilation_Finish(compilation: *WasmResponseCompilation, url: [*]const u8, url_length: usize) void;
/// WasmStreaming::Abort with `reason` (borrowed) or none; deletes `compilation`.
pub extern fn v8_WasmResponseCompilation_Abort(compilation: *WasmResponseCompilation, reason: ?*Value) void;
// ---- lane: cdpw (the agent's inspector: engine section 4.2b) ----
/// THE agent's inspector (v8_wrapper.cpp, CraneInspector): its V8Inspector -
/// one per isolate - and the client V8 asks. Owned by
/// protocol_inspector.Inspector, on the agent's record; deleted at the agent's
/// end, after its last microtask checkpoint and before its isolate is
/// disposed. Used only on the agent's own thread, with its isolate entered.
pub const Inspector = opaque {};
/// One host session of the agent's inspector (CraneInspectorSession).
pub const InspectorSession = opaque {};
/// A UTF-8 message out of the inspector, BORROWED for the call.
pub const InspectorSend = *const fn (host: ?*anyopaque, utf8: [*]const u8, length: usize) callconv(.c) void;
/// CraneInspectorHooks, field for field.
pub const InspectorHooks = extern struct {
    host: ?*anyopaque,
    run_if_waiting: ?*const fn (host: ?*anyopaque, group: c_int) callconv(.c) void,
    run_message_loop_on_pause: ?*const fn (host: ?*anyopaque, group: c_int) callconv(.c) void,
    quit_message_loop_on_pause: ?*const fn (host: ?*anyopaque) callconv(.c) void,
    /// BORROWED: the realm record's own context handle.
    default_context: ?*const fn (host: ?*anyopaque, group: c_int) callconv(.c) ?*Context,
    /// valueSubtype for a platform object's instance: STATIC NUL-terminated
    /// UTF-8, or null.
    value_subtype: ?*const fn (host: ?*anyopaque, instance: *anyopaque) callconv(.c) ?[*:0]const u8,
    /// descriptionForValueSubtype: UTF-8 written into `buffer` (at most
    /// `capacity` bytes); its length, 0 for none.
    description: ?*const fn (host: ?*anyopaque, instance: *anyopaque, buffer: [*]u8, capacity: usize) callconv(.c) usize,
};
pub extern fn v8_Inspector_New(isolate: *Isolate) ?*Inspector;
pub extern fn v8_Inspector_Delete(inspector: ?*Inspector) void;
pub extern fn v8_Inspector_SetHooks(inspector: *Inspector, hooks: ?*const InspectorHooks) void;
/// contextCreated for `context` (BORROWED) in `group`; its execution context
/// id, 0 on failure. `name`, `origin` and `aux` UTF-8, BORROWED.
pub extern fn v8_Inspector_ContextCreated(inspector: *Inspector, context: *Context, group: c_int, name: [*]const u8, name_length: usize, origin: [*]const u8, origin_length: usize, aux: [*]const u8, aux_length: usize) c_int;
pub extern fn v8_Inspector_ContextDestroyed(inspector: *Inspector, context_id: c_int) void;
pub extern fn v8_Inspector_ResetGroup(inspector: *Inspector, group: c_int) void;
pub extern fn v8_Inspector_DetachContexts(inspector: *Inspector) void;
pub extern fn v8_Inspector_GroupOf(inspector: *Inspector, context_id: c_int) c_int;
pub extern fn v8_Inspector_CanDispatch(method: [*]const u8, length: usize) bool;
/// Runtime.exceptionThrown for `exception` (BORROWED; null: undefined) in
/// `context`. Its stack: an object exception's own, else `stack`'s (a copy;
/// BORROWED) - whose top frame then gives the URL, line, column and script
/// when `url` is empty - else the current one.
pub extern fn v8_Inspector_ExceptionThrown(inspector: *Inspector, context: *Context, exception: ?*Value, message: [*]const u8, message_length: usize, detailed_message: [*]const u8, detailed_message_length: usize, url: [*]const u8, url_length: usize, line: c_uint, column: c_uint, stack: ?*const InspectorStack) c_uint;
/// A captured JavaScript stack (v8_inspector::V8StackTrace).
pub const InspectorStack = opaque {};
/// The current stack as the inspector captures one; OWNED (null outside
/// script or on failure) - free with v8_InspectorStack_Delete.
pub extern fn v8_Inspector_CaptureStack(inspector: *Inspector) ?*InspectorStack;
pub extern fn v8_InspectorStack_Delete(stack: ?*InspectorStack) void;
pub extern fn v8_Inspector_ExceptionRevoked(inspector: *Inspector, context: *Context, exception_id: c_uint, message: [*]const u8, length: usize) void;
/// The current stack as CDP's Runtime.StackTrace JSON, to `sink`; false outside script.
pub extern fn v8_Inspector_StackTrace(inspector: *Inspector, max_frames: c_uint, sink: InspectorSend, sink_host: ?*anyopaque) bool;
pub extern fn v8_InspectorSession_New(inspector: *Inspector, group: c_int, send: InspectorSend, host: ?*anyopaque) ?*InspectorSession;
pub extern fn v8_InspectorSession_Delete(session: ?*InspectorSession) void;
/// A session made from a saved state (V8Inspector::connect's savedState: CBOR
/// bytes, BORROWED for the call).
pub extern fn v8_InspectorSession_NewWithState(inspector: *Inspector, group: c_int, send: InspectorSend, host: ?*anyopaque, state: [*]const u8, state_length: usize) ?*InspectorSession;
/// The session's state (V8InspectorSession::state()), handed to `sink`
/// (BORROWED for the call).
pub extern fn v8_InspectorSession_State(session: *InspectorSession, sink: *const fn (host: ?*anyopaque, bytes: [*]const u8, length: usize) callconv(.c) void, host: ?*anyopaque) void;
pub extern fn v8_InspectorSession_Dispatch(session: *InspectorSession, json: [*]const u8, length: usize) void;
/// `value` (BORROWED) of context `context_id` as the session's RemoteObject:
/// the Runtime.evaluate response's JSON to `sink`.
pub extern fn v8_InspectorSession_Wrap(session: *InspectorSession, context_id: c_int, value: *Value, group: [*]const u8, group_length: usize, sink: InspectorSend, sink_host: ?*anyopaque) bool;
/// The value the object id names (a new Global the caller owns), and its
/// context's Crane id in `context_key`; null when it names nothing.
pub extern fn v8_InspectorSession_Unwrap(session: *InspectorSession, object_id: [*]const u8, length: usize, context_key: *?*anyopaque) ?*Value;
/// Like v8_InspectorSession_Unwrap, also sending any non-empty objectGroup to `group_sink`.
pub extern fn v8_InspectorSession_UnwrapWithGroup(session: *InspectorSession, object_id: [*]const u8, length: usize, context_key: *?*anyopaque, group_sink: InspectorSend, group_host: ?*anyopaque) ?*Value;
/// Resolve an event listener callback to its effective callable (unwrapping
/// bound functions and `.handleEvent` on objects) and its script id + 0-based
/// line/column. Returns a new Global<Value> the caller owns, or null.
pub extern fn v8_Function_InspectorLocation(context: *Context, callback: *Value, script_id_out: *i32, line_out: *i32, column_out: *i32) ?*Value;
pub extern fn v8_InspectorSession_ReleaseObjectGroup(session: *InspectorSession, group: [*]const u8, length: usize) void;
/// Keep V8's own console object of `context` (BORROWED) before the Console
/// Standard's namespace replaces it (engine.inspectorConsoleMessage).
pub extern fn v8_Context_KeepEngineConsole(context: *Context) void;
/// V8's own console[method](...args) in `context`; every handle BORROWED.
pub extern fn v8_Context_EngineConsoleCall(context: *Context, method: [*]const u8, method_length: usize, args: [*]const *Value, count: usize) void;
// ---- end lane: cdpw ----
// ---- lane: console1 (engine.evaluateReplScript) ----
/// An agent's console session (v8_wrapper.cpp, CraneReplSession): one session
/// of the agent's inspector per context group it evaluates in, through which
/// console input is evaluated in REPL mode. Owned by the agent's AgentRecord
/// (protocol_repl.Session); deleted at the agent's end, before the agent's
/// inspector. Used only on the agent's own thread, with its isolate entered.
pub const ReplSession = opaque {};
/// What a response of the session came to: `kind` 0 completed (`value` the
/// completion value), 1 threw (`value` the exception; `incomplete` when it is
/// the SyntaxError of input that ended too soon), 2 failed (`value` null).
/// `value` is a new Global the callee owns.
pub const ReplOutcome = *const fn (host: ?*anyopaque, call_id: c_int, kind: c_int, value: ?*Value, incomplete: bool) callconv(.c) void;
pub extern fn v8_ReplSession_New(inspector: *Inspector, outcome: ReplOutcome, host: ?*anyopaque) ?*ReplSession;
pub extern fn v8_ReplSession_Delete(session: ?*ReplSession) void;
/// Dispatch one DevTools protocol message (ASCII JSON) to the session's V8
/// session of `group`.
pub extern fn v8_ReplSession_Dispatch(session: *ReplSession, group: c_int, json: [*]const u8, length: usize) void;
// ---- end lane: console1 ----
// ---- lane: oarray2 (WebIDL 3.10 observable array exotic objects) ----
/// WebIDL "create an observable array exotic object" in `context`'s realm: an
/// Array target, a null-prototype handler with the eight `traps` (in order:
/// defineProperty, deleteProperty, get, getOwnPropertyDescriptor, has,
/// ownKeys, preventExtensions, set), each made with `state` as its data.
/// The Proxy, OWNED (a new Global); null on failure.
pub extern fn v8_ObservableArray_New(context: *Context, state: ?*anyopaque, traps: *const [8]FunctionCallback) ?*Object;
/// The state a trap was made with; no handle.
pub extern fn v8_ObservableArray_State(info: *const FunctionCallbackInfo) ?*anyopaque;
/// Argument `arg` as a key: 2 "length", 1 an array index (WebIDL 3.9.7; in
/// `index`), 0 anything else. No handle.
pub extern fn v8_ObservableArray_Key(info: *const FunctionCallbackInfo, arg: c_int, index: *u32) c_int;
/// A trap's fall-through to its target's internal method - [[Get]](P,
/// Receiver), [[Set]](P, V, Receiver), [[HasProperty]](P), [[Delete]](P),
/// [[GetOwnProperty]](P) - answered into the return slot (nothing set on a
/// throw). `forward_receiver`: the trap's Receiver, else the target.
pub extern fn v8_ObservableArray_TargetGet(info: *const FunctionCallbackInfo, forward_receiver: bool) void;
pub extern fn v8_ObservableArray_TargetSet(info: *const FunctionCallbackInfo, forward_receiver: bool) void;
pub extern fn v8_ObservableArray_TargetHas(info: *const FunctionCallbackInfo) void;
pub extern fn v8_ObservableArray_TargetDelete(info: *const FunctionCallbackInfo) void;
pub extern fn v8_ObservableArray_TargetGetOwnPropertyDescriptor(info: *const FunctionCallbackInfo) void;
/// The getOwnPropertyDescriptor trap's descriptors for "length" (`length`)
/// and for the value at `index` of `list` (the backing list's Array).
pub extern fn v8_ObservableArray_ReturnLengthDescriptor(info: *const FunctionCallbackInfo, length: u32) void;
pub extern fn v8_ObservableArray_ReturnElementDescriptor(info: *const FunctionCallbackInfo, list: *Array, index: u32) void;
/// The ownKeys trap's list for a backing list of `length` values.
pub extern fn v8_ObservableArray_ReturnOwnKeys(info: *const FunctionCallbackInfo, length: u32) void;
/// "Set the length" steps 1-3 for `value` (or argument `arg` when `value` is
/// null): the length in `out`; false with an exception pending.
pub extern fn v8_ObservableArray_ToLength(info: *const FunctionCallbackInfo, arg: c_int, value: ?*Value, out: *u32) bool;
/// The attribute setter's store: `list` becomes exactly the `count`
/// `values` (BORROWED), in one engine call. False if it could not be written.
pub extern fn v8_ObservableArray_AssignList(list: *Array, values: [*]const *Value, count: u32) bool;
/// What the defineProperty trap's step 2 converted, for a "length" or index
/// key. `value` is a new Global the caller owns (null: no [[Value]]). The
/// C++ struct of the same name has this layout (a test pins its size).
pub const ObservableArrayDescriptor = extern struct {
    value: ?*Value = null,
    is_accessor: bool = false,
    has_value: bool = false,
    has_writable: bool = false,
    writable: bool = false,
    has_enumerable: bool = false,
    enumerable: bool = false,
    has_configurable: bool = false,
    configurable: bool = false,
};
pub extern fn v8_ObservableArrayDescriptor_Size() usize;
/// The defineProperty trap's step 2 (ToPropertyDescriptor; `own_fields`
/// reads the descriptor object's own fields), then step 5 for `key_kind` 0.
/// 0: an exception is pending; 1: `out` holds the descriptor; 2: the result
/// is set.
pub extern fn v8_ObservableArray_DefineProperty(info: *const FunctionCallbackInfo, key_kind: c_int, own_fields: bool, out: *ObservableArrayDescriptor) c_int;
// ---- end lane: oarray2 ----

// ---- lane: docfast1 ----
// Cached Window accessors and Document named shadows (GitHub #556, #559;
// v8_wrapper.cpp's lane docfast1 block).

/// v8_Object_SetAccessorPropertyChecked with a getter V8 never calls for a
/// property read (FunctionTemplate::NewWithCache): the holder's private
/// `cache_key` answers it, and must be set before any script runs.
pub extern fn v8_Object_SetCachedAccessorPropertyChecked(
    object: *Object,
    context: *Context,
    name: *String,
    getter: FunctionCallback,
    setter: ?FunctionCallback,
    getter_accepts_any_receiver: bool,
    setter_accepts_any_receiver: bool,
    attributes: c_int,
    cache_key: [*]const u8,
    cache_key_len: c_int,
) bool;
/// Whether `context`'s global proxy is attached to `context`'s own global
/// object: false once a navigation handed it on, or detached it.
pub extern fn v8_Context_GlobalIsAttached(context: *Context) bool;
/// The private `key` of `context`'s global object set to `value` (BORROWED),
/// or to undefined for null: what a cached Window accessor answers. 1 set; 0
/// nothing set, the global proxy not being attached to `context`'s global
/// (v8_Context_GlobalIsAttached); -1 failed.
pub extern fn v8_Context_SetGlobalPrivate(context: *Context, key: [*]const u8, key_len: c_int, value: ?*Value) c_int;
/// `wrapper`'s own named shadow `name` (ASCII) made to agree with `present`:
/// 1 changed, 0 nothing to do, -1 failed.
pub extern fn v8_Object_SyncNamedShadow(wrapper: *Object, name: [*]const u8, name_len: c_int, present: bool, getter: AccessorNameGetterCallback) c_int;
/// A stale named shadow's read: the holder's prototype chain's value of `name`.
pub extern fn v8_PropertyCallbackInfo_ReturnPrototypeChainValue(info: *const PropertyCallbackInfo, name: [*]const u8, name_len: c_int) void;
// ---- end lane: docfast1 ----
