"""Extract the actual Windows cleanup lambda for an isolated native process test.

Compile the generated C++ with the client's Boost headers and MSVC /std:c++17.
Run only in a background test session: the negative control intentionally uses
the old console-creating launch. No client profile, graphics or server is needed.
"""
from pathlib import Path
import argparse
import hashlib

parser = argparse.ArgumentParser()
parser.add_argument('--source', type=Path, required=True)
parser.add_argument('--output', type=Path, required=True)
args = parser.parse_args()
source = args.source.read_text(encoding='utf-8-sig')
start = source.index('    auto scheduleDeleteSelf = ')
end = source.index('\n    };', start) + len('\n    };')
cleanup = source[start:end]
assert cleanup.count('deleter.detach();') == 1
assert cleanup.count('boost::process::v1::windows::create_no_window,') == 1
# Observe the real child before detaching; leave command construction and flags intact.
cleanup = cleanup.replace('deleter.detach();', 'observe(deleter.id());\n        deleter.detach();')
cleanup = cleanup.replace('boost::process::v1::start_dir = dir.string());',
                          'boost::process::v1::start_dir = dir.string(), launch_probe{});')
old = cleanup.replace('boost::process::v1::windows::create_no_window,', '')
template = r'''
#define NOMINMAX
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <tlhelp32.h>
#include <boost/process/v1.hpp>
#include <boost/process/v1/windows.hpp>
#include <boost/process/v1/extend.hpp>
#include <filesystem>
#include <fstream>
#include <stdexcept>
#include <string>
#include <vector>
#pragma comment(lib, "user32.lib")
namespace fs = std::filesystem;
static HANDLE helper = nullptr;
static DWORD helperPid = 0;
static bool expectConsole = false;
static int observed = 0;
static std::ofstream report;
static void require(bool ok, const char* why) { if (!ok) throw std::runtime_error(why); }
struct launch_probe : boost::process::v1::extend::handler {
    template<class Executor> void on_success(Executor& exec) const {
        const bool noWindow = (exec.creation_flags & CREATE_NO_WINDOW) != 0;
        require(noWindow != expectConsole, "Actual CreateProcess console flag differs");
        report << "CREATE_NO_WINDOW=" << noWindow << '\n' << std::flush;
    }
};
static bool hasVisibleConsole(DWORD pid) {
    FreeConsole();
    SetLastError(0);
    if (AttachConsole(pid)) {
        const auto window = GetConsoleWindow();
        const bool visible = window && IsWindowVisible(window);
        report << "console pid=" << pid << " window=" << reinterpret_cast<uintptr_t>(window)
               << " visible=" << visible << '\n' << std::flush;
        FreeConsole(); return visible;
    }
    const auto error = GetLastError();
    if (error != ERROR_INVALID_HANDLE)
        throw std::runtime_error("Console observation failed, Win32=" + std::to_string(error));
    return false;
}
static void observe(DWORD pid) {
    helperPid = pid;
    helper = OpenProcess(SYNCHRONIZE | PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
    require(helper != nullptr, "Cannot observe cleanup helper");
    Sleep(200); // Let Windows finish the new console process's initialization.
    require(WaitForSingleObject(helper, 0) == WAIT_TIMEOUT, "Helper exited before observation");
    // The file remains locked here, so the helper is alive throughout this check.
    const bool visible = hasVisibleConsole(pid);
    if (!expectConsole) require(!visible, "Fixed cleanup created a visible console");
    ++observed;
}
static void launch(const fs::path& dir, const fs::path& target, bool old) {
    FreeConsole(); // Match the GUI client's lack of an inherited console.
    if (old) {
__OLD__
        scheduleDeleteSelf(target);
    } else {
__CURRENT__
        scheduleDeleteSelf(target);
    }
}
static void waitHelper(DWORD timeout) {
    require(helper != nullptr, "Missing helper handle");
    require(WaitForSingleObject(helper, timeout) == WAIT_OBJECT_0, "Cleanup exceeded bounded wait");
    DWORD code = 1;
    require(GetExitCodeProcess(helper, &code) != 0, "Cannot read helper exit");
    // A timed-out DEL may retain a nonzero status; bounded exit is the contract.
    CloseHandle(helper); helper = nullptr;
}
static bool pingHasNoConsole() {
    for (int n = 0; n < 20; ++n) {
        HANDLE snapshot = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
        require(snapshot != INVALID_HANDLE_VALUE, "Process snapshot failed");
        PROCESSENTRY32 entry{}; entry.dwSize = sizeof(entry);
        DWORD ping = 0;
        if (Process32First(snapshot, &entry)) do {
            if (entry.th32ParentProcessID == helperPid &&
                _stricmp(entry.szExeFile, "PING.EXE") == 0) { ping = entry.th32ProcessID; break; }
        } while (Process32Next(snapshot, &entry));
        CloseHandle(snapshot);
        if (ping) {
            // Parent keeps the target locked; PING provides its normal one-second delay.
            return !hasVisibleConsole(ping);
        }
        Sleep(25);
    }
    throw std::runtime_error("Did not observe the retry-delay child");
}
int main(int argc, char** argv) {
    if (argc != 2) return 2;
    fs::path root = fs::absolute(argv[1]);
    if (fs::exists(root)) return 3;
    fs::create_directories(root);
    report.open(root / "result.txt");
    HANDLE lock = INVALID_HANDLE_VALUE;
    try {
        const auto dir = root / "Client files (test) & spaces";
        fs::create_directory(dir);
        const auto target = dir / "RookhavenClient-123456.exe";
        const auto base = dir / "RookhavenClient.exe";
        const auto other = dir / "OtherClient.exe";
        std::ofstream(base) << "keep base";
        std::ofstream(other) << "keep unrelated";
        launch(dir, target, false);
        require(observed == 0, "Missing target started a helper");
        report << "PASS missing target creates no process\n" << std::flush;
        for (int mode = 0; mode < 3; ++mode) {
            std::ofstream(target) << "owned test file";
            lock = CreateFileA(target.string().c_str(), GENERIC_READ,
                               FILE_SHARE_READ | FILE_SHARE_WRITE, nullptr, OPEN_EXISTING, 0, nullptr);
            require(lock != INVALID_HANDLE_VALUE, "Cannot lock test file");
            expectConsole = mode == 0;
            launch(dir, target, mode == 0);
            require(fs::exists(target), "Locked target was removed");
            if (mode != 0) require(pingHasNoConsole(), "Retry-delay child created a console");
            if (mode == 2) {
                waitHelper(40000);
                require(fs::exists(target), "Permanently locked target should remain");
                report << "PASS permanently locked file: bounded silent exit\n";
                CloseHandle(lock); lock = INVALID_HANDLE_VALUE;
                fs::remove(target);
            } else {
                Sleep(1200);
                require(fs::exists(target), "Retry did not preserve the held file");
                CloseHandle(lock); lock = INVALID_HANDLE_VALUE;
                waitHelper(6000);
                require(!fs::exists(target), "Unlocked target was not cleaned up");
                report << (mode == 0 ? "PASS negative control lacks CREATE_NO_WINDOW; deletion works\n"
                                    : "PASS fixed helper and retry child have no visible console; deletion works\n");
            }
            report.flush();
        }
        require(fs::exists(base) && fs::exists(other), "Cleanup removed unrelated files");
        report << "PASS base and unrelated executable preserved\nPASS ALL\n";
        return 0;
    } catch (const std::exception& error) {
        report << "FAIL " << error.what() << '\n' << std::flush;
        if (lock != INVALID_HANDLE_VALUE) CloseHandle(lock);
        // Only an explicitly observed test helper can be waited on here.
        if (helper) { WaitForSingleObject(helper, 40000); CloseHandle(helper); }
        return 1;
    }
}
'''
args.output.parent.mkdir(parents=True, exist_ok=True)
args.output.write_text(template.replace('__OLD__', old).replace('__CURRENT__', cleanup), encoding='utf-8')
print('Generated native probe from source SHA256', hashlib.sha256(args.source.read_bytes()).hexdigest())
