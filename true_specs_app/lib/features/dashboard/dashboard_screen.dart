import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'dashboard_controller.dart';

class DashboardScreen extends GetView<DashboardController> {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);

    return Scaffold(
      backgroundColor: theme.colorScheme.background,
      body: Obx(() {
        if (controller.isLoading.value) {
          return _buildLoadingView(context);
        } else if (controller.auditResult.value != null) {
          return _buildResultsView(context);
        } else {
          return _buildWelcomeView(context);
        }
      }),
    );
  }

  Widget _buildWelcomeView(BuildContext context) {
    final theme = ShadTheme.of(context);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(48),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Logo
            Icon(
              LucideIcons.shieldCheck,
              size: 72,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 24),
            Text(
              'True-Specs',
              style: theme.textTheme.h1.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -1,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Hardware Auditor',
              style: theme.textTheme.muted.copyWith(
                fontSize: 16,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 48),
            // Feature badges
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ShadBadge(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.shield,
                        size: 14,
                        color: theme.colorScheme.primaryForeground,
                      ),
                      const SizedBox(width: 6),
                      const Text('Anti-Fraud'),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                ShadBadge.secondary(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.scan,
                        size: 14,
                        color: theme.colorScheme.secondaryForeground,
                      ),
                      const SizedBox(width: 6),
                      const Text('Deep Scan'),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                ShadBadge.outline(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.qrCode,
                        size: 14,
                        color: theme.colorScheme.foreground,
                      ),
                      const SizedBox(width: 6),
                      const Text('Trust Report'),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 64),
            // Start button
            ShadButton(
              size: ShadButtonSize.lg,
              onPressed: controller.startAudit,
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(LucideIcons.play, size: 18),
                  SizedBox(width: 8),
                  Text('Start Hardware Audit'),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Requires Administrator privileges',
              style: theme.textTheme.muted,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingView(BuildContext context) {
    final theme = ShadTheme.of(context);

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 48,
            height: 48,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 32),
          Obx(
            () => Text(
              controller.loadingMessage.value,
              style: theme.textTheme.h4,
            ),
          ),
          const SizedBox(height: 8),
          Text('Scanning hardware components...', style: theme.textTheme.muted),
          const SizedBox(height: 24),
          SizedBox(width: 300, child: ShadProgress(value: 0.6)),
        ],
      ),
    );
  }

  Widget _buildResultsView(BuildContext context) {
    final theme = ShadTheme.of(context);

    return Row(
      children: [
        // Sidebar
        Container(
          width: 280,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: theme.colorScheme.card,
            border: Border(right: BorderSide(color: theme.colorScheme.border)),
          ),
          child: Column(
            children: [
              // Logo
              Row(
                children: [
                  Image.asset(
                    'assets/images/logo.png',
                    width: 32,
                    height: 32,
                  ),
                  const SizedBox(width: 10),
                  Text('True Specs', style: theme.textTheme.h4),
                ],
              ),
              const SizedBox(height: 48),
              // Health score
              _buildHealthScore(context),
              const SizedBox(height: 32),
              // Quick stats
              _buildQuickStats(context),
              const Spacer(),
              // Actions
              ShadButton(
                width: double.infinity,
                onPressed: () {},
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(LucideIcons.fileText, size: 16),
                    SizedBox(width: 8),
                    Text('Generate Report'),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Obx(
                () => ShadButton.secondary(
                  width: double.infinity,
                  onPressed: controller.isBenchmarkRunning.value
                      ? null
                      : controller.runBenchmark,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (controller.isBenchmarkRunning.value)
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else
                        const Icon(LucideIcons.gamepad, size: 16),
                      const SizedBox(width: 8),
                      Text(
                        controller.isBenchmarkRunning.value
                            ? 'Running...'
                            : 'Run Benchmark',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              // Storage Benchmark Size
              Obx(
                () => ShadSelect<double>(
                  placeholder: const Text('Test Size'),
                  initialValue: controller.selectedStorageSizeGB.value,
                  onChanged: (val) {
                    if (val != null) {
                      controller.selectedStorageSizeGB.value = val;
                    }
                  },
                  options: const [
                    ShadOption(value: 1.0, child: Text('1 GB')),
                    ShadOption(value: 4.0, child: Text('4 GB')),
                    ShadOption(value: 8.0, child: Text('8 GB')),
                    ShadOption(value: 16.0, child: Text('16 GB')),
                  ],
                  selectedOptionBuilder: (context, value) =>
                      Text('Size: ${value.toInt()} GB'),
                ),
              ),
              const SizedBox(height: 8),
              Obx(
                () => ShadButton.secondary(
                  width: double.infinity,
                  onPressed: controller.isStorageBenchmarkRunning.value
                      ? null
                      : controller.runStorageBenchmark,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (controller.isStorageBenchmarkRunning.value)
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else
                        const Icon(LucideIcons.hardDrive, size: 16),
                      const SizedBox(width: 8),
                      Text(
                        controller.isStorageBenchmarkRunning.value
                            ? 'Testing...'
                            : 'Run Storage Test',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              ShadButton.outline(
                width: double.infinity,
                onPressed: controller.startAudit,
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(LucideIcons.refreshCw, size: 16),
                    SizedBox(width: 8),
                    Text('Run Again'),
                  ],
                ),
              ),
            ],
          ),
        ),
        // Main content
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Padding(
                padding: const EdgeInsets.all(24),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Hardware Analysis', style: theme.textTheme.h3),
                        const SizedBox(height: 4),
                        Text(
                          'Detailed breakdown of all components',
                          style: theme.textTheme.muted,
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        ShadButton.ghost(
                          size: ShadButtonSize.sm,
                          onPressed: () {},
                          child: const Icon(LucideIcons.share2, size: 18),
                        ),
                        const SizedBox(width: 8),
                        ShadButton.ghost(
                          size: ShadButtonSize.sm,
                          onPressed: () {},
                          child: const Icon(LucideIcons.download, size: 18),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              // Component list (table style)
              Expanded(child: Obx(() => _buildComponentTable(context))),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHealthScore(BuildContext context) {
    final theme = ShadTheme.of(context);
    final health = controller.overallHealth;

    return ShadCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Text('Overall Health', style: theme.textTheme.muted),
          const SizedBox(height: 16),
          Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 120,
                height: 120,
                child: CircularProgressIndicator(
                  value: health / 100,
                  strokeWidth: 10,
                  backgroundColor: theme.colorScheme.muted,
                  color: health >= 80
                      ? Colors.green
                      : health >= 50
                      ? Colors.orange
                      : Colors.red,
                ),
              ),
              Text(
                '${health.toInt()}%',
                style: theme.textTheme.h2.copyWith(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ShadBadge(
            child: Text(
              health >= 90
                  ? 'Excellent'
                  : health >= 75
                  ? 'Good'
                  : health >= 50
                  ? 'Fair'
                  : 'Warning',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickStats(BuildContext context) {
    return Column(
      children: [
        _QuickStatRow(
          icon: Icons.check_circle_rounded,
          label: 'Components',
          value: '6/6 Verified',
          color: Colors.green,
        ),
        const SizedBox(height: 12),
        Obx(
          () => _QuickStatRow(
            icon: controller.hasWarnings
                ? Icons.warning_rounded
                : LucideIcons.shieldCheck,
            label: 'Fraud Detection',
            value: controller.hasWarnings ? 'Issues Found' : 'Passed',
            color: controller.hasWarnings ? Colors.orange : Colors.green,
          ),
        ),
      ],
    );
  }

  Widget _buildComponentTable(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      children: [
        // CPU
        _ComponentRow(
          icon: LucideIcons.cpu,
          title: 'Processor',
          name: controller.cpuName,
          status: 'Verified',
          statusColor: Colors.green,
          details: [
            ('Cores', controller.cpuCores),
            ('Speed', controller.cpuSpeed),
          ],
        ),
        const SizedBox(height: 12),

        // RAM
        _ComponentRow(
          icon: LucideIcons.memoryStick,
          title: 'Memory',
          name: controller.ramSize,
          status: controller.ramMismatched ? 'Mismatched' : 'Good',
          statusColor: controller.ramMismatched ? Colors.orange : Colors.green,
          details: [
            ('Type', controller.ramType),
            ('Speed', controller.ramSpeed),
          ],
        ),
        const SizedBox(height: 12),

        // Storage drives (multiple)
        ...controller.allDrives.asMap().entries.map((entry) {
          final index = entry.key;
          final drive = entry.value;
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _ComponentRow(
              icon: LucideIcons.hardDrive,
              title: controller.driveCount > 1
                  ? 'Storage ${index + 1}'
                  : 'Storage',
              name: drive.model,
              status: drive.healthScore >= 80
                  ? 'Good'
                  : drive.healthScore >= 50
                  ? 'Fair'
                  : 'Warning',
              statusColor: drive.healthScore >= 80
                  ? Colors.green
                  : drive.healthScore >= 50
                  ? Colors.orange
                  : Colors.red,
              details: [
                ('Health', '${drive.healthScore}%'),
                ('Size', '${drive.sizeGB.toStringAsFixed(0)} GB'),
                ('Type', drive.mediaType),
                ('Power-On', '${drive.powerOnDays} days'),
                if (drive.seqReadSpeedMBps != null)
                  (
                    'Seq Read',
                    '${drive.seqReadSpeedMBps!.toStringAsFixed(0)} MB/s',
                  ),
                if (drive.seqWriteSpeedMBps != null)
                  (
                    'Seq Write',
                    '${drive.seqWriteSpeedMBps!.toStringAsFixed(0)} MB/s',
                  ),
                if (drive.randReadSpeedMBps != null)
                  (
                    'Rnd Read',
                    '${drive.randReadSpeedMBps!.toStringAsFixed(1)} MB/s',
                  ),
                if (drive.randWriteSpeedMBps != null)
                  (
                    'Rnd Write',
                    '${drive.randWriteSpeedMBps!.toStringAsFixed(1)} MB/s',
                  ),
              ],
            ),
          );
        }),

        // Battery
        _ComponentRow(
          icon: LucideIcons.battery,
          title: 'Battery',
          name: '${controller.batteryHealth}% Health',
          status: controller.batteryIsOEM ? 'OEM' : 'Non-OEM',
          statusColor: controller.batteryIsOEM ? Colors.green : Colors.orange,
          details: [
            (
              'Design Capacity',
              '${controller.batteryDesignCapacity.toStringAsFixed(1)} Wh',
            ),
            (
              'Current Capacity',
              '${controller.batteryCurrentCapacity.toStringAsFixed(1)} Wh',
            ),
            ('Wear Level', '${controller.batteryWear.toStringAsFixed(1)}%'),
          ],
        ),
        const SizedBox(height: 12),

        // GPU
        _ComponentRow(
          icon: LucideIcons.gamepad,
          title: 'Graphics',
          name: controller.gpuName,
          status: controller.gpuStatus,
          statusColor: controller.gpuStatus == 'VERIFIED'
              ? Colors.green
              : Colors.orange,
          details: [
            ('VRAM', controller.gpuVram),
            ('Driver', controller.gpuDriver),
            if (controller.gpuBenchmarkScore > 0)
              (
                'Benchmark',
                '${controller.gpuBenchmarkScore}${controller.gpuExpectedScore > 0 ? ' (Expected: ${controller.gpuExpectedScore})' : ''}',
              ),
          ],
        ),
        const SizedBox(height: 12),

        // Display
        _ComponentRow(
          icon: LucideIcons.monitor,
          title: 'Display',
          name: controller.displayResolution,
          status: 'Good',
          statusColor: Colors.green,
          details: [('Refresh Rate', '${controller.displayRefresh}Hz')],
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _QuickStatRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _QuickStatRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.muted.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.muted.copyWith(fontSize: 11),
                ),
                Text(
                  value,
                  style: TextStyle(color: color, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ComponentRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String name;
  final String status;
  final Color statusColor;
  final List<(String, String)> details;

  const _ComponentRow({
    required this.icon,
    required this.title,
    required this.name,
    required this.status,
    required this.statusColor,
    required this.details,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);

    return ShadCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Icon
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 24, color: theme.colorScheme.primary),
          ),
          const SizedBox(width: 16),
          // Info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.muted.copyWith(fontSize: 12),
                    ),
                    ShadBadge(
                      child: Text(status, style: const TextStyle(fontSize: 11)),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  name,
                  style: theme.textTheme.p.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 2,
                ),
                const SizedBox(height: 12),
                // Details in a wrap
                Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  children: details
                      .map((d) => _DetailChip(label: d.$1, value: d.$2))
                      .toList(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailChip extends StatelessWidget {
  final String label;
  final String value;

  const _DetailChip({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('$label: ', style: theme.textTheme.muted.copyWith(fontSize: 12)),
        Text(
          value,
          style: theme.textTheme.p.copyWith(
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
