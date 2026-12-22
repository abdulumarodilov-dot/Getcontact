#!/usr/bin/env bash
# APK'ni doimiy kalit bilan imzolaydi: tool/sign_apk.sh <apk>
#
# Nega kerak? GitHub har build'da yangi vaqtinchalik kalit yaratadi va
# Android boshqa kalitli APK'ni eskisining ustidan o'rnatmaydi.
#
# Kalit repo'da SAQLANMAYDI (repo ochiq). U GitHub → Settings → Secrets →
# Actions dagi ANDROID_KEY da turadi, ko'rinishi: parol:base64(getcontact.p12)
set -euo pipefail
APK="$1"

if [ -z "${ANDROID_KEY:-}" ]; then
  echo "::error::ANDROID_KEY topilmadi. GitHub → Settings → Secrets and variables → Actions → New repository secret"
  exit 1
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
umask 077
KEY="$(printf '%s' "$ANDROID_KEY" | tr -d '[:space:]')"
export KS_PASS="${KEY%%:*}"
[ -z "${GITHUB_ACTIONS:-}" ] || echo "::add-mask::$KS_PASS"
if ! printf '%s' "${KEY#*:}" | base64 -d > "$TMP/key.p12"; then
  echo "::error::ANDROID_KEY to'liq nusxalanmagan"
  exit 1
fi

SIGNER="$(command -v apksigner || true)"
[ -n "$SIGNER" ] || SIGNER="$(ls "$ANDROID_HOME"/build-tools/*/apksigner | sort -V | tail -1)"

"$SIGNER" sign --ks "$TMP/key.p12" --ks-type PKCS12 \
  --ks-key-alias getcontact --ks-pass env:KS_PASS --key-pass env:KS_PASS "$APK"
rm -f "$APK.idsig"
"$SIGNER" verify --print-certs "$APK" | grep "SHA-256"
echo "✅ APK doimiy kalit bilan imzolandi"
