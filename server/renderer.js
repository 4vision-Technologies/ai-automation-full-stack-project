import fs from 'node:fs/promises';
import path from 'node:path';
import { spawn } from 'node:child_process';
import { BACKGROUNDS, VOICES } from './presets.js';
import { aspectDims, generateFrame } from './frames.js';
import { synthesizeMusic } from './music.js';
import { projectFile, projectUrl } from './store.js';
import { clamp, hashString, uid } from './utils.js';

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

async function synthesizeVoice(text, voice, index, workDir) {
  const clean = String(text || '').trim();
  if (!clean) return null;
  const raw = path.join(workDir, `vo-${index}-raw.wav`);
  const wav = path.join(workDir, `vo-${index}.wav`);
  await run('say', ['-v', voice.id, '-r', String(voice.rate || 170), '-o', raw, '--data-format=LEI16@44100', clean], { timeout: 45000 });
  await run('ffmpeg', ['-y', '-hide_banner', '-loglevel', 'error', '-i', raw, '-ar', '44100', '-ac', '2', wav], { timeout: 30000 });
  const duration = await probeDuration(wav);
  return { wav, duration };
}

function motionExpression(motion, frames, settings) {
  const strength = settings.motion === 'subtle' ? 0.5 : 1;
  const zoomIn = 0.05 * strength;
  const zoomOut = 0.055 * strength;
  const panZoom = 0.03 * strength;
  const panBase = 1.018;
  switch (motion) {
    case 'out':
      return {
        z: `max(1.0,${(1 + zoomOut).toFixed(4)}-${(zoomOut / frames).toFixed(7)}*on)`,
        x: 'iw/2-(iw/zoom/2)',
        y: 'ih/2-(ih/zoom/2)',
      };
    case 'pan-right':
      return {
        z: `min(${(panBase + panZoom).toFixed(4)},${panBase.toFixed(4)}+${(panZoom / frames).toFixed(7)}*on)`,
        x: `(iw-iw/zoom)*on/${frames}`,
        y: 'ih/2-(ih/zoom/2)',
      };
    case 'pan-left':
      return {
        z: `min(${(panBase + panZoom).toFixed(4)},${panBase.toFixed(4)}+${(panZoom / frames).toFixed(7)}*on)`,
        x: `(iw-iw/zoom)*(1-on/${frames})`,
        y: 'ih/2-(ih/zoom/2)',
      };
    default:
      return {
        z: `min(${(1 + zoomIn).toFixed(4)},${(1.006).toFixed(4)}+${(zoomIn / frames).toFixed(7)}*on)`,
        x: 'iw/2-(iw/zoom/2)',
        y: 'ih/2-(ih/zoom/2)',
      };
  }
}

function videoEncoder(resolution, isIntermediate = false) {
  if (isIntermediate) return ['-c:v', 'libx264', '-preset', 'ultrafast', '-crf', '18', '-pix_fmt', 'yuv420p'];
  if (resolution === '4K') return ['-c:v', 'libx264', '-preset', 'ultrafast', '-crf', '21', '-pix_fmt', 'yuv420p'];
  return ['-c:v', 'libx264', '-preset', 'veryfast', '-crf', '19', '-pix_fmt', 'yuv420p'];
}

export async function renderVideo(project, options = {}) {
  const settings = normalizeSettings(project, options.settings);
  const aspect = options.aspect || '9:16';
  const resolution = options.resolution || '1080p';
  const { width, height } = options.width && options.height ? { width: options.width, height: options.height } : aspectDims(aspect, resolution);
  const scenes = project.script?.scenes || [];
  if (!scenes.length) throw new Error('No storyboard scenes to render');
  if (!project.character?.name) throw new Error('Choose a character before rendering');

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
      if (useVoice && scenes[i].vo?.trim()) {
        try {
          clip = await synthesizeVoice(scenes[i].vo, voice, i, workDir);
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
      const frames = Math.max(Math.round(FPS * 2.4), Math.round(rawSeconds * FPS));
      return { seconds: frames / FPS, frames };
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
    try {
      if (settings.music !== 'none' && settings.musicVolume > 0) {
        musicPath = path.join(workDir, 'music.wav');
        await synthesizeMusic({
          duration: totalDuration + 0.35,
          mood: settings.music,
          outputPath: musicPath,
          seed: hashString(`${project.id}${settings.music}`) % 997,
        });
      }
    } catch (error) {
      console.warn('[render] music synthesis failed, continuing without score:', error.message);
      musicPath = null;
    }

    report(30, 'Composing scene frames');
    const frameFiles = [];
    for (let i = 0; i < scenes.length; i += 1) {
      const buffer = await generateFrame(project, scenes[i], i, {
        aspect,
        width,
        height,
        captions: settings.captions,
        captionStyle: settings.captionStyle,
        grade: settings.colorGrade,
        totalScenes: scenes.length,
      });
      const file = path.join(workDir, `frame-${i}.png`);
      await fs.writeFile(file, buffer);
      frameFiles.push(file);
      report(30 + (18 * (i + 1)) / scenes.length, `Composing scene frames · ${i + 1}/${scenes.length}`);
    }

    report(50, 'Animating cinematic motion');
    const clipFiles = [];
    for (let i = 0; i < scenes.length; i += 1) {
      const { frames } = planned[i];
      const motion = motionExpression(scenes[i].motion || 'in', frames, settings);
      const filter = `zoompan=z='${motion.z}':x='${motion.x}':y='${motion.y}':d=${frames}:s=${width}x${height}:fps=${FPS},format=yuv420p`;
      const clipFile = path.join(workDir, `clip-${i}.mp4`);
      await run('ffmpeg', [
        '-y', '-hide_banner', '-loglevel', 'error',
        '-i', frameFiles[i],
        '-vf', filter,
        '-frames:v', String(frames),
        ...videoEncoder(resolution, true),
        '-r', String(FPS),
        '-an',
        clipFile,
      ], { timeout: resolution === '4K' ? 420000 : 180000 });
      clipFiles.push(clipFile);
      report(50 + (30 * (i + 1)) / scenes.length, `Animating scenes · ${i + 1}/${scenes.length}`);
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
        parts.push(`[narr][score]amix=inputs=2:duration=longest:normalize=0,alimiter=limit=0.95,afade=t=out:st=${fadeStart}:d=0.9[aout]`);
      } else {
        parts.push(`[narr]alimiter=limit=0.95,afade=t=out:st=${fadeStart}:d=0.9[aout]`);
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
  const [ffmpeg, ffprobe, say] = await Promise.all([
    checkTool('ffmpeg', ['-version']),
    checkTool('ffprobe', ['-version']),
    checkTool('say', ['-v', '?']),
  ]);
  return { ffmpeg, ffprobe, tts: say };
}
