#ifndef RUNNER_MEDIA_CONTROLS_H_
#define RUNNER_MEDIA_CONTROLS_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>

// Controles multimedia de Windows (System Media Transport Controls): las
// teclas de reproducir, pausar, siguiente y anterior funcionan aunque Sonora
// esté minimizada o en segundo plano, el panel de volumen de Windows
// muestra la canción y la miniatura de la barra de tareas tiene botones de
// anterior, reproducir/pausa y siguiente. Canal «sonora/windows».
//
// Dart → nativo: «media» con {title, artist, playing, active}.
// Nativo → Dart: «mediaButton» con "play", "pause", "toggle", "next",
// "previous" o "stop".
class MediaControls {
 public:
  // Mensaje propio con el que el botón (que llega en otro hilo) se pasa al
  // hilo de la ventana.
  static constexpr UINT kButtonMessage = WM_APP + 0x51;

  MediaControls(HWND window, flutter::BinaryMessenger* messenger);
  ~MediaControls();

  // Llamar desde el MessageHandler de la ventana. Devuelve true si era suyo.
  bool HandleMessage(UINT message, WPARAM wparam);

 private:
  struct Impl;
  std::unique_ptr<Impl> impl_;
};

#endif  // RUNNER_MEDIA_CONTROLS_H_
