#!/bin/sh
# TrollStore12 auto-repair helper.
# Launched by launchd at boot and every 30 seconds (StartInterval).
# While the device is jailed the root filesystem is read-only, so the probe fails and the script does nothing.
# Once Amethyst re-activates the jailbreak (rootfs remounted read-write), it reloads installd exactly once per boot
# so AppSyncUnified-installd.dylib is injected again and IPA installation keeps working without user action.

PATH="/usr/bin:/bin:/usr/sbin:/sbin:/usr/local/bin:$PATH"
MARK_DIR="/var/mobile/Library/Caches/com.qwenwork.trollstore12"
MARK="$MARK_DIR/repaired_boot"
FALLBACK_MARK="/tmp/.ts12_repaired"
PROBE="/private/.ts12_probe_$$"

# Not jailbroken yet (rootfs read-only): wait for the next tick.
( : > "$PROBE" ) 2>/dev/null || exit 0
rm -f "$PROBE" >/dev/null 2>&1

BOOT=$(sysctl -n kern.boottime 2>/dev/null | awk '{print $4}' | tr -d ',')
if [ -n "$BOOT" ]; then
  if [ -f "$MARK" ] && [ "$(cat "$MARK" 2>/dev/null)" = "$BOOT" ]; then
    exit 0
  fi
else
  if [ -f "$FALLBACK_MARK" ]; then
    exit 0
  fi
fi

# Give Amethyst a few seconds to finish its own post-jailbreak steps, then reload the install daemon.
sleep 4
killall -9 installd >/dev/null 2>&1
sleep 1
killall -9 mobile_installation_proxy >/dev/null 2>&1

if [ -n "$BOOT" ]; then
  mkdir -p "$MARK_DIR" >/dev/null 2>&1
  echo "$BOOT" > "$MARK" 2>/dev/null
  chown -R mobile:mobile "$MARK_DIR" >/dev/null 2>&1
  chmod 755 "$MARK_DIR" >/dev/null 2>&1
  chmod 644 "$MARK" >/dev/null 2>&1
else
  : > "$FALLBACK_MARK" 2>/dev/null
fi
exit 0
