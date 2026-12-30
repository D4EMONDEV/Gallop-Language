// pousse.exe programme.exe arguments... : le lance, puis joue le rôle de l'utilisateur, comme pousse.gp le lui demande.
// pousse.exe tout seul : 96 pour un écran ordinaire, 144 s'il est agrandi à 150 %.
// Les gestes sont « envoyés » : ils arrivent dans l'ordre, et TranslateMessage n'y ajoute pas de texte.
// Les places sont celles d'un écran ordinaire : sur un écran que Windows agrandit, à 150 % par exemple, elles suivent.
#define _WIN32_WINNT 0x0A00
#include <winsock2.h>
#include <windows.h>
#include <stdio.h>

static DWORD program;
static HWND known[64];
static int count;

static BOOL CALLBACK note(HWND w, LPARAM all) {
    char name[16];
    DWORD owner;
    GetWindowThreadProcessId(w, &owner);
    if (owner == program && GetClassNameA(w, name, 16) && !strcmp(name, "Gallop")) { HWND *list = (HWND *)all; int n = 0; while (list[n]) n++; if (n < 63) list[n] = w; }
    return TRUE;
}

// La fenêtre de ce rang, de la plus ancienne à la plus récente.
static HWND window(int rank) {
    HWND all[64] = {0};
    int n = 0, kept = 0;
    EnumWindows(note, (LPARAM)all);
    while (all[n]) n++;
    for (int i = 0; i < count; i++) {
        for (int k = 0; k < n; k++) if (all[k] == known[i]) { known[kept++] = known[i]; break; }
    }
    count = kept;
    while (n-- > 0) {           // celle du dessus est la plus récente
        int k = 0;
        while (k < count && known[k] != all[n]) k++;
        if (k == count) known[count++] = all[n];
    }
    return rank < count ? known[rank] : NULL;
}

static void key(HWND w, unsigned code, int isDown, int isRepeated) {
    int k = 0, isExtended = 0;
    if (code >= 'a' && code <= 'z') k = code - 32;
    else if (code < 127) k = code;
    else if (code == 127) { k = VK_DELETE; isExtended = 1; }
    else switch (code & 0x3FFFFFFF) {
        case 74: k = VK_HOME; isExtended = 1; break;
        case 77: k = VK_END; isExtended = 1; break;
        case 79: k = VK_RIGHT; isExtended = 1; break;
        case 80: k = VK_LEFT; isExtended = 1; break;
        case 81: k = VK_DOWN; isExtended = 1; break;
        case 82: k = VK_UP; isExtended = 1; break;
        case 88: k = VK_RETURN; isExtended = 1; break;
        case 89: k = VK_NUMPAD1; break;
        case 90: k = VK_NUMPAD2; break;
        case 98: k = VK_NUMPAD0; break;
        case 224: k = VK_CONTROL; break;
        case 225: case 229: k = VK_SHIFT; break;
        default: printf("pousse : touche %u inconnue\n", code); return;
    }
    LPARAM more = 1 | (LPARAM)isExtended << 24;
    if (isDown) SendNotifyMessageW(w, WM_KEYDOWN, k, more | (LPARAM)isRepeated << 30);
    else SendNotifyMessageW(w, WM_KEYUP, k, more | 3LL << 30);
}

// Un point du dessin, en pixels de l'écran : son milieu, puis le premier pixel qui soit bien à lui, pour la souris.
static int seen(HWND w, int at) { return (2 * at + 1) * (int)GetDpiForWindow(w) / 192; }
static int aimed(HWND w, int at) { return (at * (int)GetDpiForWindow(w) + 95) / 96; }

static void button(HWND w, int which, int isDown, int x, int y) {
    LPARAM at = MAKELPARAM(x, y);
    if (which == 1) SendNotifyMessageW(w, isDown ? WM_LBUTTONDOWN : WM_LBUTTONUP, 0, at);
    if (which == 2) SendNotifyMessageW(w, isDown ? WM_MBUTTONDOWN : WM_MBUTTONUP, 0, at);
    if (which == 3) SendNotifyMessageW(w, isDown ? WM_RBUTTONDOWN : WM_RBUTTONUP, 0, at);
}

// Un autre programme peut le tenir un instant.
static BOOL openClipboard(void) {
    for (int i = 0; i < 25; i++) { if (OpenClipboard(NULL)) return TRUE; Sleep(10); }
    return FALSE;
}

static void answer(char *line, char *to) {
    char verb[16] = "", *text = line;
    int a[6] = {0};
    sscanf(line, "%15s %d %d %d %d %d", verb, a, a + 1, a + 2, a + 3, a + 4);
    for (int spaces = 0; *text && spaces < 2; text++) spaces += *text == ' ';
    HWND w = window(a[0]);
    WCHAR wide[1000];
    strcpy(to, "ok");
    if (!strcmp(verb, "touche")) key(w, a[1], a[2], a[3]);
    else if (!strcmp(verb, "texte")) {
        int n = MultiByteToWideChar(CP_UTF8, 0, text, -1, wide, 1000);
        for (int i = 0; i < n - 1; i++) SendNotifyMessageW(w, WM_CHAR, wide[i], 1);
    }
    else if (!strcmp(verb, "souris")) SendNotifyMessageW(w, WM_MOUSEMOVE, 0, MAKELPARAM(aimed(w, a[1]), aimed(w, a[2])));
    else if (!strcmp(verb, "bouton")) button(w, a[1], a[2], aimed(w, a[3]), aimed(w, a[4]));
    else if (!strcmp(verb, "molette")) SendNotifyMessageW(w, WM_MOUSEWHEEL, (WPARAM)(DWORD)MAKELONG(0, a[1]), 0);
    else if (!strcmp(verb, "autre")) {
        if (a[1] == 527) SendNotifyMessageW(w, WM_KILLFOCUS, 0, 0);
        if (a[1] == 528) SendNotifyMessageW(w, WM_CLOSE, 0, 0);
        if (a[1] == 256) for (int i = 0; i < count; i++) SendNotifyMessageW(known[i], WM_CLOSE, 0, 0);
    }
    else if (!strcmp(verb, "taille")) {
        RECT all, inside;
        GetWindowRect(w, &all);
        GetClientRect(w, &inside);
        SetWindowPos(w, 0, 0, 0, all.right - all.left - inside.right + MulDiv(a[1], GetDpiForWindow(w), 96),
                     all.bottom - all.top - inside.bottom + MulDiv(a[2], GetDpiForWindow(w), 96),
                     SWP_ASYNCWINDOWPOS | SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE);
    }
    else if (!strcmp(verb, "poste")) {          // comme le clavier : TranslateMessage en fait aussi du texte
        long long wparam, lparam;
        sscanf(line, "%*s %*d %*d %lld %lld", &wparam, &lparam);
        PostMessageW(w, a[1], wparam, lparam);
    }
    else if (!strcmp(verb, "titre")) { int n = InternalGetWindowText(w, wide, 1000); WideCharToMultiByte(CP_UTF8, 0, wide, n + 1, to, 3000, 0, 0); }
    else if (!strcmp(verb, "plein")) strcpy(to, GetWindowLongPtrW(w, GWL_STYLE) & WS_CAPTION ? "0" : "1");
    else if (!strcmp(verb, "ecran")) {
        HDC screen = GetDC(w);
        COLORREF c = GetPixel(screen, seen(w, a[1]), seen(w, a[2]));
        ReleaseDC(w, screen);
        sprintf(to, "%d", c == CLR_INVALID ? -1 : GetRValue(c) << 16 | GetGValue(c) << 8 | GetBValue(c));
    }
    else if (!strcmp(verb, "copie")) {
        *to = 0;
        if (openClipboard()) {
            HANDLE data = GetClipboardData(CF_UNICODETEXT);
            if (data) { WideCharToMultiByte(CP_UTF8, 0, GlobalLock(data), -1, to, 3000, 0, 0); GlobalUnlock(data); }
            CloseClipboard();
        }
    }
    else if (!strcmp(verb, "colle")) {
        int n = 0;
        HANDLE data = GlobalAlloc(GMEM_MOVEABLE, 4000);
        MultiByteToWideChar(CP_UTF8, 0, text, -1, wide, 1000);
        WCHAR *p = GlobalLock(data);
        for (WCHAR *s = wide; *s; s++) { if (*s == '|') p[n++] = '\r'; p[n++] = *s == '|' ? '\n' : *s; }
        p[n] = 0;
        GlobalUnlock(data);
        openClipboard();
        EmptyClipboard();
        SetClipboardData(CF_UNICODETEXT, data);
        CloseClipboard();
    }
    else strcpy(to, "?");
}

int main(int argc, char **argv) {
    WSADATA about;
    SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
    if (argc == 1) { printf("%u\n", GetDpiForSystem()); return 0; }
    WSAStartup(0x202, &about);
    SOCKET door = socket(AF_INET, SOCK_STREAM, 0);
    struct sockaddr_in at = {AF_INET, 0, {{{127, 0, 0, 1}}}};
    int size = sizeof at;
    bind(door, (void *)&at, size);
    listen(door, 1);
    getsockname(door, (void *)&at, &size);
    char port[16];
    sprintf(port, "%d", ntohs(at.sin_port));
    SetEnvironmentVariableA("POUSSE", port);
    SetCursorPos(30000, 30000);                 // la vraie souris, dans un coin : au-dessus d'une fenêtre, elle se mêlerait des gestes

    WCHAR *command = GetCommandLineW();         // la suite de la nôtre
    while (*command && *command != ' ') command++;
    while (*command == ' ') command++;
    // Un programme qui ouvre des fenêtres n'écrit là où écrit celui-ci que si on le lui dit : Wine, lui, le fait tout seul.
    STARTUPINFOW start = {sizeof start};
    start.dwFlags = STARTF_USESTDHANDLES;
    start.hStdInput = GetStdHandle(STD_INPUT_HANDLE);
    start.hStdOutput = GetStdHandle(STD_OUTPUT_HANDLE);
    start.hStdError = GetStdHandle(STD_ERROR_HANDLE);
    PROCESS_INFORMATION p;
    if (!CreateProcessW(NULL, command, NULL, NULL, TRUE, 0, NULL, NULL, &start, &p)) { printf("pousse : rien à lancer\n"); return 1; }
    program = p.dwProcessId;

    static char line[8000], reply[4000];
    fd_set set;
    int n = 0;
    SOCKET link = INVALID_SOCKET;
    for (;;) {
        FD_ZERO(&set);
        FD_SET(link == INVALID_SOCKET ? door : link, &set);
        struct timeval wait = {0, 3000};
        // Rien à faire : l'occasion de voir s'ouvrir les fenêtres, l'une après l'autre. Plus tard, rien ne dirait laquelle est la première.
        if (select(0, &set, NULL, NULL, &wait) == 0) { window(0); if (WaitForSingleObject(p.hProcess, 0) == 0) break; continue; }
        if (link == INVALID_SOCKET) { link = accept(door, NULL, NULL); int now = 1; setsockopt(link, IPPROTO_TCP, TCP_NODELAY, (char *)&now, 4); continue; }
        int got = recv(link, line + n, sizeof line - n - 1, 0);
        if (got <= 0) break;
        n += got;
        line[n] = 0;
        char *end;
        while ((end = strchr(line, '\n'))) {
            *end = 0;
            answer(line, reply);
            strcat(reply, "\n");
            send(link, reply, strlen(reply), 0);
            n -= end + 1 - line;
            memmove(line, end + 1, n + 1);
        }
    }
    DWORD code;
    WaitForSingleObject(p.hProcess, INFINITE);
    GetExitCodeProcess(p.hProcess, &code);
    return code;
}
