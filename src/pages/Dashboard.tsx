import { useCallback, useEffect, useMemo, useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import {
  ArrowRight,
  ArrowUpRight,
  AudioLines,
  Captions,
  Clapperboard,
  Clock3,
  Download,
  FolderKanban,
  Gauge,
  Layers,
  Link2,
  LoaderCircle,
  Plus,
  RefreshCw,
  Sparkles,
  Trash2,
  TrendingUp,
} from 'lucide-react';
import { api, coverUrl, formatRelative, formatTime, frameUrl, STEP_LABELS } from '../api';
import { useApp } from '../context';
import type { Project, ProjectStats, ProjectSummary } from '../types';

const PIPELINE = [
  { icon: '01', label: 'Reference' },
  { icon: '02', label: 'Content DNA' },
  { icon: '03', label: 'Ideas' },
  { icon: '04', label: 'Character' },
  { icon: '05', label: 'Script' },
  { icon: '06', label: 'Scenes' },
  { icon: '07', label: 'Auto-edit' },
  { icon: '08', label: 'Export' },
];

const SIGNALS = [
  {
    topic: 'Overthinking at work',
    growth: '+148%',
    copy: 'Saves are surging on “view from above” reframes and 60-second philosophy rituals for knowledge workers.',
    tags: ['Mindset', 'Evergreen', 'High saves'],
    sample: 'https://www.youtube.com/@TheStoicEdge',
    tone: 'lime',
  },
  {
    topic: 'Fermentation at home',
    growth: '+77%',
    copy: 'Viewers want the science behind simple two-ingredient ferments, not another recipe list.',
    tags: ['Food science', 'Series', 'Saveable'],
    sample: 'https://www.instagram.com/futurefoodlab',
    tone: 'coral',
  },
  {
    topic: 'Slow productivity',
    growth: '+96%',
    copy: 'Creators are pushing back on output culture and asking what sustainable creative work actually looks like.',
    tags: ['Creative', 'Reflective', 'Comments'],
    sample: 'https://www.youtube.com/@QuietFrame',
    tone: 'violet',
  },
];

const STAGE_LABEL: Record<string, string> = Object.fromEntries(STEP_LABELS.map((s) => [s.key, s.label]));

function Sparkline({ color }: { color: string }) {
  const bars = [22, 28, 24, 36, 32, 44, 41, 58, 52, 64, 72, 86];
  return (
    <div className="sparkbars" aria-hidden="true">
      {bars.map((h, i) => (
        <span key={i} style={{ height: `${h}%`, background: color, opacity: 0.35 + i * 0.055 }} />
      ))}
    </div>
  );
}

function StatCard({
  icon: Icon,
  label,
  value,
  sub,
  accent,
}: {
  icon: typeof FolderKanban;
  label: string;
  value: string | number;
  sub: string;
  accent: string;
}) {
  return (
    <div className="stat-card card">
      <div className="stat-top">
        <span className="stat-icon" style={{ color: accent, background: `${accent}18` }}>
          <Icon size={18} />
        </span>
        <span className="stat-label">{label}</span>
      </div>
      <div className="stat-value display">{value}</div>
      <div className="stat-sub">{sub}</div>
    </div>
  );
}

function ProjectCard({
  project,
  onDelete,
  deleting,
}: {
  project: ProjectSummary;
  onDelete: (id: string) => void;
  deleting: boolean;
}) {
  const [confirming, setConfirming] = useState(false);
  const nextLabel = STAGE_LABEL[project.nextStep] || 'Studio';
  const platformLabel =
    project.reference.platform === 'youtube'
      ? 'YouTube'
      : project.reference.platform === 'tiktok'
        ? 'TikTok'
        : project.reference.platform === 'instagram'
          ? 'Instagram'
          : project.reference.platform === 'facebook'
            ? 'Facebook'
            : 'Web';

  return (
    <article className="project-card card">
      <Link to={`/studio/${project.id}/${project.nextStep}`} className="project-cover">
        <img src={coverUrl(project)} alt="" loading="lazy" />
        <div className="project-cover-shade" />
        <span className="cover-badge cover-platform">{platformLabel}</span>
        <span className="cover-badge cover-stage">
          <span className="tiny-dot" /> {project.nextStep === 'export' && project.exportCount > 0 ? 'Exported' : `Next · ${nextLabel}`}
        </span>
        {project.score ? (
          <div className="cover-score">
            <span className="score-num display">{project.score}</span>
            <span className="score-label">DNA score</span>
          </div>
        ) : null}
      </Link>
      <div className="project-body">
        <div className="project-body-top">
          <div>
            <div className="project-ref">
              {project.reference.creator || 'Untitled reference'} · {project.niche || 'Awaiting analysis'}
            </div>
            <Link to={`/studio/${project.id}/${project.nextStep}`} className="project-title">
              {project.title}
            </Link>
          </div>
          {confirming ? (
            <div className="delete-confirm">
              <button
                type="button"
                className="btn btn-danger btn-xs"
                disabled={deleting}
                onClick={() => onDelete(project.id)}
              >
                {deleting ? 'Deleting…' : 'Delete'}
              </button>
              <button type="button" className="btn btn-ghost btn-xs" onClick={() => setConfirming(false)}>
                Keep
              </button>
            </div>
          ) : (
            <button
              type="button"
              className="icon-btn"
              aria-label="Delete project"
              onClick={() => setConfirming(true)}
            >
              <Trash2 size={16} />
            </button>
          )}
        </div>

        <div className="project-meta-row">
          <span>
            <Clapperboard size={14} /> {project.sceneCount || 0} scenes
          </span>
          <span>
            <Clock3 size={14} /> {project.duration ? formatTime(project.duration) : 'Not set'}
          </span>
          <span>
            <Layers size={14} /> {project.exportCount || 0} exports
          </span>
          <span className="project-updated">{formatRelative(project.updatedAt)}</span>
        </div>

        <div className="project-foot">
          <div className="project-character">
            {project.characterImage ? (
              <img src={project.characterImage} alt="" />
            ) : (
              <span className="avatar-fallback">{(project.reference.creator || 'O').charAt(0)}</span>
            )}
            <span>{project.characterName ? `Starring ${project.characterName}` : 'Character not cast yet'}</span>
          </div>
          <Link to={`/studio/${project.id}/${project.nextStep}`} className="btn btn-dark btn-sm">
            {project.exportCount > 0 && project.nextStep === 'export' ? 'Open exports' : 'Continue'}
            <ArrowRight size={15} />
          </Link>
        </div>
      </div>
    </article>
  );
}

export default function Dashboard({ view }: { view: 'overview' | 'projects' }) {
  const navigate = useNavigate();
  const { config, configError, refreshConfig, toast } = useApp();
  const [projects, setProjects] = useState<ProjectSummary[]>([]);
  const [stats, setStats] = useState<ProjectStats | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [quickUrl, setQuickUrl] = useState('');
  const [heroFrame, setHeroFrame] = useState<string | null>(null);
  const [deletingId, setDeletingId] = useState<string | null>(null);

  const load = useCallback(async () => {
    setLoading(true);
    try {
      const data = await api.listProjects();
      setProjects(data.projects);
      setStats(data.stats);
      setError(null);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not load projects');
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    load();
  }, [load]);

  const heroProject = useMemo(
    () =>
      projects.find((p) => p.sceneCount > 0 && p.characterImage) ||
      projects.find((p) => p.sceneCount > 0) ||
      projects[0],
    [projects]
  );

  useEffect(() => {
    let alive = true;
    if (!heroProject) {
      setHeroFrame(null);
      return;
    }
    api
      .getProject(heroProject.id)
      .then(({ project }: { project: Project }) => {
        if (!alive) return;
        const scene = project.script?.scenes?.[0];
        if (scene) {
          setHeroFrame(frameUrl(project, scene, { aspect: '9:16', w: 420, h: 746 }));
        } else {
          setHeroFrame(null);
        }
      })
      .catch(() => {
        if (alive) setHeroFrame(null);
      });
    return () => {
      alive = false;
    };
  }, [heroProject?.id, heroProject?.rev]);

  const handleDelete = async (id: string) => {
    setDeletingId(id);
    try {
      await api.deleteProject(id);
      toast('Project deleted.', 'info');
      await load();
    } catch (err) {
      toast(err instanceof Error ? err.message : 'Could not delete project', 'error');
    } finally {
      setDeletingId(null);
    }
  };

  const startQuick = (event: React.FormEvent) => {
    event.preventDefault();
    const value = quickUrl.trim();
    if (!value) {
      navigate('/studio/new');
      return;
    }
    navigate(`/studio/new?url=${encodeURIComponent(value)}`);
  };

  const isProjectsView = view === 'projects';
  const visibleProjects = isProjectsView ? projects : projects.slice(0, 4);

  return (
    <div className="page dashboard-page">
      {!isProjectsView ? (
        <>
          <header className="page-head dash-head">
            <div>
              <div className="eyebrow">
                <Sparkles size={14} /> Studio overview
              </div>
              <h1 className="display page-title">
                Turn viral signals into <em>original stories.</em>
              </h1>
              <p className="page-subtitle">
                Research any channel, find its content DNA, and produce a new, professionally edited video with
                your own AI character. Everything you need is in one workflow.
              </p>
            </div>
            <div className="head-date">
              <span className="head-date-label">Today</span>
              <span className="head-date-value">
                {new Date().toLocaleDateString(undefined, { weekday: 'short', month: 'short', day: 'numeric' })}
              </span>
            </div>
          </header>

          <section className="hero-panel card">
            <div className="hero-copy">
              <div className="eyebrow hero-eyebrow">
                <span className="pulse-dot" /> From reference to release
              </div>
              <h2 className="display hero-title">
                Paste a link.
                <br />
                Get an <em>original</em> video.
              </h2>
              <p className="hero-sub">
                Drop in a public YouTube, TikTok, Instagram or Facebook channel or video. We&apos;ll deconstruct
                what works and build something new that is entirely yours.
              </p>
              <form className="hero-form" onSubmit={startQuick}>
                <Link2 size={18} className="hero-form-icon" />
                <input
                  type="text"
                  value={quickUrl}
                  onChange={(event) => setQuickUrl(event.target.value)}
                  placeholder="Paste a channel or video URL…"
                  aria-label="Reference channel or video URL"
                />
                <button type="submit" className="btn btn-lime">
                  Analyze link
                  <ArrowRight size={16} />
                </button>
              </form>
              <div className="hero-samples">
                <span>Try a sample:</span>
                {(config?.samples || []).slice(0, 3).map((sample) => (
                  <button
                    key={sample.id}
                    type="button"
                    onClick={() => navigate(`/studio/new?url=${encodeURIComponent(sample.url)}`)}
                  >
                    {sample.label}
                  </button>
                ))}
              </div>
            </div>

            <div className="hero-visual" aria-hidden="true">
              <div className="hero-glow" />
              <div className="hero-ring ring-a" />
              <div className="hero-ring ring-b" />
              <div className="hero-phone">
                {heroFrame ? (
                  <img src={heroFrame} alt="" />
                ) : (
                  <div className="hero-phone-fallback">
                    <img src="/assets/backgrounds/bg-2.jpg" alt="" />
                    <div className="hero-fallback-copy">
                      <span>4VISION TECHNOLOGIES</span>
                      <strong className="display">Every signal becomes a story.</strong>
                    </div>
                  </div>
                )}
              </div>
              <div className="float-chip chip-one">
                <AudioLines size={15} /> Voiceover synced
              </div>
              <div className="float-chip chip-two">
                <Captions size={15} /> Captions styled
              </div>
              <div className="float-chip chip-three">
                <Clapperboard size={15} /> 9:16 · Ready to post
              </div>
            </div>
          </section>

          <section className="stats-grid">
            <StatCard
              icon={FolderKanban}
              label="Projects"
              value={stats?.projects ?? '0'}
              sub="Across your studio"
              accent="#D8FF5F"
            />
            <StatCard
              icon={Clapperboard}
              label="Storyboard scenes"
              value={stats?.scenes ?? '0'}
              sub="Written, directed and ready"
              accent="#6EE7E7"
            />
            <StatCard
              icon={Download}
              label="Renders ready"
              value={stats?.exports ?? '0'}
              sub={stats?.totalSeconds ? `${formatTime(stats.totalSeconds)} of edited video` : 'Drafts & platform exports'}
              accent="#FF8A5B"
            />
            <StatCard
              icon={Gauge}
              label="Avg. DNA score"
              value={stats?.avgScore ? stats.avgScore : 'N/A'}
              sub="Across analyzed references"
              accent="#A78BFA"
            />
          </section>
        </>
      ) : (
        <header className="page-head projects-head">
          <div>
            <div className="eyebrow">
              <FolderKanban size={14} /> Projects
            </div>
            <h1 className="display page-title">
              Every story you&apos;re <em>building.</em>
            </h1>
            <p className="page-subtitle">
              Pick up where you left off, revisit a DNA report, or export a finished cut.
            </p>
          </div>
          <Link to="/studio/new" className="btn btn-lime btn-lg">
            <Plus size={18} /> New project
          </Link>
        </header>
      )}

      {(error || configError) && (
        <div className="offline-banner card">
          <div>
            <strong>Studio API is not reachable.</strong>
            <p>{error || configError}. Start the app with <code>npm run dev</code> and make sure port 8787 is free.</p>
          </div>
          <button
            type="button"
            className="btn btn-dark"
            onClick={() => {
              refreshConfig();
              load();
            }}
          >
            <RefreshCw size={16} /> Retry
          </button>
        </div>
      )}

      {!isProjectsView && (
        <section className="flow-strip card">
          <div className="flow-strip-label">
            <span className="eyebrow">The flow</span>
            <strong>Eight guided steps. Zero timeline wrangling.</strong>
          </div>
          <div className="flow-strip-steps">
            {PIPELINE.map((step, index) => (
              <div className="flow-step" key={step.label}>
                <span>{step.icon}</span>
                <strong>{step.label}</strong>
                {index < PIPELINE.length - 1 && <ArrowRight size={14} className="flow-arrow" />}
              </div>
            ))}
          </div>
        </section>
      )}

      <section className="projects-section">
        <div className="section-heading-row">
          <div>
            <div className="eyebrow">{isProjectsView ? 'All work' : 'Continue creating'}</div>
            <h2 className="section-title">{isProjectsView ? 'Your projects' : 'Recent projects'}</h2>
          </div>
          {!isProjectsView && projects.length > 0 && (
            <Link to="/projects" className="text-link">
              View all {projects.length} <ArrowUpRight size={15} />
            </Link>
          )}
        </div>

        {loading ? (
          <div className="projects-grid">
            {[0, 1].map((item) => (
              <div className="project-card card skeleton-card" key={item}>
                <div className="skeleton skeleton-cover" />
                <div className="project-body">
                  <div className="skeleton skeleton-line w-40" />
                  <div className="skeleton skeleton-line w-80" />
                  <div className="skeleton skeleton-line w-60" />
                </div>
              </div>
            ))}
          </div>
        ) : visibleProjects.length > 0 ? (
          <div className="projects-grid">
            {visibleProjects.map((project) => (
              <ProjectCard
                key={project.id}
                project={project}
                onDelete={handleDelete}
                deleting={deletingId === project.id}
              />
            ))}
          </div>
        ) : (
          <div className="empty-projects card">
            <div className="empty-icon">
              <Clapperboard size={26} />
            </div>
            <h3 className="display">Your first original is one link away.</h3>
            <p>Start with a reference channel and 4Vision Technologies will guide you from analysis to final export.</p>
            <Link to="/studio/new" className="btn btn-lime">
              <Plus size={17} /> Start a new project
            </Link>
          </div>
        )}
      </section>

      {!isProjectsView && (
        <section className="signals-section">
          <div className="section-heading-row">
            <div>
              <div className="eyebrow">
                <TrendingUp size={14} /> Signals this week
              </div>
              <h2 className="section-title">What&apos;s breaking through right now</h2>
            </div>
            <span className="mini-note">Curated trend radar · Updated weekly</span>
          </div>
          <div className="signals-grid">
            {SIGNALS.map((signal, index) => (
              <article className={`signal-card card signal-${signal.tone}`} key={signal.topic}>
                <div className="signal-top">
                  <span className="signal-num">0{index + 1}</span>
                  <span className="signal-growth">
                    <TrendingUp size={14} /> {signal.growth}
                  </span>
                </div>
                <h3 className="display signal-title">{signal.topic}</h3>
                <p>{signal.copy}</p>
                <Sparkline color={signal.tone === 'lime' ? '#D8FF5F' : signal.tone === 'coral' ? '#FF8A5B' : '#A78BFA'} />
                <div className="signal-foot">
                  <div className="tag-row">
                    {signal.tags.map((tag) => (
                      <span className="tag" key={tag}>
                        {tag}
                      </span>
                    ))}
                  </div>
                  <button
                    type="button"
                    className="signal-action"
                    onClick={() => navigate(`/studio/new?url=${encodeURIComponent(signal.sample)}`)}
                  >
                    Explore angle <ArrowRight size={15} />
                  </button>
                </div>
              </article>
            ))}
          </div>
        </section>
      )}

      {loading && (
        <div className="page-loading">
          <LoaderCircle size={16} className="spin" /> Syncing studio…
        </div>
      )}
    </div>
  );
}
