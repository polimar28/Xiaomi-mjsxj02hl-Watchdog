# Testing and limitations

## Hardware-tested behavior

One Xiaomi MJSXJ02HL running Kasitoru custom firmware 1.8.0 was used for development.

Earlier watchdog revisions successfully restored live video, audio and motion recording in CamBantay. Controlled application termination, web-interface reboot, physical power interruption and wireless reconnection were exercised during development. These tests were not a multi-device compatibility certification.

Version 2.1 R1 was installed without rebooting the camera or replacing its running application on December 27, 2026 (camera clock). Its dry run completed six healthy samples. Two controlled application termination tests restored the listening port within approximately 30–31 seconds without rebooting. The first test recovered to a supervised process; the second captured an application exit report before recovering. The reboot counter remained zero in both tests. A subsequent web-interface restart with audio enabled was reported successful, and the owner subsequently reported normal operation.

The tested source has the following POSIX checksum and size:

```text
1173165069 12472 camera-watchdog.sh
```

## Known limitations

- This is a recovery mechanism, not a firmware-level correction of the original application's crash. Repeated multimedia buffer cleanup messages and an exit status of 139 during a controlled termination do not establish the underlying cause.
- A listening streaming port and advancing encoder counters are health indicators, not a full end-to-end playback test. Verify actual video and audio from a client.
- Both video encoders are expected to advance. Different encoder configurations may cause false recovery decisions.
- The original firmware launches its application before the watchdog starts. The first application launched by the firmware is not supervised for exit capture by this version.
- The recovery policy can retry after a cooldown. The two-reboot budget is not a lifetime or absolute reboot cap. A persistently failing camera can experience repeated outages and reboots.
- Detailed temporary logs are lost at reboot, and newer reports can overwrite older reports. Logs may include sensitive information.
- The installation procedure in this repository is newly packaged. The watchdog source is byte-for-byte identical to the hardware-tested version; the new installation instructions have not been exercised as a fresh installation on a separate camera.
- No guarantee is made for other models or firmware versions. Continuous outage-free operation has not been established.

## Log collection

Run these read-only commands on the camera after any unexpected outage:

```sh
date
uptime
pidof mjsxj02hl
cat /configs/camera-watchdog.count
tail -n 20 /configs/camera-watchdog.log
cat /configs/camera-watchdog-app-exit.log
tail -n 10 /tmp/camera-watchdog-memory.log
free
netstat -lntp 2>/dev/null | grep ':554 '
```

The exit report and trend file may not yet exist; this is normal before a supervised exit or before enough samples have accumulated. Review all output before sharing it publicly.
