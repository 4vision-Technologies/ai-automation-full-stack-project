import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import {
  generateElevenLabsLipsync,
  generateElevenLabsSpeech,
  generateKlingScene,
  generateMuseVideoScene,
} from './ai-media.js';

async function withTempDir(runTest) {
  const directory = await fs.mkdtemp(path.join(os.tmpdir(), '4vision-ai-media-'));
  try {
    await runTest(directory);
  } finally {
    await fs.rm(directory, { recursive: true, force: true });
  }
}

function jsonResponse(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'content-type': 'application/json' },
  });
}

async function withEnv(values, runTest) {
  const previous = new Map(Object.keys(values).map((key) => [key, process.env[key]]));
  Object.entries(values).forEach(([key, value]) => {
    if (value === undefined) delete process.env[key];
    else process.env[key] = value;
  });
  try {
    await runTest();
  } finally {
    for (const [key, value] of previous) {
      if (value === undefined) delete process.env[key];
      else process.env[key] = value;
    }
  }
}

test('Kling generates and downloads a real video task result', async () => {
  await withTempDir(async (directory) => {
    const framePath = path.join(directory, 'frame.jpg');
    const outputPath = path.join(directory, 'scene.mp4');
    const videoBytes = Buffer.from('mock-mp4-content');
    await fs.writeFile(framePath, Buffer.from('jpeg-frame'));

    await withEnv({
      KLING_API_KEY: 'test-kling-key',
      KLING_POLL_INTERVAL_MS: '1000',
      KLING_POLL_TIMEOUT_MS: '5000',
    }, async () => {
      const originalFetch = globalThis.fetch;
      const requests = [];
      globalThis.fetch = async (input, options = {}) => {
        const url = String(input);
        requests.push({ url, options });
        if (url.endsWith('/image-to-video/kling-4.0-flash')) {
          const body = JSON.parse(options.body);
          assert.equal(body.settings.resolution, '720p');
          assert.equal(body.settings.duration, 3);
          assert.match(body.contents[1].url, /^data:image\/jpeg;base64,/);
          return jsonResponse({ code: 0, data: { id: 'task-123' } });
        }
        if (url.includes('/tasks?task_ids=task-123')) {
          return jsonResponse({
            code: 0,
            data: [{ id: 'task-123', status: 'succeeded', outputs: [{ type: 'video', url: 'https://media.example/scene.mp4' }] }],
          });
        }
        if (url === 'https://media.example/scene.mp4') {
          return new Response(videoBytes, { status: 200 });
        }
        throw new Error(`Unexpected request: ${url}`);
      };

      try {
        const result = await generateKlingScene({
          framePath,
          scene: { action: 'The character turns and waves' },
          project: { character: { name: 'Maya' } },
          duration: 3,
          aspect: '9:16',
          outputPath,
        });
        assert.equal(result.taskId, 'task-123');
        assert.equal(result.provider, 'kling-4.0-flash');
        assert.deepEqual(await fs.readFile(outputPath), videoBytes);
        assert.equal(requests.length, 3);
        assert.equal(requests[0].options.headers.Authorization, 'Bearer test-kling-key');
      } finally {
        globalThis.fetch = originalFetch;
      }
    });
  });
});

test('Kling task failures are reported instead of returning a success-shaped result', async () => {
  await withTempDir(async (directory) => {
    const framePath = path.join(directory, 'frame.png');
    await fs.writeFile(framePath, Buffer.from('frame'));
    await withEnv({
      KLING_API_KEY: 'test-kling-key',
      KLING_POLL_INTERVAL_MS: '1000',
      KLING_POLL_TIMEOUT_MS: '5000',
    }, async () => {
      const originalFetch = globalThis.fetch;
      globalThis.fetch = async (input) => {
        const url = String(input);
        if (url.endsWith('/image-to-video/kling-4.0-flash')) {
          return jsonResponse({ code: 0, data: { id: 'task-failed' } });
        }
        if (url.includes('/tasks?task_ids=task-failed')) {
          return jsonResponse({ code: 0, data: [{ id: 'task-failed', status: 'failed', message: 'content rejected' }] });
        }
        throw new Error(`Unexpected request: ${url}`);
      };
      try {
        await assert.rejects(
          generateKlingScene({
            framePath,
            scene: {},
            project: {},
            duration: 3,
            outputPath: path.join(directory, 'scene.mp4'),
          }),
          /Kling generation failed: content rejected/
        );
      } finally {
        globalThis.fetch = originalFetch;
      }
    });
  });
});

test('Kling resumes a saved task without creating a duplicate provider job', async () => {
  await withTempDir(async (directory) => {
    const framePath = path.join(directory, 'frame.png');
    const outputPath = path.join(directory, 'scene.mp4');
    const videoBytes = Buffer.from('resumed-mp4-content');
    await fs.writeFile(framePath, Buffer.from('frame'));
    await withEnv({
      KLING_API_KEY: 'test-kling-key',
      KLING_POLL_INTERVAL_MS: '1000',
      KLING_POLL_TIMEOUT_MS: '5000',
    }, async () => {
      const originalFetch = globalThis.fetch;
      const requests = [];
      globalThis.fetch = async (input) => {
        const url = String(input);
        requests.push(url);
        if (url.includes('/tasks?task_ids=saved-task')) {
          return jsonResponse({
            code: 0,
            data: [{ id: 'saved-task', status: 'succeeded', outputs: [{ type: 'video', url: 'https://media.example/resumed.mp4' }] }],
          });
        }
        if (url === 'https://media.example/resumed.mp4') return new Response(videoBytes, { status: 200 });
        throw new Error(`Unexpected request: ${url}`);
      };
      try {
        const result = await generateKlingScene({
          framePath,
          scene: {},
          project: {},
          duration: 3,
          outputPath,
          existingTaskId: 'saved-task',
        });
        assert.equal(result.taskId, 'saved-task');
        assert.equal(requests.some((url) => url.endsWith('/image-to-video/kling-4.0-flash')), false);
        assert.deepEqual(await fs.readFile(outputPath), videoBytes);
      } finally {
        globalThis.fetch = originalFetch;
      }
    });
  });
});

test('Muse Video creates, polls, and downloads a scene with its image reference', async () => {
  await withTempDir(async (directory) => {
    const framePath = path.join(directory, 'frame.jpg');
    const outputPath = path.join(directory, 'scene.mp4');
    const videoBytes = Buffer.from('mock-muse-video');
    await fs.writeFile(framePath, Buffer.from('jpeg-frame'));

    await withEnv({
      VIDEO_PROVIDER: 'meta',
      META_MODEL_API_KEY: 'test-meta-key',
      META_VIDEO_POLL_INTERVAL_MS: '1000',
      META_VIDEO_POLL_TIMEOUT_MS: '5000',
    }, async () => {
      const originalFetch = globalThis.fetch;
      const requests = [];
      globalThis.fetch = async (input, options = {}) => {
        const url = String(input);
        requests.push({ url, options });
        if (url === 'https://api.meta.ai/v1/videos') {
          const body = JSON.parse(options.body);
          assert.equal(body.model, 'muse-video-2.0');
          assert.equal(body.duration, 4);
          assert.equal(body.ratio, '9:16');
          assert.match(body.prompt, /@Image1/);
          assert.match(body.reference_images[0].image_url, /^data:image\/jpeg;base64,/);
          return jsonResponse({ id: 'video-123', status: 'queued' });
        }
        if (url === 'https://api.meta.ai/v1/videos/video-123') {
          return jsonResponse({ id: 'video-123', status: 'completed' });
        }
        if (url === 'https://api.meta.ai/v1/videos/video-123/content') {
          return new Response(videoBytes, { status: 200 });
        }
        throw new Error(`Unexpected request: ${url}`);
      };

      try {
        const result = await generateMuseVideoScene({
          framePath,
          scene: { action: 'The character turns and waves' },
          project: { character: { name: 'Maya' } },
          duration: 4,
          aspect: '9:16',
          outputPath,
        });
        assert.equal(result.taskId, 'video-123');
        assert.equal(result.provider, 'muse-video-2.0');
        assert.deepEqual(await fs.readFile(outputPath), videoBytes);
        assert.equal(requests.length, 3);
        assert.equal(requests[0].options.headers.Authorization, 'Bearer test-meta-key');
      } finally {
        globalThis.fetch = originalFetch;
      }
    });
  });
});

test('Muse Video task failures report the provider reason and clear the saved task', async () => {
  await withTempDir(async (directory) => {
    const framePath = path.join(directory, 'frame.png');
    await fs.writeFile(framePath, Buffer.from('frame'));
    await withEnv({
      VIDEO_PROVIDER: 'meta',
      META_MODEL_API_KEY: 'test-meta-key',
      META_VIDEO_POLL_INTERVAL_MS: '1000',
      META_VIDEO_POLL_TIMEOUT_MS: '5000',
    }, async () => {
      const originalFetch = globalThis.fetch;
      let failedTaskId = null;
      globalThis.fetch = async (input) => {
        const url = String(input);
        if (url === 'https://api.meta.ai/v1/videos') {
          return jsonResponse({ id: 'video-failed', status: 'queued' });
        }
        if (url.endsWith('/videos/video-failed')) {
          return jsonResponse({ status: 'failed', error: { message: 'content rejected' } });
        }
        throw new Error(`Unexpected request: ${url}`);
      };
      try {
        await assert.rejects(
          generateMuseVideoScene({
            framePath,
            scene: {},
            project: {},
            duration: 4,
            aspect: '9:16',
            outputPath: path.join(directory, 'scene.mp4'),
            onTaskFailed: async (id) => { failedTaskId = id; },
          }),
          /Muse Video generation failed: content rejected/
        );
        assert.equal(failedTaskId, 'video-failed');
      } finally {
        globalThis.fetch = originalFetch;
      }
    });
  });
});

test('ElevenLabs speech uses the selected voice ID and persists returned audio', async () => {
  await withTempDir(async (directory) => {
    await withEnv({ ELEVENLABS_API_KEY: 'test-elevenlabs-key' }, async () => {
      const outputPath = path.join(directory, 'speech.mp3');
      const audioBytes = Buffer.from('mock-mp3-content');
      const originalFetch = globalThis.fetch;
      globalThis.fetch = async (input, options = {}) => {
        assert.match(String(input), /text-to-speech\/selected-voice/);
        assert.equal(options.headers['xi-api-key'], 'test-elevenlabs-key');
        assert.equal(JSON.parse(options.body).text, 'Hello there.');
        return new Response(audioBytes, { status: 200 });
      };
      try {
        await generateElevenLabsSpeech({
          text: 'Hello there.',
          voiceId: 'selected-voice',
          outputPath,
        });
        assert.deepEqual(await fs.readFile(outputPath), audioBytes);
      } finally {
        globalThis.fetch = originalFetch;
      }
    });
  });
});

test('ElevenLabs lip-sync failures surface the provider reason', async () => {
  await withTempDir(async (directory) => {
    const videoPath = path.join(directory, 'scene.mp4');
    const audioPath = path.join(directory, 'speech.wav');
    await fs.writeFile(videoPath, Buffer.from('video'));
    await fs.writeFile(audioPath, Buffer.from('audio'));
    await withEnv({
      ELEVENLABS_API_KEY: 'test-elevenlabs-key',
      ELEVENLABS_LIPSYNC_POLL_INTERVAL_MS: '1000',
      ELEVENLABS_LIPSYNC_TIMEOUT_MS: '5000',
    }, async () => {
      const originalFetch = globalThis.fetch;
      globalThis.fetch = async (input) => {
        const url = String(input);
        if (url === 'https://api.elevenlabs.io/v1/lipsync') {
          return jsonResponse({ lipsync_id: 'sync-123' });
        }
        if (url.endsWith('/v1/lipsync/sync-123')) {
          return jsonResponse({ status: 'failed', error: { message: 'audio is too short' } });
        }
        throw new Error(`Unexpected request: ${url}`);
      };
      try {
        await assert.rejects(
          generateElevenLabsLipsync({
            videoPath,
            audioPath,
            outputPath: path.join(directory, 'synced.mp4'),
          }),
          /ElevenLabs lip-sync failed: audio is too short/
        );
      } finally {
        globalThis.fetch = originalFetch;
      }
    });
  });
});

test('ElevenLabs lip-sync downloads and saves the completed synchronized clip', async () => {
  await withTempDir(async (directory) => {
    const videoPath = path.join(directory, 'scene.mp4');
    const audioPath = path.join(directory, 'speech.wav');
    const outputPath = path.join(directory, 'synced.mp4');
    const synchronizedBytes = Buffer.from('synced-video');
    await fs.writeFile(videoPath, Buffer.from('video'));
    await fs.writeFile(audioPath, Buffer.from('audio'));
    await withEnv({
      ELEVENLABS_API_KEY: 'test-elevenlabs-key',
      ELEVENLABS_LIPSYNC_POLL_INTERVAL_MS: '1000',
      ELEVENLABS_LIPSYNC_TIMEOUT_MS: '5000',
    }, async () => {
      const originalFetch = globalThis.fetch;
      globalThis.fetch = async (input, options = {}) => {
        const url = String(input);
        if (url === 'https://api.elevenlabs.io/v1/lipsync') {
          assert.equal(options.headers['xi-api-key'], 'test-elevenlabs-key');
          assert.equal(options.body.get('model_id'), 'eleven_lipsync_v1');
          assert.ok(options.body.get('video_file'));
          assert.ok(options.body.get('audio_file'));
          return jsonResponse({ lipsync_id: 'sync-complete' });
        }
        if (url.endsWith('/v1/lipsync/sync-complete')) {
          return jsonResponse({
            status: 'completed',
            outputs: { synced_video: 'https://media.example/synced.mp4' },
          });
        }
        if (url === 'https://media.example/synced.mp4') {
          return new Response(synchronizedBytes, { status: 200 });
        }
        throw new Error(`Unexpected request: ${url}`);
      };
      try {
        const result = await generateElevenLabsLipsync({ videoPath, audioPath, outputPath });
        assert.equal(result.jobId, 'sync-complete');
        assert.deepEqual(await fs.readFile(outputPath), synchronizedBytes);
      } finally {
        globalThis.fetch = originalFetch;
      }
    });
  });
});
