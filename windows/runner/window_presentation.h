#pragma once
#include <windows.h>

namespace revisit {
// Show an existing window for a capture or notification click. SW_RESTORE also
// un-maximizes, so use it only to bring back a minimized window.
inline void present_window(HWND window) {
  ShowWindow(window, IsIconic(window) ? SW_RESTORE : SW_SHOW);
}
}
