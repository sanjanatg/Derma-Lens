import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dermalens_app/services/inference_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('bundled TFLite model matches the reviewed SHA-256 pin', () async {
    final bytes = (await rootBundle.load('assets/fairdermnet_int8.tflite'))
        .buffer
        .asUint8List();
    expect(sha256.convert(bytes).toString(), bundledModelSha256);
  });
}
