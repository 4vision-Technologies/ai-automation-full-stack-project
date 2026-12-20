import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import {
  AlertCircle,
  ArrowRight,
  Camera,
  Check,
  ChevronLeft,
  ChevronRight,
  Clapperboard,
  Clock3,
  Layers,
  RefreshCw,
  Sparkles,
  UserRound,
} from 'lucide-react';
import { api, formatTime, frameUrl, sleep } from '../../api';
import { useApp } from '../../context';
import type { StepProps } from './types';

const BUILD_STEPS = [
  'Preparing the storyboard preview',
  'Compositing character and background',
  'Laying out headlines and captions',
  'Rendering still previews at 1080×1920',
  'Checking safe zones and finishing touches',
];

export default function ProductionStep({ project, config, onProject, goTo }: StepProps) {
  const { toast } = useApp();
  const scenes = project.script?.scenes || [];
  const frames = project.production?.frames || [];
  const needsBuild = !project.production?.generatedAt || frames.length !== scenes.length;

  const [building, setBuilding] = useState(needsBuild);
  const [buildStep, setBuildStep] = useState(0);
  const [error, setError] = useState('');
  const [activeId, setActiveId] = useState<string>(scenes[0]?.id || '');
  const startedRef = useRef(false);

  const build = useCallback(
    async (isRebuild = false) => {
      setError('');
      setBuilding(true);
      setBuildStep(0);
      const startedAt = Date.now();
      try {
        const { project: updated } = await api.startProduction(project.id);
        const elapsed = Date.now() - startedAt;
        if (elapsed < 2400) await sleep(2400 - elapsed);
        onProject(updated);
        setActiveId(updated.script?.scenes?.[0]?.id || '');
        if (isRebuild) toast('All scene frames were rebuilt.', 'success');
      } catch (err) {
        setError(err instanceof Error ? err.message : 'Could not generate scene frames');
      } finally {
        setBuilding(false);
      }
    },
    [project.id, onProject, toast]
  );

  useEffect(() => {
    if (needsBuild && !startedRef.current) {
      startedRef.current = true;
      void build(false);
    }
  }, [needsBuild, build]);

  useEffect(() => {
    if (!building) return;
    const timer = window.setInterval(() => {
      setBuildStep((step) => (step + 1) % BUILD_STEPS.length);
    }, 620);
    return () => window.clearInterval(timer);
  }, [building]);

  const activeIndex = Math.max(
    0,
    scenes.findIndex((scene) => scene.id === activeId)
  );
  const scene = scenes[activeIndex];
  const character = project.character;
  const bgName = (key: string) => config.backgrounds.find((bg) => bg.id === key)?.name || key;
  const hasDownstream = Boolean(project.edit?.previewUrl || project.exports?.length);

  const activeFrameUrl = useMemo(() => {
    if (!scene) return '';
    return frameUrl(project, scene, { aspect: '9:16', w: 540, h: 960 });
  }, [project, scene]);

  const rebuild = () => {
    if (building) return;
    if (
      hasDownstream &&
      !window.confirm('Rebuilding scene frames resets your current edit, draft video and exports. Continue?')
    ) {
      return;
    }
    startedRef.current = true;
    void build(true);
  };

  const stepScene = (delta: number) => {
    if (!scenes.length) return;
    const next = (activeIndex + delta + scenes.length) % scenes.length;
    setActiveId(scenes[next].id);
  };

  if (building || needsBuild) {
    if (error && !building) {
      return (
        <div className="step-wrap production-step">
          <div className="step-head">
            <div className="eyebrow">
              <Clapperboard size={14} /> Step 06 · Scene production
            </div>
            <h1 className="display step-title">
              The studio hit a <em>snag.</em>
            </h1>
            <p className="step-sub">{error}</p>
          </div>
          <div className="card error-panel">
            <AlertCircle size={22} />
            <div>
              <strong>Scene generation failed</strong>
              <p>{error}</p>
            </div>
            <button type="button" className="btn btn-lime" onClick={() => void build(false)}>
              <RefreshCw size={16} /> Try again
            </button>
          </div>
        </div>
      );
    }
    return (
      <div className="step-wrap production-step">
        <div className="step-head split-head">
          <div>
            <div className="eyebrow">
              <Clapperboard size={14} /> Step 06 · Scene production
            </div>
            <h1 className="display step-title">
              Preparing scene previews <em>now.</em>
            </h1>
            <p className="step-sub">
              These are storyboard stills, not the final animated clips. Kling creates real motion later in Auto-edit.
            </p>
          </div>
        </div>
        <section className="card building-panel">
          <div className="writing-orbit">
            <span className="orbit-ring ring-a" />
            <span className="orbit-ring ring-b" />
            <span className="orbit-core">
              <Clapperboard size={22} />
            </span>
          </div>
          <h2 className="display writing-title">{BUILD_STEPS[buildStep]}…</h2>
          <p className="writing-sub">
            {scenes.length} scenes in your storyboard · hosted by {character?.name || 'your character'}
          </p>
          <div className="build-progress">
            <span style={{ width: `${((buildStep + 1) / BUILD_STEPS.length) * 100}%` }} />
          </div>
          <ul className="writing-steps">
            {BUILD_STEPS.map((step, index) => (
              <li key={step} className={index === buildStep ? 'is-active' : index < buildStep ? 'is-done' : ''}>
                <span className="writing-dot">{index < buildStep ? <Check size={12} /> : index + 1}</span>
                {step}
              </li>
            ))}
          </ul>
        </section>
      </div>
    );
  }

  if (!scene) {
    return (
      <div className="step-wrap production-step">
        <div className="card error-panel">
          <AlertCircle size={22} />
          <div>
            <strong>No scenes to show</strong>
            <p>Your storyboard has no scenes yet. Go back to the script step and add one.</p>
          </div>
          <button type="button" className="btn btn-lime" onClick={() => goTo('script')}>
            Back to script
          </button>
        </div>
      </div>
    );
  }

  return (
    <div className="step-wrap production-step">
      <div className="step-head split-head">
        <div>
          <div className="eyebrow">
            <Clapperboard size={14} /> Step 06 · Scene production
          </div>
          <h1 className="display step-title">
            Every frame, in <em>{character?.name || 'your character'}&rsquo;s</em> world.
          </h1>
          <p className="step-sub">
            {frames.length} storyboard preview frames are ready. Kling generates a separate moving video clip for every scene in Auto-edit.
          </p>
        </div>
        <div className="production-actions">
          <span className="pill pill-lime">
            <Check size={12} /> {frames.length} frames ready
          </span>
          <button type="button" className="btn btn-ghost btn-sm" onClick={rebuild}>
            <RefreshCw size={15} /> Rebuild frames
          </button>
        </div>
      </div>

      <div className="production-layout">
        <section className="card production-stage">
          <div className="production-phone">
            <div className="production-phone-notch" />
            <img src={activeFrameUrl} alt={`Scene ${activeIndex + 1} frame`} />
            <button
              type="button"
              className="stage-nav stage-prev"
              onClick={() => stepScene(-1)}
              aria-label="Previous scene"
            >
              <ChevronLeft size={20} />
            </button>
            <button
              type="button"
              className="stage-nav stage-next"
              onClick={() => stepScene(1)}
              aria-label="Next scene"
            >
              <ChevronRight size={20} />
            </button>
          </div>
          <div className="stage-caption">
            <span className="scene-step-tag">
              Scene {String(activeIndex + 1).padStart(2, '0')} / {String(scenes.length).padStart(2, '0')}
            </span>
            <strong className="display">{scene.label}</strong>
            <span className="stage-caption-time">
              <Clock3 size={12} /> {Number(scene.duration).toFixed(1)}s
            </span>
          </div>
        </section>

        <aside className="production-info">
          <div className="card scene-detail-card">
            <span className="eyebrow">Scene notes</span>
            <h3 className="display scene-detail-title">{scene.onScreenText}</h3>

            <div className="scene-detail-block">
              <span className="micro-label">Narration</span>
              <p className="scene-detail-quote">“{scene.vo}”</p>
            </div>
            {scene.dialogue?.trim() && (
              <div className="scene-detail-block">
                <span className="micro-label">
                  Character dialogue · {config.voices.find((item) => item.id === scene.dialogueVoiceId)?.name || character?.voiceId || 'Default voice'}
                </span>
                <p className="scene-detail-quote">“{scene.dialogue}”</p>
              </div>
            )}
            <div className="scene-detail-block">
              <span className="micro-label">Visual direction</span>
              <p>{scene.visual}</p>
            </div>

            <dl className="scene-detail-grid">
              <div>
                <dt>
                  <Layers size={13} /> Background
                </dt>
                <dd>{bgName(scene.bgKey)}</dd>
              </div>
              <div>
                <dt>
                  <Camera size={13} /> Camera
                </dt>
                <dd>{scene.camera}</dd>
              </div>
              <div>
                <dt>
                  <UserRound size={13} /> Expression
                </dt>
                <dd>{scene.expression}</dd>
              </div>
              <div>
                <dt>
                  <UserRound size={13} /> Pose
                </dt>
                <dd>{scene.pose}</dd>
              </div>
              <div>
                <dt>
                  <Sparkles size={13} /> Motion
                </dt>
                <dd>{scene.motion === 'in' ? 'Slow push-in' : scene.motion === 'out' ? 'Slow pull-out' : scene.motion === 'pan-left' ? 'Drift left' : 'Drift right'}</dd>
              </div>
              <div>
                <dt>
                  <Clapperboard size={13} /> Transition out
                </dt>
                <dd className="capitalize">{scene.transition}</dd>
              </div>
              <div>
                <dt>
                  <Sparkles size={13} /> Action
                </dt>
                <dd>{scene.action || 'No action specified'}</dd>
              </div>
              <div>
                <dt>
                  <Clock3 size={13} /> Runtime
                </dt>
                <dd>
                  {Number(scene.duration).toFixed(1)}s · total ~{formatTime(project.script?.totalDuration || 0)}
                </dd>
              </div>
            </dl>

            <div className="scene-detail-foot">
              <button type="button" className="btn btn-ghost btn-sm" onClick={() => goTo('script')}>
                Edit storyboard
              </button>
              <span className="scene-detail-hint">
                Frames carry your character, lighting, headline and caption styling into the final edit.
              </span>
            </div>
          </div>
        </aside>
      </div>

      <section className="filmstrip-section">
        <div className="storyboard-head">
          <div>
            <span className="eyebrow">
              <Clapperboard size={14} /> Filmstrip
            </span>
            <h2 className="section-title">All {scenes.length} frames</h2>
          </div>
          <span className="storyboard-note">Click a frame to inspect it up close.</span>
        </div>
        <div className="filmstrip">
          {scenes.map((item, index) => {
            const active = item.id === scene.id;
            return (
              <button
                type="button"
                key={item.id}
                className={`film-thumb ${active ? 'is-active' : ''}`}
                onClick={() => setActiveId(item.id)}
              >
                <div className="film-thumb-img">
                  <img
                    src={frameUrl(project, item, { aspect: '9:16', w: 180, h: 320 })}
                    alt={`Scene ${index + 1}: ${item.label}`}
                    loading="lazy"
                  />
                </div>
                <span className="film-thumb-num display">{String(index + 1).padStart(2, '0')}</span>
                <span className="film-thumb-label">{item.label}</span>
              </button>
            );
          })}
        </div>
      </section>

      <div className="step-footer-bar card">
        <div>
          <span className="eyebrow">Next · Step 07</span>
          <strong>Automated edit: motion, transitions, voiceover, music &amp; captions</strong>
          <span className="footer-sub">
            Turn these {scenes.length} frames into a finished, platform-ready cut in one pass.
          </span>
        </div>
        <button type="button" className="btn btn-lime btn-lg" onClick={() => goTo('edit')}>
          Open auto-editor <ArrowRight size={18} />
        </button>
      </div>
    </div>
  );
}
