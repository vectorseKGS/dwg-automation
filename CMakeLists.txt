cmake_minimum_required(VERSION 3.16)
project(dwg_automation CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

list(APPEND CMAKE_MODULE_PATH "${CMAKE_SOURCE_DIR}/cmake")
include(FindODA)

add_executable(dwg_automation src/main.cpp)

if(ODA_SDK_FOUND)
    target_link_libraries(dwg_automation PRIVATE ODA::SDK)

    add_executable(read_dwg src/read_dwg.cpp)
    target_link_libraries(read_dwg PRIVATE ODA::ExServices)
    # ODA's own kit is built against C++17; match it for ODA-touching
    # targets to avoid header behavior/ABI drift from the prebuilt .so.
    set_target_properties(read_dwg oda_ex_services PROPERTIES
        CXX_STANDARD 17
        CXX_STANDARD_REQUIRED ON)
endif()
