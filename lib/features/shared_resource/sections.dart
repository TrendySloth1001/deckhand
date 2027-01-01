import 'package:flutter/material.dart';

import '../../ui/ui.dart';
import 'resource_ref.dart';

// Signatures agreed between sections. The bodies are written by the shared resource section's owner.
// Each returns content for an AppPage's children, except RuntimeLogsView, which fills a page body.

class EnvVarsSection extends StatelessWidget {
  const EnvVarsSection(this.resource, {super.key});
  final ResourceRef resource;
  @override
  Widget build(BuildContext context) => const SkeletonList();
}

class StoragesSection extends StatelessWidget {
  const StoragesSection(this.resource, {super.key});
  final ResourceRef resource;
  @override
  Widget build(BuildContext context) => const SkeletonList();
}

class ScheduledTasksSection extends StatelessWidget {
  const ScheduledTasksSection(this.resource, {super.key});
  final ResourceRef resource;
  @override
  Widget build(BuildContext context) => const SkeletonList();
}

class TagsSection extends StatelessWidget {
  const TagsSection(this.resource, {super.key});
  final ResourceRef resource;
  @override
  Widget build(BuildContext context) => const SkeletonList();
}

/// Move to another environment, clone, and migrate to another server.
class ResourceOperationsSection extends StatelessWidget {
  const ResourceOperationsSection(this.resource, {super.key});
  final ResourceRef resource;
  @override
  Widget build(BuildContext context) => const SkeletonList();
}

/// Delete, with choices for volumes, networks and configuration. Goes back once deleted.
class DangerSection extends StatelessWidget {
  const DangerSection(this.resource, {super.key});
  final ResourceRef resource;
  @override
  Widget build(BuildContext context) => const SkeletonList();
}

/// Live container logs with search, line count, pause, wrap, copy and share.
class RuntimeLogsView extends StatelessWidget {
  const RuntimeLogsView(this.resource, {super.key, this.subPath, this.containerName});
  final ResourceRef resource;

  /// For a part of a service, for example `applications/{uuid}`.
  final String? subPath;
  final String? containerName;
  @override
  Widget build(BuildContext context) => const LogView(lines: []);
}

/// Live usage for this resource's containers over SSH, and buttons to open a terminal in one.
class ContainersSection extends StatelessWidget {
  const ContainersSection(this.resource, {super.key});
  final ResourceRef resource;
  @override
  Widget build(BuildContext context) => const SkeletonList();
}
