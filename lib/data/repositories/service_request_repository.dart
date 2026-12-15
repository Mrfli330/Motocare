import 'package:motocare/data/models/service_request_model.dart';
import 'package:motocare/services/supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Repository laporan kerusakan User — Supabase `public.service_requests`.
class ServiceRequestRepository {
  final SupabaseClient? _clientOverride;
  ServiceRequestRepository({SupabaseClient? clientOverride})
      : _clientOverride = clientOverride;

  SupabaseClient? get _client =>
      _clientOverride ?? SupabaseService.instance?.client;

  bool get isOnline => _client != null;

  Future<List<ServiceRequestModel>> listMine() async {
    final client = _client;
    if (client == null) return const <ServiceRequestModel>[];
    final rows = await client
        .from('service_requests')
        .select()
        .order('created_at', ascending: false);
    return rows.map(ServiceRequestModel.fromJson).toList();
  }

  Future<List<ServiceRequestModel>> listForWorkshop(String workshopId) async {
    final client = _client;
    if (client == null) return const <ServiceRequestModel>[];
    final rows = await client
        .from('service_requests')
        .select()
        .eq('workshop_id', workshopId)
        .order('created_at', ascending: false);
    return rows.map(ServiceRequestModel.fromJson).toList();
  }

  /// Daftar laporan kerusakan untuk seluruh cabang bengkel milik Owner.
  Future<List<ServiceRequestModel>> listForWorkshops(
    List<String> workshopIds,
  ) async {
    final client = _client;
    if (client == null || workshopIds.isEmpty) {
      return const <ServiceRequestModel>[];
    }
    final rows = await client
        .from('service_requests')
        .select()
        .inFilter('workshop_id', workshopIds)
        .order('created_at', ascending: false);
    return rows.map(ServiceRequestModel.fromJson).toList();
  }

  Future<ServiceRequestModel> add(ServiceRequestModel request) async {
    final client = _client;
    if (client == null) {
      throw Exception('Supabase belum terkonfigurasi (offline).');
    }
    final row = await client
        .from('service_requests')
        .insert(request.toInsertMap())
        .select()
        .single();
    return ServiceRequestModel.fromJson(row);
  }

  /// Tambah lampiran foto ke service request. Path adalah path dalam-bucket
  /// `damage-reports` (format `{userId}/{serviceRequestId}/{fileName}`).
  Future<void> addAttachment(
    String serviceRequestId,
    String filePath, {
    String fileType = 'image',
  }) async {
    final client = _client;
    if (client == null) {
      throw Exception('Supabase belum terkonfigurasi (offline).');
    }
    await client.from('request_attachments').insert({
      'service_request_id': serviceRequestId,
      'file_path': filePath,
      'file_type': fileType,
    });
  }

  /// Ambil daftar path lampiran foto pada bucket `damage-reports` untuk
  /// satu laporan kerusakan.
  Future<List<String>> listAttachments(String serviceRequestId) async {
    final client = _client;
    if (client == null) return const <String>[];
    final rows = await client
        .from('request_attachments')
        .select('file_path')
        .eq('service_request_id', serviceRequestId)
        .order('created_at', ascending: true);
    return rows
        .map((r) => r['file_path'] as String?)
        .whereType<String>()
        .where((p) => p.isNotEmpty)
        .toList();
  }

  Future<void> updateStatus(String id, String status) async {
    final client = _client;
    if (client == null) {
      throw Exception('Supabase belum terkonfigurasi (offline).');
    }
    await client
        .from('service_requests')
        .update({
          'status': status,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', id);
  }
}
