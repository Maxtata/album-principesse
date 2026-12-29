#!/bin/bash
# Costruisce principesse.apk con i soli strumenti dell'Android SDK.
# Servono ANDROID_HOME, KS_FILE (firma PKCS12) e KS_PASS.
set -euo pipefail
cd "$(dirname "$0")"
CODE=${1:?numero versione}; NAME=${2:?nome versione}
BT=$(ls -d "$ANDROID_HOME"/build-tools/3[4-9]*.* | grep -v rc | sort -V | tail -1)
JAR=$(ls "$ANDROID_HOME"/platforms/android-3[4-9]/android.jar | sort -V | tail -1)
echo "Strumenti: $BT  Piattaforma: $JAR"
rm -rf build; mkdir -p build/{assets,classes,dex}
cp ../index.html ../manifest.webmanifest ../icona-*.png build/assets/
"$BT/aapt2" compile --dir res -o build/res.zip
"$BT/aapt2" link -o build/base.apk -I "$JAR" --manifest AndroidManifest.xml -A build/assets \
  --min-sdk-version 24 --target-sdk-version 34 --version-code "$CODE" --version-name "$NAME" build/res.zip
javac -Xlint:-options -source 11 -target 11 -classpath "$JAR" -d build/classes $(find src -name '*.java')
"$BT/d8" --release --min-api 24 --lib "$JAR" --output build/dex $(find build/classes -name '*.class')
(cd build/dex && zip -q ../base.apk classes.dex)
"$BT/zipalign" -f 4 build/base.apk build/allineato.apk
"$BT/apksigner" sign --ks "$KS_FILE" --ks-type PKCS12 --ks-pass env:KS_PASS --out build/principesse.apk build/allineato.apk
"$BT/apksigner" verify --verbose build/principesse.apk | head -5
"$BT/aapt2" dump badging build/principesse.apk | grep -E "^package|permission|sdkVersion|targetSdk"
