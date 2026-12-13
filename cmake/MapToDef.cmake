# MapToDef.cmake
#
# Pure-CMake equivalent of scripts/map-to-def: converts a GNU linker version
# script (.map) into an MSVC Module-Definition (.def) file without requiring Python.
#
# Usage:
#   cmake -DINPUT=<file.map> -DVERSION=<soname_version> -DOUTPUT=<file.def> -P MapToDef.cmake

if(NOT DEFINED INPUT OR NOT DEFINED VERSION OR NOT DEFINED OUTPUT)
    message(FATAL_ERROR "MapToDef.cmake requires -DINPUT=... -DVERSION=... -DOUTPUT=...")
endif()

cmake_path(GET INPUT STEM _lib_stem)
string(REGEX REPLACE "^([0-9]+).*$" "\\1" _major_version "${VERSION}")

file(STRINGS "${INPUT}" _lines REGEX "^[ \t]+r?xkb_[^;]+;")
set(_symbols "")
foreach(_line IN LISTS _lines)
    if(_line MATCHES "^[ \t]+(r?xkb_[^; \t]+)[ \t]*;")
        list(APPEND _symbols "${CMAKE_MATCH_1}")
    endif()
endforeach()
list(REMOVE_DUPLICATES _symbols)
list(SORT _symbols)

set(_out "LIBRARY ${_lib_stem}-${_major_version}\nEXPORTS\n")
foreach(_sym IN LISTS _symbols)
    string(APPEND _out "\t${_sym}\n")
endforeach()

file(WRITE "${OUTPUT}" "${_out}")
