#include "media_controls.h"

#include <flutter/standard_method_codec.h>
#include <roapi.h>
#include <systemmediatransportcontrolsinterop.h>
#include <windows.media.h>
#include <wrl.h>
#include <wrl/wrappers/corewrappers.h>

#include <string>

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

}  // namespace

struct MediaControls::Impl {
  HWND window = nullptr;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel;
  ComPtr<ISystemMediaTransportControls> smtc;
  ComPtr<ISystemMediaTransportControlsDisplayUpdater> display;
  EventRegistrationToken token{};
  bool registered = false;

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
    if (!smtc) return;
    const bool active = BoolArg(args, "active");
    smtc->put_IsEnabled(active);
    if (!active) return;
    smtc->put_PlaybackStatus(
        BoolArg(args, "playing")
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
          result->Success(flutter::EncodableValue(impl->smtc != nullptr));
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
  if (message != kButtonMessage) return false;
  const char* name = ButtonName(wparam);
  if (name != nullptr && impl_->channel) {
    impl_->channel->InvokeMethod(
        "mediaButton", std::make_unique<flutter::EncodableValue>(name));
  }
  return true;
}
