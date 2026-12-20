import { Link, NavLink, Outlet } from 'react-router-dom';
import {
  FolderKanban,
  LayoutDashboard,
  Plus,
  SlidersHorizontal,
  Sparkles,
  UsersRound,
} from 'lucide-react';
import { useApp } from '../context';
import { Logo } from './Logo';

const NAV = [
  { to: '/', label: 'Overview', icon: LayoutDashboard, end: true, section: 'Workspace' },
  { to: '/projects', label: 'Projects', icon: FolderKanban, end: false, section: 'Workspace' },
  { to: '/characters', label: 'Characters', icon: UsersRound, end: false, section: 'Library' },
  { to: '/settings', label: 'System', icon: SlidersHorizontal, end: false, section: 'Library' },
];

export default function Layout() {
  const { config, configError } = useApp();
  const mode = config?.health.mode;

  return (
    <div className="app-shell">
      <aside className="sidebar">
        <div className="sidebar-top">
          <Logo />
          <Link to="/studio/new" className="btn btn-lime side-cta">
            <Plus size={17} strokeWidth={2.6} />
            New project
          </Link>
        </div>

        <nav className="side-nav" aria-label="Primary">
          <div className="side-section-label">Workspace</div>
          {NAV.filter((item) => item.section === 'Workspace').map((item) => (
            <NavLink
              key={item.to}
              to={item.to}
              end={item.end}
              className={({ isActive }) => `side-link ${isActive ? 'active' : ''}`}
            >
              <item.icon size={18} />
              <span>{item.label}</span>
            </NavLink>
          ))}
          <div className="side-section-label side-section-second">Library</div>
          {NAV.filter((item) => item.section === 'Library').map((item) => (
            <NavLink
              key={item.to}
              to={item.to}
              end={item.end}
              className={({ isActive }) => `side-link ${isActive ? 'active' : ''}`}
            >
              <item.icon size={18} />
              <span>{item.label}</span>
            </NavLink>
          ))}
        </nav>

        <div className="sidebar-bottom">
          <div className="mode-card">
            <div className="mode-card-head">
              <span className={`mode-dot ${mode === 'ai' ? 'live' : mode === 'mock' ? 'mock' : ''}`} />
              <span>{mode === 'ai' ? 'Live AI engine' : mode === 'mock' ? 'Mockup · sample data' : 'Demo intelligence'}</span>
              <Sparkles size={14} />
            </div>
            <p>
              {configError
                ? 'API offline. Start the server to reconnect.'
                : mode === 'ai'
                  ? `Connected to ${config?.health.llm.model}.`
                  : mode === 'mock'
                    ? 'Front-end mockup with mock models. Projects are saved in this browser.'
                    : 'Curated local engine. Add an LLM key for live reasoning.'}
            </p>
            <NavLink to="/settings" className="mode-link">
              System status →
            </NavLink>
          </div>
          <div className="sidebar-foot">4Vision Technologies · v0.1</div>
        </div>
      </aside>

      <main className="app-main">
        <Outlet />
      </main>
    </div>
  );
}
