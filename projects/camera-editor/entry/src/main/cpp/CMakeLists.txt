# entry/src/main/cpp/CMakeLists.txt
cmake_minimum_required(VERSION 3.5.0)
project(camera_editor)

set(NATIVERENDER_ROOT_PATH ${CMAKE_CURRENT_SOURCE_DIR})
include_directories(${NATIVERENDER_ROOT_PATH})

add_library(imagefilter SHARED napi_init.cpp)

target_link_libraries(imagefilter PUBLIC
    libace_napi.z.so
    libhilog_ndk.z.so
    libpixelmap.so
    libnative_effect.so)
