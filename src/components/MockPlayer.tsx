import { useEffect, useMemo, useRef, useState } from 'react';
import type { CSSProperties } from 'react';
import { Pause, Play, RotateCcw } from 'lucide-react';
import { formatTime, frameUrl } from '../api';
import type { EditSettings, Project } from '../types';

interface MockPlayerProps {
  project: Project;
  aspect?: string;
  settings?: EditSettings;
  autoPlay?: boolean;
  style?: CSSProperties;
}

const MOTION_CLASS: Record<string, string> = {
  in: 'push-in',
  out: 'pull-out',
  'pan-left': 'pan-left',
  'pan-right': 'pan-right',
};

function previewSize(aspect: string) {
  if (aspect === '16:9') return { w: 960, h: 540 };
  if (aspect === '1:1') return { w: 640, h: 640 };
  return { w: 540, h: 960 };
}

/**
 * Simulated video player for mock mode.
 *
 * Steps through the storyboard scene by scene, painting each frame with the
 * client-side frame renderer and adding Ken Burns motion in CSS. It stands in
 * for the <video> element until the real render pipeline is connected.
 */
export default function MockPlayer({ project, aspect = '9:16', settings, autoPlay = false, style }: MockPlayerProps) {
  const scenes = useMemo(() => project.script?.scenes || [], [project.script?.scenes]);
  const effective: Partial<EditSettings> = settings || project.edit?.settings || {};

  const timeline = useMemo(() => {
    let acc = 0;
    const marks = scenes.map((scene) => {
      const duration = Math.max(0.8, Number(scene.duration) || 4);
      const start = acc;
      acc += duration;
      return { start, end: acc, duration };
    });
    return { marks, total: acc };
  }, [scenes]);
  const total = timeline.total;

  const [time, setTime] = useState(0);
  const [playing, setPlaying] = useState(Boolean(autoPlay && total > 0));
  const timeRef = useRef(0);

  useEffect(() => {
    if (!playing || total <= 0) return;
    let last = performance.now();
    const timer = window.setInterval(() => {
      const now = performance.now();
      const delta = (now - last) / 1000;
      last = now;
      const next = (timeRef.current + delta) % total;
      timeRef.current = next;
      setTime(next);
    }, 90);
    return () => window.clearInterval(timer);
  }, [playing, total]);

  useEffect(() => {
    if (timeRef.current > total) {
      timeRef.current = 0;
      setTime(0);
    }
  }, [total]);

  const seek = (next: number) => {
    const clamped = Math.max(0, Math.min(total, next));
    timeRef.current = clamped;
    setTime(clamped);
  };

  const toggle = () => {
    if (!total) return;
    if (!playing && timeRef.current >= total - 0.05) seek(0);
    setPlaying((value) => !value);
  };

  const activeIndex = useMemo(() => {
    if (!timeline.marks.length) return 0;
    const index = timeline.marks.findIndex((mark) => time < mark.end - 0.001);
    return index === -1 ? timeline.marks.length - 1 : index;
  }, [timeline, time]);

  const scene = scenes[activeIndex];
  const dims = previewSize(aspect);
  const src = scene
    ? frameUrl(project, scene, {
        aspect,
        w: dims.w,
        h: dims.h,
        captions: effective.captions ?? true,
        grade: effective.colorGrade,
      })
    : '';
  const motion = MOTION_CLASS[scene?.motion || 'in'] || 'push-in';
  const sceneDuration = timeline.marks[activeIndex]?.duration || 4;
  const aspectClass = aspect.replace(':', '-');

  return (
    <div className={`mock-player aspect-${aspectClass} ${playing ? 'is-playing' : 'is-paused'}`} style={style}>
      {scene ? (
        <img
          key={scene.id}
          className={`mock-player-frame mock-motion motion-${motion} ${effective.motion === 'subtle' ? 'is-subtle' : ''}`}
          src={src}
          alt={`Scene ${activeIndex + 1}: ${scene.label}`}
          style={{ animationDuration: `${Math.min(20, sceneDuration + 0.4)}s` }}
          draggable={false}
        />
      ) : (
        <div className="mock-player-empty">No scenes to preview</div>
      )}

      <span className="mock-player-badge">Simulated preview</span>
      {scene && (
        <span className="mock-player-scene">
          Scene {String(activeIndex + 1).padStart(2, '0')} · {scene.label}
        </span>
      )}

      <button type="button" className="mock-player-hit" onClick={toggle} aria-label={playing ? 'Pause preview' : 'Play preview'}>
        {!playing && (
          <span className="mock-player-bigplay">
            <Play size={26} fill="currentColor" />
          </span>
        )}
      </button>

      <div className="mock-player-bar">
        <button type="button" className="mock-player-btn" onClick={toggle} aria-label={playing ? 'Pause' : 'Play'}>
          {playing ? <Pause size={15} fill="currentColor" /> : <Play size={15} fill="currentColor" />}
        </button>
        <button
          type="button"
          className="mock-player-btn"
          onClick={() => {
            seek(0);
            setPlaying(false);
          }}
          aria-label="Restart preview"
        >
          <RotateCcw size={14} />
        </button>
        <span className="mock-player-time">
          {formatTime(time)} / {formatTime(total)}
        </span>
        <input
          className="mock-player-range"
          type="range"
          min={0}
          max={Math.max(total, 0.1)}
          step={0.05}
          value={Math.min(time, total)}
          onChange={(event) => seek(Number(event.target.value))}
          aria-label="Seek preview"
          style={{ '--progress': `${total ? (time / total) * 100 : 0}%` } as CSSProperties}
        />
      </div>
    </div>
  );
}
