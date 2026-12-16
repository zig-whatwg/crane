/**
 * @file jni_bridge.cpp
 * @brief JNI bridge between Kotlin and Crane's C libraries
 */

#include <jni.h>
#include <string>
#include <android/log.h>

// Include Crane's C headers: the platform backend's, and the host API's
// (Browsers, tabs, evaluation)
extern "C" {
#include "crane.h"
#include "crane_platform.h"
}

#define LOG_TAG "Crane-JNI"
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, LOG_TAG, __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, LOG_TAG, __VA_ARGS__)

extern "C" {

// ============================================================================
// Version Functions
// ============================================================================

JNIEXPORT jint JNICALL
Java_com_crane_internal_JNIBridge_expectedVersion(JNIEnv *env, jclass clazz) {
    return static_cast<jint>(crane_platform_expected_version());
}

// ============================================================================
// Platform Lifecycle
// ============================================================================

JNIEXPORT jlong JNICALL
Java_com_crane_internal_JNIBridge_platformCreate(JNIEnv *env, jclass clazz) {
    crane_platform_t* platform = crane_platform_create();
    if (platform == nullptr) {
        LOGE("Failed to create platform");
        return 0;
    }
    LOGI("Platform created: %p", platform);
    return reinterpret_cast<jlong>(platform);
}

JNIEXPORT void JNICALL
Java_com_crane_internal_JNIBridge_platformDestroy(JNIEnv *env, jclass clazz, jlong handle) {
    if (handle == 0) return;
    
    auto* platform = reinterpret_cast<crane_platform_t*>(handle);
    LOGI("Destroying platform: %p", platform);
    crane_platform_destroy(platform);
}

JNIEXPORT jboolean JNICALL
Java_com_crane_internal_JNIBridge_platformHasCapability(
    JNIEnv *env, jclass clazz, jlong handle, jint capability
) {
    if (handle == 0) return JNI_FALSE;
    
    auto* platform = reinterpret_cast<crane_platform_t*>(handle);
    return crane_platform_has_capability(platform, static_cast<uint8_t>(capability)) 
        ? JNI_TRUE : JNI_FALSE;
}

// ============================================================================
// Context Lifecycle
// ============================================================================
//
// A context is a Browser with one tab, made through include/crane.h (GitHub
// #519: crane.h replaced the whatwg_context_* calls whatwg.h declared and no
// library exported). The Browser runs its event loop on a thread of its own,
// so the context has none to run or step. The platform handle is checked but
// not handed on: a Browser takes no platform backend.

namespace {

struct CraneJniContext {
    crane_browser_t* browser;
    crane_tab_id tab;
};

}  // namespace

JNIEXPORT jlong JNICALL
Java_com_crane_internal_JNIBridge_contextCreate(JNIEnv *env, jclass clazz, jlong platformHandle) {
    if (platformHandle == 0) return 0;

    // Idempotent: the first call starts the process's engine.
    if (crane_process_init(nullptr) != CRANE_OK) {
        LOGE("Failed to start Crane's process");
        return 0;
    }
    crane_browser_t* browser = nullptr;
    if (crane_browser_create(nullptr, &browser) != CRANE_OK || browser == nullptr) {
        LOGE("Failed to create a Browser");
        return 0;
    }
    crane_tab_id tab = 0;
    if (crane_tab_create(browser, nullptr, false, &tab) != CRANE_OK) {
        LOGE("Failed to create a tab");
        crane_browser_destroy(browser);
        return 0;
    }
    auto* context = new CraneJniContext{browser, tab};
    LOGI("Context created: %p", context);
    return reinterpret_cast<jlong>(context);
}

JNIEXPORT void JNICALL
Java_com_crane_internal_JNIBridge_contextDestroy(JNIEnv *env, jclass clazz, jlong handle) {
    if (handle == 0) return;

    auto* context = reinterpret_cast<CraneJniContext*>(handle);
    LOGI("Destroying context: %p", context);
    crane_browser_destroy(context->browser);
    delete context;
}

JNIEXPORT jstring JNICALL
Java_com_crane_internal_JNIBridge_contextEvaluate(
    JNIEnv *env, jclass clazz, jlong handle, jstring script
) {
    if (handle == 0 || script == nullptr) return nullptr;

    auto* context = reinterpret_cast<CraneJniContext*>(handle);
    const char* scriptCStr = env->GetStringUTFChars(script, nullptr);
    size_t scriptLen = env->GetStringUTFLength(script);

    crane_evaluate_result_t result = {};
    crane_status status = crane_tab_evaluate(
        context->browser,
        context->tab,
        scriptCStr,
        scriptLen,
        0,
        &result
    );

    env->ReleaseStringUTFChars(script, scriptCStr);

    if (status != CRANE_OK || result.exception || result.json == nullptr) {
        LOGE("Script evaluation failed with status: %d", static_cast<int>(status));
        crane_evaluate_result_free(&result);
        return nullptr;
    }

    // The completion value as a WebDriver BiDi script.RemoteValue, in JSON.
    jstring value = env->NewStringUTF(result.json);
    crane_evaluate_result_free(&result);

    return value;
}

// ============================================================================
// VTable Setup (Clipboard)
// ============================================================================

JNIEXPORT void JNICALL
Java_com_crane_internal_JNIBridge_setClipboardVTable(
    JNIEnv *env, jclass clazz, jlong handle,
    jobject readTextCallback, jobject writeTextCallback
) {
    if (handle == 0) return;
    
    // VTable setup would store the callbacks and create C function pointers
    // that call back into Java/Kotlin
    // This requires storing JNIEnv and jobject references properly
    
    LOGI("Clipboard VTable set (stub)");
}

// ============================================================================
// VTable Setup (Timer)
// ============================================================================

JNIEXPORT void JNICALL
Java_com_crane_internal_JNIBridge_setTimerVTable(
    JNIEnv *env, jclass clazz, jlong handle,
    jobject setTimeoutCallback, jobject setIntervalCallback,
    jobject clearTimeoutCallback, jobject clearIntervalCallback
) {
    if (handle == 0) return;
    
    LOGI("Timer VTable set (stub)");
}

} // extern "C"
