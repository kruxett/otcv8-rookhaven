/*
 * Copyright (c) 2010-2017 OTClient <https://github.com/edubart/otclient>
 *
 * Permission is hereby granted, free of charge, to any person obtaining a copy
 * of this software and associated documentation files (the "Software"), to deal
 * in the Software without restriction, including without limitation the rights
 * to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 * copies of the Software, and to permit persons to whom the Software is
 * furnished to do so, subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be included in
 * all copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 * AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 * LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 * OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
 * THE SOFTWARE.
 */

#include "resourcemanager.h"
#include "rookhaven_resources.h"
#include "filestream.h"
#include "resource.h"

#include <framework/core/application.h>
#include <framework/luaengine/luainterface.h>
#include <framework/platform/platform.h>
#include <framework/util/crypt.h>
#include <framework/http/http.h>
#include <queue>
#include <regex>
#include <algorithm>
#include <fstream>
#include <thread>
#include <chrono>

#if !(defined(ANDROID) || defined(FREE_VERSION) || defined(__EMSCRIPTEN__))
#include <boost/process/v1.hpp>
#if defined(WIN32)
#include <boost/process/v1/windows.hpp>
#endif
#endif
#include <locale>
#include <zlib.h>

#define PHYSFS_DEPRECATED
#include <physfs.h>
#include <zip.h>

ResourceManager g_resources;
static const std::string INIT_FILENAME = "init.lua";
static const std::string INIT_FILENAME_COMPILED = "init.luac";

void ResourceManager::init(const char *argv0)
{
#if defined(WIN32)
    char fileName[255];
    GetModuleFileNameA(NULL, fileName, sizeof(fileName));
    m_binaryPath = std::filesystem::absolute(fileName);
#elif defined(ANDROID)
    // nothing
#else
    m_binaryPath = std::filesystem::absolute(argv0);    
#endif
#ifndef ANDROID
    m_restartBinaryPath.clear();
#endif
    PHYSFS_init(argv0);
    PHYSFS_permitSymbolicLinks(1);
}

void ResourceManager::terminate()
{
    PHYSFS_deinit();
}

bool ResourceManager::launchCorrect(const std::string& product, const std::string& app) { // curently works only on windows
#if !(defined(ANDROID) || defined(FREE_VERSION) || defined(__EMSCRIPTEN__))
    (void)product;
    (void)app;

    auto init_path = m_binaryPath.parent_path();
    init_path /= INIT_FILENAME;
    auto init_path_compiled = m_binaryPath.parent_path();
    init_path_compiled /= INIT_FILENAME_COMPILED;
    // Debug/dev mode: local scripts present, never redirect binary.
    if (std::filesystem::exists(init_path) || std::filesystem::exists(init_path_compiled))
        return false;

    const auto dir = m_binaryPath.parent_path();
    const auto currentStem = m_binaryPath.stem().string();
    std::string baseStem = stdext::split(currentStem, "-")[0];
    const auto baseBinary = dir / (baseStem + m_binaryPath.extension().string());

    auto removeWithRetry = [](const std::filesystem::path& target) {
        std::error_code rmEc;
        for (int attempt = 0; attempt < 20; ++attempt) {
            if (!std::filesystem::exists(target, rmEc) || rmEc)
                return;

            std::filesystem::remove(target, rmEc);
            if (!std::filesystem::exists(target, rmEc))
                return;

            std::this_thread::sleep_for(std::chrono::milliseconds(150));
        }
    };

    auto launchAndDetach = [&](const std::filesystem::path& binaryPath) {
        boost::process::v1::child c(binaryPath.string(), boost::process::v1::start_dir = dir.string());
        std::error_code ec2;
        if (c.wait_for(std::chrono::seconds(5), ec2)) {
            return c.exit_code() == 0;
        }
        c.detach();
        return true;
    };

#if defined(WIN32)
    auto scheduleDeleteSelf = [&](const std::filesystem::path& target) {
        std::error_code existsEc;
        if (!std::filesystem::exists(target, existsEc) || existsEc)
            return;

        // Delete the versioned executable shortly after this process exits.
        // This avoids orphaned RookhavenClient-<timestamp>.exe files.
        // Group the IF so the retry delay also runs while the file is locked.
        std::string cmd =
            "for /L %i in (1,1,30) do (("
            "if exist \"" + target.string() + "\" ("
            "del /f /q \"" + target.string() + "\" >nul 2>&1"
            ") else ("
            "exit /b 0"
            ")) & "
            "ping 127.0.0.1 -n 2 >nul"
            ")";
        // CMD syntax needs its raw command line, not Boost's argv quoting.
        // Detaching only releases our process handle; prevent a console window
        // from being created for this background cleanup process as well.
        boost::process::v1::child deleter(boost::process::v1::cmd = "cmd.exe /C " + cmd,
                                        boost::process::v1::windows::create_no_window,
                                        boost::process::v1::start_dir = dir.string());
        deleter.detach();
    };
#endif

    auto isManagedBinary = [&](const std::filesystem::path& p) {
        if (p.extension() != m_binaryPath.extension())
            return false;

        auto stem = p.stem().string();
        stem = stdext::split(stem, "-")[0];
        std::string lowerStem = stem;
        std::string lowerBase = baseStem;
        stdext::tolower(lowerStem);
        stdext::tolower(lowerBase);
        return lowerStem == lowerBase;
    };

    auto filesAreIdentical = [](const std::filesystem::path& a, const std::filesystem::path& b) {
        std::error_code ec;
        if (!std::filesystem::exists(a, ec) || ec)
            return false;
        ec.clear();
        if (!std::filesystem::exists(b, ec) || ec)
            return false;

        ec.clear();
        auto sizeA = std::filesystem::file_size(a, ec);
        if (ec)
            return false;
        ec.clear();
        auto sizeB = std::filesystem::file_size(b, ec);
        if (ec || sizeA != sizeB)
            return false;

        std::ifstream fa(a, std::ios::binary);
        std::ifstream fb(b, std::ios::binary);
        if (!fa.is_open() || !fb.is_open())
            return false;

        static constexpr size_t CHUNK = 64 * 1024;
        std::vector<char> ba(CHUNK), bb(CHUNK);
        while (fa && fb) {
            fa.read(ba.data(), ba.size());
            fb.read(bb.data(), bb.size());

            const auto ra = fa.gcount();
            const auto rb = fb.gcount();
            if (ra != rb)
                return false;
            if (ra <= 0)
                break;
            if (std::memcmp(ba.data(), bb.data(), static_cast<size_t>(ra)) != 0)
                return false;
        }
        return true;
    };

    // If currently running a versioned executable, promote it back to base name.
    if (m_binaryPath.filename() != baseBinary.filename()) {
        bool promoted = false;
        for (int attempt = 0; attempt < 20 && !promoted; ++attempt) {
            std::error_code ec;
            std::filesystem::copy_file(m_binaryPath, baseBinary, std::filesystem::copy_options::overwrite_existing, ec);
            promoted = !ec && std::filesystem::exists(baseBinary, ec);
            if (!promoted)
                std::this_thread::sleep_for(std::chrono::milliseconds(150));
        }

        if (promoted) {
            std::error_code tsEc;
            std::filesystem::last_write_time(baseBinary, std::filesystem::file_time_type::clock::now(), tsEc);

            bool launched = launchAndDetach(baseBinary);
#if defined(WIN32)
            if (launched)
                scheduleDeleteSelf(m_binaryPath);
#endif
            return launched;
        }

        return false;
    }

    std::error_code ec;
    auto baseWrite = std::filesystem::last_write_time(baseBinary, ec);
    if (ec)
        baseWrite = std::filesystem::file_time_type::min();

    std::filesystem::path newestCandidate;
    auto newestWrite = std::filesystem::file_time_type::min();

    for (auto& entry : std::filesystem::directory_iterator(dir, ec)) {
        if (ec)
            break;
        if (std::filesystem::is_directory(entry.path()))
            continue;
        if (!isManagedBinary(entry.path()))
            continue;
        if (entry.path().filename() == baseBinary.filename())
            continue;

        std::error_code tsEc;
        auto writeTime = std::filesystem::last_write_time(entry.path(), tsEc);
        if (!tsEc && writeTime > newestWrite) {
            newestWrite = writeTime;
            newestCandidate = entry.path();
        }
    }

    // Cleanup stale candidates that are not newer than the current base binary
    // or already identical to the base binary.
    for (auto& entry : std::filesystem::directory_iterator(dir, ec)) {
        if (ec)
            break;
        if (std::filesystem::is_directory(entry.path()))
            continue;
        if (!isManagedBinary(entry.path()))
            continue;
        if (entry.path().filename() == baseBinary.filename())
            continue;
        if (!newestCandidate.empty() && entry.path() == newestCandidate)
            continue;

        std::error_code tsEc;
        auto writeTime = std::filesystem::last_write_time(entry.path(), tsEc);
        if ((!tsEc && writeTime <= baseWrite) || filesAreIdentical(entry.path(), baseBinary))
            removeWithRetry(entry.path());
    }

    // If the selected candidate is already identical to base binary, never
    // treat it as an update candidate. Remove it and continue normal startup.
    if (!newestCandidate.empty() && filesAreIdentical(newestCandidate, baseBinary)) {
        removeWithRetry(newestCandidate);
        newestCandidate.clear();
    }

    if (!newestCandidate.empty()) {
#if !defined(WIN32)
        bool promoted = false;
        for (int attempt = 0; attempt < 20 && !promoted; ++attempt) {
            std::error_code copyEc;
            std::filesystem::copy_file(newestCandidate, baseBinary, std::filesystem::copy_options::overwrite_existing, copyEc);
            promoted = !copyEc && std::filesystem::exists(baseBinary, copyEc);
            if (!promoted)
                std::this_thread::sleep_for(std::chrono::milliseconds(150));
        }

        if (promoted) {
            std::error_code tsEc;
            std::filesystem::last_write_time(baseBinary, std::filesystem::file_time_type::clock::now(), tsEc);

            bool launched = launchAndDetach(baseBinary);
#if defined(WIN32)
            if (launched)
                scheduleDeleteSelf(newestCandidate);
#endif
            return launched;
        }

        // Fallback: run the downloaded executable when promotion fails.
        return launchAndDetach(newestCandidate);
#else
    // On Windows, launch the downloaded candidate directly; that process
    // can safely promote itself back to baseBinary on next startup.
    return launchAndDetach(newestCandidate);
#endif
    }

    return false;
#else
    return false;
#endif
}

bool ResourceManager::setupWriteDir(const std::string& product, const std::string& app) {
#ifdef ANDROID
    const char* localDir = g_androidState->activity->internalDataPath;
#elif defined(__EMSCRIPTEN__)
    const char* localDir = "/rookhaven-profile";
#else
    const char* localDir = PHYSFS_getPrefDir(product.c_str(), app.c_str());
#endif

    if (!localDir) {
        g_logger.fatal(stdext::format("Unable to get local dir, error: %s", PHYSFS_getErrorByCode(PHYSFS_getLastErrorCode())));
        return false;
    }

    if (!PHYSFS_mount(localDir, NULL, 0)) {
        g_logger.fatal(stdext::format("Unable to mount local directory '%s': %s", localDir, PHYSFS_getErrorByCode(PHYSFS_getLastErrorCode())));
        return false;
    }

    if (!PHYSFS_setWriteDir(localDir)) {
        g_logger.fatal(stdext::format("Unable to set write dir '%s': %s", localDir, PHYSFS_getErrorByCode(PHYSFS_getLastErrorCode())));
        return false;
    }

#ifndef ANDROID
    m_writeDir = std::filesystem::path(std::filesystem::u8path(localDir));
#endif
    return true;
}

bool ResourceManager::setupLocalArchive()
{
#ifdef ANDROID
    return false;
#else
    // The disposable local client must never fall back to a repository, an
    // updater download, or an archive found through the current directory.
    const auto archivePath = m_binaryPath.parent_path() / "data.zip";
    std::ifstream archive(archivePath, std::ios::binary);
    if (!archive.is_open()) {
        g_logger.error("Rookhaven requires data.zip beside the executable.");
        return false;
    }
    auto bytes = std::make_shared<std::vector<uint8_t>>(
        std::istreambuf_iterator<char>(archive), std::istreambuf_iterator<char>());
    if (!mountMemoryData(bytes))
        return false;
    if ((!PHYSFS_exists(INIT_FILENAME.c_str()) && !PHYSFS_exists(INIT_FILENAME_COMPILED.c_str())) ||
        !PHYSFS_isDirectory("modules") || !PHYSFS_isDirectory("layouts/retro")) {
        unmountMemoryData();
        g_logger.error("Local passive test archive is incomplete.");
        return false;
    }
    g_logger.info("Loaded client archive beside the executable.");
    return true;
#endif
}

bool ResourceManager::setup(bool ignoreWriteDir)
{
#if !defined(ROOKHAVEN_QA_CLIENT) && !defined(ANDROID)
    // Never search cwd, parent directories or the writable profile for code.
    return setupLocalArchive();
#endif
    std::shared_ptr<std::vector<uint8_t>> data = nullptr;
#ifdef ANDROID
    PHYSFS_File* file = PHYSFS_openRead("data.zip");
    if (file) {
        auto data = std::make_shared<std::vector<uint8_t>>(PHYSFS_fileLength(file));
        PHYSFS_readBytes(file, data->data(), data->size());
        PHYSFS_close(file);
        if (mountMemoryData(data))
            return true;
    }
#else
    std::string localDir(PHYSFS_getWriteDir());
    std::vector<std::string> possiblePaths;

    possiblePaths.push_back(g_platform.getCurrentDir());
    const char* baseDir = PHYSFS_getBaseDir();
    if (baseDir)
        possiblePaths.push_back(baseDir);

    auto addPath = [&possiblePaths](const std::filesystem::path& path) {
        if (path.empty())
            return;
        auto str = path.string();
        if (str.empty())
            return;
        if (std::find(possiblePaths.begin(), possiblePaths.end(), str) == possiblePaths.end())
            possiblePaths.push_back(str);
    };

    std::filesystem::path binaryDir = m_binaryPath;
    if (!binaryDir.empty()) {
        binaryDir = binaryDir.parent_path();
        int depth = 0;
        while (!binaryDir.empty() && depth < 5) {
            addPath(binaryDir);
            auto parent = binaryDir.parent_path();
            if (parent == binaryDir)
                break;
            binaryDir = parent;
            depth++;
        }
    }

    if (!ignoreWriteDir && !localDir.empty())
        possiblePaths.push_back(localDir);

    auto ensureModulesMounted = [&](const std::vector<std::string>& paths) {
        if (PHYSFS_isDirectory("modules"))
            return;

        for (const std::string& dir : paths) {
            if (dir.empty())
                continue;

            std::error_code ec;
            std::filesystem::path modulesPath = std::filesystem::u8path(dir) / "modules";
            if (!std::filesystem::exists(modulesPath, ec) || !std::filesystem::is_directory(modulesPath, ec))
                continue;

            if (!PHYSFS_mount(dir.c_str(), NULL, 0))
                continue;

            if (PHYSFS_isDirectory("modules")) {
                g_logger.info(stdext::format("Mounted modules dir from '%s'", dir));
                return;
            }
        }
    };

    bool mounted = false;

    // An installed client must use its own archive even when launched from
    // the source tree. Loose scripts beside the executable still support
    // development builds and the build-time checksum generator.
    const auto executableDir = m_binaryPath.parent_path();
    if (!std::filesystem::exists(executableDir / INIT_FILENAME) &&
        !std::filesystem::exists(executableDir / INIT_FILENAME_COMPILED)) {
        std::ifstream archive(executableDir / "data.zip", std::ios::binary);
        if (archive.is_open()) {
            auto archiveData = std::make_shared<std::vector<uint8_t>>(
                std::istreambuf_iterator<char>(archive), std::istreambuf_iterator<char>());
            if (mountMemoryData(archiveData)) {
                g_logger.info(stdext::format("Found work dir in archive beside '%s'", m_binaryPath.string()));
                mounted = true;
            }
        }
    }

    for (const std::string& dir : possiblePaths) {
        if (mounted)
            break;
        if (dir == localDir || !PHYSFS_mount(dir.c_str(), NULL, 0))
            continue;

        // Check for init.luac (bytecode) first, then init.lua
        if(PHYSFS_exists(INIT_FILENAME_COMPILED.c_str()) || PHYSFS_exists(INIT_FILENAME.c_str())) {
            g_logger.info(stdext::format("Found work dir at '%s'", dir));
            mounted = true;
            break;
        }

        PHYSFS_unmount(dir.c_str());
    }

    if (!mounted) {
        for(const std::string& dir : possiblePaths) {
            if (dir != localDir && !PHYSFS_mount(dir.c_str(), NULL, 0)) {
                continue;
            }

            if (!PHYSFS_exists("data.zip")) {
                if(dir != localDir)
                    PHYSFS_unmount(dir.c_str());
                continue;
            }

            PHYSFS_File* file = PHYSFS_openRead("data.zip");
            if (!file) {
                if (dir != localDir)
                    PHYSFS_unmount(dir.c_str());
                continue;
            }

            auto data = std::make_shared<std::vector<uint8_t>>(PHYSFS_fileLength(file));
            PHYSFS_readBytes(file, data->data(), data->size());
            PHYSFS_close(file);
            if (dir != localDir)
                PHYSFS_unmount(dir.c_str());

            if (mountMemoryData(data)) {
                g_logger.info(stdext::format("Found work dir at '%s'", dir));
                mounted = true;
                break;
            }
        }
    }
#endif
    if (!mounted && loadDataFromSelf()) {
        g_logger.info(stdext::format("Found work dir inside binary"));
        mounted = true;
    }

    if (!mounted) {
        g_logger.fatal("Unable to find working directory (or data.zip)");
        return false;
    }

    ensureModulesMounted(possiblePaths);
    if (!PHYSFS_isDirectory("modules"))
        g_logger.fatal("Modules dir doesn't exist.");

    return true;
}

std::string ResourceManager::getCompactName() {
    std::string fileData;
    if (loadDataFromSelf()) {
        try {
            // Try compiled init first, then fallback to init.lua
            if (fileExists(INIT_FILENAME_COMPILED)) {
                fileData = readFileContents(INIT_FILENAME_COMPILED);
            } else {
                fileData = readFileContents(INIT_FILENAME);
            }
        } catch (...) {
            fileData = "";
        }
        unmountMemoryData();
    }

#ifndef ANDROID
    std::vector<std::string> possiblePaths = { g_platform.getCurrentDir() };
    const char* baseDir = PHYSFS_getBaseDir();
    if (baseDir)
        possiblePaths.push_back(baseDir);

    if (fileData.empty()) {
        try {
            for (const std::string& dir : possiblePaths) {
                if (!PHYSFS_mount(dir.c_str(), NULL, 0))
                    continue;

                // Check for compiled init first, then fallback to init.lua
                if (PHYSFS_exists(INIT_FILENAME_COMPILED.c_str())) {
                    fileData = readFileContents(INIT_FILENAME_COMPILED);
                    PHYSFS_unmount(dir.c_str());
                    break;
                } else if (PHYSFS_exists(INIT_FILENAME.c_str())) {
                    fileData = readFileContents(INIT_FILENAME);
                    PHYSFS_unmount(dir.c_str());
                    break;
                }
                PHYSFS_unmount(dir.c_str());
            }
        } catch (...) {
            fileData = "";
        }
    }

    if (fileData.empty()) {
        try {
            for (const std::string& dir : possiblePaths) {
                std::string path = dir + "/data.zip";
                if (!PHYSFS_mount(path.c_str(), NULL, 0))
                    continue;

                if (PHYSFS_exists(INIT_FILENAME.c_str())) {
                    fileData = readFileContents(INIT_FILENAME);
                    PHYSFS_unmount(path.c_str());
                    break;
                }
                PHYSFS_unmount(path.c_str());
            }
        } catch (...) {}
    }
#endif

    std::smatch regex_match;
    if (std::regex_search(fileData, regex_match, std::regex("APP_NAME[^\"]+\"([^\"]+)"))) {
        if (regex_match.size() == 2 && regex_match[1].str().length() > 0 && regex_match[1].str().length() < 30) {
            return regex_match[1].str();
        }
    }
    return "otclientv8";
}

bool ResourceManager::loadDataFromSelf(bool unmountIfMounted) {
    std::shared_ptr<std::vector<uint8_t>> data = nullptr;
#ifdef ANDROID
    AAsset* file = AAssetManager_open(g_androidState->activity->assetManager, "data.zip", AASSET_MODE_BUFFER);
    if (!file)
        g_logger.fatal("Can't open data.zip from assets");
    data = std::make_shared<std::vector<uint8_t>>(AAsset_getLength(file));
    AAsset_read(file, data->data(), data->size());
    AAsset_close(file);
#else
    std::ifstream file(m_binaryPath.string(), std::ios::binary);
    if (!file.is_open())
        return false;
    file.seekg(0, std::ios_base::end);
    std::size_t size = file.tellg();
    file.seekg(0, std::ios_base::beg);
    if (size < 1024 || size > 1024 * 1024 * 128) {
        file.close();
        return false;
    }

    std::vector<uint8_t> v(1 + size);
    file.read((char*)&v[0], size);
    file.close();
    for (size_t i = 0, end = size - 128; i < end; ++i) {
        if (v[i] == 0x50 && v[i + 1] == 0x4b && v[i + 2] == 0x03 && v[i + 3] == 0x04 && v[i + 4] == 0x14) {
            uint32_t compSize = *(uint32_t*)&v[i + 18];
            uint32_t decompSize = *(uint32_t*)&v[i + 22];
            if (compSize < 1024 * 1024 * 512 && decompSize < 1024 * 1024 * 512) {
                data = std::make_shared<std::vector<uint8_t>>(&v[i], &v[v.size() - 1]);
                break;
            }
        }
    }
    v.clear();

#endif

    if (unmountIfMounted)
        unmountMemoryData();

    if (mountMemoryData(data)) {
        m_loadedFromMemory = true;
        return true;
    }

    return false;
}

bool ResourceManager::fileExists(const std::string& fileName)
{
    if (fileName.find("/downloads") != std::string::npos)
        return g_http.getFile(fileName.substr(10)) != nullptr;
    return (PHYSFS_exists(resolvePath(fileName).c_str()) && !PHYSFS_isDirectory(resolvePath(fileName).c_str()));
}

bool ResourceManager::directoryExists(const std::string& directoryName)
{
    if (directoryName == "/downloads")
        return true;
    return (PHYSFS_isDirectory(resolvePath(directoryName).c_str()));
}

void ResourceManager::readFileStream(const std::string& fileName, std::iostream& out)
{
    std::string buffer(readFileContents(fileName));
    if(buffer.length() == 0) {
        out.clear(std::ios::eofbit);
        return;
    }
    out.clear(std::ios::goodbit);
    out.write(&buffer[0], buffer.length());
    out.seekg(0, std::ios::beg);
}

std::string ResourceManager::readFileContents(const std::string& fileName, bool safe)
{
    std::string fullPath = resolvePath(fileName);
    checkResourceRead(fullPath);
    
    if (fullPath.find("/downloads") != std::string::npos) {
        auto dfile = g_http.getFile(fullPath.substr(10));
        if (dfile)
            return std::string(dfile->response.begin(), dfile->response.end());
    }

    PHYSFS_File* file = PHYSFS_openRead(fullPath.c_str());
    if(!file)
        stdext::throw_exception(stdext::format("unable to open file '%s': %s", fullPath, PHYSFS_getErrorByCode(PHYSFS_getLastErrorCode())));

    int fileSize = PHYSFS_fileLength(file);
    std::string buffer(fileSize, 0);
    PHYSFS_readBytes(file, (void*)&buffer[0], fileSize);
    PHYSFS_close(file);

    if (safe) {
        return buffer;
    }

    static std::string unencryptedExtensions[] = { ".otml", ".otmm", ".dmp", ".log", ".txt", ".dll", ".exe", ".zip" };

    if (!decryptBuffer(buffer)) {
        bool ignore = (m_customEncryption == 0);
        for (auto& it : unencryptedExtensions) {
            if (fileName.find(it) == fileName.size() - it.size()) {
                ignore = true;
            }
        }
        if(!ignore)
            g_logger.fatal(stdext::format("unable to decrypt file: %s", fullPath));
    }

    return buffer;
}

bool ResourceManager::isFileEncryptedOrCompressed(const std::string& fileName)
{
    std::string fullPath = resolvePath(fileName);
    checkResourceRead(fullPath);
    std::string fileContent;

    if (fullPath.find("/downloads") != std::string::npos) {
        auto dfile = g_http.getFile(fullPath.substr(10));
        if (dfile) {
            if (dfile->response.size() < 10)
                return false;
            fileContent = std::string(dfile->response.begin(), dfile->response.begin() + 10);
        }
    }

    if (!fileContent.empty()) {
        PHYSFS_File* file = PHYSFS_openRead(fullPath.c_str());
        if (!file)
            stdext::throw_exception(stdext::format("unable to open file '%s': %s", fullPath, PHYSFS_getErrorByCode(PHYSFS_getLastErrorCode())));

        int fileSize = std::min<int>(10, PHYSFS_fileLength(file));
        fileContent.resize(fileSize);
        PHYSFS_readBytes(file, (void*)&fileContent[0], fileSize);
        PHYSFS_close(file);
    }

    if (fileContent.size() < 10)
        return false;
    
    if (fileContent.substr(0, 4).compare("ENC3") == 0)
        return true;

    if ((uint8_t)fileContent[0] != 0x1f || (uint8_t)fileContent[1] != 0x8b || (uint8_t)fileContent[2] != 0x08) {
        return false;
    }

    return true;
}

bool ResourceManager::writeFileBuffer(const std::string& fileName, const uchar* data, uint size)
{
    PHYSFS_file* file = PHYSFS_openWrite(fileName.c_str());
    if(!file) {
        g_logger.error(stdext::format("unable to open file for writing '%s': %s", fileName, PHYSFS_getErrorByCode(PHYSFS_getLastErrorCode())));
        return false;
    }

    PHYSFS_writeBytes(file, (void*)data, size);
    PHYSFS_close(file);
    return true;
}

bool ResourceManager::writeFileStream(const std::string& fileName, std::iostream& in)
{
    std::streampos oldPos = in.tellg();
    in.seekg(0, std::ios::end);
    std::streampos size = in.tellg();
    in.seekg(0, std::ios::beg);
    std::vector<char> buffer(size);
    in.read(&buffer[0], size);
    bool ret = writeFileBuffer(fileName, (const uchar*)&buffer[0], size);
    in.seekg(oldPos, std::ios::beg);
    return ret;
}

bool ResourceManager::writeFileContents(const std::string& fileName, const std::string& data)
{
    return writeFileBuffer(fileName, (const uchar*)data.c_str(), data.size());
}

FileStreamPtr ResourceManager::openFile(const std::string& fileName, bool dontCache)
{
    std::string fullPath = resolvePath(fileName);
    checkResourceRead(fullPath);
    if (isFileEncryptedOrCompressed(fullPath) || !dontCache) {
        return FileStreamPtr(new FileStream(fullPath, readFileContents(fullPath)));
    }
    PHYSFS_File* file = PHYSFS_openRead(fullPath.c_str());
    if (!file)
        stdext::throw_exception(stdext::format("unable to open file '%s': %s", fullPath, PHYSFS_getErrorByCode(PHYSFS_getLastErrorCode())));
    return FileStreamPtr(new FileStream(fullPath, file, false));
}

FileStreamPtr ResourceManager::appendFile(const std::string& fileName)
{
    PHYSFS_File* file = PHYSFS_openAppend(fileName.c_str());
    if(!file)
        stdext::throw_exception(stdext::format("failed to append file '%s': %s", fileName, PHYSFS_getErrorByCode(PHYSFS_getLastErrorCode())));
    return FileStreamPtr(new FileStream(fileName, file, true));
}

FileStreamPtr ResourceManager::createFile(const std::string& fileName)
{
    PHYSFS_File* file = PHYSFS_openWrite(fileName.c_str());
    if(!file)
        stdext::throw_exception(stdext::format("failed to create file '%s': %s", fileName, PHYSFS_getErrorByCode(PHYSFS_getLastErrorCode())));
    return FileStreamPtr(new FileStream(fileName, file, true));
}

bool ResourceManager::deleteFile(const std::string& fileName)
{
    return PHYSFS_delete(resolvePath(fileName).c_str()) != 0;
}

bool ResourceManager::makeDir(const std::string directory)
{
    return PHYSFS_mkdir(directory.c_str());
}

std::list<std::string> ResourceManager::listDirectoryFiles(const std::string& directoryPath, bool fullPath /* = false */, bool raw /*= false*/)
{
    std::list<std::string> files;
    auto path = raw ? directoryPath : resolvePath(directoryPath);
    auto rc = PHYSFS_enumerateFiles(path.c_str());

    if (!rc)
        return files;

    for (int i = 0; rc[i] != NULL; i++) {
        if(fullPath)
            files.push_back(path + "/" + rc[i]);
        else
            files.push_back(rc[i]);
    }

    PHYSFS_freeList(rc);
    files.sort();
    return files;
}

std::string ResourceManager::resolvePath(std::string path)
{
    if(!stdext::starts_with(path, "/")) {
        std::string scriptPath = "/" + g_lua.getCurrentSourcePath();
        if(!scriptPath.empty())
            path = scriptPath + "/" + path;
        else
            g_logger.traceWarning(stdext::format("the following file path is not fully resolved: %s", path));
    }
    stdext::replace_all(path, "//", "/");
    if(!PHYSFS_exists(path.c_str())) {
        static const std::string layouts_prefix = "/layouts/";
        if (!m_layout.empty()) {
            if (PHYSFS_exists((layouts_prefix + m_layout + path).c_str())) {
                return layouts_prefix + m_layout + path;
            }
        }
        static const std::string extra_check[] = { "/mods", "/data", "/modules" };
        for (auto extra : extra_check) {
            if (PHYSFS_exists((extra + path).c_str())) {
                return extra + path;
            }
        }
    }
    return path;
}

std::string ResourceManager::guessFilePath(const std::string& filename, const std::string& type)
{
#ifndef ROOKHAVEN_QA_CLIENT
    if (type == "lua") {
        std::string candidate = filename;
        if (!stdext::ends_with(candidate, ".lua") && !stdext::ends_with(candidate, ".luac"))
            candidate += ".lua";
        if (RookhavenResources::files.count(resolvePath(candidate)))
            return candidate;
        if (stdext::ends_with(candidate, ".lua")) {
            candidate += "c";
            if (RookhavenResources::files.count(resolvePath(candidate)))
                return candidate;
        }
    }
#endif
    if(stdext::ends_with(filename, ".luac"))
        return filename;

    if(isFileType(filename, type)) {
        if(type == "lua" && !PHYSFS_exists(resolvePath(filename).c_str())) {
            std::string luacPath = filename;
            stdext::replace_all(luacPath, ".lua", ".luac");
            if(PHYSFS_exists(resolvePath(luacPath).c_str()))
                return luacPath;
        }
        return filename;
    }

    std::string candidate = filename + "." + type;
    if(type == "lua" && !PHYSFS_exists(resolvePath(candidate).c_str())) {
        std::string luacPath = filename + ".luac";
        if(PHYSFS_exists(resolvePath(luacPath).c_str()))
            return luacPath;
    }
    return candidate;
}

bool ResourceManager::isFileType(const std::string& filename, const std::string& type)
{
    if(stdext::ends_with(filename, std::string(".") + type))
        return true;
    return false;
}

std::string ResourceManager::fileChecksum(const std::string& path) {
    static std::map<std::string, std::string> cache;

    auto it = cache.find(path);
    if (it != cache.end())
        return it->second;

    PHYSFS_File* file = PHYSFS_openRead(path.c_str());
    if(!file)
        return "";

    int fileSize = PHYSFS_fileLength(file);
    std::string buffer(fileSize, 0);
    PHYSFS_readBytes(file, (void*)&buffer[0], fileSize);
    PHYSFS_close(file);

    auto checksum = g_crypt.crc32(buffer, false);
    cache[path] = checksum;

    return checksum;
}

std::string ResourceManager::fileChecksumSha256(const std::string& path) {
    static std::map<std::string, std::string> cache;

#ifndef ANDROID
    // For updater full-archive checks, prefer the physical data.zip beside the running client.
    if (path == "data.zip" || path == "/data.zip") {
        auto currentDataPath = m_binaryPath.parent_path() / "data.zip";
        std::ifstream file(currentDataPath.string(), std::ios::binary);
        if (file.is_open()) {
            std::string buffer(std::istreambuf_iterator<char>(file), {});
            file.close();
            if (!buffer.empty())
                return g_crypt.sha256Encode(buffer, false);
        }
    }
#endif

    auto it = cache.find(path);
    if (it != cache.end())
        return it->second;

    PHYSFS_File* file = PHYSFS_openRead(path.c_str());
    if(!file)
        return "";

    int fileSize = PHYSFS_fileLength(file);
    std::string buffer(fileSize, 0);
    PHYSFS_readBytes(file, (void*)&buffer[0], fileSize);
    PHYSFS_close(file);

    auto checksum = g_crypt.sha256Encode(buffer, false);
    cache[path] = checksum;

    return checksum;
}

std::string ResourceManager::fileChecksumUncached(const std::string& path) {
    // Same as fileChecksum but bypasses cache - for security validation
    std::string resolvedPath = path;
    if (!PHYSFS_exists(resolvedPath.c_str()) && resolvedPath.size() > 4 &&
        resolvedPath.compare(resolvedPath.size() - 4, 4, ".lua") == 0) {
        resolvedPath += "c";
    }
    PHYSFS_File* file = PHYSFS_openRead(resolvedPath.c_str());
    if(!file)
        return "";

    int fileSize = PHYSFS_fileLength(file);
    std::string buffer(fileSize, 0);
    PHYSFS_readBytes(file, (void*)&buffer[0], fileSize);
    PHYSFS_close(file);

    return g_crypt.crc32(buffer, false);
}

std::map<std::string, std::string> ResourceManager::filesChecksums()
{
    std::map<std::string, std::string> ret;
#ifndef __EMSCRIPTEN__
    if (!m_memoryData)
        return ret;

    zip_source_t* src;
    zip_t* za;
    zip_stat_t file_stat;
    zip_error_t error;
    zip_error_init(&error);
    zip_stat_init(&file_stat);

    if ((src = zip_source_buffer_create(m_memoryData->data(), m_memoryData->size(), 0, &error)) == NULL)
        g_logger.fatal(stdext::format("can't create source: %s", zip_error_strerror(&error)));

    if ((za = zip_open_from_source(src, ZIP_RDONLY, &error)) == NULL)
        g_logger.fatal(stdext::format("can't open zip from source: %s", zip_error_strerror(&error)));

    zip_int64_t entries = zip_get_num_entries(za, 0);
    for (zip_int64_t entry_idx = 0; entry_idx < entries; entry_idx++) {
        if (zip_stat_index(za, entry_idx, 0, &file_stat)) {
            g_logger.fatal(stdext::format("error stat-ing file at index %i: %s",
                    (int)(entry_idx), zip_strerror(za)));
        }
        if (!(file_stat.valid & ZIP_STAT_NAME)) {
            g_logger.warning(stdext::format("warning: skipping entry at index %i with invalid name.",
                    (int)entry_idx));
            continue;
        }
        std::string name(file_stat.name);
        if (name.empty()) continue;
        if (name[0] != '/')
            name = std::string("/") + name;
        if (name.back() == '/' || file_stat.size == 0) // dir
            continue;
        stdext::replace_all(name, "\\", "/");
        zip_file_t* zf = zip_fopen_index(za, entry_idx, 0);
        if (!zf) {
            g_logger.warning(stdext::format("warning: skipping entry '%s' due to read error: %s", name, zip_strerror(za)));
            continue;
        }

        std::string buffer;
        buffer.resize(static_cast<size_t>(file_stat.size));

        zip_int64_t totalRead = 0;
        while (totalRead < static_cast<zip_int64_t>(file_stat.size)) {
            auto chunk = zip_fread(zf, &buffer[static_cast<size_t>(totalRead)], static_cast<zip_uint64_t>(file_stat.size - totalRead));
            if (chunk <= 0) {
                break;
            }
            totalRead += chunk;
        }
        zip_fclose(zf);

        if (totalRead != static_cast<zip_int64_t>(file_stat.size)) {
            g_logger.warning(stdext::format("warning: skipping entry '%s' due to partial read", name));
            continue;
        }

        ret[name] = g_crypt.sha256Encode(buffer, false);
    }

    if (zip_close(za) < 0)
        g_logger.fatal(stdext::format("can't close zip archive: %s", zip_strerror(za)));
    zip_error_fini(&error);
#endif
    return ret;
}

std::string ResourceManager::selfChecksum() {
#ifdef ANDROID
    return "";
#elif defined(__EMSCRIPTEN__)
    // The launcher hashes the exact bytes it passes to the WebAssembly runtime.
    // This file lives in the runtime filesystem, outside the writable profile.
    std::ifstream file("/.rookhaven-wasm-sha256", std::ios::binary);
    std::string checksum(64, '\0');
    if (!file.read(checksum.data(), checksum.size()) || file.peek() != std::char_traits<char>::eof() ||
        !std::all_of(checksum.begin(), checksum.end(), [](char c) {
            return (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f');
        }))
        return "";
    return checksum;
#else
    static std::string checksum;
    if (!checksum.empty())
        return checksum;

    std::ifstream file(m_binaryPath.string(), std::ios::binary);
    if (!file.is_open())
        return "";

    std::string buffer(std::istreambuf_iterator<char>(file), {});
    file.close();

    checksum = g_crypt.sha256Encode(buffer, false);
    return checksum;
#endif
}

void ResourceManager::updateData(const std::set<std::string>& files, bool reMount) {
#if !(defined(__EMSCRIPTEN__) || defined(FREE_VERSION))
    if (!m_loadedFromArchive)
        g_logger.fatal("Client can be updated only when running from zip archive");

    g_logger.info(stdext::format("Updating client, %i files", files.size()));

    auto remountArchive = [&]() {
        if (!reMount)
            return;
        unmountMemoryData();
        PHYSFS_file* file = PHYSFS_openRead("data.zip");
        if (!file)
            g_logger.fatal(stdext::format("Can't open new data.zip"));

        int size = PHYSFS_fileLength(file);
        if (size < 1024)
            g_logger.fatal(stdext::format("New data.zip is invalid"));

        auto data = std::make_shared<std::vector<uint8_t>>(size);
        PHYSFS_readBytes(file, data->data(), data->size());
        PHYSFS_close(file);
        if (!mountMemoryData(data)) {
            g_logger.error("Failed to mount data.zip. Possible corruption or invalid format.");
            return;
        }
    };

    if (files.size() == 1) {
        auto onlyFile = *files.begin();
        if (onlyFile == "/data.zip")
            onlyFile = "data.zip";
        if (onlyFile == "data.zip") {
            auto dFile = g_http.getFile("data.zip");
            if (!dFile)
                dFile = g_http.getFile("/data.zip");
            if (!dFile)
                g_logger.fatal("Cannot find downloaded data.zip in cache");

            bool written = false;
#ifndef ANDROID
            auto targetPath = m_binaryPath.parent_path() / "data.zip";
            std::ofstream outFile(targetPath, std::ios::binary | std::ios::trunc);
            if (outFile.is_open()) {
                outFile.write(reinterpret_cast<const char*>(dFile->response.data()), static_cast<std::streamsize>(dFile->response.size()));
                outFile.flush();
                written = outFile.good();
                outFile.close();
            }

#endif

            if (!written) {
                PHYSFS_file* out = PHYSFS_openWrite("data.zip");
                if (!out)
                    g_logger.fatal(stdext::format("can't open data.zip for writing: %s", PHYSFS_getErrorByCode(PHYSFS_getLastErrorCode())));
                PHYSFS_writeBytes(out, dFile->response.data(), dFile->response.size());
                PHYSFS_close(out);
            }

            remountArchive();
            return;
        }
    }

    zip_source_t *src;
    zip_t *za;
    zip_error_t error;
    zip_error_init(&error);

    if ((src = zip_source_buffer_create(0, 0, 0, &error)) == NULL)
        return g_logger.fatal(stdext::format("can't create source: %s", zip_error_strerror(&error)));
    zip_source_keep(src);

    if ((za = zip_open_from_source(src, ZIP_TRUNCATE, &error)) == NULL)
        return g_logger.fatal(stdext::format("can't open zip from source: %s", zip_error_strerror(&error)));

    zip_error_fini(&error);

    for (auto fileName : files) {
        if (fileName.empty())
            continue;
        if (fileName.size() > 1 && fileName[0] == '/')
            fileName = fileName.substr(1);
        zip_source_t* s;
        auto dFile = g_http.getFile(fileName);
        if (dFile) {
            if ((s = zip_source_buffer(za, dFile->response.data(), dFile->response.size(), 0)) == NULL)
                return g_logger.fatal(stdext::format("can't create source buffer: %s", zip_strerror(za)));
        } else {
            PHYSFS_File* file = PHYSFS_openRead((std::string("/") + fileName).c_str());
            if (!file)
                g_logger.fatal(stdext::format("unable to open file '%s': %s", fileName, PHYSFS_getErrorByCode(PHYSFS_getLastErrorCode())));

            int fileSize = PHYSFS_fileLength(file);
            void* buffer = malloc(fileSize);
            PHYSFS_readBytes(file, buffer, fileSize);
            PHYSFS_close(file);
            if ((s = zip_source_buffer(za, buffer, fileSize, 1)) == NULL)
                return g_logger.fatal(stdext::format("can't create source buffer: %s", zip_strerror(za)));
        }

        int fileIndex = zip_file_add(za, fileName.c_str(), s, ZIP_FL_OVERWRITE);
        if(fileIndex < 0)
            return g_logger.fatal(stdext::format("can't add file %s to zip archive: %s", fileName, zip_strerror(za)));
        if (zip_set_file_compression(za, fileIndex, ZIP_CM_DEFLATE, 1) != 0)
            return g_logger.fatal("Can't set file compression level");
    }

    if (zip_close(za) < 0)
        return g_logger.fatal(stdext::format("can't close zip archive: %s", zip_strerror(za)));

    zip_stat_t zst;
    if (zip_source_stat(src, &zst) < 0)
        return g_logger.fatal(stdext::format("can't stat source: %s", zip_error_strerror(zip_source_error(src))));
    
    size_t zipSize = zst.size;    

    if (zip_source_open(src) < 0)
        return g_logger.fatal(stdext::format("can't open source: %s", zip_error_strerror(zip_source_error(src))));

    PHYSFS_file* file = PHYSFS_openWrite("data.zip");
    if (!file)
        return g_logger.fatal(stdext::format("can't open data.zip for writing: %s", PHYSFS_getErrorByCode(PHYSFS_getLastErrorCode())));

    static const size_t CHUNK_SIZE = 1024 * 1024;
    std::vector<char> chunk(CHUNK_SIZE);
    while (zipSize > 0) {
        size_t currentChunk = std::min<size_t>(zipSize, CHUNK_SIZE);
        if ((zip_uint64_t)zip_source_read(src, chunk.data(), currentChunk) < currentChunk)
            return g_logger.fatal(stdext::format("can't read data from source: %s", zip_error_strerror(zip_source_error(src))));
        PHYSFS_writeBytes(file, chunk.data(), currentChunk);
        zipSize -= currentChunk;
    }

    PHYSFS_close(file);
    zip_source_close(src);
    zip_source_free(src);

    remountArchive();
#else
    g_logger.fatal("updateData is unsupported");
#endif
}

void ResourceManager::updateExecutable(std::string fileName)
{
#if defined(ANDROID) || defined(FREE_VERSION)
    g_logger.fatal("Executable cannot be updated on android or in free version");
#else
    if (fileName.size() <= 2) {
        g_logger.fatal("Invalid executable name");
    }

    if (fileName[0] == '/')
        fileName = fileName.substr(1);

    auto dFile = g_http.getFile(fileName);
    if (!dFile)
        g_logger.fatal(stdext::format("Cannot find executable: %s in downloads", fileName));

    std::filesystem::path path(m_binaryPath);
    auto newBinary = path.stem().string() + "-" + std::to_string(time(nullptr)) + path.extension().string();
    g_logger.info(stdext::format("Updating binary file: %s", newBinary));
    std::filesystem::path newBinaryPath = m_binaryPath.parent_path() / newBinary;

    bool written = false;
    std::ofstream outFile(newBinaryPath, std::ios::binary | std::ios::trunc);
    if (outFile.is_open()) {
        outFile.write(reinterpret_cast<const char*>(dFile->response.data()), static_cast<std::streamsize>(dFile->response.size()));
        outFile.flush();
        written = outFile.good();
        outFile.close();
    }

    if (!written) {
        PHYSFS_file* file = PHYSFS_openWrite(newBinary.c_str());
        if (!file)
            return g_logger.fatal(stdext::format("can't open %s for writing: %s", newBinary, PHYSFS_getErrorByCode(PHYSFS_getLastErrorCode())));
        PHYSFS_writeBytes(file, dFile->response.data(), dFile->response.size());
        PHYSFS_close(file);
        newBinaryPath = std::filesystem::path(std::filesystem::u8path(PHYSFS_getWriteDir())) / newBinary;
    }

    // Ensure Application::restart() relaunches the freshly downloaded binary
    // so promotion to base executable happens in the same update cycle.
    m_restartBinaryPath = newBinaryPath;

#if defined(WIN32) && !defined(FREE_VERSION)
    installDlls(newBinaryPath.parent_path());
#endif
#endif
}

std::string ResourceManager::createArchive(const std::map<std::string, std::string>& files)
{
#ifdef __EMSCRIPTEN__
    return "";
#else
    if (files.empty()) return "";

    zip_source_t* src;
    zip_t* za;
    zip_error_t error;
    zip_error_init(&error);

    if ((src = zip_source_buffer_create(0, 0, 0, &error)) == NULL)
        stdext::throw_exception(stdext::format("can't create source: %s", zip_error_strerror(&error)));
    zip_source_keep(src);

    if ((za = zip_open_from_source(src, ZIP_TRUNCATE, &error)) == NULL)
        stdext::throw_exception(stdext::format("can't open zip from source: %s", zip_error_strerror(&error)));

    zip_error_fini(&error);

    for (auto& file : files) {
        if (file.first.empty() || file.second.empty())
            continue;

        zip_source_t* s;
        if ((s = zip_source_buffer(za, file.second.data(), file.second.size(), 0)) == NULL)
            stdext::throw_exception(stdext::format("can't create source buffer: %s", zip_strerror(za)));

        std::string fileName = file.first;
        if (fileName.size() > 1 && fileName[0] == '/')
            fileName = fileName.substr(1);

        int fileIndex = zip_file_add(za, fileName.c_str(), s, ZIP_FL_OVERWRITE);
        if (fileIndex < 0)
            stdext::throw_exception(stdext::format("can't add file %s to zip archive: %s", fileName, zip_strerror(za)));
//        if (zip_set_file_compression(za, fileIndex, ZIP_CM_DEFLATE, 1) != 0)
//            stdext::throw_exception("Can't set file compression level");
    }

    if (zip_close(za) < 0)
        stdext::throw_exception(stdext::format("can't close zip archive: %s", zip_strerror(za)));

    zip_stat_t zst;
    if (zip_source_stat(src, &zst) < 0)
        stdext::throw_exception(stdext::format("can't stat source: %s", zip_error_strerror(zip_source_error(src))));

    size_t zipSize = zst.size;

    if (zip_source_open(src) < 0)
        stdext::throw_exception(stdext::format("can't open source: %s", zip_error_strerror(zip_source_error(src))));

    std::string data(zipSize, '\0');
    if ((zip_uint64_t)zip_source_read(src, data.data(), data.size()) != data.size())
        stdext::throw_exception(stdext::format("can't read data from source: %s", zip_error_strerror(zip_source_error(src))));

    zip_source_close(src);
    zip_source_free(src);

    return data;
#endif
}

std::map<std::string, std::string> ResourceManager::decompressArchive(std::string dataOrPath)
{
    std::map<std::string, std::string> ret;
#ifdef __EMSCRIPTEN__
    return ret;
#else
    if (dataOrPath.size() < 64) {
        dataOrPath = readFileContents(dataOrPath);
    }

    zip_source_t* src;
    zip_t* za;
    zip_stat_t file_stat;
    zip_error_t error;
    zip_error_init(&error);
    zip_stat_init(&file_stat);

    if ((src = zip_source_buffer_create(dataOrPath.c_str(), dataOrPath.size(), 0, &error)) == NULL)
        stdext::throw_exception(stdext::format("unpackArchive: can't create source: %s", zip_error_strerror(&error)));

    if ((za = zip_open_from_source(src, ZIP_RDONLY, &error)) == NULL)
        stdext::throw_exception(stdext::format("unpackArchive: can't open zip from source: %s", zip_error_strerror(&error)));

    zip_int64_t entries = zip_get_num_entries(za, 0);
    for (zip_int64_t entry_idx = 0; entry_idx < entries; entry_idx++) {
        if (zip_stat_index(za, entry_idx, 0, &file_stat)) {
            stdext::throw_exception(stdext::format("unpackArchive: error stat-ing file at index %i: %s",
                                          (int)(entry_idx), zip_strerror(za)));
        }
        if (!(file_stat.valid & ZIP_STAT_NAME)) {
            g_logger.warning(stdext::format("warning: skipping entry at index %i with invalid name.",
                                            (int)entry_idx));
            continue;
        }
        std::string name(file_stat.name);
        if (name.empty()) continue;
        if (name[0] != '/')
            name = std::string("/") + name;
        if (name.back() == '/' || file_stat.size == 0) // dir
            continue;
        stdext::replace_all(name, "\\", "/");

        zip_file_t* file = zip_fopen_index(za, entry_idx, 0);
        if(!file)
            stdext::throw_exception(stdext::format("can't open file from zip archive: %s - %s", name, zip_strerror(za)));
        std::string buffer(file_stat.size, '\0');
        zip_fread(file, buffer.data(), buffer.size());
        zip_fclose(file);
        ret[name] = std::move(buffer);
    }

    if (zip_close(za) < 0)
        stdext::throw_exception(stdext::format("can't close zip archive: %s", zip_strerror(za)));
    zip_error_fini(&error);
    return ret; // success
#endif
}

#if defined(WIN32) && !defined(FREE_VERSION)
void ResourceManager::installDlls(std::filesystem::path dest)
{
    static std::list<std::string> dlls = {
        {"libEGL.dll"},
        {"libGLESv2.dll"},
        {"d3dcompiler_46.dll"},
        {"d3dcompiler_47.dll"}
    };

    int added_dlls = 0;
    for (auto& dll : dlls) {
        auto dll_path = m_binaryPath.parent_path();
        dll_path /= dll;
        if (!std::filesystem::exists(dll_path)) {
            continue;
        }
        auto out_path = dest;
        out_path /= dll;
        if (std::filesystem::exists(out_path)) {
            continue;
        }
        std::filesystem::copy_file(dll_path, out_path);
    }
}
#endif

#if defined(WITH_ENCRYPTION) && !defined(ANDROID)
void ResourceManager::encrypt(const std::string& seed) {
    const std::string dirsToCheck[] = { "data", "modules", "mods", "layouts" };
    const std::string luaExtension = ".lua";

    g_logger.setLogFile("encryption.log");
    g_logger.info("----------------------");

    std::queue<std::filesystem::path> toEncrypt;
    // you can add custom files here
    if (std::filesystem::exists(INIT_FILENAME_COMPILED))
        toEncrypt.push(std::filesystem::path(INIT_FILENAME_COMPILED));
    else
        toEncrypt.push(std::filesystem::path(INIT_FILENAME));

    for (auto& dir : dirsToCheck) {
        if (!std::filesystem::exists(dir))
            continue;
        for(auto&& entry : std::filesystem::recursive_directory_iterator(std::filesystem::path(dir))) {
            if (!std::filesystem::is_regular_file(entry.path()))
                continue;
            std::string str(entry.path().string());
            toEncrypt.push(entry.path());
        }
    }

    bool encryptForAndroid = seed.find("android") != std::string::npos;
    uint32_t uintseed = seed.empty() ? 0 : stdext::adler32((const uint8_t*)seed.c_str(), seed.size());

    while (!toEncrypt.empty()) {
        auto it = toEncrypt.front();
        toEncrypt.pop();
        std::ifstream in_file(it, std::ios::binary);
        if (!in_file.is_open())
            continue;
        std::string buffer(std::istreambuf_iterator<char>(in_file), {});
        in_file.close();
        if (buffer.size() >= 4 && buffer.substr(0, 4).compare("ENC3") == 0)
            continue; // already encrypted

        if (!encryptForAndroid && it.extension().string() == luaExtension && it.filename().string() != INIT_FILENAME) {
            std::string bytecode = g_lua.generateByteCode(buffer, it.string());
            if (bytecode.length() > 10) {
                buffer = bytecode;
                g_logger.info(stdext::format("%s - lua bytecode encrypted", it.string()));
            } else {
                g_logger.info(stdext::format("%s - lua but not bytecode encrypted", it.string()));
            }
        }

        if (!encryptBuffer(buffer, uintseed)) { // already encrypted
            g_logger.info(stdext::format("%s - already encrypted", it.string()));
            continue;
        }

        std::ofstream out_file(it, std::ios::binary);
        if (!out_file.is_open())
            continue;
        out_file.write(buffer.data(), buffer.size());
        out_file.close();
        g_logger.info(stdext::format("%s - encrypted", it.string()));
    }
}
#endif 

bool ResourceManager::decryptBuffer(std::string& buffer) {
#ifdef FREE_VERSION
    return false;
#else
    if (buffer.size() < 5)
        return true;

    if (buffer.substr(0, 4).compare("ENC3") != 0) {
        return false;
    }

    if (buffer.size() < 24)
        return false;

    uint64_t key = *(uint64_t*)&buffer[4];
    uint32_t compressed_size = *(uint32_t*)&buffer[12];
    uint32_t size = *(uint32_t*)&buffer[16];
    uint32_t adler = *(uint32_t*)&buffer[20];

    if (compressed_size != buffer.size() - 24 || size > 256 * 1024 * 1024)
        return false;

    g_crypt.bdecrypt((uint8_t*)&buffer[24], compressed_size, key);
    std::string new_buffer;
    new_buffer.resize(size);
    unsigned long new_buffer_size = new_buffer.size();
    if (uncompress((uint8_t*)new_buffer.data(), &new_buffer_size, (uint8_t*)&buffer[24], compressed_size) != Z_OK || new_buffer_size != size)
        return false;

    uint32_t addlerCheck = stdext::adler32((const uint8_t*)&new_buffer[0], size);
    if (adler != addlerCheck) {
        uint32_t cseed = adler ^ addlerCheck;
        if (m_customEncryption == 0) {
            m_customEncryption = cseed;
        }
        if ((addlerCheck ^ m_customEncryption) != adler) {
            return false;
        }
    }

    buffer = new_buffer;
    return true;
#endif
}

#ifdef WITH_ENCRYPTION
bool ResourceManager::encryptBuffer(std::string& buffer, uint32_t seed) {
    if (buffer.size() >= 4 && buffer.substr(0, 4).compare("ENC3") == 0)
        return false; // already encrypted

    // not random beacause it would require to update to new files each time
    int64_t key = stdext::adler32((const uint8_t*)&buffer[0], buffer.size());
    key <<= 32;
    key += stdext::adler32((const uint8_t*)&buffer[0], buffer.size() / 2);

    std::string new_buffer(24 + buffer.size() * 2, '0');
    new_buffer[0] = 'E';
    new_buffer[1] = 'N';
    new_buffer[2] = 'C';
    new_buffer[3] = '3';

    unsigned long dstLen = new_buffer.size() - 24;
    if (compress((uint8_t*)&new_buffer[24], &dstLen, (const uint8_t*)buffer.data(), buffer.size()) != Z_OK) {
        g_logger.error("Error while compressing");
        return false;
    }
    new_buffer.resize(24 + dstLen);

    *(int64_t*)&new_buffer[4] = key;
    *(uint32_t*)&new_buffer[12] = (uint32_t)dstLen;
    *(uint32_t*)&new_buffer[16] = (uint32_t)buffer.size();
    *(uint32_t*)&new_buffer[20] = ((uint32_t)stdext::adler32((const uint8_t*)&buffer[0], buffer.size())) ^ seed;

    g_crypt.bencrypt((uint8_t*)&new_buffer[0] + 24, new_buffer.size() - 24, key);
    buffer = new_buffer;
    return true;
}
#endif

void ResourceManager::setLayout(std::string layout)
{
    stdext::tolower(layout);
    stdext::replace_all(layout, "/", "");
    if (layout == "default") {
        layout = "";
    }
    if (!layout.empty() && !PHYSFS_exists((std::string("/layouts/") + layout).c_str())) {
        g_logger.error(stdext::format("Layour %s doesn't exist, using default", layout));
        return;
    }
    m_layout = layout;
}

void ResourceManager::requireTrustedResource(const std::string& path)
{
#ifndef ROOKHAVEN_QA_CLIENT
    const auto resolved = resolvePath(path);
    const char* origin = PHYSFS_getRealDir(resolved.c_str());
    if (!m_loadedFromArchive || RookhavenResources::files.count(resolved) != 1 ||
        !origin || std::string(origin) != "memory_data.zip")
        stdext::throw_exception(stdext::format("Unapproved client resource: %s", resolved));
#endif
}

void ResourceManager::checkResourceRead(const std::string& path)
{
#ifndef ROOKHAVEN_QA_CLIENT
    const auto extension = std::filesystem::path(path).extension().string();
    if (path.rfind("/modules/", 0) == 0 || path.rfind("/layouts/", 0) == 0 ||
        path.rfind("/data/", 0) == 0 || extension == ".lua" || extension == ".luac" ||
        extension == ".otmod" || extension == ".otui")
        requireTrustedResource(path);
#endif
}

bool ResourceManager::validateArchive(const std::vector<uint8_t>& data)
{
#ifndef ROOKHAVEN_QA_CLIENT
    zip_error_t error;
    zip_error_init(&error);
    auto source = zip_source_buffer_create(data.data(), data.size(), 0, &error);
    zip_error_fini(&error);
    if (!source)
        return false;
    auto archive = zip_open_from_source(source, ZIP_RDONLY, nullptr);
    if (!archive) {
        zip_source_free(source);
        return false;
    }
    std::set<std::string> seen;
    bool valid = true;
    const auto count = zip_get_num_entries(archive, 0);
    for (zip_int64_t i = 0; valid && i < count; ++i) {
        zip_stat_t stat;
        if (zip_stat_index(archive, i, 0, &stat) != 0 || !stat.name) {
            valid = false;
            break;
        }
        std::string name(stat.name);
        // No aliases, traversal, duplicate names or files outside the build manifest.
        if (name.empty() || name.front() == '/' || name.find('\\') != std::string::npos ||
            name.find(':') != std::string::npos || name.find("..") != std::string::npos ||
            name.find("//") != std::string::npos || name.rfind("./", 0) == 0) {
            valid = false;
            break;
        }
        if (name.back() == '/')
            continue;
        const auto expected = RookhavenResources::files.find("/" + name);
        if (expected == RookhavenResources::files.end() || !seen.insert(name).second ||
            stat.size > expected->second.size * 2 + 1024) {
            valid = false;
            break;
        }
        auto file = zip_fopen_index(archive, i, 0);
        if (!file) {
            valid = false;
            break;
        }
        std::string bytes(static_cast<size_t>(stat.size), '\0');
        valid = zip_fread(file, bytes.data(), bytes.size()) == static_cast<zip_int64_t>(bytes.size());
        zip_fclose(file);
        if (valid && bytes.size() >= 4 && bytes.compare(0, 4, "ENC3") == 0) {
            uint32_t decodedSize = 0;
            if (bytes.size() >= 24)
                memcpy(&decodedSize, bytes.data() + 16, sizeof(decodedSize));
            valid = bytes.size() >= 24 && decodedSize == expected->second.size && decryptBuffer(bytes);
        }
        valid = valid && bytes.size() == expected->second.size &&
            g_crypt.sha256Encode(bytes, false) == expected->second.hash;
        if (!valid)
            g_logger.error(stdext::format("Client resource verification failed: %s", name));
    }
    zip_discard(archive);
    if (!valid || seen.size() != RookhavenResources::files.size()) {
        g_logger.error("Client archive does not match the executable's resource manifest.");
        return false;
    }
    g_logger.info(std::string("Verified resource manifest: ") + RookhavenResources::fingerprint);
#endif
    return true;
}

bool ResourceManager::mountMemoryData(const std::shared_ptr<std::vector<uint8_t>>& data)
{
    if (!data || data->size() < 1024)
        return false;

    if (!validateArchive(*data))
        return false;

    if (PHYSFS_mountMemory(data->data(), data->size(), nullptr,
                           "memory_data.zip", "/", 0)) {
        // Check for init.luac (bytecode) first, then init.lua
        if (PHYSFS_exists(INIT_FILENAME_COMPILED.c_str()) || PHYSFS_exists(INIT_FILENAME.c_str())) {
            m_loadedFromArchive = true;
            m_memoryData = data;
            return true;
        }
        PHYSFS_unmount("memory_data.zip");
    }
    return false;
}

void ResourceManager::unmountMemoryData()
{
    if (!m_memoryData)
        return;

    if (!PHYSFS_unmount("memory_data.zip")) {
        g_logger.fatal(stdext::format("Unable to unmount memory data", PHYSFS_getErrorByCode(PHYSFS_getLastErrorCode())));
    }
    m_memoryData = nullptr;
    m_loadedFromMemory = false;
    m_loadedFromArchive = false;
}
