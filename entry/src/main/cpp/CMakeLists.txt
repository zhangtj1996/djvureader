# Native 层构建配置

# 设置最小 CMake 版本
cmake_minimum_required(VERSION 3.4.1)
project(djvu_reader)

# 设置 C++ 标准
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# 添加编译选项
add_compile_options(-Wall -Wno-unused-parameter)

# 包含头文件目录
include_directories(${CMAKE_CURRENT_SOURCE_DIR}/include)

# ========== 集成 DjVuLibre ==========

# 下载 DjVuLibre 源码
include(FetchContent)

FetchContent_Declare(
    djvulibre
    URL https://sourceforge.net/projects/djvu/files/DjVuLibre/3.5.28/djvulibre-3.5.28.tar.gz
    DOWNLOAD_EXTRACT_TIMESTAMP TRUE
)

# 配置 DjVuLibre 编译选项
set(BUILD_SHARED_LIBS OFF CACHE BOOL "" FORCE)
set(BUILD_TESTING OFF CACHE BOOL "" FORCE)
set(BUILD_EXAMPLES OFF CACHE BOOL "" FORCE)
set(WITH_MUJSSG OFF CACHE BOOL "" FORCE)
set(WITH_BZZWOLF OFF CACHE BOOL "" FORCE)
set(WITH_IJS OFF CACHE BOOL "" FORCE)
set(WITH_LIBJPEG ON CACHE BOOL "" FORCE)
set(WITH_LIBTIFF OFF CACHE BOOL "" FORCE)
set(WITH_PNG OFF CACHE BOOL "" FORCE)
set(WITH_QT OFF CACHE BOOL "" FORCE)

# 获取 DjVuLibre
FetchContent_MakeAvailable(djvulibre)

# 源文件
set(NATIVE_SRC
    djvu_decoder.cpp
)

# 创建共享库
add_library(djvu_native SHARED ${NATIVE_SRC})

# 链接 DjVuLibre
target_link_libraries(djvu_native
    PUBLIC
    DjVuLibre
    ace_ndk
    hilog_ndk
)

# 设置编译选项，确保能访问 DjVuLibre 头文件
target_include_directories(djvu_native
    PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/include
    ${djvulibre_SOURCE_DIR}/libdjvu
    ${djvulibre_BINARY_DIR}/libdjvu
)