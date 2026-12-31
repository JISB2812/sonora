#include "media_controls.h"

#include <flutter/standard_method_codec.h>
#include <roapi.h>
#include <shobjidl.h>
#include <systemmediatransportcontrolsinterop.h>
#include <windows.media.h>
#include <wrl.h>
#include <wrl/wrappers/corewrappers.h>

#include <cstdint>
#include <cstring>
#include <string>
#include <vector>

using ABI::Windows::Media::IMusicDisplayProperties;
using ABI::Windows::Media::ISystemMediaTransportControls;
using ABI::Windows::Media::ISystemMediaTransportControlsButtonPressedEventArgs;
using ABI::Windows::Media::ISystemMediaTransportControlsDisplayUpdater;
using ABI::Windows::Media::SystemMediaTransportControls;
using ABI::Windows::Media::SystemMediaTransportControlsButton;
using ABI::Windows::Media::SystemMediaTransportControlsButtonPressedEventArgs;
using Microsoft::WRL::Callback;
using Microsoft::WRL::ComPtr;
using Microsoft::WRL::Wrappers::HStringReference;

namespace {

using ButtonHandler = ABI::Windows::Foundation::ITypedEventHandler<
    SystemMediaTransportControls*,
    SystemMediaTransportControlsButtonPressedEventArgs*>;

std::wstring Wide(const std::string& s) {
  if (s.empty()) return std::wstring();
  int n = ::MultiByteToWideChar(CP_UTF8, 0, s.data(),
                                static_cast<int>(s.size()), nullptr, 0);
  if (n <= 0) return std::wstring();
  std::wstring out(n, L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, s.data(), static_cast<int>(s.size()),
                        out.data(), n);
  return out;
}

const char* ButtonName(WPARAM b) {
  switch (static_cast<SystemMediaTransportControlsButton>(b)) {
    case ABI::Windows::Media::SystemMediaTransportControlsButton_Play:
      return "play";
    case ABI::Windows::Media::SystemMediaTransportControlsButton_Pause:
      return "pause";
    case ABI::Windows::Media::SystemMediaTransportControlsButton_Stop:
      return "stop";
    case ABI::Windows::Media::SystemMediaTransportControlsButton_Next:
      return "next";
    case ABI::Windows::Media::SystemMediaTransportControlsButton_Previous:
      return "previous";
    default:
      return nullptr;
  }
}

const std::string* StringArg(const flutter::EncodableMap& m, const char* key) {
  auto it = m.find(flutter::EncodableValue(key));
  if (it == m.end()) return nullptr;
  return std::get_if<std::string>(&it->second);
}

bool BoolArg(const flutter::EncodableMap& m, const char* key) {
  auto it = m.find(flutter::EncodableValue(key));
  if (it == m.end()) return false;
  const bool* b = std::get_if<bool>(&it->second);
  return b != nullptr && *b;
}

// Botones de la miniatura de la barra de tareas.
enum ThumbButton : UINT { kPrevious = 1, kToggle = 2, kNext = 3 };
enum Glyph { kGlyphPrevious, kGlyphPlay, kGlyphPause, kGlyphNext };

// Ícono blanco dibujado acá mismo (sin archivos aparte), con bordes suaves.
HICON MakeIcon(int size, Glyph glyph) {
  const float s = static_cast<float>(size);
  struct Tri {
    float ax, ay, bx, by, cx, cy;
  };
  struct Box {
    float x0, y0, x1, y1;
  };
  std::vector<Tri> tris;
  std::vector<Box> boxes;
  switch (glyph) {
    case kGlyphPlay:
      tris.push_back({.3f * s, .18f * s, .3f * s, .82f * s, .82f * s, .5f * s});
      break;
    case kGlyphPause:
      boxes.push_back({.26f * s, .2f * s, .42f * s, .8f * s});
      boxes.push_back({.58f * s, .2f * s, .74f * s, .8f * s});
      break;
    case kGlyphNext:
      tris.push_back({.2f * s, .2f * s, .2f * s, .8f * s, .64f * s, .5f * s});
      boxes.push_back({.66f * s, .2f * s, .8f * s, .8f * s});
      break;
    case kGlyphPrevious:
      boxes.push_back({.2f * s, .2f * s, .34f * s, .8f * s});
      tris.push_back({.8f * s, .2f * s, .8f * s, .8f * s, .36f * s, .5f * s});
      break;
  }
  auto inside = [&](float x, float y) {
    for (const Box& b : boxes) {
      if (x >= b.x0 && x < b.x1 && y >= b.y0 && y < b.y1) return true;
    }
    for (const Tri& t : tris) {
      auto edge = [](float ax, float ay, float bx, float by, float px,
                     float py) {
        return (bx - ax) * (py - ay) - (by - ay) * (px - ax);
      };
      const float e0 = edge(t.ax, t.ay, t.bx, t.by, x, y);
      const float e1 = edge(t.bx, t.by, t.cx, t.cy, x, y);
      const float e2 = edge(t.cx, t.cy, t.ax, t.ay, x, y);
      if ((e0 >= 0 && e1 >= 0 && e2 >= 0) || (e0 <= 0 && e1 <= 0 && e2 <= 0)) {
        return true;
      }
    }
    return false;
  };
  std::vector<uint32_t> px(static_cast<size_t>(size) * size, 0);
  constexpr int kSamples = 4;
  for (int y = 0; y < size; y++) {
    for (int x = 0; x < size; x++) {
      int hits = 0;
      for (int sy = 0; sy < kSamples; sy++) {
        for (int sx = 0; sx < kSamples; sx++) {
          if (inside(x + (sx + .5f) / kSamples, y + (sy + .5f) / kSamples)) {
            hits++;
          }
        }
      }
      const uint32_t alpha = hits * 255 / (kSamples * kSamples);
      if (alpha > 0) px[static_cast<size_t>(y) * size + x] = (alpha << 24) | 0xFFFFFF;
    }
  }
  BITMAPINFO bi{};
  bi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
  bi.bmiHeader.biWidth = size;
  bi.bmiHeader.biHeight = -size;
  bi.bmiHeader.biPlanes = 1;
  bi.bmiHeader.biBitCount = 32;
  bi.bmiHeader.biCompression = BI_RGB;
  void* bits = nullptr;
  HDC dc = ::GetDC(nullptr);
  HBITMAP color =
      ::CreateDIBSection(dc, &bi, DIB_RGB_COLORS, &bits, nullptr, 0);
  ::ReleaseDC(nullptr, dc);
  if (color == nullptr || bits == nullptr) return nullptr;
  std::memcpy(bits, px.data(), px.size() * sizeof(uint32_t));
  HBITMAP mask = ::CreateBitmap(size, size, 1, 1, nullptr);
  ICONINFO info{};
  info.fIcon = TRUE;
  info.hbmMask = mask;
  info.hbmColor = color;
  HICON icon = ::CreateIconIndirect(&info);
  ::DeleteObject(mask);
  ::DeleteObject(color);
  return icon;
}

}  // namespace

struct MediaControls::Impl {
  HWND window = nullptr;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel;
  ComPtr<ISystemMediaTransportControls> smtc;
  ComPtr<ISystemMediaTransportControlsDisplayUpdater> display;
  EventRegistrationToken token{};
  bool registered = false;

  // Miniatura de la barra de tareas: anterior, reproducir/pausa, siguiente.
  UINT taskbar_created = ::RegisterWindowMessageW(L"TaskbarButtonCreated");
  ComPtr<ITaskbarList3> taskbar;
  bool thumb_added = false;
  bool active = false;
  bool playing = false;
  HICON icons[4] = {};

  ~Impl() {
    for (HICON i : icons) {
      if (i != nullptr) ::DestroyIcon(i);
    }
  }

  THUMBBUTTON Button(UINT id) {
    THUMBBUTTON b{};
    b.dwMask = THB_ICON | THB_TOOLTIP | THB_FLAGS;
    b.iId = id;
    const wchar_t* tip = L"";
    switch (id) {
      case kPrevious:
        b.hIcon = icons[kGlyphPrevious];
        tip = L"Anterior";
        break;
      case kToggle:
        b.hIcon = icons[playing ? kGlyphPause : kGlyphPlay];
        tip = playing ? L"Pausar" : L"Reproducir";
        break;
      default:
        b.hIcon = icons[kGlyphNext];
        tip = L"Siguiente";
        break;
    }
    wcsncpy_s(b.szTip, tip, _TRUNCATE);
    b.dwFlags = active ? THBF_ENABLED : THBF_HIDDEN;
    return b;
  }

  // La barra de tareas avisa que ya tiene el botón de Sonora (también si
  // el Explorador se reinició): recién ahí se pueden poner los botones.
  void AddThumbButtons() {
    if (!taskbar) {
      if (FAILED(::CoCreateInstance(CLSID_TaskbarList, nullptr,
                                    CLSCTX_INPROC_SERVER,
                                    IID_PPV_ARGS(&taskbar))) ||
          FAILED(taskbar->HrInit())) {
        taskbar = nullptr;
        return;
      }
    }
    if (icons[0] == nullptr) {
      const int size = ::GetSystemMetrics(SM_CXSMICON);
      for (int g = 0; g < 4; g++) {
        icons[g] = MakeIcon(size > 0 ? size : 16, static_cast<Glyph>(g));
      }
    }
    THUMBBUTTON buttons[3] = {Button(kPrevious), Button(kToggle),
                              Button(kNext)};
    thumb_added = SUCCEEDED(taskbar->ThumbBarAddButtons(window, 3, buttons));
  }

  void UpdateThumbButtons() {
    if (!taskbar || !thumb_added) return;
    THUMBBUTTON buttons[3] = {Button(kPrevious), Button(kToggle),
                              Button(kNext)};
    taskbar->ThumbBarUpdateButtons(window, 3, buttons);
  }

  // Sin controles del sistema (Windows N sin el paquete multimedia, por
  // ejemplo) la app sigue igual: solo no aparecen.
  void Init() {
    ComPtr<ISystemMediaTransportControlsInterop> interop;
    HRESULT hr = ::RoGetActivationFactory(
        HStringReference(
            RuntimeClass_Windows_Media_SystemMediaTransportControls)
            .Get(),
        IID_PPV_ARGS(&interop));
    if (FAILED(hr) || !interop) return;
    hr = interop->GetForWindow(window, IID_PPV_ARGS(&smtc));
    if (FAILED(hr) || !smtc) return;
    smtc->put_IsPlayEnabled(true);
    smtc->put_IsPauseEnabled(true);
    smtc->put_IsStopEnabled(true);
    smtc->put_IsNextEnabled(true);
    smtc->put_IsPreviousEnabled(true);
    smtc->put_IsEnabled(false);
    HWND target = window;
    auto handler = Callback<ButtonHandler>(
        [target](ISystemMediaTransportControls*,
                 ISystemMediaTransportControlsButtonPressedEventArgs* args)
            -> HRESULT {
          SystemMediaTransportControlsButton button;
          if (args != nullptr && SUCCEEDED(args->get_Button(&button))) {
            // Llega en otro hilo: Flutter solo se puede llamar desde el de
            // la ventana.
            ::PostMessage(target, MediaControls::kButtonMessage,
                          static_cast<WPARAM>(button), 0);
          }
          return S_OK;
        });
    if (SUCCEEDED(smtc->add_ButtonPressed(handler.Get(), &token))) {
      registered = true;
    }
    smtc->get_DisplayUpdater(&display);
    if (display) {
      display->put_Type(ABI::Windows::Media::MediaPlaybackType_Music);
    }
  }

  void Update(const flutter::EncodableMap& args) {
    const bool now_active = BoolArg(args, "active");
    const bool now_playing = BoolArg(args, "playing");
    if (now_active != active || now_playing != playing) {
      active = now_active;
      playing = now_playing;
      UpdateThumbButtons();
    }
    if (!smtc) return;
    smtc->put_IsEnabled(active);
    if (!active) return;
    smtc->put_PlaybackStatus(
        playing
            ? ABI::Windows::Media::MediaPlaybackStatus_Playing
            : ABI::Windows::Media::MediaPlaybackStatus_Paused);
    if (!display) return;
    ComPtr<IMusicDisplayProperties> music;
    if (SUCCEEDED(display->get_MusicProperties(&music)) && music) {
      const std::string* title = StringArg(args, "title");
      const std::string* artist = StringArg(args, "artist");
      const std::wstring t = Wide(title ? *title : std::string());
      const std::wstring a = Wide(artist ? *artist : std::string());
      music->put_Title(HStringReference(t.c_str()).Get());
      music->put_Artist(HStringReference(a.c_str()).Get());
    }
    display->Update();
  }
};

MediaControls::MediaControls(HWND window,
                             flutter::BinaryMessenger* messenger)
    : impl_(std::make_unique<Impl>()) {
  impl_->window = window;
  impl_->Init();
  impl_->channel =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          messenger, "sonora/windows",
          &flutter::StandardMethodCodec::GetInstance());
  Impl* impl = impl_.get();
  impl_->channel->SetMethodCallHandler(
      [impl](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "media") {
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());
          if (args != nullptr) impl->Update(*args);
          // Siempre true: la miniatura de la barra de tareas puede llegar
          // después, y necesita el estado aunque no haya SMTC.
          result->Success(flutter::EncodableValue(true));
          return;
        }
        result->NotImplemented();
      });
}

MediaControls::~MediaControls() {
  if (impl_->channel) impl_->channel->SetMethodCallHandler(nullptr);
  if (impl_->smtc) {
    if (impl_->registered) impl_->smtc->remove_ButtonPressed(impl_->token);
    impl_->smtc->put_IsEnabled(false);
  }
}

bool MediaControls::HandleMessage(UINT message, WPARAM wparam) {
  if (message == impl_->taskbar_created && message != 0) {
    impl_->AddThumbButtons();
    return true;
  }
  if (message == WM_COMMAND && HIWORD(wparam) == THBN_CLICKED) {
    const char* name = nullptr;
    switch (LOWORD(wparam)) {
      case kPrevious:
        name = "previous";
        break;
      case kToggle:
        name = "toggle";
        break;
      case kNext:
        name = "next";
        break;
    }
    if (name == nullptr) return false;
    if (impl_->channel) {
      impl_->channel->InvokeMethod(
          "mediaButton", std::make_unique<flutter::EncodableValue>(name));
    }
    return true;
  }
  if (message != kButtonMessage) return false;
  const char* name = ButtonName(wparam);
  if (name != nullptr && impl_->channel) {
    impl_->channel->InvokeMethod(
        "mediaButton", std::make_unique<flutter::EncodableValue>(name));
  }
  return true;
}
