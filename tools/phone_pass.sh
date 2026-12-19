#!/bin/bash
# One check of Vastra on the phone while it is unlocked: turns the test hooks on (opening the app once first when it
# has no data folder yet), waits until the app is in front, runs the steps file, then copies the hook log to ./shots
# and takes the hooks away again.
#
#   bash tools/phone_pass.sh tools/steps_basic.txt      (WAIT=600 to wait longer for the unlock; default 300 s)
#
# Steps, one a line:
#   diag <hook?args>             run a hook through a vastra:// link (brings the app to the front)
#   cmd <hook?args>              run a hook through the command file (no link: nothing on screen is disturbed)
#   snap <name> [wait]           picture of the app, to ./shots/<name>.png
#   sleep <s> | log <n> | # comment
#   waitfor <s> <regex>          wait until a log line since the last diag/cmd step matches; else stop the pass
#   until <s> <hook> <regex>     run the hook (command file) every 12 s until a new log line matches; else stop
# A stopped pass runs no further steps (so nothing paid starts after a missed condition), then cleans up as usual.
set -u
set -f   # the regexes in steps are not file names
cd "$(dirname "$0")/.."
P=tools/phone.sh
STEPS="${1:?steps file}"
SSH="ssh -o BatchMode=yes -o ConnectTimeout=12 -o ServerAliveInterval=15 -n ${VASTRA_PHONE:-iphone-root}"
mkdir -p shots
echo "waiting for the phone to be unlocked (leave it on the Home Screen)…"
end=$((SECONDS + ${WAIT:-300}))
# 1. A data folder with the marker in it (the app looks for it when it starts).
until bash $P enable </dev/null >/dev/null 2>&1; do
    [ $SECONDS -lt $end ] || { echo "gave up: the app never opened (is the phone unlocked?)"; exit 1; }
    bash $P launch </dev/null >/dev/null 2>&1
    sleep 4
done
export VASTRA_CONTAINER="$(bash $P container </dev/null)"
LOGF="$VASTRA_CONTAINER/Library/Caches/vs-diag.log"
CMDF="$VASTRA_CONTAINER/Library/Caches/vs-diag-cmd"
loglines() { $SSH "cat '$LOGF' 2>/dev/null | wc -l" | tr -dc 0-9; }
newlines() { $SSH "tail -n +$(( $1 + 1 )) '$LOGF' 2>/dev/null"; }
sendcmd() { $SSH "echo '$1' >> '$CMDF'; chown mobile:mobile '$CMDF'"; }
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
stopped=""; mark=0
while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
        ''|'#'*) [ -n "$line" ] && echo "$line"; continue ;;
        sleep\ *) sleep "${line#sleep }" ;;
        snap\ *) bash $P $line </dev/null ;;
        log\ *) bash $P $line </dev/null ;;
        diag\ *) echo "> $line"; mark=$(loglines); bash $P diag "${line#diag }" </dev/null >/dev/null; sleep 1 ;;
        cmd\ *) echo "> $line"; mark=$(loglines); sendcmd "${line#cmd }"; sleep 1 ;;
        waitfor\ *)
            set -- ${line#waitfor }; secs=$1; shift; want="$*"
            echo "> waiting up to ${secs}s for: $want"
            start=${mark:-0}; stop=$((SECONDS + secs)); got=""
            while [ $SECONDS -lt $stop ]; do
                got=$(newlines "$start" | grep -E "$want" | head -1)
                [ -n "$got" ] && break
                sleep 5
            done
            [ -n "$got" ] || { stopped="$line"; break; }
            echo "  $got" | cut -c1-220
            ;;
        until\ *)
            set -- ${line#until }; secs=$1; hook=$2; shift 2; want="$*"
            echo "> $hook every 12 s, up to ${secs}s, until: $want"
            start=$(loglines); stop=$((SECONDS + secs)); got=""
            while [ $SECONDS -lt $stop ]; do
                sendcmd "$hook"; sleep 4
                got=$(newlines "$start" | grep -E "$want" | head -1)
                [ -n "$got" ] && break
                sleep 8
            done
            [ -n "$got" ] || { stopped="$line"; break; }
            echo "  $got" | cut -c1-220
            ;;
        *) echo "unknown step: $line" ;;
    esac
done < "$STEPS"
[ -n "$stopped" ] && echo "STOPPED (condition not met in time): $stopped"
# 3. The whole log kept here, then the hooks and their files taken off the phone (the demo data was never saved).
bash $P log 400 </dev/null > shots/phone-log.txt
bash $P quit </dev/null >/dev/null 2>&1
bash $P disable </dev/null >/dev/null 2>&1
echo "log: shots/phone-log.txt ($(wc -l < shots/phone-log.txt) lines); hooks removed"
