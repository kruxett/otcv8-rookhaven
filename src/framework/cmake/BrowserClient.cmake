include(FetchContent)
find_package(Python3 REQUIRED COMPONENTS Interpreter)

if(NOT EMSCRIPTEN_VERSION VERSION_EQUAL "6.0.13")
    message(FATAL_ERROR "Use Emscripten SDK 6.0.13 to build RookhavenBrowser")
endif()
set(DEFAULT_SERVER_ENDPOINT "" CACHE STRING "Login endpoint (host:port:protocol)")
set(SERVER_RSA_PUBLIC_KEY_FILE "" CACHE FILEPATH "Matching Rookhaven server public RSA modulus")
set(UPDATER_CHANNEL "dev" CACHE STRING "Rookhaven channel (dev or prod)")
if(NOT DEFAULT_SERVER_ENDPOINT MATCHES "^[A-Za-z0-9.-]+:[0-9]+:860$" OR
   NOT EXISTS "${SERVER_RSA_PUBLIC_KEY_FILE}" OR NOT UPDATER_CHANNEL MATCHES "^(dev|prod)$")
    message(FATAL_ERROR "Set the Rookhaven endpoint, public modulus file and release channel")
endif()
file(READ "${SERVER_RSA_PUBLIC_KEY_FILE}" browser_rsa)
string(STRIP "${browser_rsa}" browser_rsa)
string(LENGTH "${browser_rsa}" browser_rsa_length)
if(NOT browser_rsa MATCHES "^[0-9]+$" OR NOT browser_rsa_length EQUAL 617)
    message(FATAL_ERROR "Expected a decimal RSA-2048 modulus")
endif()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${SERVER_RSA_PUBLIC_KEY_FILE}")

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
string(APPEND CMAKE_C_FLAGS " -pthread")
string(APPEND CMAKE_CXX_FLAGS " -pthread -fexceptions")
string(APPEND CMAKE_EXE_LINKER_FLAGS " -pthread -fexceptions")
foreach(option IN ITEMS BUILD_SHARED_LIBS ENABLE_PROGRAMS ENABLE_TESTING PHYSFS_BUILD_SHARED
    PHYSFS_BUILD_TEST PHYSFS_BUILD_DOCS BUILD_TOOLS BUILD_REGRESS BUILD_OSSFUZZ BUILD_EXAMPLES
    BUILD_DOC LIBZIP_DO_INSTALL ENABLE_OPENSSL ENABLE_MBEDTLS ENABLE_GNUTLS ENABLE_COMMONCRYPTO
    ENABLE_WINDOWS_CRYPTO ENABLE_BZIP2 ENABLE_LZMA ENABLE_ZSTD)
    set(${option} OFF CACHE BOOL "" FORCE)
endforeach()
set(DISABLE_PACKAGE_CONFIG_AND_INSTALL ON CACHE BOOL "" FORCE)
set(PHYSFS_DISABLE_INSTALL ON CACHE BOOL "" FORCE)
FetchContent_Declare(MbedTLS GIT_REPOSITORY https://github.com/Mbed-TLS/mbedtls.git
    GIT_TAG e185d7fd85499c8ce5ca2a54f5cf8fe7dbe3f8df)
FetchContent_Declare(PhysFS
    URL https://codeload.github.com/icculus/physfs/tar.gz/eb3383b532c5f74bfeb42ec306ba2cf80eed988c
    URL_HASH SHA256=148b6a1b48e73f29e304cb44d2c9192c0a6fc746211671b31327521988948ca7)
FetchContent_Declare(LibZip URL https://libzip.org/download/libzip-1.11.4.tar.xz
    URL_HASH SHA256=8a247f57d1e3e6f6d11413b12a6f28a9d388de110adc0ec608d893180ed7097b)
FetchContent_Declare(Lua51 URL https://www.lua.org/ftp/lua-5.1.5.tar.gz
    URL_HASH SHA256=2640fc56a795f29d28ef15e13c34a47e223960b0240e8cb0a82d9b0738695333)
FetchContent_MakeAvailable(MbedTLS PhysFS LibZip Lua51)

file(GLOB browser_lua_sources "${lua51_SOURCE_DIR}/src/*.c")
list(FILTER browser_lua_sources EXCLUDE REGEX "/(lua|luac|print)\\.c$")
add_library(rookhaven_lua51 STATIC ${browser_lua_sources})
target_include_directories(rookhaven_lua51 PUBLIC "${lua51_SOURCE_DIR}/src")
add_library(rookhaven_browser_dependencies INTERFACE)
target_link_libraries(rookhaven_browser_dependencies INTERFACE
    rookhaven_lua51 PhysFS::PhysFS-static zip MbedTLS::mbedcrypto)
set(browser_ports -sUSE_SDL=2 -sUSE_BOOST_HEADERS=1 -sUSE_LIBPNG=1 -sUSE_ZLIB=1)
target_compile_options(rookhaven_browser_dependencies INTERFACE ${browser_ports})
target_link_options(rookhaven_browser_dependencies INTERFACE ${browser_ports})

set(WASM ON)
set(CRASH_HANDLER OFF CACHE BOOL "" FORCE)
set(FRAMEWORK_GRAPHICS ON)
set(FRAMEWORK_NET ON)
set(FRAMEWORK_XML ON)
set(FRAMEWORK_SOUND OFF)
include(src/framework/CMakeLists.txt)
include(src/client/CMakeLists.txt)

file(GLOB_RECURSE browser_inputs CONFIGURE_DEPENDS
    "${CMAKE_SOURCE_DIR}/data/*" "${CMAKE_SOURCE_DIR}/modules/*" "${CMAKE_SOURCE_DIR}/layouts/*")
set(browser_manifest "${CMAKE_BINARY_DIR}/generated/rookhaven_resources.h")
set(browser_archive "${CMAKE_BINARY_DIR}/data.zip")
file(GENERATE OUTPUT "${CMAKE_BINARY_DIR}/generated/browser-inputs.txt" CONTENT "${browser_inputs}")
add_custom_command(OUTPUT "${browser_manifest}" "${browser_archive}"
    BYPRODUCTS "${CMAKE_BINARY_DIR}/generated/rookhaven_resources.json"
    COMMAND "${Python3_EXECUTABLE}" "${CMAKE_SOURCE_DIR}/tools/client_resource_manifest.py"
        --root "${CMAKE_SOURCE_DIR}" --output "${browser_manifest}" --browser-archive "${browser_archive}"
    DEPENDS ${browser_inputs} init.lua tools/client_resource_manifest.py
        "${CMAKE_BINARY_DIR}/generated/browser-inputs.txt" VERBATIM)

list(REMOVE_ITEM framework_SOURCES "${CMAKE_CURRENT_SOURCE_DIR}/src/framework/net/connection.cpp")
add_executable(RookhavenBrowser src/main.cpp src/framework/platform/browserplatform.cpp
    src/framework/net/browserconnection.cpp
    ${framework_SOURCES} ${client_SOURCES} "${browser_manifest}")
set_target_properties(RookhavenBrowser PROPERTIES SUFFIX ".js")
target_include_directories(RookhavenBrowser PRIVATE "${CMAKE_BINARY_DIR}/generated")
target_compile_definitions(RookhavenBrowser PRIVATE
    DEFAULT_SERVER_ENDPOINT="${DEFAULT_SERVER_ENDPOINT}" DEFAULT_SERVER_RSA="${browser_rsa}"
    DEFAULT_UPDATER_CHANNEL="${UPDATER_CHANNEL}" CLIENT_VERSION="0.3.2")
target_link_libraries(RookhavenBrowser PRIVATE ${framework_LIBRARIES})
target_link_options(RookhavenBrowser PRIVATE -sMIN_WEBGL_VERSION=2 -sMAX_WEBGL_VERSION=2 -sFULL_ES2=1
    -lwebsocket.js -lidbfs.js -sPTHREAD_POOL_SIZE=4 -sASYNCIFY=1 -sINITIAL_MEMORY=536870912
    "-sEXPORTED_RUNTIME_METHODS=['FS','IDBFS','addRunDependency','removeRunDependency','ccall']"
    --use-preload-cache
    "SHELL:--preload-file \"${browser_archive}@/data.zip\"")
set_property(TARGET RookhavenBrowser APPEND PROPERTY LINK_DEPENDS "${browser_archive}")
