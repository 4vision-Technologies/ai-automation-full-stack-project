import fs from 'node:fs/promises';
import path from 'node:path';
import sharp from 'sharp';
import { BACKGROUNDS, THEMES } from './presets.js';
import { projectFile } from './store.js';

const PUBLIC_DIR = path.join(process.cwd(), 'public');

export const LOGICAL = {
  '9:16': { width: 1080, height: 1920 },
  '16:9': { width: 1920, height: 1080 },
  '1:1': { width: 1080, height: 1080 },
};

export function aspectDims(aspect = '9:16', resolution = '1080p') {
  const base = LOGICAL[aspect] || LOGICAL['9:16'];
  const factor = resolution === '4K' ? 2 : resolution === '720p' ? 2 / 3 : 1;
  const width = Math.round((base.width * factor) / 2) * 2;
  const height = Math.round((base.height * factor) / 2) * 2;
  return { width, height };
}

const escapeXml = (value = '') =>
  String(value)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&apos;');

function hexToRgb(hex) {
  const clean = String(hex || '#D8FF5F').replace('#', '');
  const full = clean.length === 3 ? clean.split('').map((c) => c + c).join('') : clean.padEnd(6, '0').slice(0, 6);
  return {
    r: parseInt(full.slice(0, 2), 16) || 216,
    g: parseInt(full.slice(2, 4), 16) || 255,
    b: parseInt(full.slice(4, 6), 16) || 95,
  };
}

function charUnit(ch) {
  if (ch === ' ') return 0.3;
  if (/[iljtfrI.,'!:;|]/.test(ch)) return 0.32;
  if (/[mwMW]/.test(ch)) return 0.92;
  if (/[A-Z]/.test(ch)) return 0.72;
  if (/[0-9]/.test(ch)) return 0.58;
  return 0.55;
}

function textWidth(text, fontSize, family = 'sans') {
  const factor = family === 'serif' ? 1.14 : 1.03;
  let units = 0;
  for (const ch of text) units += charUnit(ch);
  return units * fontSize * factor;
}

function wrapText(text, maxWidth, fontSize, family = 'sans') {
  const words = String(text || '').trim().split(/\s+/).filter(Boolean);
  if (!words.length) return [];
  const lines = [];
  let current = '';
  for (const word of words) {
    const candidate = current ? `${current} ${word}` : word;
    if (textWidth(candidate, fontSize, family) <= maxWidth || !current) {
      current = candidate;
    } else {
      lines.push(current);
      current = word;
    }
  }
  if (current) lines.push(current);
  return lines;
}

function fitText(text, { maxWidth, maxLines, maxSize, minSize, family = 'sans', lineHeight = 1.04 }) {
  let size = maxSize;
  let lines = wrapText(text, maxWidth, size, family);
  while ((lines.length > maxLines || lines.some((l) => textWidth(l, size, family) > maxWidth)) && size > minSize) {
    size -= 2;
    lines = wrapText(text, maxWidth, size, family);
  }
  if (lines.length > maxLines) {
    lines = lines.slice(0, maxLines);
    let last = lines[maxLines - 1];
    while (last.length > 2 && textWidth(`${last}…`, size, family) > maxWidth) last = last.slice(0, -1);
    lines[maxLines - 1] = `${last.replace(/[\s,.;:]+$/, '')}…`;
  }
  return { lines, fontSize: size, lineHeight: Math.round(size * lineHeight) };
}

const LAYOUTS = {
  '9:16': {
    brand: { x: 64, y: 78, mark: 42 },
    progress: { x: 64, y: 166, w: 952 },
    kicker: { x: 64, y: 284 },
    headline: { x: 64, top: 352, maxW: 952, maxLines: 3, maxSize: 112, minSize: 62 },
    card: { x: 570, y: 736, w: 444, h: 560, radius: 44 },
    caption: { x: 56, bottom: 1572, w: 968, maxSize: 46, minSize: 32, maxLines: 4, fourLineMaxSize: 34 },
    footerY: 1646,
    dividerY: 660,
  },
  '16:9': {
    brand: { x: 80, y: 72, mark: 40 },
    progress: { x: 80, y: 150, w: 1760 },
    kicker: { x: 88, y: 242 },
    headline: { x: 88, top: 308, maxW: 1080, maxLines: 3, maxSize: 108, minSize: 60 },
    card: { x: 1318, y: 200, w: 474, h: 640, radius: 46 },
    caption: { x: 80, bottom: 996, w: 1130, maxSize: 44, minSize: 30, maxLines: 4 },
    footerY: 1040,
    dividerY: 742,
  },
  '1:1': {
    brand: { x: 56, y: 54, mark: 36 },
    progress: { x: 56, y: 122, w: 968 },
    kicker: { x: 58, y: 214 },
    headline: { x: 58, top: 268, maxW: 632, maxLines: 4, maxSize: 88, minSize: 50 },
    card: { x: 716, y: 196, w: 306, h: 410, radius: 38 },
    caption: { x: 54, bottom: 1012, w: 972, maxSize: 42, minSize: 30, maxLines: 4 },
    footerY: 1052,
    dividerY: 640,
  },
};

function buildBaseSvg({ layout, accent, card, project }) {
  const parts = [];
  parts.push(`<defs>
    <linearGradient id="topShade" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#07090c" stop-opacity="0.72"/>
      <stop offset="0.34" stop-color="#07090c" stop-opacity="0.16"/>
      <stop offset="0.72" stop-color="#07090c" stop-opacity="0.3"/>
      <stop offset="1" stop-color="#07090c" stop-opacity="0.9"/>
    </linearGradient>
    <radialGradient id="glow" cx="0.78" cy="0.52" r="0.48">
      <stop offset="0" stop-color="${accent}" stop-opacity="0.26"/>
      <stop offset="1" stop-color="${accent}" stop-opacity="0"/>
    </radialGradient>
  </defs>`);
  parts.push(`<rect x="0" y="0" width="${layout.lw}" height="${layout.lh}" fill="url(#topShade)"/>`);
  parts.push(`<rect x="0" y="0" width="${layout.lw}" height="${layout.lh}" fill="url(#glow)"/>`);

  const ringCx = card.x + card.w / 2;
  const ringCy = card.y + card.h / 2;
  parts.push(`<circle cx="${ringCx}" cy="${ringCy}" r="${Math.round(card.w * 0.78)}" fill="none" stroke="${accent}" stroke-opacity="0.24" stroke-width="2" stroke-dasharray="3 14"/>`);
  parts.push(`<circle cx="${ringCx}" cy="${ringCy}" r="${Math.round(card.w * 0.92)}" fill="none" stroke="#ffffff" stroke-opacity="0.1" stroke-width="1.5"/>`);

  const plate = 14;
  parts.push(`<rect x="${card.x - 8 + plate}" y="${card.y - 8 + plate}" width="${card.w + 16}" height="${card.h + 16}" rx="${card.radius + 10}" fill="${accent}" fill-opacity="0.94"/>`);
  parts.push(`<rect x="${card.x - 9}" y="${card.y - 9}" width="${card.w + 18}" height="${card.h + 18}" rx="${card.radius + 10}" fill="#0b0c0e" fill-opacity="0.72"/>`);

  if (card.imageMissing) {
    const initial = escapeXml((project.character?.name || 'O').charAt(0).toUpperCase());
    parts.push(`<rect x="${card.x}" y="${card.y}" width="${card.w}" height="${card.h}" rx="${card.radius}" fill="#15171b"/>`);
    parts.push(`<text x="${card.x + card.w / 2}" y="${card.y + card.h / 2 + card.h * 0.14}" text-anchor="middle" font-family="Georgia, serif" font-weight="700" font-size="${Math.round(card.h * 0.42)}" fill="${accent}">${initial}</text>`);
  }
  return parts.join('');
}

function buildLayoutSvg({ layout, project, scene, sceneIndex, totalScenes, accent, caption, card }) {
  const parts = [];
  const creator = project.reference?.creator || 'Original';
  const brandY = layout.brand.y;
  const mark = layout.brand.mark;

  // Brand lockup
  parts.push(`<rect x="${layout.brand.x}" y="${brandY}" width="${mark}" height="${mark}" rx="${Math.round(mark * 0.3)}" fill="${accent}"/>`);
  const px = layout.brand.x + mark * 0.34;
  const py = brandY + mark * 0.27;
  parts.push(`<path d="M ${px} ${py} L ${px + mark * 0.34} ${brandY + mark * 0.5} L ${px} ${brandY + mark * 0.73} Z" fill="#0b0c0e"/>`);
  parts.push(`<text x="${layout.brand.x + mark + 16}" y="${brandY + mark * 0.7}" font-family="Arial, Helvetica, sans-serif" font-weight="700" font-size="${Math.round(mark * 0.56)}" letter-spacing="${Math.round(mark * 0.16)}" fill="#F5F1E8">4VISION</text>`);

  const chipText = `${String(sceneIndex + 1).padStart(2, '0')} / ${String(totalScenes).padStart(2, '0')}`;
  const chipW = 132;
  const chipH = Math.round(mark * 0.94);
  parts.push(`<rect x="${layout.lw - layout.brand.x - chipW}" y="${brandY + (mark - chipH) / 2}" width="${chipW}" height="${chipH}" rx="${chipH / 2}" fill="#0b0c0e" fill-opacity="0.62" stroke="#ffffff" stroke-opacity="0.2"/>`);
  parts.push(`<text x="${layout.lw - layout.brand.x - chipW / 2}" y="${brandY + mark / 2 + chipH * 0.19}" text-anchor="middle" font-family="Arial, Helvetica, sans-serif" font-weight="700" font-size="${Math.round(chipH * 0.4)}" letter-spacing="2" fill="#ffffff">${chipText}</text>`);

  // Progress
  const prog = layout.progress;
  parts.push(`<rect x="${prog.x}" y="${prog.y}" width="${prog.w}" height="4" rx="2" fill="#ffffff" fill-opacity="0.2"/>`);
  parts.push(`<rect x="${prog.x}" y="${prog.y - 2}" width="${Math.max(12, Math.round((prog.w * (sceneIndex + 1)) / totalScenes))}" height="8" rx="4" fill="${accent}"/>`);

  // Kicker
  parts.push(`<rect x="${layout.kicker.x}" y="${layout.kicker.y - 15}" width="34" height="3" fill="${accent}"/>`);
  const kicker = `SCENE ${String(sceneIndex + 1).padStart(2, '0')}  ·  ${String(scene.label || 'The story').toUpperCase()}`;
  parts.push(`<text x="${layout.kicker.x + 46}" y="${layout.kicker.y - 7}" font-family="Arial, Helvetica, sans-serif" font-weight="700" font-size="22" letter-spacing="4" fill="${accent}">${escapeXml(kicker)}</text>`);

  // Headline
  const hl = layout.headline;
  const head = fitText(scene.onScreenText || scene.title || 'The big idea', {
    maxWidth: hl.maxW,
    maxLines: hl.maxLines,
    maxSize: hl.maxSize,
    minSize: hl.minSize,
    family: 'serif',
    lineHeight: 1.03,
  });
  let baseY = hl.top + Math.round(head.fontSize * 0.84);
  head.lines.forEach((line, i) => {
    parts.push(`<text x="${hl.x}" y="${baseY + i * head.lineHeight}" font-family="Georgia, 'Times New Roman', serif" font-weight="700" font-size="${head.fontSize}" letter-spacing="-2" fill="#F6F2E8">${escapeXml(line)}</text>`);
  });
  const headlineBottom = hl.top + head.lines.length * head.lineHeight;
  parts.push(`<rect x="${hl.x}" y="${headlineBottom + 10}" width="118" height="10" rx="5" fill="${accent}"/>`);

  // Subtle divider / meta
  const metaX = hl.x;
  if (layout === LAYOUTS['9:16'] || layout === LAYOUTS['16:9']) {
    const metaY = headlineBottom + 58;
    parts.push(`<line x1="${metaX}" y1="${metaY}" x2="${metaX + 320}" y2="${metaY}" stroke="#ffffff" stroke-opacity="0.18" stroke-width="1.5"/>`);
    parts.push(`<text x="${metaX}" y="${metaY + 36}" font-family="Arial, Helvetica, sans-serif" font-weight="700" font-size="19" letter-spacing="3" fill="#ffffff" fill-opacity="0.58">WITH ${escapeXml((project.character?.name || 'Your character').toUpperCase())}</text>`);
    parts.push(`<text x="${metaX}" y="${metaY + 66}" font-family="Arial, Helvetica, sans-serif" font-weight="400" font-size="21" fill="#ffffff" fill-opacity="0.72">${escapeXml(scene.camera || 'Cinematic frame')}</text>`);
  }

  // Character expression pill
  const expr = String(scene.expression || project.character?.expression || 'Grounded').toUpperCase();
  const pillText = `EXPRESSION · ${expr}`;
  const pillW = Math.max(226, Math.round(textWidth(pillText, 19) + 56));
  const pillH = 50;
  const pillX = card.x + card.w - pillW + 6;
  const pillY = card.y + card.h - pillH / 2 - 2;
  parts.push(`<rect x="${pillX}" y="${pillY}" width="${pillW}" height="${pillH}" rx="${pillH / 2}" fill="#0b0c0e" stroke="${accent}" stroke-opacity="0.72" stroke-width="2"/>`);
  parts.push(`<text x="${pillX + pillW / 2}" y="${pillY + 32}" text-anchor="middle" font-family="Arial, Helvetica, sans-serif" font-weight="700" font-size="19" letter-spacing="2" fill="${accent}">${escapeXml(pillText)}</text>`);

  // Caption
  if (caption) {
    const c = layout.caption;
    const boxH = caption.lines.length * caption.lineHeight + 56;
    const boxY = c.bottom - boxH;
    parts.push(`<rect x="${c.x}" y="${boxY}" width="${c.w}" height="${boxH}" rx="34" fill="#08090b" fill-opacity="0.8" stroke="#ffffff" stroke-opacity="0.16" stroke-width="2"/>`);
    parts.push(`<rect x="${c.x}" y="${boxY + 26}" width="6" height="${boxH - 52}" rx="3" fill="${accent}"/>`);
    caption.lines.forEach((line, i) => {
      parts.push(`<text x="${c.x + c.w / 2}" y="${boxY + 28 + Math.round(caption.fontSize * 0.82) + i * caption.lineHeight}" text-anchor="middle" font-family="Arial, Helvetica, sans-serif" font-weight="700" font-size="${caption.fontSize}" fill="#FFFFFF">${escapeXml(line)}</text>`);
    });
  }

  // Footer
  const footerY = layout.footerY;
  parts.push(`<text x="${layout.brand.x}" y="${footerY}" font-family="Arial, Helvetica, sans-serif" font-weight="700" font-size="18" letter-spacing="3" fill="#ffffff" fill-opacity="0.48">4VISION TECHNOLOGIES</text>`);
  parts.push(`<text x="${layout.lw - layout.brand.x}" y="${footerY}" text-anchor="end" font-family="Arial, Helvetica, sans-serif" font-weight="400" font-size="18" letter-spacing="1.5" fill="#ffffff" fill-opacity="0.48">${escapeXml(creator.toUpperCase())}</text>`);

  return parts.join('');
}

async function fileExists(file) {
  try {
    await fs.access(file);
    return true;
  } catch {
    return false;
  }
}

export async function resolveCharacterPath(project) {
  const character = project.character || {};
  if (character.presetId) {
    const presetFile = path.join(PUBLIC_DIR, 'assets', 'characters', `${character.presetId}.png`);
    if (await fileExists(presetFile)) return presetFile;
  }
  if (character.imageFile) {
    const customFile = projectFile(project.id, 'assets', character.imageFile);
    if (await fileExists(customFile)) return customFile;
  }
  return null;
}

async function resolveBackgroundPath(bgKey) {
  const bg = BACKGROUNDS.find((item) => item.id === bgKey);
  if (!bg) return null;
  const file = path.join(PUBLIC_DIR, 'assets', 'backgrounds', bg.file);
  return (await fileExists(file)) ? file : null;
}

async function makeBackground(bgKey, accent, width, height, grade, palette = []) {
  const file = await resolveBackgroundPath(bgKey);
  if (file) {
    let pipe = sharp(file).resize(width, height, { fit: 'cover', position: 'centre' });
    if (grade === 'noir') {
      pipe = pipe.greyscale().modulate({ brightness: 0.78 });
    } else if (grade === 'vivid') {
      pipe = pipe.modulate({ brightness: 0.78, saturation: 1.22 });
    } else if (grade === 'teal') {
      pipe = pipe.modulate({ brightness: 0.76, saturation: 0.96 });
    } else if (grade === 'none') {
      pipe = pipe.modulate({ brightness: 0.86, saturation: 1 });
    } else {
      pipe = pipe.modulate({ brightness: 0.78, saturation: 0.94 });
    }
    let buffer = await pipe.png().toBuffer();
    if (grade === 'warm') {
      buffer = await sharp(buffer)
        .composite([{ input: { create: { width, height, channels: 4, background: { r: 255, g: 138, b: 62, alpha: 0.12 } } }, blend: 'soft-light' }])
        .png()
        .toBuffer();
    } else if (grade === 'teal') {
      buffer = await sharp(buffer)
        .composite([{ input: { create: { width, height, channels: 4, background: { r: 0, g: 138, b: 150, alpha: 0.14 } } }, blend: 'soft-light' }])
        .png()
        .toBuffer();
    }
    return buffer;
  }
  const rgb = hexToRgb(accent);
  const c1 = palette[2] || '#14161a';
  const c2 = palette[0] || accent;
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height}" viewBox="0 0 1080 1920" preserveAspectRatio="xMidYMid slice">
    <defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="${c1}"/><stop offset="0.6" stop-color="#101218"/><stop offset="1" stop-color="${c2}"/></linearGradient><radialGradient id="r" cx="0.72" cy="0.42" r="0.55"><stop offset="0" stop-color="rgb(${rgb.r},${rgb.g},${rgb.b})" stop-opacity="0.55"/><stop offset="1" stop-color="rgb(${rgb.r},${rgb.g},${rgb.b})" stop-opacity="0"/></radialGradient></defs>
    <rect width="1080" height="1920" fill="url(#g)"/><rect width="1080" height="1920" fill="url(#r)"/>
    <circle cx="760" cy="820" r="520" fill="none" stroke="#fff" stroke-opacity="0.08" stroke-width="2"/>
    <circle cx="760" cy="820" r="360" fill="none" stroke="#fff" stroke-opacity="0.06" stroke-width="2"/>
  </svg>`;
  return sharp(Buffer.from(svg)).resize(width, height, { fit: 'cover' }).png().toBuffer();
}

async function makeCharacterCard(imagePath, width, height, radius) {
  const w = Math.max(2, Math.round(width));
  const h = Math.max(2, Math.round(height));
  const r = Math.max(2, Math.round(radius));
  const image = await sharp(imagePath)
    .rotate()
    .resize(w, h, { fit: 'cover', position: 'top' })
    .png()
    .toBuffer();
  const mask = Buffer.from(`<svg xmlns="http://www.w3.org/2000/svg" width="${w}" height="${h}"><rect width="${w}" height="${h}" rx="${r}" ry="${r}" fill="#fff"/></svg>`);
  return sharp(image).composite([{ input: mask, blend: 'dest-in' }]).png().toBuffer();
}

export async function generateFrame(project, scene, sceneIndex, options = {}) {
  const aspect = LOGICAL[options.aspect] ? options.aspect : '9:16';
  const logical = LOGICAL[aspect];
  const width = Math.max(2, Math.round(options.width || logical.width));
  const height = Math.max(2, Math.round(options.height || logical.height));
  const scale = width / logical.width;
  const layout = { ...LAYOUTS[aspect], lw: logical.width, lh: logical.height };
  const totalScenes = options.totalScenes || project.script?.scenes?.length || 1;
  const theme = THEMES[project.dna?.theme] || THEMES.creative;
  const accent = project.character?.accent || project.dna?.palette?.[0] || theme.palette[0] || '#D8FF5F';
  const grade = options.grade || project.edit?.settings?.colorGrade || 'warm';
  const showCaptions = options.captions ?? project.edit?.settings?.captions ?? true;
  const captionStyle = options.captionStyle || project.edit?.settings?.captionStyle || 'bold';

  const bgBuffer = await makeBackground(scene.bgKey, accent, width, height, grade, project.dna?.palette || theme.palette);

  const charPath = await resolveCharacterPath(project);
  const card = { ...layout.card };
  card.imageMissing = !charPath;
  const cardWidth = Math.round(card.w * scale);
  const cardHeight = Math.round(card.h * scale);
  let cardBuffer = null;
  if (charPath) {
    try {
      cardBuffer = await makeCharacterCard(charPath, cardWidth, cardHeight, layout.card.radius * scale);
    } catch {
      card.imageMissing = true;
    }
  }

  let caption = null;
  if (showCaptions && scene.vo) {
    const c = layout.caption;
    const captionOpts = {
      maxWidth: c.w - 96,
      maxLines: c.maxLines,
      maxSize: c.maxSize,
      minSize: c.minSize,
      family: 'sans',
      lineHeight: 1.26,
    };
    let fitted = fitText(scene.vo, captionOpts);
    if (fitted.lines.length > 3 && c.fourLineMaxSize && fitted.fontSize > c.fourLineMaxSize) {
      fitted = fitText(scene.vo, { ...captionOpts, maxSize: c.fourLineMaxSize });
    }
    caption = {
      lines: fitted.lines,
      fontSize: fitted.fontSize,
      lineHeight: Math.round(fitted.fontSize * 1.26),
    };
  }

  const baseSvg = buildBaseSvg({ layout, accent, card, project });
  const overlaySvg = buildLayoutSvg({
    layout,
    project,
    scene,
    sceneIndex,
    totalScenes,
    accent,
    caption,
    card,
  });
  const wrapSvg = (inner) =>
    Buffer.from(
      `<svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height}" viewBox="0 0 ${logical.width} ${logical.height}">${inner}</svg>`
    );

  const layers = [{ input: wrapSvg(baseSvg), left: 0, top: 0 }];
  if (cardBuffer) {
    layers.push({
      input: cardBuffer,
      left: Math.round(card.x * scale),
      top: Math.round(card.y * scale),
    });
  }
  layers.push({ input: wrapSvg(overlaySvg), left: 0, top: 0 });

  return sharp(bgBuffer).composite(layers).png({ compressionLevel: 6 }).toBuffer();
}

export async function generateCover(project) {
  const width = 1280;
  const height = 720;
  const scenes = project.script?.scenes || [];
  if (scenes.length) {
    const scene = scenes.find((s) => s.label?.toLowerCase().includes('hook')) || scenes[0];
    return generateFrame(project, scene, 0, {
      aspect: '16:9',
      width,
      height,
      captions: false,
      totalScenes: scenes.length,
    });
  }
  const theme = THEMES[project.dna?.theme] || THEMES.creative;
  const accent = project.dna?.palette?.[0] || theme.palette[0] || '#D8FF5F';
  const title = project.script?.title || project.title || 'New original';
  const titleLines = wrapText(title, 800, 64, 'serif').slice(0, 3);
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height}" viewBox="0 0 1280 720">
    <defs>
      <linearGradient id="bg" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#111419"/><stop offset="0.62" stop-color="#15181e"/><stop offset="1" stop-color="${accent}" stop-opacity="0.72"/></linearGradient>
      <radialGradient id="glow" cx="0.84" cy="0.28" r="0.55"><stop offset="0" stop-color="${accent}" stop-opacity="0.55"/><stop offset="1" stop-color="${accent}" stop-opacity="0"/></radialGradient>
    </defs>
    <rect width="1280" height="720" fill="url(#bg)"/><rect width="1280" height="720" fill="url(#glow)"/>
    <circle cx="1010" cy="360" r="300" fill="none" stroke="#fff" stroke-opacity="0.14" stroke-width="2" stroke-dasharray="3 16"/>
    <circle cx="1010" cy="360" r="210" fill="none" stroke="#fff" stroke-opacity="0.1" stroke-width="2"/>
    <rect x="64" y="56" width="40" height="40" rx="12" fill="${accent}"/><path d="M77 67 L91 76 L77 85 Z" fill="#0b0c0e"/>
    <text x="120" y="84" font-family="Arial, sans-serif" font-weight="700" font-size="23" letter-spacing="5" fill="#F5F1E8">4VISION</text>
    <text x="64" y="196" font-family="Arial, sans-serif" font-weight="700" font-size="18" letter-spacing="4" fill="${accent}">${escapeXml((project.dna?.niche || 'NEW ORIGINAL').toUpperCase())}</text>
    ${titleLines.map((line, i) => `<text x="64" y="${282 + i * 72}" font-family="Georgia, serif" font-weight="700" font-size="66" letter-spacing="-1.5" fill="#F6F2E8">${escapeXml(line)}</text>`).join('')}
    <rect x="64" y="${330 + titleLines.length * 72}" width="100" height="8" rx="4" fill="${accent}"/>
  </svg>`;
  return sharp(Buffer.from(svg)).png().toBuffer();
}

export async function generateProductionFrames(project, onProgress) {
  const scenes = project.script?.scenes || [];
  const framesDir = projectFile(project.id, 'frames');
  await fs.rm(framesDir, { recursive: true, force: true });
  await fs.mkdir(framesDir, { recursive: true });
  const results = [];
  for (let i = 0; i < scenes.length; i += 1) {
    const scene = scenes[i];
    const buffer = await generateFrame(project, scene, i, {
      aspect: '9:16',
      width: 1080,
      height: 1920,
      captions: true,
      totalScenes: scenes.length,
    });
    const fileName = `scene-${String(i + 1).padStart(2, '0')}.png`;
    await fs.writeFile(path.join(framesDir, fileName), buffer);
    results.push({
      sceneId: scene.id,
      index: i + 1,
      fileName,
      url: `/files/projects/${project.id}/frames/${fileName}?v=${project.rev}`,
      status: 'ready',
    });
    if (onProgress) onProgress((i + 1) / scenes.length);
  }
  return results;
}
