import 'package:dahaby/data/device_name.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('names the phone as maker, model and system', () {
    expect(
      describeDevice('Xiaomi', 'Redmi Note 9 Pro', 'Android 12'),
      'Xiaomi Redmi Note 9 Pro, Android 12',
    );
    expect(
      describeDevice('samsung', 'SM-A525F', 'Android 14'),
      'Samsung SM-A525F, Android 14',
    );
    expect(
      describeDevice('Xiaomi', 'Xiaomi 13', 'Android 14'),
      'Xiaomi 13, Android 14',
    );
    expect(
      describeDevice('Apple', 'iPhone 15 Pro', 'iOS 18.2'),
      'Apple iPhone 15 Pro, iOS 18.2',
    );
    expect(describeDevice(null, 'chrome', 'MacIntel'), 'chrome, MacIntel');
    expect(describeDevice(null, '  ', null), isNull);
  });
}
