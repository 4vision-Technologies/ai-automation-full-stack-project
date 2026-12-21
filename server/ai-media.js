import fs from 'node:fs/promises';
import path from 'node:path';
import { setTimeout as sleep } from 'node:timers/promises';

const KLING_BASE = process.env.KLING_API_BASE || 'https://api-singapore.klingai.com';
const META_MODEL_API_BASE = 'https://api.meta.ai/v1';
const TRANSIENT_STATUSES = new Set([429, 502, 503, 504]);

export function videoProviderConfig() {
  const provider = process.env.VIDEO_PROVIDER || 'kling';
  if (provider === 'kling') {
    return {
      provider,
      label: 'Kling 4.0 Flash',
      model: 'kling-4.0-flash',
      apiKey: process.env.KLING_API_KEY,
      envKey: 'KLING_API_KEY',
      minDuration: 3,
      maxDuration: 20,
    };
  }
  if (provider === 'meta') {
    return {
      provider,
      label: 'Muse Video 2.0',
      model: 'muse-video-2.0',
      apiKey: process.env.META_MODEL_API_KEY,
      envKey: 'META_MODEL_API_KEY',
      minDuration: 4,
      maxDuration: 30,
    };
  }
  throw new Error('VIDEO_PROVIDER must be either "kling" or "meta".');
}

function klingHeaders() {
  const key = process.env.KLING_API_KEY;
  if (!key) throw new Error('Kling video generation is unavailable: KLING_API_KEY is not configured on the server.');
  return { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' };
}

function elevenLabsKey() {
  const key = process.env.ELEVENLABS_API_KEY;
  if (!key) throw new Error('ElevenLabs is unavailable: ELEVENLABS_API_KEY is not configured on the server.');
  return key;
}

async function readJson(response, label) {
  const body = await response.text();
  let data;
  try {
    data = JSON.parse(body);
  } catch {
    throw new Error(`${label} returned non-JSON (${response.status}): ${body.slice(0, 400)}`);
  }
  if (!response.ok || (typeof data.code === 'number' && data.code !== 0)) {
    throw new Error(`${label} failed (${response.status}): ${data.message || data.error?.message || body.slice(0, 400)}`);
  }
  return data;
}

async function fetchReadOnly(url, { headers, timeoutMs, label }) {
  let lastError;
  for (let attempt = 0; attempt < 3; attempt += 1) {
    try {
      const response = await fetch(url, {
        headers,
        signal: AbortSignal.timeout(timeoutMs),
      });
      if (attempt < 2 && TRANSIENT_STATUSES.has(response.status)) {
        const retryAfter = Number(response.headers.get('retry-after'));
        const delay = Number.isFinite(retryAfter) && retryAfter > 0
          ? Math.min(retryAfter * 1000, 10000)
          : 1000 * (attempt + 1);
        await sleep(delay);
        continue;
      }
      return response;
    } catch (error) {
      lastError = error;
      if (attempt < 2) {
        await sleep(1000 * (attempt + 1));
        continue;
      }
    }
  }
  throw new Error(`${label} request failed after retries: ${lastError?.message || 'network error'}`);
}

function boundedEnvironmentNumber(name, fallback, min, max) {
  const raw = process.env[name];
  if (raw === undefined || raw === '') return fallback;
  const value = Number(raw);
  if (!Number.isFinite(value) || value < min || value > max) {
    throw new Error(`${name} must be a number between ${min} and ${max}.`);
  }
  return value;
}

function pollInterval(envName, fallback) {
  return boundedEnvironmentNumber(envName, fallback, 1000, 60000);
}

function pollTimeout(envName, fallback) {
  return boundedEnvironmentNumber(envName, fallback, 1000, 1800000);
}

function voiceSetting(name, fallback) {
  const raw = process.env[name];
  if (raw === undefined || raw === '') return fallback;
  const value = Number(raw);
  if (!Number.isFinite(value) || value < 0 || value > 1) {
    throw new Error(`${name} must be a number from 0 to 1.`);
  }
  return value;
}

function taskFailureMessage(message, fallback) {
  if (typeof message === 'string' && message.trim()) return message.trim().slice(0, 400);
  if (message && typeof message.message === 'string') return message.message.slice(0, 400);
  return fallback;
}

/** Generate one real moving scene from its rendered character reference frame. */
export async function generateKlingScene({
  framePath,
  scene,
  project,
  duration,
  aspect,
  motionStyle = 'dynamic',
  outputPath,
  onStatus = () => {},
  existingTaskId = null,
  onTaskCreated = async () => {},
  onTaskFailed = async () => {},
}) {
  const headers = klingHeaders();
  const seconds = Math.round(Number(duration));
  if (!Number.isFinite(seconds) || seconds < 3 || seconds > 20) {
    throw new Error(`Kling 4.0 Flash requires each generated scene to be 3–20 seconds; received ${duration}.`);
  }
  const image = await fs.readFile(framePath);
  const extension = path.extname(framePath).toLowerCase();
  const mime = extension === '.jpg' || extension === '.jpeg' ? 'image/jpeg' : 'image/png';
  const imageData = `data:${mime};base64,${image.toString('base64')}`;
  const character = project.character?.name || 'the main character';
  const design = [project.character?.description, project.character?.style, project.character?.wardrobe, project.character?.framing]
    .filter(Boolean)
    .join('; ');
  const action = scene.action || 'performs the scene naturally';
  const visual = scene.visual || scene.description || scene.title || scene.label || 'a cinematic setting';
  const dialogue = String(scene.dialogue || '').trim();
  const prompt = [
    `Animate this exact first frame into a cinematic video. Preserve the identity, appearance, clothing, colors, and scene composition of ${character}.`,
    design ? `Character design: ${design}.` : '',
    `Generate a ${aspect || '9:16'} aspect-ratio video. Scene setting: ${visual}. Character action: ${action}. On-screen headline: ${scene.onScreenText || scene.title || scene.label || ''}.`,
    `Expression: ${scene.expression || project.character?.expression || 'natural and expressive'}.`,
    `Pose: ${scene.pose || project.character?.pose || 'natural posture'}. Camera: ${scene.camera || 'gentle cinematic tracking shot with natural camera movement'}.`,
    `Movement intensity: ${motionStyle === 'subtle' ? 'restrained and natural' : 'expressive and clearly visible'}.`,
    'Include continuous natural body movement, believable gestures, environmental motion, realistic physics, and subtle facial expression changes. Do not freeze the subject or turn the clip into a slideshow.',
    dialogue ? `The character visibly speaks this line with natural mouth movement: “${dialogue}”.` : '',
    'Keep the visual style consistent throughout the clip. No cuts, no extra characters, no text overlays, no logos.',
  ].filter(Boolean).join(' ');
  const intervalMs = pollInterval('KLING_POLL_INTERVAL_MS', 8000);
  const timeoutMs = pollTimeout('KLING_POLL_TIMEOUT_MS', 900000);

  let taskId = existingTaskId;
  if (!taskId) {
    onStatus('Submitting scene to Kling');
    const createResponse = await fetch(`${KLING_BASE}/image-to-video/kling-4.0-flash`, {
      method: 'POST',
      headers,
      body: JSON.stringify({
        contents: [
          { type: 'prompt', text: prompt },
          { type: 'first_frame', url: imageData },
        ],
        settings: { resolution: '720p', duration: seconds },
        options: { watermark_info: { enabled: false } },
      }),
      signal: AbortSignal.timeout(90000),
    });
    const created = await readJson(createResponse, 'Kling create task');
    taskId = created.data?.id;
    if (!taskId) throw new Error('Kling did not return a task ID.');
    await onTaskCreated(taskId);
  } else {
    onStatus(`Resuming Kling task ${taskId}`);
  }

  const deadline = Date.now() + timeoutMs;
  let resultUrl = null;
  while (Date.now() < deadline) {
    await sleep(intervalMs);
    const pollResponse = await fetchReadOnly(`${KLING_BASE}/tasks?task_ids=${encodeURIComponent(taskId)}`, {
      headers: { Authorization: `Bearer ${process.env.KLING_API_KEY}` },
      timeoutMs: 45000,
      label: 'Kling task status',
    });
    const polled = await readJson(pollResponse, 'Kling task status');
    const task = Array.isArray(polled.data) ? polled.data.find((item) => item.id === taskId) : polled.data;
    if (!task) continue;
    onStatus(`Kling scene status: ${task.status || 'processing'}`);
    if (task.status === 'failed') {
      await onTaskFailed(taskId);
      throw new Error(`Kling generation failed: ${taskFailureMessage(task.message, 'Provider reported a failed task.')}`);
    }
    if (task.status === 'succeeded') {
      resultUrl = task.outputs?.find((item) => item.type === 'video')?.url;
      break;
    }
  }
  if (!resultUrl) throw new Error(`Kling task ${taskId} did not finish before timeout or returned no video.`);

  onStatus('Downloading generated video scene');
  const videoResponse = await fetchReadOnly(resultUrl, {
    timeoutMs: 180000,
    label: 'Kling video download',
  });
  if (!videoResponse.ok) throw new Error(`Kling video download failed (${videoResponse.status}).`);
  const video = Buffer.from(await videoResponse.arrayBuffer());
  if (video.length === 0) throw new Error('Kling returned an empty video file.');
  await fs.writeFile(outputPath, video);
  return { outputPath, taskId, provider: 'kling-4.0-flash', duration: seconds };
}

/** Generate one real moving scene with Muse Video 2.0. */
export async function generateMuseVideoScene({
  framePath,
  scene,
  project,
  duration,
  aspect,
  motionStyle = 'dynamic',
  outputPath,
  onStatus = () => {},
  existingTaskId = null,
  onTaskCreated = async () => {},
  onTaskFailed = async () => {},
}) {
  const { apiKey } = videoProviderConfig();
  if (!apiKey) {
    throw new Error('Muse Video generation is unavailable: META_MODEL_API_KEY is not configured on the server.');
  }
  const seconds = Math.round(Number(duration));
  if (!Number.isFinite(seconds) || seconds < 4 || seconds > 30) {
    throw new Error(`Muse Video 2.0 requires each generated scene to be 4–30 seconds; received ${duration}.`);
  }
  const supportedRatios = new Set(['16:9', '9:16', '4:3', '3:4', '1:1', '21:9']);
  if (!supportedRatios.has(aspect)) {
    throw new Error(`Muse Video 2.0 does not support the ${aspect} aspect ratio.`);
  }

  const image = await fs.readFile(framePath);
  const extension = path.extname(framePath).toLowerCase();
  const mime = extension === '.jpg' || extension === '.jpeg' ? 'image/jpeg' : 'image/png';
  const imageUrl = `data:${mime};base64,${image.toString('base64')}`;
  const character = project.character?.name || 'the main character';
  const design = [project.character?.description, project.character?.style, project.character?.wardrobe, project.character?.framing]
    .filter(Boolean)
    .join('; ');
  const action = scene.action || 'performs the scene naturally';
  const visual = scene.visual || scene.description || scene.title || scene.label || 'a cinematic setting';
  const prompt = [
    `Animate @Image1 into a cinematic ${aspect} video clip. Preserve the identity, appearance, clothing, colors, and composition of ${character}.`,
    design ? `Character design: ${design}.` : '',
    `Scene setting: ${visual}. Character action: ${action}.`,
    `Expression: ${scene.expression || project.character?.expression || 'natural and expressive'}.`,
    `Pose: ${scene.pose || project.character?.pose || 'natural posture'}. Camera: ${scene.camera || 'gentle cinematic tracking shot'}.`,
    `Movement intensity: ${motionStyle === 'subtle' ? 'restrained and natural' : 'expressive and clearly visible'}.`,
    'Use believable gestures, environmental motion, realistic physics, and subtle facial expression changes. No cuts, on-screen text, or logos.',
    'Do not add spoken dialogue or music; the studio adds its own voiceover and soundtrack.',
  ].filter(Boolean).join(' ');
  const intervalMs = pollInterval('META_VIDEO_POLL_INTERVAL_MS', 12000);
  const timeoutMs = pollTimeout('META_VIDEO_POLL_TIMEOUT_MS', 900000);
  const headers = { Authorization: `Bearer ${apiKey}` };

  let videoId = existingTaskId;
  if (!videoId) {
    onStatus('Submitting scene to Muse Video');
    const createResponse = await fetch(`${META_MODEL_API_BASE}/videos`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        model: 'muse-video-2.0',
        prompt,
        reference_images: [{ image_url: imageUrl }],
        duration: seconds,
        ratio: aspect,
      }),
      signal: AbortSignal.timeout(90000),
    });
    const created = await readJson(createResponse, 'Muse Video create job');
    videoId = created.id;
    if (!videoId) throw new Error('Muse Video did not return a video ID.');
    await onTaskCreated(videoId);
  } else {
    onStatus(`Resuming Muse Video job ${videoId}`);
  }

  const deadline = Date.now() + timeoutMs;
  let completed = false;
  while (Date.now() < deadline) {
    await sleep(intervalMs);
    const response = await fetchReadOnly(`${META_MODEL_API_BASE}/videos/${encodeURIComponent(videoId)}`, {
      headers,
      timeoutMs: 45000,
      label: 'Muse Video job status',
    });
    const video = await readJson(response, 'Muse Video job status');
    onStatus(`Muse Video status: ${video.status || 'processing'}`);
    if (video.status === 'failed') {
      await onTaskFailed(videoId);
      throw new Error(`Muse Video generation failed: ${taskFailureMessage(video.error, 'Provider reported a failed job.')}`);
    }
    if (video.status === 'completed') {
      completed = true;
      break;
    }
  }
  if (!completed) throw new Error(`Muse Video job ${videoId} did not finish before timeout.`);

  onStatus('Downloading generated video scene');
  const videoResponse = await fetchReadOnly(`${META_MODEL_API_BASE}/videos/${encodeURIComponent(videoId)}/content`, {
    headers,
    timeoutMs: 180000,
    label: 'Muse Video download',
  });
  if (!videoResponse.ok) throw new Error(`Muse Video download failed (${videoResponse.status}).`);
  const video = Buffer.from(await videoResponse.arrayBuffer());
  if (video.length === 0) throw new Error('Muse Video returned an empty video file.');
  await fs.writeFile(outputPath, video);
  return { outputPath, taskId: videoId, provider: 'muse-video-2.0', duration: seconds };
}

/** Generate speech with the requested ElevenLabs voice ID. */
export async function generateElevenLabsSpeech({ text, outputPath, voiceId }) {
  const apiKey = elevenLabsKey();
  const selectedVoice = String(voiceId || process.env.ELEVENLABS_VOICE_ID || '').trim();
  if (!selectedVoice) throw new Error('Set ELEVENLABS_VOICE_ID or ELEVENLABS_VOICE_MAP on the server.');
  const spokenText = String(text || '').trim();
  if (!spokenText) throw new Error('Cannot synthesize an empty voiceover.');
  if (spokenText.length > 5000) throw new Error('ElevenLabs voiceover text exceeds the 5,000-character limit.');

  const modelId = process.env.ELEVENLABS_MODEL_ID || 'eleven_multilingual_v2';
  const response = await fetch(`https://api.elevenlabs.io/v1/text-to-speech/${encodeURIComponent(selectedVoice)}?output_format=mp3_44100_128`, {
    method: 'POST',
    headers: { 'xi-api-key': apiKey, 'Content-Type': 'application/json', Accept: 'audio/mpeg' },
    body: JSON.stringify({
      text: spokenText,
      model_id: modelId,
      voice_settings: {
        stability: voiceSetting('ELEVENLABS_STABILITY', 0.48),
        similarity_boost: voiceSetting('ELEVENLABS_SIMILARITY', 0.78),
        style: voiceSetting('ELEVENLABS_STYLE', 0.2),
        use_speaker_boost: true,
      },
    }),
    signal: AbortSignal.timeout(120000),
  });
  if (!response.ok) {
    const message = await response.text();
    throw new Error(`ElevenLabs TTS failed (${response.status}): ${message.slice(0, 400)}`);
  }
  const audio = Buffer.from(await response.arrayBuffer());
  if (audio.length === 0) throw new Error('ElevenLabs returned an empty audio file.');
  await fs.writeFile(outputPath, audio);
  return outputPath;
}

/** Upload scene video and speech audio to ElevenLabs for synchronized mouth movement. */
export async function generateElevenLabsLipsync({
  videoPath,
  audioPath,
  outputPath,
  onStatus = () => {},
}) {
  const apiKey = elevenLabsKey();
  const video = await fs.readFile(videoPath);
  const audio = await fs.readFile(audioPath);
  const form = new FormData();
  form.append('video_file', new Blob([video], { type: 'video/mp4' }), path.basename(videoPath));
  form.append('audio_file', new Blob([audio], { type: 'audio/wav' }), path.basename(audioPath));
  form.append('model_id', process.env.ELEVENLABS_LIPSYNC_MODEL_ID || 'eleven_lipsync_v1');
  const intervalMs = pollInterval('ELEVENLABS_LIPSYNC_POLL_INTERVAL_MS', 7000);
  const timeoutMs = pollTimeout('ELEVENLABS_LIPSYNC_TIMEOUT_MS', 900000);

  onStatus('Submitting character lip-sync job');
  const createResponse = await fetch('https://api.elevenlabs.io/v1/lipsync', {
    method: 'POST',
    headers: { 'xi-api-key': apiKey },
    body: form,
    signal: AbortSignal.timeout(180000),
  });
  const created = await readJson(createResponse, 'ElevenLabs lipsync create');
  const jobId = created.lipsync_id;
  if (!jobId) throw new Error('ElevenLabs did not return a lip-sync job ID.');

  const deadline = Date.now() + timeoutMs;
  let syncedUrl = null;
  while (Date.now() < deadline) {
    await sleep(intervalMs);
    const response = await fetchReadOnly(`https://api.elevenlabs.io/v1/lipsync/${encodeURIComponent(jobId)}`, {
      headers: { 'xi-api-key': apiKey },
      timeoutMs: 45000,
      label: 'ElevenLabs lip-sync status',
    });
    const status = await readJson(response, 'ElevenLabs lipsync status');
    onStatus(`Lip-sync status: ${status.status || 'processing'}`);
    if (status.status === 'failed') {
      throw new Error(`ElevenLabs lip-sync failed: ${taskFailureMessage(status.error, 'Provider reported a failed job.')}`);
    }
    if (status.status === 'completed') {
      syncedUrl = status.outputs?.synced_video;
      break;
    }
  }
  if (!syncedUrl) throw new Error(`ElevenLabs lip-sync job ${jobId} timed out or returned no synchronized video.`);

  const syncedResponse = await fetchReadOnly(syncedUrl, {
    timeoutMs: 180000,
    label: 'ElevenLabs lip-sync download',
  });
  if (!syncedResponse.ok) throw new Error(`ElevenLabs lip-sync download failed (${syncedResponse.status}).`);
  const syncedVideo = Buffer.from(await syncedResponse.arrayBuffer());
  if (syncedVideo.length === 0) throw new Error('ElevenLabs returned an empty synchronized video.');
  await fs.writeFile(outputPath, syncedVideo);
  return { outputPath, jobId };
}
