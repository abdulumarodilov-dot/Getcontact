import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'db_service.dart';

/// Kontaktga yoziladigan ma'lumot: familiya, ism, otasining ismi va
/// tug'ilgan kun. Pasport, JShShIR va manzil ataylab olinmaydi — kontaktlar
/// bulutga sinxronlanadi va boshqa ilovalarga ham ko'rinadi.
class ContactInfo {
  final String family;
  final String given;
  final String middle;
  final DateTime? birthday;

  const ContactInfo({
    this.family = '',
    this.given = '',
    this.middle = '',
    this.birthday,
  });

  String get fullName =>
      [family, given, middle].where((s) => s.isNotEmpty).join(' ');

  /// "15.03.1990" yoki bo'sh
  String get birthdayText {
    final b = birthday;
    if (b == null) return '';
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(b.day)}.${two(b.month)}.${b.year}';
  }

  factory ContactInfo.fromRecord(DbRecord record) {
    String find(List<String> prefixes) {
      for (final e in record) {
        final k = _key(e.key.trim());
        if (prefixes.any(k.startsWith) && e.value.trim().isNotEmpty) {
          return e.value;
        }
      }
      return '';
    }

    final whole = find(const ['abonent', 'fio']);
    final n = whole.isNotEmpty
        ? parseName(whole)
        : (_pretty(find(const ['familiya'])), _pretty(find(const ['ism'])), '');

    return ContactInfo(
      family: n.$1,
      given: n.$2,
      middle: n.$3,
      birthday: birthdayOf(record),
    );
  }

  // ── Ism ─────────────────────────────────────────────────

  /// (familiya, ism, otasining ismi):
  /// "KARIMOV ALI VALI O'G'LI" → Karimov | Ali | Vali o'g'li
  ///
  /// Odam ismiga o'xshamasa (tashkilot, raqamli nom, bitta so'z) —
  /// bo'linmay, aynan o'zi ism maydoniga yoziladi.
  static (String, String, String) parseName(String raw) {
    final text = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    final words = text.split(' ');
    final isPerson = words.length >= 2 &&
        words.length <= 4 &&
        !RegExp(r'[0-9"«»“”.,()/№]').hasMatch(text) &&
        !words.any((w) => _orgWords.contains(_key(w)));
    if (!isPerson) return ('', text, '');

    return (
      _pretty(words[0]),
      _pretty(words[1]),
      _pretty(words.skip(2).join(' ')),
    );
  }

  static const _orgWords = {
    'mchj', 'xk', 'yatt', 'aj', 'qk', 'ooo', 'oao', 'zao', 'chp', 'fx',
    'jamiyati', 'korxonasi',
    'мчж', 'хк', 'ятт', 'аж', 'қк', 'ооо', 'оао', 'зао', 'ао', 'чп', 'ип',
    'сп', 'гуп', 'фх', 'жамияти', 'корхонаси',
  };

  /// Kichik harfda yoziladigan qo'shimchalar
  static const _suffixes = {
    'ogli', 'ugli', 'qizi', 'kizi', //
    'ўғли', 'угли', 'огли', 'оглы', 'қизи', 'кизи', 'кызы',
  };

  /// Solishtirish uchun: kichik harf, har xil apostroflarsiz
  static String _key(String w) =>
      w.toLowerCase().replaceAll(RegExp("['`’‘ʻʼ]"), '');

  /// Bazada ismlar KATTA harfda: "KARIMOVA" → "Karimova".
  /// Aralash yozilgan ismga tegmaymiz.
  static String _pretty(String text) {
    final s = text.trim();
    if (s.isEmpty || s != s.toUpperCase()) return s;
    return s.split(' ').map((w) {
      if (_suffixes.contains(_key(w))) return w.toLowerCase();
      return w
          .split('-')
          .map((p) => p.isEmpty ? p : p[0] + p.substring(1).toLowerCase())
          .join('-');
    }).join(' ');
  }

  // ── Tug'ilgan kun ───────────────────────────────────────

  /// Ishonchlilik tartibida qidiramiz:
  ///   1) alohida `tugilgan...` ustuni;
  ///   2) matn ichidagi «Дата рожд.:15.03.1990» (odatda bergan_organ'da);
  ///   3) JShShIR ichidagi sana.
  /// `sana_1`, `sana_2` ishlatilmaydi — ular tug'ilgan kun emas.
  static DateTime? birthdayOf(DbRecord record) {
    for (final e in record) {
      if (_key(e.key.trim()).startsWith('tugilgan')) {
        final d = _dateIn(e.value);
        if (d != null) return d;
      }
    }

    final mark = RegExp(r'(дата\s*рожд|туғилган|tug.?ilgan)[^0-9]{0,20}',
        caseSensitive: false, unicode: true);
    for (final e in record) {
      final m = mark.firstMatch(e.value);
      if (m == null) continue;
      final d = _dateIn(e.value.substring(m.end));
      if (d != null) return d;
    }

    for (final e in record) {
      final k = _key(e.key.trim());
      if (k.startsWith('jshshir') || k.startsWith('pinfl')) {
        final d = _birthdayFromPinfl(e.value);
        if (d != null) return d;
      }
    }
    return null;
  }

  /// Matn BOSHIDAGI sana: 15.03.1990 yoki 1990-03-15
  static DateTime? _dateIn(String text) {
    final s = text.trim();
    var m = RegExp(r'^(\d{1,2})[./-](\d{1,2})[./-](\d{4})').firstMatch(s);
    if (m != null) {
      return _valid(
          int.parse(m[3]!), int.parse(m[2]!), int.parse(m[1]!));
    }
    m = RegExp(r'^(\d{4})[./-](\d{1,2})[./-](\d{1,2})').firstMatch(s);
    if (m != null) {
      return _valid(
          int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
    }
    return null;
  }

  /// JShShIR: 1-raqam — jins va asr (3/4 → 19xx, 5/6 → 20xx),
  /// keyingi 6 tasi — KKOOYY. "41503900000000" → 15.03.1990
  static DateTime? _birthdayFromPinfl(String raw) {
    final d = raw.trim();
    if (!RegExp(r'^[3-6]\d{13}$').hasMatch(d)) return null;
    final century = d[0] == '3' || d[0] == '4' ? 1900 : 2000;
    return _valid(
      century + int.parse(d.substring(5, 7)),
      int.parse(d.substring(3, 5)),
      int.parse(d.substring(1, 3)),
    );
  }

  /// 31.02 kabi mavjud bo'lmagan yoki kelajakdagi sanalarni rad etadi
  static DateTime? _valid(int y, int m, int d) {
    final t = DateTime(y, m, d);
    if (t.year != y || t.month != m || t.day != d) return null;
    if (y < 1900 || t.isAfter(DateTime.now())) return null;
    return t;
  }
}

enum SaveContactResult {
  /// Kontakt saqlandi (iPhone)
  saved,

  /// Tizim oynasi ochildi, natijasini tizim aytmaydi (Android)
  opened,

  cancelled,

  /// Kontaktlarga ruxsat berilmagan (iPhone)
  denied,

  failed,
}

/// Raqamni telefon kontaktlariga saqlash.
///
/// Kontakt yashirincha yozilmaydi: tizimning «Yangi kontakt» oynasi
/// to'ldirilgan holda ochiladi, saqlashni foydalanuvchi tasdiqlaydi.
class ContactSaver {
  ContactSaver._();

  // Nom ContactSaverIosPlugin.swift va MainActivity.kt dagi bilan bir xil
  static const _ch = MethodChannel('getcontact/contacts');

  static Future<SaveContactResult> save(ContactInfo info, String phone) async {
    try {
      final b = info.birthday;
      final r = await _ch.invokeMethod<String>('save', {
        'family': info.family,
        'given': info.given,
        'middle': info.middle,
        'phone': phone,
        if (b != null) ...{
          'year': b.year,
          'month': b.month,
          'day': b.day,
        },
      });
      return SaveContactResult.values.asNameMap()[r] ??
          SaveContactResult.failed;
    } catch (e) {
      debugPrint('kontaktga saqlash: $e');
      return SaveContactResult.failed;
    }
  }
}
