#!/usr/bin/env bash
# =============================================================================
# macOS Mojave di QEMU/KVM - host: Intel i3-8100T (Coffee Lake) + UHD 630
# Host OS: Ubuntu Server (CLI only)
# Dasar: OpenCore-Boot.sh dari OSX-KVM (kholia/OSX-KVM)
# =============================================================================

# ---------------------------- KONFIGURASI UTAMA ------------------------------

# Fitur CPU tambahan untuk guest.
# "check" = QEMU memberi peringatan jika ada fitur yang diminta tapi tidak
# didukung host. Mojave butuh AVX2 di host (i3-8100T punya).
# Jika boot bermasalah, coba kurangi opsi ini (mis. hapus +avx2).
MY_OPTIONS="+ssse3,+sse4.2,+popcnt,+avx,+avx2,+aes,+xsave,+xsaveopt,check"

# Resource guest
ALLOCATED_RAM="4096"   # MB. Naikkan (mis. 8192) jika RAM host mencukupi
CPU_SOCKETS="1"
CPU_CORES="2"          # i3-8100T = 4 core fisik
CPU_THREADS="1"        # Thread per core. i3-8100T tanpa Hyper-Threading, jadi 1
CPU_TOTAL=$(( CPU_SOCKETS * CPU_CORES * CPU_THREADS ))  # Nilai untuk -smp

# Lokasi file
REPO_PATH="."
BASE_PATH="$REPO_PATH/base/mojave/"

# Akses layar (headless): VNC hanya di localhost, port 5900 (display :0)
# Dari PC lain: ssh -L 5900:127.0.0.1:5900 user@server, lalu VNC ke localhost:5900
VNC_DISPLAY="127.0.0.1:0"

# Passthrough iGPU UHD 630 (EKSPERIMENTAL, belum terbukti jalan di macOS guest).
# 0 = mati, 1 = hidup. Dengan machine q35, ini berjalan sebagai mode UPT
# (iGPU sebagai GPU kedua di samping vmware-svga), bukan mode Legacy.
# Syarat host (IOMMU, bind ke vfio-pci) ada di catatan terpisah.
ENABLE_IGPU_PASSTHROUGH=0
IGPU_PCI_ADDR="00:02.0"   # Cek dengan: lspci -nn | grep -i vga

# --------------------------- ARGUMEN QEMU ------------------------------------

args=(
  # --- Dasar: KVM, RAM, model CPU ---
  # Penryn = model CPU default upstream, teruji untuk Mojave
  -enable-kvm -m "$ALLOCATED_RAM"
  -cpu Penryn,kvm=on,vendor=GenuineIntel,+invtsc,vmware-cpuid-freq=on,"$MY_OPTIONS"
  -machine q35
  -smp "$CPU_TOTAL",cores="$CPU_CORES",threads="$CPU_THREADS",sockets="$CPU_SOCKETS"

  # --- USB: keyboard & mouse/tablet (xhci dan ehci) ---
  -device qemu-xhci,id=xhci
  -device usb-ehci,id=ehci
  -device usb-kbd,bus=xhci.0 -device usb-tablet,bus=xhci.0
  -device usb-kbd,bus=ehci.0 -device usb-mouse,bus=ehci.0

  # --- Apple SMC (kunci OSK wajib agar macOS mau boot) ---
  -device isa-applesmc,osk="ourhardworkbythesewordsguardedpleasedontsteal(c)AppleComputerInc"

  # --- Firmware UEFI (OVMF): CODE read-only, VARS menyimpan NVRAM ---
  -drive if=pflash,format=raw,readonly=on,file="$REPO_PATH/OVMF_CODE_4M.fd"
  -drive if=pflash,format=raw,file="$REPO_PATH/OVMF_VARS.fd"
  -smbios type=2

  # --- Audio ---
  -device ich9-intel-hda -device hda-duplex

  # --- Storage: bootloader OpenCore (snapshot=on, perubahan tidak disimpan)
  #     dan disk macOS ---
  -device ich9-ahci,id=sata
  -drive id=OpenCoreBoot,if=none,snapshot=on,format=qcow2,file="$REPO_PATH/OpenCore/OpenCore.qcow2"
  -device ide-hd,bus=sata.2,drive=OpenCoreBoot
  -drive id=MacOS,if=none,file="$BASE_PATH/mojave.img",format=raw
  -device ide-hd,bus=sata.3,drive=MacOS

  # --- Network: NAT user-mode, SSH guest diteruskan ke host port 2222 ---
  #     Tes: ssh -p 2222 user@<ip-host>
  -netdev user,id=net0,hostfwd=tcp::2222-:22
  -device e1000-82545em,netdev=net0,id=net0,mac=52:54:00:c9:18:28,bus=pcie.0,addr=0x5

  # --- Monitor QEMU di terminal ---
  -monitor stdio

  # --- Display: headless via VNC (pengganti SDL) ---
  -device vmware-svga
  -display none
  -vnc "$VNC_DISPLAY"
)

# --- Opsional: passthrough iGPU UHD 630 (lihat ENABLE_IGPU_PASSTHROUGH) ---
if [[ "$ENABLE_IGPU_PASSTHROUGH" == "1" ]]; then
  args+=(
    -device vfio-pci,host="$IGPU_PCI_ADDR",x-igd-opregion=on
  )
fi

qemu-system-x86_64 "${args[@]}"
