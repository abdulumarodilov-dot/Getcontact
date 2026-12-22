import 'package:flutter_test/flutter_test.dart';
import 'package:getcontact/services/contact_saver.dart';

// Misollardagi ism va raqamlar o'ylab topilgan.
void main() {
  ContactInfo of(Map<String, String> m) =>
      ContactInfo.fromRecord(m.entries.toList());

  test('familiya, ism, otasining ismi', () {
    expect(ContactInfo.parseName('KARIMOVA LOLA ANVAROVNA'),
        ('Karimova', 'Lola', 'Anvarovna'));
    expect(ContactInfo.parseName("KARIMOV  ALI VALI O'G'LI"),
        ('Karimov', 'Ali', "Vali o'g'li"));
    expect(ContactInfo.parseName('КАРИМОВ АЛИ ВАЛИ ЎҒЛИ'),
        ('Каримов', 'Али', 'Вали ўғли'));
    expect(ContactInfo.parseName('Karimov Ali'), ('Karimov', 'Ali', ''));
  });

  test("tashkilot nomi bo'linmaydi", () {
    expect(ContactInfo.parseName('MISOL SAVDO MCHJ'),
        ('', 'MISOL SAVDO MCHJ', ''));
    expect(ContactInfo.parseName('ООО "ПРИМЕР"'), ('', 'ООО "ПРИМЕР"', ''));
  });

  test("tug'ilgan kun matndan olinadi", () {
    final c = of({
      'abonent': 'KARIMOVA LOLA ANVAROVNA',
      'sana_1': '2024-05-14',
      'bergan_organ': 'ГОВД, 27.02.2017; Дата рожд.:15.03.1990',
    });
    expect(c.birthdayText, '15.03.1990');
    expect(c.fullName, 'Karimova Lola Anvarovna');
  });

  test("tug'ilgan kun JShShIR'dan olinadi", () {
    expect(of({'jshshir': '41503900000000'}).birthdayText, '15.03.1990');
    expect(of({'jshshir': '50107050000000'}).birthdayText, '01.07.2005');
  });

  test("noto'g'ri yoki yo'q sana", () {
    expect(of({'jshshir': '43102900000000'}).birthday, isNull); // 31-fevral
    expect(of({'jshshir': '123'}).birthday, isNull);
    // Pasport berilgan sana tug'ilgan kun deb olinmasin
    expect(of({'bergan_organ': 'ГОВД, 27.02.2017'}).birthday, isNull);
  });

  test("alohida ustun ustun turadi", () {
    expect(
        of({"tug'ilgan_sana": '1988-12-01', 'jshshir': '41503900000000'})
            .birthdayText,
        '01.12.1988');
  });
}
