#include "../../../windows/runner/window_presentation.h"
#include <iostream>
#include <stdexcept>

void check(bool condition) { if (!condition) throw std::runtime_error("window presentation assertion failed"); }
int main() {
  // A fully transparent tool window exercises real window state unobtrusively.
  HWND window = CreateWindowExW(WS_EX_LAYERED | WS_EX_TOOLWINDOW, L"STATIC", L"", WS_OVERLAPPEDWINDOW,
    0, 0, 320, 240, nullptr, nullptr, GetModuleHandleW(nullptr), nullptr);
  check(window != nullptr);
  check(SetLayeredWindowAttributes(window, 0, 0, LWA_ALPHA) != FALSE);

  ShowWindow(window, SW_SHOWNOACTIVATE);
  revisit::present_window(window);
  check(IsWindowVisible(window) && !IsIconic(window) && !IsZoomed(window));

  ShowWindow(window, SW_MAXIMIZE);
  revisit::present_window(window);
  check(IsZoomed(window) != FALSE);

  ShowWindow(window, SW_MINIMIZE);
  check(IsIconic(window) != FALSE);
  revisit::present_window(window);
  check(!IsIconic(window) && IsZoomed(window));

  DestroyWindow(window);
  std::cout << "window presentation checks passed\n";
}
