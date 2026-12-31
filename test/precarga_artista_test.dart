import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/music_source.dart';
import 'package:sonora/ui/artist_page.dart';

import 'player_controller_test.dart' show FakeSource;

class _Src extends FakeSource {
  int calls = 0;
  @override
  bool get artistsSupported => true;
  @override
  Future<ArtistData> artist(String browseId) async {
    calls++;
    return ArtistData(
      info: ArtistInfo(id: browseId, name: 'X'),
    );
  }
}

void main() {
  setUp(ArtistPrefetch.reset);

  testWidgets('enfocar un artista un momento lo precarga una vez (04.36)', (
    t,
  ) async {
    final src = _Src();
    late BuildContext ctx;
    await t.pumpWidget(
      Provider<MusicSource>.value(
        value: src,
        child: Builder(
          builder: (c) {
            ctx = c;
            return const SizedBox();
          },
        ),
      ),
    );
    // Pasar de largo no pide nada.
    ArtistPrefetch.onFocus(ctx, true, 'A', browseId: 'a');
    await t.pump(const Duration(milliseconds: 100));
    ArtistPrefetch.onFocus(ctx, false, 'A', browseId: 'a');
    await t.pump(ArtistPrefetch.wait);
    expect(src.calls, 0);

    // Quedarse encima, sí; y una sola vez.
    ArtistPrefetch.onFocus(ctx, true, 'A', browseId: 'a');
    await t.pump(ArtistPrefetch.wait);
    await t.pump();
    expect(src.calls, 1);
    ArtistPrefetch.onFocus(ctx, true, 'A', browseId: 'a');
    await t.pump(ArtistPrefetch.wait);
    expect(src.calls, 1);
    expect(ArtistPrefetch.count, 1);
  });
}
