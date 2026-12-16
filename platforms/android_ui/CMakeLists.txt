cmake_minimum_required(VERSION 3.22.1)
project(basis_ui C)
if(NOT ANDROID OR NOT ANDROID_ABI MATCHES "^(arm64-v8a|x86_64)$")
    message(FATAL_ERROR "Expected an Android arm64-v8a or x86_64 target")
endif()
set(runtime "${MOON_HOME}/lib/runtime")
set(entry "${CMAKE_CURRENT_SOURCE_DIR}/../../src/ui_native")
add_library(basis_ui SHARED
    "${UI_NATIVE_DIR}/ui_native.c"
    "${runtime}/runtime.c"
    "${runtime}/env.c"
    "${runtime}/utf.c"
    "${runtime}/backtrace.c"
    "${entry}/stub.c"
    ../shared/basis_text_pool.c
    ../shared/basis_ui_wire.c
    ../shared/basis_ui_canvas.c
    bridge_ui.c)
target_include_directories(basis_ui PRIVATE
    "${MOON_HOME}/include"
    "${entry}"
    ../shared
    "${UI_NATIVE_DIR}/jni")
target_compile_options(basis_ui PRIVATE -fwrapv -fno-strict-aliasing -ffp-contract=off)
set_source_files_properties("${UI_NATIVE_DIR}/ui_native.c" PROPERTIES COMPILE_OPTIONS "-Wno-unused-value")
set_source_files_properties(
    "${entry}/stub.c"
    ../shared/basis_text_pool.c
    ../shared/basis_ui_wire.c
    ../shared/basis_ui_canvas.c
    bridge_ui.c
    PROPERTIES COMPILE_OPTIONS "-std=c11;-Wall;-Wextra;-Werror;-Wswitch-enum")
target_link_options(basis_ui PRIVATE -Wl,--no-undefined -Wl,-z,max-page-size=16384)
target_link_libraries(basis_ui PRIVATE m)
