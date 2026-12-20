#!/bin/sh
# TrollStore12 jailbreak watcher. Launched by launchd as root through /bin/sh (an Apple-signed binary),
# so it can run even while the device is jailed. StartInterval makes it tick every 15 seconds.
#  - While jailed (rootfs read-only) it exits immediately.
#  - Once Amethyst re-activates the jailbreak (rootfs writable) and the jailbreak has settled for ~15s,
#    it reloads installd / mobile_installation_proxy and resprings once so all AppSync hooks are active again.
#  - It then keeps the root helper daemon /usr/libexec/trollstore12d alive.

PATH="/usr/bin:/bin:/usr/sbin:/sbin:/usr/local/bin:$PATH"
BASE="/var/mobile/Library/Caches/com.qwenwork.trollstore12"
MARK="$BASE/repaired_boot"
RW_SINCE="$BASE/rw_since"
PIDFILE="$BASE/trollstore12d.pid"
DAEMON="/usr/libexec/trollstore12d"
PROBE="/private/.ts12w_probe_$$"

# 1) Still jailed (root filesystem read-only): do nothing.
( : > "$PROBE" ) 2>/dev/null || exit 0
rm -f "$PROBE" >/dev/null 2>&1

mkdir -p "$BASE" >/dev/null 2>&1
chown mobile:mobile "$BASE" >/dev/null 2>&1
BOOT=$(sysctl -n kern.boottime 2>/dev/null | awk '{print $4}' | tr -d ',')

NEED_REPAIR=0
if [ -n "$BOOT" ]; then
  if [ ! -f "$MARK" ] || [ "$(cat "$MARK" 2>/dev/null)" != "$BOOT" ]; then NEED_REPAIR=1; fi
else
  if [ ! -f "$BASE/repaired" ]; then NEED_REPAIR=1; fi
fi

if [ "$NEED_REPAIR" = "1" ]; then
  NOW=$(date +%s 2>/dev/null)
  if [ -n "$NOW" ]; then
    SINCE=$(cat "$RW_SINCE" 2>/dev/null)
    if [ -z "$SINCE" ]; then
      # First time we see a writable rootfs in this boot: start the settle timer.
      echo "$NOW" > "$RW_SINCE" 2>/dev/null
      chown mobile:mobile "$RW_SINCE" >/dev/null 2>&1
      exit 0
    fi
    if [ $((NOW - SINCE)) -lt 12 ]; then
      exit 0
    fi
  fi

  # Jailbreak is active and settled: give Amethyst a few more seconds, then restore the whole environment.
  sleep 3
  killall -9 installd >/dev/null 2>&1
  sleep 1
  killall -9 mobile_installation_proxy >/dev/null 2>&1
  killall -9 backboardd >/dev/null 2>&1
  sleep 1
  killall -9 SpringBoard >/dev/null 2>&1
  if [ -n "$BOOT" ]; then
    echo "$BOOT" > "$MARK" 2>/dev/null
    chown mobile:mobile "$MARK" >/dev/null 2>&1
  else
    : > "$BASE/repaired" 2>/dev/null
  fi
  rm -f "$RW_SINCE" >/dev/null 2>&1
fi

# 2) Make sure the root helper daemon is running.
RUNNING=0
if [ -f "$PIDFILE" ]; then
  PID=$(cat "$PIDFILE" 2>/dev/null)
  if [ -n "$PID" ] && kill -0 "$PID" 2>/dev/null; then RUNNING=1; fi
fi
if [ "$RUNNING" = "0" ] && [ -x "$DAEMON" ]; then
  rm -f "$PIDFILE" >/dev/null 2>&1
  "$DAEMON" >/tmp/trollstore12d.log 2>&1 &
fi
exit 0
