import type { AppConfig, Project } from '../../types';

export interface StepProps {
  project: Project;
  config: AppConfig;
  onProject: (project: Project) => void;
  goTo: (step: string) => void;
}
