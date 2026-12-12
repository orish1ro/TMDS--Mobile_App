import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../services/app_data.dart';

/// Displays a material receipt photo from either a private Supabase Storage
/// path (`receipts/...`, downloaded as bytes and cached in memory) or a legacy
/// local/`blob:` path.
class ReceiptImage extends StatefulWidget {
  const ReceiptImage({
    required this.path,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.compact = false,
    super.key,
  });

  final String path;
  final double? width;
  final double? height;
  final BoxFit fit;
  final bool compact;

  @override
  State<ReceiptImage> createState() => _ReceiptImageState();
}

class _ReceiptImageState extends State<ReceiptImage> {
  Future<Uint8List>? _bytesFuture;

  @override
  void initState() {
    super.initState();
    _initFuture();
  }

  @override
  void didUpdateWidget(covariant ReceiptImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) {
      _initFuture();
    }
  }

  void _initFuture() {
    if (AppData.isStorageReceiptPath(widget.path)) {
      _bytesFuture = AppData.instance.downloadReceiptBytes(widget.path);
    } else {
      _bytesFuture = null;
    }
  }

  String _shortErrorReason(Object? error) {
    if (error == null) return '';
    var text = error.toString().trim();
    if (text.startsWith('Exception: ')) {
      text = text.substring('Exception: '.length).trim();
    }
    if (text.length > 90) {
      text = '${text.substring(0, 87)}...';
    }
    return text;
  }

  Widget _buildLoading(BuildContext context) {
    return Container(
      width: widget.width,
      height: widget.height ?? (widget.compact ? 48 : 160),
      color: AppColors.ofField(context),
      alignment: Alignment.center,
      child: SizedBox(
        width: widget.compact ? 18 : 28,
        height: widget.compact ? 18 : 28,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: AppColors.ofMaroonAccent(context),
        ),
      ),
    );
  }

  Widget _buildError(
    BuildContext context, {
    required String message,
    String? detail,
  }) {
    if (widget.compact) {
      return Container(
        width: widget.width,
        height: widget.height,
        color: AppColors.ofCream(context),
        alignment: Alignment.center,
        child: Icon(
          Icons.receipt_long_outlined,
          color: AppColors.ofMaroonAccent(context),
          size: 22,
        ),
      );
    }
    final theme = Theme.of(context);
    return Container(
      width: widget.width,
      height: widget.height ?? 140,
      color: AppColors.ofField(context),
      padding: const EdgeInsets.all(AppSpacing.lg),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.broken_image_outlined,
            size: 36,
            color: AppColors.ofMuted(context),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.ofMuted(context),
            ),
          ),
          if (detail != null && detail.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              detail,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                color: AppColors.ofMuted(context),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (AppData.isStorageReceiptPath(widget.path)) {
      return FutureBuilder<Uint8List>(
        future: _bytesFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return _buildLoading(context);
          }
          if (snapshot.hasError ||
              !snapshot.hasData ||
              snapshot.data!.isEmpty) {
            return _buildError(
              context,
              message: 'Could not load receipt photo',
              detail: _shortErrorReason(snapshot.error),
            );
          }
          return Image.memory(
            snapshot.data!,
            width: widget.width,
            height: widget.height,
            fit: widget.fit,
            errorBuilder: (context, error, stackTrace) => _buildError(
              context,
              message: 'Could not load receipt photo',
              detail: _shortErrorReason(error),
            ),
          );
        },
      );
    }

    // Legacy local file or blob: path (never loaded from Storage)
    const unavailableMsg = 'Photo unavailable, please add it again';
    if (kIsWeb || widget.path.trim().startsWith('blob:')) {
      if (widget.compact) {
        return Container(
          width: widget.width,
          height: widget.height,
          color: AppColors.ofCream(context),
          alignment: Alignment.center,
          child: Icon(
            Icons.receipt_long_outlined,
            color: AppColors.ofMaroonAccent(context),
            size: 22,
          ),
        );
      }
      return _buildError(context, message: unavailableMsg);
    }

    return Image.file(
      File(widget.path),
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      errorBuilder: (context, error, stackTrace) =>
          _buildError(context, message: unavailableMsg),
    );
  }
}
