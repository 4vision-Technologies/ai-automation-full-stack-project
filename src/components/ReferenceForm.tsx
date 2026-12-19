import { useEffect, useRef, useState } from 'react';
import {
  ArrowRight,
  Check,
  CircleAlert,
  Facebook,
  Instagram,
  Link2,
  LoaderCircle,
  Music2,
  Radar,
  Sparkles,
  Youtube,
} from 'lucide-react';
import { api, sleep } from '../api';
import { useApp } from '../context';
import type { Project, Sample } from '../types';

const ANALYSIS_STEPS = [
  'Reading the profile and recent posts',
  'Extracting hooks and opening patterns',
  'Mapping storytelling structure and pacing',
  'Scoring the drivers behind virality',
  'Writing your Content DNA report',
];

function detectPlatform(url: string) {
  const v = url.toLowerCase();
  if (v.includes('youtube.com') || v.includes('youtu.be')) return 'youtube';
  if (v.includes('tiktok.com')) return 'tiktok';
  if (v.includes('instagram.com')) return 'instagram';
  if (v.includes('facebook.com') || v.includes('fb.watch')) return 'facebook';
  return 'other';
}

const PLATFORM_TABS = [
  { id: 'youtube', label: 'YouTube', icon: Youtube },
  { id: 'tiktok', label: 'TikTok', icon: Music2 },
  { id: 'instagram', label: 'Instagram', icon: Instagram },
  { id: 'facebook', label: 'Facebook', icon: Facebook },
];

interface Props {
  mode: 'new' | 'existing';
  existing?: Project;
  initialUrl?: string;
  autoRun?: boolean;
  onAnalyzed: (project: Project) => void;
}

export default function ReferenceForm({ mode, existing, initialUrl = '', autoRun = false, onAnalyzed }: Props) {
  const { config, toast } = useApp();
  const [url, setUrl] = useState(initialUrl || existing?.reference?.url || '');
  const [analyzing, setAnalyzing] = useState(false);
  const [phase, setPhase] = useState(0);
  const [finishedApi, setFinishedApi] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const timerRef = useRef<number | null>(null);
  const autoRan = useRef(false);

  useEffect(() => {
    if (initialUrl) setUrl(initialUrl);
  }, [initialUrl]);

  useEffect(() => {
    if (autoRun && initialUrl && !autoRan.current) {
      autoRan.current = true;
      runAnalysis(initialUrl);
    }
    // Run only once when arriving from a quick-start link.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [autoRun, initialUrl]);

  useEffect(
    () => () => {
      if (timerRef.current) window.clearInterval(timerRef.current);
    },
    []
  );

  const platform = detectPlatform(url);
  const samples: Sample[] = config?.samples || [];
  const hasDownstream = Boolean(existing?.dna);

  async function runAnalysis(rawUrl: string) {
    const value = rawUrl.trim();
    if (!value) {
      setError('Paste a channel or video link to get started.');
      return;
    }
    if (!/^https?:\/\//i.test(value) && !/^[\w.-]+\.[a-z]{2,}\//i.test(value)) {
      setError('That does not look like a valid link. Try a full YouTube, TikTok, Instagram or Facebook URL.');
      return;
    }
    setError(null);
    setAnalyzing(true);
    setPhase(0);
    setFinishedApi(false);
    const started = Date.now();
    if (timerRef.current) window.clearInterval(timerRef.current);
    timerRef.current = window.setInterval(() => {
      setPhase((current) => Math.min(ANALYSIS_STEPS.length - 1, current + 1));
    }, 560);

    try {
      let target: Project;
      if (mode === 'new') {
        const created = await api.createProject(value);
        target = created.project;
      } else {
        if (!existing) throw new Error('Project not found');
        target = existing;
      }
      const { project } = await api.analyzeProject(target.id, value);
      setFinishedApi(true);
      setPhase(ANALYSIS_STEPS.length - 1);
      const remaining = 2900 - (Date.now() - started);
      if (remaining > 0) await sleep(remaining);
      if (timerRef.current) window.clearInterval(timerRef.current);
      toast('Content DNA report is ready.');
      onAnalyzed(project);
    } catch (err) {
      if (timerRef.current) window.clearInterval(timerRef.current);
      const message = err instanceof Error ? err.message : 'Analysis failed. Please try again.';
      setError(message);
      setAnalyzing(false);
    }
  }

  if (analyzing) {
    const progress = finishedApi ? 100 : Math.min(92, 10 + phase * 21);
    return (
      <div className="analyzing-panel card">
        <div className="radar" aria-hidden="true">
          <div className="radar-ring ring-1" />
          <div className="radar-ring ring-2" />
          <div className="radar-ring ring-3" />
          <div className="radar-sweep" />
          <div className="radar-core">
            <Radar size={30} />
          </div>
          <span className="radar-dot dot-1" />
          <span className="radar-dot dot-2" />
          <span className="radar-dot dot-3" />
        </div>
        <div className="analyzing-copy">
          <div className="eyebrow">
            <Sparkles size={14} /> Reading the signal
          </div>
          <h2 className="display analyzing-title">Deconstructing the content DNA…</h2>
          <p className="muted analyzing-url">{url}</p>
          <div className="progress-track">
            <div className="progress-fill" style={{ width: `${progress}%` }} />
          </div>
          <ul className="analysis-steps">
            {ANALYSIS_STEPS.map((label, index) => {
              const done = index < phase || finishedApi;
              const active = index === phase && !finishedApi;
              return (
                <li key={label} className={`${done ? 'done' : ''} ${active ? 'active' : ''}`}>
                  <span className="step-bullet">
                    {done ? <Check size={13} strokeWidth={3} /> : active ? <LoaderCircle size={14} className="spin" /> : null}
                  </span>
                  {label}
                </li>
              );
            })}
          </ul>
        </div>
      </div>
    );
  }

  return (
    <div className="reference-form-wrap">
      <div className="reference-input-card card">
        <div className="field-label-row">
          <label htmlFor="reference-url" className="field-label">
            Public channel or video URL
          </label>
          <span className="mini-note">Public content only · No login required</span>
        </div>
        <div className="url-row">
          <div className="url-input-wrap">
            <Link2 size={19} className="url-icon" />
            <input
              id="reference-url"
              className="input url-input"
              type="url"
              inputMode="url"
              autoComplete="off"
              placeholder="Paste a YouTube, TikTok, Instagram or Facebook link…"
              value={url}
              onChange={(event) => setUrl(event.target.value)}
              onKeyDown={(event) => {
                if (event.key === 'Enter') runAnalysis(url);
              }}
            />
          </div>
          <button type="button" className="btn btn-lime btn-lg analyze-btn" onClick={() => runAnalysis(url)}>
            Analyze content DNA
            <ArrowRight size={18} />
          </button>
        </div>

        <div className="platform-row">
          <span className="platform-row-label">Works with</span>
          <div className="platform-chips">
            {PLATFORM_TABS.map((tab) => (
              <span key={tab.id} className={`platform-chip ${platform === tab.id ? 'active' : ''}`}>
                <tab.icon size={14} />
                {tab.label}
              </span>
            ))}
          </div>
          {hasDownstream && (
            <span className="reauth-note">
              <CircleAlert size={14} /> Re-analyzing resets ideas, script, scenes and exports.
            </span>
          )}
        </div>

        {error && (
          <div className="inline-error" role="alert">
            <CircleAlert size={16} />
            {error}
          </div>
        )}
      </div>

      {mode === 'new' && (
        <div className="sample-section">
          <div className="section-heading-row">
            <div>
              <div className="eyebrow">No link handy?</div>
              <h3 className="section-title">Start with a reference we know well</h3>
            </div>
            <span className="mini-note">One click runs the full analysis</span>
          </div>
          <div className="sample-grid">
            {samples.map((sample) => {
              const Icon =
                sample.platform === 'youtube'
                  ? Youtube
                  : sample.platform === 'tiktok'
                    ? Music2
                    : sample.platform === 'instagram'
                      ? Instagram
                      : Facebook;
              return (
                <button
                  key={sample.id}
                  type="button"
                  className="sample-card"
                  onClick={() => {
                    setUrl(sample.url);
                    runAnalysis(sample.url);
                  }}
                >
                  <span className="sample-icon">
                    <Icon size={19} />
                  </span>
                  <span className="sample-copy">
                    <strong>{sample.label}</strong>
                    <span>{sample.meta}</span>
                  </span>
                  <ArrowRight size={16} className="sample-arrow" />
                </button>
              );
            })}
          </div>
        </div>
      )}
    </div>
  );
}
