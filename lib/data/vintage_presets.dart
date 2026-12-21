import '../models/camera_lens.dart';
import '../models/film_stock.dart';
import '../models/selective_hsl_config.dart';
import '../models/vintage_camera.dart';

/// Curated 1990s–2000s vintage cameras (each with camera-specific lenses)
/// and authentic analog film stock chemistry from that era.
class VintagePresets {
  const VintagePresets._();

  // ---------------------------------------------------------------------------
  // 1. KAMERA JADUL ERA 90an–2000an (10 kamera + lensa autentik per mount)
  // ---------------------------------------------------------------------------

  static const VintageCamera canonEos300 = VintageCamera(
    id: 'canon_eos_300',
    make: 'Canon',
    name: 'Canon EOS 300',
    era: '1999',
    typeLabel: 'SLR 35mm',
    description:
        'SLR 35mm ikonik 1999 dengan lensa kit EF 28-90mm, shadow teal tipis, & rona keemasan era 2000-an.',
    frameRatio: 3 / 2,
    baseVignette: 0.13,
    defaultDateStamp: false,
    // Neutral optical body baseline so each EOS 300 film preset controls exact WB & tint.
    colorMatrix: <double>[
      1.00, 0.00, 0.00, 0, 0,
      0.00, 1.00, 0.00, 0, 0,
      0.00, 0.00, 1.00, 0, 0,
      0.00, 0.00, 0.00, 1, 0,
    ],
    availableLenses: <CameraLens>[
      CameraLens(
        id: 'canon_ef_28_90_wide',
        name: 'EF 28-90mm (28mm)',
        focalLength: '28mm',
        description:
            'Lensa kit plastik legendaris EOS 300: wide 28mm, barrel distortion +1.6%, CA sudut halus, & vignette -22%.',
        zoomLevel: 1.0,
        make: 'Canon',
        focalLengthMm: 28,
        aperture: 4.0,
        vignetteBoost: 0.09,
        softness: 0.24,
        chromaticAberration: 0.22,
        halationBoost: 0.04,
        barrelDistortion: 0.016,
      ),
      CameraLens(
        id: 'canon_ef_28_90_mid',
        name: 'EF 28-90mm (50mm)',
        focalLength: '50mm',
        description:
            'Focal standar lensa kit EF 28-90mm f/4.5 dengan softness analog -12% & vignette -19%.',
        zoomLevel: 1.45,
        make: 'Canon',
        focalLengthMm: 50,
        aperture: 4.5,
        vignetteBoost: 0.06,
        softness: 0.20,
        chromaticAberration: 0.15,
        halationBoost: 0.04,
        barrelDistortion: 0.006,
      ),
      CameraLens(
        id: 'canon_ef_28_90_tele',
        name: 'EF 28-90mm (90mm)',
        focalLength: '90mm',
        description:
            'Ujung tele f/5.6 lensa kit EF 28-90mm untuk portrait lembut khas 2000-an.',
        zoomLevel: 2.1,
        make: 'Canon',
        focalLengthMm: 90,
        aperture: 5.6,
        vignetteBoost: 0.05,
        softness: 0.26,
        chromaticAberration: 0.14,
        halationBoost: 0.05,
      ),
      CameraLens(
        id: 'canon_ef_50',
        name: 'EF 50mm f/1.4',
        focalLength: '50mm',
        description:
            'Prime standar klasik lebih tajam dengan glow lembut khas coating 90an.',
        zoomLevel: 1.5,
        make: 'Canon',
        focalLengthMm: 50,
        aperture: 1.4,
        vignetteBoost: 0.04,
        softness: 0.14,
        chromaticAberration: 0.10,
        halationBoost: 0.08,
      ),
      CameraLens(
        id: 'canon_ef_85',
        name: 'EF 85mm f/1.8',
        focalLength: '85mm',
        description: 'Portrait tele dengan highlight halus & hangat.',
        zoomLevel: 2.0,
        make: 'Canon',
        focalLengthMm: 85,
        aperture: 1.8,
        vignetteBoost: 0.03,
        softness: 0.16,
        halationBoost: 0.10,
      ),
    ],
  );

  static const VintageCamera nikonFm2n = VintageCamera(
    id: 'nikon_fm2n',
    make: 'Nikon',
    name: 'Nikon FM2n',
    era: '1990s',
    typeLabel: 'Mech SLR',
    description:
        'SLR mekanis profesional: kontras tegas, kaca murni Nikkor AI-S clarity +10%, tanpa date stamp.',
    frameRatio: 3 / 2,
    baseVignette: 0.16,
    defaultDateStamp: false,
    // Neutral pure-glass baseline so FM2n Color & FM2n B&W Y48 apply exact SIC grading cleanly.
    colorMatrix: <double>[
      1.00, 0.00, 0.00, 0, 0,
      0.00, 1.00, 0.00, 0, 0,
      0.00, 0.00, 1.00, 0, 0,
      0.00, 0.00, 0.00, 1, 0,
    ],
    availableLenses: <CameraLens>[
      CameraLens(
        id: 'nikkor_50_14_ais',
        name: 'Nikkor 50mm f/1.4 AI-S',
        focalLength: '50mm',
        description:
            'Lensa standar legendaris FM2n: vignette alami -26%, clarity +10%, CA minimal, & SIC flare.',
        zoomLevel: 1.5,
        make: 'Nikon',
        focalLengthMm: 50,
        aperture: 1.4,
        vignetteBoost: 0.10,
        clarityBoost: 0.14,
        chromaticAberration: 0.02,
        sicFlareStrength: 0.35,
      ),
      CameraLens(
        id: 'nikkor_35_14',
        name: 'Nikkor 35mm f/1.4 AI-S',
        focalLength: '35mm',
        description:
            'Klasik street AI-S dengan micro-contrast tajam, vignette -25%, & flare coating SIC.',
        zoomLevel: 1.25,
        make: 'Nikon',
        focalLengthMm: 35,
        aperture: 1.4,
        vignetteBoost: 0.09,
        clarityBoost: 0.14,
        chromaticAberration: 0.02,
        sicFlareStrength: 0.32,
      ),
      CameraLens(
        id: 'nikkor_28_28',
        name: 'Nikkor 28mm f/2.8 AI-S',
        focalLength: '28mm',
        description:
            'Lensa wide CRC legendaris dengan ketajaman ujung-ke-ujung & vignette -24%.',
        zoomLevel: 1.0,
        make: 'Nikon',
        focalLengthMm: 28,
        aperture: 2.8,
        vignetteBoost: 0.08,
        clarityBoost: 0.16,
        chromaticAberration: 0.02,
        sicFlareStrength: 0.25,
      ),
      CameraLens(
        id: 'nikkor_105_25',
        name: 'Nikkor 105mm f/2.5 AI-S',
        focalLength: '105mm',
        description:
            'Tele portrait jurnalis ikonik dengan separasi tajam & vignette alami -22%.',
        zoomLevel: 2.3,
        make: 'Nikon',
        focalLengthMm: 105,
        aperture: 2.5,
        vignetteBoost: 0.06,
        clarityBoost: 0.12,
        chromaticAberration: 0.01,
        sicFlareStrength: 0.28,
      ),
    ],
  );

  static const VintageCamera contaxG2 = VintageCamera(
    id: 'contax_g2',
    make: 'Contax',
    name: 'Contax G2',
    era: '1996',
    typeLabel: 'Rangefinder',
    description:
        'Rangefinder titanium dengan efek Zeiss T* 3D Pop, ketajaman tinggi, CA nol, & mode TLA 200 Flash.',
    frameRatio: 3 / 2,
    baseVignette: 0.18,
    defaultDateStamp: false,
    // Pure neutral optical baseline so G2 Zeiss T* and G2 TLA 200 Flash grade cleanly.
    colorMatrix: <double>[
      1.00, 0.00, 0.00, 0, 0,
      0.00, 1.00, 0.00, 0, 0,
      0.00, 0.00, 1.00, 0, 0,
      0.00, 0.00, 0.00, 1, 0,
    ],
    availableLenses: <CameraLens>[
      CameraLens(
        id: 'zeiss_45_planar',
        name: '45mm Planar',
        focalLength: '45mm',
        description:
            'Planar 45mm f/2 T* legendaris: edge-to-edge sharpness, Zeiss 3D Pop clarity +20%, CA 0px, vignette -26%.',
        zoomLevel: 1.4,
        make: 'Carl Zeiss',
        focalLengthMm: 45,
        aperture: 2.0,
        vignetteBoost: 0.08,
        clarityBoost: 0.24,
        chromaticAberration: 0.0,
      ),
      CameraLens(
        id: 'zeiss_28_biogon',
        name: '28mm Biogon',
        focalLength: '28mm',
        description:
            'Biogon 28mm f/2.8 T* wide rangefinder dengan vignette sudut kuat -34%, CA 0px, & clarity tinggi.',
        zoomLevel: 1.15,
        make: 'Carl Zeiss',
        focalLengthMm: 28,
        aperture: 2.8,
        vignetteBoost: 0.16,
        clarityBoost: 0.22,
        chromaticAberration: 0.0,
      ),
      CameraLens(
        id: 'zeiss_21_biogon',
        name: '21mm Biogon',
        focalLength: '21mm',
        description:
            'Super-wide Biogon 21mm f/2.8 T* dramatis dengan falloff sudut -35% & koreksi distorsi presisi.',
        zoomLevel: 1.0,
        make: 'Carl Zeiss',
        focalLengthMm: 21,
        aperture: 2.8,
        vignetteBoost: 0.17,
        clarityBoost: 0.20,
        chromaticAberration: 0.0,
      ),
      CameraLens(
        id: 'zeiss_90_sonnar',
        name: '90mm Sonnar',
        focalLength: '90mm',
        description:
            'Tele portrait Sonnar 90mm f/2.8 T* bersih, 3D pop mewah, & vignette alami -25%.',
        zoomLevel: 2.2,
        make: 'Carl Zeiss',
        focalLengthMm: 90,
        aperture: 2.8,
        vignetteBoost: 0.07,
        clarityBoost: 0.20,
        chromaticAberration: 0.0,
      ),
    ],
  );

  static const VintageCamera leicaM6 = VintageCamera(
    id: 'leica_m6',
    make: 'Leica',
    name: 'Leica M6',
    era: '1990s',
    typeLabel: 'M-Rangefinder',
    description: 'Rangefinder ikonik 35mm: nuansa moody/gloomy, kurva S-landai, & vignette optik Summicron/Summilux.',
    frameRatio: 3 / 2,
    baseVignette: 0.13,
    defaultDateStamp: false,
    // Clean neutral optical baseline so each M6 film variant (Classic / Night / Monochrome)
    // controls its own exact exposure & color balance without double-stacking.
    colorMatrix: <double>[
      1.00, 0.00, 0.00, 0, 0,
      0.00, 1.00, 0.00, 0, 0,
      0.00, 0.00, 1.00, 0, 0,
      0.00, 0.00, 0.00, 1, 0,
    ],
    availableLenses: <CameraLens>[
      CameraLens(
        id: 'leica_35_summicron',
        name: '35mm Summicron-M',
        focalLength: '35mm',
        description:
            'Lensa street klasik Leica: falloff sudut 19%, micro-contrast moody & natural.',
        zoomLevel: 1.25,
        make: 'Leica',
        focalLengthMm: 35,
        aperture: 2.0,
        vignetteBoost: 0.06,
        softness: 0.26,
        chromaticAberration: 0.08,
        halationBoost: 0.14,
      ),
      CameraLens(
        id: 'leica_50_summilux',
        name: '50mm Summilux-M',
        focalLength: '50mm',
        description: 'Leica glow ikonik di highlight f/1.4 dengan falloff sudut halus 18%.',
        zoomLevel: 1.55,
        make: 'Leica',
        focalLengthMm: 50,
        aperture: 1.4,
        vignetteBoost: 0.05,
        softness: 0.30,
        halationBoost: 0.22,
        colorMatrix: <double>[
          0.99,
          0.01,
          0.00,
          0,
          -2,
          0.00,
          0.98,
          0.00,
          0,
          -2,
          0.00,
          0.01,
          0.99,
          0,
          -1,
          0.00,
          0.00,
          0.00,
          1,
          0,
        ],
      ),
      CameraLens(
        id: 'leica_28_elmarit',
        name: '28mm Elmarit-M',
        focalLength: '28mm',
        description:
            'Reportase wide klasik dengan vignette 20% dan ketajaman organik.',
        zoomLevel: 1.0,
        make: 'Leica',
        focalLengthMm: 28,
        aperture: 2.8,
        vignetteBoost: 0.07,
        softness: 0.20,
        chromaticAberration: 0.12,
      ),
      CameraLens(
        id: 'leica_75_summilux',
        name: '75mm Summilux-M',
        focalLength: '75mm',
        description:
            'Portrait tele dramatis dengan separasi tonal kaya & glow lembut.',
        zoomLevel: 2.0,
        make: 'Leica',
        focalLengthMm: 75,
        aperture: 1.4,
        vignetteBoost: 0.06,
        softness: 0.28,
        halationBoost: 0.20,
      ),
    ],
  );

  static const VintageCamera contaxT2 = VintageCamera(
    id: 'contax_t2',
    make: 'Contax',
    name: 'Contax T2',
    era: '1990',
    typeLabel: 'Luxury P&S',
    description:
        'Compact titanium 90an: Sonnar 38mm creamy, kulit hangat glowing, T2 Direct Flash, & Data Back #FF6B2B.',
    frameRatio: 3 / 2,
    baseVignette: 0.18,
    defaultDateStamp: true,
    dateStampColorValue: 0xFFFF6B2B,
    // Neutral optical baseline so T2 Sonnar 400 and T2 Direct Flash control exact warm-magenta tone.
    colorMatrix: <double>[
      1.00, 0.00, 0.00, 0, 0,
      0.00, 1.00, 0.00, 0, 0,
      0.00, 0.00, 1.00, 0, 0,
      0.00, 0.00, 0.00, 1, 0,
    ],
    availableLenses: <CameraLens>[
      CameraLens(
        id: 'contax_t2_38_sonnar',
        name: '38mm f/2.8 Sonnar',
        focalLength: '38mm',
        description:
            'Carl Zeiss Sonnar T* 38mm f/2.8: tajam di tengah (+8%), lembut di sudut (-10%), & vignette -29%.',
        zoomLevel: 1.3,
        make: 'Carl Zeiss',
        focalLengthMm: 38,
        aperture: 2.8,
        vignetteBoost: 0.11,
        centerWeightedSharpness: true,
        chromaticAberration: 0.06,
        halationBoost: 0.04,
      ),
    ],
  );

  static const VintageCamera olympusMjuII = VintageCamera(
    id: 'olympus_mju_2',
    make: 'Olympus',
    name: 'Olympus µ-II',
    era: '1997',
    typeLabel: 'Point & Shoot',
    description:
        'Clamshell legendaris µ[mju:]-II 1997: 35mm f/2.8 punchy, sudut smear f/2.8, Direct Flash agresif, & Quartz #FF6224.',
    frameRatio: 3 / 2,
    baseVignette: 0.10,
    defaultDateStamp: true,
    dateStampColorValue: 0xFFFF6224,
    // Neutral optical baseline so Mju-II Superia, Direct Flash, and Seal Leak grade cleanly.
    colorMatrix: <double>[
      1.00, 0.00, 0.00, 0, 0,
      0.00, 1.00, 0.00, 0, 0,
      0.00, 0.00, 1.00, 0, 0,
      0.00, 0.00, 0.00, 1, 0,
    ],
    availableLenses: <CameraLens>[
      CameraLens(
        id: 'olympus_35_fixed',
        name: '35mm f/2.8 Olympus',
        focalLength: '35mm',
        description:
            'Lensa clamshell 35mm f/2.8 multi-coating: tengah tajam +12%, sudut smear 20% terluar, vignette ringan -14%, & CA <0.3px.',
        zoomLevel: 1.2,
        make: 'Olympus',
        focalLengthMm: 35,
        aperture: 2.8,
        vignetteBoost: 0.04,
        smearyCornerStrength: 0.85,
        chromaticAberration: 0.02,
        halationBoost: 0.02,
      ),
    ],
  );

  static const VintageCamera lomoLca = VintageCamera(
    id: 'lomo_lca',
    make: 'Lomography',
    name: 'Lomo LC-A',
    era: '90s–00s',
    typeLabel: 'Lomography',
    description:
        'Kamera kultus Rusia Minitar-1 32mm: crushed blacks, tunnel vignette -56%, cross-process vivid, & tanpa date stamp.',
    frameRatio: 3 / 2,
    baseVignette: 0.36,
    tunnelVignette: true,
    lightLeakIntensity: 0.0,
    defaultDateStamp: false,
    // Neutral optical baseline so Lomo X-Pro, Redscale, and Door Leak control exact cross-process color.
    colorMatrix: <double>[
      1.00, 0.00, 0.00, 0, 0,
      0.00, 1.00, 0.00, 0, 0,
      0.00, 0.00, 1.00, 0, 0,
      0.00, 0.00, 0.00, 1, 0,
    ],
    availableLenses: <CameraLens>[
      CameraLens(
        id: 'lomo_minitar_32',
        name: 'Minitar-1 32mm',
        focalLength: '32mm',
        description:
            'Minitar-1 32mm f/2.8 Rusia: tunnel vignette -56%, barrel +3%, CA pinggir 1.5–2.5px, & sudut radial smear 25%.',
        zoomLevel: 1.1,
        make: 'LOMO',
        focalLengthMm: 32,
        aperture: 2.8,
        vignetteBoost: 0.20,
        smearyCornerStrength: 1.0,
        chromaticAberration: 0.62,
        barrelDistortion: 0.030,
        halationBoost: 0.06,
      ),
    ],
  );

  static const VintageCamera fujiQuickSnap = VintageCamera(
    id: 'fuji_quicksnap',
    make: 'Fujifilm',
    name: 'QuickSnap',
    era: '90s–00s',
    typeLabel: 'Disposable',
    description:
        'Kamera sekali pakai 32mm f/10 plastik: milky green shadow #1D332A, CA berat 2–3.5px, barrel +3.5%, & Disposable Flash.',
    frameRatio: 4 / 3,
    baseVignette: 0.20,
    lightLeakIntensity: 0.14,
    defaultDateStamp: false,
    // Neutral optical baseline so QuickSnap 400 and QuickSnap Flash apply exact Fuji greenish cast cleanly.
    colorMatrix: <double>[
      1.00, 0.00, 0.00, 0, 0,
      0.00, 1.00, 0.00, 0, 0,
      0.00, 0.00, 1.00, 0, 0,
      0.00, 0.00, 0.00, 1, 0,
    ],
    availableLenses: <CameraLens>[
      CameraLens(
        id: 'quicksnap_32_plastic',
        name: '32mm f/10 Plastic',
        focalLength: '32mm',
        description:
            'Lensa plastik 1 elemen f/10: soft global -22%, smear 30% tepi, vignette -31%, CA berat, & barrel +3.5%.',
        zoomLevel: 1.1,
        make: 'Fujifilm',
        focalLengthMm: 32,
        aperture: 10.0,
        vignetteBoost: 0.11,
        softness: 0.52,
        smearyCornerStrength: 0.90,
        chromaticAberration: 0.88,
        barrelDistortion: 0.035,
        halationBoost: 0.06,
      ),
    ],
  );

  static const VintageCamera polaroid600 = VintageCamera(
    id: 'polaroid_600',
    make: 'Polaroid',
    name: 'Polaroid 600',
    era: '90s–00s',
    typeLabel: 'Instant 1:1',
    description:
        'Instan 1:1 legendaris (10.7×8.8cm #F6F5F0): bayangan milky 26/255, Orton glow, langit turquoise, & animasi developing.',
    frameRatio: 1 / 1,
    baseVignette: 0.18,
    hasPolaroidFrame: true,
    defaultDateStamp: false,
    // Neutral optical baseline so 600 Warm Flash, Cool Flash, and Opacifier control exact chemistry.
    colorMatrix: <double>[
      1.00, 0.00, 0.00, 0, 0,
      0.00, 1.00, 0.00, 0, 0,
      0.00, 0.00, 1.00, 0, 0,
      0.00, 0.00, 0.00, 1, 0,
    ],
    availableLenses: <CameraLens>[
      CameraLens(
        id: 'polaroid_116_std',
        name: '116mm f/11 Plastic',
        focalLength: '116mm',
        description:
            'Lensa plastik 1 elemen f/11: soft focus -30%, Orton diffusion glow 13%, vignette -26%, & CA 1.5–2px.',
        zoomLevel: 1.0,
        make: 'Polaroid',
        focalLengthMm: 116,
        aperture: 11.0,
        vignetteBoost: 0.08,
        softness: 0.72,
        ortonGlowStrength: 0.13,
        chromaticAberration: 0.48,
        halationBoost: 0.12,
      ),
      CameraLens(
        id: 'polaroid_closeup',
        name: 'Close-Up Slider',
        focalLength: 'Close-Up',
        description:
            'Mode slider close-up 0.6–1.2m dengan dreamy Orton diffusion glow 16% & vignette -29%.',
        zoomLevel: 1.5,
        make: 'Polaroid',
        focalLengthMm: 116,
        aperture: 11.0,
        vignetteBoost: 0.11,
        softness: 0.84,
        ortonGlowStrength: 0.16,
        chromaticAberration: 0.54,
        halationBoost: 0.16,
      ),
    ],
  );

  static const VintageCamera holga120n = VintageCamera(
    id: 'holga_120n',
    make: 'Holga',
    name: 'Holga 120N',
    era: '90s–00s',
    typeLabel: 'Medium 1:1',
    description:
        'Toy medium format 6x6: sweet spot 30% tengah, dreamy radial blur sudut, vignette masker -62%, CA 2.5–4px, & light leak.',
    frameRatio: 1 / 1,
    baseVignette: 0.44,
    tunnelVignette: true,
    lightLeakIntensity: 0.54,
    defaultDateStamp: false,
    // Neutral optical baseline so Holga 120 Color, 6x6 Mask, and 120 B&W control exact magenta/shadow grading.
    colorMatrix: <double>[
      1.00, 0.00, 0.00, 0, 0,
      0.00, 1.00, 0.00, 0, 0,
      0.00, 0.00, 1.00, 0, 0,
      0.00, 0.00, 0.00, 1, 0,
    ],
    availableLenses: <CameraLens>[
      CameraLens(
        id: 'holga_60_plastic',
        name: '60mm f/8 Plastic',
        focalLength: '60mm',
        description:
            'Lensa plastik 60mm f/8: sweet spot 30% tengah, dreamy radial blur sudut, vignette -62%, CA 2.5–4px, barrel +3.8%.',
        zoomLevel: 1.0,
        make: 'Holga',
        focalLengthMm: 60,
        aperture: 8.0,
        vignetteBoost: 0.18,
        holgaSweetSpotOptics: true,
        chromaticAberration: 0.94,
        barrelDistortion: 0.038,
        halationBoost: 0.14,
      ),
      CameraLens(
        id: 'holga_60_soft',
        name: '60mm Vignette+',
        focalLength: '60mm+',
        description:
            'Masker 6x6 ekstra gelap -68% dengan dreamy tunnel blur, barrel +4.2%, & glow plastik kuat.',
        zoomLevel: 1.25,
        make: 'Holga',
        focalLengthMm: 60,
        aperture: 8.0,
        vignetteBoost: 0.24,
        holgaSweetSpotOptics: true,
        chromaticAberration: 0.98,
        barrelDistortion: 0.042,
        halationBoost: 0.20,
      ),
    ],
  );

  static const List<VintageCamera> cameras = <VintageCamera>[
    canonEos300,
    nikonFm2n,
    contaxG2,
    leicaM6,
    contaxT2,
    olympusMjuII,
    lomoLca,
    fujiQuickSnap,
    polaroid600,
    holga120n,
  ];

  // ---------------------------------------------------------------------------
  // 2A. PRESET FILM LAB KHUSUS CANON EOS 300 (Kodak Gold & Fujifilm C200)
  // ---------------------------------------------------------------------------

  /// EOS 300 Gold 200 (Kodak Gold 200 Lab Print Simulation):
  /// - Black point lifted 15/255 (~0.059), Highlight roll-off 243/255 (~0.953)
  /// - Warm +550K golden cast + subtle Magenta tint (+8)
  /// - Shadow tint: Teal #1A2E2B (13%), Highlight tint: Warm Cream #FFF3D6 (18%)
  /// - Global sat -7% + Vibrance +10%, Skin tone +3° orange & +5% luminance
  static const FilmStock eos300Gold = FilmStock(
    id: 'eos300_gold_200',
    name: 'EOS 300 Gold',
    iso: 200,
    era: 'EOS Kodak 200',
    description:
        'Lab Kodak Gold 2000-an: golden cast hangat + tint magenta tipis, shadow teal #1A2E2B, highlight krem #FFF3D6.',
    accentColorValue: 0xFFE6A82E,
    grainIntensity: 0.24,
    shadowLift: 0.059,
    highlightCeiling: 0.953,
    shadowTintValue: 0xFF1A2E2B,
    highlightTintValue: 0xFFFFF3D6,
    highlightTintStrength: 0.18,
    contrastStrength: 0.16,
    halationStrength: 0.10,
    halationColorValue: 0xFFFF5A1F,
    selectiveHsl: SelectiveHslConfig.canonEos300,
    // Warm (+550K) + slight Magenta tint + gentle -7% global saturation
    colorMatrix: <double>[
      1.04, 0.04, 0.02, 0, 5,
      0.02, 0.97, 0.02, 0, 1,
      0.03, 0.02, 0.89, 0, 2,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  /// EOS 300 Fuji C200 (Fujifilm C200 Lab Print Simulation):
  /// - Black point lifted 16/255 (~0.063), Highlight roll-off 242/255 (~0.949)
  /// - Warm +450K + subtle Green tint (+8)
  /// - Shadow tint: Teal #1A2E2B (14%), Highlight tint: Warm Cream #FFF3D6 (16%)
  static const FilmStock eos300FujiC200 = FilmStock(
    id: 'eos300_fuji_c200',
    name: 'EOS 300 C200',
    iso: 200,
    era: 'EOS Fuji C200',
    description:
        'Lab Fujifilm C200: hangat organik + tint hijau tipis, shadow teal #1A2E2B, highlight kertas analog #FFF3D6.',
    accentColorValue: 0xFF39A86B,
    grainIntensity: 0.26,
    shadowLift: 0.063,
    highlightCeiling: 0.949,
    shadowTintValue: 0xFF1A2E2B,
    highlightTintValue: 0xFFFFF3D6,
    highlightTintStrength: 0.16,
    contrastStrength: 0.17,
    halationStrength: 0.10,
    halationColorValue: 0xFFFF5A1F,
    selectiveHsl: SelectiveHslConfig.canonEos300,
    // Warm (+450K) + subtle Green tint + gentle -7% global saturation
    colorMatrix: <double>[
      1.01, 0.04, 0.02, 0, 4,
      0.02, 1.03, 0.02, 0, 5,
      0.02, 0.03, 0.89, 0, 0,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  static const List<FilmStock> canonEos300Films = <FilmStock>[
    eos300Gold,
    eos300FujiC200,
  ];

  // ---------------------------------------------------------------------------
  // 2B. PRESET KHUSUS NIKON FM2n (Cool-Neutral SIC Color & B&W Yellow Y48)
  // ---------------------------------------------------------------------------

  /// FM2n Color (Nikon SIC Cool-Neutral Look):
  /// - Deep blacks 6/255 (~0.024), crisp metallic highlights 250/255 (~0.980)
  /// - Steep midtone S-curve (+18%), cool-neutral WB, shadow slate #16202A, highlight #FAF8F2
  /// - Rich solid primary saturation (+4%), Greens & Blues shifted slightly toward cyan/teal
  static const FilmStock fm2nColor = FilmStock(
    id: 'fm2n_sic_color',
    name: 'FM2n Color',
    iso: 400,
    era: 'Nikon SIC',
    description:
        'Cool-Neutral Nikkor AI-S: hitam dalam, highlight crisp, shadow slate #16202A, warna primer solid & tajam.',
    accentColorValue: 0xFF38BDF8,
    grainIntensity: 0.26,
    shadowLift: 0.024,
    highlightCeiling: 0.980,
    shadowTintValue: 0xFF16202A,
    highlightTintValue: 0xFFFAF8F2,
    highlightTintStrength: 0.10,
    contrastStrength: 0.38,
    halationStrength: 0.05,
    halationColorValue: 0xFFFAF8F2,
    selectiveHsl: SelectiveHslConfig.nikonFm2n,
    // Cool-neutral balanced WB + rich primary saturation (+4%)
    colorMatrix: <double>[
      1.04, -0.02, -0.01, 0, -2,
      -0.01, 1.04, -0.01, 0, -2,
      -0.01, -0.01, 1.06, 0, -1,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  /// FM2n B&W Y48 (Photojournalist Tri-X + Yellow Y48 Filter Look):
  /// - Channel Mixer: Red 45%, Green 40%, Blue 15% (dramatic skies, smooth skin)
  /// - Deep blacks 5/255 (~0.020), crisp highlights 250/255 (~0.980), high contrast & gritty grain
  static const FilmStock fm2nBwY48 = FilmStock(
    id: 'fm2n_bw_y48',
    name: 'FM2n B&W Y48',
    iso: 400,
    era: 'FM2n Press',
    description:
        'Jurnalis B&W Filter Kuning Y48 (45R/40G/15B): langit dramatis, kulit halus, kontras tegas & gritty grain.',
    accentColorValue: 0xFFE2E8F0,
    grainIntensity: 0.46,
    shadowLift: 0.020,
    highlightCeiling: 0.980,
    shadowTintValue: 0xFF101418,
    highlightTintValue: 0xFFFAF8F2,
    highlightTintStrength: 0.06,
    contrastStrength: 0.46,
    halationStrength: 0.06,
    halationColorValue: 0xFFFFFFFF,
    colorMatrix: <double>[
      0.45, 0.40, 0.15, 0, -4,
      0.45, 0.40, 0.15, 0, -4,
      0.45, 0.40, 0.15, 0, -4,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  static const List<FilmStock> nikonFm2nFilms = <FilmStock>[
    fm2nColor,
    fm2nBwY48,
  ];

  // ---------------------------------------------------------------------------
  // 2C. PRESET KHUSUS CONTAX G2 (Zeiss T* 3D Pop & TLA 200 Direct Flash)
  // ---------------------------------------------------------------------------

  /// G2 Zeiss T* (3D Pop Pro Film Look — Portra 400 / Zeiss T* Coating):
  /// - Clean deep blacks 3.5/255 (~0.014), luminous highlights 252/255 (~0.988)
  /// - Medium S-curve (+12%) paired with Zeiss 3D Pop Clarity (+18%)
  /// - Warm +250K + subtle Magenta (+6), shadow #1E1A18 (6%), highlight #FFF7E8 (12%)
  /// - Rich authoritative primaries (+12% sat) with protected glowing skin tones (-5% sat, +8% lum)
  static const FilmStock g2ZeissPop = FilmStock(
    id: 'contax_g2_zeiss_pop',
    name: 'G2 Zeiss T*',
    iso: 400,
    era: 'Zeiss 3D Pop',
    description:
        '3D Pop khas Carl Zeiss T*: hitam bersih, warna merah & biru dalam, kulit berkilau, & fine grain halus.',
    accentColorValue: 0xFFC5A880,
    grainIntensity: 0.16,
    shadowLift: 0.014,
    highlightCeiling: 0.988,
    shadowTintValue: 0xFF1E1A18,
    highlightTintValue: 0xFFFFF7E8,
    highlightTintStrength: 0.12,
    contrastStrength: 0.24,
    halationStrength: 0.04,
    halationColorValue: 0xFFFFF7E8,
    selectiveHsl: SelectiveHslConfig.contaxG2,
    // +250K subtle creamy warmth + +6 magenta tint + +12% authoritative primary richness
    colorMatrix: <double>[
      1.12, -0.04, -0.02, 0, 2,
      -0.03, 1.07, -0.03, 0, -1,
      -0.02, -0.04, 1.11, 0, 2,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  /// G2 TLA 200 Flash (Direct Flash Editorial Night Look):
  /// - High contrast, crisp specular center illumination + rapid background light fall-off
  /// - Clean deep blacks 3/255 (~0.012), punchy specular highlights 253/255 (~0.992)
  static const FilmStock g2DirectFlash = FilmStock(
    id: 'contax_g2_tla200_flash',
    name: 'G2 TLA 200',
    iso: 800,
    era: 'Direct Flash',
    description:
        'Mode Flash TLA 200: kontras tinggi, kilau tajam di tengah subjek, & latar belakang jatuh gelap cepat.',
    accentColorValue: 0xFFF59E0B,
    grainIntensity: 0.22,
    shadowLift: 0.012,
    highlightCeiling: 0.992,
    shadowTintValue: 0xFF181514,
    highlightTintValue: 0xFFFFFBF2,
    highlightTintStrength: 0.16,
    contrastStrength: 0.42,
    halationStrength: 0.12,
    halationColorValue: 0xFFFFE4C4,
    directFlashStrength: 0.65,
    selectiveHsl: SelectiveHslConfig.contaxG2,
    colorMatrix: <double>[
      1.13, -0.04, -0.02, 0, 0,
      -0.03, 1.09, -0.03, 0, -2,
      -0.02, -0.04, 1.10, 0, -1,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  static const List<FilmStock> contaxG2Films = <FilmStock>[
    g2ZeissPop,
    g2DirectFlash,
  ];

  // ---------------------------------------------------------------------------
  // 2D. PRESET KHUSUS CONTAX T2 (Sonnar 400 Creamy & T2 Direct Flash)
  // ---------------------------------------------------------------------------

  /// T2 Sonnar 400 (Intimate Candid / Party / Night Street Look):
  /// - Soft lifted blacks 8/255 (~0.031), smooth highlight roll-off 246/255 (~0.965)
  /// - Medium-soft S-curve (+9%), warm +350K + flattering magenta (+8)
  /// - Shadow tint #1B2220 (10%), Highlight tint Golden Cream #FFF4DC (15%)
  /// - Glowing skin tones (+3°, -3% sat, +10% lum), golden-white bloom (10%), medium-fine grain
  static const FilmStock t2Sonnar400 = FilmStock(
    id: 'contax_t2_sonnar_400',
    name: 'T2 Sonnar 400',
    iso: 400,
    era: 'T2 Candid',
    description:
        'Sonnar 38mm creamy: hangat intim + magenta flattering, kulit glowing, shadow #1B2220, & bloom emas-putih.',
    accentColorValue: 0xFFE8A87C,
    grainIntensity: 0.26,
    shadowLift: 0.031,
    highlightCeiling: 0.965,
    shadowTintValue: 0xFF1B2220,
    highlightTintValue: 0xFFFFF4DC,
    highlightTintStrength: 0.15,
    contrastStrength: 0.19,
    halationStrength: 0.10,
    halationColorValue: 0xFFFFF0D4,
    selectiveHsl: SelectiveHslConfig.contaxT2,
    // Warm (+350K) + flattering magenta (+8) + rich (+8%) Zeiss T* color
    colorMatrix: <double>[
      1.09, -0.02, 0.00, 0, 4,
      -0.01, 1.02, -0.01, 0, -1,
      0.01, -0.02, 0.99, 0, 2,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  /// T2 Direct Flash (On-Axis Built-In Flash Night / Party Look):
  /// - Radial brightening (+15%) in center subject + fast radial darkening (-30%) toward edges/bg
  /// - Smooth highlight roll-off 246/255 protects faces from blowing out under direct flash
  /// - Medium-fine ISO 800 low-light film grain & warm golden-white flash bloom
  static const FilmStock t2DirectFlash = FilmStock(
    id: 'contax_t2_direct_flash',
    name: 'T2 Direct Flash',
    iso: 800,
    era: 'T2 Flash',
    description:
        'Flash Bawaan T2: sorotan terang +15% di tengah subjek, latar belakang gelap cepat -30%, & kilau kulit creamy.',
    accentColorValue: 0xFFFF6B2B,
    grainIntensity: 0.32,
    shadowLift: 0.027,
    highlightCeiling: 0.965,
    shadowTintValue: 0xFF1B2220,
    highlightTintValue: 0xFFFFF4DC,
    highlightTintStrength: 0.17,
    contrastStrength: 0.28,
    halationStrength: 0.14,
    halationColorValue: 0xFFFFF0D4,
    directFlashStrength: 0.72,
    selectiveHsl: SelectiveHslConfig.contaxT2,
    colorMatrix: <double>[
      1.10, -0.02, 0.00, 0, 3,
      -0.01, 1.03, -0.01, 0, -2,
      0.01, -0.02, 1.00, 0, 1,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  static const List<FilmStock> contaxT2Films = <FilmStock>[
    t2Sonnar400,
    t2DirectFlash,
  ];

  // ---------------------------------------------------------------------------
  // 2E. PRESET KHUSUS OLYMPUS µ[mju:]-II (Superia 400, Overpowered Flash, Seal Leak)
  // ---------------------------------------------------------------------------

  /// Mju-II Superia 400 (1997 Japanese Street Point & Shoot Look):
  /// - Deep punchy blacks 6/255 (~0.0235), crisp flash-safe highlight roll-off 248/255 (~0.9725)
  /// - Aggressive punchy S-curve (+16%), warm-neutral +220K + subtle Fuji green/cyan tint (-3)
  /// - Shadow tint #162420 (12%), Highlight tint #FFF9EB (11%), saturation +10%, crispy medium grain
  static const FilmStock mjuSuperia400 = FilmStock(
    id: 'olympus_mju_superia_400',
    name: 'Mju-II Superia',
    iso: 400,
    era: 'Mju-II Street',
    description:
        'Street Jepang 1997: kontras S-curve punchy +16%, rona Fuji hijau-cyan tipis, shadow #162420, & crispy grain.',
    accentColorValue: 0xFF10B981,
    grainIntensity: 0.34,
    shadowLift: 0.0235,
    highlightCeiling: 0.9725,
    shadowTintValue: 0xFF162420,
    highlightTintValue: 0xFFFFF9EB,
    highlightTintStrength: 0.11,
    contrastStrength: 0.34,
    halationStrength: 0.05,
    halationColorValue: 0xFFFFF9EB,
    selectiveHsl: SelectiveHslConfig.olympusMjuII,
    // Warm-neutral (+220K) + slight Fuji green/cyan tint (-3) + vivid primary saturation (+10%)
    colorMatrix: <double>[
      1.09, -0.04, -0.02, 0, 2,
      -0.02, 1.10, -0.02, 0, 2,
      -0.02, -0.03, 1.06, 0, 0,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  /// Mju-II Overpowered Direct Flash (Signature Flash-Happy 1997 Compact Look):
  /// - Aggressive on-axis center specular flash punch + extreme fall-off dropping background to black
  /// - Steep highlight roll-off (247/255) holds close flash bursts without digital clipping
  /// - Raw, crisp close-flash skin tones + ISO 800 crispy medium grain
  static const FilmStock mjuDirectFlash = FilmStock(
    id: 'olympus_mju_direct_flash',
    name: 'Mju-II Flash',
    iso: 800,
    era: 'Overpowered',
    description:
        'Direct Flash agresif µ[mju:]-II: subjek tengah terang tajam, latar jatuh ke hitam pekat, & grain ISO 800.',
    accentColorValue: 0xFFFF6224,
    grainIntensity: 0.38,
    shadowLift: 0.020,
    highlightCeiling: 0.969,
    shadowTintValue: 0xFF121C19,
    highlightTintValue: 0xFFFFFBF0,
    highlightTintStrength: 0.12,
    contrastStrength: 0.42,
    halationStrength: 0.08,
    halationColorValue: 0xFFFFF9EB,
    directFlashStrength: 0.96,
    selectiveHsl: SelectiveHslConfig.olympusMjuII,
    // Crisp flash-neutral punchy primaries + slightly rawer close-flash skin contrast
    colorMatrix: <double>[
      1.11, -0.04, -0.02, 0, 1,
      -0.02, 1.11, -0.02, 0, 1,
      -0.02, -0.03, 1.08, 0, 0,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  /// Mju-II Barrel Seal Leak (Aging 1997 Rubber Light-Seal Variant):
  /// - Same punchy Mju-II 35mm street chemistry + authentic thin orange-white curved barrel light leak arc
  static const FilmStock mjuSealLeak = FilmStock(
    id: 'olympus_mju_seal_leak',
    name: 'Mju-II Leak',
    iso: 400,
    era: 'Barrel Seal',
    description:
        'Efek karet seal laras µ[mju:]-II tua: kebocoran cahaya lengkung oranye-putih tipis di tepi bingkai.',
    accentColorValue: 0xFFFB923C,
    grainIntensity: 0.36,
    shadowLift: 0.024,
    highlightCeiling: 0.972,
    shadowTintValue: 0xFF162420,
    highlightTintValue: 0xFFFFF9EB,
    highlightTintStrength: 0.12,
    contrastStrength: 0.34,
    halationStrength: 0.06,
    halationColorValue: 0xFFFFE4C4,
    lightLeakBoost: 0.56,
    curvedBarrelLightLeak: true,
    selectiveHsl: SelectiveHslConfig.olympusMjuII,
    colorMatrix: <double>[
      1.09, -0.04, -0.02, 0, 2,
      -0.02, 1.10, -0.02, 0, 2,
      -0.02, -0.03, 1.06, 0, 0,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  static const List<FilmStock> olympusMjuIIFilms = <FilmStock>[
    mjuSuperia400,
    mjuDirectFlash,
    mjuSealLeak,
  ];

  // ---------------------------------------------------------------------------
  // 2F. PRESET KHUSUS LOMO LC-A (X-Pro 400, Redscale Sunset, & Film Door Leak)
  // ---------------------------------------------------------------------------

  /// Lomo X-Pro 400 (Classic Cross-Processed Ektachrome in C-41 Look):
  /// - Crushed blacks 1/255 (~0.004), punchy high whites 253.5/255 (~0.994), steep S-curve (+25%)
  /// - Warm golden highlights (+350K) + experimental Green/Cyan tint (-8)
  /// - Emerald/deep-blue shadows #0D2420 (22%), Golden Yellow highlights #FFE89E (20%)
  /// - High global saturation (+25%) + dramatic dark blue skies (Blue Lum -15%, Sat +20%)
  /// - Chunky medium-coarse organic grain
  static const FilmStock lomoXPro400 = FilmStock(
    id: 'lomo_lca_xpro_400',
    name: 'Lomo X-Pro 400',
    iso: 400,
    era: 'Cross-Process',
    description:
        'Cross-Process klasik C-41: crushed blacks, kontras ekstrem +25%, tint hijau-cyan, langit biru pekat, & chunky grain.',
    accentColorValue: 0xFF059669,
    grainIntensity: 0.44,
    shadowLift: 0.004,
    highlightCeiling: 0.994,
    shadowTintValue: 0xFF0D2420,
    highlightTintValue: 0xFFFFE89E,
    highlightTintStrength: 0.20,
    contrastStrength: 0.52,
    halationStrength: 0.12,
    halationColorValue: 0xFFFFB703,
    selectiveHsl: SelectiveHslConfig.lomoLca,
    // High saturation (+25%) + golden warm highlights + cross-process green/cyan shift (-8)
    colorMatrix: <double>[
      1.20, -0.08, -0.05, 0, -4,
      -0.06, 1.24, -0.05, 0, 2,
      -0.05, -0.05, 1.18, 0, -4,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  /// Lomo Redscale / Sunset (Experimental Magenta +10 & Golden Glow):
  /// - Crushed blacks 1.5/255 (~0.006), punchy whites 254/255 (~0.996), steep S-curve (+24%)
  /// - Warm +450K + strong Magenta shift (+10) for fiery Lomography Redscale/Sunset vibes
  static const FilmStock lomoRedscale = FilmStock(
    id: 'lomo_lca_redscale',
    name: 'Lomo Redscale',
    iso: 400,
    era: 'Sunset +10M',
    description:
        'Eksperimental Redscale/Sunset: tint magenta +10 & emas sore menyala, bayangan zamrud #0D2420, & kontras tajam.',
    accentColorValue: 0xFFEF4444,
    grainIntensity: 0.46,
    shadowLift: 0.006,
    highlightCeiling: 0.996,
    shadowTintValue: 0xFF0D2420,
    highlightTintValue: 0xFFFFE89E,
    highlightTintStrength: 0.22,
    contrastStrength: 0.50,
    halationStrength: 0.18,
    halationColorValue: 0xFFFF4D00,
    selectiveHsl: SelectiveHslConfig.lomoLca,
    // Warm (+450K) + Magenta (+10) + high global Lomography saturation
    colorMatrix: <double>[
      1.28, -0.06, -0.05, 0, 4,
      -0.05, 1.12, -0.05, 0, -6,
      -0.04, -0.07, 1.19, 0, 1,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  /// Lomo Door Leak 800 (Film-Door Seal Light Leak Variant):
  /// - Punchy Lomo Color Negative 800 + fiery red-to-orange (#FF2A00–#FF9900) vertical door light leaks
  static const FilmStock lomoDoorLeak = FilmStock(
    id: 'lomo_lca_door_leak',
    name: 'Lomo Door Leak',
    iso: 800,
    era: 'Red Leak',
    description:
        'Lomo 800 dengan kebocoran celah pintu film: garis vertikal merah-oranye menyala (#FF2A00–#FF9900) & chunky grain.',
    accentColorValue: 0xFFFF5500,
    grainIntensity: 0.48,
    shadowLift: 0.005,
    highlightCeiling: 0.994,
    shadowTintValue: 0xFF0D2420,
    highlightTintValue: 0xFFFFE89E,
    highlightTintStrength: 0.20,
    contrastStrength: 0.52,
    halationStrength: 0.16,
    halationColorValue: 0xFFFF3B00,
    lightLeakBoost: 0.68,
    verticalDoorLightLeak: true,
    selectiveHsl: SelectiveHslConfig.lomoLca,
    colorMatrix: <double>[
      1.23, -0.07, -0.05, 0, -2,
      -0.05, 1.21, -0.05, 0, -1,
      -0.05, -0.06, 1.17, 0, -4,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  static const List<FilmStock> lomoLcaFilms = <FilmStock>[
    lomoXPro400,
    lomoRedscale,
    lomoDoorLeak,
  ];

  // ---------------------------------------------------------------------------
  // 2G. PRESET KHUSUS FUJIFILM QUICKSNAP (QuickSnap 400 & Disposable Flash)
  // ---------------------------------------------------------------------------

  /// QuickSnap 400 (Fujicolor Superia 400 Disposable Minilab Look):
  /// - Heavy milky shadow lift 22/255 (~0.086), soft muted highlight ceiling 240/255 (~0.941)
  /// - Very low S-curve contrast (+3%), strong Green tint (-14), moss-green shadows #1D332A (26%)
  /// - Faint greenish-cream highlights #F4F7E8 (14%), muted pastel saturation (-12%), heavy grain
  static const FilmStock quickSnap400 = FilmStock(
    id: 'fuji_quicksnap_400',
    name: 'QuickSnap 400',
    iso: 400,
    era: 'Fuji Disposable',
    description:
        'Emulsi Fujicolor f/10: bayangan hijau milky #1D332A, kontras rendah, pastel pudar, & heavy organic grain.',
    accentColorValue: 0xFF22C55E,
    grainIntensity: 0.50,
    shadowLift: 0.086,
    highlightCeiling: 0.941,
    shadowTintValue: 0xFF1D332A,
    highlightTintValue: 0xFFF4F7E8,
    highlightTintStrength: 0.14,
    contrastStrength: 0.04,
    halationStrength: 0.14,
    halationColorValue: 0xFFF4F7E8,
    selectiveHsl: SelectiveHslConfig.fujiQuickSnap,
    // Strong Fuji Green tint (-14) + slightly warm (+180K) + muted pastel saturation (-12%)
    colorMatrix: <double>[
      0.92, 0.05, 0.03, 0, 2,
      0.04, 1.03, 0.04, 0, 7,
      0.03, 0.06, 0.87, 0, 1,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  /// QuickSnap Disposable Flash (1–3m Effective Range Built-In Flash Look):
  /// - Bright flat/overexposed center flash hotspot washing subject skin pale
  /// - Background drops quickly into foggy greenish-black mud (#1D332A) with heavy ISO 800 grain
  static const FilmStock quickSnapFlash = FilmStock(
    id: 'fuji_quicksnap_flash',
    name: 'QuickSnap Flash',
    iso: 800,
    era: '1–3m Flash',
    description:
        'Disposable Flash 1–3m: hotspot terang flat di subjek tengah, latar jatuh jadi kabut hijau gelap, & grain kasar.',
    accentColorValue: 0xFF84CC16,
    grainIntensity: 0.54,
    shadowLift: 0.078,
    highlightCeiling: 0.945,
    shadowTintValue: 0xFF1D332A,
    highlightTintValue: 0xFFF4F7E8,
    highlightTintStrength: 0.15,
    contrastStrength: 0.08,
    halationStrength: 0.18,
    halationColorValue: 0xFFF4F7E8,
    directFlashStrength: 0.82,
    selectiveHsl: SelectiveHslConfig.fujiQuickSnap,
    // Slightly cooler/flatter washed-out disposable flash cast
    colorMatrix: <double>[
      0.93, 0.05, 0.03, 0, 4,
      0.04, 1.05, 0.04, 0, 8,
      0.03, 0.06, 0.89, 0, 3,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  static const List<FilmStock> fujiQuickSnapFilms = <FilmStock>[
    quickSnap400,
    quickSnapFlash,
  ];

  // ---------------------------------------------------------------------------
  // 2H. PRESET KHUSUS POLAROID 600 (Warm Flash, Cool Flash, & Opacifier Roller)
  // ---------------------------------------------------------------------------

  /// 600 Warm Flash (Warm Ambient Polaroid 600 Instant Chemistry + Built-in Flash):
  /// - Milky shadow lift 26/255 (~0.102), creamy highlight bloom 247/255 (~0.970)
  /// - Warm golden cast (+500K) + Amber/Magenta (+5) tint, shadow #242E2B, highlight #FFF5D6 (20%)
  /// - Muted pastel saturation (-18%) with turquoise blue skies & soft ISO 640 emulsion grain
  static const FilmStock polaroid600Warm = FilmStock(
    id: 'polaroid_600_warm_flash',
    name: '600 Warm Flash',
    iso: 640,
    era: '600 Warm',
    description:
        'Emulsi Polaroid 600 suhu hangat (+500K, amber/magenta +5) + Built-in Flash creamy & langit turquoise.',
    accentColorValue: 0xFFE6B87A,
    grainIntensity: 0.28,
    shadowLift: 0.102,
    highlightCeiling: 0.970,
    shadowTintValue: 0xFF242E2B,
    highlightTintValue: 0xFFFFF5D6,
    highlightTintStrength: 0.20,
    contrastStrength: 0.05,
    halationStrength: 0.16,
    halationColorValue: 0xFFFFF5D6,
    directFlashStrength: 0.72,
    selectiveHsl: SelectiveHslConfig.polaroid600,
    // Warm (+500K) + subtle Amber/Magenta (+5) + muted pastel saturation (-18%)
    colorMatrix: <double>[
      0.94, 0.07, 0.04, 0, 5,
      0.04, 0.89, 0.05, 0, 2,
      0.04, 0.07, 0.80, 0, 3,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  /// 600 Cool Flash (Cool Ambient Polaroid 600 Chemistry + Built-in Flash):
  /// - Milky shadow lift 27/255 (~0.106), highlight ceiling 247/255 (~0.970)
  /// - Warm instant base (+360K) shifted toward cool Green (-5) tint for crisp 90s indoor/winter look
  static const FilmStock polaroid600Cool = FilmStock(
    id: 'polaroid_600_cool_flash',
    name: '600 Cool Flash',
    iso: 640,
    era: '600 Cool',
    description:
        'Emulsi Polaroid 600 suhu dingin (tint hijau -5) + Built-in Flash, shadow #242E2B & pastel lembut.',
    accentColorValue: 0xFF67B3A3,
    grainIntensity: 0.30,
    shadowLift: 0.106,
    highlightCeiling: 0.970,
    shadowTintValue: 0xFF242E2B,
    highlightTintValue: 0xFFFFF5D6,
    highlightTintStrength: 0.19,
    contrastStrength: 0.05,
    halationStrength: 0.16,
    halationColorValue: 0xFFF2F7EC,
    directFlashStrength: 0.72,
    selectiveHsl: SelectiveHslConfig.polaroid600,
    // Warm instant base (+360K) + cool Green (-5) ambient shift + pastel (-18%)
    colorMatrix: <double>[
      0.89, 0.07, 0.04, 0, 2,
      0.04, 0.94, 0.05, 0, 5,
      0.04, 0.08, 0.82, 0, 3,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  /// 600 Opacifier (Vintage Polaroid 600 with Roller Marks & Blue-White Opacification Fog):
  /// - Adds subtle horizontal roller pressure bands & top-corner opacification chemical streaks
  static const FilmStock polaroid600Opacifier = FilmStock(
    id: 'polaroid_600_opacifier',
    name: '600 Opacifier',
    iso: 640,
    era: 'Roller Pod',
    description:
        'Artefak kimia 600: garis halus tekanan roller horizontal & kabut biru-putih opacifier di sudut atas.',
    accentColorValue: 0xFF7FA6B8,
    grainIntensity: 0.32,
    shadowLift: 0.105,
    highlightCeiling: 0.968,
    shadowTintValue: 0xFF242E2B,
    highlightTintValue: 0xFFFFF5D6,
    highlightTintStrength: 0.21,
    contrastStrength: 0.04,
    halationStrength: 0.18,
    halationColorValue: 0xFFEAF4F8,
    directFlashStrength: 0.68,
    polaroidChemistryArtifacts: true,
    selectiveHsl: SelectiveHslConfig.polaroid600,
    colorMatrix: <double>[
      0.92, 0.07, 0.04, 0, 4,
      0.04, 0.91, 0.05, 0, 3,
      0.04, 0.08, 0.82, 0, 4,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  static const List<FilmStock> polaroid600Films = <FilmStock>[
    polaroid600Warm,
    polaroid600Cool,
    polaroid600Opacifier,
  ];

  // ---------------------------------------------------------------------------
  // 2I. PRESET KHUSUS HOLGA 120N (120 Color, 6x6 Rough Mask, & 120 HP5 B&W)
  // ---------------------------------------------------------------------------

  /// Holga 120 Color (Medium Format 120 Lo-Fi Color Negative Look):
  /// - Shadow lift 13/255 (~0.051), soft highlight bloom 244/255 (~0.957), medium S-curve (+12%)
  /// - Warm (+350K) + internal plastic-body Magenta (+8), deep purple shadow #211B29, cream highlight #FFF2D2
  /// - Fine-to-medium 120 medium-format grain (finer than 35mm Lomo/QuickSnap) + red-orange gaffer-tape leaks
  static const FilmStock holga120Color = FilmStock(
    id: 'holga_120_color',
    name: 'Holga 120 Color',
    iso: 400,
    era: '120 Lo-Fi',
    description:
        'Medium format 120: hangat + magenta bodi plastik, bayangan ungu #211B29, leak #FF3300–#FF8800, & fine 120 grain.',
    accentColorValue: 0xFFA855F7,
    grainIntensity: 0.22,
    shadowLift: 0.051,
    highlightCeiling: 0.957,
    shadowTintValue: 0xFF211B29,
    highlightTintValue: 0xFFFFF2D2,
    highlightTintStrength: 0.17,
    contrastStrength: 0.24,
    halationStrength: 0.18,
    halationColorValue: 0xFFFF8800,
    verticalDoorLightLeak: true,
    selectiveHsl: SelectiveHslConfig.holga120n,
    // Warm (+350K) + Magenta (+8) + rich center saturation (+8%)
    colorMatrix: <double>[
      1.09, -0.02, 0.01, 0, 3,
      -0.02, 1.01, -0.01, 0, -2,
      0.02, -0.02, 1.04, 0, 2,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  /// Holga 6x6 Mask (Full-Frame 120 Color + Rough Asymmetric Plastic Film-Gate Border):
  /// - Same 120 Color medium-format chemistry framed inside a rough hand-cut 6x6 black film gate mask
  static const FilmStock holga6x6Mask = FilmStock(
    id: 'holga_120_6x6_mask',
    name: 'Holga 6x6 Mask',
    iso: 400,
    era: 'Film Gate',
    description:
        'Full-frame 6x6 dengan bingkai hitam masker film kasar & tidak simetris khas cetakan negatif Holga 120N.',
    accentColorValue: 0xFFFF5500,
    grainIntensity: 0.23,
    shadowLift: 0.051,
    highlightCeiling: 0.957,
    shadowTintValue: 0xFF211B29,
    highlightTintValue: 0xFFFFF2D2,
    highlightTintStrength: 0.17,
    contrastStrength: 0.25,
    halationStrength: 0.18,
    halationColorValue: 0xFFFF6600,
    verticalDoorLightLeak: true,
    roughFilmMaskBorder: true,
    selectiveHsl: SelectiveHslConfig.holga120n,
    colorMatrix: <double>[
      1.09, -0.02, 0.01, 0, 3,
      -0.02, 1.01, -0.01, 0, -2,
      0.02, -0.02, 1.04, 0, 2,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  /// Holga 120 B&W (Ilford HP5 Plus 120 Medium Format Monochrome + Rough 6x6 Mask):
  /// - Fine-medium 120 silver grain, soft blooming highlights 244/255, lifted deep shadows 13/255
  static const FilmStock holga120Bw = FilmStock(
    id: 'holga_120_hp5_bw',
    name: 'Holga 120 B&W',
    iso: 400,
    era: '120 HP5',
    description:
        'Ilford HP5 120 hitam-putih: vignette melingkar ekstrem, sweet-spot dreamy, masker 6x6 kasar, & fine 120 grain.',
    accentColorValue: 0xFFCBD5E1,
    grainIntensity: 0.28,
    shadowLift: 0.051,
    highlightCeiling: 0.957,
    shadowTintValue: 0xFF1A181F,
    highlightTintValue: 0xFFF5F3EE,
    highlightTintStrength: 0.10,
    contrastStrength: 0.28,
    halationStrength: 0.14,
    halationColorValue: 0xFFFFFFFF,
    roughFilmMaskBorder: true,
    colorMatrix: <double>[
      0.34, 0.54, 0.12, 0, 0,
      0.34, 0.54, 0.12, 0, 0,
      0.34, 0.54, 0.12, 0, 0,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  static const List<FilmStock> holga120nFilms = <FilmStock>[
    holga120Color,
    holga6x6Mask,
    holga120Bw,
  ];

  // ---------------------------------------------------------------------------
  // 2B. 3 VARIAN PRESET KHUSUS LEICA M6 (Classic / Night / Monochrome)
  // ---------------------------------------------------------------------------

  /// M6 Classic (Moody Daylight / Street Portra Look):
  /// - Faded black point 0.05, compressed highlight 0.94, moody exposure (-0.3 EV)
  /// - Subtle film yellow warmth + gentle magenta with cool slate-charcoal shadows
  /// - Selective HSL: deep earthy emerald greens (-38% sat), calm overcast blues (-22% sat)
  static const FilmStock m6Classic = FilmStock(
    id: 'leica_m6_classic',
    name: 'M6 Classic',
    iso: 400,
    era: 'M6 Moody',
    description:
        'Moody Daylight: bayangan slate-charcoal, exposure agak gelap dengan rona kuning film lembut & hijau earthy.',
    accentColorValue: 0xFF8C4A42,
    grainIntensity: 0.28,
    shadowLift: 0.05,
    highlightCeiling: 0.94,
    shadowTintValue: 0xFF14181C,
    highlightTintValue: 0xFFE8DFC4,
    highlightTintStrength: 0.14,
    contrastStrength: 0.25,
    halationStrength: 0.22,
    halationColorValue: 0xFFFF3E22,
    selectiveHsl: SelectiveHslConfig.leicaM6Daylight,
    colorMatrix: <double>[
      0.92, 0.04, 0.01, 0, -11,
      0.02, 0.90, 0.01, 0, -11,
      0.02, 0.02, 0.81, 0, -13,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  /// M6 Night (CineStill 800T Look):
  /// - Deep gloomy tungsten/cyan shadows & cool mood
  /// - Punchier S-curve + strong Red-channel halation on streetlights
  static const FilmStock m6Night = FilmStock(
    id: 'leica_m6_night',
    name: 'M6 Night',
    iso: 800,
    era: 'M6 800T',
    description:
        'CineStill 800T Look: malam tungsten/cyan dalam, kontras tegas, & halation merah kuat di lampu.',
    accentColorValue: 0xFF0EA5E9,
    grainIntensity: 0.40,
    shadowLift: 0.045,
    highlightCeiling: 0.94,
    shadowTintValue: 0xFF061B29,
    highlightTintValue: 0xFFE8C5A0,
    highlightTintStrength: 0.16,
    contrastStrength: 0.38,
    halationStrength: 0.74,
    halationColorValue: 0xFFFF2012,
    selectiveHsl: SelectiveHslConfig.leicaM6Night,
    colorMatrix: <double>[
      0.86, 0.01, 0.05, 0, -9,
      0.00, 0.94, 0.07, 0, -5,
      0.03, 0.10, 1.12, 0, 8,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  /// M6 Monochrome (Ilford HP5 Look):
  /// - Moody medium-contrast silver gelatin B&W with deep charcoal midtones
  static const FilmStock m6Monochrome = FilmStock(
    id: 'leica_m6_monochrome',
    name: 'M6 Monochrome',
    iso: 400,
    era: 'M6 HP5 B&W',
    description: 'Ilford HP5 Look: hitam-putih moody charcoal, rentang dinamis luas, & grain analog tegas.',
    accentColorValue: 0xFF94A3B8,
    grainIntensity: 0.50,
    shadowLift: 0.052,
    highlightCeiling: 0.94,
    shadowTintValue: 0xFF151719,
    highlightTintValue: 0xFFEBE8E1,
    highlightTintStrength: 0.06,
    contrastStrength: 0.32,
    halationStrength: 0.18,
    halationColorValue: 0xFFE5E2DC,
    colorMatrix: <double>[
      0.28,
      0.56,
      0.10,
      0,
      -10,
      0.28,
      0.56,
      0.10,
      0,
      -10,
      0.28,
      0.56,
      0.10,
      0,
      -10,
      0.00,
      0.00,
      0.00,
      1,
      0,
    ],
  );

  static const List<FilmStock> leicaM6Films = <FilmStock>[
    m6Classic,
    m6Night,
    m6Monochrome,
  ];

  // ---------------------------------------------------------------------------
  // 2B. PRESET FILM POPULER ERA 90an–2000an (12 film stock dengan kimia film nyata)
  // ---------------------------------------------------------------------------

  static const FilmStock kodakGold200 = FilmStock(
    id: 'kodak_gold_200',
    name: 'Kodak Gold 200',
    iso: 200,
    era: '90s Classic',
    description:
        'Keemasan hangat nostalgia, shadow cokelat lembut, highlight krem.',
    accentColorValue: 0xFFE6A82E,
    grainIntensity: 0.28,
    shadowLift: 0.13,
    shadowTintValue: 0xFF2B1F11,
    highlightTintValue: 0xFFFFDF9E,
    highlightTintStrength: 0.24,
    contrastStrength: 0.28,
    halationStrength: 0.22,
    halationColorValue: 0xFFFF7A26,
    colorMatrix: <double>[
      1.16,
      0.08,
      -0.02,
      0,
      10,
      0.02,
      1.04,
      -0.02,
      0,
      5,
      -0.02,
      0.00,
      0.78,
      0,
      -2,
      0.00,
      0.00,
      0.00,
      1,
      0,
    ],
  );

  static const FilmStock fujiSuperia400 = FilmStock(
    id: 'fuji_superia_400',
    name: 'Superia X-TRA 400',
    iso: 400,
    era: 'Late 90s',
    description: 'Shadow hijau zamrud khas Fuji 90an, highlight krem-magenta.',
    accentColorValue: 0xFF39A86B,
    grainIntensity: 0.36,
    shadowLift: 0.15,
    shadowTintValue: 0xFF102E21,
    highlightTintValue: 0xFFFFE6F0,
    highlightTintStrength: 0.18,
    contrastStrength: 0.26,
    halationStrength: 0.18,
    halationColorValue: 0xFFFF7C5C,
    colorMatrix: <double>[
      0.95,
      0.02,
      0.06,
      0,
      2,
      -0.02,
      1.14,
      0.04,
      0,
      10,
      0.02,
      0.06,
      0.98,
      0,
      4,
      0.00,
      0.00,
      0.00,
      1,
      0,
    ],
  );

  static const FilmStock kodakColorPlus200 = FilmStock(
    id: 'kodak_colorplus_200',
    name: 'ColorPlus 200',
    iso: 200,
    era: '90s–00s',
    description: 'Amber pudar hangat, shadow matte lembut ala album foto lama.',
    accentColorValue: 0xFFD97736,
    grainIntensity: 0.32,
    shadowLift: 0.18,
    shadowTintValue: 0xFF332316,
    highlightTintValue: 0xFFFFD8A8,
    highlightTintStrength: 0.26,
    contrastStrength: 0.18,
    halationStrength: 0.22,
    halationColorValue: 0xFFFF8033,
    colorMatrix: <double>[
      1.08,
      0.08,
      0.00,
      0,
      14,
      0.03,
      0.98,
      0.00,
      0,
      9,
      0.00,
      0.03,
      0.80,
      0,
      6,
      0.00,
      0.00,
      0.00,
      1,
      0,
    ],
  );

  static const FilmStock kodakUltramax400 = FilmStock(
    id: 'kodak_ultramax_400',
    name: 'Ultramax 400',
    iso: 400,
    era: '2000s Hit',
    description: 'Biru & kuning punchy kontras tinggi khas kamera 2000an.',
    accentColorValue: 0xFFF2B705,
    grainIntensity: 0.38,
    shadowLift: 0.10,
    shadowTintValue: 0xFF142130,
    highlightTintValue: 0xFFFFEAAD,
    highlightTintStrength: 0.22,
    contrastStrength: 0.36,
    halationStrength: 0.18,
    halationColorValue: 0xFFFF6E24,
    colorMatrix: <double>[
      1.18,
      0.02,
      -0.04,
      0,
      2,
      -0.02,
      1.08,
      -0.02,
      0,
      0,
      -0.04,
      0.02,
      1.16,
      0,
      4,
      0.00,
      0.00,
      0.00,
      1,
      0,
    ],
  );

  static const FilmStock agfaVista200 = FilmStock(
    id: 'agfa_vista_200',
    name: 'Agfa Vista 200',
    iso: 200,
    era: '2000s',
    description: 'Merah menyala & kontras dramatis khas awal 2000an.',
    accentColorValue: 0xFFE04848,
    grainIntensity: 0.34,
    shadowLift: 0.12,
    shadowTintValue: 0xFF2B141D,
    highlightTintValue: 0xFFFFDFD6,
    highlightTintStrength: 0.20,
    contrastStrength: 0.34,
    halationStrength: 0.26,
    halationColorValue: 0xFFFF4238,
    colorMatrix: <double>[
      1.24,
      0.02,
      0.06,
      0,
      4,
      -0.02,
      0.98,
      0.00,
      0,
      -2,
      0.04,
      -0.02,
      1.00,
      0,
      4,
      0.00,
      0.00,
      0.00,
      1,
      0,
    ],
  );

  static const FilmStock kodakPortra400 = FilmStock(
    id: 'kodak_portra_400',
    name: 'Portra 400NC',
    iso: 400,
    era: '1998 Pro',
    description:
        'Skin tone creamy pastel, highlight lembut, matte modern-analog.',
    accentColorValue: 0xFFD9A384,
    grainIntensity: 0.22,
    shadowLift: 0.16,
    shadowTintValue: 0xFF29211B,
    highlightTintValue: 0xFFFFECD9,
    highlightTintStrength: 0.20,
    contrastStrength: 0.16,
    halationStrength: 0.18,
    halationColorValue: 0xFFFFA06B,
    colorMatrix: <double>[
      1.04,
      0.06,
      0.00,
      0,
      12,
      0.02,
      1.00,
      0.02,
      0,
      10,
      0.02,
      0.03,
      0.90,
      0,
      12,
      0.00,
      0.00,
      0.00,
      1,
      0,
    ],
  );

  static const FilmStock fujiPro400H = FilmStock(
    id: 'fuji_pro_400h',
    name: 'Pro 400H',
    iso: 400,
    era: '2000s Pro',
    description: 'Pastel sejuk cyan-mint dengan highlight terang & bersih.',
    accentColorValue: 0xFF63B8A6,
    grainIntensity: 0.22,
    shadowLift: 0.17,
    shadowTintValue: 0xFF142A2B,
    highlightTintValue: 0xFFEBFBF7,
    highlightTintStrength: 0.22,
    contrastStrength: 0.16,
    halationStrength: 0.16,
    halationColorValue: 0xFF9DF2E3,
    colorMatrix: <double>[
      0.93,
      0.04,
      0.03,
      0,
      14,
      0.02,
      1.06,
      0.04,
      0,
      12,
      0.02,
      0.06,
      1.05,
      0,
      16,
      0.00,
      0.00,
      0.00,
      1,
      0,
    ],
  );

  static const FilmStock fujiVelvia50 = FilmStock(
    id: 'fuji_velvia_50',
    name: 'Velvia 50',
    iso: 50,
    era: '90s Slide',
    description: 'Film slide super vivid, shadow dalam, magenta & hijau kaya.',
    accentColorValue: 0xFF8B5CF6,
    grainIntensity: 0.12,
    shadowLift: 0.05,
    shadowTintValue: 0xFF1B102E,
    highlightTintValue: 0xFFFFF0D4,
    highlightTintStrength: 0.16,
    contrastStrength: 0.48,
    halationStrength: 0.14,
    halationColorValue: 0xFFFF5E7E,
    colorMatrix: <double>[
      1.30,
      -0.09,
      0.04,
      0,
      -14,
      -0.06,
      1.26,
      -0.04,
      0,
      -10,
      0.04,
      -0.06,
      1.24,
      0,
      -8,
      0.00,
      0.00,
      0.00,
      1,
      0,
    ],
  );

  static const FilmStock kodakEktachrome100 = FilmStock(
    id: 'kodak_ektachrome_100',
    name: 'Ektachrome E100',
    iso: 100,
    era: '90s Slide',
    description: 'Slide positif sejuk kebiruan jernih ala majalah 90an.',
    accentColorValue: 0xFF3B82F6,
    grainIntensity: 0.16,
    shadowLift: 0.08,
    shadowTintValue: 0xFF0E1D38,
    highlightTintValue: 0xFFE6F2FF,
    highlightTintStrength: 0.20,
    contrastStrength: 0.36,
    halationStrength: 0.14,
    halationColorValue: 0xFF7CB8FF,
    colorMatrix: <double>[
      1.00,
      -0.03,
      0.00,
      0,
      -4,
      0.00,
      1.05,
      0.03,
      0,
      0,
      0.00,
      0.04,
      1.20,
      0,
      10,
      0.00,
      0.00,
      0.00,
      1,
      0,
    ],
  );

  static const FilmStock cinestill800T = FilmStock(
    id: 'cinestill_800t',
    name: 'CineStill 800T',
    iso: 800,
    era: 'Night Tungsten',
    description: 'Shadow cyan-biru sinematik + red halation di sekitar lampu.',
    accentColorValue: 0xFF0EA5E9,
    grainIntensity: 0.42,
    shadowLift: 0.14,
    shadowTintValue: 0xFF072536,
    highlightTintValue: 0xFFFFC28A,
    highlightTintStrength: 0.24,
    contrastStrength: 0.34,
    halationStrength: 0.62,
    halationColorValue: 0xFFFF361C,
    colorMatrix: <double>[
      0.92,
      -0.02,
      0.06,
      0,
      -6,
      0.00,
      1.04,
      0.08,
      0,
      4,
      0.04,
      0.12,
      1.24,
      0,
      18,
      0.00,
      0.00,
      0.00,
      1,
      0,
    ],
  );

  static const FilmStock ilfordHp5Plus = FilmStock(
    id: 'ilford_hp5_400',
    name: 'Ilford HP5 400',
    iso: 400,
    era: '90s B&W',
    description: 'Hitam-putih silver gelatin klasik 90an dengan shadow matte.',
    accentColorValue: 0xFFB0B5BA,
    grainIntensity: 0.48,
    shadowLift: 0.14,
    shadowTintValue: 0xFF1F1E1C,
    highlightTintValue: 0xFFF5F1E8,
    highlightTintStrength: 0.12,
    contrastStrength: 0.34,
    halationStrength: 0.18,
    halationColorValue: 0xFFEAE6DC,
    colorMatrix: <double>[
      0.32,
      0.60,
      0.10,
      0,
      -8,
      0.32,
      0.60,
      0.10,
      0,
      -8,
      0.32,
      0.60,
      0.10,
      0,
      -8,
      0.00,
      0.00,
      0.00,
      1,
      0,
    ],
  );

  static const FilmStock kodakTriX400 = FilmStock(
    id: 'kodak_trix_400',
    name: 'Kodak Tri-X 400',
    iso: 400,
    era: 'Press B&W',
    description: 'Hitam-putih kontras keras gritty ala jurnalis jalanan 90an.',
    accentColorValue: 0xFFE5E7EB,
    grainIntensity: 0.56,
    shadowLift: 0.08,
    shadowTintValue: 0xFF121212,
    highlightTintValue: 0xFFFFFFFF,
    highlightTintStrength: 0.08,
    contrastStrength: 0.54,
    halationStrength: 0.20,
    halationColorValue: 0xFFFFFFFF,
    colorMatrix: <double>[
      0.40,
      0.70,
      0.12,
      0,
      -28,
      0.40,
      0.70,
      0.12,
      0,
      -28,
      0.40,
      0.70,
      0.12,
      0,
      -28,
      0.00,
      0.00,
      0.00,
      1,
      0,
    ],
  );

  static const List<FilmStock> films = <FilmStock>[
    kodakGold200,
    fujiSuperia400,
    kodakColorPlus200,
    kodakUltramax400,
    agfaVista200,
    kodakPortra400,
    fujiPro400H,
    fujiVelvia50,
    kodakEktachrome100,
    cinestill800T,
    ilfordHp5Plus,
    kodakTriX400,
  ];

  // ---------------------------------------------------------------------------
  // 3. CAMCORDER JADUL KHUSUS MODE VIDEO (Era 90an–2000an)
  // ---------------------------------------------------------------------------

  static const VintageCamera sonyHandycamHi8 = VintageCamera(
    id: 'sony_handycam_hi8',
    make: 'Sony',
    name: 'Handycam Hi8',
    era: '1996',
    typeLabel: 'Hi8 4:3',
    description:
        'Camcorder 4:3 90an: 400 TVL lembut, CCD bloom, chroma bleed merah-oranye, interlaced 480i, Sony OSD, & optical zoom 20x.',
    frameRatio: 4 / 3,
    baseVignette: 0.16,
    scanlineIntensity: 0.30,
    chromaBleedIntensity: 0.48,
    useSonyOsd: true,
    isCamcorder: true,
    defaultDateStamp: true,
    dateStampColorValue: 0xFFF2F6EC,
    // Neutral optical baseline so Hi8 Tape 90s & Hi8 Tracking LP control exact warm muted low-DR tone.
    colorMatrix: <double>[
      1.00, 0.00, 0.00, 0, 0,
      0.00, 1.00, 0.00, 0, 0,
      0.00, 0.00, 1.00, 0, 0,
      0.00, 0.00, 0.00, 1, 0,
    ],
    availableLenses: <CameraLens>[
      CameraLens(
        id: 'hi8_wide_36',
        name: 'Hi8 Home 36mm',
        focalLength: '36mm',
        description:
            'Sudut pandang agak sempit (crop 1.15x) khas found-footage & dokumenter rumahan 90an, 400 TVL lembut.',
        zoomLevel: 1.15,
        make: 'Sony',
        focalLengthMm: 36,
        aperture: 1.8,
        vignetteBoost: 0.08,
        softness: 0.34,
        chromaticAberration: 0.24,
        halationBoost: 0.22,
      ),
      CameraLens(
        id: 'hi8_std_54',
        name: 'Hi8 Zoom 3x',
        focalLength: '54mm',
        description:
            'Zoom menengah Handycam untuk rekaman keluarga & kulit lembut tanpa pori digital tajam.',
        zoomLevel: 1.8,
        make: 'Sony',
        focalLengthMm: 54,
        aperture: 2.0,
        vignetteBoost: 0.07,
        softness: 0.36,
        chromaticAberration: 0.22,
        halationBoost: 0.20,
      ),
      CameraLens(
        id: 'hi8_tele_10x',
        name: 'Hi8 Optical 10x',
        focalLength: '180mm',
        description:
            'Optical zoom jauh 10x khas Sony Handycam CCD untuk dokumenter intim jarak jauh.',
        zoomLevel: 4.0,
        make: 'Sony',
        focalLengthMm: 180,
        aperture: 2.6,
        vignetteBoost: 0.09,
        softness: 0.40,
        chromaticAberration: 0.26,
        halationBoost: 0.22,
      ),
      CameraLens(
        id: 'hi8_tele_20x',
        name: 'Hi8 Optical 20x',
        focalLength: '360mm',
        description:
            'Tele ekstrem 20x Handycam era 90an dengan crop rapat, CCD bloom, & nuansa found footage.',
        zoomLevel: 6.0,
        make: 'Sony',
        focalLengthMm: 360,
        aperture: 2.8,
        vignetteBoost: 0.12,
        softness: 0.44,
        chromaticAberration: 0.30,
        halationBoost: 0.24,
      ),
    ],
  );

  static const VintageCamera panasonicVhsC = VintageCamera(
    id: 'panasonic_vhsc',
    make: 'Panasonic',
    name: 'Panasonic VHS-C',
    era: '1992',
    typeLabel: 'VHS 4:3',
    description:
        'Palmcorder VHS-C 240 TVL: golden-amber & magenta, chroma bleed kuat, head-switching jitter, & Panasonic OSD.',
    frameRatio: 4 / 3,
    baseVignette: 0.16,
    lightLeakIntensity: 0.12,
    scanlineIntensity: 0.44,
    chromaBleedIntensity: 0.72,
    usePanasonicOsd: true,
    isCamcorder: true,
    defaultDateStamp: true,
    dateStampColorValue: 0xFFFFF0A8,
    // Neutral optical baseline so VHS SP Tape & VHS SLP Tape apply exact golden-amber + magenta grading cleanly.
    colorMatrix: <double>[
      1.00, 0.00, 0.00, 0, 0,
      0.00, 1.00, 0.00, 0, 0,
      0.00, 0.00, 1.00, 0, 0,
      0.00, 0.00, 0.00, 1, 0,
    ],
    availableLenses: <CameraLens>[
      CameraLens(
        id: 'vhs_wide',
        name: 'Palmcorder 32mm',
        focalLength: '32mm',
        description:
            'Lensa zoom VHS-C 240 TVL lembut (-30% ketajaman) dengan pinggiran CA ungu/hijau khas Palmcorder.',
        zoomLevel: 1.0,
        make: 'Panasonic',
        focalLengthMm: 32,
        aperture: 1.6,
        vignetteBoost: 0.06,
        softness: 0.62,
        chromaticAberration: 0.46,
        halationBoost: 0.24,
      ),
      CameraLens(
        id: 'vhs_zoom',
        name: 'Palmcorder 4x',
        focalLength: '60mm',
        description:
            'Zoom menengah pita VHS-C dengan highlight cepat bloom & softness analog 240 TVL.',
        zoomLevel: 2.0,
        make: 'Panasonic',
        focalLengthMm: 60,
        aperture: 2.2,
        vignetteBoost: 0.09,
        softness: 0.66,
        chromaticAberration: 0.48,
        halationBoost: 0.26,
      ),
      CameraLens(
        id: 'vhs_max_zoom',
        name: 'Palmcorder 12x',
        focalLength: '180mm',
        description:
            'Zoom maksimal Palmcorder dengan vignetting sudut tipis (-30%) & CA pinggir ungu-hijau.',
        zoomLevel: 4.5,
        make: 'Panasonic',
        focalLengthMm: 180,
        aperture: 2.8,
        vignetteBoost: 0.14,
        softness: 0.70,
        chromaticAberration: 0.52,
        halationBoost: 0.28,
      ),
    ],
  );

  static const VintageCamera sonyVx1000 = VintageCamera(
    id: 'sony_vx1000',
    make: 'Sony',
    name: 'Sony DCR-VX1000',
    era: '1995',
    typeLabel: 'MiniDV 4:3',
    description:
        'Legenda skate 3CCD 4:3: cool teal-blue, kontras tinggi, Unsharp Mask +30%, CCD vertical smear, & MK1 Death Lens.',
    frameRatio: 4 / 3,
    baseVignette: 0.14,
    scanlineIntensity: 0.08,
    chromaBleedIntensity: 0.0,
    ccdVerticalSmear: true,
    isCamcorder: true,
    defaultDateStamp: false,
    // Neutral 3CCD baseline so MiniDV 3CCD & VX1000 Night 60i control exact cool/teal-blue punch cleanly.
    colorMatrix: <double>[
      1.00, 0.00, 0.00, 0, 0,
      0.00, 1.00, 0.00, 0, 0,
      0.00, 0.00, 1.00, 0, 0,
      0.00, 0.00, 0.00, 1, 0,
    ],
    availableLenses: <CameraLens>[
      CameraLens(
        id: 'vx1000_mk1_fisheye',
        name: 'Century MK1 Fisheye',
        focalLength: '18mm',
        description:
            'Century Optics MK1 Death Lens: barrel fisheye +40%, vignette lingkaran hitam pekat, & ketajaman 3CCD +30%.',
        zoomLevel: 1.0,
        make: 'Century Optics',
        focalLengthMm: 18,
        aperture: 1.6,
        vignetteBoost: 0.62,
        clarityBoost: 0.34,
        chromaticAberration: 0.22,
        barrelDistortion: 0.40,
      ),
      CameraLens(
        id: 'vx1000_std',
        name: '3CCD Standard 42mm',
        focalLength: '42mm',
        description:
            'Lensa bawaan Sony 3CCD 4:3 tanpa fisheye: kontras tegas, edge sharpening digital +30%, & tanpa bleed.',
        zoomLevel: 1.4,
        make: 'Sony',
        focalLengthMm: 42,
        aperture: 1.6,
        vignetteBoost: 0.04,
        clarityBoost: 0.32,
        chromaticAberration: 0.08,
      ),
      CameraLens(
        id: 'vx1000_tele',
        name: '3CCD Tele 80mm',
        focalLength: '80mm',
        description:
            'Zoom optik 3CCD tajam untuk long-lens skate tracking shot 60fps.',
        zoomLevel: 2.4,
        make: 'Sony',
        focalLengthMm: 80,
        aperture: 2.4,
        vignetteBoost: 0.04,
        clarityBoost: 0.30,
        chromaticAberration: 0.08,
      ),
    ],
  );

  static const VintageCamera canonXl1 = VintageCamera(
    id: 'canon_xl1',
    make: 'Canon',
    name: 'Canon XL1',
    era: '1998',
    typeLabel: 'Cine DV 4:3',
    description:
        'Indie cinema 3CCD Pixel Shift: warna hangat Canon, highlight lembut, Frame Mode motion blur, & opsi 16:9 letterbox.',
    frameRatio: 4 / 3,
    baseVignette: 0.14,
    scanlineIntensity: 0.0,
    chromaBleedIntensity: 0.0,
    frameModeMotionBlur: true,
    isCamcorder: true,
    defaultDateStamp: false,
    // Neutral Pixel Shift baseline so XL1 Frame 30p & XL1 16:9 Matte control exact Canon color science cleanly.
    colorMatrix: <double>[
      1.00, 0.00, 0.00, 0, 0,
      0.00, 1.00, 0.00, 0, 0,
      0.00, 0.00, 1.00, 0, 0,
      0.00, 0.00, 0.00, 1, 0,
    ],
    availableLenses: <CameraLens>[
      CameraLens(
        id: 'xl1_wide',
        name: 'XL 16x IS Wide',
        focalLength: '28mm',
        description:
            'Lensa XL-Mount 16x IS organik: lembut tanpa oversharpening digital & warm bloom halus 10%.',
        zoomLevel: 1.0,
        make: 'Canon',
        focalLengthMm: 28,
        aperture: 1.6,
        vignetteBoost: 0.06,
        softness: 0.18,
        halationBoost: 0.06,
      ),
      CameraLens(
        id: 'xl1_cine_50',
        name: 'XL 50mm Cine',
        focalLength: '50mm',
        description:
            'Focal standar film indie 16mm look dengan highlight roll-off lembut & skin tone natural.',
        zoomLevel: 1.8,
        make: 'Canon',
        focalLengthMm: 50,
        aperture: 1.8,
        vignetteBoost: 0.06,
        softness: 0.20,
        halationBoost: 0.08,
      ),
      CameraLens(
        id: 'xl1_tele_85',
        name: 'XL 16x IS Tele',
        focalLength: '180mm',
        description:
            'Zoom telefoto optik 16x IS dengan kompresi bokeh sinematik & pendaran lampu hangat.',
        zoomLevel: 4.5,
        make: 'Canon',
        focalLengthMm: 180,
        aperture: 2.6,
        vignetteBoost: 0.08,
        softness: 0.22,
        halationBoost: 0.08,
      ),
    ],
  );

  static const VintageCamera super8Cine = VintageCamera(
    id: 'super8_cine',
    make: 'Kodak',
    name: 'Super 8mm Cine',
    era: 'Classic 8mm',
    typeLabel: 'Super 8 4:3',
    description:
        'Film seluloid 8mm 4:3: gate weave, flicker ±3%, red halation, chunky grain, debu/goresan, & sprocket mask kiri.',
    frameRatio: 4 / 3,
    baseVignette: 0.24,
    lightLeakIntensity: 0.24,
    scanlineIntensity: 0.0,
    super8FilmEffects: true,
    isCamcorder: true,
    defaultDateStamp: false,
    // Neutral optical baseline so Kodachrome 40 & Ektachrome 100D apply exact golden/reversal chemistry cleanly.
    colorMatrix: <double>[
      1.00, 0.00, 0.00, 0, 0,
      0.00, 1.00, 0.00, 0, 0,
      0.00, 0.00, 1.00, 0, 0,
      0.00, 0.00, 0.00, 1, 0,
    ],
    availableLenses: <CameraLens>[
      CameraLens(
        id: 'super8_13_fixed',
        name: '13mm f/1.8 Cine',
        focalLength: '13mm',
        description:
            'Lensa prime 70an lembut (-10 sharpness) dengan pendaran merah-oranye 18% & pinggiran klasik.',
        zoomLevel: 1.15,
        make: 'Kodak',
        focalLengthMm: 13,
        aperture: 1.8,
        vignetteBoost: 0.12,
        softness: 0.26,
        chromaticAberration: 0.22,
        halationBoost: 0.14,
      ),
      CameraLens(
        id: 'super8_26_zoom',
        name: '26mm Cine Zoom',
        focalLength: '26mm',
        description:
            'Zoom tele rumahan Super 8mm dengan highlight emas lebar & grain 5.79mm tebal.',
        zoomLevel: 2.0,
        make: 'Kodak',
        focalLengthMm: 26,
        aperture: 2.2,
        vignetteBoost: 0.14,
        softness: 0.30,
        chromaticAberration: 0.26,
        halationBoost: 0.16,
      ),
    ],
  );

  static const List<VintageCamera> camcorders = <VintageCamera>[
    sonyHandycamHi8,
    panasonicVhsC,
    sonyVx1000,
    canonXl1,
    super8Cine,
  ];

  // ---------------------------------------------------------------------------
  // 4. PRESET PITA VIDEO ERA 90an–2000an (Tersedia di mode Video + 12 film)
  // ---------------------------------------------------------------------------

  /// Hi8 Tape 90s (Sony Metal-E 8mm Standard Play):
  /// - Warm golden-muted white balance, low dynamic range (faded grey-blue blacks #1D2430)
  /// - Soft skin texture, CCD highlight blooming, subtle red/orange chroma bleed, & occasional tracking glitch
  static const FilmStock hi8Tape = FilmStock(
    id: 'tape_hi8_90s',
    name: 'Hi8 Tape 90s',
    iso: 200,
    era: 'Hi8 SP 400TVL',
    description:
        'Pita Hi8 90an: hangat pudar, kontras rendah, bayangan abu-biru #1D2430, CCD bloom, & glitch pita tipis.',
    accentColorValue: 0xFFE68A2E,
    grainIntensity: 0.34,
    shadowLift: 0.16,
    highlightCeiling: 0.945,
    shadowTintValue: 0xFF1D2430,
    highlightTintValue: 0xFFFFE9C4,
    highlightTintStrength: 0.24,
    contrastStrength: 0.08,
    halationStrength: 0.34,
    halationColorValue: 0xFFFFB26B,
    tapeGlitchIntensity: 0.26,
    // Warm golden muted WB + gentle desaturation (-12%) + low dynamic range soft roll-off
    colorMatrix: <double>[
      0.98, 0.07, 0.02, 0, 7,
      0.04, 0.95, 0.03, 0, 5,
      0.03, 0.05, 0.84, 0, 5,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  /// Hi8 Tracking LP (Worn 8mm Long-Play Magnetic Tape):
  /// - Stronger occasional horizontal tape tracking glitches, heavier low-light chroma noise, & nostalgic bloom
  static const FilmStock hi8TrackingLp = FilmStock(
    id: 'tape_hi8_lp_glitch',
    name: 'Hi8 Tracking LP',
    iso: 400,
    era: 'Hi8 LP Glitch',
    description:
        'Kaset Hi8 LP lama: tracking glitch statis lebih sering, chroma noise low-light kental, & bloom lampu CCD.',
    accentColorValue: 0xFF4ADE80,
    grainIntensity: 0.46,
    shadowLift: 0.18,
    highlightCeiling: 0.94,
    shadowTintValue: 0xFF1B2332,
    highlightTintValue: 0xFFFFE4B5,
    highlightTintStrength: 0.26,
    contrastStrength: 0.06,
    halationStrength: 0.42,
    halationColorValue: 0xFFFF9848,
    tapeGlitchIntensity: 0.62,
    colorMatrix: <double>[
      0.97, 0.08, 0.02, 0, 9,
      0.04, 0.94, 0.04, 0, 6,
      0.04, 0.06, 0.83, 0, 8,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  static const List<FilmStock> sonyHi8Films = <FilmStock>[
    hi8Tape,
    hi8TrackingLp,
  ];

  /// VHS SP Tape (Panasonic Standard Play 240 TVL Analog VHS-C):
  /// - Lifted blacks 13% (~0.13), lowered white point (~0.945), low contrast (+8%)
  /// - Golden-amber warmth (+10) + midtone Magenta (+5) tint, medium muted saturation
  /// - Strong highlight bloom, RGB low-light chroma noise, & VHS head-switching jitter
  static const FilmStock vhsSpTape = FilmStock(
    id: 'tape_vhs_sp',
    name: 'VHS SP Tape',
    iso: 400,
    era: 'VHS-C SP 240TVL',
    description:
        'Pita VHS-C SP: hangat golden-amber + magenta, black lift 13%, chroma bleed merah-oranye, & scanline 60i.',
    accentColorValue: 0xFFD94A7A,
    grainIntensity: 0.44,
    shadowLift: 0.13,
    highlightCeiling: 0.945,
    shadowTintValue: 0xFF241D22,
    highlightTintValue: 0xFFFFE4C4,
    highlightTintStrength: 0.24,
    contrastStrength: 0.08,
    halationStrength: 0.40,
    halationColorValue: 0xFFFF9054,
    tapeGlitchIntensity: 0.34,
    selectiveHsl: SelectiveHslConfig.panasonicVhsC,
    // Warm (+10 golden-amber) + Magenta (+5 midtones) + medium muted saturation (-10%)
    colorMatrix: <double>[
      1.01, 0.06, 0.03, 0, 10,
      0.03, 0.92, 0.05, 0, 5,
      0.04, 0.04, 0.90, 0, 8,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  /// VHS SLP Tape (Super Long Play 6-Hour Worn VHS-C):
  /// - Heavier chroma noise, lifted blacks 15%, stronger tracking glitches & nostalgic magenta fade
  static const FilmStock vhsSlpTape = FilmStock(
    id: 'tape_vhs_slp',
    name: 'VHS SLP Tape',
    iso: 800,
    era: 'VHS-C SLP 6H',
    description:
        'Mode SLP 6 jam pita tua: chroma noise berat di gelap, black lift 15%, & tracking jitter VHS kental.',
    accentColorValue: 0xFFFACC15,
    grainIntensity: 0.56,
    shadowLift: 0.15,
    highlightCeiling: 0.935,
    shadowTintValue: 0xFF221D28,
    highlightTintValue: 0xFFFFE8C8,
    highlightTintStrength: 0.26,
    contrastStrength: 0.05,
    halationStrength: 0.46,
    halationColorValue: 0xFFFF7A6B,
    tapeGlitchIntensity: 0.68,
    selectiveHsl: SelectiveHslConfig.panasonicVhsC,
    colorMatrix: <double>[
      1.02, 0.07, 0.03, 0, 12,
      0.04, 0.91, 0.05, 0, 6,
      0.05, 0.04, 0.91, 0, 10,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  static const List<FilmStock> panasonicVhsCFilms = <FilmStock>[
    vhsSpTape,
    vhsSlpTape,
  ];

  /// MiniDV 3CCD (Sony DCR-VX1000 Daylight Skate / Street Look):
  /// - High contrast (+18%), deep blacks (~0.02), crisp hard-clipping whites (0.995)
  /// - Cool Temp (-8) & Cyan-Green Tint (-4), rich 3CCD primary saturation (+18%), zero VHS bleed
  /// - Subtle 5% digital CCD sensor noise (0.06), no film grain
  static const FilmStock miniDv3Ccd = FilmStock(
    id: 'tape_minidv_3ccd',
    name: 'MiniDV 3CCD',
    iso: 100,
    era: '3CCD 60i DV',
    description:
        '3CCD VX1000 autentik: cool teal-blue, saturasi +18%, deep blacks, highlight hard-clip, & 5% digital noise.',
    accentColorValue: 0xFF38BDF8,
    grainIntensity: 0.06,
    shadowLift: 0.02,
    highlightCeiling: 0.995,
    shadowTintValue: 0xFF0A1520,
    highlightTintValue: 0xFFECF7FF,
    highlightTintStrength: 0.10,
    contrastStrength: 0.38,
    halationStrength: 0.06,
    halationColorValue: 0xFFFFFFFF,
    // Contrast +18% + Saturation +18% + Cool Temp (-8) + Cyan/Green Tint (-4)
    colorMatrix: <double>[
      1.15, -0.06, -0.04, 0, -10,
      -0.05, 1.20, -0.02, 0, -6,
      -0.04, -0.01, 1.26, 0, 2,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  /// VX1000 Night 60i (Low-Light Street Spot / VX1000 On-Cam Light Look):
  /// - Deeper cool-teal shadows, pronounced CCD vertical light smear, & crisp low-light digital CCD noise
  static const FilmStock vx1000Night60i = FilmStock(
    id: 'tape_vx1000_night_60i',
    name: 'VX1000 Night',
    iso: 400,
    era: 'Night 3CCD',
    description:
        'Skate malam 3CCD: bayangan biru-teal pekat, smear lampu CCD kuat, & noise sensor digital low-light.',
    accentColorValue: 0xFF06B6D4,
    grainIntensity: 0.14,
    shadowLift: 0.018,
    highlightCeiling: 0.996,
    shadowTintValue: 0xFF07131E,
    highlightTintValue: 0xFFE6F8FF,
    highlightTintStrength: 0.12,
    contrastStrength: 0.42,
    halationStrength: 0.10,
    halationColorValue: 0xFFCCF2FF,
    colorMatrix: <double>[
      1.12, -0.06, -0.03, 0, -12,
      -0.04, 1.22, -0.01, 0, -6,
      -0.03, 0.01, 1.30, 0, 6,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  static const List<FilmStock> sonyVx1000Films = <FilmStock>[
    miniDv3Ccd,
    vx1000Night60i,
  ];

  /// XL1 Frame 30p (Canon Pixel Shift 3CCD Progressive Indie Cinema Look):
  /// - Warm Canon color science (Temp +8, Magenta/Red Tint +3), natural rich saturation (+11%)
  /// - Open soft shadows (+10 -> shadowLift 0.08), soft Pixel Shift highlight roll-off (0.945)
  /// - Balanced medium contrast (+8%), subtle 10% warm bloom, organic 16mm-like fine grain
  static const FilmStock xl1FrameMode = FilmStock(
    id: 'tape_xl1_frame_mode',
    name: 'XL1 Frame 30p',
    iso: 200,
    era: 'Frame Mode',
    description:
        'Canon XL1 Frame Mode 4:3: skin tone hangat alami, shadow terbuka, Pixel Shift roll-off halus, & bloom 10%.',
    accentColorValue: 0xFFE59852,
    grainIntensity: 0.16,
    shadowLift: 0.08,
    highlightCeiling: 0.945,
    shadowTintValue: 0xFF1B1917,
    highlightTintValue: 0xFFFFF4DF,
    highlightTintStrength: 0.16,
    contrastStrength: 0.16,
    halationStrength: 0.12,
    halationColorValue: 0xFFFFC58B,
    // Warm (+8) + Magenta/Red (+3) + Rich Natural Saturation (+11%) + Balanced Contrast
    colorMatrix: <double>[
      1.11, -0.02, -0.02, 0, 5,
      -0.02, 1.04, -0.02, 0, 0,
      -0.02, -0.03, 0.99, 0, 1,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  /// XL1 16:9 Matte (Indie Cinema 4:3 with Black 16:9 Letterbox Bars):
  /// - Same warm Canon XL1 Pixel Shift color & Frame Mode motion framed with classic top/bottom matte bars
  static const FilmStock xl1IndieLetterbox = FilmStock(
    id: 'tape_xl1_16x9_matte',
    name: 'XL1 16:9 Matte',
    iso: 200,
    era: '16:9 Letterbox',
    description:
        'Film indie 1998: matte hitam 16:9 atas-bawah di bingkai 4:3, warna hangat Canon, & motion blur Frame Mode.',
    accentColorValue: 0xFFD97706,
    grainIntensity: 0.18,
    shadowLift: 0.085,
    highlightCeiling: 0.942,
    shadowTintValue: 0xFF1B1917,
    highlightTintValue: 0xFFFFF2D8,
    highlightTintStrength: 0.17,
    contrastStrength: 0.17,
    halationStrength: 0.14,
    halationColorValue: 0xFFFFC082,
    letterbox16x9Matte: true,
    colorMatrix: <double>[
      1.11, -0.02, -0.02, 0, 5,
      -0.02, 1.04, -0.02, 0, 0,
      -0.02, -0.03, 0.99, 0, 1,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  static const List<FilmStock> canonXl1Films = <FilmStock>[
    xl1FrameMode,
    xl1IndieLetterbox,
  ];

  /// Kodachrome 40 (Classic Golden-Amber Super 8mm Celluloid Film):
  /// - Golden warm Temp (+15), Magenta/Red Tint (+4), rich red/yellow/orange saturation (+15%)
  /// - Wide soft golden highlight roll-off (Highlights -25 -> 0.935), lifted teal-greenish shadows (+8 -> 0.08)
  /// - Strong red-orange halation (18%), chunky dynamic 8mm silver grain (36%), gate weave & flicker
  static const FilmStock super8Kodachrome40 = FilmStock(
    id: 'tape_super8_kodachrome_40',
    name: 'Kodachrome 40',
    iso: 40,
    era: 'Super 8 K40',
    description:
        'Seluloid Kodachrome: golden amber pekat, bayangan teal hangat, red halation kuat, & chunky 8mm grain 36%.',
    accentColorValue: 0xFFE67E22,
    grainIntensity: 0.36,
    shadowLift: 0.08,
    highlightCeiling: 0.935,
    shadowTintValue: 0xFF182924,
    highlightTintValue: 0xFFFFE4A8,
    highlightTintStrength: 0.24,
    contrastStrength: 0.22,
    halationStrength: 0.24,
    halationColorValue: 0xFFFF3B12,
    // Golden warm (+15) + Magenta/Red (+4) + rich warm primary saturation (+15%)
    colorMatrix: <double>[
      1.18, 0.04, -0.04, 0, 8,
      0.01, 1.05, -0.03, 0, 2,
      -0.02, -0.02, 0.86, 0, 2,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  /// Ektachrome 100D (Super 8mm Daylight Reversal Celluloid):
  /// - Punchier cyan-teal shadows, luminous golden sunlight roll-off, rich reds, & heavy 8mm grain (40%)
  static const FilmStock super8Ektachrome100D = FilmStock(
    id: 'tape_super8_ektachrome_100d',
    name: 'Ektachrome 100D',
    iso: 100,
    era: 'Super 8 100D',
    description:
        'Reversal Ektachrome 8mm: bayangan teal segar, sorotan matahari keemasan, red halation, & grain kasar 40%.',
    accentColorValue: 0xFF38BDF8,
    grainIntensity: 0.40,
    shadowLift: 0.085,
    highlightCeiling: 0.938,
    shadowTintValue: 0xFF11292C,
    highlightTintValue: 0xFFFFEBC0,
    highlightTintStrength: 0.22,
    contrastStrength: 0.26,
    halationStrength: 0.22,
    halationColorValue: 0xFFFF4518,
    colorMatrix: <double>[
      1.14, 0.02, -0.03, 0, 5,
      0.00, 1.07, -0.02, 0, 2,
      -0.01, 0.01, 0.98, 0, 4,
      0.00, 0.00, 0.00, 1, 0,
    ],
  );

  static const List<FilmStock> super8CineFilms = <FilmStock>[
    super8Kodachrome40,
    super8Ektachrome100D,
  ];

  static const List<FilmStock> videoFilms = <FilmStock>[
    hi8Tape,
    vhsSpTape,
    miniDv3Ccd,
    ...films,
  ];
}
