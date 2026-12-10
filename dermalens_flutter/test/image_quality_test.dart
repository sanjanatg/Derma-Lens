import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'package:dermalens_app/services/image_quality_service.dart';

void main() {
  test('technical gate rejects images below minimum dimensions', () {
    final image = img.Image(width: 120, height: 120);
    final encoded = img.encodePng(image);
    final report = const ImageQualityService().inspectBytes(encoded);
    expect(report.isUsable, isFalse);
    expect(report.issues.join(' '), contains('320'));
  });

  test('technical gate does not call image quality medical suitability', () {
    final image = img.Image(width: 320, height: 320);
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        final shade = (x + y).isEven ? 80 : 180;
        image.setPixelRgb(x, y, shade, shade, shade);
      }
    }
    final report =
        const ImageQualityService().inspectBytes(img.encodePng(image));
    expect(report.isUsable, isTrue);
  });
}
