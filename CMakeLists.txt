# CMake build for libxkbcommon, coexisting alongside Meson (meson.build / meson.options).
#
# Targets:
#   xkbcommon::xkbcommon        Core XKB keymap compiler, state machine, and compose library
#   xkbcommon::xkbcommon-x11    Optional X11/XCB XKB integration library (when XCB & XCB-XKB are available)
#   xkbcommon::xkbregistry      Optional XKB registry library (when XKBCOMMON_ENABLE_XKBREGISTRY=ON; needs libxml2)
#
# Options:
#   BUILD_SHARED_LIBS                              Build shared (ON) or static (OFF) libraries
#   XKBCOMMON_INSTALL                              Install libraries, headers, pkg-config files, and CMake package
#                                                  (defaults to PROJECT_IS_TOP_LEVEL)
#   XKBCOMMON_ENABLE_X11                           Build libxkbcommon-x11: AUTO (default), ON, or OFF
#                                                  (AUTO enables it when xcb >= 1.10 and xcb-xkb >= 1.10 are found)
#   XKBCOMMON_ENABLE_XKBREGISTRY                   Build libxkbregistry (requires LibXml2; default OFF)
#   XKBCOMMON_ENABLE_PARSER_AUTO_GENERATION        Regenerate src/xkbcomp/parser.{c,h} from parser.y with Bison >= 3.6
#                                                  (default OFF: uses the pregenerated parser shipped in the tree)
#   XKBCOMMON_XKB_CONFIG_ROOT                      Default XKB config root (mirrors -Dxkb-config-root)
#   XKBCOMMON_XKB_CONFIG_UNVERSIONED_EXTENSIONS_PATH  Unversioned XKB extensions directory
#   XKBCOMMON_XKB_CONFIG_VERSIONED_EXTENSIONS_PATH    Versioned XKB extensions directory
#   XKBCOMMON_XKB_CONFIG_EXTRA_PATH                Extra system-wide XKB data path (default <sysconfdir>/xkb)
#   XKBCOMMON_X_LOCALE_ROOT                        X locale directory for compose (default <datadir>/X11/locale)
#   XKBCOMMON_DEFAULT_RULES                        Default XKB ruleset (default "evdev")
#   XKBCOMMON_DEFAULT_MODEL                        Default XKB model (default "pc105")
#   XKBCOMMON_DEFAULT_LAYOUT                       Default XKB layout (default "us")
#   XKBCOMMON_DEFAULT_VARIANT                      Default XKB variant (default "")
#   XKBCOMMON_DEFAULT_OPTIONS                      Default XKB options (default "")
#   XKBCOMMON_XCB_INCLUDE_DIR                      Explicit include dir containing xcb/xcb.h & xcb/xkb.h (optional)
#   XKBCOMMON_XCB_LIBRARY                          Explicit path to libxcb (optional)
#   XKBCOMMON_XCB_XKB_LIBRARY                      Explicit path to libxcb-xkb (optional)

cmake_minimum_required(VERSION 3.27...4.3)

# Single source of truth for version: project() in meson.build.
file(READ "${CMAKE_CURRENT_LIST_DIR}/meson.build" _xkbcommon_meson_build)
if(NOT _xkbcommon_meson_build MATCHES "project\\([^)]*version[ \t]*:[ \t]*'(([0-9]+\\.[0-9]+\\.[0-9]+)(-[^']*)?)'")
    message(FATAL_ERROR "Could not read libxkbcommon version from meson.build")
endif()
set(_xkbcommon_version_full "${CMAKE_MATCH_1}")
set(_xkbcommon_version "${CMAKE_MATCH_2}")
unset(_xkbcommon_meson_build)

project(xkbcommon
    VERSION ${_xkbcommon_version}
    DESCRIPTION "XKB API common to servers and clients"
    HOMEPAGE_URL "https://xkbcommon.org/"
    LANGUAGES C)

if(NOT PROJECT_VERSION_MAJOR EQUAL 1)
    # xkbcommon 1.x.y produces lib*.so.0.x.y; a major version bump means an ABI break and new SONAMEs.
    message(FATAL_ERROR "We probably need to bump the SONAME of libxkbcommon")
endif()
set(_xkbcommon_soname_version "0.${PROJECT_VERSION_MINOR}.${PROJECT_VERSION_PATCH}")

include(CheckCCompilerFlag)
include(CheckCSourceCompiles)
include(CheckCSourceRuns)
include(CheckIncludeFile)
include(CheckSymbolExists)
include(CheckTypeSize)
include(CMakePackageConfigHelpers)
include(GNUInstallDirs)

# --- Options ---------------------------------------------------------------------------------------------------------

option(XKBCOMMON_INSTALL "Install libxkbcommon libraries, headers, pkg-config files, and CMake package"
       ${PROJECT_IS_TOP_LEVEL})
set(XKBCOMMON_ENABLE_X11 "AUTO" CACHE STRING
    "Build libxkbcommon-x11 (AUTO, ON, or OFF; AUTO enables when xcb and xcb-xkb are found)")
set_property(CACHE XKBCOMMON_ENABLE_X11 PROPERTY STRINGS AUTO ON OFF)
option(XKBCOMMON_ENABLE_XKBREGISTRY "Build libxkbregistry (requires LibXml2)" OFF)
option(XKBCOMMON_ENABLE_PARSER_AUTO_GENERATION
       "Regenerate src/xkbcomp/parser.{c,h} from parser.y using Bison >= 3.6 (OFF uses pregenerated files)" OFF)

set(XKBCOMMON_XKB_CONFIG_ROOT "" CACHE STRING
    "The XKB config root (defaults to xkeyboard-config install path or <datadir>/X11/xkb)")
set(XKBCOMMON_XKB_CONFIG_UNVERSIONED_EXTENSIONS_PATH "" CACHE STRING
    "Lookup path for system-wide XKB unversioned data extensions")
set(XKBCOMMON_XKB_CONFIG_VERSIONED_EXTENSIONS_PATH "" CACHE STRING
    "Lookup path for system-wide XKB versioned data extensions")
set(XKBCOMMON_XKB_CONFIG_EXTRA_PATH "" CACHE STRING
    "Extra lookup path for system-wide XKB data (defaults to <sysconfdir>/xkb)")
set(XKBCOMMON_X_LOCALE_ROOT "" CACHE STRING
    "The X locale root for compose (defaults to <datadir>/X11/locale)")

set(XKBCOMMON_DEFAULT_RULES "evdev" CACHE STRING "Default XKB ruleset")
set(XKBCOMMON_DEFAULT_MODEL "pc105" CACHE STRING "Default XKB model")
set(XKBCOMMON_DEFAULT_LAYOUT "us" CACHE STRING "Default XKB layout")
set(XKBCOMMON_DEFAULT_VARIANT "" CACHE STRING "Default XKB variant")
set(XKBCOMMON_DEFAULT_OPTIONS "" CACHE STRING "Default XKB options")

set(XKBCOMMON_XCB_INCLUDE_DIR "" CACHE PATH "Explicit include directory containing xcb/xcb.h and xcb/xkb.h")
set(XKBCOMMON_XCB_LIBRARY "" CACHE FILEPATH "Explicit path to libxcb")
set(XKBCOMMON_XCB_XKB_LIBRARY "" CACHE FILEPATH "Explicit path to libxcb-xkb")

# --- Compiler settings -----------------------------------------------------------------------------------------------

set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_C_EXTENSIONS OFF)
set(CMAKE_C_VISIBILITY_PRESET hidden)

set(_xkb_compile_options "")
if(CMAKE_C_COMPILER_FRONTEND_VARIANT STREQUAL "MSVC")
    list(APPEND _xkb_compile_options /W3 /utf-8 /wd4100 /wd4127)
else()
    list(APPEND _xkb_compile_options -Wall -Wextra)
    foreach(_flag IN ITEMS
        -fno-strict-aliasing
        -Wno-unused-parameter
        -Wno-missing-field-initializers
        -Wpointer-arith
        -Wmissing-declarations
        -Wformat=2
        -Wstrict-prototypes
        -Wmissing-prototypes
        -Wnested-externs
        -Wbad-function-cast
        -Wshadow
        -Wlogical-op
        -Wdate-time
        -Wwrite-strings
        -Wno-documentation-deprecated-sync
        -Wno-pedantic)
        string(MAKE_C_IDENTIFIER "XKBCOMMON_CC_HAS${_flag}" _flag_var)
        check_c_compiler_flag(${_flag} ${_flag_var})
        if(${_flag_var})
            list(APPEND _xkb_compile_options ${_flag})
        endif()
    endforeach()
endif()

# --- Optional dependencies -------------------------------------------------------------------------------------------

string(TOUPPER "${XKBCOMMON_ENABLE_X11}" _xkb_x11_mode)
set(_xkbcommon_built_x11 FALSE)
if(_xkb_x11_mode STREQUAL "AUTO")
    include("${CMAKE_CURRENT_LIST_DIR}/cmake/XkbcommonFindDeps.cmake")
    _xkbcommon_find_xcb()
    if(XKBCOMMON_XCB_FOUND)
        set(_xkbcommon_built_x11 TRUE)
    endif()
elseif(XKBCOMMON_ENABLE_X11)
    include("${CMAKE_CURRENT_LIST_DIR}/cmake/XkbcommonFindDeps.cmake")
    _xkbcommon_find_xcb()
    if(NOT XKBCOMMON_XCB_FOUND)
        message(FATAL_ERROR
            "X11 support requires xcb >= 1.10 and xcb-xkb >= 1.10 which were not found.\n"
            "You can disable X11 support with -DXKBCOMMON_ENABLE_X11=OFF.")
    endif()
    set(_xkbcommon_built_x11 TRUE)
endif()

set(_xkbcommon_built_xkbregistry FALSE)
if(XKBCOMMON_ENABLE_XKBREGISTRY)
    find_package(LibXml2 REQUIRED)
    set(_xkbcommon_built_xkbregistry TRUE)
endif()

# --- XKB data paths (mirrors meson.build) ----------------------------------------------------------------------------

find_package(PkgConfig QUIET)

# Legacy X11 config root (xkeyboard-config 2.* or <datadir>/X11/xkb).
set(_xkb_legacy_root "")
if(PKG_CONFIG_FOUND)
    foreach(_v IN ITEMS "-2" "")
        pkg_check_modules(_XKB_LEGACY_CFG QUIET "xkeyboard-config${_v}")
        if(_XKB_LEGACY_CFG_FOUND)
            pkg_get_variable(_xkb_legacy_root "xkeyboard-config${_v}" xkb_base)
            if(_xkb_legacy_root)
                break()
            endif()
        endif()
    endforeach()
endif()
if(NOT _xkb_legacy_root)
    set(_xkb_legacy_root "${CMAKE_INSTALL_FULL_DATADIR}/X11/xkb")
endif()

# xkeyboard-config root and extensions paths.
set(_xkeyboard_config_root "")
set(_xkeyboard_config_ver_major "")
set(_xkeyboard_config_ver_ext "")
set(_xkeyboard_config_unver_ext "")
if(PKG_CONFIG_FOUND)
    foreach(_v IN ITEMS 12 11 10 9 8 7 6 5 4 3 2)
        pkg_check_modules(_XKB_CFG_${_v} QUIET "xkeyboard-config-${_v}")
        if(_XKB_CFG_${_v}_FOUND)
            pkg_get_variable(_xkeyboard_config_root "xkeyboard-config-${_v}" xkb_root)
            string(REGEX REPLACE "^([0-9]+).*$" "\\1" _xkeyboard_config_ver_major "${_XKB_CFG_${_v}_VERSION}")
            pkg_get_variable(_xkeyboard_config_ver_ext "xkeyboard-config-${_v}" xkb_versioned_extensions_path)
            pkg_get_variable(_xkeyboard_config_unver_ext "xkeyboard-config-${_v}" xkb_unversioned_extensions_path)
            break()
        endif()
    endforeach()
    if(NOT _xkeyboard_config_root)
        pkg_check_modules(_XKB_CFG_OLD QUIET xkeyboard-config)
        if(_XKB_CFG_OLD_FOUND)
            pkg_get_variable(_xkeyboard_config_root xkeyboard-config xkb_base)
            string(REGEX REPLACE "^([0-9]+).*$" "\\1" _xkeyboard_config_ver_major "${_XKB_CFG_OLD_VERSION}")
        endif()
    endif()
endif()

set(_xkb_config_root "${XKBCOMMON_XKB_CONFIG_ROOT}")
if(NOT _xkb_config_root)
    if(_xkeyboard_config_root)
        set(_xkb_config_root "${_xkeyboard_config_root}")
    else()
        set(_xkb_config_root "${_xkb_legacy_root}")
    endif()
endif()

set(_xkb_unversioned_ext "${XKBCOMMON_XKB_CONFIG_UNVERSIONED_EXTENSIONS_PATH}")
if(NOT _xkb_unversioned_ext AND _xkeyboard_config_root)
    if(_xkeyboard_config_unver_ext)
        set(_xkb_unversioned_ext "${_xkeyboard_config_unver_ext}")
    elseif(_xkeyboard_config_ver_major AND _xkeyboard_config_root MATCHES "^(.*)-${_xkeyboard_config_ver_major}$")
        set(_xkb_unversioned_ext "${CMAKE_MATCH_1}.d")
    else()
        set(_xkb_unversioned_ext "${CMAKE_INSTALL_FULL_DATADIR}/xkeyboard-config.d")
    endif()
endif()

set(_xkb_versioned_ext "${XKBCOMMON_XKB_CONFIG_VERSIONED_EXTENSIONS_PATH}")
if(NOT _xkb_versioned_ext AND _xkeyboard_config_root)
    if(_xkeyboard_config_ver_ext)
        set(_xkb_versioned_ext "${_xkeyboard_config_ver_ext}")
    else()
        set(_xkb_versioned_ext "${_xkeyboard_config_root}.d")
    endif()
endif()

set(_xkb_config_extra "${XKBCOMMON_XKB_CONFIG_EXTRA_PATH}")
if(NOT _xkb_config_extra)
    set(_xkb_config_extra "${CMAKE_INSTALL_FULL_SYSCONFDIR}/xkb")
endif()

set(_xkb_localedir "${XKBCOMMON_X_LOCALE_ROOT}")
if(NOT _xkb_localedir)
    set(_xkb_localedir "${CMAKE_INSTALL_FULL_DATADIR}/X11/locale")
endif()

set(_xkbcommon_tool_path "${CMAKE_INSTALL_FULL_LIBEXECDIR}/xkbcommon")

# Normalize directory separators for C string literals on Windows hosts.
foreach(_path_var IN ITEMS
    _xkbcommon_tool_path
    _xkb_legacy_root
    _xkb_config_root
    _xkb_unversioned_ext
    _xkb_versioned_ext
    _xkb_config_extra
    _xkb_localedir)
    if(${_path_var})
        file(TO_CMAKE_PATH "${${_path_var}}" ${_path_var})
    endif()
endforeach()

# --- Platform probes & config.h --------------------------------------------------------------------------------------

if(CMAKE_SYSTEM_NAME STREQUAL "SunOS")
    set(_xkb_sys_ext_macro "__EXTENSIONS__")
    set(__EXTENSIONS__ 1)
    set(_GNU_SOURCE 0)
else()
    set(_xkb_sys_ext_macro "_GNU_SOURCE")
    set(_GNU_SOURCE 1)
    set(__EXTENSIONS__ 0)
endif()
set(_xkb_sys_ext_flag "-D${_xkb_sys_ext_macro}=1")

check_include_file(unistd.h XKBCOMMON_HAVE_UNISTD_H)
check_include_file(dirent.h XKBCOMMON_HAVE_DIRENT_H)

block(PROPAGATE
    XKBCOMMON_HAVE_MAX_ALIGN_T
    XKBCOMMON_HAVE___BUILTIN_EXPECT
    XKBCOMMON_HAVE_ATTR_COUNTED_BY
    XKBCOMMON_HAVE_EACCESS
    XKBCOMMON_HAVE_EUIDACCESS
    XKBCOMMON_HAVE_MMAP
    XKBCOMMON_HAVE_MKOSTEMP
    XKBCOMMON_HAVE_POSIX_FALLOCATE
    XKBCOMMON_HAVE_STRNDUP
    XKBCOMMON_HAVE_ASPRINTF
    XKBCOMMON_HAVE_VASPRINTF
    XKBCOMMON_HAVE_OPEN_MEMSTREAM
    XKBCOMMON_HAVE_SECURE_GETENV
    XKBCOMMON_HAVE___SECURE_GETENV
    XKBCOMMON_HAVE_RANDOM
    XKBCOMMON_HAVE_REAL_PATH
    XKBCOMMON_HAVE_PATH_MAX
    XKBCOMMON_HAVE_CLOCK_PROCESS_CPUTIME_ID
    XKBCOMMON_HAVE_CLOCK_MONOTONIC
    XKBCOMMON_HAVE_TERMIOS
    XKBCOMMON_HAVE_NEWLOCALE
    XKBCOMMON_HAVE_ISWPRINT_L)
    set(CMAKE_REQUIRED_DEFINITIONS ${_xkb_sys_ext_flag})

    block(PROPAGATE XKBCOMMON_HAVE_MAX_ALIGN_T)
        set(CMAKE_EXTRA_INCLUDE_FILES stddef.h)
        check_type_size(max_align_t XKBCOMMON_SIZEOF_MAX_ALIGN_T)
        if(HAVE_XKBCOMMON_SIZEOF_MAX_ALIGN_T)
            set(XKBCOMMON_HAVE_MAX_ALIGN_T 1)
        else()
            set(XKBCOMMON_HAVE_MAX_ALIGN_T 0)
        endif()
    endblock()

    check_c_source_compiles(
        "int main(void) { if (__builtin_expect(1 < 0, 0)) {} return 0; }"
        XKBCOMMON_HAVE___BUILTIN_EXPECT)

    block(PROPAGATE XKBCOMMON_HAVE_ATTR_COUNTED_BY)
        check_c_compiler_flag(-Werror=attributes XKBCOMMON_CC_HAS_WERROR_ATTRIBUTES)
        if(XKBCOMMON_CC_HAS_WERROR_ATTRIBUTES)
            set(CMAKE_REQUIRED_FLAGS "-Werror=attributes")
        endif()
        check_c_source_compiles(
            "struct test {
                int count;
                int *items __attribute__((counted_by(count)));
            };
            int main(void) {
                struct test t = {0};
                __typeof__(t.items) p = t.items;
                (void)p;
                return 0;
            }"
            XKBCOMMON_HAVE_ATTR_COUNTED_BY)
    endblock()

    check_symbol_exists(eaccess unistd.h XKBCOMMON_HAVE_EACCESS)
    check_symbol_exists(euidaccess unistd.h XKBCOMMON_HAVE_EUIDACCESS)
    check_symbol_exists(mmap sys/mman.h XKBCOMMON_HAVE_MMAP)
    check_symbol_exists(mkostemp stdlib.h XKBCOMMON_HAVE_MKOSTEMP)
    check_symbol_exists(posix_fallocate fcntl.h XKBCOMMON_HAVE_POSIX_FALLOCATE)
    check_symbol_exists(strndup string.h XKBCOMMON_HAVE_STRNDUP)
    check_symbol_exists(asprintf stdio.h XKBCOMMON_HAVE_ASPRINTF)
    if(NOT XKBCOMMON_HAVE_ASPRINTF)
        check_symbol_exists(vasprintf stdio.h XKBCOMMON_HAVE_VASPRINTF)
    else()
        set(XKBCOMMON_HAVE_VASPRINTF 0)
    endif()
    check_symbol_exists(open_memstream stdio.h XKBCOMMON_HAVE_OPEN_MEMSTREAM)
    check_symbol_exists(secure_getenv stdlib.h XKBCOMMON_HAVE_SECURE_GETENV)
    if(NOT XKBCOMMON_HAVE_SECURE_GETENV)
        check_symbol_exists(__secure_getenv stdlib.h XKBCOMMON_HAVE___SECURE_GETENV)
    else()
        set(XKBCOMMON_HAVE___SECURE_GETENV 0)
    endif()
    check_symbol_exists(random stdlib.h XKBCOMMON_HAVE_RANDOM)
    check_symbol_exists(realpath stdlib.h XKBCOMMON_HAVE_REAL_PATH)
    check_symbol_exists(PATH_MAX limits.h XKBCOMMON_HAVE_PATH_MAX)
    check_symbol_exists(CLOCK_PROCESS_CPUTIME_ID time.h XKBCOMMON_HAVE_CLOCK_PROCESS_CPUTIME_ID)
    check_symbol_exists(CLOCK_MONOTONIC time.h XKBCOMMON_HAVE_CLOCK_MONOTONIC)
    check_symbol_exists(tcsetattr termios.h XKBCOMMON_HAVE_TERMIOS)
    check_symbol_exists(iswprint_l wctype.h XKBCOMMON_HAVE_ISWPRINT_L)

    # Use newlocale() only if it fails on missing/invalid locales (mirrors meson.build).
    set(XKBCOMMON_HAVE_NEWLOCALE 0)
    check_symbol_exists(newlocale locale.h XKBCOMMON_HAVE_NEWLOCALE_DECL)
    if(XKBCOMMON_HAVE_NEWLOCALE_DECL)
        if(NOT CMAKE_CROSSCOMPILING)
            check_c_source_runs(
                "#define ${_xkb_sys_ext_macro} 1
                #include <locale.h>
                int main(void) {
                    locale_t loc = newlocale(LC_ALL_MASK, \"NONSENSE!\", (locale_t)0);
                    if (loc != (locale_t)0) {
                        freelocale(loc);
                        return 1;
                    }
                    loc = newlocale(LC_ALL_MASK, \"jj_KK.UTF-8\", (locale_t)0);
                    if (loc != (locale_t)0) {
                        freelocale(loc);
                        return 1;
                    }
                    return 0;
                }"
                XKBCOMMON_NEWLOCALE_VALIDATES)
            if(XKBCOMMON_NEWLOCALE_VALIDATES)
                set(XKBCOMMON_HAVE_NEWLOCALE 1)
            endif()
        else()
            check_symbol_exists(gnu_get_libc_version gnu/libc-version.h XKBCOMMON_HAVE_GLIBC)
            if(XKBCOMMON_HAVE_GLIBC)
                set(XKBCOMMON_HAVE_NEWLOCALE 1)
            endif()
        endif()
    endif()
endblock()

set(XKBCOMMON_HAVE_XML_CTXT_SET_ERRORHANDLER 0)
set(XKBCOMMON_HAVE_XML_CTXT_PARSE_DTD 0)
if(_xkbcommon_built_xkbregistry)
    block(PROPAGATE XKBCOMMON_HAVE_XML_CTXT_SET_ERRORHANDLER XKBCOMMON_HAVE_XML_CTXT_PARSE_DTD)
        set(CMAKE_REQUIRED_DEFINITIONS ${_xkb_sys_ext_flag})
        set(CMAKE_REQUIRED_LIBRARIES LibXml2::LibXml2)
        check_symbol_exists(xmlCtxtSetErrorHandler libxml/parser.h XKBCOMMON_HAVE_XML_CTXT_SET_ERRORHANDLER)
        check_symbol_exists(xmlCtxtParseDtd libxml/parser.h XKBCOMMON_HAVE_XML_CTXT_PARSE_DTD)
    endblock()
endif()

# Map prefixed cache results to local variables for config.h.cmake.
block()
    set(DFLT_XKB_LEGACY_ROOT "${_xkb_legacy_root}")
    set(DFLT_XKB_CONFIG_ROOT "${_xkb_config_root}")
    set(DFLT_XKB_CONFIG_UNVERSIONED_EXTENSIONS_PATH "${_xkb_unversioned_ext}")
    set(DFLT_XKB_CONFIG_VERSIONED_EXTENSIONS_PATH "${_xkb_versioned_ext}")
    set(DFLT_XKB_CONFIG_EXTRA_PATH "${_xkb_config_extra}")
    set(XLOCALEDIR "${_xkb_localedir}")

    set(DEFAULT_XKB_RULES "${XKBCOMMON_DEFAULT_RULES}")
    set(DEFAULT_XKB_MODEL "${XKBCOMMON_DEFAULT_MODEL}")
    set(DEFAULT_XKB_LAYOUT "${XKBCOMMON_DEFAULT_LAYOUT}")
    if(XKBCOMMON_DEFAULT_VARIANT)
        set(_xkb_default_variant_expr "\"${XKBCOMMON_DEFAULT_VARIANT}\"")
    else()
        set(_xkb_default_variant_expr "NULL")
    endif()
    if(XKBCOMMON_DEFAULT_OPTIONS)
        set(_xkb_default_options_expr "\"${XKBCOMMON_DEFAULT_OPTIONS}\"")
    else()
        set(_xkb_default_options_expr "NULL")
    endif()

    set(HAVE_MAX_ALIGN_T "${XKBCOMMON_HAVE_MAX_ALIGN_T}")
    set(HAVE_UNISTD_H "${XKBCOMMON_HAVE_UNISTD_H}")
    set(HAVE_DIRENT_H "${XKBCOMMON_HAVE_DIRENT_H}")
    if(XKBCOMMON_HAVE_UNISTD_H AND XKBCOMMON_HAVE_DIRENT_H)
        set(HAVE_XKB_EXTENSIONS_DIRECTORIES 1)
    else()
        set(HAVE_XKB_EXTENSIONS_DIRECTORIES 0)
    endif()

    set(HAVE___BUILTIN_EXPECT "${XKBCOMMON_HAVE___BUILTIN_EXPECT}")
    set(HAVE_ATTR_COUNTED_BY "${XKBCOMMON_HAVE_ATTR_COUNTED_BY}")
    set(HAVE_EACCESS "${XKBCOMMON_HAVE_EACCESS}")
    set(HAVE_EUIDACCESS "${XKBCOMMON_HAVE_EUIDACCESS}")
    set(HAVE_MMAP "${XKBCOMMON_HAVE_MMAP}")
    set(HAVE_MKOSTEMP "${XKBCOMMON_HAVE_MKOSTEMP}")
    set(HAVE_POSIX_FALLOCATE "${XKBCOMMON_HAVE_POSIX_FALLOCATE}")
    set(HAVE_STRNDUP "${XKBCOMMON_HAVE_STRNDUP}")
    set(HAVE_ASPRINTF "${XKBCOMMON_HAVE_ASPRINTF}")
    set(HAVE_VASPRINTF "${XKBCOMMON_HAVE_VASPRINTF}")
    set(HAVE_OPEN_MEMSTREAM "${XKBCOMMON_HAVE_OPEN_MEMSTREAM}")
    set(HAVE_SECURE_GETENV "${XKBCOMMON_HAVE_SECURE_GETENV}")
    set(HAVE___SECURE_GETENV "${XKBCOMMON_HAVE___SECURE_GETENV}")
    set(HAVE_RANDOM "${XKBCOMMON_HAVE_RANDOM}")
    set(HAVE_REAL_PATH "${XKBCOMMON_HAVE_REAL_PATH}")
    if(NOT XKBCOMMON_HAVE_PATH_MAX)
        if(WIN32)
            set(PATH_MAX 260)
        else()
            set(PATH_MAX 4096)
        endif()
    else()
        set(PATH_MAX "")
    endif()
    set(HAVE_CLOCK_PROCESS_CPUTIME_ID "${XKBCOMMON_HAVE_CLOCK_PROCESS_CPUTIME_ID}")
    set(HAVE_CLOCK_MONOTONIC "${XKBCOMMON_HAVE_CLOCK_MONOTONIC}")
    set(HAVE_TERMIOS "${XKBCOMMON_HAVE_TERMIOS}")
    set(HAVE_NEWLOCALE "${XKBCOMMON_HAVE_NEWLOCALE}")
    set(HAVE_ISWPRINT_L "${XKBCOMMON_HAVE_ISWPRINT_L}")
    set(HAVE_XML_CTXT_SET_ERRORHANDLER "${XKBCOMMON_HAVE_XML_CTXT_SET_ERRORHANDLER}")
    set(HAVE_XML_CTXT_PARSE_DTD "${XKBCOMMON_HAVE_XML_CTXT_PARSE_DTD}")

    configure_file(
        "${CMAKE_CURRENT_LIST_DIR}/cmake/config.h.cmake"
        "${CMAKE_CURRENT_BINARY_DIR}/config.h")
endblock()

# --- Linker symbol export helper (shared libraries) ------------------------------------------------------------------

set(_xkb_have_version_script FALSE)
if(BUILD_SHARED_LIBS AND NOT CMAKE_C_COMPILER_FRONTEND_VARIANT STREQUAL "MSVC")
    block(PROPAGATE XKBCOMMON_HAVE_VERSION_SCRIPT)
        set(CMAKE_REQUIRED_LINK_OPTIONS "-Wl,--version-script=${CMAKE_CURRENT_SOURCE_DIR}/test/meson_test.map")
        check_c_source_compiles("int main(void) { return 0; }" XKBCOMMON_HAVE_VERSION_SCRIPT)
    endblock()
    if(XKBCOMMON_HAVE_VERSION_SCRIPT)
        set(_xkb_have_version_script TRUE)
    endif()
endif()

function(_xkbcommon_apply_symbol_exports target map_file)
    if(NOT BUILD_SHARED_LIBS)
        return()
    endif()
    if(_xkb_have_version_script)
        target_link_options(${target} PRIVATE "-Wl,--version-script=${CMAKE_CURRENT_SOURCE_DIR}/${map_file}")
        set_property(TARGET ${target} APPEND PROPERTY LINK_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/${map_file}")
    elseif(CMAKE_C_COMPILER_FRONTEND_VARIANT STREQUAL "MSVC")
        cmake_path(GET map_file STEM _stem)
        set(_def_file "${CMAKE_CURRENT_BINARY_DIR}/${_stem}.def")
        add_custom_command(
            OUTPUT "${_def_file}"
            COMMAND "${CMAKE_COMMAND}"
                    "-DINPUT=${CMAKE_CURRENT_SOURCE_DIR}/${map_file}"
                    "-DVERSION=${_xkbcommon_soname_version}"
                    "-DOUTPUT=${_def_file}"
                    -P "${CMAKE_CURRENT_LIST_DIR}/cmake/MapToDef.cmake"
            DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/${map_file}" "${CMAKE_CURRENT_LIST_DIR}/cmake/MapToDef.cmake"
            COMMENT "Generating ${_stem}.def from ${map_file}"
            VERBATIM)
        target_sources(${target} PRIVATE "${_def_file}")
    endif()
endfunction()

# --- XKB parser (src/xkbcomp/parser.y) -------------------------------------------------------------------------------

set(_xkb_parser_include_dir "")
if(XKBCOMMON_ENABLE_PARSER_AUTO_GENERATION)
    find_package(BISON 3.6 REQUIRED)
    file(MAKE_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/src/xkbcomp")
    set(_xkb_parser_c "${CMAKE_CURRENT_BINARY_DIR}/src/xkbcomp/parser.c")
    set(_xkb_parser_h "${CMAKE_CURRENT_BINARY_DIR}/src/xkbcomp/parser.h")
    add_custom_command(
        OUTPUT "${_xkb_parser_c}" "${_xkb_parser_h}"
        COMMAND "${BISON_EXECUTABLE}"
                "--defines=${_xkb_parser_h}"
                "--output=${_xkb_parser_c}"
                "--name-prefix=_xkbcommon_"
                "src/xkbcomp/parser.y"
        DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/src/xkbcomp/parser.y"
        WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
        COMMENT "Generating XKB parser from src/xkbcomp/parser.y"
        VERBATIM)
    set(_xkb_parser_sources "${_xkb_parser_c}" "${_xkb_parser_h}")
    set(_xkb_parser_include_dir "${CMAKE_CURRENT_BINARY_DIR}/src/xkbcomp")
else()
    set(_xkb_parser_sources
        "${CMAKE_CURRENT_SOURCE_DIR}/src/xkbcomp/parser.c"
        "${CMAKE_CURRENT_SOURCE_DIR}/src/xkbcomp/parser.h")
endif()

# --- libxkbcommon ----------------------------------------------------------------------------------------------------

add_library(xkbcommon
    src/compose/parser.c
    src/compose/paths.c
    src/compose/state.c
    src/compose/table.c
    src/xkbcomp/action.c
    src/xkbcomp/ast-build.c
    src/xkbcomp/compat.c
    src/xkbcomp/expr.c
    src/xkbcomp/include.c
    src/xkbcomp/keycodes.c
    src/xkbcomp/keymap.c
    src/xkbcomp/keymap-dump.c
    src/xkbcomp/keywords.c
    ${_xkb_parser_sources}
    src/xkbcomp/rules.c
    src/xkbcomp/scanner.c
    src/xkbcomp/symbols.c
    src/xkbcomp/types.c
    src/xkbcomp/vmod.c
    src/xkbcomp/xkbcomp.c
    src/abi-check.c
    src/atom.c
    src/context.c
    src/context-priv.c
    src/features.c
    src/keysym.c
    src/keysym-case-mappings.c
    src/keysym-utf.c
    src/keymap.c
    src/keymap-compare.c
    src/keymap-priv.c
    src/rmlvo.c
    src/scanner-utils.c
    src/state.c
    src/text.c
    src/utf8.c
    src/utf8-decoding.c
    src/utils.c
    src/util-paths.c)
add_library(xkbcommon::xkbcommon ALIAS xkbcommon)

target_include_directories(xkbcommon
    PUBLIC
        "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>"
        "$<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>"
    PRIVATE
        ${_xkb_parser_include_dir}
        "${CMAKE_CURRENT_BINARY_DIR}"
        "${CMAKE_CURRENT_SOURCE_DIR}"
        "${CMAKE_CURRENT_SOURCE_DIR}/src")
target_compile_options(xkbcommon PRIVATE ${_xkb_compile_options})
set_target_properties(xkbcommon PROPERTIES
    OUTPUT_NAME xkbcommon
    VERSION "${_xkbcommon_soname_version}"
    SOVERSION 0
    EXPORT_NAME xkbcommon)
_xkbcommon_apply_symbol_exports(xkbcommon xkbcommon.map)

# --- libxkbcommon-x11 (optional) -------------------------------------------------------------------------------------

if(_xkbcommon_built_x11)
    set(_xkb_x11_sources
        src/x11/keymap.c
        src/x11/state.c
        src/x11/util.c)
    if(BUILD_SHARED_LIBS)
        # In shared builds, libxkbcommon hides internal symbols, so libxkbcommon-x11
        # compiles private copies of these files (matching meson.build).
        list(APPEND _xkb_x11_sources
            src/atom.c
            src/context-priv.c
            src/context.c
            src/keymap-priv.c
            src/utils.c)
    endif()

    add_library(xkbcommon-x11 ${_xkb_x11_sources})
    add_library(xkbcommon::xkbcommon-x11 ALIAS xkbcommon-x11)

    target_include_directories(xkbcommon-x11
        PUBLIC
            "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>"
            "$<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>"
        PRIVATE
            "${CMAKE_CURRENT_BINARY_DIR}"
            "${CMAKE_CURRENT_SOURCE_DIR}"
            "${CMAKE_CURRENT_SOURCE_DIR}/src")
    target_compile_options(xkbcommon-x11 PRIVATE ${_xkb_compile_options})
    target_link_libraries(xkbcommon-x11
        PUBLIC xkbcommon XCB::XCB
        PRIVATE XCB::XKB)
    set_target_properties(xkbcommon-x11 PROPERTIES
        OUTPUT_NAME xkbcommon-x11
        VERSION "${_xkbcommon_soname_version}"
        SOVERSION 0
        EXPORT_NAME xkbcommon-x11)
    _xkbcommon_apply_symbol_exports(xkbcommon-x11 xkbcommon-x11.map)
endif()

# --- libxkbregistry (optional) ---------------------------------------------------------------------------------------

if(_xkbcommon_built_xkbregistry)
    add_library(xkbregistry
        src/registry.c
        src/utils.c
        src/util-list.c)
    add_library(xkbcommon::xkbregistry ALIAS xkbregistry)

    target_include_directories(xkbregistry
        PUBLIC
            "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>"
            "$<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>"
        PRIVATE
            "${CMAKE_CURRENT_BINARY_DIR}"
            "${CMAKE_CURRENT_SOURCE_DIR}"
            "${CMAKE_CURRENT_SOURCE_DIR}/src")
    target_compile_options(xkbregistry PRIVATE ${_xkb_compile_options})
    target_link_libraries(xkbregistry PRIVATE LibXml2::LibXml2)
    set_target_properties(xkbregistry PROPERTIES
        OUTPUT_NAME xkbregistry
        VERSION "${_xkbcommon_soname_version}"
        SOVERSION 0
        EXPORT_NAME xkbregistry)
    _xkbcommon_apply_symbol_exports(xkbregistry xkbregistry.map)
endif()

# --- Install ---------------------------------------------------------------------------------------------------------

if(NOT XKBCOMMON_INSTALL)
    return()
endif()

set(_xkbcommon_package_dir "${CMAKE_INSTALL_LIBDIR}/cmake/xkbcommon")
set(_xkbcommon_install_targets xkbcommon)

install(FILES
    include/xkbcommon/xkbcommon.h
    include/xkbcommon/xkbcommon-compat.h
    include/xkbcommon/xkbcommon-compose.h
    include/xkbcommon/xkbcommon-status.h
    include/xkbcommon/xkbcommon-features.h
    include/xkbcommon/xkbcommon-keysyms.h
    include/xkbcommon/xkbcommon-names.h
    DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}/xkbcommon")

if(_xkbcommon_built_x11)
    list(APPEND _xkbcommon_install_targets xkbcommon-x11)
    install(FILES include/xkbcommon/xkbcommon-x11.h
            DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}/xkbcommon")
    install(FILES cmake/XkbcommonFindDeps.cmake
            DESTINATION "${_xkbcommon_package_dir}")
endif()

if(_xkbcommon_built_xkbregistry)
    list(APPEND _xkbcommon_install_targets xkbregistry)
    install(FILES include/xkbcommon/xkbregistry.h
            DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}/xkbcommon")
endif()

install(TARGETS ${_xkbcommon_install_targets} EXPORT xkbcommonTargets
    ARCHIVE DESTINATION "${CMAKE_INSTALL_LIBDIR}"
    LIBRARY DESTINATION "${CMAKE_INSTALL_LIBDIR}"
    RUNTIME DESTINATION "${CMAKE_INSTALL_BINDIR}"
    INCLUDES DESTINATION "${CMAKE_INSTALL_INCLUDEDIR}")

install(EXPORT xkbcommonTargets
    NAMESPACE xkbcommon::
    DESTINATION "${_xkbcommon_package_dir}")

configure_package_config_file(
    "${CMAKE_CURRENT_LIST_DIR}/cmake/xkbcommonConfig.cmake.in"
    "${CMAKE_CURRENT_BINARY_DIR}/xkbcommonConfig.cmake"
    INSTALL_DESTINATION "${_xkbcommon_package_dir}")

write_basic_package_version_file(
    "${CMAKE_CURRENT_BINARY_DIR}/xkbcommonConfigVersion.cmake"
    VERSION "${PROJECT_VERSION}"
    COMPATIBILITY SameMajorVersion)

install(FILES
    "${CMAKE_CURRENT_BINARY_DIR}/xkbcommonConfig.cmake"
    "${CMAKE_CURRENT_BINARY_DIR}/xkbcommonConfigVersion.cmake"
    DESTINATION "${_xkbcommon_package_dir}")

# pkg-config files (mirrors meson.build).
include("${CMAKE_CURRENT_LIST_DIR}/cmake/XkbcommonPkgConfig.cmake")
set(_xkb_pc_vars
    "xkb_root=${_xkb_config_root}"
    "xkb_extra_path=${_xkb_config_extra}")
if(XKBCOMMON_HAVE_UNISTD_H AND XKBCOMMON_HAVE_DIRENT_H)
    if(_xkb_unversioned_ext)
        list(APPEND _xkb_pc_vars "xkb_unversioned_extensions_path=${_xkb_unversioned_ext}")
    endif()
    if(_xkb_versioned_ext)
        list(APPEND _xkb_pc_vars "xkb_versioned_extensions_path=${_xkb_versioned_ext}")
    endif()
endif()

xkbcommon_pkg_config(xkbcommon
    NAME "xkbcommon"
    DESCRIPTION "XKB API common to servers and clients"
    VERSION "${_xkbcommon_version_full}"
    LIBS -lxkbcommon
    VARIABLES ${_xkb_pc_vars})

if(_xkbcommon_built_x11)
    xkbcommon_pkg_config(xkbcommon-x11
        NAME "xkbcommon-x11"
        DESCRIPTION "XKB API common to servers and clients - X11 support"
        VERSION "${_xkbcommon_version_full}"
        LIBS -lxkbcommon-x11
        REQUIRES xkbcommon
        REQUIRES_PRIVATE "xcb>=1.10" "xcb-xkb>=1.10")
endif()

if(_xkbcommon_built_xkbregistry)
    xkbcommon_pkg_config(xkbregistry
        NAME "xkbregistry"
        DESCRIPTION "XKB API to query available rules, models, layouts, variants and options"
        VERSION "${_xkbcommon_version_full}"
        LIBS -lxkbregistry
        REQUIRES_PRIVATE libxml-2.0)
endif()
