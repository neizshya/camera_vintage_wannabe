# DESIGN.md — Vintage Camera (VC)

## Direction
Aplikasi kamera analog 90-an sampai 2000-an untuk iOS dan Android, memodelkan bodi logam hitam anodized, jendela viewfinder optik, LCD monokrom hijau di top-plate, dan aksen brass/amber `#E09F3E`.

**Dial**: `ENERGY 1 / RHYTHM 2 / MOTION 2`
- **ENERGY 1 (Calm)**: kontrol tenang seperti kamera mekanik fisik, satu titik fokus utama (viewfinder), tanpa efek glow dekoratif atau animasi berlebihan.
- **RHYTHM 2 (Balanced)**: top-plate LCD ringkas, area viewfinder dominan, deck pemilih gear horizontal di bawah, serta tombol shutter fisik sebagai jangkar utama.
- **MOTION 2 (Purposeful)**: animasi hanya untuk umpan balik nyata (curtain shutter blink, transisi tab/PRO bar, developing card Polaroid 600, kedipan indikator `REC` saat merekam). Menghormati `MediaQuery.disableAnimations`.

## Color Palette (`lib/ui/theme/camera_theme.dart`)
- **Base / Neutral Chassis**: `#131210` (bg), `#1A1916` (surface), `#141311` (panel), `#262420` (elevated/selected), `#34312C` (border).
- **Text (semua terverifikasi >= 4.5:1 WCAG AA di seluruh permukaan gelap)**:
  - Primary: `#F3EFE6`
  - Secondary: `#C2BCB1`
  - Muted: `#A6A096` (5.57:1 s/d 7.48:1)
- **Single Primary Accent**: `#E09F3E` (amber brass — hanya untuk status aktif, index zoom, dan tombol aksi utama).
- **Functional Status Colors** (bukan dekorasi):
  - LCD readout green: `#B5E48C` (nama gear) / `#84B86A` (ISO/meta)
  - Recording / Delete destructive red: `#D93829` / `#FF5A4E`
  - Saved confirmation green: `#56D48D`
  - Quartz date orange: `#FF8833`
- **Film Canister Strip Colors**: mengikuti warna kemasan fisik rol film aslinya (kodak kuning, fuji hijau, cinestill merah, dsb.); teks badge `ISO` selalu `#F3EFE6` agar kontras tetap tinggi.

## Typography
- **Technical Readouts & Labels (`Courier`)**: dipakai khusus untuk nuansa LCD kamera, angka `EXP`, `ISO`, `EV`, `SS`, `mm`, dan badge format video.
- **Body / Names (system sans-serif)**: dipakai untuk nama bodi kamera, lensa, film, serta dialog/pesan status agar keterbacaan optimal.
- **Ukuran minimum**: `9.5px` untuk micro label (menghindari teks `7.5–8.5px` yang sulit dibaca).

## Radius Scale
- `4px` (`rSmall`): badge, LCD, pill indikator kecil.
- `8px` (`rControl`): tombol, tab, thumbnail galeri.
- `10px` (`rPanel`): panel kontrol, kartu gear.
- `20px` (`rPill`): hanya untuk status floating di atas viewfinder (`DEVELOPING FILM...` / `TERSIMPAN`).

## Interaction & Layout Rationale (R-14, R-31)
- **Horizontal gear deck seragam (`78px`)**: memudahkan pemilihan satu tangan tepat di atas shutter tanpa mengubah tinggi viewfinder. Diferensiasi identitas dibuat lewat elemen fisik asli: LED dot + rasio pada Body, focal length + tipe mount pada Lens, dan strip warna canister di sisi kiri pada Film.
- **Semisirkular `LensZoomArcDial`**: overlay di tepi bawah viewfinder hanya saat tab `LENS` aktif, sehingga posisi viewfinder tidak pernah bergeser (zero layout shift).
- **Dark theme tetap**: kamera/creative tool di lingkungan low-light membutuhkan UI gelap agar mata tetap fokus pada komposisi dan warna preview film.
- **Touch targets**: kontrol interaktif menggunakan area sentuh minimal `44×44` pt (termasuk saat ukuran visualnya ringkas).
