// A small Windows game that measures itself: many boxes in a real window.
// Bench.exe SECONDS OBJECTS WIDTH HEIGHT SYNC [NAME]
//   OBJECTS is work for the processor, WIDTH x HEIGHT is work for the graphics chip,
//   SYNC 1 waits for the screen as most games do. Adds one line to bench.txt:
//   NAME fps F slow S frames N submit MS present MS
// "slow" is the frame rate of the slowest twentieth. "submit" is the time it takes to
// hand over one picture, "present" the time spent waiting for the screen or the chip.
#define COBJMACROS
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <d3d11.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include "../../speedtest/code.h"

static LRESULT CALLBACK on_message(HWND w, UINT m, WPARAM a, LPARAM b) {
    if (m == WM_DESTROY) { PostQuitMessage(0); return 0; }
    return DefWindowProcA(w, m, a, b);
}
static double seconds(void) {
    static LARGE_INTEGER hz, zero; LARGE_INTEGER t;
    if (!hz.QuadPart) { QueryPerformanceFrequency(&hz); QueryPerformanceCounter(&zero); }
    QueryPerformanceCounter(&t); return (double)(t.QuadPart - zero.QuadPart) / hz.QuadPart;
}
static int order(const void *a, const void *b) { double d = *(const double *)a - *(const double *)b; return (d > 0) - (d < 0); }
static const char *name = "bench";
static int stop(const char *what, HRESULT hr) {
    FILE *f = fopen("bench.txt", "a"); if (f) { fprintf(f, "%s failed %s %08lx\n", name, what, (unsigned long)hr); fclose(f); }
    return 3;
}
#define TRY(what, call) do { HRESULT hr = (call); if (FAILED(hr)) return stop(what, hr); } while (0)

int main(int argc, char **argv) {
    double lasting = argc > 1 ? atof(argv[1]) : 15;
    int objects = argc > 2 ? atoi(argv[2]) : 1500, wide = argc > 3 ? atoi(argv[3]) : 1280, high = argc > 4 ? atoi(argv[4]) : 800, sync = argc > 5 ? atoi(argv[5]) : 0;
    if (argc > 6) name = argv[6];
    WNDCLASSA c = {0}; c.lpfnWndProc = on_message; c.hInstance = GetModuleHandleA(NULL); c.lpszClassName = "Bench"; c.hCursor = LoadCursorA(NULL, (LPCSTR)IDC_ARROW);
    RegisterClassA(&c);
    RECT r = {0, 0, wide, high}; AdjustWindowRect(&r, WS_POPUP, FALSE);
    HWND w = CreateWindowA("Bench", "Winepress bench", WS_POPUP | WS_VISIBLE, 0, 0, r.right - r.left, r.bottom - r.top, NULL, NULL, c.hInstance, NULL);
    if (!w) return stop("window", GetLastError());
    DXGI_SWAP_CHAIN_DESC d = {0};
    d.BufferCount = 3; d.BufferDesc.Width = wide; d.BufferDesc.Height = high; d.BufferDesc.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
    d.BufferUsage = DXGI_USAGE_RENDER_TARGET_OUTPUT; d.OutputWindow = w; d.SampleDesc.Count = 1; d.Windowed = TRUE; d.SwapEffect = DXGI_SWAP_EFFECT_FLIP_DISCARD;
    ID3D11Device *dev; ID3D11DeviceContext *x; IDXGISwapChain *chain; D3D_FEATURE_LEVEL got, want = D3D_FEATURE_LEVEL_11_0;
    TRY("device", D3D11CreateDeviceAndSwapChain(NULL, D3D_DRIVER_TYPE_HARDWARE, NULL, 0, &want, 1, D3D11_SDK_VERSION, &d, &chain, &dev, &got, &x));
    ID3D11Texture2D *back, *depth; ID3D11RenderTargetView *rt; ID3D11DepthStencilView *dv; ID3D11VertexShader *vs; ID3D11PixelShader *ps; ID3D11Buffer *cb; ID3D11RasterizerState *rs;
    TRY("buffer", IDXGISwapChain_GetBuffer(chain, 0, &IID_ID3D11Texture2D, (void **)&back));
    TRY("view", ID3D11Device_CreateRenderTargetView(dev, (ID3D11Resource *)back, NULL, &rt));
    D3D11_TEXTURE2D_DESC td = {wide, high, 1, 1, DXGI_FORMAT_D32_FLOAT, {1, 0}, D3D11_USAGE_DEFAULT, D3D11_BIND_DEPTH_STENCIL, 0, 0};
    TRY("depth", ID3D11Device_CreateTexture2D(dev, &td, NULL, &depth));
    TRY("depth view", ID3D11Device_CreateDepthStencilView(dev, (ID3D11Resource *)depth, NULL, &dv));
    TRY("vertex shader", ID3D11Device_CreateVertexShader(dev, code_vs, sizeof code_vs, NULL, &vs));
    TRY("pixel shader", ID3D11Device_CreatePixelShader(dev, code_ps, sizeof code_ps, NULL, &ps));
    D3D11_BUFFER_DESC bd = {32, D3D11_USAGE_DYNAMIC, D3D11_BIND_CONSTANT_BUFFER, D3D11_CPU_ACCESS_WRITE, 0, 0};
    TRY("constants", ID3D11Device_CreateBuffer(dev, &bd, NULL, &cb));
    D3D11_RASTERIZER_DESC rd = {0}; rd.FillMode = D3D11_FILL_SOLID; rd.CullMode = D3D11_CULL_NONE; rd.DepthClipEnable = TRUE;
    TRY("state", ID3D11Device_CreateRasterizerState(dev, &rd, &rs));

    static double took[200000]; int frames = 0, open = 1; double warm = lasting < 9 ? 2 : 5, submit = 0, present = 0;
    double start = seconds(), last = 0, began = 0, end = 0;
    while (open) {
        MSG m; while (PeekMessageA(&m, NULL, 0, 0, PM_REMOVE)) { if (m.message == WM_QUIT) open = 0; TranslateMessage(&m); DispatchMessageA(&m); }
        double now = seconds(), t = now - start; if (t > warm + lasting) break;
        float sky[4] = {.62f, .72f, .86f, 1}, turn = (float)sin(t * .4) * .9f; D3D11_VIEWPORT vp = {0, 0, wide, high, 0, 1};
        ID3D11DeviceContext_OMSetRenderTargets(x, 1, &rt, dv); ID3D11DeviceContext_RSSetViewports(x, 1, &vp); ID3D11DeviceContext_RSSetState(x, rs);
        ID3D11DeviceContext_ClearRenderTargetView(x, rt, sky); ID3D11DeviceContext_ClearDepthStencilView(x, dv, D3D11_CLEAR_DEPTH, 1, 0);
        ID3D11DeviceContext_IASetPrimitiveTopology(x, D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
        ID3D11DeviceContext_VSSetShader(x, vs, NULL, 0); ID3D11DeviceContext_PSSetShader(x, ps, NULL, 0); ID3D11DeviceContext_VSSetConstantBuffers(x, 0, 1, &cb);
        for (int i = 0; i < objects; i++) {
            D3D11_MAPPED_SUBRESOURCE ms; if (FAILED(ID3D11DeviceContext_Map(x, (ID3D11Resource *)cb, 0, D3D11_MAP_WRITE_DISCARD, 0, &ms))) break;
            unsigned k = i * 2654435761u; float *v = ms.pData;
            v[0] = (float)(i % 40 - 20) * 4; v[1] = 0; v[2] = (float)(i / 40 % 60 - 19) * 4; v[3] = .6f + (k >> 24) / 70.f;
            v[4] = 2 + (float)sin(t * .7) * .6f; v[5] = (float)fmod(t, 4) * 3 - 30; v[6] = (float)cos(turn); v[7] = (float)sin(turn);
            ID3D11DeviceContext_Unmap(x, (ID3D11Resource *)cb, 0); ID3D11DeviceContext_Draw(x, 36, 0);
        }
        double handed = seconds(); TRY("present", IDXGISwapChain_Present(chain, sync, 0)); double after = seconds();
        if (t > warm) {
            if (!began) began = after; else { if (frames < 200000) took[frames++] = after - last; submit += handed - now; present += after - handed; end = after; }
        }
        last = after;
    }
    if (frames < 5) return stop("too few pictures", 0);
    qsort(took, frames, sizeof *took, order);
    FILE *f = fopen("bench.txt", "a"); if (!f) return 2;
    fprintf(f, "%s fps %.1f slow %.1f frames %d submit %.2f present %.2f\n", name, frames / (end - began), 1 / took[frames * 19 / 20], frames, submit / frames * 1e3, present / frames * 1e3);
    fclose(f); TerminateProcess(GetCurrentProcess(), 0); return 0;
}
