#ifndef NOSTALGIA_H
#define NOSTALGIA_H

// Единственная библиотека НОСТАЛЬГИИ.
// Подключай одной строкой:  #include "nostalgia.h"
//
// Внутри: UTF-8 в консоли, пауза до любой клавиши, примитивы «Я художник»
// и маленький GDI-движок для окошек. В сгенерированный .cpp ничего больше не вшивается.

#if defined(_WIN32)
#ifndef NOMINMAX
#define NOMINMAX
#endif
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#include <conio.h>
#else
#include <iostream>
#endif

#include <cstdio>
#include <cstring>
#include <string>
#include <vector>

// --- UTF-8 в консоли: чтобы кириллица не превращалась в кракозябры ---
// Работает и при запуске .exe двойным кликом.
#if defined(_WIN32)
namespace {
    struct ns_codepage {
        ns_codepage() {
            SetConsoleOutputCP(65001);
            SetConsoleCP(65001);
        }
    } ns_codepage_object;
}
#endif

// --- Пауза: ждём нажатия любой клавиши ---
static void ns_pause() {
#if defined(_WIN32)
    // Если stdin — не консоль (тесты, перенаправленный ввод), не висим.
    HANDLE h = GetStdHandle(STD_INPUT_HANDLE);
    DWORD mode = 0;
    if (h == INVALID_HANDLE_VALUE || !GetConsoleMode(h, &mode)) return;
    while (_kbhit()) { (void)_getch(); }
    (void)_getch();
#else
    std::cin.clear();
    std::cin.get();
#endif
}

#if defined(_WIN32)

// --- Я художник: примитивы отрисовки в консоли ---
static void ns_pixel(int x, int y, char ch) {
    COORD c;
    c.X = (SHORT)x;
    c.Y = (SHORT)y;
    SetConsoleCursorPosition(GetStdHandle(STD_OUTPUT_HANDLE), c);
    putchar(ch);
}

static void ns_circle(int cx, int cy, int r, char ch) {
    for (int y = -r; y <= r; ++y) {
        for (int x = -r; x <= r; ++x) {
            if (x * x + y * y <= r * r) { ns_pixel(cx + x, cy + y, ch); }
        }
    }
}

static void ns_rectangle(int x1, int y1, int x2, int y2, char ch) {
    for (int y = y1; y <= y2; ++y) {
        for (int x = x1; x <= x2; ++x) { ns_pixel(x, y, ch); }
    }
}

// --- Окошки Win32: свой собственный маленький GDI-движок ---
static std::wstring ns_wide(const char* s) {
    if (!s || !*s) return L"";
    int n = MultiByteToWideChar(CP_UTF8, 0, s, -1, 0, 0);
    if (n <= 1) return L"";
    std::wstring w((size_t)(n - 1), L'\0');
    MultiByteToWideChar(CP_UTF8, 0, s, -1, &w[0], n);
    return w;
}

struct NsWindow {
    HWND hwnd;
    HDC mem;
    HBITMAP bmp;
    HGDIOBJ oldBmp;
    int w, h;
    COLORREF color;
    HFONT font;
};

static NsWindow ns_window = { 0, 0, 0, 0, 640, 480, RGB(0, 0, 0), 0 };

struct NsHamster {
    int x, y, w, h;
    bool pressed;
    std::string label;
};

static std::vector<NsHamster> ns_hamsters;

static void ns_hamster_click(int x, int y) {
    for (size_t i = 0; i < ns_hamsters.size(); ++i) {
        NsHamster& b = ns_hamsters[i];
        if (x >= b.x && x <= b.x + b.w && y >= b.y && y <= b.y + b.h) {
            b.pressed = true;
        }
    }
}

static void ns_redraw() {
    if (!ns_window.hwnd || !ns_window.mem) return;
    HDC dc = GetDC(ns_window.hwnd);
    BitBlt(dc, 0, 0, ns_window.w, ns_window.h, ns_window.mem, 0, 0, SRCCOPY);
    ReleaseDC(ns_window.hwnd, dc);
}

static LRESULT CALLBACK ns_window_proc(HWND h, UINT msg, WPARAM wp, LPARAM lp) {
    if (msg == WM_PAINT) {
        PAINTSTRUCT ps;
        HDC dc = BeginPaint(h, &ps);
        if (ns_window.mem) BitBlt(dc, 0, 0, ns_window.w, ns_window.h, ns_window.mem, 0, 0, SRCCOPY);
        EndPaint(h, &ps);
        return 0;
    }
    if (msg == WM_LBUTTONDOWN) {
        ns_hamster_click(LOWORD(lp), HIWORD(lp));
        return 0;
    }
    if (msg == WM_CLOSE) { DestroyWindow(h); return 0; }
    if (msg == WM_DESTROY) { PostQuitMessage(0); return 0; }
    return DefWindowProc(h, msg, wp, lp);
}

static void ns_window_create(const char* title, int w, int h) {
    if (w <= 0) w = 640;
    if (h <= 0) h = 480;
    WNDCLASSW wc;
    std::memset(&wc, 0, sizeof(wc));
    wc.lpfnWndProc = ns_window_proc;
    wc.hInstance = GetModuleHandle(0);
    wc.lpszClassName = L"NostalgiaWindow";
    wc.hCursor = LoadCursor(0, IDC_ARROW);
    wc.hbrBackground = (HBRUSH)(COLOR_WINDOW + 1);
    RegisterClassW(&wc);

    ns_window.w = w;
    ns_window.h = h;
    RECT r = { 0, 0, w, h };
    AdjustWindowRect(&r, WS_OVERLAPPEDWINDOW, FALSE);
    std::wstring t = ns_wide(title);
    ns_window.hwnd = CreateWindowExW(0, L"NostalgiaWindow", t.c_str(),
        WS_OVERLAPPEDWINDOW, CW_USEDEFAULT, CW_USEDEFAULT,
        r.right - r.left, r.bottom - r.top, 0, 0, wc.hInstance, 0);
    if (!ns_window.hwnd) return;
    ShowWindow(ns_window.hwnd, SW_SHOW);
    UpdateWindow(ns_window.hwnd);

    HDC dc = GetDC(ns_window.hwnd);
    ns_window.mem = CreateCompatibleDC(dc);
    ns_window.bmp = CreateCompatibleBitmap(dc, w, h);
    ns_window.oldBmp = SelectObject(ns_window.mem, ns_window.bmp);
    ReleaseDC(ns_window.hwnd, dc);

    ns_window.font = CreateFontW(20, 0, 0, 0, FW_BOLD, 0, 0, 0,
        DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS,
        DEFAULT_QUALITY, DEFAULT_PITCH, L"Consolas");
    HBRUSH white = CreateSolidBrush(RGB(255, 255, 255));
    RECT all = { 0, 0, w, h };
    FillRect(ns_window.mem, &all, white);
    DeleteObject(white);
}

static void ns_window_close() {
    if (ns_window.hwnd) {
        DestroyWindow(ns_window.hwnd);
        ns_window.hwnd = 0;
    }
    PostQuitMessage(0);
}

static bool ns_events() {
    MSG msg;
    while (PeekMessage(&msg, 0, 0, 0, PM_REMOVE)) {
        if (msg.message == WM_QUIT) return false;
        TranslateMessage(&msg);
        DispatchMessage(&msg);
    }
    return ns_window.hwnd && IsWindow(ns_window.hwnd) != 0;
}

static void ns_set_color(COLORREF c) {
    ns_window.color = c;
}

static void ns_fill() {
    if (!ns_window.mem) return;
    HBRUSH b = CreateSolidBrush(ns_window.color);
    RECT r = { 0, 0, ns_window.w, ns_window.h };
    FillRect(ns_window.mem, &r, b);
    DeleteObject(b);
}

static void ns_rect(int x1, int y1, int x2, int y2) {
    if (!ns_window.mem) return;
    HBRUSH b = CreateSolidBrush(ns_window.color);
    RECT r = { x1, y1, x2, y2 };
    FillRect(ns_window.mem, &r, b);
    DeleteObject(b);
}

static void ns_ball(int cx, int cy, int rad) {
    if (!ns_window.mem) return;
    HBRUSH b = CreateSolidBrush(ns_window.color);
    HBRUSH old = (HBRUSH)SelectObject(ns_window.mem, b);
    Ellipse(ns_window.mem, cx - rad, cy - rad, cx + rad, cy + rad);
    SelectObject(ns_window.mem, old);
    DeleteObject(b);
}

static void ns_line(int x1, int y1, int x2, int y2) {
    if (!ns_window.mem) return;
    HPEN p = CreatePen(PS_SOLID, 2, ns_window.color);
    HPEN old = (HPEN)SelectObject(ns_window.mem, p);
    MoveToEx(ns_window.mem, x1, y1, 0);
    LineTo(ns_window.mem, x2, y2);
    SelectObject(ns_window.mem, old);
    DeleteObject(p);
}

static void ns_text(const std::string& s, int x, int y, int size) {
    if (!ns_window.mem) return;
    HFONT f = size > 0
        ? CreateFontW(size, 0, 0, 0, FW_BOLD, 0, 0, 0, DEFAULT_CHARSET,
                      OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, DEFAULT_QUALITY,
                      DEFAULT_PITCH, L"Consolas")
        : ns_window.font;
    HFONT old = (HFONT)SelectObject(ns_window.mem, f);
    SetTextColor(ns_window.mem, ns_window.color);
    SetBkMode(ns_window.mem, TRANSPARENT);
    std::wstring w = ns_wide(s.c_str());
    TextOutW(ns_window.mem, x, y, w.c_str(), (int)w.size());
    SelectObject(ns_window.mem, old);
    if (size > 0) DeleteObject(f);
}

static void ns_refresh() {
    if (!ns_window.hwnd) return;
    InvalidateRect(ns_window.hwnd, 0, FALSE);
    UpdateWindow(ns_window.hwnd);
}

static int ns_hamster_create(int x, int y, int w, int h, const char* text) {
    NsHamster b = { x, y, w, h, false, text ? std::string(text) : std::string() };
    ns_hamsters.push_back(b);
    return (int)ns_hamsters.size();
}

static bool ns_hamster_pressed(int id) {
    if (id <= 0 || id > (int)ns_hamsters.size()) return false;
    if (!ns_hamsters[id - 1].pressed) return false;
    ns_hamsters[id - 1].pressed = false;
    return true;
}

static void ns_hamsters_draw() {
    if (!ns_window.mem) return;
    COLORREF oldColor = ns_window.color;
    for (size_t i = 0; i < ns_hamsters.size(); ++i) {
        const NsHamster& b = ns_hamsters[i];
        RECT r = { b.x, b.y, b.x + b.w, b.y + b.h };
        HBRUSH br = CreateSolidBrush(oldColor);
        FillRect(ns_window.mem, &r, br);
        DeleteObject(br);
        HBRUSH edge = CreateSolidBrush(RGB(0, 0, 0));
        FrameRect(ns_window.mem, &r, edge);
        DeleteObject(edge);
        ns_window.color = RGB(0, 0, 0);
        ns_text(b.label, b.x + 6, b.y + 6, 18);
        ns_window.color = oldColor;
    }
    ns_window.color = oldColor;
}

static bool ns_key_pressed(int code) {
    return (GetAsyncKeyState(code) & 0x8000) != 0;
}

#endif // _WIN32

#endif // NOSTALGIA_H
