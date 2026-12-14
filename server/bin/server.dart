import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:sonora_server/sonora_server.dart';

Future<void> main() async {
  final webDir = Platform.environment['WEB_DIR'] ?? 'web';
  final port = int.parse(Platform.environment['PORT'] ?? '8080');
  final Handler handler = Directory(webDir).existsSync()
      ? createSonoraHandler(webDir: webDir)
      : (Request _) => Response.notFound('web no compilada');
  final server = await io.serve(handler, InternetAddress.anyIPv4, port);
  stdout.writeln('Sonora server en :${server.port} (web: $webDir)');
}
