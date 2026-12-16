cmake_minimum_required(VERSION 3.22.1)

project("crane-jni")

# C++ standard
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# The pre-built platform backend library (`zig build lib`, include/crane_platform.h),
# placed in src/main/jniLibs/{abi}/libcrane_platform.so
find_library(
    crane-platform-lib
    crane_platform
    PATHS ${CMAKE_SOURCE_DIR}/../jniLibs/${ANDROID_ABI}
)

# Crane's host API (include/crane.h: Browsers, tabs, evaluation), libcrane.a,
# placed in src/main/jniLibs/{abi}/libcrane.a. Not built for Android yet: the
# engine links nothing for a phone target (Android and iOS are paused until an
# engine for them lands).
find_library(
    crane-lib
    crane
    PATHS ${CMAKE_SOURCE_DIR}/../jniLibs/${ANDROID_ABI}
)

# JNI bridge source files
set(JNI_SOURCES
    jni_bridge.cpp
    callback_bridge.cpp
)

# JNI bridge library
add_library(
    crane-jni
    SHARED
    ${JNI_SOURCES}
)

# Include directories
target_include_directories(
    crane-jni
    PRIVATE
    ${CMAKE_SOURCE_DIR}                          # For jni_bridge.h
    ${CMAKE_SOURCE_DIR}/../../../../../../include # For crane.h and crane_platform.h
)

# Link against Crane's libraries and the Android log library
target_link_libraries(
    crane-jni
    ${crane-platform-lib}
    ${crane-lib}
    log
)

# Compiler warnings
target_compile_options(
    crane-jni
    PRIVATE
    -Wall
    -Wextra
    -Werror=return-type
)
