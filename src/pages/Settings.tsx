import { useState } from 'react';
import {
  AudioLines,
  Check,
  Clapperboard,
  Cloud,
  Copy,
  Cpu,
  Database,
  Film,
  Image as ImageIcon,
  Layers,
  Lock,
  RefreshCw,
  RotateCcw,
  Server,
  ShieldCheck,
  SlidersHorizontal,
  Sparkles,
  Terminal,
  Workflow,
} from 'lucide-react';
import { API_MODE, STEP_LABELS } from '../api';
import { useApp } from '../context';
import { ENGINE_META } from '../mock/engines';
import { resetMockWorkspace } from '../mock/store';

const ENV_TEMPLATE = `# Default: front-end preview powered by browser models
VITE_API_MODE=mock

# Live: connect to the server API
VITE_API_MODE=live

# Server-side real AI video, speech and optional lip-sync
VIDEO_PROVIDER=kling
KLING_API_KEY=
META_MODEL_API_KEY=
ELEVENLABS_API_KEY=
ELEVENLABS_VOICE_ID=
# Optional JSON map from Studio voice names to ElevenLabs voice IDs
ELEVENLABS_VOICE_MAP=
ELEVENLABS_LIPSYNC_ENABLED=false`;

const STACK: {
  component: string;
  tech: string;
  detail: string;
  icon: typeof Server;
  status: 'today' | 'planned' | 'later';
}[] = [
  {
    component: 'Web dashboard',
    tech: 'Next.js (recommended)',
    detail: 'This mockup runs on the existing React + Vite dashboard',
    icon: Layers,
    status: 'today',
  },
  {
    component: 'Backend',
    tech: 'Node.js + Express',
    detail: 'Current API, validation and orchestration behind /api/*',
    icon: Server,
    status: 'today',
  },
  {
    component: 'Database',
    tech: 'JSON project files',
    detail: 'Single shared workspace stored under data/projects/',
    icon: Database,
    status: 'today',
  },
  {
    component: 'Background jobs',
    tech: 'In-process jobs',
    detail: 'Render progress is temporary; a durable queue is a future upgrade',
    icon: Workflow,
    status: 'today',
  },
  {
    component: 'File storage',
    tech: 'Local project folders',
    detail: 'Uploads, generated scene clips, audio, drafts and exports',
    icon: Cloud,
    status: 'today',
  },
  {
    component: 'AI intelligence',
    tech: 'LLM APIs',
    detail: 'Content DNA, Trend Discovery and AI Director engines',
    icon: Sparkles,
    status: 'planned',
  },
  {
    component: 'Image generation',
    tech: 'AI image generation APIs',
    detail: 'Character art and scene keyframes',
    icon: ImageIcon,
    status: 'planned',
  },
  {
    component: 'Video generation',
    tech: 'Kling 4.0 Flash / Muse Video 2.0',
    detail: 'Real image-to-video clips per storyboard scene',
    icon: Clapperboard,
    status: 'today',
  },
  {
    component: 'Voice generation',
    tech: 'ElevenLabs',
    detail: 'Mapped provider voices, per-scene narration and optional lip-sync',
    icon: AudioLines,
    status: 'today',
  },
  {
    component: 'Video processing',
    tech: 'FFmpeg',
    detail: 'Scene transitions, captions, audio mixing and platform encodes',
    icon: Film,
    status: 'today',
  },
  {
    component: 'Authentication',
    tech: 'Reverse-proxy Basic Auth',
    detail: 'Required on the current deployment; app-level multi-user auth is not implemented',
    icon: Lock,
    status: 'today',
  },
  {
    component: 'Infrastructure',
    tech: 'AWS / Cloud hosting',
    detail: 'Deployments, storage and scaling',
    icon: Server,
    status: 'planned',
  },
  {
    component: 'Mobile application',
    tech: 'Flutter',
    detail: 'Optional companion app',
    icon: Cpu,
    status: 'later',
  },
];

const STACK_LABEL: Record<string, string> = {
  today: 'In this mockup',
  planned: 'Planned',
  later: 'Optional',
};

function StatusRow({
  ok,
  title,
  detail,
  icon: Icon,
}: {
  ok: boolean;
  title: string;
  detail: string;
  icon: typeof Server;
}) {
  return (
    <div className="status-row">
      <span className={`status-icon ${ok ? 'is-ok' : 'is-warn'}`}>
        <Icon size={17} />
      </span>
      <div className="status-row-copy">
        <strong>{title}</strong>
        <span>{detail}</span>
      </div>
      <span className={`status-pill ${ok ? 'is-ok' : 'is-warn'}`}>
        {ok ? <Check size={13} /> : null}
        {ok ? 'Active' : 'Unavailable'}
      </span>
    </div>
  );
}

export default function Settings() {
  const { config, configError, refreshConfig, toast } = useApp();
  const [copied, setCopied] = useState(false);
  const [refreshing, setRefreshing] = useState(false);
  const [resetting, setResetting] = useState(false);

  const health = config?.health;
  const mode = health?.mode;
  const llm = health?.llm;
  const media = health?.media;
  const isMock = mode === 'mock' || (!mode && API_MODE === 'mock');

  const copyTemplate = async () => {
    try {
      await navigator.clipboard.writeText(ENV_TEMPLATE);
      setCopied(true);
      toast('Environment template copied.', 'success');
      window.setTimeout(() => setCopied(false), 2200);
    } catch {
      toast('Could not copy. Select the text and copy it manually.', 'error');
    }
  };

  const refresh = async () => {
    setRefreshing(true);
    await refreshConfig();
    setRefreshing(false);
    toast(configError ? 'Could not refresh system status.' : 'System status refreshed.', configError ? 'error' : 'success');
  };

  const resetWorkspace = async () => {
    if (resetting) return;
    setResetting(true);
    try {
      resetMockWorkspace();
      await refreshConfig();
      toast('Mock workspace reset. Sample projects are restored.', 'success');
    } catch {
      toast('Could not reset the mock workspace.', 'error');
    } finally {
      setResetting(false);
    }
  };

  return (
    <div className="page settings-page">
      <header className="page-head">
        <div>
          <div className="eyebrow">
            <SlidersHorizontal size={14} /> System
          </div>
          <h1 className="display page-title">
            The stack <em>behind the studio.</em>
          </h1>
          <p className="page-subtitle">
            {isMock
              ? 'This preview uses browser-based sample data. Projects are stored locally, and renders are simulated.'
              : 'This studio connects to your live server API. AI features use configured providers, and media renders run on the server.'}
          </p>
        </div>
        <div className="settings-head-actions">
          {isMock && (
            <button type="button" className="btn btn-dark btn-lg" onClick={() => void resetWorkspace()} disabled={resetting}>
              {resetting ? <span className="spinner spinner-sm" /> : <RotateCcw size={17} />}
              Reset mock data
            </button>
          )}
          <button type="button" className="btn btn-lime btn-lg" onClick={() => void refresh()} disabled={refreshing}>
            {refreshing ? <span className="spinner spinner-sm" /> : <RefreshCw size={17} />}
            Refresh status
          </button>
        </div>
      </header>

      {configError && (
        <div className="offline-banner card">
          <div>
            <strong>Studio configuration could not be loaded.</strong>
            <p>{configError}</p>
          </div>
          <button type="button" className="btn btn-dark" onClick={() => void refresh()} disabled={refreshing}>
            <RefreshCw size={16} /> Retry
          </button>
        </div>
      )}

      <section className="card settings-card engine-registry-card">
        <div className="section-head-row">
          <div>
            <span className="eyebrow">
              <Cpu size={13} /> Engine registry
            </span>
            <h2 className="section-title">Seven independent AI engines</h2>
          </div>
          <span className="pill pill-dark">
            <span className={`mode-dot ${isMock ? 'mock' : ''}`} />
            {isMock ? '7 mock modules active' : 'Backend engines'}
          </span>
        </div>
        <p className="settings-lead">
          Each capability has a focused engine contract. Connect language, image, video, voice, or FFmpeg services
          independently, without changing the other engines. In preview mode, all seven modules run in the browser
          under <code>src/mock/engines</code>.
        </p>
        <div className="engine-grid">
          {ENGINE_META.map((engine) => {
            const stepIndex = STEP_LABELS.findIndex((item) => item.key === engine.step) + 1;
            return (
              <article className="engine-card" key={engine.id}>
                <div className="engine-card-head">
                  <span className="engine-num">{String(engine.order).padStart(2, '0')}</span>
                  <div className="engine-card-title">
                    <h3>{engine.name}</h3>
                    <span className="engine-step">
                      Step {String(stepIndex || engine.order + 1).padStart(2, '0')} · {engine.stepLabel}
                    </span>
                  </div>
                  <span className={`status-pill ${isMock ? 'is-ok' : 'is-plan'}`}>
                    {isMock && <Check size={13} />}
                    {isMock ? 'Mock · active' : 'Backend'}
                  </span>
                </div>
                <p className="engine-desc">{engine.description}</p>
                <div className="engine-io">
                  <span>
                    <em>In</em>
                    {engine.inputs.join(' · ')}
                  </span>
                  <span>
                    <em>Out</em>
                    {engine.outputs.join(' · ')}
                  </span>
                </div>
                <div className="engine-chips">
                  {engine.capabilities.map((capability) => (
                    <span className="tag" key={capability}>
                      {capability}
                    </span>
                  ))}
                </div>
              </article>
            );
          })}
        </div>
      </section>

      <div className="settings-grid">
        <section className="card settings-card">
          <div className="section-head-row">
            <div>
              <span className="eyebrow">
                <Sparkles size={13} /> Intelligence
              </span>
              <h2 className="section-title">Runtime mode</h2>
            </div>
            <span className={`pill ${mode === 'ai' ? 'pill-lime' : 'pill-dark'}`}>
              <span className={`mode-dot ${mode === 'ai' ? 'live' : isMock ? 'mock' : ''}`} />
              {mode === 'ai' ? 'Live AI' : isMock ? 'Mockup' : mode === 'demo' ? 'Local demo' : 'Loading'}
            </span>
          </div>
          <p className="settings-lead">
            {isMock
              ? 'The studio is running in preview mode. DNA reports, ideas, scripts, storyboard frames, renders and exports use sample models in this browser. No server, API key or media tools are required.'
              : mode === 'ai'
                ? `4Vision Technologies is calling ${llm?.model || 'your configured model'} for DNA reports, idea generation and scripts. Every AI response is validated and falls back to the local engine if anything fails.`
                : '4Vision Technologies is running its curated local intelligence engine. DNA reports, ideas and scripts are fully functional offline. Add an OpenAI-compatible key to enable live reasoning.'}
          </p>
          <div className="status-list">
            {isMock ? (
              <>
                <StatusRow
                  ok
                  icon={Layers}
                  title="Front-end dashboard"
                  detail={`React + Vite UI · API_MODE = ${API_MODE}`}
                />
                <StatusRow
                  ok
                  icon={Cpu}
                  title="Mock model layer"
                  detail="src/mock modules, sample projects, generated examples and simulated latency"
                />
                <StatusRow
                  ok
                  icon={Film}
                  title="Canvas frame renderer"
                  detail="Scene frames, covers and simulated playback painted in the browser"
                />
                <StatusRow
                  ok
                  icon={Workflow}
                  title="Timed render jobs"
                  detail="Drafts and exports progress over a few seconds and persist to localStorage"
                />
              </>
            ) : (
              <>
                <StatusRow
                  ok={Boolean(config)}
                  icon={Server}
                  title="Studio API"
                  detail={config ? 'Connected · /api/config responds on port 8787' : 'Not connected'}
                />
                <StatusRow
                  ok={Boolean(llm?.configured)}
                  icon={Cpu}
                  title="LLM connection"
                  detail={
                    llm?.configured
                      ? `Model ${llm.model} · ${llm.baseUrl}`
                      : 'Optional · set OPENAI_API_KEY in .env and restart the server'
                  }
                />
                <StatusRow
                  ok={mode === 'ai'}
                  icon={Sparkles}
                  title="Live reasoning"
                  detail={
                    mode === 'ai'
                      ? 'DNA, ideas and script generation use the configured LLM'
                      : 'Local curated engine in use. No external requests are made.'
                  }
                />
                <StatusRow
                  ok={Boolean(media?.ffmpeg && media?.ffprobe)}
                  icon={Film}
                  title="FFmpeg tools"
                  detail={media?.ffmpeg && media?.ffprobe ? 'FFmpeg and FFprobe are ready' : 'Install ffmpeg and ffprobe on the server'}
                />
                <StatusRow
                  ok={Boolean(media?.aiVideo)}
                  icon={Clapperboard}
                  title={media?.videoProvider === 'meta' ? 'Muse Video 2.0' : 'Kling 4.0 Flash'}
                  detail={media?.aiVideo ? 'Configured · final renders use generated video clips' : `Not configured · set ${media?.videoProvider === 'meta' ? 'META_MODEL_API_KEY' : 'KLING_API_KEY'} on the server`}
                />
                <StatusRow
                  ok={Boolean(media?.elevenLabs)}
                  icon={AudioLines}
                  title="ElevenLabs speech"
                  detail={
                    !media?.elevenLabs
                      ? 'Not configured · set the server-side API key and a voice ID'
                      : media.voiceMap
                        ? 'Configured · Studio voice options map to distinct ElevenLabs voice IDs'
                        : 'Configured · all Studio voice options use the single ELEVENLABS_VOICE_ID'
                  }
                />
                <StatusRow
                  ok={Boolean(media?.lipsync)}
                  icon={Workflow}
                  title="Character lip-sync"
                  detail={media?.lipsync ? 'Enabled · dialogue video and audio are sent to ElevenLabs' : 'Optional · enable on the server for spoken character dialogue'}
                />
              </>
            )}
          </div>
        </section>

        <section className="card settings-card">
          <div className="section-head-row">
            <div>
              <span className="eyebrow">
                <Terminal size={13} /> API boundary
              </span>
              <h2 className="section-title">Swapping in the backend</h2>
            </div>
          </div>
          <p className="settings-lead">
            The UI only talks to one place: <code>src/api.ts</code>. In mockup mode every call routes to the in-browser
            model. Flip the flag to send the exact same calls to the HTTP backend.
          </p>
          <div className="settings-detail-row">
            <span className="mini-note">Current mode</span>
            <code>{API_MODE}</code>
            <span className="mini-note">Backend contract</span>
            <code>/api/config · /api/projects · /api/projects/:id/* · /api/jobs/:id</code>
          </div>
          <div className="settings-steps settings-steps-stack">
            <div className="settings-step">
              <span className="settings-step-num">1</span>
              <div>
                <strong>Keep the UI as-is</strong>
                <p>Components call <code>api</code>, <code>frameUrl</code> and <code>coverUrl</code> from the API module.</p>
              </div>
            </div>
            <div className="settings-step">
              <span className="settings-step-num">2</span>
              <div>
                <strong>Point at the live API</strong>
                <p>Set <code>VITE_API_MODE=live</code> to route requests to the HTTP <code>/api/*</code> service.</p>
              </div>
            </div>
            <div className="settings-step">
              <span className="settings-step-num">3</span>
              <div>
                <strong>Replace mock media</strong>
                <p>Backend returns real MP4s, frames and downloads instead of <code>mock://</code> previews.</p>
              </div>
            </div>
          </div>
          <pre className="env-block">
            <code>{ENV_TEMPLATE}</code>
          </pre>
          <div>
            <button type="button" className="btn btn-dark btn-sm" onClick={() => void copyTemplate()}>
              {copied ? <Check size={15} /> : <Copy size={15} />} {copied ? 'Copied' : 'Copy .env template'}
            </button>
          </div>
        </section>

        <section className="card settings-card settings-stack-card">
          <div className="section-head-row">
            <div>
              <span className="eyebrow">
                <Layers size={13} /> Roadmap
              </span>
              <h2 className="section-title">Recommended production stack</h2>
            </div>
            <span className="pill pill-dark">Next day · connect backend</span>
          </div>
          <p className="settings-lead">
            The mockup is shaped around this target architecture. Each piece maps to a slice of the mock layer, so
            swapping them in is incremental rather than a rewrite.
          </p>
          <div className="stack-grid">
            {STACK.map((item) => (
              <div className="status-row" key={item.component}>
                <span className={`status-icon ${item.status === 'today' ? 'is-ok' : 'is-plan'}`}>
                  <item.icon size={17} />
                </span>
                <div className="status-row-copy">
                  <strong>{item.component}</strong>
                  <span>
                    {item.tech} · {item.detail}
                  </span>
                </div>
                <span className={`status-pill ${item.status === 'today' ? 'is-ok' : 'is-plan'}`}>
                  {STACK_LABEL[item.status]}
                </span>
              </div>
            ))}
          </div>
        </section>

        <section className="card settings-card">
          <div className="section-head-row">
            <div>
              <span className="eyebrow">
                <ShieldCheck size={13} /> Privacy
              </span>
              <h2 className="section-title">Where mock data lives</h2>
            </div>
          </div>
          <ul className="check-list">
            <li>
              Projects are stored in this browser under <code>localStorage</code>
            </li>
            <li>Uploaded character images are downscaled in-browser and never leave this machine</li>
            <li>No network requests are made in preview mode. Nothing is sent to an AI provider.</li>
            <li>Refreshing keeps your work; <strong>Reset mock data</strong> restores the seeded demo projects</li>
            <li>
              Drafts and exports are simulated previews. No MP4 is encoded in preview mode, and download buttons explain what is
              simulated.
            </li>
          </ul>
          <div className="settings-callout">
            <ShieldCheck size={15} />
            <p>
              Clearing site data for this origin also clears the mock workspace. The seeded projects are always
              recreated on the next visit.
            </p>
          </div>
        </section>
      </div>

      <div className="settings-foot card">
        <span className="eyebrow">4Vision Technologies · Studio</span>
        <p>
          Reference URL → Content DNA → Trend Discovery → AI Character → Script &amp; Storyboard → Scene Generation →
          Auto Video Edit → Multi-Platform Export. Each step uses its own core engine.
          {isMock ? ' This preview uses sample data.' : ' The live server API is connected.'}
        </p>
      </div>
    </div>
  );
}
