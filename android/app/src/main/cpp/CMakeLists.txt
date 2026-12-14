cmake_minimum_required(VERSION 3.22.1)
project(mdosbox_bridge)

add_library(mdosbox_bridge SHARED
    dosbox_bridge.cpp
)

find_library(log-lib log)
find_library(dl-lib dl)

target_link_libraries(mdosbox_bridge
    ${log-lib}
    ${dl-lib}
)
