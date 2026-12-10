import 'package:flutter_notification_kit/flutter_notification_kit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('detectDeviceBrand', () {
    final cases = <(String?, String?, DeviceBrand)>[
      ('OnePlus', null, DeviceBrand.oneplus),
      (null, 'Samsung Electronics', DeviceBrand.samsung),
      ('samsung', null, DeviceBrand.samsung),
      ('Xiaomi', null, DeviceBrand.xiaomi),
      ('Redmi', null, DeviceBrand.xiaomi),
      ('POCO', null, DeviceBrand.xiaomi),
      ('HUAWEI', null, DeviceBrand.huawei),
      ('HONOR', null, DeviceBrand.honor),
      ('realme', null, DeviceBrand.realme),
      ('OPPO', null, DeviceBrand.oppo),
      ('vivo', null, DeviceBrand.vivo),
      ('iQOO', null, DeviceBrand.vivo),
      ('TECNO', null, DeviceBrand.transsion),
      ('Infinix', null, DeviceBrand.transsion),
      (null, 'itel', DeviceBrand.transsion),
      ('Nokia', null, DeviceBrand.nokia),
      ('HMD Global', null, DeviceBrand.nokia),
      ('Google', null, DeviceBrand.google),
      ('UnknownBrand', 'UnknownMaker', DeviceBrand.other),
      (null, null, DeviceBrand.other),
      ('', '', DeviceBrand.other),
    ];

    for (final (brand, manufacturer, expected) in cases) {
      test('maps brand=$brand manufacturer=$manufacturer to $expected', () {
        expect(
          detectDeviceBrand(brand: brand, manufacturer: manufacturer),
          expected,
        );
      });
    }

    test('checks oneplus before oppo across brand and manufacturer', () {
      expect(
        detectDeviceBrand(brand: 'OPPO', manufacturer: 'OnePlus'),
        DeviceBrand.oneplus,
      );
    });

    test('is case-insensitive and substring based', () {
      expect(detectDeviceBrand(brand: 'xxSAMSUNGxx'), DeviceBrand.samsung);
    });
  });
}
