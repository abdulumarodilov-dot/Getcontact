#!/usr/bin/env bash
# flutter create dan keyin Android sozlamalarini qo'llaydi
set -e

MANIFEST="android/app/src/main/AndroidManifest.xml"
GRADLE_KTS="android/app/build.gradle.kts"
GRADLE="android/app/build.gradle"

echo "→ AndroidManifest.xml yangilanmoqda (ruxsatlar + icon + label)"
python3 - "$MANIFEST" <<'PY'
import re, sys
path = sys.argv[1]
src = open(path, encoding='utf-8').read()

# 1) Ruxsatlar
perms = '''    <uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" />
    <uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE"
        android:maxSdkVersion="32" />
    <uses-permission android:name="android.permission.MANAGE_EXTERNAL_STORAGE" />
    <uses-permission android:name="android.permission.USE_BIOMETRIC" />
    <uses-permission android:name="android.permission.USE_FINGERPRINT" />
    <uses-permission android:name="android.permission.SYSTEM_ALERT_WINDOW" />
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
    <uses-permission android:name="android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS" />
'''
if 'MANAGE_EXTERNAL_STORAGE' not in src:
    i = src.index('>', src.index('<manifest')) + 1
    src = src[:i] + '\n' + perms + src[i:]
    print('   Ruxsatlar qo\'shildi')

# 1b) Android 11+ paket ko'rinishi.
# Busiz url_launcher tel:/sms: ilovasini "yo'q" deb hisoblaydi va
# qo'ng'iroq tugmasi jim turib qoladi.
# DIQQAT: flutter create yangi versiyalarda <queries> blokini o'zi qo'shadi
# (PROCESS_TEXT uchun). Shuning uchun blok bor-yo'qligini emas, aynan
# tel sxemasi bor-yo'qligini tekshiramiz va mavjud blok ichiga qo'shamiz.
intents = '''        <intent>
            <action android:name="android.intent.action.VIEW" />
            <data android:scheme="tel" />
        </intent>
        <intent>
            <action android:name="android.intent.action.VIEW" />
            <data android:scheme="sms" />
        </intent>
        <intent>
            <action android:name="android.intent.action.DIAL" />
        </intent>
        <intent>
            <action android:name="android.intent.action.VIEW" />
            <data android:scheme="tg" />
        </intent>
'''
if 'android:scheme="tel"' in src:
    print('   <queries>: tel/sms allaqachon bor')
elif '<queries>' in src:
    i = src.index('<queries>') + len('<queries>')
    src = src[:i] + '\n' + intents + src[i:]
    print('   mavjud <queries> ichiga tel/sms qo\'shildi')
else:
    i = src.index('>', src.index('<manifest')) + 1
    src = src[:i] + '\n    <queries>\n' + intents + '    </queries>\n' + src[i:]
    print('   yangi <queries> (tel/sms) qo\'shildi')

# 2) Ilova nomi
src = re.sub(r'android:label="[^"]*"', 'android:label="Getcontact"', src, count=1)

# 3) <application tegiga barcha atributlarni birdan qo'shamiz
# (requestLegacyExternalStorage + icon + roundIcon)
app_tag = '<application'
extra_attrs = ''
if 'android:icon="@mipmap/ic_launcher"' not in src:
    extra_attrs += '\n        android:icon="@mipmap/ic_launcher"'
    extra_attrs += '\n        android:roundIcon="@mipmap/ic_launcher_round"'
if 'requestLegacyExternalStorage' not in src:
    extra_attrs += '\n        android:requestLegacyExternalStorage="true"'

if extra_attrs:
    src = src.replace(app_tag, app_tag + extra_attrs, 1)
    print(f'   application atributlari qo\'shildi:{extra_attrs}')
else:
    print('   application atributlari allaqachon mavjud')

open(path, 'w', encoding='utf-8').write(src)
print('   AndroidManifest.xml yangilandi')
PY

echo "→ MainActivity FlutterFragmentActivity'ga o'tkazilmoqda"
# local_auth (barmoq izi / Face ID) androidx.biometric'ni ishlatadi, u esa
# FragmentActivity talab qiladi. flutter create oddiy FlutterActivity yasaydi —
# o'zgartirmasak biometrika "no_fragment_activity" xatosi bilan ishlamaydi.
python3 - <<'PY'
import glob, re, sys

files = glob.glob('android/app/src/main/kotlin/**/MainActivity.kt', recursive=True)
files += glob.glob('android/app/src/main/java/**/MainActivity.java', recursive=True)
if not files:
    print('   MainActivity topilmadi — o\'tkazib yuborildi')
    sys.exit(0)

for path in files:
    src = open(path, encoding='utf-8').read()
    if 'FlutterFragmentActivity' in src:
        print(f'   {path}: allaqachon FlutterFragmentActivity')
        continue
    # Import va sinf e'lonida nomni almashtiramiz
    src = src.replace('io.flutter.embedding.android.FlutterActivity',
                      'io.flutter.embedding.android.FlutterFragmentActivity')
    src = re.sub(r'\bFlutterActivity\b', 'FlutterFragmentActivity', src)
    open(path, 'w', encoding='utf-8').write(src)
    print(f'   {path}: FlutterFragmentActivity qilindi')
PY

echo "→ Qo'ng'iroq identifikatori (Kotlin) o'rnatilmoqda"
# MainActivity.kt tool/android/ dagi andoza bilan to'liq almashtiriladi.
# Andoza ichida MainActivity, CallerIdService va oyna kodi birga turadi.
# Andoza topilmasa — yuqoridagi qadam MainActivity'ni FlutterFragmentActivity
# qilib qo'ygan bo'ladi, ya'ni biometrika baribir ishlaydi, faqat
# qo'ng'iroq oynasi bo'lmaydi.
python3 - <<'PY'
import glob, os, sys

TPL = 'tool/android/MainActivity.kt'
if not os.path.exists(TPL):
    print(f'   {TPL} topilmadi — qo\'ng\'iroq qismi o\'tkazib yuborildi')
    sys.exit(0)

mains = glob.glob('android/app/src/main/kotlin/**/MainActivity.kt', recursive=True)
if not mains:
    print('   MainActivity.kt topilmadi — o\'tkazib yuborildi')
    sys.exit(0)

main_path = mains[0]
pkg_dir = os.path.dirname(main_path)

# Paket nomini aynan mavjud fayldan olamiz — u build.gradle dagi
# namespace bilan mos bo'lishi shart, taxmin qilib bo'lmaydi.
pkg = None
for line in open(main_path, encoding='utf-8'):
    s = line.strip()
    if s.startswith('package '):
        pkg = s[len('package '):].strip().rstrip(';')
        break

if not pkg:
    print('   package qatori topilmadi — o\'tkazib yuborildi')
    sys.exit(0)
print(f'   paket: {pkg}')

tpl = open(TPL, encoding='utf-8').read()

# Andoza haqiqatan Kotlin ekanini tekshiramiz. Noto'g'ri matn tushib
# qolsa, Kotlin kompilyatori yuzlab "Expecting a top level declaration"
# xatosi beradi va sabab ko'rinmay qoladi — shuning uchun shu yerda
# aniq xabar bilan to'xtaymiz.
missing = [m for m in ('__PACKAGE__', 'class MainActivity',
                       'class CallerIdService') if m not in tpl]
if missing:
    print(f'   ❌ {TPL} andozaga o\'xshamaydi, topilmadi: {missing}')
    print('      Faylning 1-qatori "// Bu fayl andoza" bo\'lishi kerak.')
    print(f'      Hozirgi 1-qator: {tpl.splitlines()[0][:80] if tpl else "(bo\'sh)"}')
    sys.exit(1)

open(main_path, 'w', encoding='utf-8').write(tpl.replace('__PACKAGE__', pkg))
print(f'   {main_path} andoza bilan almashtirildi')

# Manifestga xizmatni qo'shamiz.
# To'liq nom yoziladi (".CallerIdService" emas) — AGP 8 da manifestda
# package atributi yo'q, nisbiy nom namespace'ga bog'lanadi va
# chalkashlik chiqishi mumkin.
mf = 'android/app/src/main/AndroidManifest.xml'
src = open(mf, encoding='utf-8').read()
if 'CallerIdService' in src:
    print('   manifest: xizmat allaqachon bor')
else:
    svc = f'''        <service
            android:name="{pkg}.CallerIdService"
            android:exported="true"
            android:permission="android.permission.BIND_SCREENING_SERVICE">
            <intent-filter>
                <action android:name="android.telecom.CallScreeningService" />
            </intent-filter>
        </service>
'''
    i = src.rindex('</application>')
    src = src[:i] + svc + src[i:]
    open(mf, 'w', encoding='utf-8').write(src)
    print('   manifest: CallerIdService qo\'shildi')
PY

echo "→ minSdk sozlanmoqda"
for f in "$GRADLE_KTS" "$GRADLE"; do
  if [ -f "$f" ]; then
    python3 - "$f" <<'PY'
import re, sys
path = sys.argv[1]
src = open(path, encoding='utf-8').read()
src = re.sub(r'minSdk(Version)?\s*=?\s*[\w.]+', 'minSdk = 24'
             if path.endswith('.kts') else 'minSdkVersion 24', src)
open(path, 'w', encoding='utf-8').write(src)
print(f'   {path} yangilandi')
PY
  fi
done

echo "→ androidx.security qo'shilmoqda (baza kalitini saqlash uchun)"
# CallerIdStore kalitni EncryptedSharedPreferences'da saqlaydi.
# Bu kutubxona flutter_secure_storage orqali transitiv keladi, lekin
# u yerda "implementation" bo'lgani uchun bizning kodimiz unga qarshi
# kompilyatsiya qila olmaydi — shuning uchun ochiq e'lon qilamiz.
python3 - "$GRADLE_KTS" "$GRADLE" <<'PY'
import os, sys

for path in sys.argv[1:]:
    if not os.path.exists(path):
        continue
    src = open(path, encoding='utf-8').read()
    if 'security-crypto' in src:
        print(f'   {path}: allaqachon bor')
        continue

    # sqlcipher-android compileOnly: kutubxona ilovada allaqachon bor
    # (sqflite_sqlcipher orqali), lekin u yerda "implementation" bo'lgani
    # uchun bizning kodimizga ko'rinmaydi. compileOnly faqat kompilyatsiya
    # uchun qo'shadi — ikki nusxa yoki versiya to'qnashuvi bo'lmaydi.
    # androidx.sqlite ham kerak: zetetic'ning SQLiteDatabase sinfi
    # SupportSQLiteDatabase interfeysidan meros oladi va Kotlin ota
    # sinfni ko'ra olmasa "Cannot access ... supertype" xatosi chiqadi.
    if path.endswith('.kts'):
        block = ('\ndependencies {\n'
                 '    implementation("androidx.security:security-crypto:1.0.0")\n'
                 '    compileOnly("net.zetetic:sqlcipher-android:4.5.4")\n'
                 '    compileOnly("androidx.sqlite:sqlite:2.3.1")\n'
                 '}\n')
    else:
        block = ('\ndependencies {\n'
                 "    implementation 'androidx.security:security-crypto:1.0.0'\n"
                 "    compileOnly 'net.zetetic:sqlcipher-android:4.5.4'\n"
                 "    compileOnly 'androidx.sqlite:sqlite:2.3.1'\n"
                 '}\n')

    # Gradle bir nechta dependencies blokini qo'shib hisoblaydi,
    # shuning uchun faylning oxiriga qo'shsak kifoya.
    open(path, 'w', encoding='utf-8').write(src + block)
    print(f'   {path}: security-crypto qo\'shildi')
PY

echo "→ SQLCipher uchun ProGuard qoidalari"
cat > android/app/proguard-rules.pro <<'EOF'
# SQLCipher — R8 sinflarni o'chirib yubormasligi uchun.
# sqflite_sqlcipher 3.x "net.zetetic:sqlcipher-android" ishlatadi,
# eski "net.sqlcipher" emas — paket nomi shuning uchun boshqacha.
-keep,includedescriptorclasses class net.zetetic.database.** { *; }
-keepclasseswithmembernames class net.zetetic.database.** {
    native <methods>;
}
-dontwarn net.zetetic.database.**

# flutter_secure_storage v11 — Google Tink
-keep class com.google.crypto.tink.** { *; }
-dontwarn com.google.crypto.tink.**

# local_auth — biometric authentication
-keep class io.flutter.embedding.engine.plugins.shim.** { *; }
EOF
echo "   proguard-rules.pro yaratildi"

python3 - "$GRADLE_KTS" "$GRADLE" <<'PY'
import os, re, sys

for path in sys.argv[1:]:
    if not os.path.exists(path):
        continue
    src = open(path, encoding='utf-8').read()
    if 'proguard-rules.pro' in src:
        print(f'   {path}: allaqachon ulangan')
        continue

    kts = path.endswith('.kts')
    if kts:
        line = ('\n            proguardFiles(\n'
                '                getDefaultProguardFile("proguard-android-optimize.txt"),\n'
                '                "proguard-rules.pro"\n'
                '            )')
    else:
        line = ('\n            proguardFiles '
                'getDefaultProguardFile("proguard-android-optimize.txt"), '
                '"proguard-rules.pro"')

    # buildTypes { ... release { ... } } ichidagi release blokini topamiz
    m = re.search(r'buildTypes\s*\{', src)
    if not m:
        print(f'   {path}: buildTypes bloki topilmadi, o\'tkazib yuborildi')
        continue

    rel = re.search(r'release\s*\{', src[m.end():])
    if not rel:
        print(f'   {path}: release bloki topilmadi, o\'tkazib yuborildi')
        continue

    pos = m.end() + rel.end()
    src = src[:pos] + line + src[pos:]
    open(path, 'w', encoding='utf-8').write(src)
    print(f'   {path}: proguardFiles qo\'shildi')
PY

echo "✅ Android sozlamalari qo'llandi"
