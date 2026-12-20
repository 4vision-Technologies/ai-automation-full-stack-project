import { useNavigate, useSearchParams } from 'react-router-dom';
import {
  AudioLines,
  Clapperboard,
  Dna,
  FileText,
  Film,
  Lightbulb,
  ScanSearch,
  Share2,
  Sparkles,
  UserRound,
  Wand2,
} from 'lucide-react';
import ReferenceForm from '../components/ReferenceForm';
import { useApp } from '../context';
import type { Project } from '../types';

const PIPELINE = [
  { icon: ScanSearch, title: 'Analyze', copy: 'Extract hooks, pacing, structure and visual language.' },
  { icon: Lightbulb, title: 'Ideate', copy: 'Turn what is working into original, timely concepts.' },
  { icon: UserRound, title: 'Cast', copy: 'Bring your own AI character with a consistent look.' },
  { icon: FileText, title: 'Write', copy: 'Get a scene-by-scene script and editable storyboard.' },
  { icon: Clapperboard, title: 'Produce', copy: 'Generate every scene in your character’s world.' },
  { icon: AudioLines, title: 'Auto-edit', copy: 'Voiceover, score, motion, captions and color are applied automatically.' },
  { icon: Share2, title: 'Export', copy: 'Publish-ready renders for every major platform.' },
];

export default function NewProject() {
  const navigate = useNavigate();
  const [searchParams] = useSearchParams();
  const { config } = useApp();
  const initialUrl = searchParams.get('url') || '';
  const mode = config?.health.mode;
  const isMockMode = mode === 'mock';

  const onAnalyzed = (project: Project) => {
    navigate(`/studio/${project.id}/dna`);
  };

  return (
    <div className="page new-project-page">
      <header className="page-head new-head">
        <div>
          <div className="eyebrow">
            <Wand2 size={14} /> New project
          </div>
          <h1 className="display page-title">
            Start with a link.
            <br />
            Finish with a <em>finished film.</em>
          </h1>
          <p className="page-subtitle">
            Paste a public channel or video. 4Vision Technologies turns the reference into an original
            concept, and produces an edited video with your own AI character.
          </p>
        </div>
        <div className="new-head-badge">
          <span className={`mode-dot ${mode === 'ai' ? 'live' : isMockMode ? 'mock' : ''}`} />
          {mode === 'ai' ? 'Live AI reasoning' : isMockMode ? 'Mockup · mock AI models' : 'Local demo intelligence'}
        </div>
      </header>

      {config ? (
        <ReferenceForm mode="new" initialUrl={initialUrl} autoRun={Boolean(initialUrl)} onAnalyzed={onAnalyzed} />
      ) : (
        <div className="card loading-card">
          <span className="spinner" /> Loading studio configuration…
        </div>
      )}

      <div className="new-project-lower">
        <section className="card pipeline-preview">
          <div className="eyebrow">
            <Film size={14} /> One continuous flow
          </div>
          <h2 className="section-title">From reference to release, without leaving the studio</h2>
          <div className="pipeline-mini-grid">
            {PIPELINE.map((item, index) => (
              <div className="pipeline-mini" key={item.title}>
                <div className="pipeline-mini-top">
                  <span className="pipeline-mini-icon">
                    <item.icon size={17} />
                  </span>
                  <span className="pipeline-mini-num">{String(index + 1).padStart(2, '0')}</span>
                </div>
                <strong>{item.title}</strong>
                <p>{item.copy}</p>
              </div>
            ))}
            <div className="pipeline-mini pipeline-mini-accent">
              <div className="pipeline-mini-top">
                <span className="pipeline-mini-icon">
                  <Sparkles size={17} />
                </span>
                <span className="pipeline-mini-num">08</span>
              </div>
              <strong>Your original</strong>
              <p>A finished cut that borrows the strategy, never the content.</p>
            </div>
          </div>
        </section>

        <aside className="new-project-aside">
          <div className="card aside-card">
            <div className="eyebrow">
              <Dna size={14} /> Inside the DNA report
            </div>
            <h3 className="aside-title">Know exactly why it works.</h3>
            <ul className="check-list">
              <li>Niche, audience and what they are really watching for</li>
              <li>Hook patterns and opening-second mechanics</li>
              <li>Story architecture scene by scene</li>
              <li>Editing rhythm, typography, grade and sound</li>
              <li>Virality drivers and live content opportunities</li>
            </ul>
          </div>
          <div className="card aside-card aside-card-lime">
            <div className="eyebrow">{isMockMode ? 'Mockup mode' : 'Built for output'}</div>
            <h3 className="aside-title">{isMockMode ? 'Simulated renders, real workflow.' : 'Real, downloadable renders.'}</h3>
            <p className="muted small">
              {isMockMode
                ? 'Every screen is live and driven by mock models: DNA reports, trend ideas, scripts, storyboard frames and timed render jobs. The backend will replace the mock layer without changing this UI.'
                : '4Vision Technologies renders every cut locally with FFmpeg: animated scenes, a consistent character, synthesized voiceover, a custom score, captions, transitions and platform-ready aspect ratios.'}
            </p>
            <div className="render-format-row">
              <span>9:16</span>
              <span>16:9</span>
              <span>1:1</span>
              <span>720p</span>
              <span>1080p</span>
              <span>4K</span>
            </div>
          </div>
        </aside>
      </div>
    </div>
  );
}
