#!/bin/bash
# Inspect only the local app, relevant power events, and HID service metadata.
set -euo pipefail
export LC_ALL=C
echo "== MouseSleepGuard (UTC) =="
log="$HOME/Library/Logs/MouseSleepGuard.log"
if [[ -f "$log" ]]; then tail -n 18 "$log"; else echo "No app log yet."; fi
echo "== Sleep / display (Mac local time) =="
pmset -g log | awk '
    $4 == "Sleep" || ($4 == "Wake" && ($5 == "Wake" || $5 == "DarkWake")) ||
    $4 == "DarkWake" || ($4 == "Notification" && /Display is turned/) ||
    ($4 == "Assertions" && /TurnedOn UserIsActive.*queue.tickle/) {
        gsub(/[ \t]+/, " "); print substr($0,1,215)
    }' | tail -n 14
echo "== Current Bolt / EVO80 event services =="
hidutil list | awk '
    /^Devices:/ { services=0 }
    /^Services:/ { services=1 }
    services && ($1=="0x46d" && $2=="0xc548" || $1=="0x36b0" && $2=="0x3002") &&
        $4==1 && ($5==2 || $5==6) {
        print $6, ($1=="0x46d" ? "Logi Bolt" : "EVO80"), ($5==2 ? "mouse" : "keyboard")
    }'
echo "== Recent display wake events (Mac local time) =="
hidutil dump | awk '
    /<key>DisplayWakeLog<\/key>/ {active=1; next}
    active && /<\/array>/ {active=0}
    active && /<key>EventType<\/key>/ {getline; gsub(/[^0-9]/,""); event=$0}
    active && /<key>ServiceID<\/key>/ {getline; gsub(/[^0-9]/,""); service=$0}
    active && /<key>Time<\/key>/ {getline; gsub(/<[^>]*>|^\t+/,""); time=$0}
    active && /<\/dict>/ {
        if (service && time) printf "%s  service=0x%llx  event=%s\n",time,service,event
        service=event=time=""
    }' | tail -n 8
