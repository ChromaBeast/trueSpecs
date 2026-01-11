import 'package:flutter/material.dart';
import '../../core/theme/theme.dart';
import '../../core/services/go_bridge_service.dart';
import '../../widgets/widgets.dart';

class BenchmarkScreen extends StatefulWidget {
  const BenchmarkScreen({super.key});

  @override
  State<BenchmarkScreen> createState() => _BenchmarkScreenState();
}

class _BenchmarkScreenState extends State<BenchmarkScreen>
    with SingleTickerProviderStateMixin {
  bool _isRunning = false;
  double _progress = 0;
  String _status = 'Ready to benchmark';
  Map<String, dynamic>? _results;
  late AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _runBenchmark() async {
    setState(() {
      _isRunning = true;
      _progress = 0;
      _results = null;
      _status = 'Initializing GPU...';
    });

    // Simulate progress for the 10-second benchmark
    final progressTimer = Stream.periodic(
      const Duration(milliseconds: 100),
      (i) => i,
    ).take(100);

    final progressSub = progressTimer.listen((i) {
      if (mounted) {
        setState(() {
          _progress = i / 100;
          if (i < 10) {
            _status = 'Initializing GPU...';
          } else if (i < 30) {
            _status = 'Loading compute shader...';
          } else if (i < 90) {
            _status = 'Running matrix multiplication...';
          } else {
            _status = 'Calculating score...';
          }
        });
      }
    });

    try {
      if (goBridge.isRunning) {
        final result = await goBridge.runGPUBenchmark();
        setState(() {
          _results = result;
        });
      } else {
        // Demo results
        await Future.delayed(const Duration(seconds: 10));
        setState(() {
          _results = {
            'results': [
              {
                'name': 'NVIDIA GeForce RTX 3060 Laptop GPU',
                'score': 7542,
                'expectedScore': 8000,
                'verification': 'VERIFIED',
                'percentOfExpected': 94.3,
              },
            ],
            'duration': '10s',
            'testType': 'Matrix Multiplication (FP32)',
          };
        });
      }
    } catch (e) {
      setState(() {
        _status = 'Error: $e';
      });
    } finally {
      progressSub.cancel();
      setState(() {
        _isRunning = false;
        _progress = 1;
        _status = 'Benchmark complete';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TrueSpecsTheme.bgDark,
      appBar: AppBar(
        title: const Text('GPU Benchmark'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(40),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Benchmark visualization
              AnimatedBuilder(
                animation: _pulseController,
                builder: (context, child) {
                  return Container(
                    width: 200,
                    height: 200,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: _isRunning
                          ? RadialGradient(
                              colors: [
                                TrueSpecsTheme.accent.withValues(
                                  alpha: 0.3 + _pulseController.value * 0.2,
                                ),
                                TrueSpecsTheme.bgCard,
                              ],
                            )
                          : null,
                      color: _isRunning ? null : TrueSpecsTheme.bgCard,
                      border: Border.all(
                        color: _isRunning
                            ? TrueSpecsTheme.accent
                            : TrueSpecsTheme.bgCardHover,
                        width: 3,
                      ),
                    ),
                    child: Center(
                      child: _isRunning
                          ? Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${(_progress * 100).toInt()}%',
                                  style: const TextStyle(
                                    color: TrueSpecsTheme.accent,
                                    fontSize: 48,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const Text(
                                  'Running...',
                                  style: TextStyle(
                                    color: TrueSpecsTheme.textSecondary,
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            )
                          : _results != null
                          ? _buildScoreDisplay()
                          : const Icon(
                              Icons.speed,
                              color: TrueSpecsTheme.textMuted,
                              size: 60,
                            ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 30),
              // Status text
              Text(
                _status,
                style: const TextStyle(
                  color: TrueSpecsTheme.textSecondary,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 20),
              // Progress bar
              if (_isRunning)
                SizedBox(
                  width: 300,
                  child: AnimatedProgress(
                    progress: _progress,
                    showPercentage: false,
                    height: 6,
                  ),
                ),
              const SizedBox(height: 40),
              // Results
              if (_results != null) _buildResultsCard(),
              const SizedBox(height: 30),
              // Start button
              if (!_isRunning)
                PrimaryButton(
                  text: _results != null ? 'Run Again' : 'Start Benchmark',
                  icon: Icons.play_arrow,
                  onPressed: _runBenchmark,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildScoreDisplay() {
    final results = _results!['results'] as List;
    if (results.isEmpty) return const SizedBox();

    final firstResult = results.first as Map<String, dynamic>;
    final score = firstResult['score'] as int? ?? 0;
    final verification = firstResult['verification'] as String? ?? 'Unknown';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          score.toString(),
          style: TextStyle(
            color: TrueSpecsTheme.healthColor(verification),
            fontSize: 42,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          verification,
          style: TextStyle(
            color: TrueSpecsTheme.healthColor(verification),
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildResultsCard() {
    final results = _results!['results'] as List;
    final testType = _results!['testType'] as String? ?? 'Unknown';
    final duration = _results!['duration'] as String? ?? '10s';

    return GlassCard(
      width: 400,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Benchmark Results',
                style: TextStyle(
                  color: TrueSpecsTheme.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: TrueSpecsTheme.accent.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  duration,
                  style: const TextStyle(
                    color: TrueSpecsTheme.accent,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            testType,
            style: const TextStyle(
              color: TrueSpecsTheme.textMuted,
              fontSize: 12,
            ),
          ),
          const Divider(color: TrueSpecsTheme.bgCardHover, height: 30),
          ...results.map((r) {
            final result = r as Map<String, dynamic>;
            final name = result['name'] as String? ?? 'Unknown GPU';
            final score = result['score'] as int? ?? 0;
            final expected = result['expectedScore'] as int? ?? 0;
            final verification = result['verification'] as String? ?? 'Unknown';
            final percent = result['percentOfExpected'] as double? ?? 0;

            if (result['skipped'] == true) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Row(
                  children: [
                    const Icon(
                      Icons.skip_next,
                      color: TrueSpecsTheme.textMuted,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        name,
                        style: const TextStyle(
                          color: TrueSpecsTheme.textMuted,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    const Text(
                      'Skipped (Integrated)',
                      style: TextStyle(
                        color: TrueSpecsTheme.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              );
            }

            return Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.videogame_asset,
                        color: TrueSpecsTheme.healthColor(verification),
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          name,
                          style: const TextStyle(
                            color: TrueSpecsTheme.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _ResultStat(label: 'Score', value: score.toString()),
                      _ResultStat(
                        label: 'Expected',
                        value: expected.toString(),
                      ),
                      _ResultStat(
                        label: 'Performance',
                        value: '${percent.toStringAsFixed(1)}%',
                        color: TrueSpecsTheme.healthColor(verification),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _ResultStat extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;

  const _ResultStat({required this.label, required this.value, this.color});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            color: color ?? TrueSpecsTheme.textPrimary,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          label,
          style: const TextStyle(color: TrueSpecsTheme.textMuted, fontSize: 11),
        ),
      ],
    );
  }
}
