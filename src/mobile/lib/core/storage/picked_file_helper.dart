import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, kIsWeb, visibleForTesting;

typedef DebugPickFilesFn = Future<FilePickerResult?> Function({
  required List<String> allowedExtensions,
  required bool withData,
  required bool withReadStream,
});

/// Result of picking and reading a user-selected document or image into
/// bounded memory (`withData: false, withReadStream: true`).
class PickedFileOutcome {
  const PickedFileOutcome({
    this.cancelled = false,
    this.pickerFailed = false,
    this.invalidType = false,
    this.tooLarge = false,
    this.unreadable = false,
    this.filename,
    this.mediaType,
    this.bytes,
  });

  final bool cancelled;
  final bool pickerFailed;
  final bool invalidType;
  final bool tooLarge;
  final bool unreadable;
  final String? filename;
  final String? mediaType;
  final Uint8List? bytes;

  bool get hasFile =>
      !cancelled &&
      !pickerFailed &&
      !invalidType &&
      !tooLarge &&
      !unreadable &&
      filename != null &&
      bytes != null;
}

/// Shared bounded stream reader and plugin-cache cleanup for task attachments
/// and milestone submissions (`<= 20 MiB`).
class PickedFileHelper {
  PickedFileHelper._();

  static const int maxUploadBytes = 20 * 1024 * 1024;
  static final RegExp _androidCacheTimestampSegment = RegExp(r'^\d+$');

  @visibleForTesting
  static DebugPickFilesFn? debugPickFilesOverride;

  static const Map<String, String> supportedUploadMediaTypes = <String, String>{
    'pdf': 'application/pdf',
    'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    'png': 'image/png',
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'zip': 'application/zip',
    'txt': 'text/plain',
  };

  static List<String> get supportedUploadExtensions =>
      supportedUploadMediaTypes.keys.toList(growable: false);

  static String? mediaTypeForExtensionOrName(String? value) {
    if (value == null) return null;
    final trimmed = value.trim().toLowerCase();
    if (trimmed.isEmpty) return null;
    final dot = trimmed.lastIndexOf('.');
    final ext = dot >= 0 ? trimmed.substring(dot + 1) : trimmed;
    return supportedUploadMediaTypes[ext];
  }

  static String formatByteSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  /// Opens the platform picker with `withData: false, withReadStream: true`,
  /// enforces [allowedExtensions] and [maxBytes] before loading into memory,
  /// and cleans up any plugin-owned Android/iOS cached copy in `finally`.
  static Future<PickedFileOutcome> pickBoundedFile({
    List<String>? allowedExtensions,
    int maxBytes = maxUploadBytes,
    TargetPlatform? testPlatformOverride,
  }) async {
    final effectiveExtensions = allowedExtensions ?? supportedUploadExtensions;
    final pickedFiles = <PlatformFile>[];

    try {
      final FilePickerResult? result;
      try {
        final pickOverride = debugPickFilesOverride;
        result = pickOverride != null
            ? await pickOverride(
                allowedExtensions: effectiveExtensions,
                withData: false,
                withReadStream: true,
              )
            : await FilePicker.pickFiles(
                type: FileType.custom,
                allowedExtensions: effectiveExtensions,
                withData: false,
                withReadStream: true,
              );
      } catch (_) {
        return const PickedFileOutcome(pickerFailed: true);
      }

      if (result == null || result.files.isEmpty) {
        return const PickedFileOutcome(cancelled: true);
      }

      pickedFiles.addAll(result.files);
      final picked = result.files.first;
      final mediaType =
          mediaTypeForExtensionOrName(picked.extension) ??
          mediaTypeForExtensionOrName(picked.name);
      if (mediaType == null) {
        return const PickedFileOutcome(invalidType: true);
      }

      final outcome = await readBoundedFileBytes(
        picked,
        mediaType: mediaType,
        maxBytes: maxBytes,
      );
      return outcome;
    } finally {
      for (final file in pickedFiles) {
        cleanupPickedCacheFile(
          file,
          testPlatformOverride: testPlatformOverride,
        );
      }
    }
  }

  /// Reads at most [maxBytes] from [picked], rejecting `picked.size > maxBytes`
  /// before listening to [picked.readStream] and cancelling streams on overflow.
  static Future<PickedFileOutcome> readBoundedFileBytes(
    PlatformFile picked, {
    required String mediaType,
    int maxBytes = maxUploadBytes,
  }) async {
    if (picked.size > maxBytes) {
      return const PickedFileOutcome(tooLarge: true);
    }

    final safeName = picked.name.trim().isEmpty
        ? 'attachment'
        : picked.name.trim();

    final stream = picked.readStream;
    if (stream != null) {
      final builder = BytesBuilder(copy: false);
      final completer = Completer<PickedFileOutcome>();
      var settled = false;
      late final StreamSubscription<List<int>> sub;
      sub = stream.listen(
        (chunk) {
          if (settled || chunk.isEmpty) return;
          if (builder.length + chunk.length > maxBytes) {
            settled = true;
            sub.pause();
            builder.clear();
            sub.cancel().catchError((_) {}).whenComplete(() {
              if (!completer.isCompleted) {
                completer.complete(const PickedFileOutcome(tooLarge: true));
              }
            });
            return;
          }
          builder.add(chunk);
        },
        onError: (Object _) {
          if (settled) return;
          settled = true;
          builder.clear();
          if (!completer.isCompleted) {
            completer.complete(const PickedFileOutcome(unreadable: true));
          }
        },
        onDone: () {
          if (settled) return;
          settled = true;
          final data = builder.takeBytes();
          if (data.isEmpty) {
            completer.complete(const PickedFileOutcome(unreadable: true));
          } else {
            completer.complete(
              PickedFileOutcome(
                filename: safeName,
                mediaType: mediaType,
                bytes: data,
              ),
            );
          }
        },
        cancelOnError: true,
      );
      return completer.future;
    }

    final fallbackBytes = picked.bytes;
    if (fallbackBytes == null || fallbackBytes.isEmpty) {
      return const PickedFileOutcome(unreadable: true);
    }
    if (fallbackBytes.length > maxBytes) {
      return const PickedFileOutcome(tooLarge: true);
    }
    return PickedFileOutcome(
      filename: safeName,
      mediaType: mediaType,
      bytes: fallbackBytes,
    );
  }

  /// Deletes only plugin-created mobile cache copies (Android `.../file_picker/<digits>/<name>`
  /// with mobile URI provenance, or iOS `file://` in `Directory.systemTemp`).
  static bool cleanupPickedCacheFile(
    PlatformFile picked, {
    @visibleForTesting TargetPlatform? testPlatformOverride,
  }) {
    if (kIsWeb) return false;
    final isAndroid = testPlatformOverride != null
        ? testPlatformOverride == TargetPlatform.android
        : Platform.isAndroid;
    final isIOS = testPlatformOverride != null
        ? testPlatformOverride == TargetPlatform.iOS
        : Platform.isIOS;
    if (!isAndroid && !isIOS) {
      return false;
    }

    final rawPath = picked.path?.trim();
    if (rawPath == null || rawPath.isEmpty) return false;
    final rawIdentifier = picked.identifier?.trim();
    if (rawIdentifier == null ||
        rawIdentifier.isEmpty ||
        rawIdentifier == 'null') {
      return false;
    }
    final identifierUri = Uri.tryParse(rawIdentifier);
    if (identifierUri == null || !identifierUri.hasScheme) {
      return false;
    }

    try {
      final entityType = FileSystemEntity.typeSync(rawPath, followLinks: false);
      if (entityType != FileSystemEntityType.file) {
        return false;
      }

      final file = File(rawPath);
      final resolvedNormalized = file.resolveSymbolicLinksSync().replaceAll(
        '\\',
        '/',
      );

      if (isAndroid) {
        if (identifierUri.scheme != 'content' &&
            identifierUri.scheme != 'file') {
          return false;
        }
        final segments = resolvedNormalized
            .split('/')
            .where((segment) => segment.isNotEmpty)
            .toList();
        final isAndroidPluginCache =
            segments.length >= 4 &&
            segments[segments.length - 3] == 'file_picker' &&
            _androidCacheTimestampSegment.hasMatch(
              segments[segments.length - 2],
            ) &&
            segments.last != '.' &&
            segments.last != '..';
        if (!isAndroidPluginCache) {
          return false;
        }
        final parentType = FileSystemEntity.typeSync(
          file.parent.path,
          followLinks: false,
        );
        if (parentType != FileSystemEntityType.directory) {
          return false;
        }
        file.deleteSync();
        try {
          if (file.parent.listSync(followLinks: false).isEmpty) {
            file.parent.deleteSync();
          }
        } catch (_) {}
        return true;
      }

      if (isIOS) {
        if (identifierUri.scheme != 'file') {
          return false;
        }
        final resolvedSystemTemp = Directory.systemTemp
            .resolveSymbolicLinksSync()
            .replaceAll('\\', '/');
        final resolvedParent = file.parent
            .resolveSymbolicLinksSync()
            .replaceAll('\\', '/');
        if (resolvedParent != resolvedSystemTemp) {
          return false;
        }
        final uriFilePath = File(identifierUri.toFilePath())
            .resolveSymbolicLinksSync()
            .replaceAll('\\', '/');
        if (uriFilePath != resolvedNormalized) {
          return false;
        }
        file.deleteSync();
        return true;
      }
    } catch (_) {}
    return false;
  }
}
