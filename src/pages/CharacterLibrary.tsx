import { Link } from 'react-router-dom';
import { ArrowRight, Image, Layers, Mic, Plus, Sparkles, UsersRound } from 'lucide-react';
import { useApp } from '../context';

export default function CharacterLibrary() {
  const { config, configError, refreshConfig } = useApp();

  if (!config) {
    return (
      <div className="page library-page">
        <header className="page-head">
          <div>
            <div className="eyebrow">
              <UsersRound size={14} /> Character library
            </div>
            <h1 className="display page-title">
              Consistent faces, <em>every scene.</em>
            </h1>
          </div>
        </header>
        {configError ? (
          <div className="offline-banner card">
            <div>
              <strong>Studio API is not reachable.</strong>
              <p>{configError}. Start the app with <code>npm run dev</code> and retry.</p>
            </div>
            <button type="button" className="btn btn-dark" onClick={() => void refreshConfig()}>
              Retry
            </button>
          </div>
        ) : (
          <div className="card loading-card">
            <span className="spinner" /> Loading the character library…
          </div>
        )}
      </div>
    );
  }

  const voiceName = (id?: string) => {
    const voice = config.voices.find((item) => item.id === id);
    return voice ? `${voice.name} · ${voice.locale}` : id || 'Studio default';
  };

  return (
    <div className="page library-page">
      <header className="page-head">
        <div>
          <div className="eyebrow">
            <UsersRound size={14} /> Character library
          </div>
          <h1 className="display page-title">
            Consistent faces, <em>every scene.</em>
          </h1>
          <p className="page-subtitle">
            Studio presets are ready to cast in any project — or upload your own portrait as the reference for a new
            on-camera AI host. The same character is composited into every generated frame.
          </p>
        </div>
        <Link to="/studio/new" className="btn btn-lime btn-lg">
          <Plus size={18} /> New project
        </Link>
      </header>

      <section className="library-section">
        <div className="section-heading-row">
          <div>
            <div className="eyebrow">
              <Sparkles size={14} /> Preset talent
            </div>
            <h2 className="section-title">{config.characters.length} ready-made characters</h2>
          </div>
          <span className="mini-note">Selectable in Step 04 · Character</span>
        </div>
        <div className="library-character-grid">
          {config.characters.map((preset) => (
            <article className="card library-character-card" key={preset.id}>
              <div className="library-character-portrait" style={{ background: `${preset.accent}1f` }}>
                <img src={preset.imageUrl} alt={preset.name} />
                <span className="library-character-accent" style={{ background: preset.accent }} />
              </div>
              <div className="library-character-body">
                <div className="library-character-head">
                  <div>
                    <h3 className="display">{preset.name}</h3>
                    <span className="library-character-role">{preset.role}</span>
                  </div>
                  {preset.presetId && <span className="pill pill-lime">Preset</span>}
                </div>
                <p className="library-character-desc">{preset.description}</p>
                <div className="tag-row">
                  {preset.traits.map((trait) => (
                    <span className="tag" key={trait}>
                      {trait}
                    </span>
                  ))}
                </div>
                <dl className="library-character-meta">
                  <div>
                    <dt>Wardrobe</dt>
                    <dd>{preset.wardrobe}</dd>
                  </div>
                  <div>
                    <dt>Look</dt>
                    <dd>{preset.style}</dd>
                  </div>
                  <div>
                    <dt>
                      <Mic size={12} /> Voice
                    </dt>
                    <dd>{voiceName(preset.voiceId)}</dd>
                  </div>
                  <div>
                    <dt>
                      <Image size={12} /> Default frame
                    </dt>
                    <dd>
                      {preset.framing} · {preset.expression} · {preset.pose}
                    </dd>
                  </div>
                </dl>
                <div className="library-character-foot">
                  <div className="palette-dots">
                    {preset.palette.map((color) => (
                      <span key={color} title={color} style={{ background: color }} />
                    ))}
                  </div>
                  <Link to="/studio/new" className="btn btn-dark btn-sm">
                    Start a project <ArrowRight size={15} />
                  </Link>
                </div>
              </div>
            </article>
          ))}
          <article className="card library-character-card library-upload-card">
            <div className="library-upload-inner">
              <span className="info-tile-icon lime">
                <Image size={20} />
              </span>
              <h3 className="display">Bring your own</h3>
              <p>
                Upload any clean portrait inside a project. Origyn resizes it locally, masks it into a character card and
                reuses the exact same face in every scene.
              </p>
              <ul className="check-list compact">
                <li>PNG, JPG or WebP up to 14 MB</li>
                <li>Front-facing portraits work best</li>
                <li>Wardrobe, expression and accent are yours to define</li>
              </ul>
              <Link to="/studio/new" className="btn btn-lime btn-sm">
                <Plus size={15} /> Start with a new project
              </Link>
            </div>
          </article>
        </div>
      </section>

      <section className="library-section">
        <div className="section-heading-row">
          <div>
            <div className="eyebrow">
              <Layers size={14} /> Environments
            </div>
            <h2 className="section-title">{config.backgrounds.length} cinematic backgrounds</h2>
          </div>
          <span className="mini-note">Matched automatically to your DNA · swap per scene in the storyboard</span>
        </div>
        <div className="library-bg-grid">
          {config.backgrounds.map((bg) => (
            <article className="card library-bg-card" key={bg.id}>
              <div className="library-bg-img">
                <img src={`/assets/backgrounds/${bg.file}`} alt={bg.name} loading="lazy" />
                <div className="palette-dots">
                  {bg.palette.map((color) => (
                    <span key={color} title={color} style={{ background: color }} />
                  ))}
                </div>
              </div>
              <div className="library-bg-body">
                <strong>{bg.name}</strong>
                <div className="tag-row">
                  {bg.keywords.slice(0, 4).map((keyword) => (
                    <span className="tag tag-quiet" key={keyword}>
                      {keyword}
                    </span>
                  ))}
                </div>
              </div>
            </article>
          ))}
        </div>
      </section>

      <section className="library-section">
        <div className="section-heading-row">
          <div>
            <div className="eyebrow">
              <Mic size={14} /> Voices
            </div>
            <h2 className="section-title">Local narration voices</h2>
          </div>
          <span className="mini-note">Synthesized on this Mac · switchable in Character, Script and Auto-edit</span>
        </div>
        <div className="card library-voice-grid">
          {config.voices.map((voice) => (
            <div className="library-voice" key={voice.id}>
              <span className="library-voice-icon">
                <Mic size={16} />
              </span>
              <div>
                <strong>{voice.name}</strong>
                <span>
                  {voice.locale} · {voice.tone}
                </span>
              </div>
              <span className="pill pill-dark">{voice.rate} wpm</span>
            </div>
          ))}
        </div>
      </section>
    </div>
  );
}
