import { useEffect, useMemo, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import {
  AlertCircle,
  Check,
  Clock3,
  Download,
  Eye,
  Film,
  Monitor,
  Play,
  RefreshCw,
  ShieldCheck,
  Smartphone,
  Sparkles,
  Square,
  X,
} from 'lucide-react';
import { api, formatBytes, formatTime, frameUrl, pollJob } from '../../api';
import MockPlayer from '../../components/MockPlayer';
import { useApp } from '../../context';
import type { ExportPreset, ExportRecord } from '../../types';
import type { StepProps } from './types';

const ASPECTS: { value: string; label: string; hint: string }[] = [
  { value: '9:16', label: '9:16', hint: 'Vertical' },
  { value: '16:9', label: '16:9', hint: 'Landscape' },
  { value: '1:1', label: '1:1', hint: 'Square' },
];
const RESOLUTIONS: { value: string; label: string; hint: string }[] = [
  { value: '720p', label: '720p', hint: 'Fast' },
  { value: '1080p', label: '1080p', hint: 'Recommended' },
  { value: '4K', label: '4K', hint: 'Slowest' },
];

const PRESET_STYLE: Record<string, { short: string; color: string }> = {
  youtube: { short: 'YT', color: '#FF4444' },
  shorts: { short: 'SH', color: '#FF4444' },
  reels: { short: 'IG', color: '#E1306C' },
  facebook: { short: 'FB', color: '#1877F2' },
  tiktok: { short: 'TT', color: '#25F4EE' },
  square: { short: 'SQ', color: '#D8FF5F' },
};

function dimsFor(aspect: string, resolution: string) {
  const base =
    aspect === '16:9' ? { w: 1920, h: 1080 } : aspect === '1:1' ? { w: 1080, h: 1080 } : { w: 1080, h: 1920 };
  const factor = resolution === '4K' ? 2 : resolution === '720p' ? 2 / 3 : 1;
  const even = (value: number) => Math.round((value * factor) / 2) * 2;
  return { width: even(base.w), height: even(base.h) };
}

function previewDims(aspect: string) {
  if (aspect === '16:9') return { w: 960, h: 540 };
  if (aspect === '1:1') return { w: 640, h: 640 };
  return { w: 540, h: 960 };
}

function AspectIcon({ aspect, size = 15 }: { aspect: string; size?: number }) {
  if (aspect === '16:9') return <Monitor size={size} />;
  if (aspect === '1:1') return <Square size={size} />;
  return <Smartphone size={size} />;
}

export default function ExportStep({ project, config, onProject, goTo }: StepProps) {
  const { toast } = useApp();
  const presets = config.exportPresets;
  const scenes = project.script?.scenes || [];
  const latest = project.exports?.[project.exports.length - 1];

  const initialPreset: ExportPreset =
    presets.find((item) => item.id === latest?.presetId) || presets.find((item) => item.id === 'shorts') || presets[0];

  const [presetId, setPresetId] = useState(initialPreset?.id || 'shorts');
  const [aspect, setAspect] = useState(initialPreset?.aspect || '9:16');
  const [resolution, setResolution] = useState(initialPreset?.resolution || '1080p');
  const [safeZones, setSafeZones] = useState(true);
  const [activeExportId, setActiveExportId] = useState<string | null>(null);
  const [progress, setProgress] = useState(0);
  const [message, setMessage] = useState('');
  const [error, setError] = useState('');
  const [previewExport, setPreviewExport] = useState<ExportRecord | null>(null);
  const cancelledRef = useRef(false);

  const preset = presets.find((item) => item.id === presetId) || initialPreset;
  const dims = dimsFor(aspect, resolution);
  const pDims = previewDims(aspect);
  const exporting = activeExportId !== null;
  const exportsList = useMemo(
    () => [...(project.exports || [])].sort((a, b) => (a.createdAt < b.createdAt ? 1 : -1)),
    [project.exports]
  );
  const readyCount = exportsList.filter((item) => item.status === 'ready').length;
  const hasStaleRendering = exportsList.some((item) => item.status === 'rendering' && item.id !== activeExportId);

  useEffect(() => {
    return () => {
      cancelledRef.current = true;
    };
  }, []);

  useEffect(() => {
    if (!hasStaleRendering) return;
    const timer = window.setInterval(() => {
      void api
        .getProject(project.id)
        .then(({ project: fresh }) => onProject(fresh))
        .catch(() => undefined);
    }, 3000);
    return () => window.clearInterval(timer);
  }, [hasStaleRendering, project.id, onProject]);

  const selectPreset = (item: ExportPreset) => {
    if (exporting) return;
    setPresetId(item.id);
    setAspect(item.aspect);
    setResolution(item.resolution);
    setError('');
  };

  const posterSrc = useMemo(() => {
    if (!scenes[0]) return '';
    return frameUrl(project, scenes[0], {
      aspect,
      w: pDims.w,
      h: pDims.h,
      grade: project.edit?.settings?.colorGrade,
    });
  }, [project, scenes, aspect, pDims.w, pDims.h]);

  const runExport = async () => {
    if (exporting || !preset) return;
    setError('');
    setProgress(0);
    setMessage('Queueing export');
    cancelledRef.current = false;
    let exportId: string | null = null;
    try {
      const created = await api.createExport(project.id, { presetId: preset.id, aspect, resolution });
      exportId = created.exportId;
      setActiveExportId(created.exportId);
      await pollJob(
        created.job.id,
        (job) => {
          setProgress(job.progress);
          setMessage(job.message);
        },
        () => cancelledRef.current
      );
      const { project: fresh } = await api.getProject(project.id);
      cancelledRef.current = false;
      onProject(fresh);
      toast(`${preset.platform} export ready — preview or download below.`, 'success');
    } catch (err) {
      const msg = err instanceof Error ? err.message : 'Export failed';
      if (msg !== 'cancelled') {
        setError(msg);
        toast(msg, 'error');
        try {
          const { project: fresh } = await api.getProject(project.id);
          onProject(fresh);
        } catch {
          /* keep current project view */
        }
      }
    } finally {
      setActiveExportId((current) => (current === exportId ? null : current));
    }
  };

  if (!scenes.length) {
    return (
      <div className="step-wrap export-step">
        <div className="step-head">
          <div className="eyebrow">
            <Film size={14} /> Step 08 · Multi-platform export
          </div>
          <h1 className="display step-title">
            Nothing to <em>export yet.</em>
          </h1>
          <p className="step-sub">Generate a storyboard and draft first, then come back to publish-ready renders.</p>
        </div>
        <div className="card error-panel">
          <AlertCircle size={22} />
          <div>
            <strong>Storyboard missing</strong>
            <p>Exports are rendered from your approved storyboard and edited draft.</p>
          </div>
          <button type="button" className="btn btn-lime" onClick={() => goTo('script')}>
            Go to script
          </button>
        </div>
      </div>
    );
  }

  return (
    <div className="step-wrap export-step">
      <div className="step-head split-head">
        <div>
          <div className="eyebrow">
            <Film size={14} /> Step 08 · Multi-platform export
          </div>
          <h1 className="display step-title">
            Ready for <em>every feed.</em>
          </h1>
          <p className="step-sub">
            Render platform-optimized versions from the same edit — choose where it&rsquo;s going, confirm the frame
            and resolution, then export.
          </p>
        </div>
        <div className="script-meta-row">
          <span className="pill pill-lime">
            <Check size={12} /> {readyCount} ready
          </span>
          <span className="pill pill-dark">
            <Clock3 size={12} /> {formatTime(project.edit?.duration || 0)} runtime
          </span>
        </div>
      </div>

      <div className="export-layout">
        <div className="export-preview-col">
          <section className="card export-preview-card">
            <div className="section-head-row">
              <div>
                <span className="eyebrow">
                  <Eye size={13} /> Safe-zone preview
                </span>
                <h2 className="section-title">How it will sit in the feed</h2>
              </div>
              <button
                type="button"
                className={`chip-btn ${safeZones ? 'is-active' : ''}`}
                onClick={() => setSafeZones((value) => !value)}
              >
                <ShieldCheck size={13} /> Safe zones {safeZones ? 'on' : 'off'}
              </button>
            </div>

            <div className={`export-frame-wrap aspect-${aspect.replace(':', '-')}`}>
              <div className="export-frame">
                <img key={aspect} src={posterSrc} alt={`${aspect} frame preview`} />
                {safeZones && (
                  <div className="safe-overlay">
                    {aspect === '9:16' && (
                      <>
                        <div className="safe-zone safe-top">
                          <span>Top UI</span>
                        </div>
                        <div className="safe-zone safe-right">
                          <span>Actions</span>
                        </div>
                        <div className="safe-zone safe-bottom">
                          <span>Caption &amp; UI safe zone</span>
                        </div>
                      </>
                    )}
                    {aspect === '16:9' && (
                      <div className="safe-zone safe-bottom-wide">
                        <span>Progress bar &amp; controls</span>
                      </div>
                    )}
                    {aspect === '1:1' && (
                      <div className="safe-zone safe-bottom-square">
                        <span>Feed UI safe zone</span>
                      </div>
                    )}
                  </div>
                )}
                <span className="export-frame-tag">
                  <AspectIcon aspect={aspect} size={13} /> {aspect} · {dims.width}×{dims.height}
                </span>
              </div>
            </div>

            <div className="export-preview-meta">
              <div>
                <span className="mini-note">Headlines &amp; captions</span>
                <strong>Positioned inside the safe area</strong>
              </div>
              <div>
                <span className="mini-note">Source edit</span>
                <strong>
                  {project.edit?.settings?.pacing || 'balanced'} pacing · {project.edit?.settings?.colorGrade || 'warm'} grade
                </strong>
              </div>
              <div>
                <span className="mini-note">Audio</span>
                <strong>{project.edit?.settings?.voiceId || project.character?.voiceId || 'Studio'} voiceover + score</strong>
              </div>
            </div>
            <p className="export-note">
              <Sparkles size={14} /> Exports reuse the voice, pacing, captions and color grade from your latest draft.{' '}
              <button type="button" className="text-link" onClick={() => goTo('edit')}>
                Adjust in Auto-edit
              </button>
            </p>
          </section>

          <section className="card export-history-card">
            <div className="section-head-row">
              <div>
                <span className="eyebrow">
                  <Download size={13} /> Export library
                </span>
                <h2 className="section-title">Rendered files</h2>
              </div>
              <button
                type="button"
                className="btn btn-ghost btn-xs"
                onClick={() => {
                  void api
                    .getProject(project.id)
                    .then(({ project: fresh }) => onProject(fresh))
                    .catch(() => undefined);
                }}
              >
                <RefreshCw size={13} /> Refresh
              </button>
            </div>

            {exportsList.length === 0 ? (
              <div className="export-empty">
                <span className="editor-empty-icon">
                  <Film size={22} />
                </span>
                <div>
                  <strong>No exports yet</strong>
                  <p>Pick a destination on the right and render your first platform-ready file.</p>
                </div>
              </div>
            ) : (
              <div className="export-list">
                {exportsList.map((item) => {
                  const style = PRESET_STYLE[item.presetId] || { short: 'EX', color: '#D8FF5F' };
                  const isActive = item.id === activeExportId;
                  const recordDims = item.width && item.height ? `${item.width}×${item.height}` : '';
                  return (
                    <article className="export-row" key={item.id}>
                      <span className="export-logo" style={{ background: `${style.color}22`, color: style.color }}>
                        {style.short}
                      </span>
                      <div className="export-row-main">
                        <div className="export-row-title">
                          <strong>{item.label || item.platform}</strong>
                          <span className="tag tag-quiet">{item.format}</span>
                          {item.status === 'ready' && (
                            <span className="pill pill-lime">
                              <Check size={11} /> Ready
                            </span>
                          )}
                          {item.status === 'rendering' && (
                            <span className="pill pill-dark">
                              <span className="spinner spinner-xs" /> Rendering
                            </span>
                          )}
                          {item.status === 'error' && <span className="pill pill-danger">Failed</span>}
                        </div>
                        <div className="export-row-meta">
                          <span>
                            <AspectIcon aspect={item.aspect} size={12} /> {item.aspect}
                          </span>
                          <span>{item.resolution}</span>
                          {recordDims && <span>{recordDims}</span>}
                          {item.status === 'ready' && <span>{formatBytes(item.size)}</span>}
                          {item.status === 'ready' && item.duration > 0 && <span>{formatTime(item.duration)}</span>}
                          <span>
                            {new Date(item.completedAt || item.createdAt).toLocaleString([], {
                              month: 'short',
                              day: 'numeric',
                              hour: '2-digit',
                              minute: '2-digit',
                            })}
                          </span>
                        </div>
                        {isActive && (
                          <div className="export-row-progress">
                            <div className="build-progress">
                              <span style={{ width: `${progress}%` }} />
                            </div>
                            <span>
                              {progress}% · {message}
                            </span>
                          </div>
                        )}
                        {item.status === 'error' && item.error && <p className="export-row-error">{item.error}</p>}
                      </div>
                      <div className="export-row-actions">
                        {item.status === 'ready' && item.url ? (
                          <>
                            <button
                              type="button"
                              className="btn btn-dark btn-sm"
                              onClick={() => setPreviewExport(item)}
                            >
                              <Play size={14} /> Preview
                            </button>
                            {item.url.startsWith('mock:') ? (
                              <button
                                type="button"
                                className="btn btn-lime btn-sm"
                                onClick={() =>
                                  toast(
                                    'Mock export — the real MP4 download lands once the render backend is connected.',
                                    'info'
                                  )
                                }
                              >
                                <Download size={14} /> Download
                              </button>
                            ) : (
                              <a
                                className="btn btn-lime btn-sm"
                                href={item.url}
                                download={item.fileName || undefined}
                                target="_blank"
                                rel="noreferrer"
                              >
                                <Download size={14} /> Download
                              </a>
                            )}
                          </>
                        ) : (
                          <span className="export-row-wait">
                            {item.status === 'rendering' ? 'Working…' : 'Unavailable'}
                          </span>
                        )}
                      </div>
                    </article>
                  );
                })}
              </div>
            )}
          </section>
        </div>

        <aside className="export-controls-col">
          <section className="card export-config-card">
            <div className="section-head-row">
              <div>
                <span className="eyebrow">Destination</span>
                <h2 className="section-title">Platform preset</h2>
              </div>
            </div>
            <div className="export-preset-grid">
              {presets.map((item) => {
                const style = PRESET_STYLE[item.id] || { short: 'EX', color: '#D8FF5F' };
                const active = item.id === presetId;
                return (
                  <button
                    type="button"
                    key={item.id}
                    className={`export-preset ${active ? 'is-active' : ''}`}
                    onClick={() => selectPreset(item)}
                    disabled={exporting}
                  >
                    <span className="export-logo" style={{ background: `${style.color}22`, color: style.color }}>
                      {style.short}
                    </span>
                    <span className="export-preset-copy">
                      <strong>{item.platform}</strong>
                      <small>
                        {item.format} · {item.aspect} · {item.resolution}
                      </small>
                    </span>
                    {active && (
                      <span className="export-preset-check">
                        <Check size={13} />
                      </span>
                    )}
                  </button>
                );
              })}
            </div>

            <div className="export-option-group">
              <span className="field-label">Aspect ratio</span>
              <div className="segmented">
                {ASPECTS.map((item) => (
                  <button
                    type="button"
                    key={item.value}
                    className={`segmented-btn ${aspect === item.value ? 'is-active' : ''}`}
                    onClick={() => setAspect(item.value)}
                    disabled={exporting}
                  >
                    <span>
                      <AspectIcon aspect={item.value} size={13} /> {item.label}
                    </span>
                    <small>{item.hint}</small>
                  </button>
                ))}
              </div>
            </div>

            <div className="export-option-group">
              <span className="field-label">Resolution</span>
              <div className="segmented">
                {RESOLUTIONS.map((item) => (
                  <button
                    type="button"
                    key={item.value}
                    className={`segmented-btn ${resolution === item.value ? 'is-active' : ''}`}
                    onClick={() => setResolution(item.value)}
                    disabled={exporting}
                  >
                    <span>{item.label}</span>
                    <small>{item.hint}</small>
                  </button>
                ))}
              </div>
            </div>

            <div className="export-summary">
              <div>
                <span className="mini-note">Output</span>
                <strong>
                  {dims.width} × {dims.height}
                </strong>
              </div>
              <div>
                <span className="mini-note">Format</span>
                <strong>{aspect === '9:16' ? 'Vertical' : aspect === '16:9' ? 'Landscape' : 'Square'} MP4</strong>
              </div>
              <div>
                <span className="mini-note">Est. size</span>
                <strong>
                  {resolution === '4K' ? 'Large · 4K' : resolution === '720p' ? 'Compact' : 'Standard'}
                </strong>
              </div>
            </div>

            <p className="export-preset-note">{preset?.note}</p>
            {resolution === '4K' && (
              <p className="export-preset-note warn">
                <AlertCircle size={13} /> 4K renders take noticeably longer — consider exporting 1080p first.
              </p>
            )}

            {exporting ? (
              <div className="export-progress-panel">
                <div className="export-progress-head">
                  <span>
                    <span className="spinner spinner-sm" /> Rendering {preset?.platform} export
                  </span>
                  <strong className="display">{progress}%</strong>
                </div>
                <div className="build-progress">
                  <span style={{ width: `${progress}%` }} />
                </div>
                <p className="render-message">{message || 'Preparing timeline'}</p>
                <p className="field-hint centered">
                  Rendering {dims.width}×{dims.height} · voiceover, captions, transitions and audio mix included. You can
                  keep this tab open — the file lands in the export library automatically.
                </p>
              </div>
            ) : (
              <button type="button" className="btn btn-lime btn-lg btn-block" onClick={() => void runExport()}>
                <Download size={18} /> Export {preset?.platform} · {resolution}
              </button>
            )}

            {error && (
              <div className="inline-error">
                <AlertCircle size={15} /> {error}
              </div>
            )}
            <p className="field-hint centered">
              Every export is rendered locally from your draft settings and saved to this project.
            </p>
          </section>
        </aside>
      </div>

      {previewExport?.url &&
        createPortal(
        <div className="export-modal" role="dialog" aria-modal="true" aria-label={`${previewExport.platform} preview`}>
          <div className="export-modal-card">
            <div className="export-modal-head">
              <div>
                <span className="eyebrow">
                  <AspectIcon aspect={previewExport.aspect} size={13} /> {previewExport.platform} · {previewExport.aspect} ·{' '}
                  {previewExport.resolution}
                </span>
                <strong>
                  {previewExport.width}×{previewExport.height} · {formatBytes(previewExport.size)}
                </strong>
              </div>
              <button type="button" className="icon-btn" onClick={() => setPreviewExport(null)} aria-label="Close preview">
                <X size={18} />
              </button>
            </div>
            <div className={`export-modal-video aspect-${previewExport.aspect.replace(':', '-')}`}>
              {previewExport.url.startsWith('mock:') ? (
                <MockPlayer
                  key={previewExport.url}
                  project={project}
                  aspect={previewExport.aspect}
                  settings={project.edit?.settings}
                  autoPlay
                />
              ) : (
                <video src={previewExport.url} controls autoPlay playsInline />
              )}
            </div>
            <div className="export-modal-foot">
              <span className="mini-note">
                {previewExport.url.startsWith('mock:')
                  ? 'Simulated preview — frames and captions painted in the browser. Real MP4 encoding ships with the backend.'
                  : 'Encoded with H.264 video + AAC audio, fast-start enabled.'}
              </span>
              <div className="export-modal-actions">
                <button type="button" className="btn btn-ghost btn-sm" onClick={() => setPreviewExport(null)}>
                  Close
                </button>
                {previewExport.url.startsWith('mock:') ? (
                  <button
                    type="button"
                    className="btn btn-lime btn-sm"
                    onClick={() =>
                      toast('Mock export — the real MP4 download lands once the render backend is connected.', 'info')
                    }
                  >
                    <Download size={15} /> Download MP4
                  </button>
                ) : (
                  <a
                    className="btn btn-lime btn-sm"
                    href={previewExport.url}
                    download={previewExport.fileName || undefined}
                    target="_blank"
                    rel="noreferrer"
                  >
                    <Download size={15} /> Download MP4
                  </a>
                )}
              </div>
            </div>
          </div>
        </div>,
        document.body
      )}
    </div>
  );
}
