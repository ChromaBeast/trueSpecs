import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/theme.dart';
import '../../models/audit_models.dart';
import '../../widgets/widgets.dart';
import 'package:qr_flutter/qr_flutter.dart';

class ReportScreen extends StatefulWidget {
  final AuditResult auditResult;

  const ReportScreen({super.key, required this.auditResult});

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  bool _isGenerating = false;
  String? _reportUrl;
  String? _reportHash;

  @override
  void initState() {
    super.initState();
    _generateReport();
  }

  Future<void> _generateReport() async {
    setState(() {
      _isGenerating = true;
    });

    // Simulate report generation
    await Future.delayed(const Duration(seconds: 2));

    // Generate a mock hash for demo
    final jsonData = jsonEncode({
      'timestamp': widget.auditResult.timestamp.toIso8601String(),
      'cpu': widget.auditResult.cpu?.name,
      'ram': widget.auditResult.ram?.totalGB,
      'storage': widget.auditResult.storage?.healthStatus,
      'battery': widget.auditResult.battery?.wearLevelPct,
      'gpu': widget.auditResult.gpu?.gpus.map((g) => g.name).toList(),
    });

    final hash = jsonData.hashCode.toRadixString(16).padLeft(8, '0');

    setState(() {
      _isGenerating = false;
      _reportHash = hash;
      _reportUrl = 'https://truespecs.in/v/$hash';
    });
  }

  @override
  Widget build(BuildContext context) {
    final result = widget.auditResult;
    final isPassed =
        result.overallStatus.toLowerCase() != 'critical' &&
        result.overallStatus.toLowerCase() != 'fake';

    return Scaffold(
      backgroundColor: TrueSpecsTheme.bgDark,
      appBar: AppBar(
        title: const Text('Trust Certificate'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: _isGenerating
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: TrueSpecsTheme.primary),
                  SizedBox(height: 20),
                  Text(
                    'Generating certificate...',
                    style: TextStyle(color: TrueSpecsTheme.textSecondary),
                  ),
                ],
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(40),
              child: Center(
                child: Column(
                  children: [
                    // Certificate card
                    Container(
                      width: 500,
                      padding: const EdgeInsets.all(32),
                      decoration: BoxDecoration(
                        gradient: TrueSpecsTheme.cardGradient,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: isPassed
                              ? TrueSpecsTheme.healthGood.withValues(alpha: 0.5)
                              : TrueSpecsTheme.healthCritical.withValues(
                                  alpha: 0.5,
                                ),
                          width: 2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color:
                                (isPassed
                                        ? TrueSpecsTheme.healthGood
                                        : TrueSpecsTheme.healthCritical)
                                    .withValues(alpha: 0.2),
                            blurRadius: 30,
                            spreadRadius: 5,
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          // Status badge
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: isPassed
                                  ? TrueSpecsTheme.healthGood
                                  : TrueSpecsTheme.healthCritical,
                              borderRadius: BorderRadius.circular(30),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isPassed ? Icons.verified : Icons.warning,
                                  color: Colors.white,
                                  size: 24,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  isPassed ? 'PASSED' : 'ISSUES FOUND',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 1,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 30),
                          // Title
                          const Text(
                            'True-Specs Certificate',
                            style: TextStyle(
                              color: TrueSpecsTheme.textPrimary,
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Verified on ${_formatDate(result.timestamp)}',
                            style: const TextStyle(
                              color: TrueSpecsTheme.textMuted,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 30),
                          // QR Code
                          if (_reportUrl != null) ...[
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: QrImageView(
                                data: _reportUrl!,
                                version: QrVersions.auto,
                                size: 180,
                                backgroundColor: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Scan to verify',
                              style: TextStyle(
                                color: TrueSpecsTheme.textMuted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                          const SizedBox(height: 30),
                          // Specs summary
                          _SpecsSummary(result: result),
                          const SizedBox(height: 30),
                          // Hash
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: TrueSpecsTheme.bgDark,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              children: [
                                const Text(
                                  'Report Hash',
                                  style: TextStyle(
                                    color: TrueSpecsTheme.textMuted,
                                    fontSize: 11,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      _reportHash ?? '',
                                      style: const TextStyle(
                                        color: TrueSpecsTheme.accent,
                                        fontSize: 16,
                                        fontFamily: 'monospace',
                                        letterSpacing: 2,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    IconButton(
                                      icon: const Icon(
                                        Icons.copy,
                                        size: 16,
                                        color: TrueSpecsTheme.textMuted,
                                      ),
                                      onPressed: () {
                                        Clipboard.setData(
                                          ClipboardData(
                                            text: _reportHash ?? '',
                                          ),
                                        );
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text('Hash copied!'),
                                            duration: Duration(seconds: 1),
                                          ),
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 30),
                    // Action buttons
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        PrimaryButton(
                          text: 'Copy Link',
                          icon: Icons.link,
                          onPressed: () {
                            Clipboard.setData(
                              ClipboardData(text: _reportUrl ?? ''),
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Link copied to clipboard!'),
                                duration: Duration(seconds: 2),
                              ),
                            );
                          },
                        ),
                        const SizedBox(width: 16),
                        GlassCard(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 14,
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.picture_as_pdf,
                                color: TrueSpecsTheme.textSecondary,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              const Text(
                                'Download PDF',
                                style: TextStyle(
                                  color: TrueSpecsTheme.textSecondary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: TrueSpecsTheme.primary.withValues(
                                    alpha: 0.3,
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Text(
                                  '₹49',
                                  style: TextStyle(
                                    color: TrueSpecsTheme.primaryLight,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year} at ${date.hour}:${date.minute.toString().padLeft(2, '0')}';
  }
}

class _SpecsSummary extends StatelessWidget {
  final AuditResult result;

  const _SpecsSummary({required this.result});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: TrueSpecsTheme.bgDark.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SpecRow(
            icon: Icons.memory,
            label: 'CPU',
            value: result.cpu?.name ?? 'Unknown',
          ),
          const Divider(color: TrueSpecsTheme.bgCardHover, height: 24),
          _SpecRow(
            icon: Icons.sd_card,
            label: 'RAM',
            value:
                '${result.ram?.totalGB.toStringAsFixed(0) ?? 0} GB ${result.ram?.sticks.firstOrNull?.memoryType ?? ''}',
          ),
          const Divider(color: TrueSpecsTheme.bgCardHover, height: 24),
          _SpecRow(
            icon: Icons.storage,
            label: 'Storage',
            value: result.storage?.drives.firstOrNull?.model ?? 'Unknown',
            status: '${result.storage?.drives.firstOrNull?.healthScore ?? 0}%',
            statusColor: TrueSpecsTheme.healthColor(
              (result.storage?.drives.firstOrNull?.healthScore ?? 0) >= 80
                  ? 'Good'
                  : 'Warning',
            ),
          ),
          const Divider(color: TrueSpecsTheme.bgCardHover, height: 24),
          _SpecRow(
            icon: Icons.battery_charging_full,
            label: 'Battery',
            value: result.battery?.isPresent == true
                ? '${(100 - (result.battery?.wearLevelPct ?? 0)).toStringAsFixed(0)}% Health'
                : 'Not Present',
            status: result.battery?.isOEM == true ? 'OEM' : 'Non-OEM',
            statusColor: TrueSpecsTheme.healthColor(
              result.battery?.isOEM == true ? 'Good' : 'Warning',
            ),
          ),
          const Divider(color: TrueSpecsTheme.bgCardHover, height: 24),
          _SpecRow(
            icon: Icons.videogame_asset,
            label: 'GPU',
            value:
                result.gpu?.gpus
                    .where((g) => !g.isIntegrated)
                    .firstOrNull
                    ?.name ??
                result.gpu?.gpus.firstOrNull?.name ??
                'Unknown',
            status:
                result.gpu?.gpus
                    .where((g) => !g.isIntegrated)
                    .firstOrNull
                    ?.verificationStatus ??
                'Unknown',
            statusColor: TrueSpecsTheme.healthColor(
              result.gpu?.gpus
                      .where((g) => !g.isIntegrated)
                      .firstOrNull
                      ?.verificationStatus ??
                  'Unknown',
            ),
          ),
        ],
      ),
    );
  }
}

class _SpecRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String? status;
  final Color? statusColor;

  const _SpecRow({
    required this.icon,
    required this.label,
    required this.value,
    this.status,
    this.statusColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: TrueSpecsTheme.accent, size: 20),
        const SizedBox(width: 12),
        SizedBox(
          width: 60,
          child: Text(
            label,
            style: const TextStyle(
              color: TrueSpecsTheme.textMuted,
              fontSize: 12,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              color: TrueSpecsTheme.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (status != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: (statusColor ?? TrueSpecsTheme.textMuted).withValues(
                alpha: 0.2,
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              status!,
              style: TextStyle(
                color: statusColor ?? TrueSpecsTheme.textMuted,
                fontSize: 10,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    );
  }
}
