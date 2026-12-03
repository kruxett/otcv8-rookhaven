#ifdef __EMSCRIPTEN__

#include "platform.h"
#include <emscripten.h>
#include <filesystem>
#include <sys/stat.h>

namespace fs = std::filesystem;

void Platform::processArgs(std::vector<std::string>&) {}
bool Platform::spawnProcess(std::string, const std::vector<std::string>&) { return false; }
int Platform::getProcessId() { return 0; }
bool Platform::isProcessRunning(const std::string&) { return false; }
bool Platform::killProcess(const std::string&) { return false; }
std::string Platform::getTempPath() { return "/tmp/"; }
std::string Platform::getCurrentDir() { return fs::current_path().string(); }

bool Platform::copyFile(std::string from, std::string to)
{
    std::error_code error;
    return fs::copy_file(from, to, fs::copy_options::overwrite_existing, error);
}

bool Platform::fileExists(std::string file)
{
    std::error_code error;
    return fs::exists(file, error);
}

bool Platform::removeFile(std::string file)
{
    std::error_code error;
    return fs::remove(file, error);
}

ticks_t Platform::getFileModificationTime(std::string file)
{
    struct stat status;
    return stat(file.c_str(), &status) == 0 ? status.st_mtime : 0;
}

bool Platform::openUrl(std::string url, bool)
{
    if (url.compare(0, 8, "https://") != 0 && url.compare(0, 7, "http://") != 0)
        return false;
    return MAIN_THREAD_EM_ASM_INT({
        const tab = window.open(UTF8ToString($0), '_blank');
        if (!tab) return 0;
        tab.opener = null;
        return 1;
    }, url.c_str()) != 0;
}

bool Platform::openDir(std::string, bool) { return false; }
std::string Platform::getCPUName() { return "WebAssembly"; }
double Platform::getTotalSystemMemory() { return 0; }
double Platform::getMemoryUsage() { return 0; }
std::string Platform::getOSName() { return "Browser"; }
std::string Platform::traceback(const std::string& where, int, int) { return where; }
std::vector<std::string> Platform::getMacAddresses() { return {}; }
std::string Platform::getUserName() { return {}; }
std::vector<std::string> Platform::getDlls() { return {}; }
std::vector<std::string> Platform::getProcesses() { return {}; }
std::vector<std::string> Platform::getWindows() { return {}; }

#endif
