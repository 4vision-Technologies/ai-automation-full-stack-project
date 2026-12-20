import { Dna, Lightbulb, ScanSearch, ShieldCheck, Sparkles, Wand2 } from 'lucide-react';
import ReferenceForm from '../../components/ReferenceForm';
import type { StepProps } from './types';

export default function ReferenceStep({ project, onProject, goTo }: StepProps) {
  const hasDna = Boolean(project.dna);
  return (
    <div className="step-wrap">
      <div className="step-head">
        <div>
          <div className="eyebrow">
            <ScanSearch size={14} /> Step 01 · Reference
          </div>
          <h1 className="display step-title">
            {hasDna ? (
              <>
                Revisit the <em>signal.</em>
              </>
            ) : (
              <>
                Start with a channel that already <em>wins.</em>
              </>
            )}
          </h1>
          <p className="step-sub">
            {hasDna
              ? 'Your DNA report is saved. Re-analyzing the reference rebuilds the strategy from scratch and resets later steps.'
              : 'Paste a public channel or video to build an original content strategy. For TikTok, add a caption or short description because the video itself is not read by this app.'}
          </p>
        </div>
        <div className="step-aside-note">
          <Sparkles size={15} />
          <span>Analysis takes a few seconds and saves automatically.</span>
        </div>
      </div>

      {hasDna && project.reference?.url && (
        <div className="current-ref-strip card">
          <span className="current-ref-label">Current reference</span>
          <strong>{project.reference.creator}</strong>
          <span className="pill pill-dark">{project.dna?.niche}</span>
          <span className="current-ref-url">{project.reference.url}</span>
        </div>
      )}

      <ReferenceForm
        mode="existing"
        existing={project}
        initialUrl={project.reference?.url || ''}
        onAnalyzed={(updated) => {
          onProject(updated);
          goTo('dna');
        }}
      />

      <div className="step-info-grid">
        <div className="info-tile card">
          <span className="info-tile-icon lime">
            <Dna size={18} />
          </span>
          <strong>Content DNA report</strong>
          <p>Niche, audience, hook mechanics, story structure, editing style and the real reasons behind virality.</p>
        </div>
        <div className="info-tile card">
          <span className="info-tile-icon cyan">
            <Lightbulb size={18} />
          </span>
          <strong>Original idea radar</strong>
          <p>Four timely concepts drawn from the DNA, not copied from it. Add your own angle, too.</p>
        </div>
        <div className="info-tile card">
          <span className="info-tile-icon coral">
            <Wand2 size={18} />
          </span>
          <strong>Production-ready brief</strong>
          <p>Everything carries forward into your character, script, storyboard and final render.</p>
        </div>
      </div>

      <div className="privacy-note">
        <ShieldCheck size={15} />
        <span>Only public references are analyzed. Your files, renders and project data stay in this local studio.</span>
      </div>
    </div>
  );
}
