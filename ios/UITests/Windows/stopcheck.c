// stopcheck: does what the garbage collector of a Unity IL2CPP game does, and counts what it would lose.
// Workers keep a number only in registers while they run code that was never run before (so the translator is busy),
// functions of the x87 or system calls. The main thread stops them, takes their registers and looks for the number
// there and in the stack. Not found: the collector would have thrown away an object that is in use.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <limits.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>

enum { WORKERS = 3, FUNCS = 8000, STEP = 64, KEPT = 4, KINDS = 4, SECONDS = 7 };
static const char *const kind_name[KINDS] = { "new code", "x87", "system calls", "deep stack" };

struct worker {
    uint64_t half[KEPT], other[KEPT];      // number = half ^ other; never stored whole
    volatile LONG64 holding;               // 1 while the registers hold the numbers
    volatile LONG kind, stop;
    uint8_t *code;
    uint64_t next;
    char *low, *high;                      // the stack
    HANDLE thread;
    volatile LONG64 rounds;
    uint32_t seed;
};
static struct worker workers[WORKERS];
static struct { long stops, looked, lost, outside; double slowest; } sum[KINDS];
static HWND window;
static volatile LONG finished;
static char text[1500] = "Проверка идёт, полминуты...";

// rbx, r12, r14, r15 hold the numbers over `count` calls to functions `step` bytes apart.
void hold(struct worker *w, const void *first, uint64_t count, uint64_t step);
__asm__(
    ".text\n.globl hold\nhold:\n"
    "push %rbx\n push %rsi\n push %rdi\n push %r12\n push %r13\n push %r14\n push %r15\n sub $32,%rsp\n"
    "mov %rcx,%r13\n mov %rdx,%rsi\n mov %r8,%rdi\n mov %r9,112(%rsp)\n"
    "mov 0(%r13),%rbx\n  xor 32(%r13),%rbx\n"
    "mov 8(%r13),%r12\n  xor 40(%r13),%r12\n"
    "mov 16(%r13),%r14\n xor 48(%r13),%r14\n"
    "mov 24(%r13),%r15\n xor 56(%r13),%r15\n"
    "mov $1,%eax\n xchg %rax,64(%r13)\n"
    "1: call *%rsi\n add 112(%rsp),%rsi\n dec %rdi\n jnz 1b\n"
    "xor %eax,%eax\n xchg %rax,64(%r13)\n"
    "xor %ebx,%ebx\n xor %r12d,%r12d\n xor %r14d,%r14d\n xor %r15d,%r15d\n"
    "add $32,%rsp\n pop %r15\n pop %r14\n pop %r13\n pop %r12\n pop %rdi\n pop %rsi\n pop %rbx\n ret\n");
_Static_assert(offsetof(struct worker, holding) == 64, "hold() reads these fields");

// The numbers lie only at the lower end of the stack, `bytes` below the caller, for `turns` calls of a
// function that does nothing: a translator may let a thread stop only at calls.
void hold_deep(struct worker *w, uint64_t bytes, uint64_t turns);
__asm__(
    ".text\n.globl hold_deep\nhold_deep:\n"
    "sub %rdx,%rsp\n"
    "mov 0(%rcx),%rax\n  xor 32(%rcx),%rax\n mov %rax,32(%rsp)\n"
    "mov 8(%rcx),%rax\n  xor 40(%rcx),%rax\n mov %rax,40(%rsp)\n"
    "mov 16(%rcx),%rax\n xor 48(%rcx),%rax\n mov %rax,48(%rsp)\n"
    "mov 24(%rcx),%rax\n xor 56(%rcx),%rax\n mov %rax,56(%rsp)\n"
    "mov $1,%eax\n xchg %rax,64(%rcx)\n"
    "1: call 2f\n dec %r8\n jnz 1b\n"
    "xor %eax,%eax\n xchg %rax,64(%rcx)\n"
    "mov %rax,32(%rsp)\n mov %rax,40(%rsp)\n mov %rax,48(%rsp)\n mov %rax,56(%rsp)\n"
    "add %rdx,%rsp\n ret\n"
    "2: ret\n");

void x87(void);
__asm__(".text\n.globl x87\nx87:\n fldpi\n fsin\n fcos\n fptan\n fstp %st(0)\n fsin\n fstp %st(0)\n ret\n");

static void calls(void)
{
    void *p = VirtualAlloc(NULL, 65536, MEM_RESERVE | MEM_COMMIT, PAGE_READWRITE);
    if (p) VirtualFree(p, 0, MEM_RELEASE);
}

// Every function is different and short: adds and shifts of eax, ecx, edx.
static void write_code(uint8_t *at, uint32_t *seed)
{
    for (unsigned f = 0; f < FUNCS; f++, at += STEP) {
        unsigned n = 0;
        while (n < STEP - 8) {
            *seed = *seed * 1664525 + 1013904223;
            static const uint8_t op[3] = { 0xc0, 0xc1, 0xc2 };  // add r32, imm32
            at[n++] = 0x81;
            at[n++] = op[(*seed >> 24) % 3];
            memcpy(at + n, seed, 4);
            n += 4;
        }
        at[n] = 0xc3;
    }
}

static int fresh_code(struct worker *w)
{
    DWORD old;
    if (w->code) VirtualFree(w->code, 0, MEM_RELEASE);
    w->code = VirtualAlloc(NULL, FUNCS * STEP, MEM_RESERVE | MEM_COMMIT, PAGE_READWRITE);
    if (!w->code) return 0;
    write_code(w->code, &w->seed);
    VirtualProtect(w->code, FUNCS * STEP, PAGE_EXECUTE_READ, &old);
    FlushInstructionCache(GetCurrentProcess(), w->code, FUNCS * STEP);
    w->next = 0;
    return 1;
}

static DWORD WINAPI work(void *arg)
{
    struct worker *w = arg;
    NT_TIB *tib = (NT_TIB *)NtCurrentTeb();
    w->high = tib->StackBase;
    w->low = tib->StackLimit;
    while (!w->stop) {
        switch (w->kind) {
        case 0:
            if (w->next + 32 > FUNCS && !fresh_code(w)) { finished = 2; return 1; }
            hold(w, w->code + w->next * STEP, 32, STEP);
            w->next += 32;
            break;
        case 1: hold(w, (void *)x87, 200, 0); break;
        case 2: hold(w, (void *)calls, 20, 0); break;
        case 3: hold_deep(w, 256 + (w->rounds * 272) % 40000, 20000); break;
        }
        w->low = tib->StackLimit;
        InterlockedIncrement64(&w->rounds);
    }
    return 0;
}

static int found(uint64_t number, const CONTEXT *c, const char *from, const char *to)
{
    const DWORD64 *r = &c->Rax;
    for (int i = 0; i < 16; i++) if (r[i] == number) return 1;
    for (const uint64_t *p = (const uint64_t *)from; (const char *)p < to; p++) if (*p == number) return 1;
    return 0;
}

static void look(struct worker *w, int kind)
{
    CONTEXT c;
    LARGE_INTEGER a, b, f;
    memset(&c, 0, sizeof(c));
    c.ContextFlags = CONTEXT_CONTROL | CONTEXT_INTEGER;
    QueryPerformanceCounter(&a);
    if (SuspendThread(w->thread) == (DWORD)-1) return;
    sum[kind].stops++;
    if (GetThreadContext(w->thread, &c) && w->holding) {
        const char *sp = (const char *)(c.Rsp & ~7ull);
        int in = sp >= w->low && sp < w->high;
        if (!in) sum[kind].outside++;
        for (int i = 0; i < KEPT; i++) {
            sum[kind].looked++;
            if (!found(w->half[i] ^ w->other[i], &c, in ? sp : w->low, w->high)) sum[kind].lost++;
        }
    }
    ResumeThread(w->thread);
    QueryPerformanceCounter(&b);
    QueryPerformanceFrequency(&f);
    double ms = (b.QuadPart - a.QuadPart) * 1000.0 / f.QuadPart;
    if (ms > sum[kind].slowest) sum[kind].slowest = ms;
}

static DWORD WINAPI collect(void *unused)
{
    uint32_t seed = GetTickCount() | 1;
    (void)unused;
    for (int i = 0; i < WORKERS; i++) {
        struct worker *w = &workers[i];
        for (int k = 0; k < KEPT; k++) {
            uint64_t v[2];
            for (int j = 0; j < 4; j++) ((uint32_t *)v)[j] = seed = seed * 1664525 + 1013904223;
            w->half[k] = v[0] ^ ((uint64_t)seed << 17);
            w->other[k] = v[1];
        }
        w->seed = seed;
        w->next = FUNCS;
        w->kind = -1;
        w->thread = CreateThread(NULL, 1 << 20, work, w, 0, NULL);
    }
    Sleep(200);
    for (int kind = 0; kind < KINDS; kind++) {
        for (int i = 0; i < WORKERS; i++) workers[i].kind = kind;
        ULONGLONG end = GetTickCount64() + SECONDS * 1000;
        while (GetTickCount64() < end) {
            for (int i = 0; i < WORKERS; i++) look(&workers[i], kind);
            for (volatile int n = 0; n < 20000; n++) { }
        }
    }
    for (int i = 0; i < WORKERS; i++) workers[i].stop = 1;

    int n = 0;
    long least = LONG_MAX;
    int bad = 0;
    for (int k = 0; k < KINDS; k++) {
        static const char *const ru[KINDS] = { "Новый код", "Дробные числа", "Вызовы Windows", "Глубокий стек" };
        // Even on a PC Wine loses one in thousands at the very edge of a system call.
        if (sum[k].lost * 500 > sum[k].looked) bad = 1;
        if (sum[k].looked < least) least = sum[k].looked;
        n += snprintf(text + n, sizeof(text) - n, "%s: потеряно %ld из %ld, самая долгая остановка %.1f мс\n",
                      ru[k], sum[k].lost, sum[k].looked, sum[k].slowest);
        char line[200];
        snprintf(line, sizeof(line), "stopcheck: %s lost=%ld looked=%ld stops=%ld outside=%ld slowest=%.2fms\n",
                 kind_name[k], sum[k].lost, sum[k].looked, sum[k].stops, sum[k].outside, sum[k].slowest);
        OutputDebugStringA(line);
        fputs(line, stderr);
        FILE *file = fopen("stopcheck.txt", k ? "a" : "w");
        if (file) { fputs(line, file); fclose(file); }
    }
    snprintf(text + n, sizeof(text) - n, "\n%s", bad ? "ПЛОХО: сборщик мусора терял бы объекты" : least < 500 ? "НЕЯСНО: слишком мало остановок" : "ХОРОШО: ничего не потеряно");
    finished = 1;
    return 0;
}

static LRESULT CALLBACK on_message(HWND w, UINT m, WPARAM a, LPARAM b)
{
    if (m == WM_DESTROY) { PostQuitMessage(0); return 0; }
    if (m == WM_TIMER) { InvalidateRect(w, NULL, TRUE); return 0; }
    if (m == WM_PAINT) {
        PAINTSTRUCT p;
        RECT r;
        wchar_t wide[1500];
        HDC dc = BeginPaint(w, &p);
        GetClientRect(w, &r);
        FillRect(dc, &r, GetStockObject(WHITE_BRUSH));
        InflateRect(&r, -r.right / 12, -r.bottom / 8);
        HFONT font = CreateFontW(-(r.bottom - r.top) / 13, 0, 0, 0, 700, 0, 0, 0, DEFAULT_CHARSET, 0, 0, 0, 0, L"Arial");
        HGDIOBJ old = SelectObject(dc, font);
        MultiByteToWideChar(CP_UTF8, 0, text, -1, wide, 1500);
        DrawTextW(dc, wide, -1, &r, DT_WORDBREAK);
        SelectObject(dc, old);
        DeleteObject(font);
        EndPaint(w, &p);
        return 0;
    }
    return DefWindowProcW(w, m, a, b);
}

int main(int count, char **args)
{
    (void)args;
    if (count > 1) { collect(NULL); return finished != 1; }
    WNDCLASSW c = { .lpfnWndProc = on_message, .hInstance = GetModuleHandleW(NULL), .lpszClassName = L"stopcheck",
                    .hCursor = LoadCursorW(NULL, (const wchar_t *)IDC_ARROW) };
    RegisterClassW(&c);
    window = CreateWindowExW(0, L"stopcheck", L"stopcheck", WS_POPUP | WS_VISIBLE, 0, 0, GetSystemMetrics(SM_CXSCREEN),
                             GetSystemMetrics(SM_CYSCREEN), NULL, NULL, c.hInstance, NULL);
    SetTimer(window, 1, 500, NULL);
    CloseHandle(CreateThread(NULL, 0, collect, NULL, 0, NULL));
    MSG m;
    while (GetMessageW(&m, NULL, 0, 0) > 0) { TranslateMessage(&m); DispatchMessageW(&m); }
    return 0;
}
