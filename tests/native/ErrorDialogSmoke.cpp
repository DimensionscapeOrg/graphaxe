#ifndef GX_ERROR_DIALOG_STANDALONE
#define GX_ERROR_DIALOG_STANDALONE
#endif
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <cstdio>
#include <string>
#include <vector>
#include "../../project/system/NativeErrorDialog.h"

static int checks = 0, failures = 0, visits = 0;
static HWND owner;
static std::wstring expected;
static void capture(HWND dialog) {
    RECT rect; GetWindowRect(dialog, &rect);
    int width = rect.right - rect.left, height = rect.bottom - rect.top;
    HDC screen = GetDC(dialog), memory = CreateCompatibleDC(screen);
    BITMAPINFO bitmap = {};
    bitmap.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
    bitmap.bmiHeader.biWidth = width; bitmap.bmiHeader.biHeight = -height;
    bitmap.bmiHeader.biPlanes = 1; bitmap.bmiHeader.biBitCount = 32;
    void *pixels = nullptr;
    HBITMAP image = CreateDIBSection(screen, &bitmap, DIB_RGB_COLORS, &pixels, nullptr, 0);
    HGDIOBJ previous = SelectObject(memory, image);
    if (image && PrintWindow(dialog, memory, 2)) {
        FILE *output = nullptr;
        if (fopen_s(&output, "error-dialog-smoke.bmp", "wb") == 0) {
            BITMAPFILEHEADER header = {};
            header.bfType = 0x4d42; header.bfOffBits = sizeof(header) + sizeof(BITMAPINFOHEADER);
            header.bfSize = header.bfOffBits + width * height * 4;
            fwrite(&header, sizeof(header), 1, output);
            fwrite(&bitmap.bmiHeader, sizeof(BITMAPINFOHEADER), 1, output);
            fwrite(pixels, width * height * 4, 1, output); fclose(output);
        }
    }
    SelectObject(memory, previous); DeleteObject(image); DeleteDC(memory); ReleaseDC(dialog, screen);
}
static void check(bool value, const char *label) {
    ++checks;
    if (!value) { ++failures; std::printf("FAIL: %s\n", label); }
}
static void CALLBACK inspect(HWND dialog, UINT, UINT_PTR timer, DWORD) {
    KillTimer(dialog, timer);
    HWND details = GetDlgItem(dialog, 102), summary = GetDlgItem(dialog, 101);
    RECT bounds, work;
    GetWindowRect(dialog, &bounds);
    MONITORINFO monitor = {sizeof(MONITORINFO)};
    GetMonitorInfoW(MonitorFromWindow(dialog, MONITOR_DEFAULTTONEAREST), &monitor);
    work = monitor.rcWork;
    check(bounds.left >= work.left && bounds.top >= work.top && bounds.right <= work.right && bounds.bottom <= work.bottom, "Dialog stays inside monitor work area");
    check(bounds.right - bounds.left < 1000, "Long error cannot widen dialog");
    check(!IsWindowEnabled(owner), "Owner disabled during modal error");
    LONG style = GetWindowLongW(details, GWL_STYLE);
    check((style & (ES_MULTILINE | ES_READONLY | WS_VSCROLL)) == (ES_MULTILINE | ES_READONLY | WS_VSCROLL), "Scrollable read-only details");
    check(!(style & ES_AUTOHSCROLL) && !(style & WS_HSCROLL), "Details wrap horizontally");
    check((GetWindowLongW(summary, GWL_STYLE) & SS_TYPEMASK) == SS_LEFT, "Summary uses wrapping static control");
    std::vector<wchar_t> contents(GetWindowTextLengthW(details) + 1);
    GetWindowTextW(details, contents.data(), static_cast<int>(contents.size()));
    check(expected == contents.data(), "Long Unicode exception preserved in edit control");
    // Don't overwrite the developer's clipboard as a side effect of test verification.
    if (CountClipboardFormats() > 0) {
        check(IsWindowEnabled(GetDlgItem(dialog, 103)), "Copy button enabled");
    } else {
        SendMessageW(dialog, WM_COMMAND, 103, 0);
        bool copied = false;
        if (OpenClipboard(dialog)) {
            HANDLE memory = GetClipboardData(CF_UNICODETEXT);
            const wchar_t *text = memory ? static_cast<const wchar_t *>(GlobalLock(memory)) : nullptr;
            copied = text && expected == text;
            if (text) GlobalUnlock(memory);
            EmptyClipboard();
            CloseClipboard();
        }
        check(copied, "Copy includes full Unicode details");
    }
    ++visits;
    if (visits == 1) capture(dialog);
    PostMessageW(dialog, WM_COMMAND, visits == 1 ? IDOK : IDCANCEL, 0);
}
static LRESULT CALLBACK hook(int code, WPARAM wparam, LPARAM lparam) {
    if (code == HCBT_ACTIVATE) {
        HWND dialog = reinterpret_cast<HWND>(wparam);
        wchar_t title[80]; GetWindowTextW(dialog, title, 80);
        if (std::wstring(title) == L"Graphaxe Error Dialog Test") SetTimer(dialog, 1, 100, inspect);
    }
    return CallNextHookEx(nullptr, code, wparam, lparam);
}
int main() {
    owner = CreateWindowExW(0, L"STATIC", L"Isolated error dialog owner", WS_OVERLAPPEDWINDOW,
        50, 50, 400, 300, nullptr, nullptr, GetModuleHandleW(nullptr), nullptr);
    ShowWindow(owner, SW_SHOW); SetActiveWindow(owner);
    HHOOK listener = SetWindowsHookExW(WH_CBT, hook, nullptr, GetCurrentThreadId());
    std::string details(5000, 'x'); details += "\nUnicode: \xCE\xA9 \xE6\x98\x9F\n";
    expected = std::wstring(5000, L'x') + L"\r\nUnicode: \u03A9 \u661F\r\n";
    for (int i = 0; i < 2000; ++i) { details += "stack frame\n"; expected += L"stack frame\r\n"; }
    check(gx_show_error_dialog_utf8("Graphaxe Error Dialog Test", "An isolated error, without SDL, assets, fonts or a renderer.", details.c_str()), "Close path succeeds");
    check(IsWindowEnabled(owner), "Owner restored after close");
    check(gx_show_error_dialog_utf8("Graphaxe Error Dialog Test", "Second dialog verifies cancellation.", details.c_str()), "Escape path succeeds");
    check(IsWindowEnabled(owner), "Owner restored after cancellation");
    UnhookWindowsHookEx(listener); DestroyWindow(owner);
    check(visits == 2, "Both dialogs inspected");
    std::printf("ErrorDialogSmoke: %d checks, %d failures\n", checks, failures);
    return failures ? 1 : 0;
}
