import {
  ArrowRight,
  Flame,
  Layers,
  Quote,
  SlidersHorizontal,
  Sparkles,
  TrendingUp,
  UsersRound,
  Workflow,
  Zap,
} from 'lucide-react';
import type { StepProps } from './types';

function ScoreRing({ score }: { score: number }) {
  const radius = 58;
  const circumference = 2 * Math.PI * radius;
  const dash = circumference * (Math.min(100, Math.max(0, score)) / 100);
  return (
    <div className="score-ring-wrap">
      <svg width="152" height="152" viewBox="0 0 152 152" className="score-ring">
        <circle cx="76" cy="76" r={radius} fill="none" stroke="rgba(255,255,255,0.09)" strokeWidth="9" />
        <circle
          cx="76"
          cy="76"
          r={radius}
          fill="none"
          stroke="var(--lime)"
          strokeWidth="9"
          strokeLinecap="round"
          strokeDasharray={`${dash} ${circumference - dash}`}
          transform="rotate(-90 76 76)"
        />
      </svg>
      <div className="score-ring-center">
        <span className="display score-big">{score}</span>
        <span className="score-of">/ 100</span>
      </div>
    </div>
  );
}

const EDITING_ROWS: { key: keyof NonNullable<StepProps['project']['dna']>['editing']; label: string }[] = [
  { key: 'pace', label: 'Pacing' },
  { key: 'visuals', label: 'Visuals' },
  { key: 'typography', label: 'Typography' },
  { key: 'transitions', label: 'Transitions' },
  { key: 'color', label: 'Color' },
  { key: 'sound', label: 'Sound' },
  { key: 'thumbnail', label: 'Thumbnail' },
];

export default function DnaStep({ project, goTo }: StepProps) {
  const dna = project.dna;
  if (!dna) return null;
  const creator = project.reference?.creator || 'this creator';

  return (
    <div className="step-wrap dna-step">
      <div className="step-head split-head">
        <div>
          <div className="eyebrow">
            <Sparkles size={14} /> Step 02 · Content DNA report
          </div>
          <h1 className="display step-title">
            The DNA behind <em>{creator}.</em>
          </h1>
          <p className="step-sub">{dna.subNiche}</p>
        </div>
        <div className="engine-badge">
          <span className={`mode-dot ${dna.engine === 'ai' ? 'live' : ''}`} />
          {dna.engine === 'ai' ? 'AI-researched report' : 'Local intelligence report'}
        </div>
      </div>

      <section className="dna-hero card">
        <div className="dna-hero-main">
          <div className="dna-meta-row">
            <span className="pill pill-lime">{dna.niche}</span>
            {dna.toneWords.map((word) => (
              <span className="tag" key={word}>
                {word}
              </span>
            ))}
          </div>
          <p className="dna-summary">{dna.summary}</p>
          <div className="palette-line">
            <span className="mini-note">Signature palette</span>
            <div className="palette-dots">
              {dna.palette.map((color) => (
                <span key={color} title={color} style={{ background: color }} />
              ))}
            </div>
          </div>
        </div>
        <div className="dna-score-block">
          <ScoreRing score={dna.score} />
          <div className="score-caption">
            <strong>Virality potential</strong>
            <span>Based on hook, pacing, retention and emotional pull</span>
          </div>
        </div>
      </section>

      <section className="dna-metrics card">
        {dna.metrics.map((metric) => (
          <div className="metric-item" key={metric.label}>
            <div className="metric-head">
              <span>{metric.label}</span>
              <strong className="display">{metric.value}</strong>
            </div>
            <div className="metric-bar">
              <span style={{ width: `${metric.value}%` }} />
            </div>
            <p>{metric.note}</p>
          </div>
        ))}
      </section>

      <div className="dna-grid">
        <section className="card dna-card">
          <div className="dna-card-head">
            <span className="dna-card-icon">
              <UsersRound size={17} />
            </span>
            <h3 className="display">Who is watching — and why</h3>
          </div>
          <p className="dna-lead">{dna.audience.primary}</p>
          <div className="audience-meta">
            <span className="pill pill-dark">Core age · {dna.audience.ageRange}</span>
          </div>
          <div className="micro-label">What pulls them in</div>
          <ul className="numbered-list">
            {dna.audience.motivators.map((item, index) => (
              <li key={item}>
                <span>{String(index + 1).padStart(2, '0')}</span>
                {item}
              </li>
            ))}
          </ul>
          <div className="quote-box">
            <Quote size={16} />
            <div>
              <span className="micro-label">They stay watching for</span>
              <p>{dna.audience.watchingFor}</p>
            </div>
          </div>
        </section>

        <section className="card dna-card">
          <div className="dna-card-head">
            <span className="dna-card-icon">
              <Layers size={17} />
            </span>
            <h3 className="display">Content pillars</h3>
          </div>
          <p className="dna-lead">The recurring themes that build recognition and keep the audience coming back.</p>
          <div className="pillar-list">
            {dna.pillars.map((pillar, index) => (
              <div className="pillar-item" key={pillar.title}>
                <div className="pillar-head">
                  <strong>
                    <span className="pillar-index">{String(index + 1).padStart(2, '0')}</span>
                    {pillar.title}
                  </strong>
                  <span className="pillar-share">{pillar.share}%</span>
                </div>
                <div className="pillar-bar">
                  <span style={{ width: `${Math.min(100, pillar.share * 2.4)}%` }} />
                </div>
                <p>{pillar.description}</p>
              </div>
            ))}
          </div>
        </section>

        <section className="card dna-card span-2">
          <div className="dna-card-head">
            <span className="dna-card-icon">
              <Flame size={17} />
            </span>
            <h3 className="display">The hook playbook</h3>
            <span className="card-head-note">Patterns to adapt, not copy</span>
          </div>
          <div className="hooks-grid">
            {dna.hooks.map((hook, index) => (
              <article className="hook-card" key={hook.name}>
                <div className="hook-card-top">
                  <span className="hook-num">0{index + 1}</span>
                  <strong>{hook.name}</strong>
                </div>
                <div className="hook-pattern">{hook.pattern}</div>
                <p className="hook-example">“{hook.example}”</p>
                <div className="hook-why">
                  <Sparkles size={13} /> {hook.why}
                </div>
              </article>
            ))}
          </div>
        </section>

        <section className="card dna-card">
          <div className="dna-card-head">
            <span className="dna-card-icon">
              <Workflow size={17} />
            </span>
            <h3 className="display">Story architecture</h3>
          </div>
          <div className="structure-list">
            {dna.structure.map((beat, index) => (
              <div className="structure-item" key={`${beat.label}-${index}`}>
                <div className="structure-rail">
                  <span className="structure-dot" />
                  {index < dna.structure.length - 1 && <span className="structure-line" />}
                </div>
                <div className="structure-body">
                  <div className="structure-head">
                    <strong>{beat.label}</strong>
                    <span className="range-chip">{beat.range}</span>
                  </div>
                  <p>{beat.purpose}</p>
                </div>
              </div>
            ))}
          </div>
        </section>

        <section className="card dna-card">
          <div className="dna-card-head">
            <span className="dna-card-icon">
              <SlidersHorizontal size={17} />
            </span>
            <h3 className="display">Editing &amp; visual language</h3>
          </div>
          <dl className="editing-list">
            {EDITING_ROWS.map((row) => (
              <div key={row.key}>
                <dt>{row.label}</dt>
                <dd>{dna.editing[row.key]}</dd>
              </div>
            ))}
          </dl>
        </section>

        <section className="card dna-card">
          <div className="dna-card-head">
            <span className="dna-card-icon">
              <Zap size={17} />
            </span>
            <h3 className="display">Why it performs</h3>
          </div>
          <div className="factor-list">
            {dna.viralFactors.map((factor, index) => (
              <div className="factor-item" key={factor.title}>
                <span className="factor-num display">0{index + 1}</span>
                <div>
                  <strong>{factor.title}</strong>
                  <p>{factor.detail}</p>
                </div>
              </div>
            ))}
          </div>
        </section>

        <section className="card dna-card">
          <div className="dna-card-head">
            <span className="dna-card-icon">
              <TrendingUp size={17} />
            </span>
            <h3 className="display">Opportunities to own next</h3>
          </div>
          <div className="opp-list">
            {dna.opportunities.map((opp) => (
              <div className="opp-item" key={opp.title}>
                <div className="opp-head">
                  <strong>{opp.title}</strong>
                  <span className="signal-chip">{opp.signal}</span>
                </div>
                <p>{opp.detail}</p>
              </div>
            ))}
          </div>
        </section>
      </div>

      <div className="step-footer-bar card">
        <div>
          <span className="eyebrow">Next · Step 03</span>
          <strong>Turn this DNA into original video ideas</strong>
        </div>
        <button type="button" className="btn btn-lime btn-lg" onClick={() => goTo('ideas')}>
          Explore content ideas <ArrowRight size={18} />
        </button>
      </div>
    </div>
  );
}
