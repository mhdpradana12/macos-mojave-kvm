# macOS Mojave di QEMU/KVM (Headless)

Script untuk menjalankan macOS Mojave di QEMU/KVM pada server Ubuntu tanpa layar (CLI only),
dengan layar diakses lewat VNC.

- **Host:** Intel Core i3-8100T (Coffee Lake, 4 core / 4 thread) + Intel UHD 630
- **Host OS:** Ubuntu Server (CLI only)
- **Guest:** macOS Mojave via OpenCore

## Kredit

Project ini adalah adaptasi dari [kholia/OSX-KVM](https://github.com/kholia/OSX-KVM)
(https://github.com/kholia/OSX-KVM) oleh Dhiru Kholia dan kontributor lainnya. Script `OpenCore-Boot-Mojave.sh` di sini diturunkan dari
script dengan nama sama di repo tersebut, lalu disesuaikan untuk hardware di atas dan
dibuat headless. File OVMF dan OpenCore juga berasal dari repo upstream.
Untuk panduan lengkap dan update terbaru, rujuk repo aslinya.

## Perbedaan dari upstream

| Bagian | Upstream | Repo ini |
|---|---|---|
| `-smp` | 2 core, 4 thread | 2 core, 1 thread (i3-8100T tanpa Hyper-Threading; sisa 2 core untuk host) |
| `MY_OPTIONS` | tanpa `+avx2` | ditambah `+avx2` |
| Display | SDL | VNC di localhost (`-display none -vnc`) |
| iGPU passthrough | tidak ada | opsi eksperimental, default mati |

Model CPU tetap `Penryn` seperti upstream.

## Kebutuhan

Mengacu pada README upstream:

- QEMU 6.2.0 atau lebih baru
- CPU dengan Intel VT-x / AMD-V (cek: `grep -e vmx -e svm /proc/cpuinfo`)
- CPU dengan AVX2 di host untuk macOS Mojave ke atas

## Persiapan

Repo ini hanya berisi script dan dokumentasi. File pendukung (firmware OVMF, bootloader
OpenCore, dan lainnya) **tidak disertakan**, jadi download dulu dari repo upstream
[kholia/OSX-KVM](https://github.com/kholia/OSX-KVM):

```bash
git clone --depth 1 --recursive https://github.com/kholia/OSX-KVM.git
cd OSX-KVM
```

Lalu ikuti README upstream untuk menyiapkan file yang dibutuhkan, termasuk disk macOS
Mojave. Setelah itu:

1. Salin `OpenCore-Boot-Mojave.sh` dari repo ini ke folder hasil clone (simpan dengan nama lain
   kalau tidak ingin menimpa script bawaan).
2. Pastikan path di bagian atas script sesuai dengan lokasi file Anda, terutama
   `REPO_PATH` dan `BASE_PATH` (lokasi `mojave.img`).

## Cara pakai

```bash
chmod +x OpenCore-Boot-Mojave.sh
./OpenCore-Boot-Mojave.sh
```

Perintah ini membuka monitor QEMU di terminal (`-monitor stdio`).

### Akses layar lewat VNC

VNC hanya listen di `127.0.0.1:5900`, jadi tidak terbuka ke jaringan. Dari PC lain:

```bash
ssh -L 5900:127.0.0.1:5900 user@ip-server
```

Lalu sambungkan klien VNC ke `localhost:5900`.

### SSH ke guest

Port SSH guest diteruskan ke port 2222 di host:

```bash
ssh -p 2222 user@ip-server
```

## Konfigurasi

Semua pengaturan ada di bagian atas `OpenCore-Boot-Mojave.sh`:

| Variabel | Default | Keterangan |
|---|---|---|
| `ALLOCATED_RAM` | `4096` | RAM guest dalam MB |
| `CPU_CORES` | `2` | Core fisik untuk guest (i3-8100T punya 4) |
| `CPU_THREADS` | `1` | Thread per core (i3-8100T tanpa HT) |
| `MY_OPTIONS` | lihat script | Fitur CPU tambahan untuk guest |
| `VNC_DISPLAY` | `127.0.0.1:0` | Alamat VNC (port 5900) |
| `ENABLE_IGPU_PASSTHROUGH` | `0` | `1` untuk mengaktifkan passthrough UHD 630 |
| `IGPU_PCI_ADDR` | `00:02.0` | Alamat PCI iGPU (`lspci -nn \| grep -i vga`) |

## Passthrough iGPU UHD 630 (eksperimental)

**Default mati dan belum terbukti berjalan di macOS guest.** Dengan machine type `q35`,
passthrough berjalan sebagai mode UPT (iGPU sebagai GPU kedua di samping `vmware-svga`),
bukan mode Legacy. Dokumentasi QEMU ada di `docs/igd-assign.txt` pada source QEMU,
contohnya [salinan di sources.debian.org](https://sources.debian.org/src/qemu/1%3A10.0.3%2Bds-2/docs/igd-assign.txt).

Langkah umum di host (sesuaikan dan verifikasi di sistem Anda):

1. Aktifkan IOMMU: tambahkan `intel_iommu=on iommu=pt` ke kernel params GRUB, lalu reboot.
2. Bind iGPU ke `vfio-pci` (cek ID dengan `lspci -nn`).
3. Di OpenCore (`config.plist`), siapkan `WhateverGreen.kext` dan properti framebuffer
   UHD 630. Bagian ini ada di dalam `OpenCore.qcow2`, bukan di script.
4. Set `ENABLE_IGPU_PASSTHROUGH=1`.

Jika gagal atau layar hitam, kembalikan ke `0`; VNC tetap bisa dipakai.

## Troubleshooting

- **Gagal boot terkait CPU:** kurangi isi `MY_OPTIONS` (mis. hapus `+avx2`). Upstream juga
  menyarankan hal yang sama.
- **Peringatan "host doesn't support requested feature":** berasal dari opsi `check`;
  hapus fitur yang disebut atau hapus `check`.
- **Layar kosong di VNC:** pastikan tunnel SSH aktif dan port 5900 tidak dipakai proses lain.

## Disclaimer

Project ini hanya untuk keperluan belajar dan eksperimen. Lisensi macOS dari Apple
membatasi penggunaannya pada hardware Apple; pastikan Anda memahami dan mematuhi
ketentuan lisensi yang berlaku. Repo upstream menyertakan pembahasan aspek legalnya.
Periksa juga lisensi kholia/OSX-KVM sebelum menentukan lisensi repo ini.

Tidak ada garansi apa pun.
