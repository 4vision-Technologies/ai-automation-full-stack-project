# Origyn Studio — Flutter app

The mobile/tablet/desktop companion to the Origyn Studio web dashboard. It runs the
same eight-step content pipeline on-device, ships with a complete mock engine so
it works with zero configuration, and can switch to the live Node API from the
**System** tab.

```
Reference → DNA → Ideas → Character → Script → Scenes → Auto-edit → Export
```

## Run

```bash
cd mobile
flutter pub get
flutter run              # pick any connected device, emulator or Chrome
```

Requirements: Flutter 3.41+ (Dart 3.12+).

> **iOS simulator on iCloud-synced folders:** if the project lives under
> `~/Documents` (FileProvider-managed), macOS tags freshly built bundles with
> `FinderInfo` / `fileprovider` xattrs and ad-hoc codesign fails. Simulator
> code signing is therefore disabled in `ios/Podfile` + the `Flutter/*.xcconfig`
> files, and `build/` can safely point outside the synced folder (for example a
> symlink to `/tmp/origyn_build`). Device builds still sign normally.

| Command | What it does |
| --- | --- |
| `flutter run` | Launch on the selected device |
| `flutter test` | Widget smoke test (boot, tabs, open studio) |
| `flutter analyze` | Static analysis with the project's strict lints |
| `flutter build apk` / `flutter build web` | Release builds |

## Modes

- **Mockup · sample data (default)** — everything runs in-app: config, project
  library, the seven mock engines (Trend Discovery, Content DNA, AI Director,
  Character Consistency, AI Video Generation, Auto Video Editing, Platform
  Optimization) and the simulated render player. Projects are stored locally via
  `shared_preferences`, seeded with sample projects on first launch.
- **Live API** — open **System → Data source → Live API** and point the app at a
  running Origyn server (for example `http://localhost:8787`, or
  `http://10.0.2.2:8787` from the Android emulator). Every screen uses the same
  `StudioApi` contract as the web app.
- **Reset mock data** — restores the seeded sample workspace at any time.

## Project structure

```
lib/
  main.dart                  Entry point: SharedPreferences → SettingsProvider → OrigynApp
  app.dart                   MultiProvider wiring + named routes (/ , /new , /studio/:id)
  core/
    theme/                   AppColors, AppTheme, typography helpers
    utils/                   Formatters, error messages, id helpers
    widgets/                 Reusable UI kit (buttons, cards, fields, pills, grids,
                             image loading, scene frame, mock player, skeletons …)
  data/
    models/                  Plain Dart models with JSON (Project, Dna, Script,
                             Character, EditSettings, ExportRecord, AppConfig …)
    api/                     StudioApi contract + MockStudioApi + HttpStudioApi
    mock/
      presets/               Characters, platforms, backgrounds, theme presets
      engines/               Seven engine modules + registry metadata
      mock_store.dart        In-memory/local persistence for mock projects
  state/
    settings_provider.dart   API mode + base URL (persisted), builds the active API
    workspace_provider.dart  Config, project library, stats, create/delete/reset
    studio_provider.dart     Active project, step navigation, engine actions, jobs
  features/
    shell/                   HomeShell: sidebar (wide) or bottom nav (compact)
    dashboard/               Overview hero, stats, flow strip, signals
    projects/                Projects library, new project, project card
    characters/              Character library (presets, environments, voices)
    settings/                System: engine registry, runtime, API boundary, roadmap
    studio/
      studio_screen.dart     Studio host: top bar, progress rail, engine bar, step view
      steps/                 One file per pipeline step (01–08)
      widgets/               Step header/footer, reference form, rendered preview
```

## State management

State is handled with **Provider** (`ChangeNotifier` + `ChangeNotifierProxyProvider`):

- `SettingsProvider` owns the active `ApiMode` and server URL, persisted with
  `shared_preferences`, and exposes the matching `StudioApi` instance.
- `WorkspaceProvider` loads `/api/config` + projects for whichever API is active
  and handles project-level mutations. It resyncs automatically when settings
  change the API.
- `StudioProvider` owns the currently open project and all pipeline actions
  (analyze, pick idea, cast character, write script, produce frames, render
  draft, export), including background job polling.

Screens subscribe with `context.select` for the fields they need (for example
the studio shell selects `loading`, `project`, `step`, `actionError` and `busy`
separately) so frequent job-progress ticks only rebuild the widgets that show
them.

## Reuse & conventions

- All visual tokens live in `core/theme` (`AppColors`, `AppText`), and every
  screen is composed from the shared widgets in `core/widgets`
  (`AppButton`, `AppCard`, `AppPill`, `PageHeader`, `SectionHeading`,
  `ResponsiveGrid`, `StudioImage`, `IconAction`, …).
- Step widgets share one contract: `({required Project project, required AppConfig config})`.
- Layouts adapt across phone, tablet and desktop with `AppLayout` breakpoints
  (`useRail`, `isCompact`) and `ResponsiveGrid`.
- Strict `analysis_options.yaml`: strict casts, `prefer_final_locals`,
  single quotes, no `print`, `unawaited_futures`, unused imports as errors.

## Assets

- `assets/backgrounds/bg-1.jpg … bg-6.jpg` — cinematic backgrounds
- `assets/characters/atlas.png`, `maya.png`, `nova.png` — preset talent

Both folders are declared in `pubspec.yaml` and bundled with the app.
