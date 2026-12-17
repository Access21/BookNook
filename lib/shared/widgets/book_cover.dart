import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_theme.dart';
import '../models/book.dart';

/// A book cover thumbnail. Shows the stored cover image, or a soft pink
/// generated cover with the title when there is no image.
class BookCover extends ConsumerWidget {
  const BookCover({
    super.key,
    required this.book,
    required this.width,
    this.height,
    this.borderRadius = AppRadii.cover,
    this.showShadow = true,
  });

  final Book book;
  final double width;

  /// Defaults to a 2:3 book shape.
  final double? height;
  final BorderRadius borderRadius;
  final bool showShadow;

  double get _height => height ?? width * 1.5;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final file = ref.watch(coverStorageProvider).resolve(book.coverPath);
    final devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
    final generated = GeneratedCover(
      title: book.title,
      author: book.author,
      width: width,
      height: _height,
    );

    final Widget image = file == null
        ? generated
        : Image.file(
            file,
            width: width,
            height: _height,
            fit: BoxFit.cover,
            cacheWidth: (width * devicePixelRatio).round(),
            gaplessPlayback: true,
            errorBuilder: (context, error, stackTrace) => generated,
          );

    return Semantics(
      label: 'Cover of ${book.title}',
      image: true,
      child: Container(
        width: width,
        height: _height,
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          boxShadow: showShadow
              ? [
                  BoxShadow(
                    color: AppColors.text.withValues(alpha: 0.16),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: ClipRRect(borderRadius: borderRadius, child: image),
      ),
    );
  }
}

/// A placeholder cover in the BookNook palette.
class GeneratedCover extends StatelessWidget {
  const GeneratedCover({
    super.key,
    required this.title,
    required this.author,
    required this.width,
    required this.height,
  });

  final String title;
  final String author;
  final double width;
  final double height;

  static const List<List<Color>> _gradients = [
    [AppColors.softPink, AppColors.pastelPink],
    [AppColors.background, AppColors.softPink],
    [AppColors.pastelPink, AppColors.softPink],
    [AppColors.surface, AppColors.pastelPink],
  ];

  @override
  Widget build(BuildContext context) {
    final colors = _gradients[title.hashCode.abs() % _gradients.length];
    final compact = width < 70;
    final titleSize = (width / 7.5).clamp(8.0, 18.0);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
      ),
      padding: EdgeInsets.all(compact ? 4 : width * 0.09),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: compact ? 4 : 5,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppTheme.headingFont,
                fontSize: titleSize,
                height: 1.15,
                fontWeight: FontWeight.w600,
                color: AppColors.text,
              ),
            ),
          ),
          if (!compact && author.isNotEmpty)
            Text(
              author,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: (titleSize * 0.7).clamp(8.0, 13.0),
                color: AppColors.text,
              ),
            ),
          Align(
            alignment: Alignment.bottomRight,
            child: Icon(
              Icons.favorite_rounded,
              size: compact ? 10 : (width / 8).clamp(10.0, 20.0),
              color: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }
}

/// A cover loaded from the internet (search results, free ebooks), with the
/// generated cover as a fallback while offline or when there is no image.
class NetworkCover extends StatelessWidget {
  const NetworkCover({
    super.key,
    required this.url,
    required this.title,
    this.author = '',
    required this.width,
    this.height,
    this.borderRadius = AppRadii.cover,
  });

  final String? url;
  final String title;
  final String author;
  final double width;
  final double? height;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final coverHeight = height ?? width * 1.5;
    final fallback = GeneratedCover(
      title: title,
      author: author,
      width: width,
      height: coverHeight,
    );
    final link = url;
    final Widget image = link == null
        ? fallback
        : Image.network(
            link,
            width: width,
            height: coverHeight,
            fit: BoxFit.cover,
            cacheWidth: (width * MediaQuery.devicePixelRatioOf(context))
                .round(),
            errorBuilder: (context, error, stackTrace) => fallback,
            loadingBuilder: (context, child, progress) => progress == null
                ? child
                : SizedBox(
                    width: width,
                    height: coverHeight,
                    child: const ColoredBox(color: AppColors.softPink),
                  ),
          );
    return Semantics(
      label: 'Cover of $title',
      image: true,
      child: Container(
        width: width,
        height: coverHeight,
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          boxShadow: [
            BoxShadow(
              color: AppColors.text.withValues(alpha: 0.16),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: ClipRRect(borderRadius: borderRadius, child: image),
      ),
    );
  }
}
