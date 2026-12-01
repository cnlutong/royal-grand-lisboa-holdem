/**
 * Character art for the 2D comic figures: head, hair, torso and props of
 * every fighter, inked in American-comic style (heavy black spot shadows on
 * the side away from an upper-left key light, thick-thin brush lines,
 * feathering, Ben-Day dots, saturated flat colour and a coloured rim light).
 *
 * Coordinates: a 400 × 600 half-body frame (crown ≈ y 50, chin ≈ 208,
 * shoulders ≈ 262, hips at the bottom edge). x = 200 is the centre line;
 * screen-left is the character's right side.
 */
import { INK, type P, butterfly, circle, feather, mirrorD, shape, shapeM, taper, taperM } from './ink.js';

export type PropKind = 'cigar' | 'katana' | 'fan' | 'gun' | 'cards' | 'card' | 'deck' | 'chips';

export interface Look {
  id: number;
  male: boolean;
  skin: string;
  skinShade: string;
  eye: string;
  lip: string;
  /** rim light colour along the shadow-side silhouette */
  rim: string;
  arms: {
    /** screen-left / screen-right shoulder joints */
    sa: P;
    sb: P;
    lu: number;
    lf: number;
    wu: number;
    wf: number;
    upper: string;
    fore: string;
    hand: string;
    /** colour of the shadow side of the sleeve (black for skin; lighter for black cloth) */
    shade: string;
    /** optional highlight strip on the lit side (comic "blue-black" rendering) */
    lite?: string;
    /** band across the upper arm (garter, tattoo ring) */
    band?: string;
    /** cuff colour at the wrist */
    cuff?: string;
    /** wrapped bandages on the forearm */
    wraps?: boolean;
    tattoo?: string;
  };
  /** props held in the screen-left (a) / screen-right (b) hand when a pose asks for one */
  propA: PropKind | null;
  propB: PropKind | null;
  /** extra accent used by props (fan print, gun engraving) */
  gold: string;
  hairBack(): string;
  torso(uid: string): string;
  hairFront(uid: string): string;
  /** beard, scars, beauty marks… drawn over the face */
  faceExtras(uid: string): string;
}

const GOLD = '#ffcf3a';
const GOLD_D = '#b87a10';

/* ───────────────────────── shared anatomy ───────────────────────── */

const TORSO_M =
  'M122,258 C150,238 172,232 180,228 L220,228 C228,232 250,238 278,258 C300,272 304,300 300,340 C296,400 286,450 284,600 L116,600 C114,450 104,400 100,340 C96,300 100,272 122,258Z';
const TORSO_F =
  'M144,254 C160,242 176,236 184,232 L216,232 C224,236 240,242 256,254 C270,264 272,290 268,320 C266,350 256,390 250,430 C248,460 262,520 270,600 L130,600 C138,520 152,460 150,430 C144,390 134,350 132,320 C128,290 130,264 144,254Z';
/** black spot shadow down the right flank */
const FLANK_M = 'M252,250 C282,262 300,290 298,340 C294,400 286,450 284,600 L254,600 C258,500 266,420 272,360 C278,312 270,280 252,250Z';
const FLANK_F = 'M240,246 C262,256 272,284 268,320 C266,350 256,390 250,430 C248,460 262,520 270,600 L246,600 C238,520 232,470 236,430 C242,390 254,350 254,320 C256,290 252,264 240,246Z';

const NECK_M = 'M174,176 L174,238 L226,238 L226,176Z';
const NECK_F = 'M184,184 L182,240 L218,240 L216,184Z';

function neck(male: boolean, skin: string, shade: string): string {
  return (
    shape(male ? NECK_M : NECK_F, skin, 4) +
    // chin cast shadow + shade side
    shape(male ? 'M174,192 Q200,230 226,192 L226,214 Q200,240 174,214Z' : 'M184,196 Q200,226 216,196 L217,214 Q200,236 183,214Z', INK, 0) +
    shape(male ? 'M212,214 L226,206 L226,238 L210,238Z' : 'M208,216 L217,210 L218,240 L206,240Z', shade, 0) +
    (male ? taperM([176, 222], [160, 238], [136, 250], 4) : taperM([186, 228], [176, 236], [160, 244], 2.5))
  );
}

function rimLight(male: boolean, color: string): string {
  return male
    ? taper([282, 262], [304, 330], [290, 598], 7, color) + taper([226, 96], [256, 140], [234, 196], 4, color)
    : taper([258, 256], [274, 300], [262, 360], 5, color) + taper([250, 432], [256, 520], [268, 598], 5, color) + taper([226, 100], [252, 140], [228, 196], 3.5, color);
}

/* ───────────────────────── faces ───────────────────────── */

const FACE_M = 'M152,118 C150,150 152,172 162,188 C172,200 186,208 200,209 C214,208 228,200 238,188 C248,172 250,150 248,118 C246,90 226,74 200,74 C174,74 154,90 152,118Z';
const FACE_F = 'M157,120 C156,150 161,172 172,190 C182,202 192,208 200,208 C208,208 218,202 228,190 C239,172 244,150 243,120 C241,92 224,78 200,78 C176,78 159,92 157,120Z';

export type Mouth = 'calm' | 'smirk' | 'shout' | 'grin' | 'gasp';
export type Eyes = 'open' | 'shut' | 'wink' | 'wide';

/** The static face plus every expression part, each in its own toggled group. */
export function face(look: Look, uid: string): string {
  const m = look.male;
  const { skin, skinShade: sh } = look;
  const ears = m
    ? shape('M154,126 C140,120 138,148 150,160 C153,162 156,158 156,150Z', skin, 4) + shape('M246,126 C260,120 262,148 250,160 C247,162 244,158 244,150Z', sh, 4) + taper([248, 132], [256, 142], [250, 152], 3)
    : '';
  const base = shape(m ? FACE_M : FACE_F, skin, 5);
  // midtone planes, then the black spot shadow on the far cheek
  const planes = m
    ? shape('M214,150 C228,150 240,160 238,176 C232,188 222,196 210,200 C220,186 222,170 214,150Z', sh, 0) +
      shape('M226,96 C244,108 250,134 248,156 C246,176 238,192 220,204 C230,188 234,172 233,158 C238,146 236,124 226,106Z', INK, 0) +
      feather([231, 112], [234, 168], 7, 9, 180, 2.2, INK, look.id + 11) +
      // cheekbone + jaw accents on the lit side
      taper([160, 156], [166, 176], [178, 194], 3.5) +
      taper([168, 150], [174, 156], [184, 158], 2.5)
    : shape('M216,152 C228,154 236,164 234,178 C228,190 220,198 210,202 C220,188 222,172 216,152Z', sh, 0) +
      shape('M228,106 C242,120 245,142 242,162 C238,182 228,196 214,204 C226,188 232,172 232,158 C236,144 234,126 228,112Z', INK, 0) +
      feather([231, 120], [233, 168], 5, 7, 180, 1.8, INK, look.id + 11) +
      shape('M168,166 C172,170 176,172 182,172', 'none', 0, `stroke="${look.lip}" stroke-opacity=".35" stroke-width="6" stroke-linecap="round"`);
  // nose
  const nose = m
    ? taper([201, 140], [196, 156], [193, 166], 3.4) + taper([192, 167], [201, 172], [209, 166], 3.6) + shape('M203,146 C206,154 211,160 211,167 L205,166 C205,158 204,152 203,146Z', INK, 0)
    : taper([200, 150], [197, 160], [195, 167], 2) + taper([194, 168], [200, 171], [206, 167], 2.6) + shape('M203,154 C206,160 208,164 207,168 L203,167Z', sh, 0);

  // eyes (open)
  const eyeOpen = m
    ? shape('M165,143 Q178,134 192,141 Q179,148 165,143Z', '#fff', 0) +
      shape('M235,143 Q222,134 208,141 Q221,148 235,143Z', '#ece4f0', 0) +
      circle(180, 142, 4.6, look.eye) +
      circle(220, 142, 4.6, look.eye) +
      circle(180, 142, 2.2, INK) +
      circle(220, 142, 2.2, INK) +
      circle(178.6, 140.6, 1.2, '#fff') +
      taper([161, 144], [177, 131], [194, 141], 5) +
      taper([239, 144], [223, 131], [206, 141], 5) +
      taper([168, 147], [179, 150], [190, 145], 1.8) +
      taper([232, 147], [221, 150], [210, 145], 1.8)
    : shape('M164,145 Q178,132 193,143 Q179,152 164,145Z', '#fff', 0) +
      shape('M236,145 Q222,132 207,143 Q221,152 236,145Z', '#efe6f2', 0) +
      circle(179, 143, 6, look.eye) +
      circle(221, 143, 6, look.eye) +
      circle(179, 143, 2.8, INK) +
      circle(221, 143, 2.8, INK) +
      circle(177, 141, 1.6, '#fff') +
      circle(219, 141, 1.6, '#fff') +
      taper([159, 145], [176, 128], [197, 142], 6.5) +
      taper([241, 145], [224, 128], [203, 142], 6.5) +
      taper([162, 140], [156, 136], [150, 134], 3.4) +
      taper([238, 140], [244, 136], [250, 134], 3.4) +
      taper([168, 149], [180, 153], [192, 147], 1.6) +
      taper([232, 149], [220, 153], [208, 147], 1.6);
  const shut = (x0: number, x1: number) =>
    m ? taper([x0, 142], [(x0 + x1) / 2, 147], [x1, 142], 5) : taper([x0, 143], [(x0 + x1) / 2, 149], [x1, 143], 5.5) + taper([x0 + (x0 < 200 ? -2 : 2), 143], [x0 + (x0 < 200 ? -7 : 7), 141], [x0 + (x0 < 200 ? -10 : 10), 138], 2.6);
  const eyeShut = shut(163, 193) + shut(237, 207);
  const eyeWink =
    (m
      ? shape('M165,143 Q178,134 192,141 Q179,148 165,143Z', '#fff', 0) + circle(180, 142, 4.6, look.eye) + circle(180, 142, 2.2, INK) + circle(178.6, 140.6, 1.2, '#fff') + taper([161, 144], [177, 131], [194, 141], 5)
      : shape('M164,145 Q178,132 193,143 Q179,152 164,145Z', '#fff', 0) + circle(179, 143, 6, look.eye) + circle(179, 143, 2.8, INK) + circle(177, 141, 1.6, '#fff') + taper([159, 145], [176, 128], [197, 142], 6.5) + taper([162, 140], [156, 136], [150, 134], 3.4)) +
      shut(237, 207);
  const eyeWide = m
    ? shape('M165,143 Q178,130 192,141 Q179,151 165,143Z', '#fff', 0) + shape('M235,143 Q222,130 208,141 Q221,151 235,143Z', '#ece4f0', 0) + circle(179, 142, 3, look.eye) + circle(221, 142, 3, look.eye) + circle(179, 142, 1.4, INK) + circle(221, 142, 1.4, INK) + taper([161, 142], [177, 127], [195, 140], 4) + taper([239, 142], [223, 127], [205, 140], 4)
    : shape('M164,145 Q178,128 193,143 Q179,155 164,145Z', '#fff', 0) + shape('M236,145 Q222,128 207,143 Q221,155 236,145Z', '#efe6f2', 0) + circle(179, 143, 4.5, look.eye) + circle(221, 143, 4.5, look.eye) + circle(179, 143, 2, INK) + circle(221, 143, 2, INK) + taper([159, 143], [176, 124], [197, 140], 5.5) + taper([241, 143], [224, 124], [203, 140], 5.5);

  // brows
  const browStern = m
    ? shape('M157,129 L193,135 L191,127 L160,119Z', INK, 0) + shape('M243,129 L207,135 L209,127 L240,119Z', INK, 0)
    : taper([158, 127], [176, 116], [195, 125], 5) + taper([242, 127], [224, 116], [205, 125], 5);
  const browUp = m
    ? shape('M158,122 C170,112 184,112 193,120 L191,124 C182,118 170,118 160,126Z', INK, 0) + shape(mirrorD('M158,122 C170,112 184,112 193,120 L191,124 C182,118 170,118 160,126Z'), INK, 0)
    : taper([158, 121], [176, 106], [195, 118], 4.5) + taper([242, 121], [224, 106], [205, 118], 4.5);
  const browAngry = m
    ? shape('M156,124 L195,138 L193,129 L159,114Z', INK, 0) + shape('M244,124 L205,138 L207,129 L241,114Z', INK, 0) + taper([196, 126], [200, 132], [204, 126], 2.5)
    : taper([158, 122], [178, 122], [197, 131], 5.5) + taper([242, 122], [222, 122], [203, 131], 5.5);
  // eye-socket cast shadow on the far side
  const socket = taper([206, 135], [222, 129], [240, 137], m ? 5 : 3);

  // mouths
  const lip = look.lip;
  const mouths: Record<Mouth, string> = m
    ? {
        calm: taper([185, 184], [200, 186], [215, 183], 3.6) + taper([193, 193], [200, 195], [207, 193], 3),
        smirk: taper([184, 186], [200, 187], [217, 178], 3.8) + taper([216, 176], [219, 179], [218, 184], 2.4) + taper([194, 194], [201, 196], [208, 193], 3),
        shout:
          shape('M178,178 Q200,171 222,178 Q217,206 200,209 Q183,206 178,178Z', '#3a060c', 3.5) +
          shape('M182,180 Q200,175 218,180 L216,187 Q200,183 184,187Z', '#fff', 0) +
          shape('M188,201 Q200,193 212,201 Q200,207 188,201Z', '#c8303a', 0),
        grin:
          shape('M177,179 Q200,190 223,177 Q215,199 200,200 Q185,199 177,179Z', '#fff', 3.5) +
          `<path d="M180,186 Q200,193 220,184 M190,185 L189,198 M200,188 L200,200 M210,186 L211,198" stroke="${INK}" stroke-width="1.8" fill="none"/>` +
          taper([172, 176], [175, 181], [179, 184], 2.5) +
          taper([228, 174], [225, 179], [221, 182], 2.5),
        gasp: shape('M192,186 Q200,176 208,186 Q208,200 200,200 Q192,200 192,186Z', '#3a060c', 3),
      }
    : {
        calm:
          shape('M184,184 Q192,179 200,182 Q208,179 216,184 Q200,187 184,184Z', lip, 2) +
          shape('M186,185 Q200,197 214,185 Q200,189 186,185Z', lip, 2) +
          taper([195, 190], [201, 191], [207, 189], 2, '#fff', 'opacity=".8"'),
        smirk:
          shape('M184,185 Q192,180 200,182 Q208,178 218,181 Q201,187 184,185Z', lip, 2) +
          shape('M186,186 Q200,197 216,182 Q200,189 186,186Z', lip, 2) +
          taper([196, 190], [202, 191], [208, 188], 2, '#fff', 'opacity=".8"') +
          taper([217, 179], [220, 181], [219, 185], 2),
        shout:
          shape('M181,180 Q200,173 219,180 Q214,204 200,206 Q186,204 181,180Z', '#3a060c', 0) +
          `<path d="M181,180 Q200,173 219,180 Q214,204 200,206 Q186,204 181,180Z" fill="none" stroke="${lip}" stroke-width="5"/>` +
          `<path d="M181,180 Q200,173 219,180 Q214,204 200,206 Q186,204 181,180Z" fill="none" stroke="${INK}" stroke-width="1.6"/>` +
          shape('M185,182 Q200,178 215,182 L213,187 Q200,184 187,187Z', '#fff', 0),
        grin:
          shape('M180,181 Q200,189 220,179 Q213,198 200,199 Q187,198 180,181Z', '#fff', 0) +
          `<path d="M180,181 Q200,189 220,179 Q213,198 200,199 Q187,198 180,181Z" fill="none" stroke="${lip}" stroke-width="4"/>` +
          `<path d="M182,186 Q200,192 218,184" stroke="${INK}" stroke-width="1.4" fill="none"/>`,
        gasp: shape('M193,187 Q200,178 207,187 Q207,199 200,199 Q193,199 193,187Z', '#3a060c', 0) + `<ellipse cx="200" cy="189" rx="8.5" ry="10.5" fill="none" stroke="${lip}" stroke-width="4"/>`,
      };

  // eye glows (cut-in flash)
  const glow =
    `<g class="cf-glow" style="opacity:0">` +
    `<ellipse cx="180" cy="142" rx="22" ry="10" fill="url(#${uid}-glow)"/>` +
    `<ellipse cx="220" cy="142" rx="22" ry="10" fill="url(#${uid}-glow)"/>` +
    `</g>`;

  const grp = (cls: string, body: string, on = false) => `<g class="${cls}"${on ? '' : ' style="display:none"'}>${body}</g>`;

  return (
    ears +
    base +
    planes +
    nose +
    socket +
    grp('cf-eyes-open', eyeOpen, true) +
    grp('cf-eyes-shut', eyeShut) +
    grp('cf-eyes-wink', eyeWink) +
    grp('cf-eyes-wide', eyeWide) +
    grp('cf-brow-stern', browStern, true) +
    grp('cf-brow-up', browUp) +
    grp('cf-brow-angry', browAngry) +
    (Object.keys(mouths) as Mouth[]).map((k) => grp(`cf-mouth-${k}`, mouths[k], k === 'calm')).join('') +
    look.faceExtras(uid) +
    glow
  );
}

/* ───────────────────────── fighters ───────────────────────── */

const MALE_ARMS = { sa: [124, 270] as P, sb: [276, 270] as P, lu: 118, lf: 112, wu: 54, wf: 44 };
const FEMALE_ARMS = { sa: [146, 266] as P, sb: [254, 266] as P, lu: 110, lf: 104, wu: 36, wf: 29 };

/* 0 · 龙哥 — the boss: slick-backed hair, goatee, black suit, open red shirt, gold chain, cigar */
const dragonBoss: Look = {
  id: 0,
  male: true,
  skin: '#e2a878',
  skinShade: '#a8673e',
  eye: '#d89a1a',
  lip: '#7a3020',
  rim: '#ff3a3a',
  arms: { ...MALE_ARMS, upper: '#17121e', fore: '#17121e', hand: '#e2a878', shade: '#000', lite: '#4a4568', cuff: '#f4efe4' },
  propA: 'cigar',
  propB: 'chips',
  gold: GOLD,
  hairBack: () => '',
  torso(uid) {
    const suit = '#17121e';
    const hi = '#4a4568';
    return (
      neck(true, this.skin, this.skinShade) +
      shape(TORSO_M, suit, 6) +
      // comic "blue-black": hard highlight planes on the lit side
      shape('M124,262 C138,252 154,246 166,242 L158,268 C144,282 132,300 126,332 C116,306 116,276 124,262Z', hi, 0) +
      shape('M106,350 C110,420 116,500 118,600 L134,600 C128,520 124,440 118,372Z', hi, 0) +
      taper([138, 380], [150, 430], [144, 480], 5, hi) +
      taper([240, 400], [236, 450], [246, 520], 4, '#2a2538') +
      // shirt V with chest
      shape('M178,230 L200,340 L222,230Z', '#c8102e', 3) +
      shape('M205,236 L200,340 L222,230Z', '#6e0612', 0) +
      shape('M186,230 L200,288 L214,230Z', this.skin, 2.5) +
      shape('M203,238 L200,288 L214,230Z', this.skinShade, 0) +
      feather([194, 246], [198, 270], 4, 6, 0, 1.6, INK, 7) +
      // gold chain + jade medallion
      `<path d="M187,234 Q200,276 213,234" fill="none" stroke="${INK}" stroke-width="7"/>` +
      `<path d="M187,234 Q200,276 213,234" fill="none" stroke="${GOLD}" stroke-width="4" stroke-dasharray="4 2"/>` +
      circle(200, 262, 8, '#13b886', 3) +
      taper([196, 258], [199, 256], [203, 258], 2, '#bfffe6') +
      // collar points
      shape('M178,230 L163,258 L193,252Z', '#c8102e', 3) +
      shape('M222,230 L237,258 L207,252Z', '#6e0612', 3) +
      // lapels with gold trim
      shape('M178,236 L193,258 L200,342 L174,302 L148,298 L167,268Z', suit, 4) +
      shape('M176,244 L169,266 L152,294 L172,298Z', hi, 0) +
      shape('M222,236 L207,258 L200,342 L226,302 L252,298 L233,268Z', suit, 4) +
      `<path d="M178,236 L193,258 L200,342 M222,236 L207,258 L200,342" fill="none" stroke="${GOLD}" stroke-width="2.2"/>` +
      // dragon embroidery curling up the left lapel
      taper([160, 292], [168, 276], [176, 254], 3, GOLD) +
      taper([166, 284], [158, 276], [164, 266], 2.5, GOLD) +
      taper([170, 270], [164, 262], [172, 254], 2.2, GOLD) +
      // pocket square
      shape('M234,322 L262,316 L258,330 L238,332Z', INK, 3) +
      shape('M238,322 L246,306 L252,320Z M248,320 L258,308 L260,318Z', GOLD, 2.5) +
      // buttons
      circle(200, 430, 6, GOLD, 3) +
      circle(200, 500, 6, GOLD, 3) +
      shape(FLANK_M, '#000', 0, 'opacity=".55"') +
      `<path d="${TORSO_M}" fill="url(#${uid}-dots)" opacity=".18"/>` +
      rimLight(true, this.rim)
    );
  },
  hairFront() {
    const black = '#141018';
    return (
      shape('M150,128 C142,84 170,50 204,48 C240,48 260,80 252,128 C248,108 240,96 228,90 C214,84 190,84 174,90 C162,96 154,108 150,128Z', black, 5) +
      taper([166, 84], [196, 62], [232, 68], 5, '#5a6aa0') +
      taper([160, 100], [188, 76], [224, 78], 3.6, '#5a6aa0') +
      taper([180, 90], [208, 82], [240, 92], 3, '#3a4470') +
      taper([152, 120], [152, 104], [160, 92], 6, '#a8a8b8') +
      taper([248, 120], [250, 106], [244, 96], 5, '#6a6a78')
    );
  },
  faceExtras(uid) {
    return (
      // stubble (Ben-Day dots) along the jaw
      `<path d="M164,170 C170,192 186,206 200,207 C214,206 230,192 236,170 C226,190 214,198 200,198 C186,198 174,190 164,170Z" fill="url(#${uid}-dots)" opacity=".45"/>` +
      // moustache + goatee
      shape('M181,177 C189,172 197,174 200,176 C203,174 211,172 219,177 C212,181 205,181 200,179 C195,181 188,181 181,177Z', INK, 0) +
      shape('M191,196 C195,205 205,205 209,196 L207,212 C203,216 197,216 193,212Z', INK, 0) +
      // scar through the left brow
      taper([168, 116], [172, 136], [168, 158], 3.5, '#b04a4a')
    );
  },
};

/* 1 · 刃 — tattooed swordsman: spiky hair, red headband, bare inked torso, sash, katana */
const blade: Look = {
  id: 1,
  male: true,
  skin: '#e8b78c',
  skinShade: '#b0714a',
  eye: '#4a2a1a',
  lip: '#8a4030',
  rim: '#3a6aff',
  arms: { ...MALE_ARMS, wu: 58, wf: 46, upper: '#e8b78c', fore: '#e8b78c', hand: '#e8b78c', shade: '#b0714a', wraps: true, tattoo: '#2b3fa8' },
  propA: null,
  propB: 'katana',
  gold: GOLD,
  hairBack() {
    // headband tails flying out behind
    return (
      shape('M244,110 C272,112 300,96 326,74 L318,98 C300,120 274,130 246,126Z', '#e0162f', 4) +
      shape('M246,118 C276,126 304,124 334,110 L322,130 C300,142 272,140 246,130Z', '#a00a1e', 4)
    );
  },
  torso(uid) {
    const s = this.skin;
    const sh = this.skinShade;
    const tat = '#2b3fa8';
    return (
      neck(true, s, sh) +
      shape(TORSO_M, s, 6) +
      // midtone planes
      shape('M202,300 C232,298 264,306 274,328 C248,352 222,350 202,338Z', sh, 0) +
      shape('M204,350 C224,352 244,360 256,380 C246,470 250,540 254,600 L206,600Z', sh, 0, 'opacity=".55"') +
      // black spot shadows: flank, under the pecs
      shape(FLANK_M, INK, 0) +
      feather([262, 300], [270, 420], 8, 12, 180, 2.4, INK, 21) +
      taper([124, 330], [160, 356], [198, 338], 8) +
      taper([202, 338], [242, 358], [276, 326], 11) +
      // clavicles, sternum, abs, obliques
      taperM([150, 250], [176, 254], [196, 246], 4) +
      taper([200, 270], [202, 304], [200, 338], 4) +
      taper([200, 352], [202, 430], [200, 520], 4) +
      taperM([170, 380], [184, 386], [196, 382], 5) +
      taperM([168, 424], [184, 430], [196, 426], 5) +
      taperM([170, 466], [184, 472], [196, 468], 5) +
      taperM([148, 392], [158, 450], [172, 500], 4) +
      // ink-tiger tattoo: brush stripes over the right shoulder and chest
      taper([126, 266], [150, 276], [170, 300], 13, tat) +
      taper([120, 296], [144, 302], [160, 324], 11, tat) +
      taper([130, 336], [146, 340], [158, 360], 9, tat) +
      taper([150, 262], [168, 268], [182, 288], 7, tat) +
      taper([164, 300], [174, 312], [178, 330], 6, tat) +
      taper([120, 360], [130, 380], [144, 392], 7, tat) +
      // scar across the chest (stitched)
      taper([206, 290], [234, 312], [262, 344], 4, '#d07a7a') +
      `<path d="M220,296 L214,306 M232,306 L226,316 M244,318 L238,328" stroke="${INK}" stroke-width="2"/>` +
      // sash + pants
      shape('M112,548 C160,534 240,534 288,548 L292,600 L108,600Z', '#141018', 5) +
      taper([130, 560], [134, 580], [128, 600], 5, '#3a3a58') +
      shape('M114,500 C160,486 240,486 286,500 L288,548 C240,534 160,534 112,548Z', '#e0162f', 5) +
      shape('M240,492 C262,494 276,496 286,500 L288,548 C272,542 256,538 238,536Z', '#7a0614', 0) +
      taper([140, 514], [200, 506], [262, 516], 3, INK) +
      shape('M146,510 L134,540 L160,536Z', '#e0162f', 4) +
      shape('M140,532 L118,590 L140,586 L152,540Z', '#e0162f', 4) +
      shape('M152,538 L160,596 L176,580 L162,536Z', '#a00a1e', 4) +
      `<path d="${TORSO_M}" fill="url(#${uid}-dots)" opacity=".1"/>` +
      rimLight(true, this.rim)
    );
  },
  hairFront() {
    return (
      shape('M150,122 L136,96 L158,100 L150,66 L178,86 L182,48 L202,78 L220,44 L228,80 L254,58 L248,96 L268,92 L250,124 C240,102 222,94 200,94 C178,94 160,102 150,122Z', '#120e16', 5) +
      taper([164, 92], [176, 78], [180, 60], 4, '#4a5aa8') +
      taper([196, 88], [204, 70], [214, 52], 4, '#4a5aa8') +
      taper([228, 88], [236, 76], [248, 66], 3.4, '#4a5aa8') +
      // headband
      shape('M151,110 C176,100 224,100 249,110 L249,124 C224,114 176,114 151,124Z', '#e0162f', 4) +
      shape('M222,106 C234,107 242,108 249,110 L249,124 C240,120 232,118 222,117Z', '#7a0614', 0) +
      circle(200, 111, 6, GOLD, 2.5)
    );
  },
  faceExtras() {
    return (
      // scar over the nose bridge + jaw stubble line
      taper([182, 150], [200, 152], [220, 146], 3.5, '#c06060') +
      taper([164, 178], [180, 200], [200, 206], 3) +
      taper([200, 206], [220, 200], [236, 178], 4)
    );
  },
};

/* 2 · 蝶姐 — the madame: lacquered updo + bun, red qipao with gold butterflies, fan */
const butterflyLady: Look = {
  id: 2,
  male: false,
  skin: '#f6d2b8',
  skinShade: '#d39274',
  eye: '#6a1020',
  lip: '#c8102e',
  rim: '#ffcf3a',
  arms: { ...FEMALE_ARMS, upper: '#f6d2b8', fore: '#f6d2b8', hand: '#f6d2b8', shade: '#d39274', cuff: GOLD },
  propA: null,
  propB: 'fan',
  gold: GOLD,
  hairBack() {
    return (
      circle(238, 66, 32, '#140c14', 5) +
      taper([216, 52], [236, 40], [262, 54], 4, '#6a2a40') +
      taper([212, 70], [236, 58], [264, 72], 3, '#6a2a40') +
      // hairpins
      taper([206, 30], [240, 66], [282, 96], 4.5, GOLD) +
      taper([270, 30], [246, 60], [214, 98], 4, GOLD) +
      circle(206, 30, 5, '#13b886', 2.5) +
      circle(270, 30, 5, '#c8102e', 2.5)
    );
  },
  torso(uid) {
    const q = '#d0102e';
    const qs = '#7a0618';
    return (
      neck(false, this.skin, this.skinShade) +
      shape(TORSO_F, q, 6) +
      shape(FLANK_F, qs, 0) +
      shape('M248,262 C262,276 264,300 262,320 C260,350 250,390 246,430 L240,430 C242,390 250,350 252,320 C254,294 252,276 248,262Z', INK, 0) +
      feather([240, 300], [242, 420], 6, 10, 180, 2, INK, 31) +
      // bust curves + shading
      taper([150, 312], [174, 338], [198, 322], 5) +
      taper([202, 322], [228, 340], [254, 312], 6) +
      shape('M206,322 C226,336 246,330 254,314 C252,330 236,344 214,340Z', qs, 0) +
      // folds at the waist
      taper([160, 420], [180, 430], [196, 426], 3.5) +
      taper([206, 430], [226, 436], [244, 426], 3.5) +
      // diagonal placket with gold trim and frog buttons
      taper([200, 238], [176, 256], [146, 286], 4, GOLD) +
      shape('M184,246 l8,4 l-8,4 l-8,-4Z', GOLD, 2) +
      shape('M168,260 l8,4 l-8,4 l-8,-4Z', GOLD, 2) +
      shape('M154,274 l8,4 l-8,4 l-8,-4Z', GOLD, 2) +
      // gold butterfly print
      butterfly(232, 400, 0.9, GOLD, 18) +
      butterfly(170, 464, 0.7, GOLD, -14) +
      butterfly(240, 520, 0.8, GOLD, 8) +
      butterfly(160, 360, 0.55, GOLD, -30) +
      // slit
      shape('M246,540 L264,600 L240,600Z', this.skin, 3) +
      `<path d="${TORSO_F}" fill="url(#${uid}-dots)" opacity=".14"/>` +
      // mandarin collar
      shape('M180,206 L180,238 C192,244 208,244 220,238 L220,206 C208,211 192,211 180,206Z', q, 4) +
      shape('M204,210 C210,210 216,208 220,206 L220,238 C214,241 208,242 204,242Z', qs, 0) +
      `<path d="M180,206 C192,211 208,211 220,206" fill="none" stroke="${GOLD}" stroke-width="2.4"/>` +
      rimLight(false, this.rim)
    );
  },
  hairFront() {
    return (
      shape('M152,130 C144,88 172,62 202,62 C234,62 258,90 248,130 C240,106 226,94 204,92 C186,92 168,100 160,114 C156,120 154,124 152,130Z', '#140c14', 5) +
      taper([166, 86], [194, 70], [226, 72], 4, '#6a2a40') +
      taper([170, 100], [196, 86], [234, 90], 3, '#6a2a40') +
      // side lock
      shape('M156,118 C146,150 150,182 162,204 C156,178 158,150 166,128Z', '#140c14', 3) +
      butterfly(166, 84, 0.9, '#e0162f', -20, 2)
    );
  },
  faceExtras() {
    return (
      circle(213, 177, 1.9, INK) +
      // eyeshadow
      `<path d="M163,140 Q178,128 194,138 Q178,132 163,140Z M237,140 Q222,128 206,138 Q222,132 237,140Z" fill="#9a1030" opacity=".6"/>` +
      // jade drop earrings
      `<path d="M158,160 L156,172 M242,160 L244,172" stroke="${GOLD}" stroke-width="2"/>` +
      circle(156, 178, 5, '#13b886', 2) +
      circle(244, 178, 5, '#13b886', 2)
    );
  },
};

/* 3 · 红玫 — twin-pistol queen: flowing red hair, black leather jacket, red top, gold guns */
const rose: Look = {
  id: 3,
  male: false,
  skin: '#f4c9a8',
  skinShade: '#cf8d6a',
  eye: '#1a9a5a',
  lip: '#e0102a',
  rim: '#ffd34d',
  arms: { ...FEMALE_ARMS, upper: '#141018', fore: '#141018', hand: '#f4c9a8', shade: '#000', lite: '#6a6488', cuff: '#2a1a24' },
  propA: 'gun',
  propB: 'gun',
  gold: GOLD,
  hairBack() {
    const h = '#e0242f';
    return (
      shape('M146,108 C116,150 108,232 92,326 C114,322 134,306 146,290 C140,252 148,212 158,180 L242,180 C252,212 260,252 254,290 C266,306 286,322 308,326 C292,232 284,150 254,108 C240,70 160,70 146,108Z', h, 5) +
      shape('M252,150 C270,200 280,260 300,320 C288,318 270,306 258,292 C262,250 258,200 246,170Z', '#7a0a14', 0) +
      taper([126, 180], [118, 250], [104, 314], 5, '#ff8a4a') +
      taper([140, 200], [134, 260], [128, 300], 3.4, '#ff8a4a') +
      taper([272, 200], [282, 260], [296, 316], 4, INK)
    );
  },
  torso(uid) {
    const jacket = '#141018';
    const hi = '#6a6488';
    return (
      neck(false, this.skin, this.skinShade) +
      shape(TORSO_F, '#ff2a3c', 6) +
      shape('M206,300 C230,320 246,330 252,314 C250,344 240,380 236,404 L206,404Z', '#8a0a1a', 0) +
      taper([152, 314], [176, 338], [198, 324], 5) +
      taper([202, 324], [228, 340], [252, 312], 6) +
      // midriff
      shape('M154,402 C180,410 220,410 246,402 L250,442 C228,448 172,448 150,442Z', this.skin, 3) +
      shape('M216,406 C230,406 240,404 246,402 L250,442 C240,444 228,446 218,446Z', this.skinShade, 0) +
      taper([199, 418], [200, 424], [201, 430], 2.4) +
      // pants + belt
      shape('M148,452 C180,460 220,460 252,452 L270,600 L130,600Z', '#1e121c', 5) +
      taper([170, 480], [176, 540], [172, 600], 4, '#4a3a58') +
      shape('M146,436 C180,446 220,446 254,436 L254,458 C220,468 180,468 146,458Z', '#3a2016', 4) +
      shape('M188,442 L212,442 L212,462 L188,462Z', GOLD, 3) +
      shape('M194,447 L206,447 L206,457 L194,457Z', INK, 0) +
      // open leather jacket
      shape('M144,254 C160,242 176,236 184,232 L180,252 C172,300 166,360 170,430 L150,472 C140,420 134,360 132,320 C128,290 130,264 144,254Z', jacket, 5) +
      shape('M256,254 C240,242 224,236 216,232 L220,252 C228,300 234,360 230,430 L250,472 C260,420 266,360 268,320 C272,290 270,264 256,254Z', jacket, 5) +
      shape('M184,232 L162,264 L178,306 L182,252Z', jacket, 4) +
      shape('M216,232 L238,264 L222,306 L218,252Z', jacket, 4) +
      // leather shine
      taper([140, 280], [134, 330], [142, 390], 5, '#ffffff', 'opacity=".85"') +
      taper([150, 300], [146, 340], [152, 380], 2.4, hi) +
      taper([170, 250], [166, 266], [168, 290], 3, '#ffffff', 'opacity=".7"') +
      taper([258, 300], [262, 360], [254, 420], 3, hi) +
      `<path d="M180,254 C172,300 166,360 170,430 M220,254 C228,300 234,360 230,430" fill="none" stroke="${GOLD}" stroke-width="2" stroke-dasharray="3 3"/>` +
      // rose pendant
      `<path d="M190,238 Q200,262 210,238" fill="none" stroke="${GOLD}" stroke-width="2"/>` +
      circle(200, 258, 6, '#e0102a', 2.5) +
      taper([197, 256], [200, 260], [203, 256], 1.6) +
      `<path d="${TORSO_F}" fill="url(#${uid}-dots)" opacity=".12"/>` +
      rimLight(false, this.rim)
    );
  },
  hairFront() {
    const h = '#e0242f';
    return (
      shape('M150,136 C140,88 172,58 206,60 C242,62 262,92 252,140 C246,116 236,100 220,94 C210,114 184,128 150,136Z', h, 5) +
      shape('M232,94 C248,104 256,122 252,140 C246,122 240,110 226,100Z', '#7a0a14', 0) +
      taper([162, 112], [186, 86], [214, 70], 5, '#ff8a4a') +
      taper([176, 120], [202, 102], [226, 84], 3, '#ffd34d') +
      // a lock falling over the shoulder
      shape('M154,128 C140,170 146,210 140,250 C152,228 160,190 164,150Z', h, 3) +
      shape('M244,130 C262,170 256,214 270,256 C284,296 272,330 252,350 C262,318 256,290 242,262 C232,230 240,190 236,150Z', h, 4) +
      shape('M256,200 C266,240 280,290 262,336 C268,300 262,270 252,246Z', '#7a0a14', 0) +
      taper([246, 170], [252, 220], [262, 260], 3, '#ff8a4a')
    );
  },
  faceExtras() {
    return (
      `<circle cx="155" cy="172" r="9" fill="none" stroke="${INK}" stroke-width="5"/><circle cx="155" cy="172" r="9" fill="none" stroke="${GOLD}" stroke-width="2.6"/>` +
      `<circle cx="245" cy="172" r="9" fill="none" stroke="${INK}" stroke-width="5"/><circle cx="245" cy="172" r="9" fill="none" stroke="${GOLD}" stroke-width="2.6"/>` +
      `<path d="M163,140 Q178,128 194,138 Q178,132 163,140Z M237,140 Q222,128 206,138 Q222,132 237,140Z" fill="#1a6a4a" opacity=".55"/>`
    );
  },
};

/* 4 · 莉莎 — off-duty card sharp: chestnut waves, leather corset, sheer halter, opera gloves */
function lisaHairBack(): string {
  const h = '#7a3a1e';
  return (
    shape('M148,110 C120,150 118,222 108,286 C124,292 140,286 150,272 C146,238 150,206 158,180 L242,180 C250,206 254,238 250,272 C260,286 276,292 292,286 C282,222 280,150 252,110 C236,72 164,72 148,110Z', h, 5) +
    shape('M250,150 C268,196 276,240 290,284 C276,288 262,282 252,272 C256,236 254,200 244,170Z', '#3a160a', 0) +
    taper([130, 170], [124, 220], [116, 280], 5, '#d07a42') +
    taper([142, 200], [138, 240], [134, 272], 3, '#d07a42') +
    taper([136, 250], [128, 266], [120, 276], 3, INK) +
    taper([272, 220], [278, 250], [286, 282], 3.4, INK)
  );
}
function lisaHairFront(): string {
  const h = '#7a3a1e';
  return (
    shape('M150,138 C142,90 172,60 204,60 C240,60 262,92 252,142 C246,120 234,104 214,98 C206,114 192,122 178,126 C166,130 158,134 150,138Z', h, 5) +
    shape('M230,100 C246,110 256,124 252,142 C246,126 240,114 226,106Z', '#3a160a', 0) +
    taper([160, 116], [182, 88], [212, 72], 5, '#d07a42') +
    taper([178, 118], [202, 100], [224, 86], 3, '#f0a060') +
    shape('M152,130 C142,160 146,196 152,220 C158,196 158,166 162,142Z', h, 3) +
    shape('M246,132 C262,170 254,214 266,252 C278,290 266,320 248,334 C256,306 252,280 240,256 C232,226 240,188 236,148Z', h, 4) +
    shape('M254,206 C264,244 274,286 258,322 C262,292 258,266 248,244Z', '#3a160a', 0) +
    taper([244, 166], [250, 214], [260, 250], 3, '#d07a42')
  );
}
const lisaFaceExtras = (): string =>
  `<path d="M163,140 Q178,127 194,138 Q178,131 163,140Z M237,140 Q222,127 206,138 Q222,131 237,140Z" fill="#6a1a3a" opacity=".55"/>` + circle(190, 196, 1.6, INK);

const lisa: Look = {
  id: 4,
  male: false,
  skin: '#f7d4bd',
  skinShade: '#d49678',
  eye: '#8a6a2a',
  lip: '#d8102e',
  rim: '#ff4d6d',
  arms: { ...FEMALE_ARMS, upper: '#f7d4bd', fore: '#140a12', hand: '#140a12', shade: '#d49678', lite: '#5a3a58' },
  propA: null,
  propB: 'cards',
  gold: GOLD,
  hairBack: lisaHairBack,
  torso(uid) {
    const corset = '#160a14';
    const hi = '#5a2a48';
    return (
      neck(false, this.skin, this.skinShade) +
      shape(TORSO_F, this.skin, 6) +
      shape(FLANK_F, this.skinShade, 0) +
      taper([156, 300], [174, 314], [196, 324], 3) +
      taper([204, 324], [226, 314], [244, 300], 3.4) +
      taper([200, 318], [201, 326], [200, 334], 1.8) +
      // sheer halter over the shoulders (mesh)
      `<path d="M184,238 C170,244 150,250 142,258 C136,280 140,300 150,316 C170,306 186,316 200,328 C214,316 230,306 250,316 C260,300 264,280 258,258 C250,250 230,244 216,238Z" fill="${corset}" opacity=".45"/>` +
      `<path d="M184,238 C170,244 150,250 142,258 C136,280 140,300 150,316 C170,306 186,316 200,328 C214,316 230,306 250,316 C260,300 264,280 258,258 C250,250 230,244 216,238Z" fill="url(#${uid}-mesh)" opacity=".5"/>` +
      // corset (sweetheart neckline)
      shape('M140,318 C160,306 184,318 200,332 C216,318 240,306 260,318 C262,360 252,400 250,430 C248,470 258,520 264,600 L136,600 C142,520 152,470 150,430 C148,400 138,360 140,318Z', corset, 5) +
      shape('M146,326 C152,360 160,400 158,440 C154,480 150,540 146,600 L136,600 C142,520 152,470 150,430 C148,400 138,360 140,318Z', hi, 0) +
      taper([170, 330], [174, 420], [170, 560], 3, hi) +
      taper([236, 330], [232, 420], [236, 560], 3, '#2a1424') +
      shape('M244,320 C256,330 258,360 252,400 C250,440 254,520 262,600 L246,600 C240,520 238,450 240,410 C244,370 246,340 244,320Z', '#000', 0) +
      // lace-up front
      `<path d="M192,344 L208,360 M208,344 L192,360 M192,370 L208,386 M208,370 L192,386 M192,396 L208,412 M208,396 L192,412 M192,422 L208,438 M208,422 L192,438" stroke="#e8243f" stroke-width="3"/>` +
      [344, 370, 396, 422, 448].map((y) => circle(190, y, 2.6, GOLD, 1) + circle(210, y, 2.6, GOLD, 1)).join('') +
      // red trim along the neckline
      `<path d="M140,318 C160,306 184,318 200,332 C216,318 240,306 260,318" fill="none" stroke="#e8243f" stroke-width="3"/>` +
      // choker
      shape('M184,216 C196,222 204,222 216,216 L216,227 C204,233 196,233 184,227Z', corset, 3) +
      circle(200, 228, 4.5, '#e8243f', 2) +
      rimLight(false, this.rim)
    );
  },
  hairFront: lisaHairFront,
  faceExtras: lisaFaceExtras,
};

/* 99 · 莉莎 on duty — the house dealer: white shirt, black vest, red bow tie */
const dealerLisa: Look = {
  ...lisa,
  id: 99,
  rim: '#ffcf3a',
  arms: { ...FEMALE_ARMS, upper: '#f4efe4', fore: '#f4efe4', hand: '#f7d4bd', shade: '#b8b0c8', band: '#140a12', cuff: '#ffffff' },
  propA: null,
  propB: 'deck',
  torso(uid) {
    const shirt = '#f4efe4';
    const vest = '#18101c';
    return (
      neck(false, this.skin, this.skinShade) +
      shape(TORSO_F, shirt, 6) +
      shape(FLANK_F, '#b8b0c8', 0) +
      shape('M246,260 C262,276 262,300 258,320 L250,320 C254,300 254,280 246,260Z', INK, 0) +
      taper([160, 270], [170, 290], [168, 310], 3, '#b8b0c8') +
      taper([150, 314], [174, 334], [196, 322], 3.5) +
      taper([204, 322], [228, 336], [250, 312], 4) +
      // vest
      shape('M136,306 C150,300 170,304 188,312 L200,420 L200,600 L132,600 C140,520 152,470 150,430 C146,400 136,350 136,306Z', vest, 5) +
      shape('M264,306 C250,300 230,304 212,312 L200,420 L200,600 L268,600 C260,520 248,470 250,430 C254,400 264,350 264,306Z', vest, 5) +
      shape('M140,316 C146,360 156,400 156,440 C152,480 146,540 142,600 L132,600 C140,520 152,470 150,430 C146,400 136,350 140,316Z', '#4a3a58', 0) +
      circle(204, 452, 4, GOLD, 2) +
      circle(204, 492, 4, GOLD, 2) +
      circle(204, 532, 4, GOLD, 2) +
      // name badge
      shape('M146,352 L182,350 L183,366 L147,368Z', GOLD, 2.5) +
      `<text x="164.5" y="363.5" text-anchor="middle" font-family="Bangers, Anton, sans-serif" font-size="11" fill="${INK}">LISA</text>` +
      `<path d="${TORSO_F}" fill="url(#${uid}-dots)" opacity=".1"/>` +
      // wing collar + bow tie
      shape('M186,222 L176,242 L198,236Z', '#ffffff', 3) +
      shape('M214,222 L224,242 L202,236Z', '#ffffff', 3) +
      shape('M200,236 L176,224 L174,252Z', '#c8102e', 3) +
      shape('M200,236 L224,224 L226,252Z', '#8a0818', 3) +
      shape('M193,230 L207,230 L207,244 L193,244Z', '#c8102e', 3) +
      rimLight(false, this.rim)
    );
  },
  hairFront() {
    return lisaHairFront() + shape('M168,80 l10,-8 l6,10 l-10,6Z', '#c8102e', 2.5);
  },
};

export const LOOKS: Record<number, Look> = { 0: dragonBoss, 1: blade, 2: butterflyLady, 3: rose, 4: lisa, 99: dealerLisa };

export function getLook(id: number): Look {
  return LOOKS[id] ?? LOOKS[0];
}

/* ───────────────────────── hands & props ─────────────────────────
 * Local frame: the wrist sits at (0,0) and the hand points down +y. */

export type HandKind = 'relax' | 'open' | 'fist' | 'point' | 'prop';

export function handArt(kind: HandKind, color: string, prop: PropKind | null, gold: string): string {
  const shade = 'rgba(0,0,0,.28)';
  const open =
    shape('M-12,0 C-15,12 -15,24 -11,32 L-9,46 C-8,50 -3,50 -3,46 L-3,36 L-1,52 C0,56 5,56 5,52 L4,36 L8,48 C9,52 14,51 13,47 L10,32 C14,24 15,12 12,0Z', color, 4) +
    shape('M-11,6 C-22,12 -27,20 -25,27 C-23,30 -18,28 -13,22Z', color, 4) +
    shape('M4,6 C10,10 12,22 10,32 L6,30 C8,22 7,14 4,6Z', shade, 0);
  const relax =
    shape('M-12,0 C-15,12 -15,26 -10,36 C-6,44 4,46 9,40 C14,30 15,14 12,0Z', color, 4) +
    shape('M-11,8 C-18,16 -19,24 -15,28 C-12,28 -10,22 -8,16Z', color, 3.5) +
    `<path d="M-4,30 L-3,42 M3,30 L4,42" stroke="#0b0710" stroke-width="2"/>`;
  const fist =
    shape('M-14,0 C-18,10 -18,26 -12,34 C-4,41 8,41 14,33 C18,22 17,8 13,0Z', color, 4) +
    `<path d="M-11,24 L11,24 M-8,30 L-8,36 M0,31 L0,38 M7,30 L7,36" stroke="#0b0710" stroke-width="2.2" fill="none"/>` +
    shape('M-13,10 C-6,14 2,16 8,14 C6,20 -4,22 -12,18Z', color, 3) +
    shape('M6,4 C12,10 13,22 10,30 L4,28 C7,20 7,12 6,4Z', shade, 0);
  const point = fist + shape('M-4,30 L-5,64 C-5,69 4,69 4,64 L5,30Z', color, 4);

  if (kind === 'relax') return relax;
  if (kind === 'open') return open;
  if (kind === 'fist') return fist;
  if (kind === 'point') return point;
  // prop: a gripping fist plus the object
  return propArt(prop, gold, kind) + (prop === 'cards' || prop === 'card' || prop === 'deck' || prop === 'chips' ? open : fist);
}

function propArt(prop: PropKind | null, gold: string, _k: HandKind): string {
  switch (prop) {
    case 'cigar':
      return (
        shape('M-30,22 L26,28 L25,38 L-31,32Z', '#6a3a1a', 3.5) +
        shape('M-12,24 L-4,25 L-5,35 L-13,34Z', gold, 2) +
        shape('M26,28 L32,29 L31,39 L25,38Z', '#ff4a1a', 3) +
        `<path d="M32,28 C40,18 30,8 40,-4 C46,-12 40,-20 46,-30" fill="none" stroke="#d8d0e0" stroke-width="5" stroke-linecap="round" opacity=".55"/>`
      );
    case 'katana':
      return (
        shape('M-6,-22 L6,-22 L6,30 L-6,30Z', '#1a1020', 3) +
        `<path d="M-6,-14 L6,-6 M-6,-4 L6,4 M-6,6 L6,14 M-6,16 L6,24" stroke="#c8102e" stroke-width="2.4"/>` +
        `<ellipse cx="0" cy="34" rx="16" ry="5" fill="${gold}" stroke="#0b0710" stroke-width="3"/>` +
        shape('M-5,38 L-6,300 L2,334 L6,300 L5,38Z', '#e8eef8', 4) +
        shape('M1,40 L1,300 L2,330 L6,300 L5,38Z', '#8a96c8', 0) +
        `<path d="M-3,60 L-4,290" stroke="#ffffff" stroke-width="2" opacity=".9"/>`
      );
    case 'fan': {
      const R = 112;
      let ribs = '';
      let d = '';
      for (let i = 0; i <= 10; i++) {
        const a = ((-62 + i * 12.4) * Math.PI) / 180;
        const x = Math.sin(a) * R;
        const y = 26 + Math.cos(a) * R;
        d += `${i ? 'L' : 'M'}${x.toFixed(1)},${y.toFixed(1)}`;
        ribs += `M0,26 L${(Math.sin(a) * R).toFixed(1)},${(26 + Math.cos(a) * R).toFixed(1)} `;
      }
      const inner = (r: number) => {
        let s = '';
        for (let i = 10; i >= 0; i--) {
          const a = ((-62 + i * 12.4) * Math.PI) / 180;
          s += `L${(Math.sin(a) * r).toFixed(1)},${(26 + Math.cos(a) * r).toFixed(1)}`;
        }
        return s;
      };
      return (
        shape(`${d}${inner(30)}Z`, '#d0102e', 4) +
        shape(`${d}${inner(R - 16)}Z`, '#140a12', 0) +
        `<path d="${ribs}" stroke="#0b0710" stroke-width="1.6" fill="none" opacity=".7"/>` +
        `<path d="${d}" fill="none" stroke="${gold}" stroke-width="2.5"/>` +
        butterfly(-30, 70, 0.8, gold, -20) +
        butterfly(26, 82, 0.6, gold, 16)
      );
    }
    case 'gun':
      return (
        shape('M-10,4 L10,4 L10,104 L-10,104Z', gold, 4) +
        shape('M2,6 L10,6 L10,102 L2,102Z', '#b87a10', 0) +
        `<path d="M-6,30 L-6,92" stroke="#fff8d0" stroke-width="2.4"/>` +
        `<path d="M-10,58 L10,58 M-10,70 L10,70" stroke="#0b0710" stroke-width="1.6"/>` +
        shape('M-6,104 L6,104 L6,112 L-6,112Z', '#2a2030', 3) +
        shape('M10,14 L26,22 L24,40 L10,34Z', '#2a2030', 3)
      );
    case 'cards':
      return [-2, -1, 0, 1, 2]
        .map(
          (i) =>
            `<g transform="rotate(${i * 15} 0 22)">` +
            shape('M-17,34 L17,34 L17,84 L-17,84Z', '#fffaf0', 3.5, 'rx="4"') +
            (i === 2
              ? `<text x="-11" y="50" font-family="Bangers, Anton, sans-serif" font-size="14" fill="#d8102e">A</text><path d="M0,58 C-8,50 -14,60 0,72 C14,60 8,50 0,58Z" fill="#d8102e"/>`
              : `<path d="M0,54 C-6,48 -10,56 0,64 C10,56 6,48 0,54Z" fill="${i % 2 ? '#0b0710' : '#d8102e'}"/>`) +
            `</g>`,
        )
        .join('');
    case 'card':
      return shape('M-16,30 L16,30 L16,76 L-16,76Z', '#fffaf0', 3.5) + `<path d="M0,46 C-7,39 -12,48 0,60 C12,48 7,39 0,46Z" fill="#d8102e"/>`;
    case 'deck':
      return (
        shape('M-20,28 L20,28 L20,82 L-20,82Z', '#7a0a18', 4) +
        `<path d="M-14,34 L14,34 L14,76 L-14,76Z" fill="none" stroke="${gold}" stroke-width="2"/>` +
        `<path d="M-20,82 L-17,86 L23,86 L20,82 M20,28 L23,32 L23,86" fill="#e8e0d0" stroke="#0b0710" stroke-width="2.5"/>`
      );
    case 'chips':
      return [0, 1, 2, 3]
        .map((i) => `<ellipse cx="0" cy="${54 - i * 7}" rx="18" ry="7" fill="${['#c8102e', gold, '#c8102e', gold][i]}" stroke="#0b0710" stroke-width="3"/>`)
        .join('');
    default:
      return '';
  }
}
