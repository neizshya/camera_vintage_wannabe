import 'dart:math' as math;

import '../models/camera_lens.dart';
import '../models/film_stock.dart';
import '../models/vintage_camera.dart';
import 'vintage_presets.dart';

/// Practical shooting scenario that maps directly to a camera, lens, and film/tape.
class SceneGuideRecommendation {
  const SceneGuideRecommendation({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.tip,
    required this.isVideo,
    required this.camera,
    required this.lensIndex,
    required this.film,
  });

  final String id;
  final String title;
  final String subtitle;
  final String tip;
  final bool isVideo;
  final VintageCamera camera;
  final int lensIndex;
  final FilmStock film;

  CameraLens get lens => camera.availableLenses[lensIndex];
}

/// Concise usage guidance per camera body and lens mount.
class CameraUsageNote {
  const CameraUsageNote({
    required this.bestFor,
    required this.tip,
    required this.bokehNote,
  });

  final String bestFor;
  final String tip;
  final String bokehNote;
}

class CameraGuideData {
  const CameraGuideData._();

  /// Computes normalized optical bokeh strength matching iOS & Android renderers.
  static double bokehStrengthFor(CameraLens lens) {
    if (lens.aperture >= 7.5) return 0.0;
    final entrancePupilMm =
        math.max(1.0, lens.focalLengthMm) / math.max(1.0, lens.aperture);
    const refPupilMm = 50.0 / 1.4;
    return math.pow(entrancePupilMm / refPupilMm, 0.85).clamp(0.0, 1.35).toDouble();
  }

  static String bokehLabelFor(CameraLens lens, {required bool isVideoMode}) {
    if (isVideoMode) return 'Mode video (nonaktif)';
    if (lens.aperture >= 7.5) return 'Tanpa bokeh (deep focus)';
    final s = bokehStrengthFor(lens);
    if (s < 0.30) return 'Tipis (f/${_fmtF(lens.aperture)})';
    if (s < 0.48) return 'Ringan (f/${_fmtF(lens.aperture)})';
    if (s < 0.72) return 'Sedang (f/${_fmtF(lens.aperture)})';
    if (s < 1.08) return 'Kuat (f/${_fmtF(lens.aperture)})';
    return 'Sangat creamy (f/${_fmtF(lens.aperture)})';
  }

  static String _fmtF(double f) {
    return f == f.roundToDouble() ? f.toInt().toString() : f.toStringAsFixed(1);
  }

  static const List<SceneGuideRecommendation> photoRecommendations =
      <SceneGuideRecommendation>[
    SceneGuideRecommendation(
      id: 'photo_wide_landscape',
      title: 'Pemandangan Luas & Arsitektur',
      subtitle: 'Langit, gunung, kota, koridor simetris, atau ruang luas.',
      tip: 'Turunkan EV -0.3 saat siang terik agar detail langit tetap terjaga.',
      isVideo: false,
      camera: VintagePresets.contaxG2,
      lensIndex: 2, // 21mm Biogon f/2.8
      film: VintagePresets.g2ZeissPop,
    ),
    SceneGuideRecommendation(
      id: 'photo_wide_album',
      title: 'Liburan & Pemandangan Hangat',
      subtitle: 'Pantai, jalanan sore, dan nuansa album foto tahun 2000-an.',
      tip: 'Cocok untuk golden hour; biarkan vignette sudut bingkai bekerja alami.',
      isVideo: false,
      camera: VintagePresets.canonEos300,
      lensIndex: 0, // EF 28-90mm (28mm) f/4.0
      film: VintagePresets.eos300Gold,
    ),
    SceneGuideRecommendation(
      id: 'photo_portrait_creamy',
      title: 'Portrait & Bokeh Creamy',
      subtitle: 'Close-up atau setengah badan dengan latar belakang buram halus.',
      tip: 'Beri jarak subjek ke latar 2 meter atau lebih. Kunci fokus di wajah.',
      isVideo: false,
      camera: VintagePresets.canonEos300,
      lensIndex: 4, // EF 85mm f/1.8
      film: VintagePresets.eos300Gold,
    ),
    SceneGuideRecommendation(
      id: 'photo_portrait_dramatic',
      title: 'Portrait Moody & Low-Light',
      subtitle: 'Kafe temaram, cahaya jendela, atau potret kontras lembut.',
      tip: 'Gunakan Leica glow pada pantulan cahaya dan kunci fokus di mata.',
      isVideo: false,
      camera: VintagePresets.leicaM6,
      lensIndex: 3, // 75mm Summilux-M f/1.4
      film: VintagePresets.m6Classic,
    ),
    SceneGuideRecommendation(
      id: 'photo_street_moody',
      title: 'Street & Hari Mendung',
      subtitle: 'Jalanan sepi, hujan, bayangan jendela, dan cerita harian.',
      tip: 'Tekan lama untuk AE/AF Lock lalu geser EV sedikit ke bawah (-0.5).',
      isVideo: false,
      camera: VintagePresets.leicaM6,
      lensIndex: 0, // 35mm Summicron-M f/2.0
      film: VintagePresets.m6Classic,
    ),
    SceneGuideRecommendation(
      id: 'photo_night_neon',
      title: 'Lampu Kota & Malam Neon',
      subtitle: 'Lampu jalan, neon toko, dan pendaran merah halation.',
      tip: 'Turunkan EV -0.7 supaya lampu tidak pecah dan halation merah keluar.',
      isVideo: false,
      camera: VintagePresets.leicaM6,
      lensIndex: 1, // 50mm Summilux-M f/1.4
      film: VintagePresets.m6Night,
    ),
    SceneGuideRecommendation(
      id: 'photo_bw_journalism',
      title: 'Hitam Putih & Dokumenter',
      subtitle: 'Kontras tajam, langit dramatis, tekstur kayu, beton, dan wajah.',
      tip: 'Cocok untuk foto bayangan tegas atau arsitektur siang hari.',
      isVideo: false,
      camera: VintagePresets.nikonFm2n,
      lensIndex: 2, // Nikkor 28mm f/2.8 AI-S
      film: VintagePresets.fm2nBwY48,
    ),
    SceneGuideRecommendation(
      id: 'photo_party_flash',
      title: 'Candid Malam & Flash',
      subtitle: 'Pesta, nongkrong malam, dan potret teman dengan kulit hangat.',
      tip: 'Nyalakan Flash pada jarak 1 sampai 2.5 meter agar latar jatuh gelap.',
      isVideo: false,
      camera: VintagePresets.contaxT2,
      lensIndex: 0, // 38mm f/2.8 Sonnar
      film: VintagePresets.t2DirectFlash,
    ),
    SceneGuideRecommendation(
      id: 'photo_group_casual',
      title: 'Foto Grup & Piknik Santai',
      subtitle: 'Nuansa kamera sekali pakai 90-an yang fokus merata.',
      tip: 'Pakai di luar ruang terang atau aktifkan Flash di jarak 1 sampai 3 meter.',
      isVideo: false,
      camera: VintagePresets.fujiQuickSnap,
      lensIndex: 0, // 32mm f/10 Plastic
      film: VintagePresets.quickSnap400,
    ),
    SceneGuideRecommendation(
      id: 'photo_lofi_central',
      title: 'Artistik Lo-Fi & Tunnel Vignette',
      subtitle: 'Objek tunggal di tengah dengan sudut gelap pekat dan light leak.',
      tip: 'Taruh subjek tepat di tengah frame (sweet spot 30% tengah).',
      isVideo: false,
      camera: VintagePresets.holga120n,
      lensIndex: 0, // 60mm f/8 Plastic
      film: VintagePresets.holga120Color,
    ),
    SceneGuideRecommendation(
      id: 'photo_instant_close',
      title: 'Instant Estetik (Bingkai 1:1)',
      subtitle: 'Makanan, benda meja, hadiah, atau potret dekat Polaroid.',
      tip: 'Jarak aman 0.6 sampai 1.2 m untuk Close-Up Slider; hindari backlight keras.',
      isVideo: false,
      camera: VintagePresets.polaroid600,
      lensIndex: 1, // Close-Up Slider
      film: VintagePresets.polaroid600Warm,
    ),
  ];

  static const List<SceneGuideRecommendation> videoRecommendations =
      <SceneGuideRecommendation>[
    SceneGuideRecommendation(
      id: 'video_home_doc',
      title: 'Dokumenter Rumahan 90-an',
      subtitle: 'Rekaman liburan keluarga, jalan sore, atau nuansa found footage.',
      tip: 'Pilih 1080 HD 30fps untuk tampilan pita Hi8 klasik.',
      isVideo: true,
      camera: VintagePresets.sonyHandycamHi8,
      lensIndex: 0, // Hi8 Home 36mm
      film: VintagePresets.hi8Tape,
    ),
    SceneGuideRecommendation(
      id: 'video_vhs_indoor',
      title: 'Pesta & Ruangan Lampu Kuning',
      subtitle: 'Tampilan lembut 240 TVL dengan golden-amber dan OSD tanggal.',
      tip: 'Cocok untuk ruangan hangat; pilih 1080 HD 30fps.',
      isVideo: true,
      camera: VintagePresets.panasonicVhsC,
      lensIndex: 0, // Palmcorder 32mm
      film: VintagePresets.vhsSpTape,
    ),
    SceneGuideRecommendation(
      id: 'video_skate_action',
      title: 'Aksi, Skate & Low-Angle',
      subtitle: 'Fisheye Century MK1 dengan warna 3CCD cool dan tajam.',
      tip: 'Pakai 1080 HD 60fps dan dekati subjek dari sudut rendah.',
      isVideo: true,
      camera: VintagePresets.sonyVx1000,
      lensIndex: 0, // Century MK1 Fisheye
      film: VintagePresets.miniDv3Ccd,
    ),
    SceneGuideRecommendation(
      id: 'video_indie_film',
      title: 'Short Film Indie & Dialog',
      subtitle: 'Kulit hangat natural, highlight lembut, matte 16:9.',
      tip: 'Pilih 1080 HD atau 4K di 24fps atau 30fps untuk gerak sinematik.',
      isVideo: true,
      camera: VintagePresets.canonXl1,
      lensIndex: 1, // XL 50mm Cine
      film: VintagePresets.xl1IndieLetterbox,
    ),
    SceneGuideRecommendation(
      id: 'video_super8_montage',
      title: 'Montage Kenangan Seluloid',
      subtitle: 'Gate weave, sprocket kiri, grain tebal, dan halation merah.',
      tip: 'Gerakkan kamera pelan di 24fps dan hindari menaruh subjek terlalu kiri.',
      isVideo: true,
      camera: VintagePresets.super8Cine,
      lensIndex: 0, // 13mm f/1.8 Cine
      film: VintagePresets.super8Kodachrome40,
    ),
  ];

  static CameraUsageNote noteForCamera(String cameraId) {
    return switch (cameraId) {
      'canon_eos_300' => const CameraUsageNote(
          bestFor: 'Golden hour, liburan, potret kasual ala album 2000-an.',
          tip: 'Turunkan EV -0.3 saat terik. Pasangan: EOS 300 Gold atau C200.',
          bokehNote: 'Mengikuti f/ dan focal length (paling creamy di 85mm f/1.8).',
        ),
      'nikon_fm2n' => const CameraUsageNote(
          bestFor: 'Street journalism, arsitektur, tekstur, dan B&W kontras.',
          tip: 'Arahkan agak serong ke cahaya untuk SIC flare. Pasangan: FM2n B&W Y48.',
          bokehNote: 'Gaya heptagonal (7 bilah); paling kuat di 105mm f/2.5 dan 50mm f/1.4.',
        ),
      'contax_g2' => const CameraUsageNote(
          bestFor: 'Editorial, pemandangan lebar presisi, dan malam dengan flash.',
          tip: 'Gunakan G2 TLA 200 + Flash jarak 1 sampai 2.5 m untuk malam hari.',
          bokehNote: 'Gaya zeiss_disc; 21mm/28mm tetap lebar, 90mm Sonnar paling creamy.',
        ),
      'leica_m6' => const CameraUsageNote(
          bestFor: 'Moody/gloomy, hari mendung, kafe temaram, dan neon malam.',
          tip: 'Untuk M6 Night, turunkan EV -0.7 agar halation merah tidak pecah.',
          bokehNote: 'Glow halus; 75mm f/1.4 paling dangkal, 28mm tetap kontekstual.',
        ),
      'contax_t2' => const CameraUsageNote(
          bestFor: 'Candid malam, pesta, dan potret kulit hangat glowing.',
          tip: 'Taruh wajah dekat tengah frame. Nyalakan Flash jarak 1 sampai 2.5 m.',
          bokehNote: 'Gaya zeiss_disc ringan-sedang khas 38mm f/2.8.',
        ),
      'olympus_mju_2' => const CameraUsageNote(
          bestFor: 'Street spontan dan snapshot flash langsung tahun 1997.',
          tip: 'Cocok dengan Mju-II Flash di jarak 1 sampai 2 m pada malam hari.',
          bokehNote: 'Ringan-sedang khas lensa clamshell 35mm f/2.8.',
        ),
      'lomo_lca' => const CameraUsageNote(
          bestFor: 'Siang terik, warna kontras berani, dan komposisi artistik.',
          tip: 'Taruh subjek dekat tengah karena tunnel vignette sangat pekat (-56%).',
          bokehNote: 'Ringan (32mm f/2.8) dengan sudut radial smear.',
        ),
      'fuji_quicksnap' => const CameraUsageNote(
          bestFor: 'Pantai, piknik, foto grup santai bernuansa disposable 90-an.',
          tip: 'Hindari tempat gelap tanpa Flash; efektif di luar ruang atau 1 sampai 3 m.',
          bokehNote: 'Tanpa bokeh (f/10), semua jarak fokus merata.',
        ),
      'polaroid_600' => const CameraUsageNote(
          bestFor: 'Instant 1:1 untuk benda estetik, perayaan, dan potret dekat.',
          tip: 'Hindari backlight keras. Standar 1.2 m ke atas; Close-Up 0.6 sampai 1.2 m.',
          bokehNote: 'Tanpa bokeh (f/11), fokus lembut dengan Orton glow.',
        ),
      'holga_120n' => const CameraUsageNote(
          bestFor: 'Objek tunggal sentral, siluet, dan estetika mimpi lo-fi.',
          tip: 'Wajib letakkan objek utama di 30% tengah frame (sweet spot).',
          bokehNote: 'Tanpa bokeh (f/8); blur hanya berasal dari optik tepi lensa plastik.',
        ),
      'sony_handycam_hi8' => const CameraUsageNote(
          bestFor: 'Dokumenter rumahan, liburan, dan found footage 90-an.',
          tip: 'Gunakan 1080 HD 30fps; pegang stabil saat memakai zoom 10x atau 20x.',
          bokehNote: 'Mode Video tidak menerapkan bokeh segmentasi.',
        ),
      'panasonic_vhsc' => const CameraUsageNote(
          bestFor: 'Pesta indoor hangat, perjalanan mobil, dan nostalgia VHS-C.',
          tip: 'Pilih 1080 HD 30fps dengan VHS SP Tape atau SLP Tape.',
          bokehNote: 'Mode Video tidak menerapkan bokeh segmentasi.',
        ),
      'sony_vx1000' => const CameraUsageNote(
          bestFor: 'Skateboarding, aksi jalanan, dan track shot low-angle.',
          tip: 'Gunakan 1080 HD 60fps; MK1 Fisheye paling kuat dari jarak dekat.',
          bokehNote: 'Mode Video tidak menerapkan bokeh segmentasi.',
        ),
      'canon_xl1' => const CameraUsageNote(
          bestFor: 'Short film indie, dialog, dan potret bergerak sinematik.',
          tip: 'Pilih 24fps atau 30fps; coba XL1 16:9 Matte untuk bingkai lebar.',
          bokehNote: 'Mode Video tidak menerapkan bokeh segmentasi.',
        ),
      'super8_cine' => const CameraUsageNote(
          bestFor: 'Montage kenangan, taman, pantai, dan detail sore keemasan.',
          tip: 'Gerakkan kamera pelan di 24fps; beri ruang kiri untuk sprocket hole.',
          bokehNote: 'Mode Video tidak menerapkan bokeh segmentasi.',
        ),
      _ => const CameraUsageNote(
          bestFor: 'Pemotretan harian sesuai karakter preset aktif.',
          tip: 'Tekan lama di viewfinder untuk mengunci fokus dan atur EV.',
          bokehNote: 'Bokeh mengikuti aperture dan focal length di mode Foto.',
        ),
    };
  }

  static String bestUseForLens(CameraLens lens) {
    return switch (lens.id) {
      'canon_ef_28_90_wide' => 'Pemandangan, arsitektur, grup kasual.',
      'canon_ef_28_90_mid' => 'Harian serba guna, makanan, setengah badan.',
      'canon_ef_28_90_tele' => 'Portrait lembut jarak 2 sampai 3 m.',
      'canon_ef_50' => 'Portrait golden hour dan low-light hangat.',
      'canon_ef_85' => 'Portrait close-up dengan bokeh sangat creamy.',
      'nikkor_50_14_ais' => 'Harian tajam dengan separasi subjek klasik.',
      'nikkor_35_14' => 'Street sore dan malam dengan konteks jalan.',
      'nikkor_28_28' => 'Pemandangan, bangunan, gang sempit (tajam merata).',
      'nikkor_105_25' => 'Portrait jurnalis jarak 3 sampai 4 m.',
      'zeiss_45_planar' => 'Editorial, street bersih, dan 3D pop harian.',
      'zeiss_28_biogon' => 'Street lebar dan interior dengan vignette kuat.',
      'zeiss_21_biogon' => 'Pemandangan luas, arsitektur, koridor simetris.',
      'zeiss_90_sonnar' => 'Portrait bersih dengan latar jauh.',
      'leica_35_summicron' => 'Street moody dan dokumenter harian.',
      'leica_50_summilux' => 'Low-light, kafe temaram, dan neon malam.',
      'leica_28_elmarit' => 'Reportase dekat dengan ruang penuh cerita.',
      'leica_75_summilux' => 'Portrait dramatis dengan DOF paling tipis.',
      'contax_t2_38_sonnar' => 'Candid malam, pesta, wajah di tengah frame.',
      'olympus_35_fixed' => 'Snapshot spontan dan flash jarak 1 sampai 2 m.',
      'lomo_minitar_32' => 'Objek warna berani jarak 0.8 sampai 1.5 m.',
      'quicksnap_32_plastic' => 'Siang terik atau Flash jarak 1 sampai 3 m.',
      'polaroid_116_std' => 'Portrait setengah badan jarak 1.2 m ke atas.',
      'polaroid_closeup' => 'Detail dekat dan wajah jarak 0.6 sampai 1.2 m.',
      'holga_60_plastic' => 'Objek tunggal tepat di tengah (sweet spot 30%).',
      'holga_60_soft' => 'Efek masker 6x6 ekstra gelap dan dreamy.',
      'hi8_wide_36' => 'Dokumenter rumahan dan found footage.',
      'hi8_std_54' => 'Rekaman keluarga dengan kulit lembut.',
      'hi8_tele_10x' => 'Candid jarak jauh atau suasana konser.',
      'hi8_tele_20x' => 'Tele ekstrem 90-an (tahan HP stabil).',
      'vhs_wide' => 'Pesta rumahan, dapur, lampu kuning hangat.',
      'vhs_zoom' => 'Ekspresi wajah dengan lampu bloom.',
      'vhs_max_zoom' => 'Zoom jadul dengan CA ungu-hijau di tepi.',
      'vx1000_mk1_fisheye' => 'Low-angle dekat untuk skate dan aksi jalanan.',
      'vx1000_std' => 'Dokumenter jalanan tajam tanpa fisheye.',
      'vx1000_tele' => 'Tracking shot subjek bergerak dari jauh.',
      'xl1_wide' => 'Establishing shot lokasi dan adegan ruang.',
      'xl1_cine_50' => 'Dialog, short film, dan skin tone natural.',
      'xl1_tele_85' => 'Shot sore/malam dramatis dengan kompresi.',
      'super8_13_fixed' => 'Montage liburan; hindari tepi kiri sprocket.',
      'super8_26_zoom' => 'Close-up detail, siluet, dan cahaya emas.',
      _ => lens.description,
    };
  }
}
