#!/bin/bash
# One check of Vastra on the phone while it is unlocked (it locks itself again within a minute, so everything runs
# in one go): turns the test hooks on (opening the app once first when it has no data folder yet), waits until the
# app is in front, runs the steps file, then copies the hook log to ./shots and takes the hooks away again.
# Steps file lines: `diag <hook>`, `snap <name> [wait]`, `sleep <s>`, `log <n>`, `# comment`.
#
#   bash tools/phone_pass.sh tools/steps_basic.txt
set -u
cd "$(dirname "$0")/.."
P=tools/phone.sh
STEPS="${1:?steps file}"
mkdir -p shots
echo "waiting for the phone to be unlocked (leave it on the Home Screen)…"
end=$((SECONDS + ${WAIT:-300}))
# 1. A data folder with the marker in it (the app looks for it when it starts).
until bash $P enable </dev/null >/dev/null 2>&1; do
    [ $SECONDS -lt $end ] || { echo "gave up: the app never opened (is the phone unlocked?)"; exit 1; }
    bash $P launch </dev/null >/dev/null 2>&1
    sleep 4
done
bash $P quit </dev/null >/dev/null 2>&1
sleep 1
# 2. The app in front, hooks on.
while :; do
    [ $SECONDS -lt $end ] || { echo "gave up: the app never came to the front"; bash $P disable </dev/null >/dev/null 2>&1; exit 1; }
    bash $P launch </dev/null >/dev/null 2>&1
    sleep 3
    bash $P diag "snapshot?name=probe" </dev/null >/dev/null 2>&1
    sleep 2
    if bash $P log 3 </dev/null | grep -q "snapshot vs-snap-probe"; then echo "app in front"; break; fi
done
while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
        ''|'#'*) [ -n "$line" ] && echo "$line"; continue ;;
        sleep\ *) sleep "${line#sleep }" ;;
        snap\ *) bash $P $line </dev/null ;;
        log\ *) bash $P $line </dev/null ;;
        diag\ *) echo "> $line"; bash $P diag "${line#diag }" </dev/null >/dev/null; sleep 1 ;;
        *) echo "unknown step: $line" ;;
    esac
done < "$STEPS"
# 3. The whole log kept here, then the hooks and their files taken off the phone (the demo data was never saved).
bash $P log 400 </dev/null > shots/phone-log.txt
bash $P quit </dev/null >/dev/null 2>&1
bash $P disable </dev/null >/dev/null 2>&1
echo "log: shots/phone-log.txt ($(wc -l < shots/phone-log.txt) lines); hooks removed"
