#ifndef UNICODE
#define UNICODE
#endif
#ifndef _UNICODE
#define _UNICODE
#endif
#include <windows.h>
#include <shlobj.h>
#include <shlwapi.h>
#include <shellapi.h>
#include <string>
#include <vector>
#include <fstream>

#pragma comment(lib, "shlwapi.lib")
#pragma comment(lib, "shell32.lib")
#pragma comment(lib, "user32.lib")
#pragma comment(lib, "gdi32.lib")
#pragma comment(lib, "advapi32.lib")

#define IDI_APPICON 101
#define IDC_PATH_EDIT 1001
#define IDC_BROWSE    1002
#define IDC_ADD_PATH  1003
#define IDC_VSCODE    1004
#define IDC_INSTALL   1005
#define IDC_STATUS    1006

static HINSTANCE g_hInst;
static HFONT g_font;
static HFONT g_titleFont;

static std::wstring GetEnv(const wchar_t* name) {
    DWORD n = GetEnvironmentVariableW(name, NULL, 0);
    if (n == 0) return L"";
    std::wstring buf(n, L'\0');
    GetEnvironmentVariableW(name, &buf[0], n);
    if (!buf.empty() && buf.back() == L'\0') buf.pop_back();
    return buf;
}

static std::wstring DefaultInstallDir() {
    std::wstring local = GetEnv(L"LOCALAPPDATA");
    if (local.empty()) local = L"C:\\Nostalgia";
    return local + L"\\Nostalgia";
}

static std::wstring ExeDir() {
    wchar_t path[MAX_PATH];
    GetModuleFileNameW(NULL, path, MAX_PATH);
    PathRemoveFileSpecW(path);
    return path;
}

static bool DirExists(const std::wstring& p) {
    DWORD a = GetFileAttributesW(p.c_str());
    return (a != INVALID_FILE_ATTRIBUTES) && (a & FILE_ATTRIBUTE_DIRECTORY);
}

static void MakeDir(const std::wstring& p) {
    SHCreateDirectoryExW(NULL, p.c_str(), NULL);
}

static bool CopyOne(const std::wstring& src, const std::wstring& dst) {
    return CopyFileW(src.c_str(), dst.c_str(), FALSE) != 0;
}

static void SetStatus(HWND hwnd, const std::wstring& text) {
    SetWindowTextW(GetDlgItem(hwnd, IDC_STATUS), text.c_str());
}

static void AppendUserPath(const std::wstring& dir) {
    HKEY hKey;
    if (RegCreateKeyExW(HKEY_CURRENT_USER, L"Environment", 0, NULL, 0, KEY_READ | KEY_WRITE, NULL, &hKey, NULL) != ERROR_SUCCESS)
        return;
    wchar_t buf[32767];
    DWORD type = REG_EXPAND_SZ;
    DWORD size = sizeof(buf);
    std::wstring cur;
    if (RegQueryValueExW(hKey, L"Path", NULL, &type, (LPBYTE)buf, &size) == ERROR_SUCCESS) {
        cur = buf;
    }
    std::wstring normDir = dir;
    while (!normDir.empty() && (normDir.back() == L'\\' || normDir.back() == L'/')) normDir.pop_back();
    std::wstring curLower = cur;
    std::wstring dirLower = normDir;
    for (auto &c : curLower) c = towlower(c);
    for (auto &c : dirLower) c = towlower(c);
    if (curLower.find(dirLower) == std::wstring::npos) {
        std::wstring out = cur;
        if (!out.empty() && out.back() != L';') out += L";";
        out += normDir;
        RegSetValueExW(hKey, L"Path", 0, REG_EXPAND_SZ, (const BYTE*)out.c_str(), (DWORD)((out.size() + 1) * sizeof(wchar_t)));
    }
    RegCloseKey(hKey);
    SendMessageTimeoutW(HWND_BROADCAST, WM_SETTINGCHANGE, 0, (LPARAM)L"Environment", SMTO_ABORTIFHUNG, 5000, NULL);
}

static std::wstring Join(const std::wstring& a, const std::wstring& b) {
    if (a.empty()) return b;
    if (a.back() == L'\\' || a.back() == L'/') return a + b;
    return a + L"\\" + b;
}

static bool FileExistsW(const std::wstring& p) {
    DWORD a = GetFileAttributesW(p.c_str());
    return (a != INVALID_FILE_ATTRIBUTES) && !(a & FILE_ATTRIBUTE_DIRECTORY);
}

static void CopyExamples(const std::wstring& srcRoot, const std::wstring& dstRoot) {
    std::wstring src = Join(srcRoot, L"examples");
    std::wstring dst = Join(dstRoot, L"examples");
    if (!DirExists(src)) return;
    MakeDir(dst);
    WIN32_FIND_DATAW fd;
    HANDLE h = FindFirstFileW(Join(src, L"*").c_str(), &fd);
    if (h == INVALID_HANDLE_VALUE) return;
    do {
        if (fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) continue;
        std::wstring name = fd.cFileName;
        // копируем только исходники примеров
        if (name.size() >= 4) {
            std::wstring ext = name.substr(name.size() - 4);
            for (auto &c : ext) c = towlower(c);
            if (ext == L".nos" || ext == L".txt" || ext == L".md") {
                CopyOne(Join(src, name), Join(dst, name));
            }
        }
    } while (FindNextFileW(h, &fd));
    FindClose(h);
}

static void DoInstall(HWND hwnd) {
    wchar_t pathBuf[MAX_PATH];
    GetWindowTextW(GetDlgItem(hwnd, IDC_PATH_EDIT), pathBuf, MAX_PATH);
    std::wstring installDir = pathBuf;
    if (installDir.empty()) { SetStatus(hwnd, L"Укажи папку установки."); return; }

    bool addPath = SendMessageW(GetDlgItem(hwnd, IDC_ADD_PATH), BM_GETCHECK, 0, 0) == BST_CHECKED;
    bool addVsCode = SendMessageW(GetDlgItem(hwnd, IDC_VSCODE), BM_GETCHECK, 0, 0) == BST_CHECKED;

    std::wstring src = ExeDir();
    MakeDir(installDir);

    const wchar_t* files[] = {
        L"nostalgia.ps1", L"nostalgia.cmd", L"nostalgia.h", L"diagnostics.json",
        L"README.md", L"base.txt", L"GITHUB.md", L".gitignore",
        L"install.ps1", L"install.cmd", L"install-vscode.ps1", L"install-vscode.cmd"
    };

    int copied = 0;
    std::wstring missing;
    for (auto f : files) {
        std::wstring s = Join(src, f);
        std::wstring d = Join(installDir, f);
        if (FileExistsW(s)) {
            if (CopyOne(s, d)) copied++;
            else missing += std::wstring(L"Не удалось скопировать: ") + f + L"\r\n";
        }
    }

    // examples
    CopyExamples(src, installDir);

    // vscode extension payload (если лежит рядом)
    std::wstring vsSrc = Join(src, L"vscode-nostalgia");
    std::wstring vsDst = Join(installDir, L"vscode-nostalgia");
    if (DirExists(vsSrc)) {
        // простое копирование через xcopy (надёжнее вручную для дерева)
        std::wstring cmd = L"/E /I /Y \"" + vsSrc + L"\" \"" + vsDst + L"\"";
        ShellExecuteW(NULL, L"open", L"xcopy", cmd.c_str(), NULL, SW_HIDE);
    }

    if (addPath) {
        AppendUserPath(installDir);
    }

    if (addVsCode) {
        std::wstring vsScript = Join(installDir, L"install-vscode.cmd");
        if (!FileExistsW(vsScript)) vsScript = Join(src, L"install-vscode.cmd");
        if (FileExistsW(vsScript)) {
            ShellExecuteW(NULL, L"open", vsScript.c_str(), NULL, installDir.c_str(), SW_SHOWNORMAL);
        }
    }

    std::wstring msg = L"Установлено файлов: " + std::to_wstring(copied) + L"\r\nПапка: " + installDir;
    if (addPath) msg += L"\r\nPATH: добавлен (открой новый терминал).";
    if (addVsCode) msg += L"\r\nVS Code: запущена установка поддержки.";
    if (!missing.empty()) msg += L"\r\n\r\nПредупреждения:\r\n" + missing;
    msg += L"\r\n\r\nПроверка: nostalgia.cmd examples\\test.nos -Build";
    SetStatus(hwnd, msg);
    MessageBoxW(hwnd, msg.c_str(), L"Nostalgia Setup", MB_OK | MB_ICONINFORMATION);
}

static void OnBrowse(HWND hwnd) {
    BROWSEINFOW bi = {};
    bi.hwndOwner = hwnd;
    bi.lpszTitle = L"Выбери папку установки Ностальгии";
    bi.ulFlags = BIF_RETURNONLYFSDIRS | BIF_NEWDIALOGSTYLE;
    PIDLIST_ABSOLUTE pidl = SHBrowseForFolderW(&bi);
    if (pidl) {
        wchar_t path[MAX_PATH];
        if (SHGetPathFromIDListW(pidl, path)) {
            std::wstring p = path;
            // если выбрали не саму папку Nostalgia, добавим подпапку
            std::wstring lower = p;
            for (auto &c: lower) c = towlower(c);
            if (lower.find(L"\\nostalgia") == std::wstring::npos) p = Join(p, L"Nostalgia");
            SetWindowTextW(GetDlgItem(hwnd, IDC_PATH_EDIT), p.c_str());
        }
        CoTaskMemFree(pidl);
    }
}

static LRESULT CALLBACK WndProc(HWND hwnd, UINT msg, WPARAM wParam, LPARAM lParam) {
    switch (msg) {
    case WM_CREATE: {
        g_font = CreateFontW(-15, 0,0,0, FW_NORMAL, FALSE,FALSE,FALSE, DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY, DEFAULT_PITCH|FF_DONTCARE, L"Segoe UI");
        g_titleFont = CreateFontW(-24, 0,0,0, FW_BOLD, FALSE,FALSE,FALSE, DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY, DEFAULT_PITCH|FF_DONTCARE, L"Segoe UI");

        HWND t = CreateWindowW(L"STATIC", L"Установка НОСТАЛЬГИИ", WS_CHILD|WS_VISIBLE, 20, 16, 520, 32, hwnd, NULL, g_hInst, NULL);
        SendMessageW(t, WM_SETFONT, (WPARAM)g_titleFont, TRUE);
        HWND s = CreateWindowW(L"STATIC", L"Компилятор мемного C++ (.nos -> .cpp -> .exe).", WS_CHILD|WS_VISIBLE, 20, 52, 520, 20, hwnd, NULL, g_hInst, NULL);
        SendMessageW(s, WM_SETFONT, (WPARAM)g_font, TRUE);

        HWND l1 = CreateWindowW(L"STATIC", L"Куда установить язык/компилятор:", WS_CHILD|WS_VISIBLE, 20, 90, 400, 20, hwnd, NULL, g_hInst, NULL);
        SendMessageW(l1, WM_SETFONT, (WPARAM)g_font, TRUE);
        HWND e = CreateWindowW(L"EDIT", DefaultInstallDir().c_str(), WS_CHILD|WS_VISIBLE|WS_BORDER|ES_AUTOHSCROLL, 20, 114, 430, 28, hwnd, (HMENU)IDC_PATH_EDIT, g_hInst, NULL);
        SendMessageW(e, WM_SETFONT, (WPARAM)g_font, TRUE);
        HWND b = CreateWindowW(L"BUTTON", L"Обзор...", WS_CHILD|WS_VISIBLE, 458, 114, 92, 28, hwnd, (HMENU)IDC_BROWSE, g_hInst, NULL);
        SendMessageW(b, WM_SETFONT, (WPARAM)g_font, TRUE);

        HWND c1 = CreateWindowW(L"BUTTON", L"Добавить в PATH (можно пользоваться из терминала: nostalgia.cmd)", WS_CHILD|WS_VISIBLE|BS_AUTOCHECKBOX, 20, 160, 540, 24, hwnd, (HMENU)IDC_ADD_PATH, g_hInst, NULL);
        SendMessageW(c1, WM_SETFONT, (WPARAM)g_font, TRUE);
        SendMessageW(c1, BM_SETCHECK, BST_CHECKED, 0);

        HWND c2 = CreateWindowW(L"BUTTON", L"Установить поддержку VS Code (подсветка/иконки для .nos)", WS_CHILD|WS_VISIBLE|BS_AUTOCHECKBOX, 20, 188, 540, 24, hwnd, (HMENU)IDC_VSCODE, g_hInst, NULL);
        SendMessageW(c2, WM_SETFONT, (WPARAM)g_font, TRUE);
        SendMessageW(c2, BM_SETCHECK, BST_CHECKED, 0);

        HWND hint = CreateWindowW(L"STATIC", L"Требование для сборки .exe: g++ (MinGW-w64). Сам .nos -> .cpp переводится без g++.", WS_CHILD|WS_VISIBLE, 20, 228, 540, 20, hwnd, NULL, g_hInst, NULL);
        SendMessageW(hint, WM_SETFONT, (WPARAM)g_font, TRUE);

        HWND install = CreateWindowW(L"BUTTON", L"Установить", WS_CHILD|WS_VISIBLE|BS_DEFPUSHBUTTON, 340, 270, 100, 32, hwnd, (HMENU)IDC_INSTALL, g_hInst, NULL);
        SendMessageW(install, WM_SETFONT, (WPARAM)g_font, TRUE);
        HWND closeBtn = CreateWindowW(L"BUTTON", L"Закрыть", WS_CHILD|WS_VISIBLE, 450, 270, 100, 32, hwnd, (HMENU)IDCANCEL, g_hInst, NULL);
        SendMessageW(closeBtn, WM_SETFONT, (WPARAM)g_font, TRUE);

        HWND status = CreateWindowW(L"EDIT", L"Готов к установке.", WS_CHILD|WS_VISIBLE|WS_BORDER|ES_MULTILINE|ES_AUTOVSCROLL|ES_READONLY, 20, 320, 530, 120, hwnd, (HMENU)IDC_STATUS, g_hInst, NULL);
        SendMessageW(status, WM_SETFONT, (WPARAM)g_font, TRUE);
        return 0;
    }
    case WM_COMMAND:
        switch (LOWORD(wParam)) {
        case IDC_BROWSE: OnBrowse(hwnd); return 0;
        case IDC_INSTALL: DoInstall(hwnd); return 0;
        case IDCANCEL: DestroyWindow(hwnd); return 0;
        }
        break;
    case WM_DESTROY:
        if (g_font) DeleteObject(g_font);
        if (g_titleFont) DeleteObject(g_titleFont);
        PostQuitMessage(0);
        return 0;
    }
    return DefWindowProcW(hwnd, msg, wParam, lParam);
}

int WINAPI wWinMain(HINSTANCE hInst, HINSTANCE, PWSTR, int nCmdShow) {
    g_hInst = hInst;
    CoInitialize(NULL);
    const wchar_t* cls = L"NostalgiaSetupWindow";
    WNDCLASSW wc = {};
    wc.lpfnWndProc = WndProc;
    wc.hInstance = hInst;
    wc.lpszClassName = cls;
    wc.hbrBackground = (HBRUSH)(COLOR_WINDOW+1);
    wc.hCursor = LoadCursor(NULL, IDC_ARROW);
    wc.hIcon = LoadIconW(hInst, MAKEINTRESOURCEW(IDI_APPICON));
    RegisterClassW(&wc);

    HWND hwnd = CreateWindowExW(0, cls, L"Nostalgia Setup 1.0.0", WS_OVERLAPPED | WS_CAPTION | WS_SYSMENU | WS_MINIMIZEBOX,
        CW_USEDEFAULT, CW_USEDEFAULT, 590, 500, NULL, NULL, hInst, NULL);
    ShowWindow(hwnd, nCmdShow);
    UpdateWindow(hwnd);

    MSG msg;
    while (GetMessageW(&msg, NULL, 0, 0)) {
        TranslateMessage(&msg);
        DispatchMessageW(&msg);
    }
    CoUninitialize();
    return 0;
}
