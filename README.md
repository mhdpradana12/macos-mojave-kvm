# macOS Mojave di QEMU/KVM (Headless)

Script menu interaktif untuk menjalankan macOS Mojave di QEMU/KVM pada server Ubuntu tanpa layar
(CLI only), dengan layar diakses lewat VNC.

- **Host:** Intel Core i3-8100T (Coffee Lake, 4 core / 4 thread) + Intel UHD 630
- **Host OS:** Ubuntu Server (CLI only)
- **Guest:** macOS Mojave via OpenCore

## Kredit

Project ini adalah adaptasi dari [kholia/OSX-KVM](https://github.com/kholia/OSX-KVM) oleh
Dhiru Kholia dan kontributor lainnya. Script `OpenCore-Boot-Mojave.sh` di sini diturunkan dari
script dengan nama sama di repo tersebut, lalu disesuaikan untuk hardware di atas dan
dibuat headless. File OVMF dan OpenCore juga berasal dari repo upstream.
Untuk panduan lengkap dan update terbaru, rujuk repo aslinya.

## Perbedaan dari upstream

| Bagian | Upstream | Repo ini |
|---|---|---|
| `-smp` | 2 core, 4 thread | 2 core, 1 thread (i3-8100T tanpa Hyper-Threading; sisa 2 core untuk host) |
| Display | SDL | VNC di localhost (`-display none -vnc`) |
| Cara menjalankan | QEMU di foreground | Menu interaktif, VM berjalan di background |

Model CPU tetap `Penryn` seperti upstream.

## Kebutuhan

- QEMU 6.2.0 atau lebih baru (`qemu-system-x86_64`)
- CPU dengan Intel VT-x / AMD-V (cek: `grep -e vmx -e svm /proc/cpuinfo`)
- CPU dengan AVX2 di host untuk macOS Mojave ke atas
- Akses baca dan tulis ke `/dev/kvm`
- `socat`, untuk mematikan VM dari menu (`sudo apt install socat`)
- Klien VNC (`vncviewer` di host, atau klien VNC di komputer lain)

## Persiapan

Repo ini hanya berisi script dan dokumentasi. Firmware OVMF, bootloader OpenCore, dan disk macOS
**tidak disertakan**.

1. Clone repo upstream, lalu ikuti README-nya untuk menginstal macOS Mojave:

   ```bash
   git clone --depth 1 --recursive https://github.com/kholia/OSX-KVM.git
   ```

2. Buat folder `system/` di samping script ini, lalu isi dengan file berikut:

   ```
   .
   ├── OpenCore-Boot-Mojave.sh
   └── system/
       ├── OVMF_CODE_4M.fd
       ├── OVMF_VARS.fd
       ├── OpenCore.qcow2
       └── mojave.img
   ```

   Jika nama file dari upstream berbeda, ganti namanya sesuai daftar di atas.

3. `mojave.img` harus berformat **raw**. Jika disk hasil instalasi berformat qcow2, konversi dulu
   (matikan VM-nya lebih dulu):

   ```bash
   qemu-img convert -O raw mac_hdd_ng.img system/mojave.img
   ```

Script ini tidak memasang media installer, jadi hanya dipakai untuk menjalankan macOS yang
sudah terinstal.

## Cara pakai

```bash
chmod +x OpenCore-Boot-Mojave.sh
./OpenCore-Boot-Mojave.sh
```

Menu menampilkan status VM, VNC, dan SSH:

| Opsi | Fungsi |
|---|---|
| `1` | Nyalakan macOS |
| `2` | Matikan macOS (shutdown normal; ditawarkan paksa mati jika belum mati setelah 60 detik) |
| `3` | Hubungkan ke VNC |
| `4` | Hubungkan ke SSH |
| `5` | Refresh status |
| `0` | Keluar dari menu (VM tetap berjalan) |

Log QEMU ada di `/tmp/macos-qemu.log`.

### Akses layar lewat VNC

VNC hanya listen di `127.0.0.1:5901`, jadi tidak terbuka ke jaringan. Dari komputer lain, buat
tunnel SSH ke server:

```bash
ssh -L 5901:127.0.0.1:5901 user@ip-server
```

Lalu sambungkan klien VNC ke `localhost:5901`.

### SSH ke guest

Aktifkan **Remote Login** di macOS (System Preferences > Sharing). Setelah macOS selesai booting,
pakai opsi `4`, atau dari komputer lain:

```bash
ssh -p 2222 usermac@ip-server
```

> **Perhatian:** port 2222 terbuka di semua interface host, sehingga perangkat lain di jaringan
> bisa mencoba login ke guest. Gunakan password yang kuat.

## Konfigurasi

Pengaturan ada di bagian atas `OpenCore-Boot-Mojave.sh`:

| Variabel | Default | Keterangan |
|---|---|---|
| `MY_OPTIONS` | lihat script | Fitur CPU tambahan untuk guest |
| `ALLOCATED_RAM` | `4096` | RAM guest dalam MB |
| `CPU_SOCKETS` | `1` | Jumlah socket |
| `CPU_CORES` | `2` | Core untuk guest (i3-8100T punya 4) |
| `CPU_THREADS` | `1` | Thread per core (i3-8100T tanpa HT) |
| `VNC_HOST` | `127.0.0.1` | Alamat listen VNC |
| `VNC_DISPLAY` | `1` | Nomor display VNC (port = 5900 + nomor) |
| `SSH_HOST` | `127.0.0.1` | Alamat yang dipakai menu untuk cek dan koneksi SSH |
| `SSH_PORT` | `2222` | Port host yang diteruskan ke port 22 guest |
| `MAC_USER` | kosong | Username macOS; jika kosong, ditanyakan saat koneksi SSH |

Lokasi file diatur lewat `BASE_PATH` (default: folder `system/` di samping script).

## Troubleshooting

- **VM gagal berjalan:** cek `/tmp/macos-qemu.log`.
- **Gagal boot terkait CPU:** kurangi isi `MY_OPTIONS`.
- **Peringatan "host doesn't support requested feature":** berasal dari opsi `check`;
  hapus fitur yang disebut atau hapus `check`.
- **Layar kosong atau VNC tidak tersambung:** pastikan tunnel SSH aktif dan port 5901 tidak
  dipakai proses lain.
- **SSH "Belum siap":** tunggu macOS selesai booting dan pastikan Remote Login aktif.

## Disclaimer

Project ini hanya untuk keperluan belajar dan eksperimen. Lisensi macOS dari Apple
membatasi penggunaannya pada hardware Apple; pastikan Anda memahami dan mematuhi
ketentuan lisensi yang berlaku. Repo upstream menyertakan pembahasan aspek legalnya.
Periksa juga lisensi kholia/OSX-KVM sebelum menentukan lisensi repo ini.

Tidak ada garansi apa pun.
