# Xiaomi MJSXJ02HL Enhanced Watchdog

**Version:** 2.1 R1  
**Maintainer:** Polimar G. Balatbat

A shell-based recovery service for the Xiaomi MJSXJ02HL 1080p camera running Kasitoru custom firmware 1.8.0. It is designed to restore the camera application and Real-Time Streaming Protocol (RTSP) service after an application failure.

The watchdog runs locally on the camera. It does not replace the firmware, modify the camera application binary, or require a cloud service.

## What it does

- Checks the camera application, available memory, both video encoder sequence counters and the Real-Time Streaming Protocol (RTSP) listening port.
- Attempts to restart the camera application before falling back to a full device reboot, except under critical memory pressure.
- Uses a persisted reboot counter, recovery cooldown and a healthy-period reset to limit repeated recovery attempts.
- Distinguishes the primary camera process from transient web snapshot processes.
- Records memory trends and bounded recovery diagnostics. For watchdog-supervised application launches, it also captures the exit status and recent application output.

The camera's existing streaming settings, including audio, are unchanged.

## Compatibility

Tested on one Xiaomi MJSXJ02HL camera using Kasitoru custom firmware 1.8.0 with its local configuration partition, shell utilities and HiSilicon video encoder interfaces.

Do not use this on stock firmware, another camera model, or an unverified firmware version. Installation requires authorized root shell access and a maintenance window. Automatic recovery can interrupt recording or live viewing.

## Installation

Read [INSTALL.md](INSTALL.md) completely before making changes. The installation process is:

1. Confirm the camera model, firmware version, root access, free configuration storage, and a working stream.
2. Copy [camera-watchdog.sh](camera-watchdog.sh) to `/tmp/camera-watchdog-v2.1-r1.sh` on the camera, or use [stage-watchdog.txt](stage-watchdog.txt) to create it from a PuTTY shell.
3. Verify the checksum and shell syntax:

   ```sh
   cksum /tmp/camera-watchdog-v2.1-r1.sh
   /bin/sh -n /tmp/camera-watchdog-v2.1-r1.sh
   ```

   The expected result is `1173165069 12472`.

4. Run the six-sample dry run and confirm that the application, encoder counters, memory checks, and RTSP port are healthy.
5. Install the script and append its launcher to `/configs/run.sh` using the procedure in [INSTALL.md](INSTALL.md).
6. Reboot once, then verify the watchdog process, camera process, RTSP port, live video, audio, and recording.

The installation guide includes safety checks, backups, rollback instructions, and removal steps. If version 2.1 R1 is already installed and working, do not reinstall it.

## Tested behavior

See [TESTING.md](TESTING.md) for the hardware test record and limitations. Application restart and diagnostic capture were tested on real hardware. This project provides recovery; it does not claim to permanently repair every possible failure in the original camera application.

## Ownership and credits

This watchdog enhancement is maintained by Polimar G. Balatbat.

The underlying custom firmware is by Kasito (Kasitoru): https://kasito.ru. Xiaomi and the firmware developer are not affiliated with or endorsing this project. Their firmware images, libraries and application binaries are not distributed here.

## License

This project is licensed under the MIT License. See [LICENSE](LICENSE).

## Reporting an issue

Include the camera model, firmware version, watchdog version, symptoms, recovery time and relevant diagnostic lines. Remove credentials, private addresses, hardware identifiers and other personal information before posting logs.
