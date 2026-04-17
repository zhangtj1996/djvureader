cmake_minimum_required(VERSION 3.4.1)
project(djvu_reader)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

add_compile_options(-Wall -Wno-unused-parameter -fno-rtti)

include_directories(${CMAKE_CURRENT_SOURCE_DIR}/include)
include_directories(D:/workspace/DjVuLibre-src/djvulibre-3.5.29/djvulibre-3.5.29)

set(OHOS_SDK_NATIVE "D:/Users/lenovo/AppData/Local/Huawei/DevEco Studio/sdk/default/openharmony/native")

set(LOCAL_LIB_DIR ${CMAKE_CURRENT_SOURCE_DIR}/../../../libs/arm64-v8a)
set(LIBDJVU_PATH ${LOCAL_LIB_DIR}/libdjvu.so)

# =====================================================================
# DjVuLibre 集成说明
# =====================================================================
# 此模块使用 HarmonyOS NAPI 与 DjVuLibre (ddjvu) 库进行交互
#
# 依赖: entry/libs/arm64-v8a/libdjvu.so
# =====================================================================

add_library(libdjvu SHARED IMPORTED)
set_target_properties(libdjvu PROPERTIES
    IMPORTED_LOCATION ${LIBDJVU_PATH}
)

add_library(djvu_native SHARED ${CMAKE_CURRENT_SOURCE_DIR}/djvu_decoder.cpp)

target_link_libraries(djvu_native
    PUBLIC
    ${OHOS_SDK_NATIVE}/sysroot/usr/lib/aarch64-linux-ohos/libace_napi.z.so
    ${OHOS_SDK_NATIVE}/sysroot/usr/lib/aarch64-linux-ohos/libhilog_ndk.z.so
    libdjvu
)

set_target_properties(djvu_native PROPERTIES
    BUILD_RPATH "$ORIGIN/../libs/arm64-v8a"
    INSTALL_RPATH "$ORIGIN/../libs/arm64-v8a"
)
