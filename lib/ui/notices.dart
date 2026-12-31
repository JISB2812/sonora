import 'package:flutter/material.dart';

import '../core/haptics.dart';
import '../core/player_controller.dart';

/// Llaves globales para mostrar avisos desde cualquier pantalla.
final messengerKey = GlobalKey<ScaffoldMessengerState>();
final navigatorKey = GlobalKey<NavigatorState>();

/// Muestra cada aviso importante 8 s, con "Ver" para leer la lista.
void attachNotices(PlayerController p) {
  p.lastNotice.addListener(() {
    final n = p.lastNotice.value;
    final m = messengerKey.currentState;
    if (n == null || m == null) return;
    Haptics.warning();
    m.hideCurrentSnackBar();
    m.showSnackBar(
      noticeBar(
        n.message,
        onSee: () {
          final ctx = navigatorKey.currentContext;
          if (ctx != null) showNotices(ctx, p);
        },
      ),
    );
  });
}

/// Un aviso: dos renglones como mucho, para leerlo de un vistazo.
SnackBar noticeBar(String message, {required VoidCallback onSee}) => SnackBar(
  content: Text(message, maxLines: 2, overflow: TextOverflow.ellipsis),
  duration: const Duration(seconds: 8),
  showCloseIcon: true,
  action: SnackBarAction(label: 'Ver', onPressed: onSee),
);

/// Lista de avisos recientes (cortes, saltos, versiones alternativas).
Future<void> showNotices(BuildContext context, PlayerController p) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        builder: (ctx, scroll) => p.notices.isEmpty
            ? const Center(child: Text('Sin avisos por ahora'))
            : ListView(
                controller: scroll,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Text(
                      'Avisos recientes',
                      style: Theme.of(ctx).textTheme.titleLarge,
                    ),
                  ),
                  for (final n in p.notices)
                    ListTile(
                      leading: Icon(
                        n.toast ? Icons.error_outline : Icons.info_outline,
                      ),
                      title: Text(n.message),
                      subtitle: Text(
                        '${_hm(n.at)}${n.track.isEmpty ? '' : ' · ${n.track}'}',
                      ),
                    ),
                ],
              ),
      ),
    );

String _hm(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
