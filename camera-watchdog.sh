#!/bin/sh
# Enhanced Camera Watchdog V2.1 R1 - diagnostic candidate (snapshot-aware)
# Project maintainer: Polimar G. Balatbat
mode="${1:-test}"
state=/configs/camera-watchdog.count
log=/configs/camera-watchdog.log
lock=/tmp/camera-watchdog.lock
trend=/tmp/camera-watchdog-memory.log
app=/backk/bin/mjsxj02hl
proc_root=/proc
supervisor_lock=/tmp/camera-watchdog-app.lock
app_output=/tmp/camera-watchdog-app-last.log
exit_report=/configs/camera-watchdog-app-exit.log
attempts=0
cooldown=0
sample=0
i=0

isnum() { case "$1" in ''|*[!0-9]*) return 1;; *) return 0;; esac; }
now_up() { awk '{sub(/\..*/,"",$1); print $1}' /proc/uptime; }
read_count() { if [ -f "$state" ]; then cat "$state"; else echo 0; fi; }
save_count() { printf '%s\n' "$1" > "$state.new" && mv -f "$state.new" "$state" && sync; }
log_event() {
    line="$(date '+%Y-%m-%d %H:%M:%S') | up=$(now_up)s | $*"
    size=0
    if [ -f "$log" ]; then size=$(wc -c < "$log") || return 1; fi
    if [ "$((size + ${#line} + 1))" -gt 4096 ]; then mv -f "$log" "$log.old" || return 1; fi
    printf '%s\n' "$line" >> "$log"
}
# Linux start ticks distinguish an original process from a reused PID.
proc_start() {
    awk '{sub(/^.*\) /,""); print $20; exit}' "$proc_root/$1/stat" 2>/dev/null
}
proc_parent() {
    awk '$1=="PPid:" {print $2; exit}' "$proc_root/$1/status" 2>/dev/null
}
main_pid() {
    p_check=$1
    [ "$(readlink "$proc_root/$p_check/exe" 2>/dev/null)" = "$app" ] || return 1
    grep -q '^State:[[:space:]]*Z' "$proc_root/$p_check/status" 2>/dev/null && return 1
    parent_check=$(proc_parent "$p_check")
    # Original firmware and earlier watchdog launches are adopted by init.
    [ "$parent_check" = 1 ] && return 0
    # V2.1 launches a supervised child. Require private identity records,
    # matching actual parent, and matching start ticks for both processes.
    [ -f "$supervisor_lock/owner" ] && [ -f "$supervisor_lock/child" ] || return 1
    read owner_check owner_ticks < "$supervisor_lock/owner" || return 1
    read child_check child_ticks < "$supervisor_lock/child" || return 1
    isnum "$owner_check" && isnum "$owner_ticks" && isnum "$child_check" && isnum "$child_ticks" || return 1
    [ "$parent_check" = "$owner_check" ] && [ "$p_check" = "$child_check" ] || return 1
    [ "$(proc_start "$owner_check")" = "$owner_ticks" ] &&
    [ "$(proc_start "$child_check")" = "$child_ticks" ]
}
verified_pids() {
    for p in $(pidof mjsxj02hl 2>/dev/null); do
        main_pid "$p" && echo "$p"
    done
}
# The observed get_image.cgi helper uses the same executable. Ignore it
# for health and duplicate checks; never terminate it. Unknown instances
# still block a launch conservatively.
launch_clear() {
    for p_launch in $(pidof mjsxj02hl 2>/dev/null); do
        [ -d "$proc_root/$p_launch" ] || continue
        main_pid "$p_launch" && return 1
        exe_launch=$(readlink "$proc_root/$p_launch/exe" 2>/dev/null)
        [ -d "$proc_root/$p_launch" ] || continue
        [ "$exe_launch" = "$app" ] || return 1
        parent_launch=$(proc_parent "$p_launch")
        comm_launch=$(cat "$proc_root/$parent_launch/comm" 2>/dev/null)
        [ -d "$proc_root/$p_launch" ] || continue
        [ "$comm_launch" = get_image.cgi ] || return 1
    done
    return 0
}
reset_checks() {
    low=0; missing=0; frozen0=0; frozen1=0; encmissing=0; rtspfail=0
    healthy=0; prev0=''; prev1=''
}
record_trend() {
    sample=$((sample+1))
    [ "$sample" -ge 6 ] || return 0
    sample=0
    rss=-
    case "$pid" in ''|*[!0-9]*) ;; *) rss=$(awk '$1=="VmRSS:" {print $2;exit}' /proc/$pid/status 2>/dev/null);; esac
    printf '%s up=%s available=%s rss=%s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$(now_up)" "$mem" "${rss:--}" >> "$trend"
    if [ "$(wc -c < "$trend")" -gt 4096 ]; then
        tail -n 30 "$trend" > "$trend.new" && mv -f "$trend.new" "$trend"
    fi
}
collect_evidence() {
    # Keep the newest recovery evidence only; no continuous flash writes.
    {
        printf '%s up=%s reason=%s available=%s pid=%s enc=%s/%s rtsp=%s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$(now_up)" "$reason" "$mem" "$pid" "$seq0" "$seq1" "$rtsp"
        cat /proc/meminfo
        dmesg | tail -n 30
    } | awk 'NR<=80 {print substr($0,1,180)}' > /tmp/camera-watchdog-last-failure.log
    # Persist only a short kernel-error hint across a reboot.
    hint=$(dmesg | grep -iE 'out of memory|oom|killed process|segfault|MMB LEAK' | tail -n 1 | awk '{print substr($0,1,160)}')
    log_event "Failure: $reason; available=$mem; kernel_hint=${hint:-none}"
}
# Only one diagnostic launcher may run at a time. The last 4 KiB of
# stdout/stderr are collected on exit; older output is discarded by tail.
supervise_app() {
    umask 077
    mkdir "$supervisor_lock" 2>/dev/null || return 1
    work=''
    reader=''
    trap '[ -z "$reader" ] || kill -TERM "$reader" 2>/dev/null; [ -z "$work" ] || rm -rf "$work"; rm -f "$supervisor_lock/owner" "$supervisor_lock/child"; rmdir "$supervisor_lock" 2>/dev/null' 0
    trap 'exit 1' 1 2 15
    launch_clear || return 1
    owner_start=$(proc_start "$$")
    isnum "$owner_start" || return 1
    printf '%s %s\n' "$$" "$owner_start" > "$supervisor_lock/owner" || return 1
    work=$(mktemp -d /tmp/camera-watchdog-app.XXXXXX) || return 1
    mkfifo "$work/output" || return 1
    tail -c 4096 < "$work/output" > "$work/last" &
    reader=$!
    cd / || return 1
    export LD_LIBRARY_PATH=/lib:/thirdlib:/usr/app/lib:/backk/lib
    export PATH=/bin:/sbin:/usr/bin:/usr/sbin:/usr/app/bin:/backk/bin
    started=$(now_up)
    "$app" </dev/null > "$work/output" 2>&1 &
    child=$!
    child_start=$(proc_start "$child")
    if isnum "$child_start"; then
        printf '%s %s\n' "$child" "$child_start" > "$supervisor_lock/child"
    fi
    wait "$child"
    result=$?
    ended=$(now_up)
    # Descendants could inherit the pipe: don't wait indefinitely.
    n=0
    complete=yes
    while kill -0 "$reader" 2>/dev/null; do
        [ "$n" -lt 5 ] || { complete=no; kill -TERM "$reader" 2>/dev/null; break; }
        sleep 1
        n=$((n+1))
    done
    wait "$reader" 2>/dev/null
    reader=''
    if [ -f "$work/last" ]; then
        mv -f "$work/last" "$app_output" || return 1
    fi
    # One small, private crash report survives reboot; no continuous flash logging.
    # Application output may contain private data; redact before sharing it.
    {
        printf '%s | app_pid=%s exit_status=%s runtime_s=%s capture_complete=%s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$child" "$result" "$((ended-started))" "$complete"
        printf '%s\n' '--- last up to 1024 bytes of application output ---'
        tail -c 1024 "$app_output" 2>/dev/null
        printf '\n'
    } > "$exit_report.new" && mv -f "$exit_report.new" "$exit_report" && sync
    return "$result"
}
restart_app() {
    old=$(verified_pids)
    case "$old" in
        '') ;;
        *[!0-9]*) log_event 'Application restart refused: ambiguous process identity'; return 1;;
        *)
            # Recheck identity immediately before sending a graceful termination.
            [ "$(verified_pids)" = "$old" ] || return 1
            kill -TERM "$old" 2>/dev/null || return 1
            sleep 5
            ;;
    esac
    if ! launch_clear; then
        log_event 'Application restart deferred: a main or unidentified camera process exists'
        return 1
    fi
    if [ -d "$supervisor_lock" ]; then
        log_event 'Application restart deferred: previous diagnostic launcher still active'
        return 1
    fi
    setsid /bin/sh "$0" supervise </dev/null >/dev/null 2>&1 &
    return 0
}
begin_cooldown() {
    cooldown=$(( $(now_up) + 900 ))
    log_event "Recovery cooldown 900s: $*"
    reset_checks
}
recover() {
    if [ "$mode" = test ]; then printf 'DRY RUN: Recovery required: %s\n' "$reason"; return; fi
    up=$(now_up)
    if [ "$cooldown" -gt 0 ]; then
        [ "$up" -ge "$cooldown" ] || return
        count=$(read_count) || count=invalid
        if [ "$count" = 2 ]; then
            if ! save_count 0; then begin_cooldown 'cannot reset reboot budget'; return; fi
        fi
        cooldown=0; attempts=0
        log_event 'Cooldown elapsed; recovery retry enabled'
    fi
    collect_evidence
    # Under critical memory pressure avoid allocating a second application.
    if isnum "$mem" && [ "$mem" -ge 5120 ] && [ "$attempts" -lt 2 ]; then
        attempts=$((attempts+1))
        log_event "Application recovery attempt $attempts: $reason"
        if restart_app; then log_event 'Application launch requested; verifying after grace period'; fi
        sleep 60
        reset_checks
        return
    fi
    count=$(read_count) || count=invalid
    case "$count" in
        0|1)
            count=$((count+1))
            if save_count "$count"; then
                log_event "Automatic reboot $count: $reason; available=$mem"
                sync
                /sbin/reboot
                sleep 60
                begin_cooldown 'reboot did not complete'
            else
                begin_cooldown 'state write failed; reboot refused'
            fi
            ;;
        2) begin_cooldown 'reboot limit reached';;
        *) begin_cooldown 'invalid reboot counter; reboot refused';;
    esac
}

umask 077
reset_checks
case "$mode" in
    run)
        mkdir "$lock" 2>/dev/null || exit 1
        trap 'rmdir "$lock" 2>/dev/null' 0
        trap 'exit 0' 1 2 15
        log_event 'Watchdog V2.1 R1 started'
        sleep 120
        ;;
    supervise) supervise_app; exit $?;;
    test) echo 'Enhanced Watchdog V2.1 R1 - DRY RUN';;
    *) exit 1;;
esac

while true; do
    mem=$(awk '$1=="MemAvailable:" {print $2;exit}' /proc/meminfo)
    pid=$(verified_pids)
    frames=$(awk '/VENC CHN ATTR 1/{s=1;next} /VENC CHN ATTR 2/{s=0} s && $1=="0"{a=$6} s && $1=="1"{b=$6} END{printf "%s %s\n",(a==""?"-":a),(b==""?"-":b)}' /proc/umap/venc 2>/dev/null)
    set -- $frames
    seq0="${1:--}"; seq1="${2:--}"
    good=1
    if isnum "$mem"; then
        if [ "$mem" -lt 5120 ]; then low=$((low+1)); good=0; else low=0; fi
    else low=0; good=0; fi
    if [ -z "$pid" ]; then missing=$((missing+1)); good=0; else missing=0; fi
    if isnum "$seq0" && isnum "$seq1"; then encmissing=0; else encmissing=$((encmissing+1)); good=0; fi
    if isnum "$seq0" && isnum "$prev0"; then
        if [ "$seq0" = "$prev0" ]; then frozen0=$((frozen0+1)); good=0; else frozen0=0; fi
    else frozen0=0; good=0; fi
    if isnum "$seq1" && isnum "$prev1"; then
        if [ "$seq1" = "$prev1" ]; then frozen1=$((frozen1+1)); good=0; else frozen1=0; fi
    else frozen1=0; good=0; fi
    if netstat -lnt 2>/dev/null | grep -q ':554 '; then rtspfail=0; rtsp=LISTENING
    else rtspfail=$((rtspfail+1)); rtsp=OFFLINE; good=0; fi

    reason=''
    if [ "$low" -ge 3 ]; then reason='Critical memory'
    elif [ "$missing" -ge 3 ]; then reason='Camera application stopped'
    elif [ "$encmissing" -ge 3 ]; then reason='Encoder data missing'
    elif [ "$frozen0" -ge 3 ]; then reason='Main encoder frozen'
    elif [ "$frozen1" -ge 3 ]; then reason='Secondary encoder frozen'
    elif [ "$rtspfail" -ge 3 ]; then reason='RTSP port offline'; fi

    if [ "$good" = 1 ]; then healthy=$((healthy+1)); else healthy=0; fi
    if [ "$mode" = run ]; then
        record_trend
        if [ "$healthy" -eq 60 ]; then
            count=$(read_count) || count=invalid
            case "$count" in
                1|2) if save_count 0; then cooldown=0; attempts=0; log_event 'Healthy for 10 minutes; recovery counter reset'; fi;;
                0) if [ "$attempts" -gt 0 ] || [ "$cooldown" -gt 0 ]; then log_event 'Healthy for 10 minutes; application recovery budget reset'; fi; cooldown=0; attempts=0;;
                *) log_event 'Healthy but reboot counter invalid; reboot remains disabled'; attempts=0; cooldown=0;;
            esac
        fi
    else
        date
        printf 'RAM: %s KB\nCamera PID: %s\nMain encoder: %s\nSub encoder: %s\nRTSP: %s\n' "$mem" "${pid:-NOT RUNNING}" "$seq0" "$seq1" "$rtsp"
        printf 'Failures: RAM=%s APP=%s ENC0=%s ENC1=%s ENCDATA=%s RTSP=%s\n' "$low" "$missing" "$frozen0" "$frozen1" "$encmissing" "$rtspfail"
        if [ -z "$reason" ]; then echo 'STATUS: No recovery required.'; fi
    fi
    prev0="$seq0"; prev1="$seq1"
    if [ -n "$reason" ]; then recover; fi
    if [ "$mode" = test ]; then
        i=$((i+1)); echo '--------------------'
        if [ "$i" -ge 6 ]; then echo 'V2.1 R1 DRY RUN COMPLETED'; exit 0; fi
    fi
    sleep 10
done
