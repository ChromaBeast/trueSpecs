// Hardware audit data models

class AuditResult {
  final CpuInfo? cpu;
  final RamInfo? ram;
  final StorageInfo? storage;
  final BatteryInfo? battery;
  final GpuInfo? gpu;
  final DisplayInfo? display;
  final SecurityInfo? security;
  final DateTime timestamp;

  AuditResult({
    this.cpu,
    this.ram,
    this.storage,
    this.battery,
    this.gpu,
    this.display,
    this.security,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  factory AuditResult.fromJson(Map<String, dynamic> json) {
    return AuditResult(
      cpu: json['cpu'] != null ? CpuInfo.fromJson(json['cpu']) : null,
      ram: json['ram'] != null ? RamInfo.fromJson(json['ram']) : null,
      storage: json['storage'] != null
          ? StorageInfo.fromJson(json['storage'])
          : null,
      battery: json['battery'] != null
          ? BatteryInfo.fromJson(json['battery'])
          : null,
      gpu: json['gpu'] != null ? GpuInfo.fromJson(json['gpu']) : null,
      display: json['display'] != null
          ? DisplayInfo.fromJson(json['display'])
          : null,
      security: json['security'] != null
          ? SecurityInfo.fromJson(json['security'])
          : null,
    );
  }

  String get overallStatus {
    final statuses = [
      cpu?.healthStatus,
      ram?.healthStatus,
      storage?.healthStatus,
      battery?.healthStatus,
      gpu?.healthStatus,
      security?.securityStatus,
    ].whereType<String>().toList();

    if (statuses.any(
      (s) => s.toLowerCase() == 'critical' || s.toLowerCase() == 'fake',
    )) {
      return 'Critical';
    }
    if (statuses.any(
      (s) => s.toLowerCase() == 'warning' || s.toLowerCase() == 'suspicious',
    )) {
      return 'Warning';
    }
    return 'Good';
  }

  int get overallScore {
    int total = 0;
    int count = 0;

    if (storage?.drives.isNotEmpty == true) {
      for (final drive in storage!.drives) {
        total += drive.healthScore;
        count++;
      }
    }

    if (battery?.isPresent == true && battery!.wearLevelPct < 100) {
      total += (100 - battery!.wearLevelPct).toInt();
      count++;
    }

    return count > 0 ? (total / count).round() : 100;
  }
}

class CpuInfo {
  final String name;
  final String manufacturer;
  final String processorId;
  final int cores;
  final int logicalCores;
  final int maxClockSpeedMHz;
  final int currentClockMHz;
  final String architecture;
  final String healthStatus;

  CpuInfo({
    required this.name,
    required this.manufacturer,
    required this.processorId,
    required this.cores,
    required this.logicalCores,
    required this.maxClockSpeedMHz,
    required this.currentClockMHz,
    required this.architecture,
    required this.healthStatus,
  });

  factory CpuInfo.fromJson(Map<String, dynamic> json) {
    return CpuInfo(
      name: json['name'] ?? 'Unknown',
      manufacturer: json['manufacturer'] ?? 'Unknown',
      processorId: json['processorId'] ?? '',
      cores: json['cores'] ?? 0,
      logicalCores: json['logicalCores'] ?? 0,
      maxClockSpeedMHz: json['maxClockSpeedMHz'] ?? 0,
      currentClockMHz: json['currentClockMHz'] ?? 0,
      architecture: json['architecture'] ?? 'Unknown',
      healthStatus: json['healthStatus'] ?? 'Unknown',
    );
  }
}

class RamInfo {
  final double totalGB;
  final List<RamStick> sticks;
  final bool isMismatched;
  final String? mismatchIssue;
  final String healthStatus;

  RamInfo({
    required this.totalGB,
    required this.sticks,
    required this.isMismatched,
    this.mismatchIssue,
    required this.healthStatus,
  });

  factory RamInfo.fromJson(Map<String, dynamic> json) {
    return RamInfo(
      totalGB: (json['totalGB'] ?? 0).toDouble(),
      sticks:
          (json['sticks'] as List?)
              ?.map((s) => RamStick.fromJson(s))
              .toList() ??
          [],
      isMismatched: json['isMismatched'] ?? false,
      mismatchIssue: json['mismatchIssue'],
      healthStatus: json['healthStatus'] ?? 'Unknown',
    );
  }
}

class RamStick {
  final String manufacturer;
  final double capacityGB;
  final int speedMHz;
  final String memoryType;

  RamStick({
    required this.manufacturer,
    required this.capacityGB,
    required this.speedMHz,
    required this.memoryType,
  });

  factory RamStick.fromJson(Map<String, dynamic> json) {
    return RamStick(
      manufacturer: json['manufacturer'] ?? 'Unknown',
      capacityGB: (json['capacityGB'] ?? 0).toDouble(),
      speedMHz: json['speedMHz'] ?? 0,
      memoryType: json['memoryType'] ?? 'Unknown',
    );
  }
}

class StorageInfo {
  final List<DriveInfo> drives;
  final String healthStatus;

  StorageInfo({required this.drives, required this.healthStatus});

  factory StorageInfo.fromJson(Map<String, dynamic> json) {
    return StorageInfo(
      drives:
          (json['drives'] as List?)
              ?.map((d) => DriveInfo.fromJson(d))
              .toList() ??
          [],
      healthStatus: json['healthStatus'] ?? 'Unknown',
    );
  }
}

class DriveInfo {
  final String model;
  final String mediaType;
  final double sizeGB;
  final int healthScore;
  final int powerOnHours;
  final int powerOnDays;
  final String smartStatus;
  final double? seqReadSpeedMBps;
  final double? seqWriteSpeedMBps;
  final double? randReadSpeedMBps;
  final double? randWriteSpeedMBps;
  final List<String> mountPoints;

  DriveInfo({
    required this.model,
    required this.mediaType,
    required this.sizeGB,
    required this.healthScore,
    required this.powerOnHours,
    required this.powerOnDays,
    required this.smartStatus,
    required this.mountPoints,
    this.seqReadSpeedMBps,
    this.seqWriteSpeedMBps,
    this.randReadSpeedMBps,
    this.randWriteSpeedMBps,
  });

  factory DriveInfo.fromJson(Map<String, dynamic> json) {
    return DriveInfo(
      model: json['model'] ?? 'Unknown',
      mediaType: json['mediaType'] ?? 'Unknown',
      sizeGB: (json['sizeGB'] ?? 0).toDouble(),
      healthScore: json['healthScore'] ?? 100,
      powerOnHours: json['powerOnHours'] ?? 0,
      powerOnDays: json['powerOnDays'] ?? 0,
      smartStatus: json['smartStatus'] ?? 'Unknown',
      seqReadSpeedMBps: (json['seqReadSpeedMBps'] as num?)?.toDouble(),
      seqWriteSpeedMBps: (json['seqWriteSpeedMBps'] as num?)?.toDouble(),
      randReadSpeedMBps: (json['randReadMBps'] as num?)?.toDouble(),
      randWriteSpeedMBps: (json['randWriteMBps'] as num?)?.toDouble(),
      mountPoints:
          (json['mountPoints'] as List?)?.map((e) => e.toString()).toList() ??
          [],
    );
  }
}

class BatteryInfo {
  final bool isPresent;
  final double designCapacityWh;
  final double fullChargeCapacityWh;
  final double wearLevelPct;
  final int chargePercent;
  final String manufacturer;
  final String chemistry;
  final bool isOEM;
  final String oemStatus;
  final String healthStatus;

  BatteryInfo({
    required this.isPresent,
    required this.designCapacityWh,
    required this.fullChargeCapacityWh,
    required this.wearLevelPct,
    required this.chargePercent,
    required this.manufacturer,
    required this.chemistry,
    required this.isOEM,
    required this.oemStatus,
    required this.healthStatus,
  });

  factory BatteryInfo.fromJson(Map<String, dynamic> json) {
    return BatteryInfo(
      isPresent: json['isPresent'] ?? false,
      designCapacityWh: (json['designCapacityWh'] ?? 0).toDouble(),
      fullChargeCapacityWh: (json['fullChargeCapacityWh'] ?? 0).toDouble(),
      wearLevelPct: (json['wearLevelPct'] ?? 0).toDouble(),
      chargePercent: json['chargePercent'] ?? 0,
      manufacturer: json['manufacturer'] ?? 'Unknown',
      chemistry: json['chemistry'] ?? 'Unknown',
      isOEM: json['isOEM'] ?? true,
      oemStatus: json['oemStatus'] ?? '',
      healthStatus: json['healthStatus'] ?? 'Unknown',
    );
  }
}

class GpuInfo {
  final List<GpuDevice> gpus;
  final String healthStatus;

  GpuInfo({required this.gpus, required this.healthStatus});

  factory GpuInfo.fromJson(Map<String, dynamic> json) {
    return GpuInfo(
      gpus:
          (json['gpus'] as List?)?.map((g) => GpuDevice.fromJson(g)).toList() ??
          [],
      healthStatus: json['healthStatus'] ?? 'Unknown',
    );
  }
}

class GpuDevice {
  final String name;
  final String manufacturer;
  final double vramGB;
  final int refreshRate;
  final String? currentResolution;
  final bool isIntegrated;
  final String verificationStatus;
  final int? benchmarkScore;
  final int? expectedScore;
  final String? driverVersion;

  GpuDevice({
    required this.name,
    required this.manufacturer,
    required this.vramGB,
    required this.refreshRate,
    this.currentResolution,
    required this.isIntegrated,
    required this.verificationStatus,
    this.benchmarkScore,
    this.expectedScore,
    this.driverVersion,
  });

  factory GpuDevice.fromJson(Map<String, dynamic> json) {
    return GpuDevice(
      name: json['name'] ?? 'Unknown',
      manufacturer: json['manufacturer'] ?? 'Unknown',
      vramGB: (json['vramGB'] ?? 0).toDouble(),
      refreshRate: json['refreshRate'] ?? 60,
      currentResolution: json['currentResolution'],
      isIntegrated: json['isIntegrated'] ?? false,
      verificationStatus: json['verificationStatus'] ?? 'Unknown',
      benchmarkScore: json['benchmarkScore'],
      expectedScore: json['expectedScore'],
      driverVersion: json['driverVersion'],
    );
  }
}

class DisplayInfo {
  final List<DisplayDevice> displays;
  final String healthStatus;

  DisplayInfo({required this.displays, required this.healthStatus});

  factory DisplayInfo.fromJson(Map<String, dynamic> json) {
    return DisplayInfo(
      displays:
          (json['displays'] as List?)
              ?.map((d) => DisplayDevice.fromJson(d))
              .toList() ??
          [],
      healthStatus: json['healthStatus'] ?? 'Unknown',
    );
  }
}

class DisplayDevice {
  final String name;
  final String resolution;
  final int refreshRate;
  final bool isPrimary;

  DisplayDevice({
    required this.name,
    required this.resolution,
    required this.refreshRate,
    required this.isPrimary,
  });

  factory DisplayDevice.fromJson(Map<String, dynamic> json) {
    return DisplayDevice(
      name: json['name'] ?? 'Unknown',
      resolution: json['resolution'] ?? 'Unknown',
      refreshRate: json['refreshRate'] ?? 60,
      isPrimary: json['isPrimary'] ?? false,
    );
  }
}

class SecurityInfo {
  final bool isVm;
  final List<String> vmIndicators;
  final String? vmType;
  final String securityStatus;
  final String systemIntegrity;

  SecurityInfo({
    required this.isVm,
    required this.vmIndicators,
    this.vmType,
    required this.securityStatus,
    required this.systemIntegrity,
  });

  factory SecurityInfo.fromJson(Map<String, dynamic> json) {
    return SecurityInfo(
      isVm: json['isVm'] ?? false,
      vmIndicators: (json['vmIndicators'] as List?)?.cast<String>() ?? [],
      vmType: json['vmType'],
      securityStatus: json['securityStatus'] ?? 'Unknown',
      systemIntegrity: json['systemIntegrity'] ?? 'Unknown',
    );
  }
}
