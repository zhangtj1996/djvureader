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

# 查找系统库
find_library(LOG_LIB hilog)
find_library(ACE_NDK_lib ace_ndk)
find_library(NAPI_LIB napi)

# 源文件
set(NATIVE_SRC
    djvu_decoder.cpp
)

# 创建共享库
add_library(djvu_native SHARED ${NATIVE_SRC})

# 链接系统库
target_link_libraries(djvu_native
    PUBLIC
    ${LOG_LIB}
    ${ACE_NDK_lib}
    ${NAPI_LIB}
)