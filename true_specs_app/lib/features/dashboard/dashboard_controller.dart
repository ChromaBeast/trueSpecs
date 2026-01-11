import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../core/services/go_bridge_service.dart';
import '../../models/audit_models.dart';

/// GetX controller for the dashboard screen
class DashboardController extends GetxController {
  final GoBridgeService _goBridge = Get.find<GoBridgeService>();

  // Observable states
  final isLoading = false.obs;
  final isBenchmarkRunning = false.obs;
  final isStorageBenchmarkRunning = false.obs;
  final selectedStorageSizeGB = 1.0.obs;
  final loadingMessage = 'Initializing...'.obs;
  final errorMessage = ''.obs;
  final Rx<AuditResult?> auditResult = Rx<AuditResult?>(null);

  // Computed properties
  bool get hasResults => auditResult.value != null;

  bool get hasWarnings {
    final result = auditResult.value;
    if (result == null) return false;
    return result.ram?.isMismatched == true ||
        result.battery?.isOEM == false ||
        result.security?.isVm == true;
  }

  // Overall health calculation
  double get overallHealth {
    final result = auditResult.value;
    if (result == null) return 85.0;

    double total = 0;
    int count = 0;

    if (result.storage?.drives.isNotEmpty == true) {
      total += result.storage!.drives.first.healthScore;
      count++;
    }

    if (result.battery != null) {
      total += (100 - result.battery!.wearLevelPct);
      count++;
    }

    if (result.ram != null) {
      total += result.ram!.isMismatched ? 70 : 100;
      count++;
    }

    if (result.security != null) {
      total += result.security!.isVm ? 50 : 100;
      count++;
    }

    return count > 0 ? total / count : 85.0;
  }

  // CPU getters
  String get cpuName => auditResult.value?.cpu?.name ?? 'Unknown CPU';
  String get cpuCores =>
      '${auditResult.value?.cpu?.cores ?? 0} Cores / ${auditResult.value?.cpu?.logicalCores ?? 0} Threads';
  String get cpuSpeed =>
      '${((auditResult.value?.cpu?.maxClockSpeedMHz ?? 0) / 1000).toStringAsFixed(1)} GHz';

  // RAM getters
  String get ramSize => '${auditResult.value?.ram?.totalGB ?? 0} GB';
  bool get ramMismatched => auditResult.value?.ram?.isMismatched ?? false;
  String get ramType => auditResult.value?.ram?.sticks.isNotEmpty == true
      ? auditResult.value!.ram!.sticks.first.memoryType
      : 'Unknown';
  String get ramSpeed =>
      '${auditResult.value?.ram?.sticks.isNotEmpty == true ? auditResult.value!.ram!.sticks.first.speedMHz : 0} MHz';

  // Storage getters - for first drive (primary display)
  List<DriveInfo> get allDrives => auditResult.value?.storage?.drives ?? [];
  int get driveCount => allDrives.length;

  String get storageModel =>
      allDrives.isNotEmpty ? allDrives.first.model : 'Unknown';
  int get storageHealth =>
      allDrives.isNotEmpty ? allDrives.first.healthScore.toInt() : 0;
  String get storageUsage =>
      '${allDrives.isNotEmpty ? allDrives.first.powerOnDays : 0} days';

  // Battery getters
  int get batteryHealth =>
      (100 - (auditResult.value?.battery?.wearLevelPct ?? 0)).toInt();
  double get batteryWear => auditResult.value?.battery?.wearLevelPct ?? 0.0;
  bool get batteryIsOEM => auditResult.value?.battery?.isOEM ?? true;
  double get batteryDesignCapacity =>
      auditResult.value?.battery?.designCapacityWh ?? 0.0;
  double get batteryCurrentCapacity =>
      auditResult.value?.battery?.fullChargeCapacityWh ?? 0.0;

  // GPU getters
  String get gpuName => auditResult.value?.gpu?.gpus.isNotEmpty == true
      ? auditResult.value!.gpu!.gpus.first.name
      : 'Unknown GPU';
  String get gpuStatus => auditResult.value?.gpu?.gpus.isNotEmpty == true
      ? auditResult.value!.gpu!.gpus.first.verificationStatus
      : 'Unknown';
  String get gpuVram =>
      '${auditResult.value?.gpu?.gpus.isNotEmpty == true ? auditResult.value!.gpu!.gpus.first.vramGB.toStringAsFixed(1) : 0} GB';
  String get gpuDriver => auditResult.value?.gpu?.gpus.isNotEmpty == true
      ? auditResult.value!.gpu!.gpus.first.driverVersion ?? 'N/A'
      : 'N/A';
  int get gpuBenchmarkScore => auditResult.value?.gpu?.gpus.isNotEmpty == true
      ? auditResult.value!.gpu!.gpus.first.benchmarkScore ?? 0
      : 0;
  int get gpuExpectedScore => auditResult.value?.gpu?.gpus.isNotEmpty == true
      ? auditResult.value!.gpu!.gpus.first.expectedScore ?? 0
      : 0;

  // Display getters
  String get displayResolution =>
      auditResult.value?.gpu?.gpus.isNotEmpty == true
      ? auditResult.value!.gpu!.gpus.first.currentResolution ?? 'Unknown'
      : 'Unknown';
  int get displayRefresh => auditResult.value?.gpu?.gpus.isNotEmpty == true
      ? auditResult.value!.gpu!.gpus.first.refreshRate
      : 60;

  @override
  void onInit() {
    super.onInit();
    // Default to demo/empty state until user starts scan
    if (kDebugMode) {
      auditResult.value = _getDemoResult();
    }
  }

  /// Start the full hardware audit
  Future<void> startAudit() async {
    isLoading.value = true;
    loadingMessage.value = 'Initializing hardware inspector...';
    errorMessage.value = '';

    try {
      if (!_goBridge.isRunning) {
        await _goBridge.start();
      }

      loadingMessage.value = 'Scanning system components...';
      final result = await _goBridge.runFullAudit();
      debugPrint('Audit result: $result');

      auditResult.value = AuditResult.fromJson(result);
    } catch (e) {
      debugPrint('Error running audit: $e');
      errorMessage.value = 'Failed to run audit: $e';

      if (kDebugMode) {
        Get.snackbar(
          'Demo Mode',
          'Backend not available, showing demo data',
          backgroundColor: Colors.orange.withValues(alpha: 0.2),
          colorText: Colors.orange,
        );
        auditResult.value = _getDemoResult();
      }
    } finally {
      isLoading.value = false;
    }
  }

  /// Run GPU benchmark
  Future<void> runBenchmark() async {
    if (isBenchmarkRunning.value) return;

    isBenchmarkRunning.value = true;
    try {
      if (!_goBridge.isRunning) {
        await _goBridge.start();
      }

      final result = await _goBridge.runGPUBenchmark();

      if (auditResult.value != null && result.containsKey('results')) {
        final results = result['results'] as List;
        if (results.isNotEmpty) {
          final firstResult = results.first as Map<String, dynamic>;
          final score = firstResult['score'] as int?;
          final expected = firstResult['expectedScore'] as int?;

          final currentGpu = auditResult.value!.gpu!.gpus.first;
          final updatedGpu = GpuDevice(
            name: currentGpu.name,
            manufacturer: currentGpu.manufacturer,
            vramGB: currentGpu.vramGB,
            refreshRate: currentGpu.refreshRate,
            currentResolution: currentGpu.currentResolution,
            isIntegrated: currentGpu.isIntegrated,
            verificationStatus:
                firstResult['verification'] ?? currentGpu.verificationStatus,
            benchmarkScore: score,
            expectedScore: expected,
            driverVersion: currentGpu.driverVersion,
          );

          final currentGpus = List<GpuDevice>.from(
            auditResult.value!.gpu!.gpus,
          );
          currentGpus[0] = updatedGpu;

          final updatedGpuInfo = GpuInfo(
            gpus: currentGpus,
            healthStatus: auditResult.value!.gpu!.healthStatus,
          );

          auditResult.value = AuditResult(
            cpu: auditResult.value!.cpu,
            ram: auditResult.value!.ram,
            storage: auditResult.value!.storage,
            battery: auditResult.value!.battery,
            gpu: updatedGpuInfo,
            display: auditResult.value!.display,
            security: auditResult.value!.security,
            timestamp: auditResult.value!.timestamp,
          );

          Get.snackbar(
            'Benchmark Complete',
            'Score: $score (Expected: $expected)',
            backgroundColor: Colors.green.withValues(alpha: 0.1),
            colorText: Colors.green,
          );
        }
      }
    } catch (e) {
      Get.snackbar(
        'Benchmark Failed',
        e.toString(),
        backgroundColor: Colors.red.withValues(alpha: 0.1),
        colorText: Colors.red,
      );
    } finally {
      isBenchmarkRunning.value = false;
    }
  }

  /// Run Storage benchmark (System Drive)
  /// Run Storage benchmark (All Drives)
  Future<void> runStorageBenchmark() async {
    if (isStorageBenchmarkRunning.value) return;

    isStorageBenchmarkRunning.value = true;
    try {
      if (!_goBridge.isRunning) {
        await _goBridge.start();
      }

      if (auditResult.value?.storage?.drives.isNotEmpty != true) {
        throw Exception("No drives detected.");
      }

      final currentDrives = List<DriveInfo>.from(
        auditResult.value!.storage!.drives,
      );
      int successCount = 0;
      List<String> summary = [];

      for (int i = 0; i < currentDrives.length; i++) {
        final drive = currentDrives[i];
        // Skip if no mount points (cannot benchmark raw physical disk easily without admin/destructive risk)
        if (drive.mountPoints.isNotEmpty) {
          final targetPath = drive.mountPoints.first;
          try {
            final result = await _goBridge.runStorageBenchmark(
              targetPath: targetPath,
              fileSizeGB: selectedStorageSizeGB.value,
            );
            final readSpeed = (result['readMBps'] as num?)?.toDouble();
            final writeSpeed = (result['writeMBps'] as num?)?.toDouble();
            final randRead = (result['randReadMBps'] as num?)?.toDouble();
            final randWrite = (result['randWriteMBps'] as num?)?.toDouble();

            currentDrives[i] = DriveInfo(
              model: drive.model,
              mediaType: drive.mediaType,
              sizeGB: drive.sizeGB,
              healthScore: drive.healthScore,
              powerOnHours: drive.powerOnHours,
              powerOnDays: drive.powerOnDays,
              smartStatus: drive.smartStatus,
              mountPoints: drive.mountPoints,
              seqReadSpeedMBps: readSpeed,
              seqWriteSpeedMBps: writeSpeed,
              randReadSpeedMBps: randRead,
              randWriteSpeedMBps: randWrite,
            );
            successCount++;
            summary.add(
              "${drive.mountPoints.first}: ${readSpeed?.toInt()}/${writeSpeed?.toInt()} MB/s",
            );
          } catch (e) {
            summary.add("${drive.mountPoints.first}: Failed");
          }
        }
      }

      if (successCount > 0) {
        final updatedStorage = StorageInfo(
          drives: currentDrives,
          healthStatus: auditResult.value!.storage!.healthStatus,
        );

        auditResult.value = AuditResult(
          cpu: auditResult.value!.cpu,
          ram: auditResult.value!.ram,
          storage: updatedStorage,
          battery: auditResult.value!.battery,
          gpu: auditResult.value!.gpu,
          display: auditResult.value!.display,
          security: auditResult.value!.security,
          timestamp: auditResult.value!.timestamp,
        );

        Get.snackbar(
          'Detailed Speed Test Complete',
          summary.join("\n"),
          backgroundColor: Colors.green.withValues(alpha: 0.1),
          colorText: Colors.green,
          duration: const Duration(seconds: 5),
        );
      } else {
        throw Exception(
          "No benchmarkable volumes found (missing drive letters?).",
        );
      }
    } catch (e) {
      Get.snackbar(
        'Speed Test Failed',
        e.toString(),
        backgroundColor: Colors.red.withValues(alpha: 0.1),
        colorText: Colors.red,
      );
    } finally {
      isStorageBenchmarkRunning.value = false;
    }
  }

  @override
  void onClose() {
    _goBridge.stop();
    super.onClose();
  }

  AuditResult _getDemoResult() {
    return AuditResult(
      cpu: CpuInfo(
        name: 'Intel Core i7-12700H',
        manufacturer: 'Intel',
        processorId: 'BFEBFBFF000906A3',
        cores: 14,
        logicalCores: 20,
        maxClockSpeedMHz: 4700,
        currentClockMHz: 2300,
        architecture: 'x64',
        healthStatus: 'Good',
      ),
      ram: RamInfo(
        totalGB: 16,
        sticks: [
          RamStick(
            manufacturer: 'Samsung',
            capacityGB: 8,
            speedMHz: 4800,
            memoryType: 'DDR5',
          ),
          RamStick(
            manufacturer: 'Samsung',
            capacityGB: 8,
            speedMHz: 4800,
            memoryType: 'DDR5',
          ),
        ],
        isMismatched: false,
        healthStatus: 'Good',
      ),
      storage: StorageInfo(
        drives: [
          DriveInfo(
            model: 'Samsung SSD 980 PRO 1TB',
            mediaType: 'NVMe SSD',
            sizeGB: 953.87,
            healthScore: 92,
            powerOnHours: 2847,
            powerOnDays: 118,
            smartStatus: 'OK',
            mountPoints: ['C:'],
          ),
        ],
        healthStatus: 'Good',
      ),
      battery: BatteryInfo(
        isPresent: true,
        designCapacityWh: 86.0,
        fullChargeCapacityWh: 71.38,
        wearLevelPct: 17.0,
        chargePercent: 78,
        manufacturer: 'LGC',
        chemistry: 'Lithium Ion',
        isOEM: true,
        oemStatus: 'OEM battery verified',
        healthStatus: 'Good',
      ),
      gpu: GpuInfo(
        gpus: [
          GpuDevice(
            name: 'NVIDIA GeForce RTX 3060 Laptop GPU',
            manufacturer: 'NVIDIA',
            vramGB: 6,
            refreshRate: 144,
            currentResolution: '2560x1440',
            isIntegrated: false,
            verificationStatus: 'VERIFIED',
            driverVersion: '536.99',
          ),
          GpuDevice(
            name: 'Intel UHD Graphics',
            manufacturer: 'Intel',
            vramGB: 0,
            refreshRate: 60,
            currentResolution: '2560x1440',
            isIntegrated: true,
            verificationStatus: 'VERIFIED',
          ),
        ],
        healthStatus: 'Good',
      ),
      security: SecurityInfo(
        isVm: false,
        vmIndicators: [],
        securityStatus: 'Good',
        systemIntegrity: 'OK',
      ),
    );
  }
}
