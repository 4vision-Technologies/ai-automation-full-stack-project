import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_field.dart';
import '../../../core/widgets/pills.dart';
import '../../../core/widgets/project_cover.dart';
import '../../../core/widgets/studio_image.dart';
import '../../../data/models/models.dart';

/// Project card used by the overview and the projects library: cover art with
/// stage/score badges, metadata row and a continue/open-exports action.
class ProjectCard extends StatefulWidget {
  const ProjectCard({
    super.key,
    required this.project,
    required this.deleting,
    required this.onDelete,
    required this.onOpen,
  });

  final ProjectSummary project;
  final bool deleting;
  final VoidCallback onDelete;

  /// Called with the step that should be opened for this project.
  final ValueChanged<StudioStep> onOpen;

  @override
  State<ProjectCard> createState() => _ProjectCardState();
}

class _ProjectCardState extends State<ProjectCard> {
  bool _confirming = false;

  ProjectSummary get _project => widget.project;

  @override
  Widget build(BuildContext context) {
    final project = _project;
    final creator = project.referenceCreator.trim();
    final niche = (project.niche ?? '').trim();
    final characterName = (project.characterName ?? '').trim();
    final palette = project.palette;
    final openExports = project.exportCount > 0 && project.nextStep == StudioStep.export;

    return AppCard(
      padding: EdgeInsets.zero,
      radius: 22,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ProjectCover(
            project: project,
            onTap: () => widget.onOpen(project.nextStep),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${creator.isEmpty ? 'Untitled reference' : creator} · ${niche.isEmpty ? 'Awaiting analysis' : niche}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.body(size: 12.5, color: AppColors.muted, height: 1.35),
                          ),
                          const SizedBox(height: 3),
                          InkWell(
                            onTap: () => widget.onOpen(project.nextStep),
                            borderRadius: BorderRadius.circular(6),
                            child: Text(
                              project.title.trim().isEmpty ? 'Untitled project' : project.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.serif(size: 21, weight: FontWeight.w600, height: 1.18),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (_confirming)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AppButton(
                            label: widget.deleting ? 'Deleting…' : 'Delete',
                            tone: AppButtonTone.danger,
                            small: true,
                            onPressed: widget.deleting ? null : widget.onDelete,
                          ),
                          const SizedBox(width: 6),
                          AppButton(
                            label: 'Keep',
                            tone: AppButtonTone.ghost,
                            small: true,
                            onPressed: () => setState(() => _confirming = false),
                          ),
                        ],
                      )
                    else
                      IconAction(
                        icon: Icons.delete_outline_rounded,
                        danger: true,
                        tooltip: 'Delete project',
                        onPressed: () => setState(() => _confirming = true),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 14,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _MetaItem(icon: Icons.movie_creation_outlined, label: '${project.sceneCount} scenes'),
                    _MetaItem(
                      icon: Icons.schedule_rounded,
                      label: project.duration > 0 ? formatTime(project.duration) : '—',
                    ),
                    _MetaItem(icon: Icons.layers_rounded, label: '${project.exportCount} exports'),
                    Text(
                      formatRelative(project.updatedAt),
                      style: AppText.body(size: 12, color: AppColors.muted2, height: 1.2),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    CharacterAvatar(
                      size: 30,
                      accent: palette != null && palette.isNotEmpty ? palette.first : null,
                      character: Character(
                        name: characterName.isEmpty ? (creator.isEmpty ? 'Origyn' : creator) : characterName,
                        imageUrl: project.characterImage,
                        accent: palette != null && palette.isNotEmpty ? palette.first : null,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        characterName.isNotEmpty ? 'Starring $characterName' : 'Character not cast yet',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.body(size: 12.5, color: AppColors.muted, height: 1.2),
                      ),
                    ),
                    const SizedBox(width: 8),
                    AppButton(
                      label: openExports ? 'Open exports' : 'Continue',
                      tone: AppButtonTone.dark,
                      small: true,
                      trailingIcon: Icons.arrow_forward_rounded,
                      onPressed: () => widget.onOpen(openExports ? StudioStep.export : project.nextStep),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProjectCover extends StatelessWidget {
  const _ProjectCover({required this.project, required this.onTap});

  final ProjectSummary project;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final stageLabel = project.nextStep == StudioStep.export && project.exportCount > 0
        ? 'Exported'
        : 'Next · ${project.nextStep.label}';
    final score = project.score ?? 0;

    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ProjectCover(project: project, borderRadius: 0),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0, 0.38, 1],
                colors: [Color(0x61000000), Color(0x00000000), Color(0xB8000000)],
              ),
            ),
          ),
          Positioned(
            left: 14,
            top: 14,
            child: _CoverBadge(child: Text(platformLabel(project.referencePlatform), style: _badgeStyle)),
          ),
          Positioned(
            left: 14,
            bottom: 14,
            child: _CoverBadge(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const ModeDot(color: AppColors.lime, size: 6),
                  const SizedBox(width: 7),
                  Text(stageLabel, style: _badgeStyle),
                ],
              ),
            ),
          ),
          if (score > 0)
            Positioned(
              right: 14,
              bottom: 14,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: const Color(0xFF090A0C).withValues(alpha: 0.74),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.line),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$score',
                      style: AppText.serif(size: 23, weight: FontWeight.w700, color: AppColors.lime, height: 1),
                    ),
                    const SizedBox(width: 7),
                    Text(
                      'DNA SCORE',
                      style: AppText.mono(size: 9.5, color: AppColors.textSoft, weight: FontWeight.w700, letterSpacing: 1.0),
                    ),
                  ],
                ),
              ),
            ),
          Positioned.fill(
            child: Material(
              color: Colors.transparent,
              child: InkWell(onTap: onTap),
            ),
          ),
        ],
      ),
    );
  }

  static final TextStyle _badgeStyle = AppText.body(
    size: 11,
    color: AppColors.text,
    weight: FontWeight.w700,
    height: 1.1,
  );
}

class _CoverBadge extends StatelessWidget {
  const _CoverBadge({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF090A0C).withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.lineStrong),
      ),
      child: child,
    );
  }
}

class _MetaItem extends StatelessWidget {
  const _MetaItem({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppColors.muted2),
        const SizedBox(width: 5),
        Text(label, style: AppText.body(size: 12, color: AppColors.muted, height: 1.2)),
      ],
    );
  }
}
