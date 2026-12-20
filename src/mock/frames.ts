import type { Character, Project, ProjectSummary, Scene } from '../types';
import { BACKGROUNDS, CHARACTER_PRESETS } from './presets';

/**
 * Client-side mock of the frame/cover renderer (port of server/frames.js).
 * Paints backgrounds, the character card, typography, captions and brand kit
 * onto a canvas and returns a data URL — so the mockup needs no backend.
 */

export interface FrameOptions {
  aspect?: string;
  w?: number;
  h?: number;
  captions?: boolean;
  grade?: string;
  totalScenes?: number;
}

const SERIF = '"Iowan Old Style", "Palatino Linotype", Palatino, Georgia, serif';
const SANS = '"Avenir Next", "Helvetica Neue", Arial, sans-serif';

const LOGICAL: Record<string, { width: number; height: number }> = {
  '9:16': { width: 1080, height: 1920 },
  '16:9': { width: 1920, height: 1080 },
  '1:1': { width: 1080, height: 1080 },
};

const LAYOUTS: Record<string, any> = {
  '9:16': {
    brand: { x: 64, y: 78, mark: 42 },
    progress: { x: 64, y: 166, w: 952 },
    kicker: { x: 64, y: 284 },
    headline: { x: 64, top: 352, maxW: 952, maxLines: 3, maxSize: 112, minSize: 62 },
    card: { x: 570, y: 736, w: 444, h: 560, radius: 44 },
    caption: { x: 56, bottom: 1572, w: 968, maxSize: 46, minSize: 32, maxLines: 4, fourLineMaxSize: 34 },
    footerY: 1646,
  },
  '16:9': {
    brand: { x: 80, y: 72, mark: 40 },
    progress: { x: 80, y: 150, w: 1760 },
    kicker: { x: 88, y: 242 },
    headline: { x: 88, top: 308, maxW: 1080, maxLines: 3, maxSize: 108, minSize: 60 },
    card: { x: 1318, y: 200, w: 474, h: 640, radius: 46 },
    caption: { x: 80, bottom: 996, w: 1130, maxSize: 44, minSize: 30, maxLines: 4 },
    footerY: 1040,
  },
  '1:1': {
    brand: { x: 56, y: 54, mark: 36 },
    progress: { x: 56, y: 122, w: 968 },
    kicker: { x: 58, y: 214 },
    headline: { x: 58, top: 268, maxW: 632, maxLines: 4, maxSize: 88, minSize: 50 },
    card: { x: 716, y: 196, w: 306, h: 410, radius: 38 },
    caption: { x: 54, bottom: 1012, w: 972, maxSize: 42, minSize: 30, maxLines: 4 },
    footerY: 1052,
  },
};

/* ------------------------------------------------------------------ */
/* Image cache + preload                                               */
/* ------------------------------------------------------------------ */

const images = new Map<string, HTMLImageElement>();

function loadImage(url: string): Promise<HTMLImageElement | null> {
  return new Promise((resolve) => {
    const img = new Image();
    img.decoding = 'async';
    img.onload = () => {
      images.set(url, img);
      resolve(img);
    };
    img.onerror = () => resolve(null);
    img.src = url;
  });
}

export function loadMockImage(url: string): Promise<HTMLImageElement | null> {
  const cached = images.get(url);
  if (cached) return Promise.resolve(cached);
  return loadImage(url);
}

let preloadPromise: Promise<void> | null = null;

export function preloadFrameAssets(): Promise<void> {
  if (preloadPromise) return preloadPromise;
  const urls = [
    ...BACKGROUNDS.map((bg) => `/assets/backgrounds/${bg.file}`),
    ...CHARACTER_PRESETS.map((item) => `/assets/characters/${item.id}.png`),
  ];
  preloadPromise = Promise.all(urls.map((url) => loadMockImage(url))).then(() => undefined);
  return preloadPromise;
}

/* ------------------------------------------------------------------ */
/* Small drawing helpers                                               */
/* ------------------------------------------------------------------ */

function hexToRgb(hex: string) {
  const clean = String(hex || '#D8FF5F').replace('#', '');
  const full = clean.length === 3 ? clean.split('').map((c) => c + c).join('') : clean.padEnd(6, '0').slice(0, 6);
  return {
    r: parseInt(full.slice(0, 2), 16) || 216,
    g: parseInt(full.slice(2, 4), 16) || 255,
    b: parseInt(full.slice(4, 6), 16) || 95,
  };
}

function roundRect(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, h: number, r: number) {
  const radius = Math.max(0, Math.min(r, w / 2, h / 2));
  ctx.beginPath();
  ctx.moveTo(x + radius, y);
  ctx.arcTo(x + w, y, x + w, y + h, radius);
  ctx.arcTo(x + w, y + h, x, y + h, radius);
  ctx.arcTo(x, y + h, x, y, radius);
  ctx.arcTo(x, y, x + w, y, radius);
  ctx.closePath();
}

function drawCoverImage(
  ctx: CanvasRenderingContext2D,
  img: HTMLImageElement,
  x: number,
  y: number,
  w: number,
  h: number,
  position: 'center' | 'top' = 'center'
) {
  const iw = img.naturalWidth || img.width;
  const ih = img.naturalHeight || img.height;
  if (!iw || !ih) return;
  const scale = Math.max(w / iw, h / ih);
  const dw = iw * scale;
  const dh = ih * scale;
  const dx = x + (w - dw) / 2;
  const dy = position === 'top' ? y : y + (h - dh) / 2;
  ctx.drawImage(img, dx, dy, dw, dh);
}

function spacedText(
  ctx: CanvasRenderingContext2D,
  text: string,
  x: number,
  y: number,
  spacing: number,
  align: 'left' | 'center' | 'right' = 'left'
) {
  const chars = [...text];
  const widths = chars.map((ch) => ctx.measureText(ch).width);
  const total = widths.reduce((sum, w) => sum + w, 0) + spacing * Math.max(0, chars.length - 1);
  let cursor = align === 'center' ? x - total / 2 : align === 'right' ? x - total : x;
  const previousAlign = ctx.textAlign;
  ctx.textAlign = 'left';
  chars.forEach((ch, i) => {
    ctx.fillText(ch, cursor, y);
    cursor += widths[i] + spacing;
  });
  ctx.textAlign = previousAlign;
  return total;
}

function wrapLines(ctx: CanvasRenderingContext2D, text: string, maxWidth: number) {
  const words = String(text || '').trim().split(/\s+/).filter(Boolean);
  if (!words.length) return [] as string[];
  const lines: string[] = [];
  let current = '';
  for (const word of words) {
    const candidate = current ? `${current} ${word}` : word;
    if (ctx.measureText(candidate).width <= maxWidth || !current) {
      current = candidate;
    } else {
      lines.push(current);
      current = word;
    }
  }
  if (current) lines.push(current);
  return lines;
}

function fitText(
  ctx: CanvasRenderingContext2D,
  text: string,
  opts: {
    maxWidth: number;
    maxLines: number;
    maxSize: number;
    minSize: number;
    family: string;
    weight?: number;
    lineHeight?: number;
  }
) {
  const { maxWidth, maxLines, maxSize, minSize, family, weight = 700, lineHeight = 1.03 } = opts;
  let size = maxSize;
  const setFont = (s: number) => {
    ctx.font = `${weight} ${s}px ${family}`;
  };
  setFont(size);
  let lines = wrapLines(ctx, text, maxWidth);
  while ((lines.length > maxLines || lines.some((l) => ctx.measureText(l).width > maxWidth)) && size > minSize) {
    size -= 2;
    setFont(size);
    lines = wrapLines(ctx, text, maxWidth);
  }
  if (lines.length > maxLines) {
    lines = lines.slice(0, maxLines);
    let last = lines[maxLines - 1];
    while (last.length > 2 && ctx.measureText(`${last}…`).width > maxWidth) last = last.slice(0, -1);
    lines[maxLines - 1] = `${last.replace(/[\s,.;:]+$/, '')}…`;
  }
  return { lines, fontSize: size, lineHeight: Math.round(size * lineHeight) };
}

/* ------------------------------------------------------------------ */
/* Frame painting                                                      */
/* ------------------------------------------------------------------ */

function resolveBgImage(bgKey: string): HTMLImageElement | null {
  const bg = BACKGROUNDS.find((item) => item.id === bgKey);
  if (!bg) return null;
  const url = `/assets/backgrounds/${bg.file}`;
  const img = images.get(url);
  if (img) return img;
  void loadMockImage(url);
  return null;
}

function characterImageUrl(character?: Character | null): string | null {
  if (!character) return null;
  if (character.presetId) return `/assets/characters/${character.presetId}.png`;
  if (character.imageUrl) return character.imageUrl;
  return null;
}

function resolveCharacterImage(character?: Character | null): HTMLImageElement | null {
  const url = characterImageUrl(character);
  if (!url) return null;
  const img = images.get(url);
  if (img) return img;
  void loadMockImage(url);
  return null;
}

function applyGrade(ctx: CanvasRenderingContext2D, grade: string, w: number, h: number) {
  ctx.save();
  if (grade === 'noir') {
    ctx.fillStyle = 'rgba(10, 12, 16, 0.34)';
    ctx.fillRect(0, 0, w, h);
    ctx.globalCompositeOperation = 'saturation';
    ctx.fillStyle = 'rgba(128, 128, 128, 0.92)';
    ctx.fillRect(0, 0, w, h);
  } else if (grade === 'vivid') {
    ctx.fillStyle = 'rgba(216, 255, 95, 0.1)';
    ctx.globalCompositeOperation = 'soft-light';
    ctx.fillRect(0, 0, w, h);
  } else if (grade === 'teal') {
    ctx.fillStyle = 'rgba(0, 148, 158, 0.24)';
    ctx.globalCompositeOperation = 'soft-light';
    ctx.fillRect(0, 0, w, h);
  } else if (grade === 'none') {
    ctx.fillStyle = 'rgba(6, 8, 10, 0.14)';
    ctx.fillRect(0, 0, w, h);
  } else {
    ctx.fillStyle = 'rgba(255, 138, 62, 0.2)';
    ctx.globalCompositeOperation = 'soft-light';
    ctx.fillRect(0, 0, w, h);
  }
  ctx.restore();
  ctx.save();
  ctx.fillStyle = 'rgba(6, 8, 10, 0.2)';
  ctx.fillRect(0, 0, w, h);
  ctx.restore();
}

function paintFrame(
  canvas: HTMLCanvasElement,
  project: Project,
  scene: Scene,
  sceneIndex: number,
  totalScenes: number,
  options: FrameOptions
) {
  const aspect = LAYOUTS[options.aspect || ''] ? options.aspect! : '9:16';
  const logical = LOGICAL[aspect];
  const layout = LAYOUTS[aspect];
  const lw = logical.width;
  const lh = logical.height;
  const width = Math.max(2, Math.round(options.w || logical.width / 2));
  const height = Math.max(2, Math.round(options.h || logical.height / 2));
  canvas.width = width;
  canvas.height = height;
  const ctx = canvas.getContext('2d');
  if (!ctx) return;

  ctx.setTransform(width / lw, 0, 0, height / lh, 0, 0);
  ctx.textBaseline = 'alphabetic';

  const palette: string[] = project.dna?.palette || ['#D8FF5F', '#E0B070', '#1B1D22', '#F4EFE3'];
  const accent = project.character?.accent || palette[0] || '#D8FF5F';
  const grade = options.grade || project.edit?.settings?.colorGrade || 'warm';
  const showCaptions = options.captions ?? project.edit?.settings?.captions ?? true;
  const creator = project.reference?.creator || 'Original';

  // 1. Background
  const bgImg = resolveBgImage(scene.bgKey);
  if (bgImg) {
    ctx.save();
    if (grade === 'noir' && 'filter' in ctx) ctx.filter = 'grayscale(1) brightness(0.86)';
    else if (grade === 'vivid' && 'filter' in ctx) ctx.filter = 'saturate(1.28) brightness(0.86)';
    else if ('filter' in ctx) ctx.filter = grade === 'teal' ? 'brightness(0.84) saturate(1.02)' : 'brightness(0.86)';
    drawCoverImage(ctx, bgImg, 0, 0, lw, lh, 'center');
    ctx.restore();
    applyGrade(ctx, grade, lw, lh);
  } else {
    const grad = ctx.createLinearGradient(0, 0, lw, lh);
    grad.addColorStop(0, palette[2] || '#14161a');
    grad.addColorStop(0.6, '#101218');
    grad.addColorStop(1, palette[0] || accent);
    ctx.fillStyle = grad;
    ctx.fillRect(0, 0, lw, lh);
  }

  // 2. Top/bottom shade + accent glow
  const shade = ctx.createLinearGradient(0, 0, 0, lh);
  shade.addColorStop(0, 'rgba(7, 9, 12, 0.72)');
  shade.addColorStop(0.34, 'rgba(7, 9, 12, 0.16)');
  shade.addColorStop(0.72, 'rgba(7, 9, 12, 0.3)');
  shade.addColorStop(1, 'rgba(7, 9, 12, 0.9)');
  ctx.fillStyle = shade;
  ctx.fillRect(0, 0, lw, lh);

  const card = layout.card;
  const cardCx = card.x + card.w / 2;
  const cardCy = card.y + card.h / 2;
  const rgb = hexToRgb(accent);
  const glow = ctx.createRadialGradient(lw * 0.78, lh * 0.5, 0, lw * 0.78, lh * 0.5, lw * 0.56);
  glow.addColorStop(0, `rgba(${rgb.r}, ${rgb.g}, ${rgb.b}, 0.26)`);
  glow.addColorStop(1, `rgba(${rgb.r}, ${rgb.g}, ${rgb.b}, 0)`);
  ctx.fillStyle = glow;
  ctx.fillRect(0, 0, lw, lh);

  // 3. Rings
  ctx.save();
  ctx.strokeStyle = `rgba(${rgb.r}, ${rgb.g}, ${rgb.b}, 0.24)`;
  ctx.lineWidth = 2;
  ctx.setLineDash([3, 14]);
  ctx.beginPath();
  ctx.arc(cardCx, cardCy, Math.round(card.w * 0.78), 0, Math.PI * 2);
  ctx.stroke();
  ctx.setLineDash([]);
  ctx.strokeStyle = 'rgba(255, 255, 255, 0.1)';
  ctx.lineWidth = 1.5;
  ctx.beginPath();
  ctx.arc(cardCx, cardCy, Math.round(card.w * 0.92), 0, Math.PI * 2);
  ctx.stroke();
  ctx.restore();

  // 4. Character plates (accent offset + dark frame)
  ctx.fillStyle = `rgba(${rgb.r}, ${rgb.g}, ${rgb.b}, 0.94)`;
  roundRect(ctx, card.x - 8 + 14, card.y - 8 + 14, card.w + 16, card.h + 16, card.radius + 10);
  ctx.fill();
  ctx.fillStyle = 'rgba(11, 12, 14, 0.72)';
  roundRect(ctx, card.x - 9, card.y - 9, card.w + 18, card.h + 18, card.radius + 10);
  ctx.fill();

  // 5. Character card
  const charImg = resolveCharacterImage(project.character);
  if (charImg) {
    ctx.save();
    roundRect(ctx, card.x, card.y, card.w, card.h, card.radius);
    ctx.clip();
    drawCoverImage(ctx, charImg, card.x, card.y, card.w, card.h, 'top');
    ctx.restore();
    const rim = ctx.createLinearGradient(0, card.y, 0, card.y + card.h);
    rim.addColorStop(0, 'rgba(255, 255, 255, 0.08)');
    rim.addColorStop(1, 'rgba(0, 0, 0, 0.24)');
    ctx.fillStyle = rim;
    roundRect(ctx, card.x, card.y, card.w, card.h, card.radius);
    ctx.fill();
  } else {
    ctx.fillStyle = '#15171b';
    roundRect(ctx, card.x, card.y, card.w, card.h, card.radius);
    ctx.fill();
    ctx.fillStyle = accent;
    ctx.font = `700 ${Math.round(card.h * 0.42)}px ${SERIF}`;
    ctx.textAlign = 'center';
    ctx.fillText((project.character?.name || 'O').charAt(0).toUpperCase(), card.x + card.w / 2, card.y + card.h / 2 + card.h * 0.14);
    ctx.textAlign = 'left';
  }

  // 6. Brand lockup
  const brandY = layout.brand.y;
  const mark = layout.brand.mark;
  ctx.fillStyle = accent;
  roundRect(ctx, layout.brand.x, brandY, mark, mark, Math.round(mark * 0.3));
  ctx.fill();
  const px = layout.brand.x + mark * 0.34;
  const py = brandY + mark * 0.27;
  ctx.fillStyle = '#0b0c0e';
  ctx.beginPath();
  ctx.moveTo(px, py);
  ctx.lineTo(px + mark * 0.34, brandY + mark * 0.5);
  ctx.lineTo(px, brandY + mark * 0.73);
  ctx.closePath();
  ctx.fill();
  ctx.fillStyle = '#F5F1E8';
  ctx.font = `700 ${Math.round(mark * 0.56)}px ${SANS}`;
  spacedText(ctx, '4VISION', layout.brand.x + mark + 16, brandY + mark * 0.7, Math.round(mark * 0.16));

  // Scene counter chip
  const chipText = `${String(sceneIndex + 1).padStart(2, '0')} / ${String(totalScenes).padStart(2, '0')}`;
  const chipW = 132;
  const chipH = Math.round(mark * 0.94);
  const chipX = lw - layout.brand.x - chipW;
  const chipY = brandY + (mark - chipH) / 2;
  ctx.fillStyle = 'rgba(11, 12, 14, 0.62)';
  roundRect(ctx, chipX, chipY, chipW, chipH, chipH / 2);
  ctx.fill();
  ctx.strokeStyle = 'rgba(255, 255, 255, 0.2)';
  ctx.lineWidth = 1.5;
  roundRect(ctx, chipX, chipY, chipW, chipH, chipH / 2);
  ctx.stroke();
  ctx.fillStyle = '#FFFFFF';
  ctx.font = `700 ${Math.round(chipH * 0.4)}px ${SANS}`;
  spacedText(ctx, chipText, chipX + chipW / 2, brandY + mark / 2 + chipH * 0.19, 2, 'center');

  // 7. Progress rail
  const prog = layout.progress;
  ctx.fillStyle = 'rgba(255, 255, 255, 0.2)';
  roundRect(ctx, prog.x, prog.y, prog.w, 4, 2);
  ctx.fill();
  ctx.fillStyle = accent;
  const fillW = Math.max(12, Math.round((prog.w * (sceneIndex + 1)) / Math.max(1, totalScenes)));
  roundRect(ctx, prog.x, prog.y - 2, fillW, 8, 4);
  ctx.fill();

  // 8. Kicker
  ctx.fillStyle = accent;
  ctx.fillRect(layout.kicker.x, layout.kicker.y - 15, 34, 3);
  ctx.font = `700 22px ${SANS}`;
  spacedText(
    ctx,
    `SCENE ${String(sceneIndex + 1).padStart(2, '0')}  ·  ${String(scene.label || 'The story').toUpperCase()}`,
    layout.kicker.x + 46,
    layout.kicker.y - 7,
    4
  );

  // 9. Headline
  const hl = layout.headline;
  const head = fitText(ctx, scene.onScreenText || scene.title || 'The big idea', {
    maxWidth: hl.maxW,
    maxLines: hl.maxLines,
    maxSize: hl.maxSize,
    minSize: hl.minSize,
    family: SERIF,
    lineHeight: 1.03,
  });
  ctx.font = `700 ${head.fontSize}px ${SERIF}`;
  ctx.fillStyle = '#F6F2E8';
  const baseY = hl.top + Math.round(head.fontSize * 0.84);
  head.lines.forEach((line, i) => {
    ctx.fillText(line, hl.x, baseY + i * head.lineHeight);
  });
  const headlineBottom = hl.top + head.lines.length * head.lineHeight;
  ctx.fillStyle = accent;
  roundRect(ctx, hl.x, headlineBottom + 10, 118, 10, 5);
  ctx.fill();

  // 10. Meta
  if (aspect === '9:16' || aspect === '16:9') {
    const metaY = headlineBottom + 58;
    ctx.strokeStyle = 'rgba(255, 255, 255, 0.18)';
    ctx.lineWidth = 1.5;
    ctx.beginPath();
    ctx.moveTo(hl.x, metaY);
    ctx.lineTo(hl.x + 320, metaY);
    ctx.stroke();
    ctx.fillStyle = 'rgba(255, 255, 255, 0.58)';
    ctx.font = `700 19px ${SANS}`;
    spacedText(ctx, `WITH ${(project.character?.name || 'Your character').toUpperCase()}`, hl.x, metaY + 36, 3);
    ctx.fillStyle = 'rgba(255, 255, 255, 0.72)';
    ctx.font = `400 21px ${SANS}`;
    ctx.fillText(scene.camera || 'Cinematic frame', hl.x, metaY + 66);
  }

  // 11. Expression pill
  const expr = String(scene.expression || project.character?.expression || 'Grounded').toUpperCase();
  const pillText = `EXPRESSION · ${expr}`;
  ctx.font = `700 19px ${SANS}`;
  const pillTextW =
    [...pillText].reduce((sum, ch) => sum + ctx.measureText(ch).width, 0) + 2 * Math.max(0, pillText.length - 1);
  const pillW = Math.max(226, Math.round(pillTextW + 56));
  const pillH = 50;
  const pillX = card.x + card.w - pillW + 6;
  const pillY = card.y + card.h - pillH / 2 - 2;
  ctx.fillStyle = '#0b0c0e';
  roundRect(ctx, pillX, pillY, pillW, pillH, pillH / 2);
  ctx.fill();
  ctx.strokeStyle = `rgba(${rgb.r}, ${rgb.g}, ${rgb.b}, 0.72)`;
  ctx.lineWidth = 2;
  roundRect(ctx, pillX, pillY, pillW, pillH, pillH / 2);
  ctx.stroke();
  ctx.fillStyle = accent;
  spacedText(ctx, pillText, pillX + pillW / 2, pillY + 32, 2, 'center');

  // 12. Captions
  if (showCaptions && scene.vo) {
    const c = layout.caption;
    const captionOpts = {
      maxWidth: c.w - 96,
      maxLines: c.maxLines,
      maxSize: c.maxSize,
      minSize: c.minSize,
      family: SANS,
      lineHeight: 1.26,
    };
    let fitted = fitText(ctx, scene.vo, captionOpts);
    if (fitted.lines.length > 3 && c.fourLineMaxSize && fitted.fontSize > c.fourLineMaxSize) {
      fitted = fitText(ctx, scene.vo, { ...captionOpts, maxSize: c.fourLineMaxSize });
    }
    if (fitted.lines.length) {
      const lineH = Math.round(fitted.fontSize * 1.26);
      const boxH = fitted.lines.length * lineH + 56;
      const boxY = c.bottom - boxH;
      ctx.fillStyle = 'rgba(8, 9, 11, 0.8)';
      roundRect(ctx, c.x, boxY, c.w, boxH, 34);
      ctx.fill();
      ctx.strokeStyle = 'rgba(255, 255, 255, 0.16)';
      ctx.lineWidth = 2;
      roundRect(ctx, c.x, boxY, c.w, boxH, 34);
      ctx.stroke();
      ctx.fillStyle = accent;
      roundRect(ctx, c.x, boxY + 26, 6, boxH - 52, 3);
      ctx.fill();
      ctx.fillStyle = '#FFFFFF';
      ctx.font = `700 ${fitted.fontSize}px ${SANS}`;
      ctx.textAlign = 'center';
      fitted.lines.forEach((line, i) => {
        ctx.fillText(line, c.x + c.w / 2, boxY + 28 + Math.round(fitted.fontSize * 0.82) + i * lineH);
      });
      ctx.textAlign = 'left';
    }
  }

  // 13. Footer
  ctx.fillStyle = 'rgba(255, 255, 255, 0.48)';
  ctx.font = `700 18px ${SANS}`;
  spacedText(ctx, '4VISION TECHNOLOGIES', layout.brand.x, layout.footerY, 3);
  ctx.font = `400 18px ${SANS}`;
  spacedText(ctx, creator.toUpperCase(), lw - layout.brand.x, layout.footerY, 1.5, 'right');

  ctx.setTransform(1, 0, 0, 1, 0, 0);
}

/* ------------------------------------------------------------------ */
/* Public URL builders                                                 */
/* ------------------------------------------------------------------ */

const frameCache = new Map<string, string>();

function frameKey(project: Project, scene: Scene, sceneIndex: number, totalScenes: number, options: FrameOptions) {
  return JSON.stringify([
    project.id,
    project.reference?.creator || '',
    project.character?.name || '',
    project.character?.accent || '',
    project.character?.imageUrl || '',
    project.character?.presetId || '',
    project.dna?.palette || [],
    scene.bgKey,
    scene.onScreenText,
    scene.label,
    scene.camera,
    scene.expression,
    scene.vo,
    sceneIndex,
    totalScenes,
    options.aspect || '9:16',
    options.w || 0,
    options.h || 0,
    options.captions ?? 'auto',
    options.grade || 'auto',
  ]);
}

function fallbackFrameUrl(scene: Scene, options: FrameOptions) {
  const w = options.w || 540;
  const h = options.h || 960;
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}"><defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#15181e"/><stop offset="1" stop-color="#0b0c0e"/></linearGradient></defs><rect width="${w}" height="${h}" fill="url(#g)"/><text x="${w / 2}" y="${h / 2}" text-anchor="middle" font-family="Georgia, serif" font-size="${Math.round(w * 0.08)}" fill="#F6F2E8">${String(
    scene.onScreenText || scene.label || 'Scene'
  )
    .slice(0, 28)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')}</text></svg>`;
  return `data:image/svg+xml;charset=utf-8,${encodeURIComponent(svg)}`;
}

export function mockFrameUrl(project: Project, scene: Scene, options: FrameOptions = {}): string {
  if (!scene) return '';
  const scenes = project.script?.scenes || [];
  const sceneIndex = Math.max(
    0,
    scenes.findIndex((item) => item.id === scene.id)
  );
  const totalScenes = options.totalScenes || scenes.length || 1;

  const key = frameKey(project, scene, sceneIndex, totalScenes, options);
  const cached = frameCache.get(key);
  if (cached) return cached;

  const bg = BACKGROUNDS.find((item) => item.id === scene.bgKey);
  const bgUrl = bg ? `/assets/backgrounds/${bg.file}` : '';
  if (bgUrl && !images.get(bgUrl)) {
    void loadMockImage(bgUrl);
    return fallbackFrameUrl(scene, options);
  }
  const charUrl = characterImageUrl(project.character);
  if (charUrl && !images.get(charUrl)) {
    void loadMockImage(charUrl);
    return fallbackFrameUrl(scene, options);
  }

  try {
    const canvas = document.createElement('canvas');
    paintFrame(canvas, project, scene, sceneIndex, totalScenes, options);
    const url = canvas.toDataURL('image/jpeg', 0.86);
    if (frameCache.size > 90) frameCache.clear();
    frameCache.set(key, url);
    return url;
  } catch {
    return fallbackFrameUrl(scene, options);
  }
}

const coverCache = new Map<string, string>();

export function mockCoverUrl(project: ProjectSummary): string {
  const key = [
    project.id,
    project.rev,
    project.title,
    project.niche || '',
    (project.palette || []).join(','),
    project.characterImage || '',
    project.score || 0,
  ].join('|');
  const cached = coverCache.get(key);
  if (cached) return cached;

  const accent = project.palette?.[0] || '#D8FF5F';
  const rgb = hexToRgb(accent);
  const canvas = document.createElement('canvas');
  canvas.width = 1280;
  canvas.height = 720;
  const ctx = canvas.getContext('2d');
  if (!ctx) return '';
  ctx.textBaseline = 'alphabetic';

  // Background
  const bg = ctx.createLinearGradient(0, 0, 1280, 720);
  bg.addColorStop(0, '#111419');
  bg.addColorStop(0.62, '#15181e');
  bg.addColorStop(1, '#1c2026');
  ctx.fillStyle = bg;
  ctx.fillRect(0, 0, 1280, 720);

  const glow = ctx.createRadialGradient(1010, 240, 0, 1010, 240, 560);
  glow.addColorStop(0, `rgba(${rgb.r}, ${rgb.g}, ${rgb.b}, 0.42)`);
  glow.addColorStop(0.55, `rgba(${rgb.r}, ${rgb.g}, ${rgb.b}, 0.1)`);
  glow.addColorStop(1, `rgba(${rgb.r}, ${rgb.g}, ${rgb.b}, 0)`);
  ctx.fillStyle = glow;
  ctx.fillRect(0, 0, 1280, 720);

  const bottom = ctx.createLinearGradient(0, 420, 0, 720);
  bottom.addColorStop(0, 'rgba(7, 9, 12, 0)');
  bottom.addColorStop(1, 'rgba(7, 9, 12, 0.72)');
  ctx.fillStyle = bottom;
  ctx.fillRect(0, 0, 1280, 720);

  // Rings
  ctx.save();
  ctx.strokeStyle = 'rgba(255, 255, 255, 0.14)';
  ctx.lineWidth = 2;
  ctx.setLineDash([3, 16]);
  ctx.beginPath();
  ctx.arc(1010, 360, 300, 0, Math.PI * 2);
  ctx.stroke();
  ctx.setLineDash([]);
  ctx.strokeStyle = 'rgba(255, 255, 255, 0.1)';
  ctx.beginPath();
  ctx.arc(1010, 360, 210, 0, Math.PI * 2);
  ctx.stroke();
  ctx.restore();

  // Character card
  let titleMaxW = 1000;
  let pendingImage = false;
  const charUrl = project.characterImage || null;
  if (charUrl) {
    const img = images.get(charUrl);
    if (img) {
      const card = { x: 900, y: 176, w: 300, h: 392, radius: 34 };
      ctx.fillStyle = `rgba(${rgb.r}, ${rgb.g}, ${rgb.b}, 0.94)`;
      roundRect(ctx, card.x + 12, card.y + 14, card.w, card.h, card.radius);
      ctx.fill();
      ctx.fillStyle = 'rgba(11, 12, 14, 0.72)';
      roundRect(ctx, card.x - 7, card.y - 7, card.w + 14, card.h + 14, card.radius + 8);
      ctx.fill();
      ctx.save();
      roundRect(ctx, card.x, card.y, card.w, card.h, card.radius - 4);
      ctx.clip();
      drawCoverImage(ctx, img, card.x, card.y, card.w, card.h, 'top');
      ctx.restore();
      titleMaxW = 770;
    } else {
      pendingImage = true;
      void loadMockImage(charUrl);
    }
  }

  // Brand
  ctx.fillStyle = accent;
  roundRect(ctx, 64, 56, 40, 40, 12);
  ctx.fill();
  ctx.fillStyle = '#0b0c0e';
  ctx.beginPath();
  ctx.moveTo(77, 67);
  ctx.lineTo(91, 76);
  ctx.lineTo(77, 85);
  ctx.closePath();
  ctx.fill();
  ctx.fillStyle = '#F5F1E8';
  ctx.font = `700 23px ${SANS}`;
  spacedText(ctx, '4VISION', 120, 84, 5);

  // Niche kicker
  ctx.fillStyle = accent;
  ctx.font = `700 18px ${SANS}`;
  spacedText(ctx, (project.niche || 'NEW ORIGINAL').toUpperCase(), 64, 196, 4);

  // Title
  const title = project.title || 'New original';
  const fitted = fitText(ctx, title, {
    maxWidth: titleMaxW,
    maxLines: 3,
    maxSize: 68,
    minSize: 40,
    family: SERIF,
    weight: 700,
    lineHeight: 72,
  });
  ctx.font = `700 ${fitted.fontSize}px ${SERIF}`;
  ctx.fillStyle = '#F6F2E8';
  const titleTop = 268 + (fitted.fontSize < 68 ? (68 - fitted.fontSize) * 2 : 0);
  fitted.lines.forEach((line, i) => {
    ctx.fillText(line, 64, titleTop + i * fitted.lineHeight);
  });
  ctx.fillStyle = accent;
  roundRect(ctx, 64, titleTop + fitted.lines.length * fitted.lineHeight - 30, 100, 8, 4);
  ctx.fill();

  // Footer chips
  ctx.font = `700 14px ${SANS}`;
  const hasScore = Boolean(project.score);
  ctx.fillStyle = 'rgba(255, 255, 255, 0.05)';
  const chipY = 640;
  roundRect(ctx, 64, chipY, 250, 38, 19);
  ctx.fill();
  ctx.fillStyle = 'rgba(255, 255, 255, 0.72)';
  spacedText(ctx, '4VISION TECHNOLOGIES', 86, chipY + 25, 1.5);
  if (hasScore) {
    ctx.fillStyle = `rgba(${rgb.r}, ${rgb.g}, ${rgb.b}, 0.16)`;
    roundRect(ctx, 330, chipY, 168, 38, 19);
    ctx.fill();
    ctx.fillStyle = accent;
    spacedText(ctx, `DNA SCORE ${project.score}`, 352, chipY + 25, 2);
  }

  const url = canvas.toDataURL('image/jpeg', 0.86);
  if (coverCache.size > 40) coverCache.clear();
  if (!pendingImage) coverCache.set(key, url);
  return url;
}
