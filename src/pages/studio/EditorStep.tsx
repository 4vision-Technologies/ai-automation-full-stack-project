import { useEffect, useMemo, useRef, useState } from 'react';
import {
  AlertCircle,
  ArrowDown,
  ArrowRight,
  ArrowUp,
  Captions,
  Check,
  Clock3,
  Clapperboard,
  Download,
  Film,
  Layers,
  Mic,
  Music,
  Palette,
  Play,
  RefreshCw,
  RotateCcw,
  Sparkles,
  Type,
  Upload,
  Wand2,
  X,
} from 'lucide-react';
import { api, formatBytes, formatTime, frameUrl, IS_MOCK, mergeFlowClips, pollJob } from '../../api';
import MockPlayer from '../../components/MockPlayer';
import { useApp } from '../../context';
import type { EditSettings } from '../../types';
import type { StepProps } from './types';

const MUSIC_OPTIONS: { value: EditSettings['music']; label: string }[] = [
  { value: 'cinematic', label: 'Cinematic score' },
  { value: 'lofi', label: 'Lo-fi pulse' },
  { value: 'uplift', label: 'Uplifting build' },
  { value: 'ambient', label: 'Ambient bed' },
  { value: 'none', label: 'No music' },
];

const GRADES: { value: EditSettings['colorGrade']; label: string; swatch: string }[] = [
  { value: 'warm', label: 'Warm', swatch: '#FF9A5A' },
  { value: 'teal', label: 'Teal', swatch: '#3BB8B0' },
  { value: 'noir', label: 'Noir', swatch: '#9AA0A6' },
  { value: 'vivid', label: 'Vivid', swatch: '#D8FF5F' },
  { value: 'none', label: 'Neutral', swatch: '#4A4E55' },
];

const AUTO_STEPS = [
  { icon: Layers, title: 'Sequence & transitions', copy: 'Every scene arranged per storyboard with soft cuts, whip pans, flash cuts, match cuts, fades and zoom punches.' },
  { icon: Play, title: 'AI video & camera', copy: 'Kling generates a real moving clip for each scene from the selected character reference and action prompt.' },
  { icon: Mic, title: 'Voiceover & sync', copy: 'ElevenLabs creates per-scene speech; dialogue scenes require the optional lip-sync service.' },
  { icon: Music, title: 'Score & mix', copy: 'A procedurally composed music bed tailored to the mood, ducked under narration and limited to broadcast-safe peaks.' },
  { icon: Type, title: 'Captions & typography', copy: 'Burned-in headlines and captions with safe-zone placement plus a consistent brand kit.' },
  { icon: Palette, title: 'Color & polish', copy: 'Per-scene grades, gentle brightness and contrast balance, and H.264/AAC encoding with fast start.' },
];

function Segmented<T extends string>({
  options,
  value,
  onChange,
  disabled,
}: {
  options: { value: T; label: string; hint?: string }[];
  value: T;
  onChange: (value: T) => void;
  disabled?: boolean;
}) {
  return (
    <div className="segmented">
      {options.map((option) => (
        <button
          type="button"
          key={option.value}
          className={`segmented-btn ${value === option.value ? 'is-active' : ''}`}
          onClick={() => onChange(option.value)}
          disabled={disabled}
        >
          <span>{option.label}</span>
          {option.hint && <small>{option.hint}</small>}
        </button>
      ))}
    </div>
  );
}

export default function EditorStep({ project, config, onProject, goTo }: StepProps) {
  const { toast } = useApp();
  const defaultVoice = config.voices[1]?.id || config.voices[0]?.id || 'Daniel';
  const fallbackSettings = useMemo<EditSettings>(
    () => ({
      voiceId: project.character?.voiceId && config.voices.some((v) => v.id === project.character?.voiceId)
        ? project.character.voiceId
        : defaultVoice,
      music: 'cinematic',
      musicVolume: 0.34,
      captions: true,
      captionStyle: 'bold',
      pacing: 'balanced',
      colorGrade: 'warm',
      motion: 'dynamic',
    }),
    [project.character?.voiceId, config.voices, defaultVoice]
  );
  const savedSettings = useMemo<EditSettings>(() => {
    const merged = { ...fallbackSettings, ...(project.edit?.settings || {}) };
    if (!config.voices.some((v) => v.id === merged.voiceId)) merged.voiceId = fallbackSettings.voiceId;
    return merged;
  }, [fallbackSettings, project.edit?.settings, config.voices]);

  const [settings, setSettings] = useState<EditSettings>(() => ({ ...savedSettings }));
  const [rendering, setRendering] = useState(false);
  const [progress, setProgress] = useState(0);
  const [message, setMessage] = useState('');
  const [error, setError] = useState('');
  const [flowFiles, setFlowFiles] = useState<File[]>([]);
  const [flowMerging, setFlowMerging] = useState(false);
  const [flowMergeError, setFlowMergeError] = useState('');
  const cancelledRef = useRef(false);
  const flowFileRef = useRef<HTMLInputElement>(null);

  useEffect(() => {
    return () => {
      cancelledRef.current = true;
    };
  }, []);

  const dirty = JSON.stringify(settings) !== JSON.stringify(savedSettings);
  const previewUrl = project.edit?.previewUrl || null;
  const isMockPreview = Boolean(previewUrl && previewUrl.startsWith('mock:'));
  const scenes = project.script?.scenes || [];
  const sceneAssets = project.production?.videoScenes || [];
  const audioAssets = project.production?.audioScenes || [];
  const totalPlanned = scenes.reduce((sum, scene) => sum + (Number(scene.duration) || 0), 0);

  const update = <K extends keyof EditSettings>(key: K, value: EditSettings[K]) => {
    setSettings((prev) => ({ ...prev, [key]: value }));
  };

  const runRender = async () => {
    if (rendering || flowMerging) return;
    setError('');
    if (!IS_MOCK && !config.health.media.aiVideo) {
      setError('Kling is not configured on the server. Final video rendering is blocked rather than replaced with still-image motion.');
      return;
    }
    setRendering(true);
    setProgress(0);
    setMessage('Queueing render');
    cancelledRef.current = false;
    try {
      const { job } = await api.renderDraft(project.id, settings);
      await pollJob(
        job.id,
        (updateJob) => {
          setProgress(updateJob.progress);
          setMessage(updateJob.message);
        },
        () => cancelledRef.current
      );
      const { project: fresh } = await api.getProject(project.id);
      cancelledRef.current = false;
      onProject(fresh);
      toast('Draft rendered. Preview it below, then export for any platform.', 'success');
    } catch (err) {
      const msg = err instanceof Error ? err.message : 'Render failed';
      if (msg !== 'cancelled') {
        setError(msg);
        toast(msg, 'error');
      }
    } finally {
      setRendering(false);
    }
  };

  const resetSettings = () => {
    setSettings({ ...fallbackSettings });
  };

  const moveFlowClip = (index: number, offset: number) => {
    setFlowFiles((current) => {
      const target = index + offset;
      if (target < 0 || target >= current.length) return current;
      const next = [...current];
      [next[index], next[target]] = [next[target], next[index]];
      return next;
    });
  };

  const runFlowMerge = async () => {
    if (rendering || flowMerging || !flowFiles.length || IS_MOCK) return;
    setFlowMerging(true);
    setFlowMergeError('');
    try {
      const { project: fresh } = await mergeFlowClips(project.id, flowFiles);
      onProject(fresh);
      setFlowFiles([]);
      toast('Flow clips joined into a vertical MP4. Preview and download it below.', 'success');
    } catch (err) {
      const msg = err instanceof Error ? err.message : 'The Flow clips could not be merged.';
      setFlowMergeError(msg);
      toast(msg, 'error');
    } finally {
      setFlowMerging(false);
    }
  };

  return (
    <div className="step-wrap editor-step">
      <div className="step-head split-head">
        <div>
          <div className="eyebrow">
            <Clapperboard size={14} /> Step 07 · Automated edit
          </div>
          <h1 className="display step-title">
            The edit, <em>done for you.</em>
          </h1>
          <p className="step-sub">
            Kling generates a separate moving clip for each scene; voice, score, captions, transitions and color are
            assembled automatically. Provider usage may consume account credits.
          </p>
        </div>
        <div className="script-meta-row">
          {previewUrl ? (
            <>
              <span className="pill pill-lime">
                <Check size={12} /> Draft ready
              </span>
              <span className="pill pill-dark">
                <Clock3 size={12} /> {formatTime(project.edit?.duration || 0)}
              </span>
              <span className="pill pill-dark">
                {project.edit?.width || 1080}×{project.edit?.height || 1920}
              </span>
            </>
          ) : (
            <span className="pill pill-dark">
              <Film size={12} /> {scenes.length} scenes · ~{formatTime(totalPlanned)}
            </span>
          )}
        </div>
      </div>

      <div className="editor-layout">
        <div className="editor-preview-col">
          <section className="card editor-preview-card">
            <div className="editor-stage">
              {rendering ? (
                <div className="render-progress">
                  <div className="writing-orbit writing-orbit-sm">
                    <span className="orbit-ring ring-a" />
                    <span className="orbit-ring ring-b" />
                    <span className="orbit-core">
                      <Wand2 size={18} />
                    </span>
                  </div>
                  <span className="eyebrow">Rendering draft · 9:16 · 1080×1920</span>
                  <strong className="display render-percent">{progress}%</strong>
                  <div className="build-progress">
                    <span style={{ width: `${progress}%` }} />
                  </div>
                  <p className="render-message">{message || 'Preparing production timeline'}</p>
                  <p className="field-hint centered">
                    Generating Kling clips, synthesizing speech, editing transitions and encoding.
                  </p>
                </div>
              ) : previewUrl ? (
                <div className="editor-phone">
                  {isMockPreview ? (
                    <MockPlayer key={previewUrl} project={project} aspect="9:16" settings={settings} />
                  ) : (
                    <video
                      key={previewUrl}
                      src={previewUrl}
                      controls
                      playsInline
                      preload="metadata"
                      poster={
                        scenes[0]
                          ? frameUrl(project, scenes[0], { aspect: '9:16', w: 540, h: 960, captions: false })
                          : undefined
                      }
                    />
                  )}
                </div>
              ) : (
                <div className="editor-empty">
                  <span className="editor-empty-icon">
                    <Clapperboard size={26} />
                  </span>
                  <h3 className="display">No draft yet</h3>
                  <p>
                    Check the edit settings, then render your first draft. The auto-editor handles the heavy lifting in a
                    single pass.
                  </p>
                  <ul className="check-list compact">
                    <li>Real AI-generated motion for each scene</li>
                    <li>Composed score mixed under narration</li>
                    <li>Optional character lip-sync for dialogue</li>
                  </ul>
                </div>
              )}
            </div>
            {previewUrl && !rendering && (
              <div className="editor-preview-foot">
                <div>
                  <span className="mini-note">Latest draft</span>
                  <strong>
                    {project.edit?.renderedAt
                      ? `Rendered ${new Date(project.edit.renderedAt).toLocaleString([], {
                          month: 'short',
                          day: 'numeric',
                          hour: '2-digit',
                          minute: '2-digit',
                        })}`
                      : 'Draft render'}
                  </strong>
                  <span className="editor-preview-meta">
                    {formatTime(project.edit?.duration || 0)} · {project.edit?.width || 1080}×{project.edit?.height || 1920} ·{' '}
                    {settings.pacing} pacing · {settings.voiceId} voice
                  </span>
                </div>
                {isMockPreview ? (
                  <button
                    type="button"
                    className="btn btn-ghost btn-sm"
                    onClick={() =>
                      toast('Preview simulated. Downloadable MP4s are available after server rendering is configured.', 'info')
                    }
                  >
                    <Download size={15} /> Download draft
                  </button>
                ) : (
                  <a className="btn btn-ghost btn-sm" href={previewUrl} download target="_blank" rel="noreferrer">
                    <Download size={15} /> Download draft
                  </a>
                )}
              </div>
            )}
            {error && (
              <div className="inline-error editor-error">
                <AlertCircle size={15} /> {error}
              </div>
            )}
            {!IS_MOCK && !config.health.media.aiVideo && (
              <div className="inline-error editor-error">
                <AlertCircle size={15} /> Configure Kling on the server before generating final video clips.
              </div>
            )}
          </section>

          {!IS_MOCK && (
            <section className="card flow-merge-card">
              <div className="section-head-row">
                <div>
                  <span className="eyebrow">
                    <Film size={14} /> Google Flow clips
                  </span>
                  <h2 className="section-title">Join real video clips</h2>
                </div>
                <span className="pill pill-dark">MP4 · max 6</span>
              </div>
              <p className="field-hint">
                Generate short clips in Flow, then select them in story order. This joins their real motion and original
                audio, crops to vertical 9:16, and uses no AI or Flow credits during merging.
              </p>
              <input
                ref={flowFileRef}
                className="sr-only"
                type="file"
                accept="video/mp4,.mp4"
                multiple
                disabled={rendering || flowMerging}
                onChange={(event) => {
                  const chosen = Array.from(event.currentTarget.files || []);
                  event.currentTarget.value = '';
                  if (chosen.length > 6) {
                    setFlowMergeError('Choose no more than six Flow clips at a time.');
                    return;
                  }
                  if (chosen.some((file) => !file.name.toLowerCase().endsWith('.mp4') || file.size > 40 * 1024 * 1024)) {
                    setFlowMergeError('Choose MP4 clips, each 40 MB or smaller.');
                    return;
                  }
                  setFlowMergeError('');
                  setFlowFiles(chosen);
                }}
              />
              <div className="flow-merge-actions">
                <button
                  type="button"
                  className="btn btn-ghost btn-sm"
                  onClick={() => flowFileRef.current?.click()}
                  disabled={rendering || flowMerging}
                >
                  <Upload size={15} /> Choose Flow clips
                </button>
                <span className="mini-note">{flowFiles.length}/6 clips selected</span>
              </div>
              {flowFiles.length > 0 && (
                <ol className="flow-clip-list">
                  {flowFiles.map((file, index) => (
                    <li className="flow-clip-item" key={`${file.name}-${file.lastModified}-${index}`}>
                      <span className="flow-clip-name">
                        <strong>{String(index + 1).padStart(2, '0')}</strong>
                        <span>{file.name} · {formatBytes(file.size)}</span>
                      </span>
                      <span className="flow-clip-actions">
                        <button
                          type="button"
                          className="btn btn-ghost btn-xs"
                          aria-label={`Move ${file.name} up`}
                          title="Move up"
                          disabled={rendering || flowMerging || index === 0}
                          onClick={() => moveFlowClip(index, -1)}
                        >
                          <ArrowUp size={13} />
                        </button>
                        <button
                          type="button"
                          className="btn btn-ghost btn-xs"
                          aria-label={`Move ${file.name} down`}
                          title="Move down"
                          disabled={rendering || flowMerging || index === flowFiles.length - 1}
                          onClick={() => moveFlowClip(index, 1)}
                        >
                          <ArrowDown size={13} />
                        </button>
                        <button
                          type="button"
                          className="btn btn-ghost btn-xs"
                          aria-label={`Remove ${file.name}`}
                          title="Remove clip"
                          disabled={rendering || flowMerging}
                          onClick={() => setFlowFiles((current) => current.filter((_, itemIndex) => itemIndex !== index))}
                        >
                          <X size={13} />
                        </button>
                      </span>
                    </li>
                  ))}
                </ol>
              )}
              {flowMergeError && (
                <div className="inline-error">
                  <AlertCircle size={15} /> {flowMergeError}
                </div>
              )}
              <button
                type="button"
                className="btn btn-lime btn-sm"
                onClick={() => void runFlowMerge()}
                disabled={rendering || flowMerging || flowFiles.length === 0}
              >
                {flowMerging ? (
                  <>
                    <span className="spinner spinner-sm" /> Joining clips…
                  </>
                ) : (
                  <>
                    <Film size={15} /> Merge selected clips
                  </>
                )}
              </button>
              {project.flowMerge && (
                <div className="flow-merge-result">
                  <div className="editor-preview-foot">
                    <div>
                      <span className="mini-note">Latest Flow edit</span>
                      <strong>{project.flowMerge.clipCount} clips · {formatTime(project.flowMerge.duration)} · 720×1280</strong>
                    </div>
                    <a
                      className="btn btn-ghost btn-sm"
                      href={project.flowMerge.previewUrl}
                      download
                      target="_blank"
                      rel="noreferrer"
                    >
                      <Download size={15} /> Download merged video
                    </a>
                  </div>
                  <video
                    className="flow-merge-video"
                    src={project.flowMerge.previewUrl}
                    controls
                    playsInline
                    preload="metadata"
                  />
                </div>
              )}
            </section>
          )}

          <section className="card timeline-card">
            <div className="section-head-row">
              <div>
                <span className="eyebrow">
                  <Film size={14} /> Timeline
                </span>
                <h2 className="section-title">Storyboard sequence</h2>
              </div>
              <span className="mini-note">Transition names sit between scenes</span>
            </div>
            <div className="timeline-track">
              {scenes.map((scene, index) => (
                <div
                  className="timeline-seg"
                  key={scene.id}
                  style={{ flexGrow: Math.max(2.5, Number(scene.duration) || 4) }}
                  title={`${String(index + 1).padStart(2, '0')} · ${scene.label} · ${Number(scene.duration).toFixed(1)}s`}
                >
                  <span className="timeline-seg-bar" style={{ background: `hsl(${(index * 47 + 74) % 360} 62% 62% / 0.85)` }} />
                  <span className="timeline-seg-num">{String(index + 1).padStart(2, '0')}</span>
                  <span className="timeline-seg-label">{scene.label}</span>
                  <span className="timeline-seg-time">{Number(scene.duration).toFixed(1)}s</span>
                </div>
              ))}
            </div>
            <div className="timeline-scale">
              <span>0:00</span>
              <span>{formatTime(totalPlanned / 2)}</span>
              <span>{formatTime(totalPlanned)}</span>
            </div>
          </section>
          {sceneAssets.length > 0 && (
            <section className="card timeline-card">
              <div className="section-head-row">
                <div>
                  <span className="eyebrow"><Film size={14} /> Generated assets</span>
                  <h2 className="section-title">Scene clips &amp; speech</h2>
                </div>
                <span className="pill pill-lime">{sceneAssets.length}/{scenes.length} clips saved</span>
              </div>
              <div className="scene-asset-grid">
                {sceneAssets.map((asset, index) => {
                  const audio = audioAssets.find((item) => item.sceneId === asset.sceneId);
                  return (
                    <article className="scene-asset-card" key={asset.sceneId}>
                      <div className="scene-asset-meta">
                        <strong>Scene {String(index + 1).padStart(2, '0')}</strong>
                        <span>{asset.provider || 'AI video'} · {asset.lipSynced ? 'lip-synced' : 'video ready'}</span>
                      </div>
                      <video src={asset.url} controls playsInline preload="metadata" />
                      {audio && <audio src={audio.url} controls preload="none" />}
                    </article>
                  );
                })}
              </div>
              <p className="field-hint">
                Retry by rendering again. Successfully generated scene clips and speech are saved and reused when their
                prompt, character, voice, or output format has not changed.
              </p>
            </section>
          )}
        </div>

        <aside className="editor-controls-col">
          <section className="card editor-settings-card">
            <div className="section-head-row">
              <div>
                <span className="eyebrow">Edit settings</span>
                <h2 className="section-title">Direct the automation</h2>
              </div>
              <button type="button" className="btn btn-ghost btn-xs" onClick={resetSettings} disabled={rendering}>
                <RotateCcw size={13} /> Defaults
              </button>
            </div>

            <div className={`setting-group ${rendering ? 'is-disabled' : ''}`}>
              <div className="setting-group-head">
                <span className="setting-icon">
                  <Mic size={15} />
                </span>
                <div>
                  <strong>Voiceover</strong>
                  <span>Narration voice for every scene</span>
                </div>
              </div>
              <select
                className="select"
                value={settings.voiceId}
                disabled={rendering}
                onChange={(event) => update('voiceId', event.target.value)}
              >
                {config.voices.map((voice) => (
                  <option key={voice.id} value={voice.id}>
                    {voice.name} · {voice.locale} · {voice.tone}
                  </option>
                ))}
              </select>
            </div>

            <div className={`setting-group ${rendering ? 'is-disabled' : ''}`}>
              <div className="setting-group-head">
                <span className="setting-icon">
                  <Music size={15} />
                </span>
                <div>
                  <strong>Music bed</strong>
                  <span>Procedurally composed score</span>
                </div>
              </div>
              <Segmented
                options={MUSIC_OPTIONS.map((item) => ({ value: item.value, label: item.label }))}
                value={settings.music}
                onChange={(value) => update('music', value)}
                disabled={rendering}
              />
              <label className="range-field">
                <span>
                  Music level <strong>{Math.round(settings.musicVolume * 100)}%</strong>
                </span>
                <input
                  type="range"
                  min={0}
                  max={80}
                  step={2}
                  value={Math.round(settings.musicVolume * 100)}
                  disabled={rendering || settings.music === 'none'}
                  onChange={(event) => update('musicVolume', Number(event.target.value) / 100)}
                />
              </label>
            </div>

            <div className={`setting-group ${rendering ? 'is-disabled' : ''}`}>
              <div className="setting-group-head">
                <span className="setting-icon">
                  <Captions size={15} />
                </span>
                <div>
                  <strong>Captions</strong>
                  <span>Burned-in subtitles and headline treatment</span>
                </div>
                <button
                  type="button"
                  role="switch"
                  aria-checked={settings.captions}
                  className={`switch ${settings.captions ? 'is-on' : ''}`}
                  disabled={rendering}
                  onClick={() => update('captions', !settings.captions)}
                >
                  <span />
                </button>
              </div>
              <Segmented
                options={[
                  { value: 'bold', label: 'Bold', hint: 'High-contrast pill' },
                  { value: 'clean', label: 'Clean', hint: 'Editorial subtitle' },
                ]}
                value={settings.captionStyle}
                onChange={(value) => update('captionStyle', value)}
                disabled={rendering || !settings.captions}
              />
            </div>

            <div className={`setting-group ${rendering ? 'is-disabled' : ''}`}>
              <div className="setting-group-head">
                <span className="setting-icon">
                  <Play size={15} />
                </span>
                <div>
                  <strong>Pacing</strong>
                  <span>Breathing room between cuts</span>
                </div>
              </div>
              <Segmented
                options={[
                  { value: 'relaxed', label: 'Relaxed', hint: 'Longer holds' },
                  { value: 'balanced', label: 'Balanced', hint: 'Recommended' },
                  { value: 'punchy', label: 'Punchy', hint: 'Quick cuts' },
                ]}
                value={settings.pacing}
                onChange={(value) => update('pacing', value)}
                disabled={rendering}
              />
              <div className="setting-sub-label">In-frame motion</div>
              <Segmented
                options={[
                  { value: 'dynamic', label: 'Dynamic', hint: 'Visible push & pan' },
                  { value: 'subtle', label: 'Subtle', hint: 'Gentle drift' },
                ]}
                value={settings.motion}
                onChange={(value) => update('motion', value)}
                disabled={rendering}
              />
            </div>

            <div className={`setting-group ${rendering ? 'is-disabled' : ''}`}>
              <div className="setting-group-head">
                <span className="setting-icon">
                  <Palette size={15} />
                </span>
                <div>
                  <strong>Color grade</strong>
                  <span>Applied to backgrounds, lighting and highlights</span>
                </div>
              </div>
              <div className="grade-row">
                {GRADES.map((grade) => (
                  <button
                    type="button"
                    key={grade.value}
                    className={`grade-chip ${settings.colorGrade === grade.value ? 'is-active' : ''}`}
                    disabled={rendering}
                    onClick={() => update('colorGrade', grade.value)}
                  >
                    <span className="grade-swatch" style={{ background: grade.swatch }} />
                    {grade.label}
                  </button>
                ))}
              </div>
            </div>

            <div className="editor-render-bar">
              {dirty && previewUrl && !rendering && (
                <span className="render-dirty-note">
                  <Sparkles size={13} /> Settings changed. Re-render to apply them.
                </span>
              )}
              {dirty && !previewUrl && !rendering && (
                <span className="render-dirty-note">
                  <Sparkles size={13} /> Your selected settings will be used for this render.
                </span>
              )}
              <button
                type="button"
                className="btn btn-lime btn-lg btn-block"
                onClick={() => void runRender()}
                disabled={rendering || flowMerging || (Boolean(previewUrl) && !dirty)}
              >
                {rendering ? (
                  <>
                    <span className="spinner spinner-sm" /> Rendering… {progress}%
                  </>
                ) : previewUrl ? (
                  dirty ? (
                    <>
                      <RefreshCw size={17} /> Re-render draft
                    </>
                  ) : (
                    <>
                      <Check size={17} /> Draft is up to date
                    </>
                  )
                ) : (
                  <>
                    <Wand2 size={17} /> Render draft video
                  </>
                )}
              </button>
              {previewUrl && !dirty && (
                <button
                  type="button"
                  className="btn btn-ghost btn-sm btn-block"
                  onClick={() => void runRender()}
                  disabled={rendering}
                >
                  <RefreshCw size={15} /> Render again
                </button>
              )}
            </div>
          </section>
        </aside>
      </div>

      <section className="auto-grid">
        {AUTO_STEPS.map((item) => (
          <div className="card auto-card" key={item.title}>
            <span className="info-tile-icon lime">
              <item.icon size={17} />
            </span>
            <strong>{item.title}</strong>
            <p>{item.copy}</p>
          </div>
        ))}
      </section>

      <div className="step-footer-bar card">
        <div>
          <span className="eyebrow">Next · Step 08</span>
          <strong>Export platform-ready versions</strong>
          <span className="footer-sub">
            YouTube, Shorts, Reels, Facebook and TikTok formats: 9:16, 16:9 or 1:1 at 720p, 1080p or 4K.
          </span>
        </div>
        <button
          type="button"
          className="btn btn-lime btn-lg"
          onClick={() => goTo('export')}
          disabled={rendering || !previewUrl}
          title={!previewUrl ? 'Render a draft first' : undefined}
        >
          Continue to export <ArrowRight size={18} />
        </button>
      </div>
    </div>
  );
}
