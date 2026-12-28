# Installation and removal

## Before starting

This guide is for a **fresh installation** on the compatible Kasitoru 1.8.0 firmware, not an upgrade of an existing watchdog. A working installation of version 2.1 R1 does not need to be replaced.

Use an authorized root shell over a trusted local network. Telnet and ordinary File Transfer Protocol (FTP) are unencrypted: do not expose them to the internet. Disconnect other remote users if necessary and arrange a maintenance window. Keep a way to regain physical access to the camera.

Inspect the firmware and startup file before changing them:

```sh
cat /backk/share/.version
ls -l /backk/bin/mjsxj02hl /configs/run.sh /proc/umap/venc
cat /configs/run.sh
df -k /configs /tmp
ps
```

Confirm that the model and version match the supported firmware, the startup script is a regular writable file, neither an existing watchdog nor another application recovery service is configured, and both streams are working. If the startup file has an early exit or other custom behavior, do not use the automatic append procedure below. Review it first. Keep an independent copy of the original startup file off the camera.

## 1. Stage and test

Transfer `camera-watchdog.sh` to `/tmp/camera-watchdog-v2.1-r1.sh` using your existing trusted local transfer method, or open `stage-watchdog.txt` and paste its complete contents into the camera's root shell. The staging file only creates the temporary watchdog script.

Verify the source before executing it:

```sh
cksum /tmp/camera-watchdog-v2.1-r1.sh
/bin/sh -n /tmp/camera-watchdog-v2.1-r1.sh
```

Expected checksum and byte count: **1173165069 12472**. The syntax check should report no errors.

Run the read-only dry-run mode:

```sh
/bin/sh /tmp/camera-watchdog-v2.1-r1.sh test
```

Wait for all six samples. The application should be running, the two encoder counters should advance, the streaming port should be listening and all failure counters should stay at zero. The dry run does not restart the camera. Do not install if the dry run indicates a fault.

## 2. Install on a clean configuration

The following block refuses an existing installation, mismatched source, insufficient free configuration space, a nonregular startup file or incompatible prerequisites. It saves the pre-install startup file and an exact copy of the installed startup file for rollback. It does not start a second watchdog or reboot the camera.

Proceed only after manually confirming the preflight and dry-run checks above.

```sh
(
    set -eu
    umask 077
    cd /configs
    src=/tmp/camera-watchdog-v2.1-r1.sh
    [ "$(id -u)" = 0 ]
    [ "$(cksum "$src" | awk '{print $1,$2}')" = "1173165069 12472" ]
    /bin/sh -n "$src"
    [ -x /backk/bin/mjsxj02hl ]
    [ -r /proc/umap/venc ]
    for cmd in awk cat cp date dmesg grep kill mkfifo mktemp mv netstat pidof readlink setsid sleep sync tail wc; do
        command -v "$cmd" >/dev/null
    done
    [ -f run.sh ] && [ ! -L run.sh ]
    for f in camera-watchdog.sh camera-watchdog.count camera-watchdog.log camera-watchdog.log.old camera-watchdog-app-exit.log run.sh.watchdog-before run.sh.watchdog-installed run.sh.watchdog-next camera-watchdog.sh.installing; do
        if [ -e "$f" ] || [ -L "$f" ]; then
            echo "Existing file: $f. Stop and review before proceeding."
            exit 1
        fi
    done
    [ ! -d /tmp/camera-watchdog.lock ]
    [ ! -d /tmp/camera-watchdog-app.lock ]
    if grep -Eq 'camera-watchdog[.]sh|^[[:space:]]*[^#[:space:]].*watchdog[.]sh' run.sh; then
        echo 'Existing watchdog reference found; review startup manually.'
        exit 1
    fi
    space=$(df -k /configs | awk 'NR==2 {print $4}')
    [ "$space" -ge 64 ]
    cp -p run.sh run.sh.watchdog-before
    cp -p run.sh run.sh.watchdog-next
    cat >> run.sh.watchdog-next <<'STARTUP'

# Xiaomi MJSXJ02HL Enhanced Watchdog
(umask 077; exec /bin/sh /configs/camera-watchdog.sh run) </dev/null >/dev/null 2>&1 &
STARTUP
    /bin/sh -n run.sh.watchdog-next
    cp -p run.sh.watchdog-next run.sh.watchdog-installed
    cp "$src" camera-watchdog.sh.installing
    chmod 700 camera-watchdog.sh.installing
    /bin/sh -n camera-watchdog.sh.installing
    mv camera-watchdog.sh.installing camera-watchdog.sh
    mv run.sh.watchdog-next run.sh
    sync
    echo 'Watchdog files installed. Review startup before rebooting.'
)
```

If anything fails, do not rerun the block blindly. Inspect the partial files and check that the original startup file is still intact. Restore the backup if necessary.

## 3. Activate and verify

Inspect the installed startup script and checksum:

```sh
cat /configs/run.sh
cksum /configs/camera-watchdog.sh
/bin/sh -n /configs/run.sh
```

When ready, reboot once using the camera web interface. A reboot temporarily interrupts viewing and recording. Give the camera several minutes to establish its wireless connection and start the watchdog.

```sh
uptime
ps | grep '[c]amera-watchdog.sh'
pidof mjsxj02hl
netstat -lntp 2>/dev/null | grep ':554 '
tail -n 10 /configs/camera-watchdog.log
```

Confirm one watchdog run process, a live stream and normal audio using your usual video client. A separate supervised application process can appear after recovery. The watchdog waits approximately two minutes after startup before making recovery decisions.

## 4. Roll back or remove

Return to the original startup configuration. Keep copies of any diagnostic files you wish to preserve on your own secure computer.

If the installed startup file was modified after installation, stop and compare the files manually; do not overwrite those later changes. The rollback below only restores a backup if the current startup file equals the saved installed version.

```sh
(
    set -eu
    cd /configs
    [ -f run.sh.watchdog-before ]
    [ -f run.sh.watchdog-installed ]
    cmp run.sh run.sh.watchdog-installed
    cp -p run.sh.watchdog-before run.sh.watchdog-restore
    /bin/sh -n run.sh.watchdog-restore
    mv -f run.sh.watchdog-restore run.sh
    sync
    echo 'Original startup restored. Reboot once to stop the watchdog.'
)
```

Reboot through the web interface. After confirming normal streaming and that `ps | grep '[c]amera-watchdog.sh'` returns no running watchdog, the system will be using its original startup behavior. The remaining watchdog files are inactive and can be retained for reference; do not delete backups until you have confirmed normal operation.

If the startup comparison fails, preserve the latest startup changes and remove only the added watchdog launch lines after reviewing the difference. For existing test installations without these particular backup names, use the actual backup created during that installation instead.

No firmware image or camera application binary needs to be replaced during installation or removal.
