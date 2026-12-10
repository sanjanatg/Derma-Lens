import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:dermalens_app/models/analysis_result.dart';
import 'package:dermalens_app/providers/history_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('saved scan reloads and can be deleted', () async {
    final tempRoot = await Directory.systemTemp.createTemp('dermalens-test-');
    final images = Directory('${tempRoot.path}/source')..createSync();
    final image = File('${images.path}/capture.jpg')
      ..writeAsBytesSync([1, 2, 3]);
    final storage = Directory('${tempRoot.path}/saved');
    HistoryNotifier createNotifier() =>
        HistoryNotifier(storageDirectory: () async => storage);

    final first = createNotifier();
    await first.ready;
    await first.addScan(AnalysisResult(
      imagePath: image.path,
      date: DateTime.utc(2026, 1, 2),
      scores: List.filled(8, 0.0),
      isMalignant: false,
      predictedClassIndex: 4,
    ));
    expect(first.state, hasLength(1));
    expect(first.state.single.imagePath, isNot(image.path));
    expect(await File(first.state.single.imagePath).exists(), isTrue);
    first.dispose();

    final reopened = createNotifier();
    await reopened.ready;
    expect(reopened.state, hasLength(1));
    expect(reopened.state.single.date, DateTime.utc(2026, 1, 2));
    await reopened.clearHistory();
    expect(reopened.state, isEmpty);
    reopened.dispose();
    await tempRoot.delete(recursive: true);
  });
}
