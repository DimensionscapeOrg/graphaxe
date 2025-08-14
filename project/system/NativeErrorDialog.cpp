#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <algorithm>
#include <cstring>
#include <vector>
#include "NativeErrorDialog.h"

namespace {
const int SummaryId = 101, DetailsId = 102, CopyId = 103;
struct ErrorContent {
    std::wstring title, summary, details;
};

std::wstring wide(const char *text) {
    if (!text || !*text) return std::wstring();
    int size = MultiByteToWideChar(CP_UTF8, 0, text, -1, nullptr, 0);
    if (size <= 0) return std::wstring();
    std::vector<wchar_t> buffer(size);
    MultiByteToWideChar(CP_UTF8, 0, text, -1, buffer.data(), size);
    return std::wstring(buffer.data(), size - 1);
}

std::wstring windowsLines(const std::wstring &text) {
    std::wstring result;
    result.reserve(text.size());
    for (size_t i = 0; i < text.size(); ++i) {
        if (text[i] == L'\n' && (i == 0 || text[i - 1] != L'\r')) result += L'\r';
        result += text[i];
    }
    return result;
}

bool copyDetails(HWND window, const std::wstring &details) {
    const size_t bytes = (details.size() + 1) * sizeof(wchar_t);
    HGLOBAL memory = GlobalAlloc(GMEM_MOVEABLE, bytes);
    if (!memory) return false;
    void *target = GlobalLock(memory);
    if (!target) { GlobalFree(memory); return false; }
    std::memcpy(target, details.c_str(), bytes);
    GlobalUnlock(memory);
    if (!OpenClipboard(window)) { GlobalFree(memory); return false; }
    bool copied = EmptyClipboard() && SetClipboardData(CF_UNICODETEXT, memory) != nullptr;
    CloseClipboard();
    if (!copied) GlobalFree(memory); // Successful SetClipboardData transfers ownership.
    return copied;
}

void layout(HWND window) {
    RECT client;
    GetClientRect(window, &client);
    RECT units = {0, 0, 8, 8};
    MapDialogRect(window, &units);
    int margin = units.right, gap = units.bottom / 2;
    int buttonHeight = units.bottom * 2, buttonWidth = margin * 7;
    int width = std::max(1L, client.right - margin * 2);
    HWND summary = GetDlgItem(window, SummaryId);
    std::vector<wchar_t> text(GetWindowTextLengthW(summary) + 1);
    GetWindowTextW(summary, text.data(), static_cast<int>(text.size()));
    HDC dc = GetDC(window);
    HGDIOBJ oldFont = SelectObject(dc, reinterpret_cast<HFONT>(SendMessageW(summary, WM_GETFONT, 0, 0)));
    RECT measured = {0, 0, width, 0};
    DrawTextW(dc, text.data(), -1, &measured, DT_CALCRECT | DT_WORDBREAK | DT_NOPREFIX);
    SelectObject(dc, oldFont); ReleaseDC(window, dc);
    int summaryHeight = std::min(std::max(units.bottom, measured.bottom + gap), client.bottom / 3);
    int detailsTop = margin + summaryHeight + gap;
    int buttonsTop = client.bottom - margin - buttonHeight;
    MoveWindow(GetDlgItem(window, SummaryId), margin, margin, width, summaryHeight, TRUE);
    MoveWindow(GetDlgItem(window, DetailsId), margin, detailsTop, width, std::max(1, buttonsTop - gap - detailsTop), TRUE);
    MoveWindow(GetDlgItem(window, CopyId), margin, buttonsTop, buttonWidth, buttonHeight, TRUE);
    MoveWindow(GetDlgItem(window, IDOK), client.right - margin - buttonWidth, buttonsTop, buttonWidth, buttonHeight, TRUE);
}

INT_PTR CALLBACK dialogProc(HWND window, UINT message, WPARAM wparam, LPARAM lparam) {
    ErrorContent *content = reinterpret_cast<ErrorContent *>(GetWindowLongPtrW(window, DWLP_USER));
    if (message == WM_INITDIALOG) {
        content = reinterpret_cast<ErrorContent *>(lparam);
        SetWindowLongPtrW(window, DWLP_USER, lparam);
        SetWindowTextW(window, content->title.c_str());
        HINSTANCE instance = GetModuleHandleW(nullptr);
        HFONT font = reinterpret_cast<HFONT>(SendMessageW(window, WM_GETFONT, 0, 0));
        HWND summary = CreateWindowExW(0, L"STATIC", content->summary.c_str(), WS_CHILD | WS_VISIBLE | SS_LEFT | SS_NOPREFIX,
            0, 0, 1, 1, window, reinterpret_cast<HMENU>(static_cast<INT_PTR>(SummaryId)), instance, nullptr);
        HWND details = CreateWindowExW(WS_EX_CLIENTEDGE, L"EDIT", L"", WS_CHILD | WS_VISIBLE | WS_TABSTOP | WS_VSCROLL |
            ES_MULTILINE | ES_READONLY | ES_AUTOVSCROLL,
            0, 0, 1, 1, window, reinterpret_cast<HMENU>(static_cast<INT_PTR>(DetailsId)), instance, nullptr);
        HWND copy = CreateWindowExW(0, L"BUTTON", L"Copy Details", WS_CHILD | WS_VISIBLE | WS_TABSTOP | BS_PUSHBUTTON,
            0, 0, 1, 1, window, reinterpret_cast<HMENU>(static_cast<INT_PTR>(CopyId)), instance, nullptr);
        HWND close = CreateWindowExW(0, L"BUTTON", L"Close", WS_CHILD | WS_VISIBLE | WS_TABSTOP | BS_DEFPUSHBUTTON,
            0, 0, 1, 1, window, reinterpret_cast<HMENU>(IDOK), instance, nullptr);
        if (!summary || !details || !copy || !close) { EndDialog(window, -1); return TRUE; }
        for (HWND control : {summary, details, copy, close}) SendMessageW(control, WM_SETFONT, reinterpret_cast<WPARAM>(font), TRUE);
        SendMessageW(details, EM_SETLIMITTEXT, 0x7ffffffe, 0);
        SetWindowTextW(details, content->details.c_str());
        RECT bounds;
        GetWindowRect(window, &bounds);
        MONITORINFO monitor = {sizeof(MONITORINFO)};
        GetMonitorInfoW(MonitorFromWindow(GetWindow(window, GW_OWNER) ? GetWindow(window, GW_OWNER) : window, MONITOR_DEFAULTTONEAREST), &monitor);
        RECT work = monitor.rcWork;
        int width = std::min(bounds.right - bounds.left, work.right - work.left - 32);
        int height = std::min(bounds.bottom - bounds.top, work.bottom - work.top - 32);
        SetWindowPos(window, nullptr, work.left + (work.right - work.left - width) / 2,
            work.top + (work.bottom - work.top - height) / 2, width, height, SWP_NOZORDER);
        layout(window);
        SetFocus(close);
        return FALSE;
    }
    if (message == WM_COMMAND) {
        switch (LOWORD(wparam)) {
            case CopyId:
                if (content && !copyDetails(window, content->details)) MessageBeep(MB_ICONWARNING);
                return TRUE;
            case IDOK: case IDCANCEL: EndDialog(window, IDOK); return TRUE;
        }
    }
    if (message == WM_CLOSE) { EndDialog(window, IDOK); return TRUE; }
    return FALSE;
}

// No resource file, theme DLL, asset catalog or graphics context is required.
struct DialogTemplate {
    DLGTEMPLATE dialog;
    WORD menu, windowClass, title, pointSize;
    wchar_t font[9];
};
}

bool gx_show_error_dialog_utf8(const char *title, const char *summary, const char *details) {
    ErrorContent content = {wide(title), wide(summary), windowsLines(wide(details))};
    DialogTemplate model = {};
    model.dialog.style = WS_POPUP | WS_CAPTION | WS_SYSMENU | DS_MODALFRAME | DS_SETFONT;
    model.dialog.cx = 360;
    model.dialog.cy = 250;
    model.pointSize = 9;
    std::memcpy(model.font, L"Segoe UI", sizeof(L"Segoe UI"));
    HWND owner = GetActiveWindow();
    DWORD process = 0;
    if (owner) GetWindowThreadProcessId(owner, &process);
    if (process != GetCurrentProcessId()) owner = nullptr;
    return DialogBoxIndirectParamW(GetModuleHandleW(nullptr), &model.dialog, owner, dialogProc,
        reinterpret_cast<LPARAM>(&content)) == IDOK;
}
