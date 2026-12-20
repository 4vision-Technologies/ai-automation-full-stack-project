import { useCallback, useEffect, useState } from 'react';
import { Link, Navigate, useNavigate, useParams } from 'react-router-dom';
import { AlertCircle, ArrowLeft, Check, RefreshCw, Sparkles, WifiOff } from 'lucide-react';
import { STEP_LABELS, api, nextStepFor, stepDone, stepUnlocked } from '../api';
import { useApp } from '../context';
import { engineForStep } from '../mock/engines';
import type { Project } from '../types';
import CharacterStep from './studio/CharacterStep';
import DnaStep from './studio/DnaStep';
import EditorStep from './studio/EditorStep';
import ExportStep from './studio/ExportStep';
import IdeasStep from './studio/IdeasStep';
import ProductionStep from './studio/ProductionStep';
import ReferenceStep from './studio/ReferenceStep';
import ScriptStep from './studio/ScriptStep';
import type { StepProps } from './studio/types';

function StepView({ step, ...props }: StepProps & { step: string }) {
  switch (step) {
    case 'reference':
      return <ReferenceStep {...props} />;
    case 'dna':
      return <DnaStep {...props} />;
    case 'ideas':
      return <IdeasStep {...props} />;
    case 'character':
      return <CharacterStep {...props} />;
    case 'script':
      return <ScriptStep {...props} />;
    case 'production':
      return <ProductionStep {...props} />;
    case 'edit':
      return <EditorStep {...props} />;
    case 'export':
      return <ExportStep {...props} />;
    default:
      return null;
  }
}

export default function Studio() {
  const { id, step } = useParams<{ id: string; step?: string }>();
  const navigate = useNavigate();
  const { config, configError, refreshConfig } = useApp();
  const [project, setProject] = useState<Project | null>(null);
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState('');
  const [reloadKey, setReloadKey] = useState(0);

  useEffect(() => {
    if (!id) return;
    let alive = true;
    setLoading(true);
    setLoadError('');
    setProject(null);
    api
      .getProject(id)
      .then(({ project: loaded }) => {
        if (!alive) return;
        setProject(loaded);
        setLoading(false);
      })
      .catch((err) => {
        if (!alive) return;
        setLoadError(err instanceof Error ? err.message : 'Could not load this project');
        setLoading(false);
      });
    return () => {
      alive = false;
    };
  }, [id, reloadKey]);

  const onProject = useCallback((next: Project) => {
    setProject(next);
  }, []);

  const goTo = useCallback(
    (nextStep: string) => {
      if (!project) return;
      navigate(`/studio/${project.id}/${nextStep}`);
    },
    [navigate, project]
  );

  const activeStep = step || '';
  useEffect(() => {
    window.scrollTo({ top: 0, behavior: 'smooth' });
  }, [activeStep, id]);

  useEffect(() => {
    if (!project) return;
    const label = STEP_LABELS.find((item) => item.key === activeStep)?.label;
    document.title = label
      ? `${project.title || 'Untitled project'} · ${label} | 4Vision Technologies`
      : '4Vision Technologies';
    return () => {
      document.title = '4Vision Technologies | Original Stories';
    };
  }, [project, activeStep]);

  if (loading) {
    return (
      <div className="page studio-page">
        <div className="studio-loading">
          <span className="spinner" />
          <div>
            <strong>Opening your studio…</strong>
            <span className="muted small">Loading project, storyboard and renders</span>
          </div>
        </div>
      </div>
    );
  }

  if (loadError || !project) {
    return (
      <div className="page studio-page">
        <div className="card error-panel studio-error">
          <AlertCircle size={22} />
          <div>
            <strong>This project could not be opened</strong>
            <p>{loadError || 'The project may have been removed.'}</p>
          </div>
          <div className="error-panel-actions">
            <button type="button" className="btn btn-lime btn-sm" onClick={() => setReloadKey((key) => key + 1)}>
              <RefreshCw size={15} /> Try again
            </button>
            <Link to="/projects" className="btn btn-ghost btn-sm">
              <ArrowLeft size={15} /> All projects
            </Link>
          </div>
        </div>
      </div>
    );
  }

  if (!config) {
    if (configError) {
      return (
        <div className="page studio-page">
          <div className="card error-panel studio-error">
            <WifiOff size={22} />
            <div>
              <strong>Studio configuration is unavailable</strong>
              <p>{configError}</p>
            </div>
            <button type="button" className="btn btn-lime btn-sm" onClick={() => void refreshConfig()}>
              <RefreshCw size={15} /> Retry
            </button>
          </div>
        </div>
      );
    }
    return (
      <div className="page studio-page">
        <div className="studio-loading">
          <span className="spinner" />
          <div>
            <strong>Loading studio tools…</strong>
            <span className="muted small">Connecting to 4Vision Technologies</span>
          </div>
        </div>
      </div>
    );
  }

  const requested = STEP_LABELS.find((item) => item.key === step)?.key;
  const fallback = nextStepFor(project);
  if (!requested || !stepUnlocked(project, requested)) {
    return <Navigate to={`/studio/${project.id}/${fallback}`} replace />;
  }

  const platformLabel =
    project.reference?.platformLabel ||
    config.platforms[project.reference?.platform || '']?.label ||
    project.reference?.platform ||
    'Reference';
  const activeEngine = engineForStep(requested);
  const modeIsMock = config.health.mode === 'mock';

  return (
    <div className="page studio-page">
      <div className="studio-topbar">
        <header className="studio-top">
          <div className="studio-top-left">
            <Link to="/projects" className="studio-back">
              <ArrowLeft size={15} /> Projects
            </Link>
            <span className="studio-top-divider" />
            <div className="studio-top-title">
              <span className="studio-kicker">
                <span>{platformLabel}</span>
                <span className="studio-kicker-dot">·</span>
                <span>{project.reference?.creator || 'New project'}</span>
                {project.dna && (
                  <>
                    <span className="studio-kicker-dot">·</span>
                    <span>{project.dna.niche}</span>
                  </>
                )}
              </span>
              <h1 className="studio-title display">{project.title || 'Untitled project'}</h1>
            </div>
          </div>
          <div className="studio-top-right">
            <span className="pill pill-dark">
              <span
                className={`mode-dot ${
                  config.health.mode === 'ai' ? 'live' : config.health.mode === 'mock' ? 'mock' : ''
                }`}
              />
              {config.health.mode === 'ai'
                ? 'Live AI engine'
                : config.health.mode === 'mock'
                  ? 'Mockup · sample data'
                  : 'Local engine'}
            </span>
            <Link to="/studio/new" className="btn btn-dark btn-sm">
              New project
            </Link>
          </div>
        </header>

        <nav className="progress-rail" aria-label="Studio steps">
          {STEP_LABELS.map((item, index) => {
            const done = stepDone(project, item.key);
            const unlocked = stepUnlocked(project, item.key);
            const active = item.key === requested;
            return (
              <button
                key={item.key}
                type="button"
                className={`rail-step ${active ? 'is-active' : ''} ${done ? 'is-done' : ''} ${
                  !unlocked ? 'is-locked' : ''
                }`}
                disabled={!unlocked || active}
                aria-current={active ? 'step' : undefined}
                onClick={() => goTo(item.key)}
                title={unlocked ? item.label : 'Complete the previous step to unlock'}
              >
                <span className="rail-dot">{done && !active ? <Check size={13} /> : String(index + 1).padStart(2, '0')}</span>
                <span className="rail-label">{item.label}</span>
              </button>
            );
          })}
        </nav>
      </div>

      <div className="step-stage" key={`${project.id}-${requested}`}>
        {activeEngine && (
          <div className="step-engine-bar">
            <div className="step-engine-main">
              <span className="engine-badge">
                <Sparkles size={13} /> Engine {String(activeEngine.order).padStart(2, '0')} · {activeEngine.name}
              </span>
              <span className="step-engine-tagline">{activeEngine.tagline}</span>
            </div>
            <span className="step-engine-meta">
              <span className={`mode-dot ${modeIsMock ? 'mock' : ''}`} />
              {modeIsMock ? 'Mock model' : 'Independent engine'} · {activeEngine.outputs[0]}
            </span>
          </div>
        )}
        <StepView step={requested} project={project} config={config} onProject={onProject} goTo={goTo} />
      </div>
    </div>
  );
}
