#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Una sola Sonora: si ya hay una ventana abierta se trae al frente. Dos a
  // la vez pelean por los mismos archivos y el mismo puerto.
  ::CreateMutexW(nullptr, FALSE, L"Local\\SonoraApp");
  if (::GetLastError() == ERROR_ALREADY_EXISTS) {
    // La otra puede estar todavía arrancando (la ventana aparece con el
    // primer cuadro, hasta 6 s): se espera a que se vea antes de abrir una
    // segunda. Si en 8 s no aparece, quedó colgada y se abre esta.
    for (int waited = 0; waited <= 8000; waited += 250) {
      HWND open = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"Sonora");
      if (open && ::IsWindowVisible(open)) {
        if (::IsIconic(open)) {
          ::ShowWindow(open, SW_RESTORE);
        }
        ::SetForegroundWindow(open);
        return EXIT_SUCCESS;
      }
      ::Sleep(250);
    }
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"Sonora", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
