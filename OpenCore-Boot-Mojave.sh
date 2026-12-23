#!/usr/bin/env bash

set -uo pipefail

MY_OPTIONS="+ssse3,+sse4.2,+popcnt,+avx,+aes,+xsave,+xsaveopt,check"

ALLOCATED_RAM="4096"
CPU_SOCKETS="1"
CPU_CORES="2"
CPU_THREADS="1"

VNC_HOST="127.0.0.1"
VNC_DISPLAY="1"
VNC_PORT="$((5900 + VNC_DISPLAY))"
SSH_HOST="127.0.0.1"
SSH_PORT="2222"
MAC_USER=""

REPO_PATH="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BASE_PATH="$REPO_PATH/system"
MONITOR_SOCK="/tmp/macos-qemu-monitor.sock"
LOG_FILE="/tmp/macos-qemu.log"

G=$'\e[32m'; R=$'\e[31m'; Y=$'\e[33m'; C=$'\e[36m'
B=$'\e[1m'; D=$'\e[2m'; N=$'\e[0m'

is_running() { pgrep -f "qemu-system-x86_64.*mojave.img" >/dev/null; }
port_open()  { timeout 1 bash -c ">/dev/tcp/$1/$2" 2>/dev/null; }
ssh_ready()  { timeout 2 bash -c "read -r l </dev/tcp/$SSH_HOST/$SSH_PORT && [[ \$l == SSH-* ]]" 2>/dev/null; }
pause()      { read -rp "${D}Tekan Enter untuk kembali...${N}" _; }

show_status() {
  local vm vnc ssh
  is_running && vm="${G}● Berjalan${N}" || vm="${R}● Mati${N}"
  port_open "$VNC_HOST" "$VNC_PORT" && vnc="${G}● Siap${N} ${D}${VNC_HOST}:${VNC_PORT}${N}" || vnc="${R}● Tidak aktif${N}"
  ssh_ready && ssh="${G}● Siap${N} ${D}port ${SSH_PORT}${N}" || ssh="${R}● Belum siap${N}"

  printf '%s╔══════════════════════════════════╗%s\n' "$C" "$N"
  printf '%s║%s        %smacOS Mojave · QEMU/KVM%s       %s║%s\n' "$C" "$N" "$B" "$N" "$C" "$N"
  printf '%s╚══════════════════════════════════╝%s\n\n' "$C" "$N"
  printf '  %sStatus%s\n' "$B" "$N"
  printf '  VM    : %s\n' "$vm"
  printf '  VNC   : %s\n' "$vnc"
  printf '  SSH   : %s\n\n' "$ssh"
}

start_vm() {
  if is_running; then
    echo "${Y}VM sudah berjalan.${N}"; pause; return
  fi
  command -v qemu-system-x86_64 >/dev/null || { echo "${R}qemu-system-x86_64 belum terpasang.${N}"; pause; return; }
  if [[ ! -r /dev/kvm || ! -w /dev/kvm ]]; then
    echo "${R}/dev/kvm tidak ada atau tidak dapat diakses.${N}"; pause; return
  fi
  local f
  for f in OVMF_CODE_4M.fd OVMF_VARS.fd OpenCore.qcow2 mojave.img; do
    [[ -f "$BASE_PATH/$f" ]] || { echo "${R}File tidak ditemukan: $BASE_PATH/$f${N}"; pause; return; }
  done

  rm -f "$MONITOR_SOCK"

  local args=(
    -enable-kvm
    -m "$ALLOCATED_RAM"
    -cpu Penryn,kvm=on,vendor=GenuineIntel,+invtsc,vmware-cpuid-freq=on,"$MY_OPTIONS"
    -smp "$((CPU_SOCKETS * CPU_CORES * CPU_THREADS))",sockets="$CPU_SOCKETS",cores="$CPU_CORES",threads="$CPU_THREADS"

    -machine q35

    -device qemu-xhci,id=xhci
    -device usb-ehci,id=ehci
    -device usb-kbd,bus=xhci.0
    -device usb-kbd,bus=ehci.0
    -device usb-tablet,bus=ehci.0
    -device usb-tablet,bus=xhci.0

    -device isa-applesmc,osk="ourhardworkbythesewordsguardedpleasedontsteal(c)AppleComputerInc"

    -drive if=pflash,format=raw,readonly=on,file="$BASE_PATH/OVMF_CODE_4M.fd"
    -drive if=pflash,format=raw,file="$BASE_PATH/OVMF_VARS.fd"

    -smbios type=2

    -audiodev none,id=noaudio

    -device ich9-ahci,id=sata
    -drive id=OpenCoreBoot,if=none,format=qcow2,file="$BASE_PATH/OpenCore.qcow2"
    -device ide-hd,bus=sata.2,drive=OpenCoreBoot,bootindex=0
    -drive id=MacOS,if=none,file="$BASE_PATH/mojave.img",format=raw
    -device ide-hd,bus=sata.3,drive=MacOS

    -netdev user,id=net0,hostfwd=tcp::"$SSH_PORT"-:22
    -device vmxnet3,netdev=net0,id=nic0,mac=52:54:00:c9:18:28

    -monitor unix:"$MONITOR_SOCK",server,nowait
    -vga none
    -device vmware-svga
    -display none
    -vnc "$VNC_HOST:$VNC_DISPLAY"
  )

  setsid -f qemu-system-x86_64 "${args[@]}" >"$LOG_FILE" 2>&1 </dev/null
  sleep 2

  if is_running; then
    echo "${G}VM dinyalakan.${N} Sambungkan lewat VNC (opsi 1); SSH siap setelah macOS selesai booting."
  else
    echo "${R}VM gagal berjalan.${N} Isi log:"
    tail -n 15 "$LOG_FILE"
  fi
  pause
}

connect_vnc() {
  if ! is_running; then
    echo "${R}VM belum berjalan.${N}"; pause; return
  fi
  if command -v vncviewer >/dev/null; then
    vncviewer "$VNC_HOST:$VNC_DISPLAY"
  else
    echo "${Y}vncviewer tidak ditemukan di WSL.${N}"
    echo "Buka klien VNC di Windows dan sambungkan ke: ${B}${VNC_HOST}:${VNC_PORT}${N}"
    pause
  fi
}

connect_ssh() {
  if ! ssh_ready; then
    echo "${R}SSH belum siap.${N} Pastikan macOS sudah selesai booting dan Remote Login aktif."
    pause; return
  fi
  local user="$MAC_USER"
  [[ -n "$user" ]] || read -rp "Username macOS: " user
  [[ -n "$user" ]] || return
  ssh -p "$SSH_PORT" "$user@$SSH_HOST"
}

shutdown_vm() {
  if ! is_running; then
    echo "${Y}VM sudah mati.${N}"; pause; return
  fi
  if ! command -v socat >/dev/null || [[ ! -S "$MONITOR_SOCK" ]]; then
    echo "${R}Butuh socat dan socket monitor.${N}"
    echo "Pasang: sudo apt install socat. Jika VM dinyalakan dengan skrip lama, matikan dulu lalu nyalakan lewat menu ini."
    pause; return
  fi
  read -rp "Matikan macOS sekarang? [y/N] " ans
  [[ "$ans" =~ ^[Yy]$ ]] || return

  printf 'system_powerdown\n' | socat - "UNIX-CONNECT:$MONITOR_SOCK" >/dev/null
  printf 'Mengirim sinyal shutdown'
  local i
  for i in $(seq 1 60); do
    is_running || { printf '\n%sVM sudah mati.%s\n' "$G" "$N"; pause; return; }
    printf '.'; sleep 1
  done
  printf '\n%sVM belum mati setelah 60 detik.%s\n' "$Y" "$N"

  read -rp "Paksa matikan (seperti mencabut listrik)? [y/N] " force
  if [[ "$force" =~ ^[Yy]$ ]]; then
    printf 'quit\n' | socat - "UNIX-CONNECT:$MONITOR_SOCK" >/dev/null
    sleep 1
    is_running && echo "${R}Masih berjalan.${N}" || echo "${G}VM dihentikan.${N}"
  fi
  pause
}

while true; do
  clear
  show_status
  printf '  %s1)%s Nyalakan macOS\n' "$B" "$N"
  printf '  %s2)%s Matikan macOS\n' "$B" "$N"
  printf '  %s3)%s Hubungkan ke VNC\n' "$B" "$N"
  printf '  %s4)%s Hubungkan ke SSH\n' "$B" "$N"
  printf '  %s5)%s Refresh\n' "$B" "$N"
  printf '  %s0)%s Keluar\n\n' "$B" "$N"
  read -rp "Pilih: " choice
  case "$choice" in
    1) start_vm ;;
    2) shutdown_vm ;;
    3) connect_vnc ;;
    4) connect_ssh ;;
    5) ;;
    0) exit 0 ;;
    *) ;;
  esac
done
