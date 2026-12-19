import { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState } from 'react';
import type { ReactNode } from 'react';
import { AlertTriangle, CheckCircle2, Info, X } from 'lucide-react';
import { api, IS_MOCK } from './api';
import { preloadFrameAssets } from './mock/frames';
import type { AppConfig } from './types';

type ToastTone = 'success' | 'error' | 'info';

interface ToastItem {
  id: number;
  message: string;
  tone: ToastTone;
}

interface AppContextValue {
  config: AppConfig | null;
  configError: string | null;
  refreshConfig: () => Promise<void>;
  toast: (message: string, tone?: ToastTone) => void;
}

const AppContext = createContext<AppContextValue | null>(null);

export function AppProvider({ children }: { children: ReactNode }) {
  const [config, setConfig] = useState<AppConfig | null>(null);
  const [configError, setConfigError] = useState<string | null>(null);
  const [assetsReady, setAssetsReady] = useState(!IS_MOCK);
  const [toasts, setToasts] = useState<ToastItem[]>([]);
  const counter = useRef(1);

  const refreshConfig = useCallback(async () => {
    try {
      if (IS_MOCK) {
        // Make sure backgrounds and character art are decoded before any
        // canvas-rendered frame or cover asks for them.
        await preloadFrameAssets();
        setAssetsReady(true);
      }
      const data = await api.getConfig();
      setConfig(data);
      setConfigError(null);
    } catch (error) {
      setAssetsReady(true);
      setConfigError(error instanceof Error ? error.message : 'Could not load studio configuration');
    }
  }, []);

  useEffect(() => {
    refreshConfig();
  }, [refreshConfig]);

  const dismiss = useCallback((id: number) => {
    setToasts((current) => current.filter((item) => item.id !== id));
  }, []);

  const toast = useCallback(
    (message: string, tone: ToastTone = 'success') => {
      const id = counter.current++;
      setToasts((current) => [...current.slice(-3), { id, message, tone }]);
      window.setTimeout(() => dismiss(id), 4600);
    },
    [dismiss]
  );

  const value = useMemo(
    () => ({ config, configError, refreshConfig, toast }),
    [config, configError, refreshConfig, toast]
  );

  return (
    <AppContext.Provider value={value}>
      {assetsReady ? (
        children
      ) : (
        <div className="app-boot">
          <span className="spinner" />
          <span>Preparing mock studio…</span>
        </div>
      )}
      <div className="toast-stack" aria-live="polite">
        {toasts.map((item) => (
          <div key={item.id} className={`toast toast-${item.tone}`}>
            {item.tone === 'success' && <CheckCircle2 size={18} />}
            {item.tone === 'error' && <AlertTriangle size={18} />}
            {item.tone === 'info' && <Info size={18} />}
            <span>{item.message}</span>
            <button type="button" className="toast-close" onClick={() => dismiss(item.id)} aria-label="Dismiss">
              <X size={14} />
            </button>
          </div>
        ))}
      </div>
    </AppContext.Provider>
  );
}

export function useApp() {
  const context = useContext(AppContext);
  if (!context) throw new Error('useApp must be used inside AppProvider');
  return context;
}
