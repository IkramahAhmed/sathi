import 'package:flutter_test/flutter_test.dart';
import 'package:saathi/features/udhaar/domain/phone.dart';

void main() {
  test('contact numbers become the local form the phone box takes', () {
    expect(localPhone('+92 300 1234567'), '03001234567');
    expect(localPhone('0300-1234567'), '03001234567');
    expect(localPhone('(0300) 123 4567'), '03001234567');
    expect(localPhone('00923001234567'), '03001234567');
    expect(localPhone('923001234567'), '03001234567');
    expect(localPhone('3001234567'), '03001234567');
  });

  test('a number with no digits gives an empty string', () {
    expect(localPhone(''), '');
    expect(localPhone('n/a'), '');
  });

  test('the local form still works for WhatsApp', () {
    expect(whatsAppNumber(localPhone('+92 300 1234567')), '923001234567');
  });
}
