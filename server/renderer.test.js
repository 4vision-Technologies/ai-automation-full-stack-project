import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import sharp from 'sharp';

const originalEnv = new Map(
  ['DATA_DIR', 'NODE_ENV', 'VIDEO_PROVIDER', 'KLING_API_KEY', 'KLING_POLL_INTERVAL_MS', 'KLING_POLL_TIMEOUT_MS',
    'META_MODEL_API_KEY', 'META_VIDEO_POLL_INTERVAL_MS', 'META_VIDEO_POLL_TIMEOUT_MS',
    'ELEVENLABS_API_KEY', 'ELEVENLABS_VOICE_ID', 'ELEVENLABS_VOICE_MAP']
    .map((key) => [key, process.env[key]])
);
const dataDirectory = await fs.mkdtemp(path.join(os.tmpdir(), '4vision-render-test-'));
process.env.DATA_DIR = dataDirectory;
process.env.NODE_ENV = 'test';
process.env.VIDEO_PROVIDER = 'kling';

const { projectFile } = await import('./store.js');
const { renderVideo } = await import('./renderer.js');

test.after(async () => {
  await fs.rm(dataDirectory, { recursive: true, force: true });
  for (const [key, value] of originalEnv) {
    if (value === undefined) delete process.env[key];
    else process.env[key] = value;
  }
});

test('renderer refuses a final video when Kling is not configured', async () => {
  const previous = process.env.KLING_API_KEY;
  delete process.env.KLING_API_KEY;
  try {
    await assert.rejects(
      renderVideo({
        id: 'no-provider-project',
        character: { name: 'Test Host' },
        script: { scenes: [{ id: 'scene_one', duration: 3 }] },
      }),
      /No still-image video was created/
    );
  } finally {
    if (previous === undefined) delete process.env.KLING_API_KEY;
    else process.env.KLING_API_KEY = previous;
  }
});

test('renderer assembles cached Kling clips and ElevenLabs speech into moving MP4 output', async () => {
  const projectId = 'render-test-project';
  const assetsPath = projectFile(projectId, 'assets');
  await fs.mkdir(assetsPath, { recursive: true });
  await sharp({ create: { width: 400, height: 600, channels: 3, background: '#6d4cff' } })
    .png()
    .toFile(path.join(assetsPath, 'character.png'));

  const providerVideo = path.join(dataDirectory, 'provider-video.mp4');
  const providerAudio = path.join(dataDirectory, 'provider-audio.wav');
  execFileSync('ffmpeg', [
    '-y', '-hide_banner', '-loglevel', 'error',
    '-f', 'lavfi', '-i', 'testsrc2=size=360x640:rate=24:duration=3',
    '-c:v', 'libx264', '-preset', 'ultrafast', '-pix_fmt', 'yuv420p',
    '-an', providerVideo,
  ]);
  execFileSync('ffmpeg', [
    '-y', '-hide_banner', '-loglevel', 'error',
    '-f', 'lavfi', '-i', 'sine=frequency=440:duration=2',
    '-ar', '44100', '-ac', '2', providerAudio,
  ]);
  const videoBytes = await fs.readFile(providerVideo);
  const audioBytes = await fs.readFile(providerAudio);
  const originalFetch = globalThis.fetch;
  const originalKeys = new Map(
    ['VIDEO_PROVIDER', 'KLING_API_KEY', 'KLING_POLL_INTERVAL_MS', 'KLING_POLL_TIMEOUT_MS',
      'ELEVENLABS_API_KEY', 'ELEVENLABS_VOICE_ID', 'ELEVENLABS_VOICE_MAP']
      .map((key) => [key, process.env[key]])
  );
  process.env.KLING_API_KEY = 'test-kling-key';
  process.env.KLING_POLL_INTERVAL_MS = '1000';
  process.env.KLING_POLL_TIMEOUT_MS = '5000';
  process.env.ELEVENLABS_API_KEY = 'test-elevenlabs-key';
  delete process.env.ELEVENLABS_VOICE_ID;
  process.env.ELEVENLABS_VOICE_MAP = '{"Daniel":"mapped-voice"}';
  let klingCreates = 0;
  let voiceCreates = 0;
  globalThis.fetch = async (input, options = {}) => {
    const url = String(input);
    if (url.endsWith('/image-to-video/kling-4.0-flash')) {
      klingCreates += 1;
      return new Response(JSON.stringify({ code: 0, data: { id: 'render-task' } }), { status: 200 });
    }
    if (url.includes('/tasks?task_ids=render-task')) {
      return new Response(JSON.stringify({
        code: 0,
        data: [{ id: 'render-task', status: 'succeeded', outputs: [{ type: 'video', url: 'https://media.example/render.mp4' }] }],
      }), { status: 200 });
    }
    if (url === 'https://media.example/render.mp4') return new Response(videoBytes, { status: 200 });
    if (url.includes('/text-to-speech/mapped-voice')) {
      voiceCreates += 1;
      assert.equal(options.headers['xi-api-key'], 'test-elevenlabs-key');
      return new Response(audioBytes, { status: 200 });
    }
    throw new Error(`Unexpected request: ${url}`);
  };

  const project = {
    id: projectId,
    title: 'Moving scene regression',
    character: {
      name: 'Test Host',
      imageFile: 'character.png',
      presetId: null,
      voiceId: 'Daniel',
      expression: 'Curious',
      accent: '#D8FF5F',
    },
    script: {
      scenes: [{
        id: 'scene_one',
        label: 'First beat',
        title: 'A moving scene',
        onScreenText: 'A moving scene',
        vo: 'This is a short test narration.',
        visual: 'A bright studio with a moving host.',
        action: 'The host gestures naturally.',
        camera: 'Slow push-in',
        expression: 'Curious',
        duration: 3,
      }],
    },
    edit: { settings: {} },
  };
  const options = {
    aspect: '9:16',
    resolution: '720p',
    width: 360,
    height: 640,
    settings: { voiceId: 'Daniel', music: 'none', captions: true, colorGrade: 'none' },
  };

  try {
    const firstOutput = projectFile(projectId, 'draft', 'first.mp4');
    const firstResult = await renderVideo(project, { ...options, outputPath: firstOutput, workId: 'first-render' });
    assert.equal(firstResult.sceneAssets.length, 1);
    assert.equal(firstResult.audioAssets.length, 1);
    assert.equal(klingCreates, 1);
    assert.equal(voiceCreates, 1);
    await fs.access(projectFile(projectId, 'generated-media', path.basename(firstResult.sceneAssets[0].url)));

    const secondOutput = projectFile(projectId, 'draft', 'second.mp4');
    const secondResult = await renderVideo(project, { ...options, outputPath: secondOutput, workId: 'second-render' });
    assert.equal(secondResult.sceneAssets[0].url, firstResult.sceneAssets[0].url);
    assert.equal(klingCreates, 1, 'a successful scene clip should be reused on retry');
    assert.equal(voiceCreates, 1, 'a successful speech asset should be reused on retry');

    const streams = execFileSync('ffprobe', [
      '-v', 'error',
      '-show_entries', 'stream=codec_type',
      '-of', 'csv=p=0',
      secondOutput,
    ], { encoding: 'utf8' }).trim().split('\n');
    assert.deepEqual(new Set(streams), new Set(['video', 'audio']));
    const duration = Number(execFileSync('ffprobe', [
      '-v', 'error', '-show_entries', 'format=duration', '-of', 'default=nw=1:nk=1', secondOutput,
    ], { encoding: 'utf8' }).trim());
    assert.ok(duration >= 2.8 && duration <= 3.2, `final duration was ${duration}`);

    const frameOne = path.join(dataDirectory, 'frame-one.png');
    const frameTwo = path.join(dataDirectory, 'frame-two.png');
    for (const [time, output] of [['0.2', frameOne], ['2.2', frameTwo]]) {
      execFileSync('ffmpeg', [
        '-y', '-hide_banner', '-loglevel', 'error',
        '-ss', time, '-i', secondOutput, '-frames:v', '1', output,
      ]);
    }
    assert.notDeepEqual(await fs.readFile(frameOne), await fs.readFile(frameTwo), 'the final scene should contain motion');
  } finally {
    globalThis.fetch = originalFetch;
    for (const [key, value] of originalKeys) {
      if (value === undefined) delete process.env[key];
      else process.env[key] = value;
    }
  }
});

test('renderer selects Muse Video and pads short scenes to its minimum duration', async () => {
  const projectId = 'meta-render-test-project';
  const assetsPath = projectFile(projectId, 'assets');
  await fs.mkdir(assetsPath, { recursive: true });
  await sharp({ create: { width: 400, height: 600, channels: 3, background: '#6d4cff' } })
    .png()
    .toFile(path.join(assetsPath, 'character.png'));

  const providerVideo = path.join(dataDirectory, 'meta-provider-video.mp4');
  execFileSync('ffmpeg', [
    '-y', '-hide_banner', '-loglevel', 'error',
    '-f', 'lavfi', '-i', 'testsrc2=size=360x640:rate=24:duration=4',
    '-c:v', 'libx264', '-preset', 'ultrafast', '-pix_fmt', 'yuv420p',
    '-an', providerVideo,
  ]);
  const videoBytes = await fs.readFile(providerVideo);
  const originalFetch = globalThis.fetch;
  const originalKeys = new Map(
    ['VIDEO_PROVIDER', 'META_MODEL_API_KEY', 'META_VIDEO_POLL_INTERVAL_MS', 'META_VIDEO_POLL_TIMEOUT_MS']
      .map((key) => [key, process.env[key]])
  );
  process.env.VIDEO_PROVIDER = 'meta';
  process.env.META_MODEL_API_KEY = 'test-meta-key';
  process.env.META_VIDEO_POLL_INTERVAL_MS = '1000';
  process.env.META_VIDEO_POLL_TIMEOUT_MS = '5000';
  let generatedDuration;
  globalThis.fetch = async (input, options = {}) => {
    const url = String(input);
    if (url === 'https://api.meta.ai/v1/videos') {
      generatedDuration = JSON.parse(options.body).duration;
      assert.equal(options.headers.Authorization, 'Bearer test-meta-key');
      return new Response(JSON.stringify({ id: 'meta-render-task', status: 'queued' }), { status: 200 });
    }
    if (url.endsWith('/videos/meta-render-task')) {
      return new Response(JSON.stringify({ id: 'meta-render-task', status: 'completed' }), { status: 200 });
    }
    if (url.endsWith('/videos/meta-render-task/content')) return new Response(videoBytes, { status: 200 });
    throw new Error(`Unexpected request: ${url}`);
  };

  const project = {
    id: projectId,
    title: 'Muse provider selection',
    character: { name: 'Test Host', imageFile: 'character.png', voiceId: 'none' },
    script: {
      scenes: [{
        id: 'scene_one',
        title: 'A moving scene',
        visual: 'A bright studio with a moving host.',
        action: 'The host gestures naturally.',
        duration: 3,
      }],
    },
    edit: { settings: {} },
  };

  try {
    const outputPath = projectFile(projectId, 'draft', 'meta.mp4');
    const result = await renderVideo(project, {
      aspect: '9:16',
      resolution: '720p',
      width: 360,
      height: 640,
      settings: { voiceId: 'none', music: 'none', captions: false, colorGrade: 'none' },
      outputPath,
      workId: 'meta-render',
    });
    assert.equal(generatedDuration, 4);
    assert.equal(result.sceneAssets[0].provider, 'muse-video-2.0');
    assert.equal(result.duration, 3);
  } finally {
    globalThis.fetch = originalFetch;
    for (const [key, value] of originalKeys) {
      if (value === undefined) delete process.env[key];
      else process.env[key] = value;
    }
  }
});
