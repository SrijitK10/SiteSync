import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:cloudinary_public/cloudinary_public.dart';
import '../database/app_database.dart';
import 'api_client.dart';

const String _kCloudName = 'decj8mbhf';
const String _kUploadPreset = 'rupayan';

class SyncQueueService {
  SyncQueueService(this.db);

  final AppDatabase db;
  bool _isProcessing = false;

  bool get isProcessing => _isProcessing;

  /// Enqueue an action for background or offline synchronization
  Future<void> enqueue({
    required String clientSyncId,
    required String endpoint,
    required String method,
    required Map<String, dynamic> payload,
    String? localFilePath,
  }) async {
    // Inject clientSyncId directly into the JSON payload as well
    final enrichedPayload = Map<String, dynamic>.from(payload);
    enrichedPayload['client_sync_id'] = clientSyncId;

    await db.enqueueItem(
      clientSyncId: clientSyncId,
      endpoint: endpoint,
      method: method,
      payload: jsonEncode(enrichedPayload),
      localFilePath: localFilePath,
    );

    debugPrint('[SyncQueue] Enqueued item: $method $endpoint (syncId: $clientSyncId)');
    // Try to flush immediately if network is available
    processQueue();
  }

  /// Process all pending queue items sequentially in chronological order
  Future<void> processQueue() async {
    if (_isProcessing) return;
    _isProcessing = true;

    try {
      final items = await db.getPendingItems();
      if (items.isEmpty) {
        _isProcessing = false;
        return;
      }

      debugPrint('[SyncQueue] Processing ${items.length} queued items...');

      for (final item in items) {
        await db.markItemSyncing(item.id);

        try {
          String? remoteMediaUrl;

          // Step 1: If there's an offline local media file pending Cloudinary upload
          if (item.localFilePath != null && item.localFilePath!.isNotEmpty) {
            final file = File(item.localFilePath!);
            if (await file.exists()) {
              final isAudio = item.localFilePath!.endsWith('.m4a') ||
                  item.localFilePath!.endsWith('.aac') ||
                  item.localFilePath!.endsWith('.mp3');

              final cloudinary = CloudinaryPublic(_kCloudName, _kUploadPreset, cache: false);
              final res = await cloudinary.uploadFile(
                CloudinaryFile.fromFile(
                  file.path,
                  resourceType: isAudio ? CloudinaryResourceType.Auto : CloudinaryResourceType.Image,
                  folder: 'sitesync/offline_queue',
                ),
              );
              remoteMediaUrl = res.secureUrl;
            }
          }

          // Step 2: Parse and enrich payload with remote URL if file was uploaded
          final Map<String, dynamic> payload = jsonDecode(item.payload);
          if (remoteMediaUrl != null) {
            if (payload.containsKey('voice_note_url')) {
              payload['voice_note_url'] = remoteMediaUrl;
            } else if (payload.containsKey('group_photo_url')) {
              payload['group_photo_url'] = remoteMediaUrl;
            } else {
              payload['url'] = remoteMediaUrl;
            }
          }

          // Step 3: Execute HTTP request via apiClient
          final options = Options(
            method: item.method,
            headers: {'x-client-sync-id': item.clientSyncId},
          );

          if (item.method == 'POST') {
            await apiClient.post(item.endpoint, data: payload, options: options);
          } else if (item.method == 'PATCH') {
            await apiClient.patch(item.endpoint, data: payload, options: options);
          } else if (item.method == 'PUT') {
            await apiClient.put(item.endpoint, data: payload, options: options);
          } else if (item.method == 'DELETE') {
            await apiClient.delete(item.endpoint, data: payload, options: options);
          }

          // Step 4: Mark successfully completed
          await db.markItemCompleted(item.id);
          debugPrint('[SyncQueue] Successfully synced item: ${item.clientSyncId}');
        } catch (e) {
          debugPrint('[SyncQueue] Failed to sync item ${item.clientSyncId}: $e');
          final errorMsg = e is DioException
              ? (e.response?.data?['message']?.toString() ?? e.message ?? e.toString())
              : e.toString();
          await db.markItemFailed(item.id, errorMsg);

          // If connection error (no internet), halt queue processing until next connectivity event
          if (e is DioException &&
              (e.type == DioExceptionType.connectionError ||
                  e.type == DioExceptionType.connectionTimeout)) {
            break;
          }
        }
      }
    } finally {
      _isProcessing = false;
    }
  }

  Future<void> retryAll() async {
    await db.resetFailedItemsToPending();
    await processQueue();
  }
}
