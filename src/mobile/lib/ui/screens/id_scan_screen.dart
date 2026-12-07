import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/material.dart';

import '../../core/network/api_error.dart';
import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../../data/models/auth_models.dart';
import '../../data/repositories/auth_repository.dart';
import '../widgets/gt_animations.dart';
import '../widgets/gt_illustrations.dart';
import '../widgets/gt_logo.dart';

/// Reviewed OCR suggestion values returned to manual registration.
class OcrPrefillSelection {
  const OcrPrefillSelection({
    required this.fullName,
    required this.studentNumber,
  });

  final String fullName;
  final String studentNumber;
}

enum _IdScanStep { intro, scanning, review, failed }

/// Result of reading a picked image into bounded in-memory bytes.
class BoundedOcrBytesResult {
  const BoundedOcrBytesResult._({
    this.bytes,
    this.tooLarge = false,
    this.unreadable = false,
  });

  final Uint8List? bytes;
  final bool tooLarge;
  final bool unreadable;
}

/// Optional pre-registration English university ID OCR assisted-entry screen
/// (`ma_idintro`, `ma_processing`, `ma_ocr_review`, `ma_ocr_partial`, `ma_ocr_failed`).
///
/// Images are held in memory only for the `POST /auth/university-id/scan` request
/// and are never stored on disk, persisted in preferences, or auto-saved.
class IdScanScreen extends StatefulWidget {
  const IdScanScreen({
    super.key,
    required this.authRepository,
    @visibleForTesting this.testPlatformOverride,
  });

  final AuthRepository authRepository;
  final TargetPlatform? testPlatformOverride;

  /// Reads at most [maxBytes] from [picked], rejecting oversized files before
  /// consuming [picked.readStream] when [picked.size] exceeds the limit.
  static Future<BoundedOcrBytesResult> readBoundedOcrBytes(
    PlatformFile picked, {
    int maxBytes = AuthRepository.maxOcrUploadBytes,
  }) async {
    if (picked.size > maxBytes) {
      return const BoundedOcrBytesResult._(tooLarge: true);
    }

    final stream = picked.readStream;
    if (stream != null) {
      final builder = BytesBuilder(copy: false);
      final completer = Completer<BoundedOcrBytesResult>();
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
                completer.complete(
                  const BoundedOcrBytesResult._(tooLarge: true),
                );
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
            completer.complete(const BoundedOcrBytesResult._(unreadable: true));
          }
        },
        onDone: () {
          if (settled) return;
          settled = true;
          final data = builder.takeBytes();
          if (data.isEmpty) {
            completer.complete(const BoundedOcrBytesResult._(unreadable: true));
          } else {
            completer.complete(BoundedOcrBytesResult._(bytes: data));
          }
        },
        cancelOnError: true,
      );
      return completer.future;
    }

    final fallbackBytes = picked.bytes;
    if (fallbackBytes == null || fallbackBytes.isEmpty) {
      return const BoundedOcrBytesResult._(unreadable: true);
    }
    if (fallbackBytes.length > maxBytes) {
      return const BoundedOcrBytesResult._(tooLarge: true);
    }
    return BoundedOcrBytesResult._(bytes: fallbackBytes);
  }

  static final RegExp _androidCacheTimestampSegment = RegExp(r'^\d+$');

  /// Best-effort cleanup of a single plugin-owned temporary cache copy of a
  /// picked file without calling `FilePicker.clearTemporaryFiles()` globally
  /// or deleting a user-selected original file.
  ///
  /// Verified against `file_picker` 11.0.3:
  /// - Android (`Platform.isAndroid` + `FileUtils.openFileStream` / `FileInfo`):
  ///   requires a mobile picker URI provenance in [PlatformFile.identifier]
  ///   (`content://` or `file://`) and a regular non-symlink file path under
  ///   `.../file_picker/<digits>/<filename>`. Deletes only that cached copy
  ///   and prunes its `<digits>` timestamp directory if empty.
  /// - iOS (`Platform.isIOS` + `FilePickerPlugin.m` `UIDocumentPickerModeImport`):
  ///   for `FileType.custom`, requires `file://` provenance in
  ///   [PlatformFile.identifier] matching resolved `picked.path` directly
  ///   inside resolved `Directory.systemTemp` (`NSTemporaryDirectory()`).
  /// - Windows / macOS / Linux / Web: desktop pickers return user-selected
  ///   original paths (`identifier == null`) and Web does not store a local
  ///   cache file copy; desktop originals are never deleted, even if their
  ///   path happens to match `.../file_picker/<digits>/<filename>`.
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
        } catch (_) {
          // Best-effort cleanup of empty timestamp directory.
        }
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
    } catch (_) {
      // Best-effort cleanup; never surface or log local paths or exceptions.
    }
    return false;
  }

  static void _cleanupPickedCacheFiles(
    List<PlatformFile> files, {
    TargetPlatform? testPlatformOverride,
  }) {
    for (final picked in files) {
      cleanupPickedCacheFile(
        picked,
        testPlatformOverride: testPlatformOverride,
      );
    }
  }

  @override
  State<IdScanScreen> createState() => _IdScanScreenState();
}

class _IdScanScreenState extends State<IdScanScreen> {
  final _reviewFormKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _studentNumberController = TextEditingController();

  _IdScanStep _step = _IdScanStep.intro;
  bool _isBusy = false;
  UniversityIdOcrResult? _lastResult;
  String? _errorMessage;
  int _errorShakeTrigger = 0;

  @override
  void dispose() {
    _nameController.dispose();
    _studentNumberController.dispose();
    super.dispose();
  }

  Future<void> _pickAndScanImage() async {
    if (_isBusy) return;
    _isBusy = true;

    Uint8List? tempBytes;
    final pickedCacheFiles = <PlatformFile>[];
    try {
      final FilePickerResult? result;
      try {
        result = await FilePicker.pickFiles(
          type: FileType.custom,
          allowedExtensions: AuthRepository.supportedOcrExtensions,
          withData: false,
          withReadStream: true,
        );
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _errorMessage =
              'Could not open the image picker. Continue with manual entry.';
          _step = _IdScanStep.failed;
          _errorShakeTrigger++;
        });
        return;
      }

      // Picker cancellation is a normal no-op.
      if (result == null || result.files.isEmpty) {
        return;
      }

      pickedCacheFiles.addAll(result.files);

      final picked = result.files.first;
      final mediaType =
          AuthRepository.ocrMediaTypeForExtension(picked.extension) ??
          AuthRepository.ocrMediaTypeForExtension(picked.name);
      if (mediaType == null) {
        if (!mounted) return;
        setState(() {
          _errorMessage =
              'Use a JPEG, PNG, or WebP image. Manual entry is available.';
          _step = _IdScanStep.failed;
          _errorShakeTrigger++;
        });
        return;
      }

      final readResult = await IdScanScreen.readBoundedOcrBytes(picked);
      if (readResult.tooLarge) {
        if (!mounted) return;
        setState(() {
          _errorMessage = 'The selected image exceeds the 5 MiB limit. Choose a smaller image or enter details manually.';
          _step = _IdScanStep.failed;
          _errorShakeTrigger++;
        });
        return;
      }

      tempBytes = readResult.bytes;
      if (readResult.unreadable || tempBytes == null || tempBytes.isEmpty) {
        tempBytes = null;
        if (!mounted) return;
        setState(() {
          _errorMessage = 'Selected image could not be read. Try another photo or enter details manually.';
          _step = _IdScanStep.failed;
          _errorShakeTrigger++;
        });
        return;
      }

      // Remove plugin-owned cached file before starting the network request.
      IdScanScreen._cleanupPickedCacheFiles(
        pickedCacheFiles,
        testPlatformOverride: widget.testPlatformOverride,
      );

      if (!mounted) return;
      setState(() {
        _errorMessage = null;
        _lastResult = null;
        _step = _IdScanStep.scanning;
      });

      final sanitizedExt = switch (mediaType) {
        'image/png' => 'png',
        'image/webp' => 'webp',
        _ => 'jpg',
      };

      try {
        final ocr = await widget.authRepository.scanUniversityId(
          filename: 'university_id.$sanitizedExt',
          bytes: tempBytes,
          contentType: mediaType,
        );
        tempBytes = null;

        if (!mounted) return;
        _lastResult = ocr;
        _nameController.text = ocr.suggestedFullName ?? '';
        _studentNumberController.text = ocr.suggestedStudentNumber ?? '';

        if (!ocr.hasAnySuggestion) {
          setState(() {
            _errorMessage = 'No English name or student ID could be extracted. Continue with manual entry.';
            _step = _IdScanStep.failed;
            _errorShakeTrigger++;
          });
          return;
        }

        setState(() {
          _step = _IdScanStep.review;
        });
      } on ApiException catch (e) {
        tempBytes = null;
        if (!mounted) return;
        setState(() {
          _errorMessage = _safeScanErrorMessage(e);
          _step = _IdScanStep.failed;
          _errorShakeTrigger++;
        });
      } catch (_) {
        tempBytes = null;
        if (!mounted) return;
        setState(() {
          _errorMessage = 'University ID scan could not be completed. Continue with manual registration.';
          _step = _IdScanStep.failed;
          _errorShakeTrigger++;
        });
      }
    } finally {
      tempBytes = null;
      IdScanScreen._cleanupPickedCacheFiles(
        pickedCacheFiles,
        testPlatformOverride: widget.testPlatformOverride,
      );
      _isBusy = false;
    }
  }

  String _safeScanErrorMessage(ApiException e) {
    if (e.statusCode == 413) {
      return 'The image exceeds the 5 MiB limit. Choose a smaller image or enter details manually.';
    }
    if (e.statusCode == 415) {
      return 'Use a JPEG, PNG, or WebP image. Manual entry is available.';
    }
    if (e.statusCode == 422) {
      return 'The image could not be processed. Try another photo or enter details manually.';
    }
    if (e.statusCode == 503) {
      return 'University ID scan is currently unavailable. Continue with manual registration.';
    }
    if (e.statusCode == 504) {
      return 'ID scan timed out. Continue with manual registration or try another photo.';
    }
    if (e.isNetworkError) {
      return 'Could not reach the server for ID scan. Continue with manual registration.';
    }
    return 'University ID scan failed. Continue with manual registration.';
  }

  String? _validateReviewedName(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Enter your full name or choose Enter manually instead.';
    }
    if (trimmed.length > 160) {
      return 'Name must be 160 characters or fewer.';
    }
    return null;
  }

  String? _validateReviewedStudentNumber(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    if (trimmed.length > 40) {
      return 'Student ID must be 40 characters or fewer.';
    }
    if (!RegExp(r'^[A-Za-z0-9_/-]+$').hasMatch(trimmed)) {
      return 'Use only letters, digits, or (-, _, /).';
    }
    return null;
  }

  void _confirmSuggestions() {
    if (!_reviewFormKey.currentState!.validate()) return;
    Navigator.of(context).pop(
      OcrPrefillSelection(
        fullName: _nameController.text.trim(),
        studentNumber: _studentNumberController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: GtColors.offWhite,
      body: Stack(
        children: [
          const Positioned.fill(
            child: GtCanvasBackdrop(variant: GtCanvasVariant.auth),
          ),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
                  child: Row(
                    children: [
                      _HeaderBackButton(
                        onTap: _isBusy
                            ? null
                            : () => Navigator.of(context).pop(),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'University ID helper',
                          style: GtTheme.display(
                            size: 19,
                            weight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: switch (_step) {
                    _IdScanStep.intro => _buildIntro(context),
                    _IdScanStep.scanning => _buildScanning(),
                    _IdScanStep.review => _buildReview(),
                    _IdScanStep.failed => _buildFailed(),
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIntro(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 8, 22, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GtRiseIn(
                  child: Center(
                    child: SizedBox(
                      width: 180,
                      height: 148,
                      child: CustomPaint(painter: _IdCardIllustrationPainter()),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'SCAN UNIVERSITY ID',
                  style: GtTheme.body(
                    size: 12,
                    weight: FontWeight.w700,
                    color: GtColors.burgundy,
                    letterSpacing: 1.3,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Scan your university ID',
                  style: GtTheme.display(size: 28, weight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  'Prefill your name and student ID before registering.',
                  style: GtTheme.body(size: 15, color: GtColors.mutedInk),
                ),
                const SizedBox(height: 18),
                const _DisclosureRow(
                  icon: Icons.badge_outlined,
                  title: 'Reads two English fields only',
                  subtitle: 'English full name and student ID only.',
                ),
                const SizedBox(height: 12),
                const _DisclosureRow(
                  icon: Icons.edit_outlined,
                  title: 'Suggestion only — you review first',
                  subtitle:
                      'Check and edit suggested values before continuing.',
                ),
                const SizedBox(height: 12),
                const _DisclosureRow(
                  icon: Icons.shield_outlined,
                  title: 'Not an identity check · photo not saved',
                  subtitle: 'JPEG, PNG, or WebP (max 5 MiB). Cleared right after scan.',
                  blueTile: true,
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 52,
                child: FilledButton.icon(
                  key: const Key('id_scan_choose_image_button'),
                  onPressed: _pickAndScanImage,
                  icon: const Icon(Icons.photo_library_outlined, size: 18),
                  label: const Text('Choose ID image'),
                ),
              ),
              const SizedBox(height: 6),
              TextButton(
                key: const Key('id_scan_manual_fallback_button'),
                onPressed: () => Navigator.of(context).pop(),
                style: TextButton.styleFrom(minimumSize: const Size(48, 46)),
                child: const Text('Enter details manually'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildScanning() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 24),
      child: Column(
        children: [
          const Spacer(),
          const GtRingSpinner(
            size: 46,
            color: GtColors.burgundy,
            strokeWidth: 3.5,
          ),
          const SizedBox(height: 22),
          Text(
            'Reading your card…',
            textAlign: TextAlign.center,
            style: GtTheme.display(size: 24, weight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            'Extracting English name and student ID. Photo stays in memory only.',
            textAlign: TextAlign.center,
            style: GtTheme.body(size: 14, color: GtColors.mutedInk),
          ),
          const Spacer(),
        ],
      ),
    );
  }

  Widget _buildReview() {
    final result = _lastResult;
    final isPartial =
        (result?.manualEntryRequired ?? false) ||
        _nameController.text.trim().isEmpty ||
        _studentNumberController.text.trim().isEmpty;

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 8, 22, 16),
            child: Form(
              key: _reviewFormKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'REVIEW SUGGESTIONS',
                    style: GtTheme.body(
                      size: 12,
                      weight: FontWeight.w700,
                      color: GtColors.burgundy,
                      letterSpacing: 1.3,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Review extracted details',
                    style: GtTheme.display(size: 26, weight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Edit any misread text before continuing.',
                    style: GtTheme.body(size: 14, color: GtColors.mutedInk),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    key: const Key('ocr_review_notice'),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isPartial ? GtColors.offWhite : GtColors.softBlush,
                      borderRadius: BorderRadius.circular(GtTheme.radiusMedium),
                      border: Border.all(
                        color: isPartial
                            ? GtColors.outlineInk.withValues(alpha: 0.45)
                            : GtColors.cardBorder,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          isPartial
                              ? Icons.warning_amber_rounded
                              : Icons.visibility_outlined,
                          size: 20,
                          color: isPartial
                              ? GtColors.roseChipInk
                              : GtColors.burgundy,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            isPartial
                                ? 'Partial suggestion — check the value and fill any missing field.'
                                : 'Suggested values only — verify against your card before registering.',
                            style: GtTheme.body(
                              size: 13,
                              weight: FontWeight.w500,
                              color: GtColors.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Full name (suggested)',
                    style: GtTheme.body(size: 14, weight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  TextFormField(
                    key: const Key('ocr_review_name_field'),
                    controller: _nameController,
                    validator: _validateReviewedName,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      hintText: 'Enter English full name',
                      helperText: 'Suggested from card · tap to correct',
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Student ID (suggested, optional)',
                    style: GtTheme.body(size: 14, weight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  TextFormField(
                    key: const Key('ocr_review_student_id_field'),
                    controller: _studentNumberController,
                    validator: _validateReviewedStudentNumber,
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(
                      hintText: 'University student ID',
                      helperText: 'Suggested from card · tap to correct',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextButton.icon(
                    key: const Key('ocr_retake_button'),
                    onPressed: _pickAndScanImage,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Choose another image'),
                  ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 52,
                child: FilledButton(
                  key: const Key('ocr_confirm_button'),
                  onPressed: _confirmSuggestions,
                  child: const Text('Confirm and use suggestions'),
                ),
              ),
              const SizedBox(height: 6),
              TextButton(
                key: const Key('ocr_manual_button'),
                onPressed: () => Navigator.of(context).pop(),
                style: TextButton.styleFrom(minimumSize: const Size(48, 46)),
                child: const Text('Enter manually instead'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFailed() {
    final msg =
        _errorMessage ??
        'We could not read your university ID. Try another photo or enter your details manually.';
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 16),
            child: Column(
              children: [
                SizedBox(
                  width: 180,
                  height: 148,
                  child: CustomPaint(painter: _IdCardIllustrationPainter()),
                ),
                const SizedBox(height: 14),
                Text(
                  'We couldn’t read your card',
                  textAlign: TextAlign.center,
                  style: GtTheme.display(size: 25, weight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Text(
                  'Try a clearer image or enter your details manually.',
                  textAlign: TextAlign.center,
                  style: GtTheme.body(size: 14, color: GtColors.mutedInk),
                ),
                const SizedBox(height: 18),
                GtShakeError(
                  shakeTrigger: _errorShakeTrigger,
                  child: Container(
                    key: const Key('ocr_failed_banner'),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: GtColors.errorBg,
                      borderRadius: BorderRadius.circular(GtTheme.radiusMedium),
                      border: Border.all(
                        color: GtColors.supportingRed.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.error_outline_rounded,
                          size: 20,
                          color: GtColors.supportingRed,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            msg,
                            style: GtTheme.body(
                              size: 13,
                              weight: FontWeight.w600,
                              color: GtColors.supportingRed,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 52,
                child: FilledButton(
                  key: const Key('ocr_retry_button'),
                  onPressed: _pickAndScanImage,
                  child: const Text('Choose another image'),
                ),
              ),
              const SizedBox(height: 6),
              TextButton(
                key: const Key('ocr_manual_fallback_button'),
                onPressed: () => Navigator.of(context).pop(),
                style: TextButton.styleFrom(minimumSize: const Size(48, 46)),
                child: const Text('Continue with manual entry'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HeaderBackButton extends StatelessWidget {
  const _HeaderBackButton({required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Back',
      child: Material(
        color: GtColors.surfaceWhite,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(GtTheme.radiusControl),
          side: const BorderSide(color: GtColors.cardBorder),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(GtTheme.radiusControl),
          child: const SizedBox(
            width: 44,
            height: 44,
            child: Icon(
              Icons.chevron_left_rounded,
              size: 22,
              color: GtColors.ink,
            ),
          ),
        ),
      ),
    );
  }
}

class _DisclosureRow extends StatelessWidget {
  const _DisclosureRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.blueTile = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool blueTile;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: blueTile ? GtColors.statusBlueBg : GtColors.softBlush,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            icon,
            size: 20,
            color: blueTile ? GtColors.statusCobalt : GtColors.burgundy,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: GtTheme.body(size: 14, weight: FontWeight.w700),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: GtTheme.body(size: 12.5, color: GtColors.mutedInk),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _IdCardIllustrationPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 220.0;
    final sy = size.height / 180.0;
    canvas.save();
    canvas.scale(sx, sy);

    final blob = Path()
      ..moveTo(30, 120)
      ..cubicTo(10, 70, 60, 20, 120, 26)
      ..cubicTo(180, 32, 212, 76, 196, 126)
      ..cubicTo(180, 176, 106, 180, 66, 166)
      ..cubicTo(26, 152, 38, 140, 30, 120)
      ..close();
    canvas.drawPath(blob, Paint()..color = GtColors.softBlush);

    final cardRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(46, 48, 128, 84),
      const Radius.circular(14),
    );
    canvas.drawRRect(cardRect, Paint()..color = GtColors.surfaceWhite);
    canvas.drawRRect(
      cardRect,
      Paint()
        ..color = GtColors.burgundy
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );

    canvas.drawCircle(
      const Offset(80, 84),
      14,
      Paint()..color = GtColors.softBlush,
    );
    canvas.drawCircle(
      const Offset(80, 84),
      14,
      Paint()
        ..color = GtColors.burgundy
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );

    final linePaint = Paint()
      ..color = GtColors.cardBorder
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(104, 76), const Offset(154, 76), linePaint);
    canvas.drawLine(const Offset(104, 90), const Offset(140, 90), linePaint);
    canvas.drawLine(const Offset(62, 114), const Offset(158, 114), linePaint);

    final cornerPaint = Paint()
      ..color = GtColors.accentCrimson
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final corner in [
      Path()
        ..moveTo(36, 40)
        ..lineTo(36, 30)
        ..lineTo(46, 30),
      Path()
        ..moveTo(184, 40)
        ..lineTo(184, 30)
        ..lineTo(174, 30),
      Path()
        ..moveTo(36, 140)
        ..lineTo(36, 150)
        ..lineTo(46, 150),
      Path()
        ..moveTo(184, 140)
        ..lineTo(184, 150)
        ..lineTo(174, 150),
    ]) {
      canvas.drawPath(corner, cornerPaint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
