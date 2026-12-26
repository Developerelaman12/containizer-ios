/* A real Windows program that shows at one glance whether games would work: it draws all the time, follows the mouse
 * and counts keys. What it has noticed is also in probe.txt next to it. Esc ends it, C crashes it. With a file called
 * "child" next to it, it draws in a window inside its own one, which is smaller than the screen. Many games do that. */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>

static HANDLE file;
static HWND scene;
static int frames, keys, x = -1, y = -1, down;

static void note(const WCHAR *form, int a, int b) {
    WCHAR wide[128];
    char text[256];
    DWORD done;
    wsprintfW(wide, form, a, b);
    WriteFile(file, text, WideCharToMultiByte(CP_UTF8, 0, wide, -1, text, sizeof(text), NULL, NULL) - 1, &done, NULL);
}

static void box(HDC dc, int left, int top, int right, int bottom, COLORREF color) {
    RECT area = {left, top, right, bottom};
    HBRUSH paint = CreateSolidBrush(color);
    FillRect(dc, &area, paint);
    DeleteObject(paint);
}

static void paint(HWND window) {
    PAINTSTRUCT paint;
    RECT all;
    WCHAR text[160];
    HDC screen = BeginPaint(window, &paint), dc = CreateCompatibleDC(screen);
    GetClientRect(window, &all);
    int wide = all.right, high = all.bottom;
    HBITMAP picture = CreateCompatibleBitmap(screen, wide, high);
    HGDIOBJ before = SelectObject(dc, picture);
    box(dc, 0, 0, wide, high, RGB(24, 28, 40));
    /* The edges show whether the whole picture is on the screen. */
    box(dc, 0, 0, wide, 6, RGB(255, 80, 60));
    box(dc, 0, high - 6, wide, high, RGB(60, 200, 120));
    box(dc, 0, 0, 6, high, RGB(80, 140, 255));
    box(dc, wide - 6, 0, wide, high, RGB(255, 200, 60));
    int place = frames * 8 % (wide + 100) - 100;
    box(dc, place, high / 2 + 100, place + 100, high / 2 + 160, RGB(255, 120, 90));
    if (x >= 0) box(dc, x - 15, y - 15, x + 15, y + 15, down ? RGB(255, 255, 255) : RGB(120, 220, 255));
    SetBkMode(dc, TRANSPARENT);
    SetTextColor(dc, RGB(255, 255, 255));
    int size = wsprintfW(text, L"Проба: экран %d x %d, кадров %d, мышь %d %d, клавиш %d. Esc: выход, C: вылет",
                         wide, high, frames, x, y, keys);
    TextOutW(dc, 200, 200, text, size);
    BitBlt(screen, 0, 0, wide, high, dc, 0, 0, SRCCOPY);
    SelectObject(dc, before);
    DeleteObject(picture);
    DeleteDC(dc);
    EndPaint(window, &paint);
    if (++frames == 1 || (frames % 500 == 0 && frames <= 10000)) note(L"frame %d at %d ms\r\n", frames, GetTickCount());
}

static LRESULT CALLBACK handle(HWND window, UINT message, WPARAM word, LPARAM number) {
    int left = (short)LOWORD(number), top = (short)HIWORD(number);
    /* Around the scene there is only white. */
    if (window != scene && (message == WM_PAINT || message == WM_ERASEBKGND || message == WM_LBUTTONDOWN)) {
        if (message == WM_LBUTTONDOWN) note(L"press beside the scene at %d %d\r\n", left, top);
        return DefWindowProcW(window, message, word, number);
    }
    switch (message) {
    case WM_TIMER: InvalidateRect(window, NULL, FALSE); return 0;
    case WM_PAINT: paint(window); return 0;
    case WM_ERASEBKGND: return 1;
    case WM_MOUSEMOVE: x = left; y = top; return 0;
    case WM_LBUTTONDOWN: down = 1; note(L"press at %d %d\r\n", left, top); return 0;
    case WM_LBUTTONUP: down = 0; note(L"let go at %d %d\r\n", left, top); return 0;
    case WM_KEYDOWN:
        keys++;
        note(L"key %d down at %d ms\r\n", (int)word, GetTickCount());
        if (word == VK_ESCAPE) DestroyWindow(window);
        if (word == 'C') *(volatile int *)8 = 1;
        return 0;
    case WM_KEYUP: note(L"key %d up at %d ms\r\n", (int)word, GetTickCount()); return 0;
    case WM_CHAR: note(L"letter %d\r\n", (int)word, 0); return 0;
    case WM_ACTIVATEAPP: note(L"active %d\r\n", (int)word, 0); return 0;
    case WM_DESTROY: PostQuitMessage(0); return 0;
    }
    return DefWindowProcW(window, message, word, number);
}

int WINAPI wWinMain(HINSTANCE program, HINSTANCE unused, PWSTR line, int show) {
    WNDCLASSW kind = {.lpfnWndProc = handle, .hInstance = program, .lpszClassName = L"Probe"};
    MSG message;
    RECT desktop = {0};
    int wide = GetSystemMetrics(SM_CXSCREEN), high = GetSystemMetrics(SM_CYSCREEN);
    file = CreateFileW(L"probe.txt", GENERIC_WRITE, FILE_SHARE_READ, NULL, CREATE_ALWAYS, 0, NULL);
    note(L"screen %d x %d\r\n", wide, high);
    note(L"language %x, letters %d\r\n", GetUserDefaultUILanguage(), GetACP());
    GetWindowRect(GetDesktopWindow(), &desktop);
    note(L"desktop %d x %d\r\n", desktop.right, desktop.bottom);
    kind.hCursor = LoadCursorW(NULL, IDC_ARROW);
    kind.hbrBackground = GetStockObject(WHITE_BRUSH);
    RegisterClassW(&kind);
    HWND window;
    if (GetFileAttributesW(L"child") == INVALID_FILE_ATTRIBUTES) {
        window = scene = CreateWindowW(L"Probe", L"Проба", WS_POPUP, 0, 0, wide, high, NULL, NULL, program, NULL);
    } else {
        window = CreateWindowW(L"Probe", L"Проба", WS_OVERLAPPEDWINDOW | WS_CLIPCHILDREN, 156, 0, 968, 720, NULL, NULL, program, NULL);
        scene = CreateWindowW(L"Probe", NULL, WS_CHILD | WS_VISIBLE, 23, 0, 914, 686, window, NULL, program, NULL);
    }
    ShowWindow(window, SW_SHOW);
    note(L"window %d, error %d\r\n", window != NULL, GetLastError());
    note(L"in front %d, root of the scene %d\r\n", GetForegroundWindow() == window, GetAncestor(scene, GA_ROOT) == window);
    SetTimer(scene, 1, 15, NULL);
    while (GetMessageW(&message, NULL, 0, 0) > 0) {
        TranslateMessage(&message);
        DispatchMessageW(&message);
    }
    note(L"end after %d frames, code %d\r\n", frames, (int)message.wParam);
    return (int)message.wParam;
}
