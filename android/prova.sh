#!/bin/bash
# Prova l'app in un tablet simulato in modalita' aereo e scatta le schermate.
set -euxo pipefail
# PARTE: giochi, album o icona (si provano in parallelo su due tablet simulati)
APK=$1; OUT=$2; PARTE=$3; mkdir -p "$OUT"
export ANDROID_AVD_HOME="$HOME/.android/avd"; mkdir -p "$ANDROID_AVD_HOME"
S="$ANDROID_HOME/cmdline-tools/latest/bin"; IMG="system-images;android-${4:-34};google_apis;x86_64"
"$S/sdkmanager" --install "$IMG" emulator platform-tools >/dev/null
echo no | "$S/avdmanager" create avd -n t -k "$IMG" -d pixel_c --force
"$ANDROID_HOME/emulator/emulator" -avd t -no-window -no-audio -no-boot-anim -no-snapshot -gpu swiftshader_indirect -memory 3072 >"$OUT/emulatore.log" 2>&1 &
sleep 8; kill -0 $! || { cat "$OUT/emulatore.log"; exit 1; }
A="$ANDROID_HOME/platform-tools/adb"
timeout 240 "$A" wait-for-device shell 'while [ "$(getprop sys.boot_completed)" != 1 ]; do sleep 2; done'
"$A" shell cmd connectivity airplane-mode enable
"$A" shell settings put secure immersive_mode_confirmations confirmed
[ "$PARTE" = icona ] || "$A" install "$APK"
# tocca il pulsante della pagina con quel nome; riprova finche' la pagina non ha pronto l'elenco dei pulsanti
tocca() {
  local B="" a b c d i
  for i in $(seq 12); do
    "$A" shell uiautomator dump /sdcard/u.xml >/dev/null || true
    "$A" shell cat /sdcard/u.xml >"$OUT/ui.xml" || true
    B=$(grep -oE "(text|content-desc)=\"$1\"[^>]*bounds=\"\[[0-9]+,[0-9]+\]\[[0-9]+,[0-9]+\]\"" "$OUT/ui.xml" | grep -oE '[0-9]+,[0-9]+\]\[[0-9]+,[0-9]+' | head -1 | tr ',][' '   ' || true)
    [ -z "$B" ] || break
    sleep 2
  done
  [ -n "$B" ] || { foto errore; echo "Pulsante non trovato: $1"; "$A" logcat -d >"$OUT/log.txt"; grep chromium "$OUT/log.txt" | tail -20; exit 1; }
  read -r a b c d <<<"$B"
  "$A" shell input tap $(((a+c)/2)) $(((b+d)/2)); sleep 3
}
controlla() { "$A" logcat -d >"$OUT/log.txt"; ! grep -E 'Process: it.album.principesse|chromium.*Uncaught' "$OUT/log.txt"; }
foto() { "$A" exec-out screencap -p >"$OUT/$1.png"; }
"$A" logcat -c
if [ "$PARTE" = icona ]; then
# elenco delle app con la versione gia' pubblicata, poi con quella nuova installata sopra
elenco() { "$A" shell input keyevent 3; sleep 4; "$A" shell input swipe $((W/2)) $((H*9/10)) $((W/2)) $((H/10)) 250; sleep 5; foto "$1"; "$A" shell uiautomator dump /sdcard/u.xml; "$A" shell cat /sdcard/u.xml >"$OUT/$1.xml"; grep -q 'text="Principesse"' "$OUT/$1.xml"; }
D=$("$A" shell dumpsys window displays | grep -oE 'cur=[0-9]+x[0-9]+' | head -1 | cut -d= -f2); W=${D%x*}; H=${D#*x}
"$A" install "$5"; sleep 5; elenco icona-vecchia || true
"$A" install -r "$APK"; sleep 5; elenco icona-nuova
"$A" shell am start -W -n it.album.principesse/.MainActivity; tocca "Vesti la principessa"; foto dopo-aggiornamento
controlla; exit
fi
"$A" shell am start -W -n it.album.principesse/.MainActivity
if [ "$PARTE" = giochi ]; then
D=$("$A" shell dumpsys window displays | grep -oE 'cur=[0-9]+x[0-9]+' | head -1 | cut -d= -f2); W=${D%x*}; H=${D#*x}
tocca "Vesti la principessa"; tocca "Principessa fata"; tocca "Abiti"; tocca "Abito arcobaleno"; foto 5-vesti; tocca "Ricomincia da capo"; foto 5-vesti-bianca
"$A" shell input keyevent 4; sleep 2
tocca "Memory"; tocca "Carta coperta"; foto 6-memory
"$A" shell input keyevent 4; sleep 2
tocca "Corri al castello"; foto 7-castello
# la principessa deve seguire il dito: una delle due strade parte sempre dalla sua casella
"$A" shell input swipe $((W*25/100)) $((H*30/100)) $((W*25/100)) $((H*53/100)) 1200; sleep 2; foto 7-castello-giu
"$A" shell input swipe $((W*25/100)) $((H*30/100)) $((W*42/100)) $((H*30/100)) 1200; sleep 2; foto 7-castello-destra
python3 - "$OUT" <<'E'
import sys
from PIL import Image,ImageChops
def capelli(n):
    m=Image.open(f'{sys.argv[1]}/{n}.png').convert('RGB'); w,h=m.size
    m=m.crop((int(w*.19),int(h*.1),int(w*.31),int(h*.3)))
    return sum(k for k,(r,g,b) in m.getcolors(1<<24) if abs(r-138)<12 and abs(g-82)<12 and abs(b-48)<12)
v=[capelli(n) for n in('7-castello','7-castello-giu','7-castello-destra')]; print('Capelli nella casella di partenza:',v)
assert v[0]>500 and min(v[1:])<v[0]/10
E
"$A" shell input keyevent 4; sleep 2; foto 8-ritorno
tocca "Colora"
controlla; exit
fi
tocca "Colora"; foto 1-aperta
read -r W H < <("$A" shell wm size | tail -1 | sed 's/.*: //;s/x/ /' | tr -d '\r')
R=$("$A" shell dumpsys window displays | grep -oE 'cur=[0-9]+x[0-9]+' | head -1 | cut -d= -f2); W=${R%x*}; H=${R#*x}
echo "Schermo $W x $H"
"$A" shell input swipe $((W*40/100)) $((H*45/100)) $((W*58/100)) $((H*50/100)) 600
sleep 3; "$A" exec-out screencap -p >"$OUT/2-colorata.png"
# conta i punti colorati di rosa sul foglio (esclusi i pulsanti ai lati)
rosa() { python3 - "$OUT/$1.png" <<'E'
import sys
from PIL import Image
m=Image.open(sys.argv[1]).convert('RGB'); w,h=m.size
m=m.crop((int(w*.17),int(h*.17),int(w*.79),int(h*.82)))
print(sum(n for n,(r,g,b) in m.getcolors(1<<24) if r>240 and 40<g<90 and 110<b<160))
E
}
FATTO=$(rosa 2-colorata); [ "$FATTO" -gt 500 ]
# chiude e riapre tre volte: il disegno deve esserci ancora
for n in 1 2 3; do
  "$A" shell am force-stop it.album.principesse
  "$A" shell am start -W -n it.album.principesse/.MainActivity
  tocca "Colora"; foto "3-riaperta-$n"
  LETTO=$(rosa "3-riaperta-$n"); echo "Riapertura $n: $LETTO punti su $FATTO"
  [ "$LETTO" -gt $((FATTO*9/10)) ]
done
# macchina fotografica
tocca "Salva il disegno"; foto 4-salvata
"$A" shell ls -l /sdcard/Pictures/Principesse | tee "$OUT/galleria.txt"
grep -q '\.png' "$OUT/galleria.txt"
controlla
