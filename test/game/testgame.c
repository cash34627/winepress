// A very small Windows game for the Mac tests: a window that Direct3D 11 fills
// with changing colors, a save in the player's folder, and a report of how it went.
// testgame.exe [SECONDS]
#define COBJMACROS
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <d3d11.h>
#include <shlobj.h>
#include <stdio.h>
#include <stdlib.h>

static LRESULT CALLBACK on_message(HWND w, UINT m, WPARAM a, LPARAM b) {
    if (m == WM_DESTROY) { PostQuitMessage(0); return 0; }
    return DefWindowProcA(w, m, a, b);
}
static int stop(FILE *f, const char *what, HRESULT hr) {
    fprintf(f, "failed %s %08lx\n", what, (unsigned long)hr); fclose(f); return 3;
}
int main(int argc, char **argv) {
    double seconds = argc > 1 ? atof(argv[1]) : 20, t = 0;
    FILE *f = fopen("result.txt", "w"); if (!f) return 2;
    char dir[MAX_PATH], path[MAX_PATH + 40]; int plays = 0;
    SHGetFolderPathA(NULL, CSIDL_APPDATA, NULL, 0, dir); strcat(dir, "\\TestGame"); CreateDirectoryA(dir, NULL);
    snprintf(path, sizeof path, "%s\\slot1.sav", dir);
    FILE *s = fopen(path, "r"); if (s) { if (fscanf(s, "plays %d", &plays) != 1) plays = 0; fclose(s); }
    s = fopen(path, "w"); if (s) { fprintf(s, "plays %d\n", plays + 1); fclose(s); }
    fprintf(f, "save %s\n", s ? "written" : "failed");

    WNDCLASSA c = {0}; c.lpfnWndProc = on_message; c.hInstance = GetModuleHandleA(NULL); c.lpszClassName = "TestGame"; c.hCursor = LoadCursorA(NULL, (LPCSTR)IDC_ARROW);
    RegisterClassA(&c);
    HWND w = CreateWindowA("TestGame", "Winepress test game", WS_OVERLAPPEDWINDOW | WS_VISIBLE, 60, 60, 960, 600, NULL, NULL, c.hInstance, NULL);
    if (!w) return stop(f, "window", GetLastError());
    DXGI_SWAP_CHAIN_DESC d = {0};
    d.BufferCount = 2; d.BufferDesc.Width = 960; d.BufferDesc.Height = 600; d.BufferDesc.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
    d.BufferUsage = DXGI_USAGE_RENDER_TARGET_OUTPUT; d.OutputWindow = w; d.SampleDesc.Count = 1; d.Windowed = TRUE; d.SwapEffect = DXGI_SWAP_EFFECT_FLIP_DISCARD;
    ID3D11Device *dev; ID3D11DeviceContext *ctx; IDXGISwapChain *chain; D3D_FEATURE_LEVEL got = 0, want = D3D_FEATURE_LEVEL_11_0;
    HRESULT hr = D3D11CreateDeviceAndSwapChain(NULL, D3D_DRIVER_TYPE_HARDWARE, NULL, 0, &want, 1, D3D11_SDK_VERSION, &d, &chain, &dev, &got, &ctx);
    if (FAILED(hr)) return stop(f, "device", hr);
    ID3D11Texture2D *back; ID3D11RenderTargetView *view;
    if (FAILED(hr = IDXGISwapChain_GetBuffer(chain, 0, &IID_ID3D11Texture2D, (void **)&back))) return stop(f, "buffer", hr);
    if (FAILED(hr = ID3D11Device_CreateRenderTargetView(dev, (ID3D11Resource *)back, NULL, &view))) return stop(f, "view", hr);
    fprintf(f, "device %x\n", got); fflush(f);

    LARGE_INTEGER hz, a, b; QueryPerformanceFrequency(&hz); QueryPerformanceCounter(&a);
    int frames = 0, open = 1;
    while (open && t < seconds) {
        MSG m; while (PeekMessageA(&m, NULL, 0, 0, PM_REMOVE)) { if (m.message == WM_QUIT) open = 0; TranslateMessage(&m); DispatchMessageA(&m); }
        float k = (float)(frames % 240) / 240, color[4] = {k, .35f, 1 - k, 1};
        ID3D11DeviceContext_OMSetRenderTargets(ctx, 1, &view, NULL);
        ID3D11DeviceContext_ClearRenderTargetView(ctx, view, color);
        if (FAILED(hr = IDXGISwapChain_Present(chain, 1, 0))) return stop(f, "present", hr);
        frames++; QueryPerformanceCounter(&b); t = (double)(b.QuadPart - a.QuadPart) / hz.QuadPart;
    }
    fprintf(f, "frames %d in %.1f seconds\n", frames, t); fclose(f);
    return 0;
}
