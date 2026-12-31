#include "flutter_window.h"

#include <optional>

#include "flutter/generated_plugin_registrant.h"

namespace {
constexpr UINT_PTR kShowTimer = 0x50A;
constexpr UINT kShowTimeoutMs = 6000;

// Dónde se guarda el lugar de la ventana (se borra al desinstalar).
constexpr wchar_t kKey[] = L"Software\\Sonora";
constexpr wchar_t kPlacement[] = L"WindowPlacement";

// Más chica que esto es el mini reproductor: no se recuerda.
constexpr LONG kMinWidth = 480;
constexpr LONG kMinHeight = 400;

bool Usable(const RECT& r) {
  if (r.right - r.left < kMinWidth || r.bottom - r.top < kMinHeight) {
    return false;
  }
  // Que se vea en alguna pantalla (pudo desconectarse un monitor).
  return ::MonitorFromRect(&r, MONITOR_DEFAULTTONULL) != nullptr;
}
}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }
  RestorePlacement();

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  media_ = std::make_unique<MediaControls>(
      GetHandle(), flutter_controller_->engine()->messenger());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    KillTimer(GetHandle(), kShowTimer);
    ShowOnce();
  });
  // Si el primer cuadro no llega, la ventana se muestra igual: una app
  // abierta sin ventana parece que "no abre" y traba al instalador.
  SetTimer(GetHandle(), kShowTimer, kShowTimeoutMs, nullptr);

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  media_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (media_ && media_->HandleMessage(message, wparam)) {
    return 0;
  }
  if (message == WM_DESTROY) {
    SavePlacement(hwnd);
  }

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_TIMER:
      if (wparam == kShowTimer) {
        KillTimer(hwnd, kShowTimer);
        ShowOnce();
        return 0;
      }
      break;
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}

void FlutterWindow::RestorePlacement() {
  WINDOWPLACEMENT wp{};
  DWORD size = sizeof(wp);
  if (::RegGetValueW(HKEY_CURRENT_USER, kKey, kPlacement, RRF_RT_REG_BINARY,
                     nullptr, &wp, &size) != ERROR_SUCCESS ||
      size != sizeof(wp) || wp.length != sizeof(wp) ||
      !Usable(wp.rcNormalPosition)) {
    return;
  }
  maximized_ = wp.showCmd == SW_SHOWMAXIMIZED ||
               (wp.flags & WPF_RESTORETOMAXIMIZED) != 0;
  // Se ubica sin mostrarse: aparece con el primer cuadro.
  wp.showCmd = SW_HIDE;
  wp.flags = 0;
  ::SetWindowPlacement(GetHandle(), &wp);
}

void FlutterWindow::SavePlacement(HWND hwnd) {
  WINDOWPLACEMENT wp{};
  wp.length = sizeof(wp);
  if (!::GetWindowPlacement(hwnd, &wp) || !Usable(wp.rcNormalPosition)) {
    return;
  }
  // Minimizada se guarda como estaba antes de minimizar.
  if (wp.showCmd == SW_SHOWMINIMIZED || wp.showCmd == SW_MINIMIZE) {
    wp.showCmd = (wp.flags & WPF_RESTORETOMAXIMIZED) != 0 ? SW_SHOWMAXIMIZED
                                                          : SW_SHOWNORMAL;
  }
  ::RegSetKeyValueW(HKEY_CURRENT_USER, kKey, kPlacement, REG_BINARY, &wp,
                    sizeof(wp));
}

void FlutterWindow::ShowOnce() {
  if (shown_) return;
  shown_ = true;
  ::ShowWindow(GetHandle(), maximized_ ? SW_SHOWMAXIMIZED : SW_SHOWNORMAL);
}
