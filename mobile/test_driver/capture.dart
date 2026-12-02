import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() async {
  final output = Platform.environment['P7_SCREENSHOTS'];
  await integrationDriver(
    onScreenshot: (name, bytes, [args]) async {
      if (output != null) {
        final directory = await Directory(output).create(recursive: true);
        await File(
          '${directory.path}/$name.png',
        ).writeAsBytes(bytes, flush: true);
      }
      return bytes.isNotEmpty;
    },
  );
}
