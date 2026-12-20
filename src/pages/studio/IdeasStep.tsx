import { useMemo, useState } from 'react';
import {
  ArrowRight,
  Check,
  Clock3,
  Flame,
  Lightbulb,
  PenLine,
  RotateCcw,
  Sparkles,
  Target,
  TrendingUp,
  Wifi,
  Zap,
} from 'lucide-react';
import { api } from '../../api';
import { useApp } from '../../context';
import type { Idea } from '../../types';
import type { StepProps } from './types';

const BEATS: { key: keyof Idea; label: string }[] = [
  { key: 'tension', label: 'Tension' },
  { key: 'insight', label: 'Insight' },
  { key: 'proof', label: 'Proof' },
  { key: 'shift', label: 'Shift' },
  { key: 'cta', label: 'Payoff / CTA' },
];

export default function IdeasStep({ project, goTo, onProject }: StepProps) {
  const { toast } = useApp();
  const [selected, setSelected] = useState<string | null>(project.selectedIdeaId);
  const [customTopic, setCustomTopic] = useState('');
  const [busy, setBusy] = useState<string | null>(null);
  const [error, setError] = useState('');
  const [expanded, setExpanded] = useState<string | null>(null);

  const currentCustom = useMemo(
    () => project.ideas.find((idea) => idea.id === project.selectedIdeaId && idea.source === 'custom') || null,
    [project.ideas, project.selectedIdeaId]
  );
  const currentPreset = project.ideas.find((idea) => idea.id === project.selectedIdeaId) || null;
  const resetsScript = Boolean(project.script?.scenes?.length);

  const choose = async (ideaId: string) => {
    setError('');
    setSelected(ideaId);
    setBusy(ideaId);
    try {
      const { project: updated } = await api.selectIdea(project.id, { ideaId });
      onProject(updated);
      toast('Concept locked in. Next: cast your character.', 'success');
      goTo('character');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not select this idea');
    } finally {
      setBusy(null);
    }
  };

  const useCustom = async () => {
    const topic = customTopic.trim();
    if (topic.length < 6) {
      setError('Describe your topic in a few more words (at least 6 characters).');
      return;
    }
    setError('');
    setBusy('custom');
    try {
      const { project: updated } = await api.selectIdea(project.id, { customTopic: topic });
      onProject(updated);
      setExpanded(null);
      toast('Custom topic saved. Next: cast your character.', 'success');
      goTo('character');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not save your topic');
    } finally {
      setBusy(null);
    }
  };

  return (
    <div className="step-wrap ideas-step">
      <div className="step-head split-head">
        <div>
          <div className="eyebrow">
            <Lightbulb size={14} /> Step 03 · Trend radar &amp; ideas
          </div>
          <h1 className="display step-title">
            Four original angles, <em>zero copies.</em>
          </h1>
          <p className="step-sub">
            Built from {project.reference?.creator || 'the reference'}&rsquo;s DNA and current format momentum. Pick one
            to produce, or bring your own topic.
          </p>
        </div>
        <button
          type="button"
          className="btn btn-ghost btn-sm"
          onClick={() => {
            setSelected(project.selectedIdeaId);
            setCustomTopic('');
            setError('');
          }}
        >
          <RotateCcw size={15} /> Reset selection
        </button>
      </div>

      {resetsScript && (
        <div className="warn-strip">
          <RotateCcw size={15} />
          <span>
            This project already has a script and generated media. Picking a different idea rebuilds the script and
            resets scenes, edit and exports.
          </span>
        </div>
      )}

      <div className="ideas-toolbar">
        <span className="pill pill-lime">
          <Sparkles size={12} /> {project.ideas.length} concepts ready
        </span>
        <span className="ideas-toolbar-note">Potential is scored on hook strength, timeliness and fit with the DNA.</span>
      </div>

      <div className="ideas-grid">
        {project.ideas.map((idea, index) => {
          const isSelected = selected === idea.id;
          const isCurrent = project.selectedIdeaId === idea.id;
          const isOpen = expanded === idea.id;
          const isCustom = idea.source === 'custom';
          return (
            <article
              key={idea.id}
              className={`card idea-card ${isSelected ? 'is-selected' : ''} ${isCurrent ? 'is-current' : ''}`}
              onClick={() => setSelected(idea.id)}
            >
              <div className="idea-top">
                <span className="idea-index display">{String(index + 1).padStart(2, '0')}</span>
                <div className="idea-badges">
                  {isCurrent && (
                    <span className="pill pill-lime">
                      <Check size={12} /> Current pick
                    </span>
                  )}
                  {isCustom && <span className="pill pill-dark">Your topic</span>}
                  <span className="idea-potential">
                    <TrendingUp size={13} /> {idea.potential}% potential
                  </span>
                </div>
              </div>

              <h3 className="display idea-title">{idea.title}</h3>
              <p className="idea-angle">{idea.angle}</p>

              <div className="idea-chips">
                <span className="tag">
                  <Wifi size={12} /> {idea.format}
                </span>
                <span className="tag">
                  <Clock3 size={12} /> {idea.duration}
                </span>
                {idea.tags.slice(0, 3).map((tag) => (
                  <span className="tag tag-quiet" key={tag}>
                    #{tag.replace(/\s+/g, '')}
                  </span>
                ))}
              </div>

              <div className="idea-hook">
                <span className="micro-label">
                  <Flame size={12} /> Opening hook
                </span>
                <p>“{idea.hook}”</p>
              </div>

              <div className="idea-why">
                <span className="micro-label">
                  <Zap size={12} /> Why now
                </span>
                <p>{idea.whyNow}</p>
              </div>

              {isOpen && (
                <div className="idea-beats">
                  {BEATS.map((beat) => (
                    <div className="idea-beat" key={beat.key}>
                      <span className="micro-label">{beat.label}</span>
                      <p>{String(idea[beat.key] || '')}</p>
                    </div>
                  ))}
                </div>
              )}

              <div className="idea-actions">
                <button
                  type="button"
                  className="btn btn-ghost btn-sm"
                  onClick={(event) => {
                    event.stopPropagation();
                    setExpanded(isOpen ? null : idea.id);
                  }}
                >
                  {isOpen ? 'Hide story beats' : 'See story beats'}
                </button>
                <button
                  type="button"
                  className={`btn btn-sm ${isSelected ? 'btn-lime' : 'btn-dark'}`}
                  disabled={busy !== null}
                  onClick={(event) => {
                    event.stopPropagation();
                    void choose(idea.id);
                  }}
                >
                  {busy === idea.id ? (
                    <>
                      <span className="spinner spinner-sm" /> Locking in…
                    </>
                  ) : (
                    <>
                      <Target size={15} /> {isCurrent ? 'Continue with this' : 'Build this concept'}
                    </>
                  )}
                </button>
              </div>
            </article>
          );
        })}
      </div>

      <section className="card custom-topic-card">
        <div className="custom-topic-copy">
          <span className="dna-card-icon">
            <PenLine size={17} />
          </span>
          <div>
            <h3 className="display">Have your own topic?</h3>
            <p>
              Describe the idea in a sentence. 4Vision Technologies wraps it in the reference&rsquo;s hook and story architecture so it
              still feels native to the DNA.
            </p>
          </div>
        </div>
        <div className="custom-topic-form">
          <input
            className="input"
            type="text"
            value={customTopic}
            maxLength={140}
            placeholder="e.g. Why your first 90 days at a new job decide the next five years"
            onChange={(event) => setCustomTopic(event.target.value)}
            onKeyDown={(event) => {
              if (event.key === 'Enter') void useCustom();
            }}
          />
          <button
            type="button"
            className="btn btn-lime"
            disabled={busy !== null || customTopic.trim().length < 6}
            onClick={() => void useCustom()}
          >
            {busy === 'custom' ? (
              <>
                <span className="spinner spinner-sm" /> Shaping…
              </>
            ) : (
              <>
                Use my topic <ArrowRight size={16} />
              </>
            )}
          </button>
        </div>
        {currentCustom && currentPreset && (
          <p className="custom-topic-current">
            Currently using your topic: <strong>{currentPreset.title}</strong>
          </p>
        )}
      </section>

      {error && <div className="inline-error">{error}</div>}
    </div>
  );
}
