import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart' hide Response;
import '../../models/audit_models.dart';

/// Service for communicating with the TrueSpecs Trust Cloud API
class CloudApiService extends GetxService {
  // For development/testing, use localhost or deployed URL
  static const String _baseUrl =
      'https://true-specs-api.YOUR_SUBDOMAIN.workers.dev';

  late final Dio _dio;

  @override
  void onInit() {
    super.onInit();
    _dio = Dio(
      BaseOptions(
        baseUrl: _baseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 10),
        headers: {'Content-Type': 'application/json'},
      ),
    );

    // Add logging interceptor for debug mode
    if (kDebugMode) {
      _dio.interceptors.add(
        LogInterceptor(requestBody: true, responseBody: true),
      );
    }
  }

  /// Upload hardware report and get verification URL
  Future<ReportUploadResult> uploadReport({
    required AuditResult auditResult,
    required String signature,
    String? deviceId,
  }) async {
    try {
      final response = await _dio.post(
        '/api/report',
        data: {
          'hardwareData': _auditToJson(auditResult),
          'signature': signature,
          'deviceId': deviceId,
        },
      );

      if (response.statusCode == 200) {
        final data = response.data;
        return ReportUploadResult(
          success: true,
          reportId: data['reportId'],
          shortCode: data['shortCode'],
          hash: data['hash'],
          url: data['url'],
        );
      } else {
        return ReportUploadResult(
          success: false,
          error: 'Server error: ${response.statusCode}',
        );
      }
    } on DioException catch (e) {
      debugPrint('Cloud API error: $e');
      // Return mock result for offline/demo mode
      return _mockUploadResult(auditResult);
    }
  }

  /// Get report by short code
  Future<Map<String, dynamic>?> getReport(String shortCode) async {
    try {
      final response = await _dio.get('/api/report/$shortCode');

      if (response.statusCode == 200) {
        return response.data as Map<String, dynamic>;
      }
      return null;
    } on DioException catch (e) {
      debugPrint('Failed to get report: $e');
      return null;
    }
  }

  /// Create Razorpay payment order
  Future<PaymentOrderResult> createPaymentOrder(String reportId) async {
    try {
      final response = await _dio.post(
        '/api/payment/create',
        data: {'reportId': reportId},
      );

      if (response.statusCode == 200) {
        final data = response.data;
        return PaymentOrderResult(
          success: true,
          orderId: data['orderId'],
          paymentId: data['paymentId'],
          amount: data['amount'],
          keyId: data['keyId'],
        );
      } else {
        return PaymentOrderResult(
          success: false,
          error: 'Failed to create order',
        );
      }
    } on DioException catch (e) {
      debugPrint('Payment order error: $e');
      return PaymentOrderResult(success: false, error: e.message);
    }
  }

  /// Verify payment completion
  Future<bool> verifyPayment({
    required String orderId,
    required String paymentId,
    required String signature,
  }) async {
    try {
      final response = await _dio.post(
        '/api/payment/verify',
        data: {
          'orderId': orderId,
          'paymentId': paymentId,
          'signature': signature,
        },
      );

      return response.statusCode == 200;
    } on DioException catch (e) {
      debugPrint('Payment verification error: $e');
      return false;
    }
  }

  Map<String, dynamic> _auditToJson(AuditResult audit) {
    return {
      'cpu': audit.cpu != null
          ? {
              'name': audit.cpu!.name,
              'cores': audit.cpu!.cores,
              'processorId': audit.cpu!.processorId,
            }
          : null,
      'ram': audit.ram != null
          ? {
              'totalGB': audit.ram!.totalGB,
              'isMismatched': audit.ram!.isMismatched,
            }
          : null,
      'storage': audit.storage != null
          ? {
              'drives': audit.storage!.drives
                  .map(
                    (d) => {
                      'model': d.model,
                      'healthScore': d.healthScore,
                      'powerOnDays': d.powerOnDays,
                    },
                  )
                  .toList(),
            }
          : null,
      'battery': audit.battery != null
          ? {
              'wearLevelPct': audit.battery!.wearLevelPct,
              'isOEM': audit.battery!.isOEM,
            }
          : null,
      'gpu': audit.gpu != null
          ? {
              'gpus': audit.gpu!.gpus
                  .map(
                    (g) => {
                      'name': g.name,
                      'verificationStatus': g.verificationStatus,
                    },
                  )
                  .toList(),
            }
          : null,
      'security': audit.security != null
          ? {'isVm': audit.security!.isVm}
          : null,
    };
  }

  ReportUploadResult _mockUploadResult(AuditResult audit) {
    // Generate mock result for offline mode
    final hash = DateTime.now().millisecondsSinceEpoch.toRadixString(16);
    final shortCode = hash.substring(0, 8);

    return ReportUploadResult(
      success: true,
      reportId: 'local_$hash',
      shortCode: shortCode,
      hash: hash,
      url: 'https://truespecs.in/v/$shortCode',
      isOffline: true,
    );
  }
}

class ReportUploadResult {
  final bool success;
  final String? reportId;
  final String? shortCode;
  final String? hash;
  final String? url;
  final String? error;
  final bool isOffline;

  ReportUploadResult({
    required this.success,
    this.reportId,
    this.shortCode,
    this.hash,
    this.url,
    this.error,
    this.isOffline = false,
  });
}

class PaymentOrderResult {
  final bool success;
  final String? orderId;
  final String? paymentId;
  final int? amount;
  final String? keyId;
  final String? error;

  PaymentOrderResult({
    required this.success,
    this.orderId,
    this.paymentId,
    this.amount,
    this.keyId,
    this.error,
  });
}
