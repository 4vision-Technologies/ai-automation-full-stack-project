import fs from 'node:fs/promises';
import { createHash } from 'node:crypto';
import path from 'node:path';
import { spawn } from 'node:child_process';
import sharp from 'sharp';
import { BACKGROUNDS, VOICES } from './presets.js';
import { aspectDims, resolveCharacterPath } from './frames.js';
import { synthesizeMusic } from './music.js';
import { projectFile, projectUrl } from './store.js';
import { clamp, hashString, uid } from './utils.js';
import {
  generateElevenLabsLipsync,
  generateElevenLabsSpeech,
  generateKlingScene,
  generateMuseVideoScene,
  videoProviderConfig,
} from './ai-media.js';

const FPS = 24;
const BG_IDS = new Set(BACKGROUNDS.map((bg) => bg.id));

function run(cmd, args, { timeout = 180000 } = {}) {
  return new Promise((resolve, reject) => {
    const child = spawn(cmd, args, { stdio: ['ignore', 'pipe', 'pipe'] });
    let stdout = '';
    let stderr = '';
    const timer = setTimeout(() => {
      child.kill('SIGKILL');
      reject(new Error(`${cmd} timed out after ${Math.round(timeout / 1000)}s`));
    }, timeout);
    child.stdout.on('data', (chunk) => {
      stdout += chunk.toString();
      if (stdout.length > 200000) stdout = stdout.slice(-100000);
    });
    child.stderr.on('data', (chunk) => {
      stderr += chunk.toString();
      if (stderr.length > 200000) stderr = stderr.slice(-100000);
    });
    child.on('error', (error) => {
      clearTimeout(timer);
      reject(error);
    });
    child.on('close', (code) => {
      clearTimeout(timer);
      if (code === 0) resolve({ stdout, stderr });
      else reject(new Error(`${cmd} exited with code ${code}: ${stderr.trim().split('\n').slice(-4).join(' | ')}`));
    });
  });
}

export async function checkTool(cmd, args = ['-version']) {
  try {
    await run(cmd, args, { timeout: 6000 });
    return true;
  } catch {
    return false;
  }
}

async function probeDuration(file) {
  const { stdout } = await run('ffprobe', ['-v', 'error', '-show_entries', 'format=duration', '-of', 'default=nw=1:nk=1', file], { timeout: 15000 });
  const value = parseFloat(stdout.trim());
  return Number.isFinite(value) && value > 0 ? value : 0;
}

async function probeHasStream(file, selector) {
  const { stdout } = await run('ffprobe', [
    '-v', 'error',
    '-select_streams', selector,
    '-show_entries', 'stream=codec_type',
    '-of', 'csv=p=0',
    file,
  ], { timeout: 15000 });
  return Boolean(stdout.trim());
}

export function normalizeSettings(project, overrides = {}) {
  const defaults = {
    voiceId: project.character?.voiceId || 'Daniel',
    music: 'cinematic',
    musicVolume: 0.34,
    captions: true,
    captionStyle: 'bold',
    pacing: 'balanced',
    colorGrade: 'warm',
    motion: 'dynamic',
  };
  const merged = { ...defaults, ...(project.edit?.settings || {}), ...(overrides || {}) };
  if (!VOICES.some((v) => v.id === merged.voiceId)) merged.voiceId = project.character?.voiceId || 'Daniel';
  if (!['cinematic', 'lofi', 'uplift', 'ambient', 'none'].includes(merged.music)) merged.music = 'cinematic';
  if (!['relaxed', 'balanced', 'punchy'].includes(merged.pacing)) merged.pacing = 'balanced';
  if (!['warm', 'teal', 'noir', 'vivid', 'none'].includes(merged.colorGrade)) merged.colorGrade = 'warm';
  if (!['bold', 'clean'].includes(merged.captionStyle)) merged.captionStyle = 'bold';
  if (!['dynamic', 'subtle'].includes(merged.motion)) merged.motion = 'dynamic';
  merged.musicVolume = clamp(Number(merged.musicVolume) || 0, 0, 1);
  merged.captions = Boolean(merged.captions);
  return merged;
}

const XFADE_MAP = {
  'soft cut': 'fade',
  'whip pan': 'slideleft',
  'flash cut': 'fadewhite',
  'match cut': 'smoothup',
  'fade': 'fadeblack',
  'zoom punch': 'zoomin',
};

function transitionFor(scene, pacing) {
  const raw = String(scene.transition || 'soft cut').toLowerCase();
  const name = XFADE_MAP[raw] || 'fade';
  const base = pacing === 'punchy' ? 0.26 : pacing === 'relaxed' ? 0.56 : 0.4;
  let duration = base;
  if (raw.includes('cut')) duration = Math.min(base, 0.14);
  else if (raw.includes('whip') || raw.includes('zoom')) duration = base * 0.8;
  else if (raw.includes('match')) duration = base * 0.72;
  return { name, duration: Math.round(duration * 1000) / 1000 };
}

function voiceTail(settings) {
  if (settings.pacing === 'punchy') return { lead: 0.2, tail: 0.28 };
  if (settings.pacing === 'relaxed') return { lead: 0.28, tail: 0.72 };
  return { lead: 0.24, tail: 0.46 };
}

function elevenLabsVoiceId(voice) {
  const rawMap = process.env.ELEVENLABS_VOICE_MAP;
  if (rawMap) {
    let map;
    try {
      map = JSON.parse(rawMap);
    } catch {
      throw new Error('ELEVENLABS_VOICE_MAP must be a JSON object mapping Studio voice IDs to ElevenLabs voice IDs.');
    }
    if (!map || Array.isArray(map) || typeof map !== 'object') {
      throw new Error('ELEVENLABS_VOICE_MAP must be a JSON object mapping Studio voice IDs to ElevenLabs voice IDs.');
    }
    const mapped = map[voice.id];
    if (typeof mapped === 'string' && mapped.trim()) return mapped.trim();
  }
  return String(process.env.ELEVENLABS_VOICE_ID || '').trim();
}

function mediaSignature(value) {
  return createHash('sha256').update(JSON.stringify(value)).digest('hex').slice(0, 20);
}

async function fileSignature(file) {
  return createHash('sha256').update(await fs.readFile(file)).digest('hex');
}

async function clearOlderCachedAssets(directory, prefix, keepPath) {
  const entries = await fs.readdir(directory, { withFileTypes: true });
  await Promise.all(entries
    .filter((entry) => entry.isFile() && entry.name.startsWith(prefix))
    .map((entry) => {
      const file = path.join(directory, entry.name);
      return file === keepPath ? Promise.resolve() : fs.rm(file, { force: true });
    }));
}

async function synthesizeVoice(text, voice, index, workDir, projectId) {
  const clean = String(text || '').trim();
  if (!clean) return null;
  const raw = path.join(workDir, `vo-${index}-raw.wav`);
  const wav = path.join(workDir, `vo-${index}.wav`);
  const selectedVoice = process.env.ELEVENLABS_API_KEY ? elevenLabsVoiceId(voice) : '';
  if (process.env.ELEVENLABS_API_KEY && !selectedVoice) {
    throw new Error(`No ElevenLabs voice is configured for “${voice.id}”. Set ELEVENLABS_VOICE_ID or map this voice in ELEVENLABS_VOICE_MAP.`);
  }
  if (!process.env.ELEVENLABS_API_KEY && process.env.NODE_ENV === 'production') {
    throw new Error('ElevenLabs voice generation is unavailable: ELEVENLABS_API_KEY is not configured on the server.');
  }

  const mediaDir = projectFile(projectId, 'generated-media');
  await fs.mkdir(mediaDir, { recursive: true });
  const signature = mediaSignature({
    text: clean,
    voice: voice.id,
    providerVoice: selectedVoice || voice.id,
    model: process.env.ELEVENLABS_MODEL_ID || 'eleven_multilingual_v2',
    stability: process.env.ELEVENLABS_STABILITY || '0.48',
    similarity: process.env.ELEVENLABS_SIMILARITY || '0.78',
    style: process.env.ELEVENLABS_STYLE || '0.2',
  });
  const prefix = `audio-${String(index + 1).padStart(2, '0')}-`;
  const savedWav = path.join(mediaDir, `${prefix}${signature}.wav`);
  try {
    await fs.access(savedWav);
    const cachedDuration = await probeDuration(savedWav);
    if (cachedDuration > 0) {
      await fs.copyFile(savedWav, wav);
      return {
        wav,
        duration: cachedDuration,
        voiceId: voice.id,
        url: projectUrl(projectId, 'generated-media', path.basename(savedWav)),
      };
    }
    console.warn(`[render] ignoring invalid cached voice asset ${path.basename(savedWav)}`);
    await fs.rm(savedWav, { force: true });
  } catch (error) {
    if (error.code !== 'ENOENT') throw error;
  }

  if (process.env.ELEVENLABS_API_KEY) {
    const mp3 = path.join(workDir, `vo-${index}.mp3`);
    await generateElevenLabsSpeech({ text: clean, outputPath: mp3, voiceId: selectedVoice });
    await run('ffmpeg', ['-y', '-hide_banner', '-loglevel', 'error', '-i', mp3, '-ar', '44100', '-ac', '2', wav], { timeout: 30000 });
  } else {
    await run('say', ['-v', voice.id, '-r', String(voice.rate || 170), '-o', raw, '--data-format=LEI16@44100', clean], { timeout: 45000 });
    await run('ffmpeg', ['-y', '-hide_banner', '-loglevel', 'error', '-i', raw, '-ar', '44100', '-ac', '2', wav], { timeout: 30000 });
  }
  const duration = await probeDuration(wav);
  if (duration <= 0) throw new Error('Generated voiceover has no measurable audio duration.');
  await fs.copyFile(wav, savedWav);
  await clearOlderCachedAssets(mediaDir, prefix, savedWav);
  return {
    wav,
    duration,
    voiceId: voice.id,
    url: projectUrl(projectId, 'generated-media', path.basename(savedWav)),
  };
}

function videoEncoder(resolution, isIntermediate = false) {
  if (isIntermediate) return ['-c:v', 'libx264', '-preset', 'ultrafast', '-crf', '18', '-pix_fmt', 'yuv420p'];
  if (resolution === '4K') return ['-c:v', 'libx264', '-preset', 'ultrafast', '-crf', '21', '-pix_fmt', 'yuv420p'];
  return ['-c:v', 'libx264', '-preset', 'veryfast', '-crf', '19', '-pix_fmt', 'yuv420p'];
}

function escapeXml(value) {
  return String(value || '').replace(/[&<>"']/g, (char) => ({
    '&': '&amp;',
    '<': '&lt;',
    '>': '&gt;',
    '"': '&quot;',
    "'": '&apos;',
  })[char]);
}

function wrapText(value, maxLength, maxLines) {
  const words = String(value || '').trim().split(/\s+/).filter(Boolean);
  const lines = [];
  let line = '';
  for (const word of words) {
    const next = line ? `${line} ${word}` : word;
    if (line && next.length > maxLength) {
      lines.push(line);
      line = word;
    } else {
      line = next;
    }
  }
  if (line) lines.push(line);
  if (lines.length > maxLines) {
    lines.length = maxLines;
    lines[maxLines - 1] = `${lines[maxLines - 1].replace(/[.,;:!?-]*$/, '')}…`;
  }
  return lines;
}

async function createTextOverlay(project, scene, index, totalScenes, settings, width, height, workDir) {
  const headline = scene.onScreenText || scene.title || scene.label;
  const speech = settings.captions ? (scene.dialogue || scene.vo || '') : '';
  const headlineLines = wrapText(headline, Math.max(14, Math.floor(width / 30)), 2);
  const captionLines = wrapText(speech, Math.max(20, Math.floor(width / 26)), 3);
  const accent = /^#[0-9a-fA-F]{6}$/.test(project.character?.accent || '')
    ? project.character.accent
    : '#D8FF5F';
  const titleSize = Math.round(width * 0.055);
  const captionSize = Math.round(width * 0.035);
  const captionWeight = settings.captionStyle === 'clean' ? 500 : 700;
  const captionStrokeWidth = settings.captionStyle === 'clean' ? 0 : Math.round(captionSize * 0.14);
  const titleY = Math.round(height * 0.19);
  const captionY = Math.round(height * 0.79) - (captionLines.length - 1) * Math.round(captionSize * 1.25);
  const titleSvg = headlineLines.map((line, lineIndex) =>
    `<text x="50%" y="${titleY + lineIndex * titleSize * 1.08}" text-anchor="middle" font-size="${titleSize}" font-weight="800" fill="#ffffff" stroke="#111318" stroke-width="${Math.round(titleSize * 0.12)}" paint-order="stroke">${escapeXml(line)}</text>`
  ).join('');
  const captionSvg = captionLines.map((line, lineIndex) =>
    `<text x="50%" y="${captionY + lineIndex * captionSize * 1.25}" text-anchor="middle" font-size="${captionSize}" font-weight="${captionWeight}" fill="#ffffff" stroke="#111318" stroke-width="${captionStrokeWidth}" paint-order="stroke">${escapeXml(line)}</text>`
  ).join('');
  const footerY = Math.round(height * 0.965);
  const captionBox = captionLines.length
    ? `<rect x="${Math.round(width * 0.07)}" y="${captionY - captionSize * 0.95}" width="${Math.round(width * 0.86)}" height="${Math.round(captionLines.length * captionSize * 1.55)}" rx="${Math.round(width * 0.02)}" fill="#08090b" fill-opacity="${settings.captionStyle === 'clean' ? '0.38' : '0.62'}"/>`
    : '';
  const svg = Buffer.from(
    `<svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height}"><rect x="${Math.round(width * 0.07)}" y="${Math.round(height * 0.11)}" width="${Math.round(width * 0.86)}" height="${Math.round(height * 0.11)}" rx="${Math.round(width * 0.02)}" fill="#08090b" fill-opacity="0.42"/><rect x="${Math.round(width * 0.07)}" y="${Math.round(height * 0.11)}" width="${Math.max(6, Math.round(width * 0.009))}" height="${Math.round(height * 0.11)}" rx="3" fill="${accent}"/>${titleSvg}${captionBox}${captionSvg}<text x="50%" y="${footerY}" text-anchor="middle" font-size="${Math.round(width * 0.018)}" letter-spacing="3" fill="#ffffff" fill-opacity="0.72">4VISION · ${String(index + 1).padStart(2, '0')} / ${String(totalScenes).padStart(2, '0')}</text></svg>`
  );
  const file = path.join(workDir, `overlay-${index}.png`);
  await sharp({ create: { width, height, channels: 4, background: { r: 0, g: 0, b: 0, alpha: 0 } } })
    .composite([{ input: svg }])
    .png()
    .toFile(file);
  return file;
}

function colorGradeFilter(grade) {
  switch (grade) {
    case 'warm':
      return 'eq=brightness=-0.035:saturation=0.94,colorbalance=rs=0.025:bs=-0.025';
    case 'teal':
      return 'eq=brightness=-0.04:saturation=0.96,colorbalance=rs=-0.02:bs=0.035';
    case 'noir':
      return 'hue=s=0,eq=brightness=-0.08:contrast=1.08';
    case 'vivid':
      return 'eq=brightness=-0.035:saturation=1.18';
    case 'none':
    default:
      return 'null';
  }
}

export async function renderVideo(project, options = {}) {
  const videoConfig = videoProviderConfig();
  const settings = normalizeSettings(project, options.settings);
  const aspect = options.aspect || '9:16';
  const resolution = options.resolution || '1080p';
  const { width, height } = options.width && options.height ? { width: options.width, height: options.height } : aspectDims(aspect, resolution);
  const scenes = project.script?.scenes || [];
  if (!scenes.length) throw new Error('No storyboard scenes to render');
  if (!project.character?.name) throw new Error('Choose a character before rendering');
  if (!videoConfig.apiKey) {
    throw new Error(`Real AI video rendering is unavailable: ${videoConfig.envKey} is not configured on the server. No still-image video was created.`);
  }
  const characterImagePath = await resolveCharacterPath(project);
  if (!characterImagePath) {
    throw new Error('The selected character has no readable portrait. Upload or reselect a character image before rendering.');
  }
  const dialogueScenes = scenes.filter((scene) => String(scene.dialogue || '').trim());
  const lipsyncEnabled = process.env.ELEVENLABS_LIPSYNC_ENABLED === 'true';
  if (dialogueScenes.length && !lipsyncEnabled) {
    throw new Error('Character dialogue requires lip-sync. Enable ELEVENLABS_LIPSYNC_ENABLED after configuring ElevenLabs.');
  }
  if (dialogueScenes.length && !process.env.ELEVENLABS_API_KEY) {
    throw new Error('Character dialogue requires ELEVENLABS_API_KEY for speech and lip-sync.');
  }

  const onProgress = typeof options.onProgress === 'function' ? options.onProgress : () => {};
  const report = (progress, message) => onProgress(clamp(Math.round(progress), 0, 100), message);

  const workDir = projectFile(project.id, 'renders', options.workId || uid('render_'));
  await fs.mkdir(workDir, { recursive: true });
  const outputPath = options.outputPath;
  await fs.mkdir(path.dirname(outputPath), { recursive: true });

  try {
    report(2, 'Preparing production timeline');
    const voice = VOICES.find((v) => v.id === settings.voiceId) || VOICES[1];
    const { lead, tail } = voiceTail(settings);
    const useVoice = settings.voiceId !== 'none';

    report(4, `Synthesizing voiceover with ${voice.name}`);
    const voiceClips = [];
    for (let i = 0; i < scenes.length; i += 1) {
      let clip = null;
      const dialogue = String(scenes[i].dialogue || '').trim();
      const speechText = dialogue || String(scenes[i].vo || '').trim();
      const sceneVoice = dialogue
        ? VOICES.find((item) => item.id === scenes[i].dialogueVoiceId) || voice
        : voice;
      if (speechText && (dialogue || useVoice)) {
        try {
          clip = await synthesizeVoice(speechText, sceneVoice, i, workDir, project.id);
        } catch (error) {
          throw new Error(`Voiceover could not be generated for scene ${i + 1}: ${error.message}`);
        }
      }
      voiceClips.push(clip);
      report(4 + (18 * (i + 1)) / scenes.length, `Synthesizing voiceover · scene ${i + 1}/${scenes.length}`);
    }

    const planned = scenes.map((scene, i) => {
      const base = Number(scene.duration) || 5;
      const voiceDur = voiceClips[i]?.duration || 0;
      const rawSeconds = voiceDur > 0 ? Math.max(base * 0.82, lead + voiceDur + tail) : base;
      const seconds = Math.max(3, Math.ceil(rawSeconds));
      if (seconds > videoConfig.maxDuration) {
        throw new Error(`Scene ${i + 1} needs ${seconds} seconds for its audio, but ${videoConfig.label} supports at most ${videoConfig.maxDuration} seconds per scene. Shorten the line and retry.`);
      }
      return { seconds };
    });

    const transitions = scenes.map((scene, i) => (i === 0 ? null : transitionFor(scene, settings.pacing)));
    const starts = [0];
    let outputLength = planned[0].seconds;
    for (let i = 1; i < scenes.length; i += 1) {
      const t = Math.min(transitions[i].duration, planned[i - 1].seconds * 0.4, planned[i].seconds * 0.4);
      transitions[i].duration = Math.round(t * 1000) / 1000;
      const offset = Math.max(0, outputLength - transitions[i].duration);
      starts[i] = offset;
      outputLength = offset + planned[i].seconds;
    }
    const totalDuration = Math.round(outputLength * 1000) / 1000;
    report(24, 'Scoring the soundtrack');
    let musicPath = null;
    if (settings.music !== 'none' && settings.musicVolume > 0) {
      musicPath = path.join(workDir, 'music.wav');
      await synthesizeMusic({
        duration: totalDuration + 0.35,
        mood: settings.music,
        outputPath: musicPath,
        seed: hashString(`${project.id}${settings.music}`) % 997,
      });
    }

    report(30, 'Preparing character reference frames');
    const frameFiles = [];
    for (let i = 0; i < scenes.length; i += 1) {
      const buffer = await sharp(characterImagePath)
        .rotate()
        .resize(width, height, { fit: 'contain', background: '#17191d' })
        .flatten({ background: '#17191d' })
        .jpeg({ quality: 92 })
        .toBuffer();
      const file = path.join(workDir, `frame-${i}.jpg`);
      await fs.writeFile(file, buffer);
      frameFiles.push(file);
      report(30 + (18 * (i + 1)) / scenes.length, `Preparing character references · ${i + 1}/${scenes.length}`);
    }

    report(50, 'Generating real AI video scenes');
    const mediaDir = projectFile(project.id, 'generated-media');
    await fs.mkdir(mediaDir, { recursive: true });
    const clipFiles = [];
    const sceneAssets = [];
    for (let i = 0; i < scenes.length; i += 1) {
      const clipFile = path.join(workDir, `clip-${i}.mp4`);
      const scenePrefix = `scene-${String(i + 1).padStart(2, '0')}-${width}x${height}-`;
      const frameHash = await fileSignature(frameFiles[i]);
      const audioHash = scenes[i].dialogue?.trim() && voiceClips[i]?.wav
        ? await fileSignature(voiceClips[i].wav)
        : '';
      const signature = mediaSignature({
        model: videoConfig.model,
        scene: scenes[i],
        frameHash,
        audioHash,
        aspect,
        width,
        height,
        duration: planned[i].seconds,
        captions: settings.captions,
        captionStyle: settings.captionStyle,
        colorGrade: settings.colorGrade,
        motionStyle: settings.motion,
        lipSync: Boolean(scenes[i].dialogue?.trim() && lipsyncEnabled),
      });
      const cachedClip = path.join(mediaDir, `${scenePrefix}${signature}.mp4`);
      const taskFile = `${cachedClip}.task.json`;
      let existingTaskId = null;
      try {
        const taskState = JSON.parse(await fs.readFile(taskFile, 'utf8'));
        if (typeof taskState.taskId === 'string' && taskState.taskId.trim()) {
          existingTaskId = taskState.taskId;
        } else {
          console.warn(`[render] ignoring invalid video task record ${path.basename(taskFile)}`);
          await fs.rm(taskFile, { force: true });
        }
      } catch (error) {
        if (error.code === 'ENOENT') {
          existingTaskId = null;
        } else if (error instanceof SyntaxError) {
          console.warn(`[render] ignoring malformed video task record ${path.basename(taskFile)}`);
          await fs.rm(taskFile, { force: true });
        } else {
          throw error;
        }
      }
      let lipSynced = false;
      try {
        await fs.access(cachedClip);
        const cachedDuration = await probeDuration(cachedClip);
        if (!(await probeHasStream(cachedClip, 'v:0')) || cachedDuration < planned[i].seconds - 0.1) {
          console.warn(`[render] ignoring invalid cached scene asset ${path.basename(cachedClip)}`);
          await fs.rm(cachedClip, { force: true });
        }
      } catch (error) {
        if (error.code !== 'ENOENT') throw error;
      }
      try {
        await fs.access(cachedClip);
        await fs.copyFile(cachedClip, clipFile);
        await fs.rm(taskFile, { force: true });
        lipSynced = Boolean(scenes[i].dialogue?.trim() && lipsyncEnabled);
        report(50 + (30 * (i + 1)) / scenes.length, `Using saved AI scene · ${i + 1}/${scenes.length}`);
      } catch (error) {
        if (error.code !== 'ENOENT') throw error;
        const providerClip = path.join(workDir, `clip-${i}-provider.mp4`);
        const generateScene = videoConfig.provider === 'meta' ? generateMuseVideoScene : generateKlingScene;
        await generateScene({
          framePath: frameFiles[i],
          scene: scenes[i],
          project,
          duration: videoConfig.provider === 'meta'
            ? Math.max(videoConfig.minDuration, planned[i].seconds)
            : planned[i].seconds,
          aspect,
          motionStyle: settings.motion,
          outputPath: providerClip,
          existingTaskId,
          onTaskCreated: (taskId) => fs.writeFile(
            taskFile,
            JSON.stringify({ taskId, createdAt: new Date().toISOString() }),
            { mode: 0o600 }
          ),
          onTaskFailed: () => fs.rm(taskFile, { force: true }),
          onStatus: (message) => report(50 + (30 * i) / scenes.length, `Scene ${i + 1}/${scenes.length}: ${message}`),
        });
        const normalized = path.join(workDir, `clip-${i}-normalized.mp4`);
        await run('ffmpeg', [
          '-y', '-hide_banner', '-loglevel', 'error', '-i', providerClip,
          '-vf', `scale=${width}:${height}:force_original_aspect_ratio=increase,crop=${width}:${height},fps=${FPS},${colorGradeFilter(settings.colorGrade)},format=yuv420p`,
          '-t', String(planned[i].seconds), ...videoEncoder(resolution, true), '-an', normalized,
        ], { timeout: resolution === '4K' ? 420000 : 240000 });
        await fs.rename(normalized, clipFile);
        if (scenes[i].dialogue?.trim() && lipsyncEnabled) {
          const lipsynced = path.join(workDir, `clip-${i}-lipsynced.mp4`);
          await generateElevenLabsLipsync({
            videoPath: clipFile,
            audioPath: voiceClips[i].wav,
            outputPath: lipsynced,
            onStatus: (message) => report(80 + (2 * i) / scenes.length, `Scene ${i + 1}/${scenes.length}: ${message}`),
          });
          await fs.rename(lipsynced, clipFile);
          lipSynced = true;
        }
        const overlayFile = await createTextOverlay(project, scenes[i], i, scenes.length, settings, width, height, workDir);
        const overlaid = path.join(workDir, `clip-${i}-overlaid.mp4`);
        await run('ffmpeg', [
          '-y', '-hide_banner', '-loglevel', 'error',
          '-i', clipFile, '-i', overlayFile,
          '-filter_complex', '[0:v][1:v]overlay=0:0:format=auto,format=yuv420p[v]',
          '-map', '[v]', '-t', String(planned[i].seconds),
          ...videoEncoder(resolution, true), '-an', overlaid,
        ], { timeout: resolution === '4K' ? 420000 : 240000 });
        await fs.rename(overlaid, clipFile);
        const generatedDuration = await probeDuration(clipFile);
        if (!(await probeHasStream(clipFile, 'v:0')) || generatedDuration < planned[i].seconds - 0.1) {
          throw new Error(`Scene ${i + 1} did not produce a readable ${planned[i].seconds}-second video clip.`);
        }
        await fs.copyFile(clipFile, cachedClip);
        await fs.rm(taskFile, { force: true });
        await clearOlderCachedAssets(mediaDir, scenePrefix, cachedClip);
      }
      clipFiles.push(clipFile);
      sceneAssets.push({
        sceneId: scenes[i].id,
        url: projectUrl(project.id, 'generated-media', path.basename(cachedClip)),
        duration: planned[i].seconds,
        provider: videoConfig.model,
        lipSynced,
      });
      report(50 + (30 * (i + 1)) / scenes.length, `AI video scene ready · ${i + 1}/${scenes.length}`);
    }

    report(82, 'Editing transitions together');
    const videoOnly = path.join(workDir, 'video-only.mp4');
    if (clipFiles.length === 1) {
      await fs.copyFile(clipFiles[0], videoOnly);
    } else {
      const args = ['-y', '-hide_banner', '-loglevel', 'error'];
      clipFiles.forEach((file) => args.push('-i', file));
      let current = '[0:v]';
      const parts = [];
      let runningLength = planned[0].seconds;
      for (let i = 1; i < clipFiles.length; i += 1) {
        const t = transitions[i];
        const offset = Math.max(0, runningLength - t.duration);
        const label = i === clipFiles.length - 1 ? 'vout' : `vx${i}`;
        parts.push(`${current}[${i}:v]xfade=transition=${t.name}:duration=${t.duration.toFixed(4)}:offset=${offset.toFixed(4)}[${label}]`);
        current = `[${label}]`;
        runningLength = offset + planned[i].seconds;
      }
      args.push('-filter_complex', parts.join(';'), '-map', '[vout]', ...videoEncoder(resolution, false), '-r', String(FPS), '-an', videoOnly);
      await run('ffmpeg', args, { timeout: resolution === '4K' ? 420000 : 240000 });
    }

    report(91, 'Mixing narration and score');
    const mixPath = path.join(workDir, 'mix.wav');
    const voiceInputs = voiceClips.map((clip, i) => ({ clip, start: starts[i] + lead })).filter((item) => item.clip?.wav);
    if (voiceInputs.length) {
      const args = ['-y', '-hide_banner', '-loglevel', 'error'];
      voiceInputs.forEach((item) => args.push('-i', item.clip.wav));
      if (musicPath) args.push('-i', musicPath);
      const parts = voiceInputs.map((item, i) => {
        const delay = Math.max(0, Math.round(item.start * 1000));
        return `[${i}:a]adelay=${delay}|${delay}[v${i}]`;
      });
      const mixLabels = voiceInputs.map((_, i) => `[v${i}]`).join('');
      if (voiceInputs.length === 1) {
        parts.push(`[v0]volume=1.0[narr]`);
      } else {
        parts.push(`${mixLabels}amix=inputs=${voiceInputs.length}:normalize=0:dropout_transition=0,volume=1.0[narr]`);
      }
      const fadeStart = Math.max(0, totalDuration - 0.9).toFixed(3);
      if (musicPath) {
        const musicIdx = voiceInputs.length;
        parts.push(`[${musicIdx}:a]volume=${settings.musicVolume.toFixed(3)}[score]`);
        parts.push(`[narr][score]amix=inputs=2:duration=longest:normalize=0,alimiter=limit=0.95,afade=t=out:st=${fadeStart}:d=0.9,apad=whole_dur=${totalDuration.toFixed(3)}[aout]`);
      } else {
        parts.push(`[narr]alimiter=limit=0.95,afade=t=out:st=${fadeStart}:d=0.9,apad=whole_dur=${totalDuration.toFixed(3)}[aout]`);
      }
      args.push('-filter_complex', parts.join(';'), '-map', '[aout]', '-t', totalDuration.toFixed(3), '-ar', '44100', '-ac', '2', mixPath);
      await run('ffmpeg', args, { timeout: 120000 });
    } else if (musicPath) {
      const fadeStart = Math.max(0, totalDuration - 1.1).toFixed(3);
      await run('ffmpeg', [
        '-y', '-hide_banner', '-loglevel', 'error',
        '-i', musicPath,
        '-af', `volume=${settings.musicVolume.toFixed(3)},afade=t=out:st=${fadeStart}:d=1.1,alimiter=limit=0.95`,
        '-t', totalDuration.toFixed(3), '-ar', '44100', '-ac', '2', mixPath,
      ], { timeout: 60000 });
    } else {
      await run('ffmpeg', [
        '-y', '-hide_banner', '-loglevel', 'error',
        '-f', 'lavfi', '-i', 'anullsrc=r=44100:cl=stereo',
        '-t', totalDuration.toFixed(3), mixPath,
      ], { timeout: 30000 });
    }

    report(97, 'Polishing final cut');
    await run('ffmpeg', [
      '-y', '-hide_banner', '-loglevel', 'error',
      '-i', videoOnly,
      '-i', mixPath,
      '-map', '0:v:0', '-map', '1:a:0',
      '-c:v', 'copy', '-c:a', 'aac', '-b:a', '192k',
      '-t', totalDuration.toFixed(3),
      '-movflags', '+faststart',
      '-shortest',
      outputPath,
    ], { timeout: 120000 });

    report(100, 'Render complete');
    return {
      outputPath,
      duration: totalDuration,
      width,
      height,
      aspect,
      resolution,
      settings,
      sceneAssets,
      audioAssets: voiceClips.flatMap((clip, index) => clip?.url ? [{
        sceneId: scenes[index].id,
        url: clip.url,
        duration: Math.round(clip.duration * 100) / 100,
        voiceId: clip.voiceId,
      }] : []),
      sceneTimings: scenes.map((scene, i) => ({
        sceneId: scene.id,
        start: Math.round(starts[i] * 100) / 100,
        duration: Math.round(planned[i].seconds * 100) / 100,
        transition: transitions[i]?.name || null,
        transitionDuration: transitions[i]?.duration || 0,
      })),
    };
  } finally {
    try {
      await fs.rm(workDir, { recursive: true, force: true });
    } catch {
      // Best-effort cleanup of intermediate render files.
    }
  }
}

export async function renderDraft(project, { settings, onProgress } = {}) {
  const merged = normalizeSettings(project, settings);
  const outputPath = projectFile(project.id, 'draft', 'draft.mp4');
  const result = await renderVideo(project, {
    aspect: '9:16',
    resolution: '1080p',
    width: 1080,
    height: 1920,
    settings: merged,
    outputPath,
    onProgress,
  });
  return {
    ...result,
    previewUrl: `${projectUrl(project.id, 'draft', 'draft.mp4')}?v=${Date.now()}`,
    fileName: 'draft.mp4',
  };
}

export async function mergeFlowClips(projectId, clipPaths, outputPath) {
  if (!Array.isArray(clipPaths) || clipPaths.length < 1 || clipPaths.length > 6) {
    const error = new Error('Choose between 1 and 6 MP4 clips.');
    error.code = 'FLOW_CLIP_INVALID';
    throw error;
  }

  const workDir = projectFile(projectId, 'renders', uid('flow_merge_'));
  await fs.mkdir(workDir, { recursive: true });

  try {
    const normalizedFiles = [];
    let totalDuration = 0;

    for (let i = 0; i < clipPaths.length; i += 1) {
      const source = clipPaths[i];
      const duration = await probeDuration(source);
      if (!(await probeHasStream(source, 'v:0'))) {
        const error = new Error(`Clip ${i + 1} has no readable video track.`);
        error.code = 'FLOW_CLIP_INVALID';
        throw error;
      }
      if (duration > 60) {
        const error = new Error(`Clip ${i + 1} is longer than 60 seconds.`);
        error.code = 'FLOW_CLIP_INVALID';
        throw error;
      }
      totalDuration += duration;
      if (totalDuration > 180) {
        const error = new Error('Combined clip duration cannot exceed 180 seconds.');
        error.code = 'FLOW_CLIP_INVALID';
        throw error;
      }

      const hasAudio = await probeHasStream(source, 'a:0');
      const normalizedPath = path.join(workDir, `clip-${String(i + 1).padStart(2, '0')}.mp4`);
      const args = ['-y', '-hide_banner', '-loglevel', 'error', '-i', source];
      if (!hasAudio) {
        args.push('-f', 'lavfi', '-t', String(duration), '-i', 'anullsrc=channel_layout=stereo:sample_rate=48000');
      }
      args.push(
        '-map', '0:v:0',
        '-map', hasAudio ? '0:a:0' : '1:a:0',
        '-vf', 'scale=720:1280:force_original_aspect_ratio=increase,crop=720:1280,fps=30,setsar=1,format=yuv420p',
        '-af', 'aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo,apad',
        '-shortest',
        '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '20',
        '-c:a', 'aac', '-b:a', '160k', '-ar', '48000', '-ac', '2',
        '-movflags', '+faststart',
        normalizedPath
      );
      await run('ffmpeg', args, { timeout: 180000 });
      normalizedFiles.push(normalizedPath);
    }

    const concatList = path.join(workDir, 'clips.txt');
    const entries = normalizedFiles
      .map((file) => `file '${file.replace(/'/g, "'\\''")}'`)
      .join('\n');
    await fs.writeFile(concatList, `${entries}\n`, 'utf8');
    await fs.mkdir(path.dirname(outputPath), { recursive: true });
    await run('ffmpeg', [
      '-y', '-hide_banner', '-loglevel', 'error',
      '-f', 'concat', '-safe', '0', '-i', concatList,
      '-c', 'copy', '-movflags', '+faststart',
      outputPath,
    ], { timeout: 180000 });

    const duration = await probeDuration(outputPath);
    if (!duration) throw new Error('Merged video has no measurable duration.');
    return { duration, width: 720, height: 1280, clipCount: clipPaths.length };
  } finally {
    await fs.rm(workDir, { recursive: true, force: true });
  }
}

const PLATFORM_SLUGS = {
  youtube: 'youtube',
  shorts: 'youtube-shorts',
  reels: 'instagram-reels',
  facebook: 'facebook-reels',
  tiktok: 'tiktok',
  square: 'square',
};

export async function renderExport(project, { preset = {}, aspect = '9:16', resolution = '1080p', settings, exportId, onProgress } = {}) {
  const merged = normalizeSettings(project, settings);
  const id = exportId || uid('exp_');
  const platformSlug = PLATFORM_SLUGS[preset.id] || String(preset.id || 'export').replace(/[^a-z0-9]+/gi, '-').toLowerCase();
  const fileName = `4vision-technologies-${project.id.slice(-6)}-${platformSlug}-${aspect.replace(':', 'x')}-${resolution.toLowerCase()}-${id.slice(-4)}.mp4`;
  const outputPath = projectFile(project.id, 'exports', fileName);
  const result = await renderVideo(project, {
    aspect,
    resolution,
    settings: merged,
    outputPath,
    onProgress,
  });
  const stat = await fs.stat(outputPath);
  return {
    ...result,
    id,
    fileName,
    size: stat.size,
    url: `${projectUrl(project.id, 'exports', fileName)}?v=${Date.now()}`,
  };
}

export async function environmentStatus() {
  const videoConfig = videoProviderConfig();
  const [ffmpeg, ffprobe, say] = await Promise.all([
    checkTool('ffmpeg', ['-version']),
    checkTool('ffprobe', ['-version']),
    checkTool('say', ['-v', '?']),
  ]);
  const elevenLabs = Boolean(
    process.env.ELEVENLABS_API_KEY
    && (process.env.ELEVENLABS_VOICE_ID || process.env.ELEVENLABS_VOICE_MAP)
  );
  return {
    ffmpeg,
    ffprobe,
    tts: elevenLabs || (say && process.env.NODE_ENV !== 'production'),
    aiVideo: Boolean(videoConfig.apiKey),
    videoProvider: videoConfig.provider,
    videoModel: videoConfig.model,
    elevenLabs,
    voiceMap: Boolean(process.env.ELEVENLABS_VOICE_MAP),
    lipsync: elevenLabs && process.env.ELEVENLABS_LIPSYNC_ENABLED === 'true',
  };
}
