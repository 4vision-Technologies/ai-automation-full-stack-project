import { useCallback, useEffect, useRef, useState } from 'react';
import {
  AlertCircle,
  ArrowDown,
  ArrowRight,
  ArrowUp,
  Check,
  Clock3,
  Eye,
  Film,
  Mic,
  Plus,
  RefreshCw,
  Sparkles,
  Trash2,
  Wand2,
} from 'lucide-react';
import { api, formatTime, frameUrl } from '../../api';
import { useApp } from '../../context';
import type { Scene, Script } from '../../types';
import type { StepProps } from './types';

const TRANSITIONS = ['soft cut', 'whip pan', 'flash cut', 'match cut', 'fade', 'zoom punch'];
const MOTIONS: { value: Scene['motion']; label: string }[] = [
  { value: 'in', label: 'Slow push-in' },
  { value: 'out', label: 'Slow pull-out' },
  { value: 'pan-left', label: 'Drift left' },
  { value: 'pan-right', label: 'Drift right' },
];
const WRITING_STEPS = [
  'Reading the chosen angle and DNA',
  'Structuring the opening hook',
  'Shaping scene beats and turns',
  'Writing narration in your character’s voice',
  'Planning camera, backgrounds and transitions',
  'Timing each scene and tightening the CTA',
];

const clone = <T,>(value: T): T => JSON.parse(JSON.stringify(value)) as T;

const normalize = (script: Script): Script => ({
  ...script,
  totalDuration: Math.round(script.scenes.reduce((sum, scene) => sum + (Number(scene.duration) || 0), 0)),
  scenes: script.scenes.map((scene, index) => ({ ...scene, index: index + 1 })),
});

function newScene(index: number, bgKey: string, expression: string, pose: string): Scene {
  return {
    id: `sc_${Math.random().toString(36).slice(2, 10)}`,
    index,
    label: `Scene ${index + 1}`,
    title: 'New beat',
    onScreenText: 'New beat',
    vo: '',
    dialogue: '',
    visual: '',
    action: '',
    camera: 'Slow cinematic push-in',
    bgKey,
    duration: 4.5,
    transition: 'soft cut',
    expression,
    pose,
    sfx: 'subtle whoosh',
    motion: (['in', 'pan-right', 'out', 'pan-left'] as const)[index % 4],
  };
}

type SaveState = 'idle' | 'pending' | 'saving' | 'saved' | 'error';

export default function ScriptStep({ project, config, onProject, goTo }: StepProps) {
  const { toast } = useApp();
  const [draft, setDraft] = useState<Script | null>(() =>
    project.script ? normalize(clone(project.script)) : null
  );
  const draftRef = useRef<Script | null>(draft);
  draftRef.current = draft;
  const savedSigRef = useRef<string>(draft ? JSON.stringify(draft) : '');
  const genGuard = useRef(false);
  const [generating, setGenerating] = useState(false);
  const [genError, setGenError] = useState('');
  const [genStep, setGenStep] = useState(0);
  const [instruction, setInstruction] = useState('');
  const [saveState, setSaveState] = useState<SaveState>(draft ? 'saved' : 'idle');
  const [savedAt, setSavedAt] = useState<Date | null>(draft ? new Date() : null);
  const [approving, setApproving] = useState(false);

  const character = project.character;
  const dna = project.dna;

  const runGenerate = useCallback(
    async (instr: string) => {
      setGenError('');
      setGenerating(true);
      setGenStep(0);
      try {
        const { project: updated } = await api.generateScript(project.id, instr);
        onProject(updated);
        const next = updated.script ? normalize(clone(updated.script)) : null;
        draftRef.current = next;
        setDraft(next);
        savedSigRef.current = next ? JSON.stringify(next) : '';
        setSaveState('saved');
        setSavedAt(new Date());
        if (next) toast('Script and storyboard are ready to review.', 'success');
      } catch (err) {
        setGenError(err instanceof Error ? err.message : 'Could not write the script');
      } finally {
        setGenerating(false);
      }
    },
    [project.id, onProject, toast]
  );

  useEffect(() => {
    if (!draft && !genGuard.current) {
      genGuard.current = true;
      void runGenerate('');
    }
  }, [draft, runGenerate]);

  useEffect(() => {
    if (!generating) return;
    const timer = window.setInterval(() => {
      setGenStep((step) => (step + 1) % WRITING_STEPS.length);
    }, 1100);
    return () => window.clearInterval(timer);
  }, [generating]);

  const persist = useCallback(
    async (snapshot: Script): Promise<boolean> => {
      const sentSig = JSON.stringify(snapshot);
      setSaveState('saving');
      try {
        const { project: updated } = await api.updateScript(project.id, snapshot);
        onProject(updated);
        savedSigRef.current = sentSig;
        const isLatest = draftRef.current ? JSON.stringify(draftRef.current) === sentSig : false;
        if (isLatest) setSaveState('saved');
        setSavedAt(new Date());
        return true;
      } catch (err) {
        setSaveState('error');
        toast(err instanceof Error ? err.message : 'Could not save storyboard edits', 'error');
        return false;
      }
    },
    [project.id, onProject, toast]
  );

  useEffect(() => {
    if (!draft) return;
    const sig = JSON.stringify(draft);
    if (sig === savedSigRef.current) return;
    setSaveState('pending');
    const timer = window.setTimeout(() => {
      void persist(draft);
    }, 1100);
    return () => window.clearTimeout(timer);
  }, [draft, persist]);

  const editDraft = (updater: (current: Script) => Script) => {
    setDraft((prev) => (prev ? normalize(updater(prev)) : prev));
  };

  const editScene = (sceneId: string, patch: Partial<Scene>) => {
    editDraft((current) => ({
      ...current,
      scenes: current.scenes.map((scene) => (scene.id === sceneId ? { ...scene, ...patch } : scene)),
    }));
  };

  const moveScene = (sceneId: string, direction: -1 | 1) => {
    editDraft((current) => {
      const index = current.scenes.findIndex((scene) => scene.id === sceneId);
      const target = index + direction;
      if (index === -1 || target < 0 || target >= current.scenes.length) return current;
      const scenes = [...current.scenes];
      const [item] = scenes.splice(index, 1);
      scenes.splice(target, 0, item);
      return { ...current, scenes };
    });
  };

  const removeScene = (sceneId: string) => {
    editDraft((current) => {
      if (current.scenes.length <= 1) return current;
      return { ...current, scenes: current.scenes.filter((scene) => scene.id !== sceneId) };
    });
  };

  const addScene = () => {
    editDraft((current) => {
      if (current.scenes.length >= 16) return current;
      const last = current.scenes[current.scenes.length - 1];
      const scene = newScene(
        current.scenes.length,
        last?.bgKey || dna?.recommendedBgKeys?.[0] || 'cosmic-field',
        character?.expression || 'Grounded',
        character?.pose || 'Direct to camera'
      );
      return { ...current, scenes: [...current.scenes, scene] };
    });
  };

  const regenerate = async () => {
    if (generating) return;
    await runGenerate(instruction.trim());
  };

  const approve = async () => {
    const snapshot = draftRef.current;
    if (!snapshot) return;
    setApproving(true);
    try {
      if (JSON.stringify(snapshot) === savedSigRef.current) {
        goTo('production');
        return;
      }
      const ok = await persist(snapshot);
      if (ok) {
        toast('Storyboard approved. Generating your scenes now.', 'success');
        goTo('production');
      }
    } finally {
      setApproving(false);
    }
  };

  const voice = config.voices.find((item) => item.id === character?.voiceId);
  const bgName = (key: string) => config.backgrounds.find((bg) => bg.id === key)?.name || key;

  if (generating || (!draft && !genError)) {
    return (
      <div className="step-wrap script-step">
        <div className="step-head split-head">
          <div>
            <div className="eyebrow">
              <Wand2 size={14} /> Step 05 · Script &amp; storyboard
            </div>
            <h1 className="display step-title">
              Writing your <em>storyboard.</em>
            </h1>
            <p className="step-sub">
              Turning the chosen angle into a scene-by-scene script with narration, visuals, camera and transitions.
            </p>
          </div>
        </div>
        <section className="card writing-panel">
          <div className="writing-orbit">
            <span className="orbit-ring ring-a" />
            <span className="orbit-ring ring-b" />
            <span className="orbit-core">
              <Wand2 size={22} />
            </span>
          </div>
          <h2 className="display writing-title">Shaping {project.script ? 'a fresh' : 'the first'} cut</h2>
          <p className="writing-sub">
            {character?.name || 'Your character'} is hosting. The voiceover will be voiced by{' '}
            {voice ? `${voice.name} (${voice.locale})` : character?.voiceId || 'the studio default'}.
          </p>
          <ul className="writing-steps">
            {WRITING_STEPS.map((step, index) => (
              <li
                key={step}
                className={index === genStep ? 'is-active' : index < genStep ? 'is-done' : ''}
              >
                <span className="writing-dot">{index < genStep ? <Check size={12} /> : index + 1}</span>
                {step}
              </li>
            ))}
          </ul>
        </section>
      </div>
    );
  }

  if (!draft) {
    return (
      <div className="step-wrap script-step">
        <div className="step-head">
          <div className="eyebrow">
            <Wand2 size={14} /> Step 05 · Script &amp; storyboard
          </div>
          <h1 className="display step-title">
            The script could not be <em>written.</em>
          </h1>
          <p className="step-sub">{genError || 'Something went wrong while generating the script.'}</p>
        </div>
        <div className="card error-panel">
          <AlertCircle size={22} />
          <div>
            <strong>We hit a snag</strong>
            <p>{genError}</p>
          </div>
          <button type="button" className="btn btn-lime" onClick={() => void runGenerate('')}>
            <RefreshCw size={16} /> Try again
          </button>
        </div>
      </div>
    );
  }

  const sceneCount = draft.scenes.length;
  const saveLabel =
    saveState === 'saving'
      ? 'Saving edits…'
      : saveState === 'pending'
        ? 'Unsaved changes…'
        : saveState === 'error'
          ? 'Save failed. It will retry on your next edit.'
          : savedAt
            ? `All edits saved · ${savedAt.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })}`
            : 'All edits saved';

  return (
    <div className="step-wrap script-step">
      <div className="step-head split-head">
        <div>
          <div className="eyebrow">
            <Wand2 size={14} /> Step 05 · Script &amp; storyboard
          </div>
          <h1 className="display step-title">
            Review every beat. <em>Then roll camera.</em>
          </h1>
          <p className="step-sub">
            Edit the title, hook, narration and scene directions. Previews and timings update as you refine.
            Approve the script to generate scene frames.
          </p>
        </div>
        <div className="script-status-col">
          <div className="script-meta-row">
            <span className="pill pill-lime">
              <Film size={12} /> {sceneCount} scenes
            </span>
            <span className="pill pill-dark">
              <Clock3 size={12} /> ~{formatTime(draft.totalDuration)}
            </span>
            <span className="pill pill-dark">9:16 · 1080×1920</span>
          </div>
          <span className={`save-state save-${saveState}`}>
            <span className="save-dot" /> {saveLabel}
          </span>
        </div>
      </div>

      <section className="card script-top-card">
        <div className="script-title-row">
          <div>
            <span className="eyebrow">Video title</span>
            <input
              className="script-title-input display"
              value={draft.title}
              maxLength={140}
              placeholder="Your video title"
              onChange={(event) => editDraft((current) => ({ ...current, title: event.target.value }))}
            />
          </div>
          <div className="script-top-actions">
            <button
              type="button"
              className="btn btn-ghost btn-sm"
              onClick={() => void regenerate()}
              disabled={generating}
            >
              <RefreshCw size={15} /> Regenerate
            </button>
          </div>
        </div>
        <div className="script-hook-grid">
          <label className="field">
            <span className="field-label">Opening hook</span>
            <textarea
              className="textarea"
              rows={2}
              value={draft.hook}
              maxLength={600}
              onChange={(event) => editDraft((current) => ({ ...current, hook: event.target.value }))}
            />
          </label>
          <label className="field">
            <span className="field-label">Ending / CTA</span>
            <textarea
              className="textarea"
              rows={2}
              value={draft.cta}
              maxLength={600}
              onChange={(event) => editDraft((current) => ({ ...current, cta: event.target.value }))}
            />
          </label>
        </div>
        <div className="script-regenerate-row">
          <Wand2 size={15} />
          <input
            className="input"
            value={instruction}
            maxLength={500}
            placeholder="Optional direction for a rewrite, such as a more contrarian hook or a story about a first job…"
            onChange={(event) => setInstruction(event.target.value)}
            onKeyDown={(event) => {
              if (event.key === 'Enter' && !event.shiftKey) {
                event.preventDefault();
                void regenerate();
              }
            }}
          />
          <button
            type="button"
            className="btn btn-dark btn-sm"
            onClick={() => void regenerate()}
            disabled={generating}
          >
            <Sparkles size={15} /> Rewrite with direction
          </button>
        </div>
      </section>

      <div className="storyboard-head">
        <div>
          <span className="eyebrow">
            <Film size={14} /> Visual storyboard
          </span>
          <h2 className="section-title">Scene by scene</h2>
        </div>
        <span className="storyboard-note">
          <Eye size={14} /> Frames are live previews using {character?.name || 'your character'} and the final
          backgrounds.
        </span>
      </div>

      <div className="scene-list">
        {draft.scenes.map((scene, index) => (
          <article className="card scene-card" key={scene.id}>
            <div className="scene-preview-col">
              <div className="scene-preview-frame">
                <img
                  src={frameUrl(project, scene, {
                    aspect: '9:16',
                    w: 216,
                    h: 384,
                  })}
                  alt={`Scene ${index + 1} preview`}
                  loading="lazy"
                />
                <span className="scene-preview-index display">{String(index + 1).padStart(2, '0')}</span>
              </div>
              <span className="scene-preview-time">
                <Clock3 size={12} /> {Number(scene.duration).toFixed(1)}s
              </span>
            </div>

            <div className="scene-editor-col">
              <div className="scene-editor-head">
                <div className="scene-label-wrap">
                  <span className="scene-step-tag">Scene {String(index + 1).padStart(2, '0')}</span>
                  <input
                    className="input scene-label-input"
                    value={scene.label}
                    maxLength={40}
                    placeholder="Hook"
                    onChange={(event) => editScene(scene.id, { label: event.target.value })}
                  />
                </div>
                <div className="scene-tools">
                  <button
                    type="button"
                    className="icon-btn"
                    title="Move up"
                    onClick={() => moveScene(scene.id, -1)}
                    disabled={index === 0}
                  >
                    <ArrowUp size={15} />
                  </button>
                  <button
                    type="button"
                    className="icon-btn"
                    title="Move down"
                    onClick={() => moveScene(scene.id, 1)}
                    disabled={index === draft.scenes.length - 1}
                  >
                    <ArrowDown size={15} />
                  </button>
                  <button
                    type="button"
                    className="icon-btn icon-btn-danger"
                    title="Delete scene"
                    onClick={() => removeScene(scene.id)}
                    disabled={draft.scenes.length <= 1}
                  >
                    <Trash2 size={15} />
                  </button>
                </div>
              </div>

              <div className="scene-fields">
                <label className="field field-full">
                  <span className="field-label">On-screen headline</span>
                  <input
                    className="input"
                    value={scene.onScreenText}
                    maxLength={90}
                    onChange={(event) =>
                      editScene(scene.id, { onScreenText: event.target.value, title: event.target.value })
                    }
                  />
                </label>
                <label className="field field-full">
                  <span className="field-label">
                    <Mic size={12} /> Narration / voiceover
                  </span>
                  <textarea
                    className="textarea"
                    rows={3}
                    value={scene.vo}
                    maxLength={900}
                    onChange={(event) => editScene(scene.id, { vo: event.target.value })}
                  />
                </label>
                <label className="field field-full">
                  <span className="field-label">Character dialogue (spoken on-camera)</span>
                  <textarea
                    className="textarea"
                    rows={2}
                    value={scene.dialogue || ''}
                    maxLength={900}
                    placeholder="Optional: a short line the visible character says aloud."
                    onChange={(event) => editScene(scene.id, { dialogue: event.target.value })}
                  />
                  <select
                    className="select"
                    value={scene.dialogueVoiceId || character?.voiceId || config.voices[0]?.id || 'Daniel'}
                    onChange={(event) => editScene(scene.id, { dialogueVoiceId: event.target.value })}
                  >
                    {config.voices.map((item) => (
                      <option key={item.id} value={item.id}>
                        Dialogue voice · {item.name} ({item.locale})
                      </option>
                    ))}
                  </select>
                  <small className="field-hint">Requires ElevenLabs speech and lip-sync to be enabled on the server.</small>
                </label>
                <label className="field field-full">
                  <span className="field-label">Visual direction</span>
                  <textarea
                    className="textarea"
                    rows={2}
                    value={scene.visual}
                    maxLength={900}
                    onChange={(event) => editScene(scene.id, { visual: event.target.value })}
                  />
                </label>
                <label className="field">
                  <span className="field-label">Character action</span>
                  <input
                    className="input"
                    value={scene.action}
                    maxLength={600}
                    onChange={(event) => editScene(scene.id, { action: event.target.value })}
                  />
                </label>
                <label className="field">
                  <span className="field-label">Camera movement</span>
                  <input
                    className="input"
                    value={scene.camera}
                    maxLength={90}
                    onChange={(event) => editScene(scene.id, { camera: event.target.value })}
                  />
                </label>
                <label className="field">
                  <span className="field-label">Background</span>
                  <select
                    className="select"
                    value={scene.bgKey}
                    onChange={(event) => editScene(scene.id, { bgKey: event.target.value })}
                  >
                    {config.backgrounds.map((bg) => (
                      <option key={bg.id} value={bg.id}>
                        {bg.name}
                      </option>
                    ))}
                    {!config.backgrounds.some((bg) => bg.id === scene.bgKey) && (
                      <option value={scene.bgKey}>{bgName(scene.bgKey)}</option>
                    )}
                  </select>
                </label>
                <label className="field">
                  <span className="field-label">Duration (seconds)</span>
                  <input
                    className="input"
                    type="number"
                    min={2.5}
                    max={20}
                    step={0.5}
                    value={scene.duration}
                    onChange={(event) =>
                      editScene(scene.id, {
                        duration: Math.min(20, Math.max(2.5, Number(event.target.value) || 2.5)),
                      })
                    }
                  />
                </label>
                <label className="field">
                  <span className="field-label">Transition out</span>
                  <select
                    className="select"
                    value={scene.transition}
                    onChange={(event) => editScene(scene.id, { transition: event.target.value })}
                  >
                    {TRANSITIONS.map((item) => (
                      <option key={item} value={item}>
                        {item.replace(/^\w/, (c) => c.toUpperCase())}
                      </option>
                    ))}
                    {!TRANSITIONS.includes(scene.transition) && (
                      <option value={scene.transition}>{scene.transition}</option>
                    )}
                  </select>
                </label>
                <label className="field">
                  <span className="field-label">In-frame motion</span>
                  <select
                    className="select"
                    value={scene.motion}
                    onChange={(event) =>
                      editScene(scene.id, { motion: event.target.value as Scene['motion'] })
                    }
                  >
                    {MOTIONS.map((item) => (
                      <option key={item.value} value={item.value}>
                        {item.label}
                      </option>
                    ))}
                  </select>
                </label>
                <label className="field">
                  <span className="field-label">Expression</span>
                  <input
                    className="input"
                    value={scene.expression}
                    maxLength={32}
                    onChange={(event) => editScene(scene.id, { expression: event.target.value })}
                  />
                </label>
                <label className="field">
                  <span className="field-label">Pose</span>
                  <input
                    className="input"
                    value={scene.pose}
                    maxLength={40}
                    onChange={(event) => editScene(scene.id, { pose: event.target.value })}
                  />
                </label>
                <label className="field">
                  <span className="field-label">Sound effect</span>
                  <input
                    className="input"
                    value={scene.sfx}
                    maxLength={40}
                    onChange={(event) => editScene(scene.id, { sfx: event.target.value })}
                  />
                </label>
              </div>
            </div>
          </article>
        ))}
      </div>

      <button
        type="button"
        className="add-scene-btn"
        onClick={addScene}
        disabled={sceneCount >= 16}
      >
        <Plus size={17} /> Add a scene {sceneCount >= 16 ? '(16 scene maximum)' : ''}
      </button>

      <div className="step-footer-bar card">
        <div>
          <span className="eyebrow">Next · Step 06</span>
          <strong>Generate cinematic frames for every scene</strong>
          <span className="footer-sub">
            {sceneCount} scenes · ~{formatTime(draft.totalDuration)} runtime · hosted by {character?.name || 'your character'}
          </span>
        </div>
        <button
          type="button"
          className="btn btn-lime btn-lg"
          disabled={approving || generating}
          onClick={() => void approve()}
        >
          {approving ? (
            <>
              <span className="spinner spinner-sm" /> Saving storyboard…
            </>
          ) : (
            <>
              Approve &amp; generate scenes <ArrowRight size={18} />
            </>
          )}
        </button>
      </div>
    </div>
  );
}
