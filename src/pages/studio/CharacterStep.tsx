import { useMemo, useRef, useState } from 'react';
import { ArrowRight, Check, Copy, ImagePlus, Lock, Mic, Palette, Sparkles, Upload } from 'lucide-react';
import { api, suggestCharacter as getCharacterSuggestion } from '../../api';
import { useApp } from '../../context';
import type { Character, CharacterPreset, CharacterSuggestion } from '../../types';
import type { StepProps } from './types';

const EXPRESSIONS = ['Grounded', 'Warm', 'Curious', 'Confident', 'Playful', 'Urgent'];
const FRAMINGS = ['Medium close-up', 'Close-up', 'Three-quarter', 'Full body', 'Wide shot'];
const CUSTOM_PRESET: CharacterPreset = {
  id: '',
  name: '',
  role: 'On-camera AI host',
  description: '',
  imageUrl: '',
  presetId: '',
  voiceId: '',
  style: '',
  wardrobe: '',
  expression: 'Grounded',
  pose: 'Direct to camera',
  framing: 'Medium close-up',
  traits: [],
  accent: '#D8FF5F',
  palette: [],
};

interface FormState {
  name: string;
  role: string;
  description: string;
  style: string;
  wardrobe: string;
  expression: string;
  pose: string;
  framing: string;
  voiceId: string;
  accent: string;
  traitsText: string;
  presetId: string | null;
  imageUrl: string;
}

const blankForm = (base: Partial<CharacterPreset>, fallbackVoice: string): FormState => ({
  name: '',
  role: base.role || CUSTOM_PRESET.role,
  description: base.description || '',
  style: base.style || '',
  wardrobe: base.wardrobe || '',
  expression: base.expression || CUSTOM_PRESET.expression,
  pose: base.pose || CUSTOM_PRESET.pose,
  framing: base.framing || CUSTOM_PRESET.framing,
  voiceId: base.voiceId || fallbackVoice,
  accent: base.accent || '#D8FF5F',
  traitsText: (base.traits || []).join(', '),
  presetId: base.presetId ?? null,
  imageUrl: base.imageUrl || '',
});

const formFromCharacter = (character: Character, fallbackVoice: string): FormState => ({
  name: character.name || '',
  role: character.role || CUSTOM_PRESET.role,
  description: character.description || '',
  style: character.style || '',
  wardrobe: character.wardrobe || '',
  expression: character.expression || CUSTOM_PRESET.expression,
  pose: character.pose || CUSTOM_PRESET.pose,
  framing: character.framing || CUSTOM_PRESET.framing,
  voiceId: character.voiceId || fallbackVoice,
  accent: character.accent || '#D8FF5F',
  traitsText: (character.traits || []).join(', '),
  presetId: character.presetId ?? null,
  imageUrl: character.imageUrl || '',
});

const parseTraits = (value: string) =>
  value
    .split(',')
    .map((item) => item.trim())
    .filter(Boolean)
    .slice(0, 6);

function formSignature(form: FormState) {
  return JSON.stringify({
    name: form.name.trim(),
    role: form.role.trim(),
    description: form.description.trim(),
    style: form.style.trim(),
    wardrobe: form.wardrobe.trim(),
    expression: form.expression.trim(),
    pose: form.pose.trim(),
    framing: form.framing.trim(),
    voiceId: form.voiceId,
    accent: form.accent,
    traits: parseTraits(form.traitsText),
    presetId: form.presetId,
  });
}

export default function CharacterStep({ project, config, goTo, onProject }: StepProps) {
  const { toast } = useApp();
  const fileRef = useRef<HTMLInputElement>(null);
  const fallbackVoice = config.voices[1]?.id || config.voices[0]?.id || 'Daniel';
  const [form, setForm] = useState<FormState>(() =>
    project.character?.name
      ? formFromCharacter(project.character, fallbackVoice)
      : blankForm({ accent: project.dna?.palette?.[0] || '#D8FF5F' }, fallbackVoice)
  );
  const [initialSig] = useState(() =>
    project.character?.name ? formSignature(formFromCharacter(project.character, fallbackVoice)) : null
  );
  const [dragging, setDragging] = useState(false);
  const [uploading, setUploading] = useState(false);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState('');
  const [suggesting, setSuggesting] = useState(false);
  const [suggestion, setSuggestion] = useState<CharacterSuggestion | null>(null);
  const [suggestionError, setSuggestionError] = useState('');
  const [voiceTouched, setVoiceTouched] = useState(Boolean(project.character?.voiceId));

  const update = (patch: Partial<FormState>) => setForm((prev) => ({ ...prev, ...patch }));
  const activePreset = config.characters.find((item) => item.id === form.presetId) || null;
  const traits = useMemo(() => parseTraits(form.traitsText), [form.traitsText]);
  const voice = config.voices.find((item) => item.id === form.voiceId);
  const accent = /^#[0-9a-fA-F]{6}$/.test(form.accent) ? form.accent : '#D8FF5F';

  const applyPreset = (preset: CharacterPreset) => {
    setError('');
    setSuggestion(null);
    setSuggestionError('');
    update({
      name: preset.name,
      role: preset.role,
      description: preset.description,
      style: preset.style,
      wardrobe: preset.wardrobe,
      expression: preset.expression,
      pose: preset.pose,
      framing: preset.framing,
      voiceId: voiceTouched ? form.voiceId : preset.voiceId || fallbackVoice,
      accent: preset.accent,
      traitsText: preset.traits.join(', '),
      presetId: preset.id,
      imageUrl: preset.imageUrl,
    });
  };

  const chooseWithAI = async () => {
    if (suggesting || !config.health.llm.configured) return;
    setSuggesting(true);
    setSuggestionError('');
    setError('');
    try {
      const { suggestion: next } = await getCharacterSuggestion(project.id);
      const suggestedFields = {
        name: next.name,
        role: next.role,
        description: next.description,
        style: next.style,
        wardrobe: next.wardrobe,
        expression: next.expression,
        pose: next.pose,
        framing: next.framing,
        voiceId: voiceTouched ? form.voiceId : next.voiceId,
        accent: next.accent,
        traitsText: next.traits.join(', '),
      };
      if (next.presetId) {
        const preset = config.characters.find((item) => item.id === next.presetId);
        if (!preset) throw new Error('The suggested preset is not available in this studio.');
        applyPreset(preset);
        update({
          ...suggestedFields,
          presetId: preset.id,
          imageUrl: preset.imageUrl,
        });
        toast(`${next.name} selected for this story.`, 'success');
      } else {
        update({
          ...suggestedFields,
          presetId: null,
          imageUrl: '',
        });
        toast(`AI suggested ${next.species}. Generate its image in Flow, then upload it here.`, 'info');
      }
      setSuggestion(next);
    } catch (err) {
      const msg = err instanceof Error ? err.message : 'AI could not suggest a character.';
      setSuggestionError(msg);
      toast(msg, 'error');
    } finally {
      setSuggesting(false);
    }
  };

  const copyImagePrompt = async () => {
    if (!suggestion?.imagePrompt) return;
    try {
      await navigator.clipboard.writeText(suggestion.imagePrompt);
      toast('Flow character prompt copied.', 'success');
    } catch {
      setSuggestionError('Clipboard access is unavailable. Select the prompt text and copy it manually.');
    }
  };

  const uploadImage = async (file: File | undefined | null) => {
    if (!file) return;
    if (!/^image\//i.test(file.type)) {
      setError('Please choose a PNG, JPG or WebP image.');
      return;
    }
    if (file.size > 14 * 1024 * 1024) {
      setError('That image is larger than 14 MB. Try a smaller file.');
      return;
    }
    setError('');
    setUploading(true);
    try {
      const { project: updated, character } = await api.uploadCharacterImage(project.id, file);
      onProject(updated);
      setForm((prev) => ({
        ...prev,
        presetId: null,
        imageUrl: character.imageUrl || '',
        name: prev.name || '',
        accent: prev.accent || project.dna?.palette?.[0] || '#D8FF5F',
      }));
      toast('Reference image uploaded. It will anchor every scene.', 'success');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Upload failed');
    } finally {
      setUploading(false);
    }
  };

  const save = async () => {
    const name = form.name.trim();
    if (name.length < 2) {
      setError('Give your character a name (at least 2 characters).');
      return;
    }
    if (!form.presetId && !form.imageUrl) {
      setError('Pick a preset character or upload a reference image first.');
      return;
    }
    const sig = formSignature(form);
    const unchanged = initialSig !== null && sig === initialSig;
    if (unchanged && project.character?.name) {
      goTo('script');
      return;
    }
    setError('');
    setSaving(true);
    try {
      const { project: updated } = await api.saveCharacter(project.id, {
        name,
        role: form.role.trim(),
        description: form.description.trim(),
        style: form.style.trim(),
        wardrobe: form.wardrobe.trim(),
        expression: form.expression.trim(),
        pose: form.pose.trim(),
        framing: form.framing.trim(),
        voiceId: form.voiceId,
        accent,
        traits,
        presetId: form.presetId,
      });
      onProject(updated);
      toast('Character locked. Time to write the script.', 'success');
      goTo('script');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not save the character');
    } finally {
      setSaving(false);
    }
  };

  const resetsScript = Boolean(project.script?.scenes?.length);

  return (
    <div className="step-wrap character-step">
      <div className="step-head split-head">
        <div>
          <div className="eyebrow">
            <Sparkles size={14} /> Step 04 · Custom AI character
          </div>
          <h1 className="display step-title">
            Cast your <em>AI talent.</em>
          </h1>
          <p className="step-sub">
            Let AI match a character to your story. It can select a studio preset or prepare a custom, Flow-ready
            character prompt; custom images still need to be generated in Flow and uploaded here.
          </p>
        </div>
        <div className="step-aside-note">
          <Lock size={15} />
          <span>The same face, wardrobe and palette are composited into every generated scene.</span>
        </div>
      </div>

      {resetsScript && (
        <div className="warn-strip">
          <Sparkles size={15} />
          <span>
            Changing your character rebuilds the script, scenes, edit and exports. Keep the same setup to continue where
            you left off.
          </span>
        </div>
      )}

      <div className="character-layout">
        <div className="character-form-col">
          <section className="card character-section">
            <div className="section-head-row">
              <div>
                <span className="eyebrow">01 · Identity</span>
                <h2 className="section-title">Choose a starting point</h2>
              </div>
              <div className="character-action-buttons">
                <button
                  type="button"
                  className="btn btn-sm btn-lime"
                  onClick={() => void chooseWithAI()}
                  disabled={suggesting || uploading || saving || !config.health.llm.configured}
                  title="Uses your configured Live AI text model; it does not generate an image or video."
                >
                  {suggesting ? (
                    <>
                      <span className="spinner spinner-sm" /> Choosing…
                    </>
                  ) : (
                    <>
                      <Sparkles size={15} /> Let AI choose
                    </>
                  )}
                </button>
                <button
                  type="button"
                  className={`btn btn-sm ${form.presetId === null && form.imageUrl ? 'btn-lime' : 'btn-dark'}`}
                  onClick={() => fileRef.current?.click()}
                  disabled={uploading || suggesting}
                >
                  {uploading ? (
                    <>
                      <span className="spinner spinner-sm" /> Uploading…
                    </>
                  ) : (
                    <>
                      <Upload size={15} /> Upload your own
                    </>
                  )}
                </button>
              </div>
            </div>

            <div className="preset-grid">
              {config.characters.map((preset) => {
                const active = form.presetId === preset.id;
                return (
                  <button
                    type="button"
                    key={preset.id}
                    className={`preset-card ${active ? 'is-active' : ''}`}
                    onClick={() => applyPreset(preset)}
                  >
                    <div className="preset-thumb">
                      <img src={preset.imageUrl} alt={preset.name} />
                      {active && (
                        <span className="preset-check">
                          <Check size={14} />
                        </span>
                      )}
                    </div>
                    <strong>{preset.name}</strong>
                    <span>{preset.role}</span>
                  </button>
                );
              })}
              <button
                type="button"
                className={`preset-card preset-upload ${form.presetId === null && form.imageUrl ? 'is-active' : ''} ${
                  dragging ? 'is-dragging' : ''
                }`}
                onClick={() => fileRef.current?.click()}
                onDragOver={(event) => {
                  event.preventDefault();
                  setDragging(true);
                }}
                onDragLeave={() => setDragging(false)}
                onDrop={(event) => {
                  event.preventDefault();
                  setDragging(false);
                  void uploadImage(event.dataTransfer.files?.[0]);
                }}
              >
                <div className="preset-thumb preset-thumb-upload">
                  {form.presetId === null && form.imageUrl ? (
                    <img src={form.imageUrl} alt="Your uploaded character" />
                  ) : (
                    <span className="upload-placeholder">
                      <ImagePlus size={22} />
                    </span>
                  )}
                </div>
                <strong>Your own</strong>
                <span>Drop an image or click to upload</span>
              </button>
            </div>
            <div className="character-ai-card">
              <p className="field-hint">
                AI casting uses one short request to your configured text model. It does not generate images or video.
                {!config.health.llm.configured && ' Live AI is not configured on this server.'}
              </p>
              {suggestionError && <div className="inline-error">{suggestionError}</div>}
              {suggestion && (
                <div className="character-ai-result">
                  <strong>
                    AI picked {suggestion.name}
                    {suggestion.kind === 'animal' ? ` · ${suggestion.species}` : ''}
                  </strong>
                  <p>{suggestion.reason}</p>
                  {suggestion.imagePrompt && (
                    <div className="character-flow-prompt">
                      <p className="field-hint">
                        Generate this reference image in Google Flow, then upload it above. Flow is not connected
                        directly to the Studio.
                      </p>
                      <textarea className="textarea" rows={4} readOnly value={suggestion.imagePrompt} />
                      <button type="button" className="btn btn-sm btn-dark" onClick={() => void copyImagePrompt()}>
                        <Copy size={14} /> Copy Flow prompt
                      </button>
                    </div>
                  )}
                </div>
              )}
            </div>
            <input
              ref={fileRef}
              type="file"
              accept="image/png,image/jpeg,image/webp"
              className="sr-only"
              onChange={(event) => {
                void uploadImage(event.target.files?.[0]);
                event.target.value = '';
              }}
            />
            <p className="field-hint">
              A clean, front-facing portrait works best. Uploaded images are resized locally and never leave this
              machine.
            </p>
          </section>

          <section className="card character-section">
            <div className="section-head-row">
              <div>
                <span className="eyebrow">02 · Profile</span>
                <h2 className="section-title">Name, role &amp; story</h2>
              </div>
              {activePreset && <span className="pill pill-dark">Preset · {activePreset.name}</span>}
            </div>
            <div className="form-grid">
              <label className="field">
                <span className="field-label">Character name</span>
                <input
                  className="input"
                  value={form.name}
                  maxLength={60}
                  placeholder="e.g. Atlas"
                  onChange={(event) => update({ name: event.target.value })}
                />
              </label>
              <label className="field">
                <span className="field-label">Role</span>
                <input
                  className="input"
                  value={form.role}
                  maxLength={100}
                  placeholder="On-camera AI host"
                  onChange={(event) => update({ role: event.target.value })}
                />
              </label>
              <label className="field field-full">
                <span className="field-label">Description</span>
                <textarea
                  className="textarea"
                  rows={3}
                  value={form.description}
                  maxLength={600}
                  placeholder="Who are they, how do they carry themselves, and what makes them credible on camera?"
                  onChange={(event) => update({ description: event.target.value })}
                />
              </label>
              <label className="field field-full">
                <span className="field-label">Appearance &amp; style</span>
                <input
                  className="input"
                  value={form.style}
                  maxLength={200}
                  placeholder="e.g. Minimal dark knitwear, soft rim light, cinematic portrait"
                  onChange={(event) => update({ style: event.target.value })}
                />
              </label>
              <label className="field field-full">
                <span className="field-label">Wardrobe</span>
                <input
                  className="input"
                  value={form.wardrobe}
                  maxLength={240}
                  placeholder="e.g. Charcoal overshirt, no logos, consistent in every scene"
                  onChange={(event) => update({ wardrobe: event.target.value })}
                />
              </label>
            </div>
          </section>

          <section className="card character-section">
            <div className="section-head-row">
              <div>
                <span className="eyebrow">03 · Presence</span>
                <h2 className="section-title">Expression, pose &amp; voice</h2>
              </div>
            </div>
            <div className="form-grid">
              <label className="field">
                <span className="field-label">Default expression</span>
                <input
                  className="input"
                  value={form.expression}
                  maxLength={32}
                  onChange={(event) => update({ expression: event.target.value })}
                />
                <div className="chip-row">
                  {EXPRESSIONS.map((item) => (
                    <button
                      type="button"
                      key={item}
                      className={`chip-btn ${form.expression === item ? 'is-active' : ''}`}
                      onClick={() => update({ expression: item })}
                    >
                      {item}
                    </button>
                  ))}
                </div>
              </label>
              <label className="field">
                <span className="field-label">Camera framing</span>
                <select
                  className="select"
                  value={form.framing}
                  onChange={(event) => update({ framing: event.target.value })}
                >
                  {FRAMINGS.map((item) => (
                    <option key={item} value={item}>
                      {item}
                    </option>
                  ))}
                </select>
                <span className="field-label field-label-spaced">Default pose</span>
                <input
                  className="input"
                  value={form.pose}
                  maxLength={40}
                  placeholder="Direct to camera"
                  onChange={(event) => update({ pose: event.target.value })}
                />
              </label>
              <label className="field">
                <span className="field-label">
                  <Mic size={13} /> Voiceover voice
                </span>
                <select
                  className="select"
                  value={form.voiceId}
                  onChange={(event) => {
                    setVoiceTouched(true);
                    update({ voiceId: event.target.value });
                  }}
                >
                  {config.voices.map((item) => (
                    <option key={item.id} value={item.id}>
                      {item.name} · {item.locale} · {item.tone}
                    </option>
                  ))}
                </select>
                <span className="field-hint">Used for the auto-generated narration in your final cut.</span>
              </label>
              <label className="field">
                <span className="field-label">
                  <Palette size={13} /> Signature accent
                </span>
                <div className="color-field">
                  <input
                    type="color"
                    value={accent}
                    onChange={(event) => update({ accent: event.target.value.toUpperCase() })}
                  />
                  <input
                    className="input"
                    value={form.accent}
                    maxLength={7}
                    onChange={(event) => update({ accent: event.target.value })}
                  />
                  <div className="palette-dots">
                    {(project.dna?.palette || []).map((color) => (
                      <button
                        type="button"
                        key={color}
                        title={color}
                        style={{ background: color }}
                        onClick={() => update({ accent: color })}
                      />
                    ))}
                  </div>
                </div>
              </label>
              <label className="field field-full">
                <span className="field-label">Personality traits (comma separated, up to 6)</span>
                <input
                  className="input"
                  value={form.traitsText}
                  placeholder="calm, precise, quietly funny"
                  onChange={(event) => update({ traitsText: event.target.value })}
                />
                {traits.length > 0 && (
                  <div className="chip-row">
                    {traits.map((trait) => (
                      <span className="tag" key={trait}>
                        {trait}
                      </span>
                    ))}
                  </div>
                )}
              </label>
            </div>
          </section>
        </div>

        <aside className="character-preview-col">
          <div className="card character-preview-card">
            <div className="character-preview-stage" style={{ background: `linear-gradient(160deg, ${accent}22, transparent 55%)` }}>
              {form.imageUrl ? (
                <img src={form.imageUrl} alt={form.name || 'Character preview'} className="character-preview-img" />
              ) : (
                <div className="character-preview-empty">
                  <ImagePlus size={30} />
                  <span>Pick a preset or upload a portrait to see your character card.</span>
                </div>
              )}
              <span className="character-preview-accent" style={{ background: accent }} />
            </div>
            <div className="character-preview-body">
              <span className="eyebrow">Character card</span>
              <h3 className="display">{form.name.trim() || 'Unnamed character'}</h3>
              <p className="character-preview-role">{form.role || CUSTOM_PRESET.role}</p>
              {form.description.trim() && <p className="character-preview-desc">{form.description}</p>}
              {traits.length > 0 && (
                <div className="chip-row">
                  {traits.map((trait) => (
                    <span className="tag" key={trait}>
                      {trait}
                    </span>
                  ))}
                </div>
              )}
              <dl className="character-preview-meta">
                <div>
                  <dt>Expression</dt>
                  <dd>{form.expression || 'Grounded'}</dd>
                </div>
                <div>
                  <dt>Framing</dt>
                  <dd>{form.framing}</dd>
                </div>
                <div>
                  <dt>Voice</dt>
                  <dd>{voice ? `${voice.name} · ${voice.locale}` : form.voiceId}</dd>
                </div>
                <div>
                  <dt>Consistency</dt>
                  <dd>Locked across all scenes</dd>
                </div>
              </dl>
            </div>
          </div>
          <div className="character-save-bar card">
            {error && <div className="inline-error">{error}</div>}
            <button
              type="button"
              className="btn btn-lime btn-lg btn-block"
              onClick={() => void save()}
              disabled={saving || uploading}
            >
              {saving ? (
                <>
                  <span className="spinner spinner-sm" /> Saving character…
                </>
              ) : (
                <>
                  Save &amp; write my script <ArrowRight size={18} />
                </>
              )}
            </button>
            <p className="field-hint centered">
              {initialSig && formSignature(form) === initialSig && project.character?.name
                ? 'No changes. Continuing keeps your existing script and media.'
                : 'Saving a changed character rebuilds the script and later steps.'}
            </p>
          </div>
        </aside>
      </div>
    </div>
  );
}
