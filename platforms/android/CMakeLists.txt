cmake_minimum_required(VERSION 3.22.1)
project(basis C)
if(NOT ANDROID OR NOT ANDROID_ABI MATCHES "^(arm64-v8a|x86_64)$")
    message(FATAL_ERROR "Expected an Android arm64-v8a or x86_64 target")
endif()
set(runtime "${MOON_HOME}/lib/runtime")
set(entry "${CMAKE_CURRENT_SOURCE_DIR}/../../src/button_native")
add_library(basis SHARED
    "${SAMPLE_DIR}/button_native.c"
    "${runtime}/runtime.c" "${runtime}/env.c" "${runtime}/utf.c" "${runtime}/backtrace.c"
    "${entry}/stub.c" ../shared/basis.c ../shared/editor.c ../shared/canvas.c bridge.c)
target_include_directories(basis PRIVATE "${MOON_HOME}/include" "${entry}" ../shared "${SAMPLE_DIR}/jni")
target_compile_definitions(basis PRIVATE
    BASIS_CANVAS=${BASIS_CANVAS} BASIS_EDITOR=${BASIS_EDITOR} BASIS_EDITOR_REPLAY=${BASIS_EDITOR_REPLAY})
target_compile_options(basis PRIVATE -fwrapv -fno-strict-aliasing -ffp-contract=off)
set_source_files_properties("${SAMPLE_DIR}/button_native.c" PROPERTIES COMPILE_OPTIONS "-Wno-unused-value")
set_source_files_properties("${entry}/stub.c" ../shared/basis.c ../shared/editor.c ../shared/canvas.c bridge.c
    PROPERTIES COMPILE_OPTIONS "-std=c11;-Wall;-Wextra;-Werror;-Wswitch-enum")
target_link_options(basis PRIVATE -Wl,--no-undefined -Wl,-z,max-page-size=16384)
target_link_libraries(basis PRIVATE m)
