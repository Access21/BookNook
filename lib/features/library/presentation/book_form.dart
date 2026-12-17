import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/database/database_providers.dart';
import '../../../core/services/cover_storage.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/app_dates.dart';
import '../../../core/utils/isbn.dart';
import '../../../shared/models/book.dart';
import '../../../shared/models/book_format.dart';
import '../../../shared/models/reading_status.dart';
import '../../../shared/widgets/book_cover.dart';
import '../../../shared/widgets/common.dart';
import '../domain/book_rules.dart';
import '../library_providers.dart';
import 'book_dialogs.dart';

/// The add/edit book form. Used by the Add Book tab and the edit screen.
class BookForm extends ConsumerStatefulWidget {
  const BookForm({
    super.key,
    this.initial,
    this.prefill,
    this.temporaryCoverPath,
    this.header,
    required this.submitLabel,
    required this.onSaved,
  });

  /// The book being edited, or null to add a new one.
  final Book? initial;

  /// Values for a new book, for example from an online search. Ignored when
  /// [initial] is set.
  final Book? prefill;

  /// A cover downloaded for [prefill]. It is deleted again if the reader
  /// leaves without saving or picks another cover.
  final String? temporaryCoverPath;

  /// Shown above the form fields (for example online search shortcuts).
  final Widget? header;
  final String submitLabel;
  final void Function(Book saved) onSaved;

  @override
  ConsumerState<BookForm> createState() => _BookFormState();
}

class _BookFormState extends ConsumerState<BookForm> {
  final _formKey = GlobalKey<FormState>();
  late final Book _base;

  late final TextEditingController _title;
  late final TextEditingController _author;
  late final TextEditingController _totalPages;
  late final TextEditingController _currentPage;
  late final TextEditingController _totalHours;
  late final TextEditingController _totalMinutes;
  late final TextEditingController _listenedHours;
  late final TextEditingController _listenedMinutes;
  late final TextEditingController _genre;
  late final TextEditingController _isbn13;
  late final TextEditingController _isbn10;
  late final TextEditingController _publisher;
  late final TextEditingController _publishedDate;
  late final TextEditingController _language;
  late final TextEditingController _description;
  late final TextEditingController _review;
  late final TextEditingController _notes;

  late BookFormat _format;
  late ReadingStatus _status;
  DateTime? _dateStarted;
  DateTime? _dateFinished;
  int? _rating;
  late bool _favorite;
  String? _coverPath;

  /// Covers copied into storage while this form was open. Any that are not
  /// used by the saved book are cleaned up.
  final List<String> _importedCovers = [];
  late final CoverStorage _coverStorage;
  bool _saved = false;
  bool _saving = false;

  bool get _isNew => widget.initial == null;

  @override
  void initState() {
    super.initState();
    _coverStorage = ref.read(coverStorageProvider);
    final book = widget.initial ?? widget.prefill ?? Book.create(title: '');
    final temporaryCover = widget.temporaryCoverPath;
    if (widget.initial == null && temporaryCover != null) {
      _importedCovers.add(temporaryCover);
    }
    _base = book;
    String number(int value) => value > 0 ? '$value' : '';
    _title = TextEditingController(text: book.title);
    _author = TextEditingController(text: book.author);
    _totalPages = TextEditingController(text: number(book.totalPages));
    _currentPage = TextEditingController(text: number(book.currentPage));
    _totalHours = TextEditingController(text: number(book.totalMinutes ~/ 60));
    _totalMinutes = TextEditingController(text: number(book.totalMinutes % 60));
    _listenedHours = TextEditingController(
      text: number(book.listenedMinutes ~/ 60),
    );
    _listenedMinutes = TextEditingController(
      text: number(book.listenedMinutes % 60),
    );
    _genre = TextEditingController(text: book.genre ?? '');
    _isbn13 = TextEditingController(text: book.isbn13 ?? '');
    _isbn10 = TextEditingController(text: book.isbn10 ?? '');
    _publisher = TextEditingController(text: book.publisher ?? '');
    _publishedDate = TextEditingController(text: book.publishedDate ?? '');
    _language = TextEditingController(text: book.language ?? '');
    _description = TextEditingController(text: book.description ?? '');
    _review = TextEditingController(text: book.review ?? '');
    _notes = TextEditingController(text: book.notes ?? '');
    _format = book.format;
    _status = book.status;
    _dateStarted = book.dateStarted;
    _dateFinished = book.dateFinished;
    _rating = book.rating;
    _favorite = book.isFavorite;
    _coverPath = book.coverPath;
  }

  @override
  void dispose() {
    if (!_saved) {
      for (final path in _importedCovers) {
        _coverStorage.delete(path);
      }
    }
    for (final controller in [
      _title,
      _author,
      _totalPages,
      _currentPage,
      _totalHours,
      _totalMinutes,
      _listenedHours,
      _listenedMinutes,
      _genre,
      _isbn13,
      _isbn10,
      _publisher,
      _publishedDate,
      _language,
      _description,
      _review,
      _notes,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  static int _parse(TextEditingController controller) =>
      int.tryParse(controller.text.trim()) ?? 0;

  int get _totalMinutesValue =>
      _parse(_totalHours) * 60 + _parse(_totalMinutes);

  int get _listenedMinutesValue =>
      _parse(_listenedHours) * 60 + _parse(_listenedMinutes);

  DateTime get _today => AppDates.dateOnly(DateTime.now());

  void _setStatus(ReadingStatus status) {
    setState(() {
      _status = status;
      switch (status) {
        case ReadingStatus.reading:
        case ReadingStatus.paused:
          _dateStarted ??= _today;
          _dateFinished = null;
        case ReadingStatus.completed:
          _dateFinished ??= _today;
          final started = _dateStarted;
          if (started != null && AppDates.isAfterDay(started, _dateFinished!)) {
            _dateStarted = _dateFinished;
          }
          final total = _parse(_totalPages);
          if (total > 0) {
            _currentPage.text = '$total';
          }
          final totalMinutes = _totalMinutesValue;
          if (totalMinutes > 0) {
            _listenedHours.text = '${totalMinutes ~/ 60}';
            _listenedMinutes.text = '${totalMinutes % 60}';
          }
        case ReadingStatus.wantToRead:
        case ReadingStatus.abandoned:
          _dateFinished = null;
      }
    });
  }

  Book _compose() {
    var totalPages = _parse(_totalPages);
    var currentPage = _parse(_currentPage);
    if (_format.isAudio && totalPages > 0 && currentPage > totalPages) {
      // Hidden page fields of an audiobook must not block saving.
      currentPage = totalPages;
    }
    if (totalPages < 0) {
      totalPages = 0;
    }
    return _base.copyWith(
      title: _title.text,
      author: _author.text,
      format: _format,
      status: _status,
      totalPages: totalPages,
      currentPage: currentPage,
      totalMinutes: _totalMinutesValue,
      listenedMinutes: _listenedMinutesValue,
      dateStarted: _status == ReadingStatus.wantToRead
          ? _base.dateStarted
          : _dateStarted,
      dateFinished: _status == ReadingStatus.completed ? _dateFinished : null,
      rating: _rating,
      isFavorite: _favorite,
      coverPath: _coverPath,
      genre: _genre.text,
      isbn13: _isbn13.text,
      isbn10: _isbn10.text,
      publisher: _publisher.text,
      publishedDate: _publishedDate.text,
      language: _language.text,
      description: _description.text,
      review: _review.text,
      notes: _notes.text,
    );
  }

  String? get _dateError {
    final started = _dateStarted;
    final finished = _dateFinished;
    if (_status == ReadingStatus.completed &&
        started != null &&
        finished != null &&
        AppDates.isAfterDay(started, finished)) {
      return 'The finish date cannot be earlier than the start date.';
    }
    return null;
  }

  Future<void> _pickCover() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 900,
        maxHeight: 1350,
        imageQuality: 85,
      );
      if (picked == null || !mounted) {
        return;
      }
      final relative = await _coverStorage.importImage(picked.path);
      if (!mounted) {
        return;
      }
      setState(() {
        _coverPath = relative;
        _importedCovers.add(relative);
      });
    } on Object {
      if (mounted) {
        showMessage(context, 'Couldn\'t add that image. Please try another.');
      }
    }
  }

  Future<void> _pickDate({required bool finish}) async {
    final today = _today;
    final current = finish ? _dateFinished : _dateStarted;
    final first = finish ? (_dateStarted ?? DateTime(1900)) : DateTime(1900);
    final initial = current ?? today;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(first) ? first : initial,
      firstDate: first,
      lastDate: today,
      helpText: finish ? 'Date finished' : 'Date started',
    );
    if (picked == null || !mounted) {
      return;
    }
    setState(() {
      if (finish) {
        _dateFinished = picked;
      } else {
        _dateStarted = picked;
      }
    });
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) {
      showMessage(context, 'Please check the highlighted fields.');
      return;
    }
    final book = _compose();
    final errors = BookRules.validate(book, DateTime.now());
    if (errors.isNotEmpty) {
      showMessage(context, errors.first);
      return;
    }

    setState(() => _saving = true);
    final actions = ref.read(bookActionsProvider.notifier);
    try {
      if (_isNew) {
        final matches = await actions.findPossibleDuplicates(book);
        if (!mounted) {
          return;
        }
        if (matches.isNotEmpty) {
          final addAnyway = await confirmPossibleDuplicate(context, matches);
          if (!mounted) {
            return;
          }
          if (!addAnyway) {
            setState(() => _saving = false);
            return;
          }
        }
      }
      final saved = _isNew ? await actions.add(book) : await actions.save(book);
      _saved = true;
      for (final path in _importedCovers) {
        if (path != saved.coverPath) {
          await _coverStorage.delete(path);
        }
      }
      final original = widget.initial?.coverPath;
      if (original != null && original != saved.coverPath) {
        await _coverStorage.delete(original);
      }
      if (!mounted) {
        return;
      }
      setState(() => _saving = false);
      widget.onSaved(saved);
    } on BookValidationException catch (error) {
      if (mounted) {
        setState(() => _saving = false);
        showMessage(context, error.errors.first);
      }
    } on Object {
      if (mounted) {
        setState(() => _saving = false);
        showMessage(context, 'Couldn\'t save the book. Please try again.');
      }
    }
  }

  // Validators -------------------------------------------------------------

  String? _validateTitle(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) {
      return 'Please enter a title';
    }
    if (text.length > BookRules.maxTitleLength) {
      return 'Keep it under ${BookRules.maxTitleLength} characters';
    }
    return null;
  }

  String? Function(String?) _maxLength(int max) => (value) {
    if ((value?.trim().length ?? 0) > max) {
      return 'Keep it under $max characters';
    }
    return null;
  };

  String? _validateTotalPages(String? value) {
    final total = int.tryParse(value?.trim() ?? '') ?? 0;
    if (total > BookRules.maxPages) {
      return 'Up to ${BookRules.maxPages} pages';
    }
    return null;
  }

  String? _validateCurrentPage(String? value) {
    final current = int.tryParse(value?.trim() ?? '') ?? 0;
    final total = _parse(_totalPages);
    if (total > 0 && current > total) {
      return 'More than the total pages';
    }
    return null;
  }

  String? _validateMinutesPart(String? value) {
    final minutes = int.tryParse(value?.trim() ?? '') ?? 0;
    return minutes > 59 ? 'Use 0-59' : null;
  }

  String? _validateListened(String? _) {
    final total = _totalMinutesValue;
    if (total > 0 && _listenedMinutesValue > total) {
      return 'Longer than the audiobook';
    }
    if (total > BookRules.maxMinutes) {
      return 'That is very long. Please check the length.';
    }
    return null;
  }

  String? _validateIsbn13(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) {
      return null;
    }
    return Isbn.isValidIsbn13(text) ? null : 'Not a valid ISBN-13';
  }

  String? _validateIsbn10(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) {
      return null;
    }
    return Isbn.isValidIsbn10(text) ? null : 'Not a valid ISBN-10';
  }

  // UI ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final digits = [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(6),
    ];
    final twoDigits = [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(2),
    ];

    return Form(
      key: _formKey,
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: AppSpacing.screen,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: [
                ContentFrame(
                  maxWidth: AppSpacing.maxFormWidth,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (widget.header != null) ...[
                        widget.header!,
                        const SizedBox(height: AppSpacing.xl),
                      ],
                      _buildBasics(),
                      _label('Format'),
                      SegmentedButton<BookFormat>(
                        segments: [
                          for (final format in BookFormat.values)
                            ButtonSegment(
                              value: format,
                              icon: Icon(format.icon),
                              label: Text(format.shortLabel),
                            ),
                        ],
                        selected: {_format},
                        showSelectedIcon: false,
                        onSelectionChanged: (selection) =>
                            setState(() => _format = selection.first),
                      ),
                      _label('Reading status'),
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: [
                          for (final status in ReadingStatus.values)
                            ChoiceChip(
                              avatar: Icon(
                                status.icon,
                                size: 18,
                                color: AppColors.primaryDark,
                              ),
                              label: Text(status.shortLabel),
                              selected: _status == status,
                              showCheckmark: false,
                              onSelected: (_) => _setStatus(status),
                            ),
                        ],
                      ),
                      _label(
                        _format.isAudio
                            ? 'Length & progress'
                            : 'Pages & progress',
                      ),
                      if (_format.isAudio)
                        _buildAudioFields(twoDigits)
                      else
                        _buildPageFields(digits),
                      if (_status != ReadingStatus.wantToRead) ...[
                        _label('Reading dates'),
                        _DateField(
                          label: 'Date started',
                          icon: Icons.play_circle_outline_rounded,
                          value: _dateStarted,
                          onTap: () => _pickDate(finish: false),
                          onClear: () => setState(() => _dateStarted = null),
                        ),
                        if (_status == ReadingStatus.completed) ...[
                          const SizedBox(height: AppSpacing.sm),
                          _DateField(
                            label: 'Date finished',
                            icon: Icons.event_available_outlined,
                            value: _dateFinished,
                            onTap: () => _pickDate(finish: true),
                          ),
                        ],
                        if (_dateError != null)
                          Padding(
                            padding: const EdgeInsets.only(top: AppSpacing.sm),
                            child: Text(
                              _dateError!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppColors.error,
                              ),
                            ),
                          ),
                      ],
                      _label('Rating & favorite'),
                      Row(
                        children: [
                          StarRating(
                            rating: _rating,
                            onChanged: (value) =>
                                setState(() => _rating = value),
                          ),
                          const Spacer(),
                          IconButton(
                            tooltip: _favorite
                                ? 'Remove from favorites'
                                : 'Mark as favorite',
                            isSelected: _favorite,
                            onPressed: () =>
                                setState(() => _favorite = !_favorite),
                            icon: const Icon(Icons.favorite_border_rounded),
                            selectedIcon: const Icon(
                              Icons.favorite_rounded,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                      _label('Genre'),
                      TextFormField(
                        controller: _genre,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          hintText: 'Fantasy, Romance, Self-help…',
                          prefixIcon: Icon(Icons.sell_outlined),
                        ),
                        validator: _maxLength(BookRules.maxShortTextLength),
                      ),
                      _GenreSuggestions(
                        onSelected: (genre) =>
                            setState(() => _genre.text = genre),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      _buildMoreDetails(),
                      _label('Your thoughts'),
                      TextFormField(
                        controller: _review,
                        minLines: 2,
                        maxLines: 6,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          labelText: 'Review',
                          alignLabelWithHint: true,
                        ),
                        validator: _maxLength(BookRules.maxLongTextLength),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      TextFormField(
                        controller: _notes,
                        minLines: 2,
                        maxLines: 6,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          labelText: 'Notes',
                          alignLabelWithHint: true,
                        ),
                        validator: _maxLength(BookRules.maxLongTextLength),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          _SaveBar(
            label: widget.submitLabel,
            saving: _saving,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.xl, bottom: AppSpacing.sm),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );

  Widget _buildBasics() {
    final preview = _base.copyWith(
      title: _title.text.isEmpty ? 'Your book' : _title.text,
      author: _author.text,
      coverPath: _coverPath,
    );
    final cover = Column(
      children: [
        Tooltip(
          message: 'Choose a cover from your gallery',
          child: InkWell(
            onTap: _pickCover,
            borderRadius: AppRadii.cover,
            child: BookCover(book: preview, width: 96),
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Choose cover',
              onPressed: _pickCover,
              icon: const Icon(Icons.photo_library_outlined),
            ),
            if (_coverPath != null)
              IconButton(
                tooltip: 'Remove cover',
                onPressed: () => setState(() => _coverPath = null),
                icon: const Icon(Icons.hide_image_outlined),
              ),
          ],
        ),
      ],
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        cover,
        const SizedBox(width: AppSpacing.lg),
        Expanded(
          child: Column(
            children: [
              TextFormField(
                controller: _title,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'Title *'),
                validator: _validateTitle,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _author,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'Author'),
                validator: _maxLength(BookRules.maxAuthorLength),
                onChanged: (_) => setState(() {}),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPageFields(List<TextInputFormatter> digits) {
    final total = _parse(_totalPages);
    final current = _parse(_currentPage);
    final progress = _status == ReadingStatus.completed
        ? 1.0
        : total > 0
        ? (current / total).clamp(0.0, 1.0)
        : 0.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextFormField(
                controller: _totalPages,
                keyboardType: TextInputType.number,
                inputFormatters: digits,
                decoration: const InputDecoration(labelText: 'Total pages'),
                validator: _validateTotalPages,
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: TextFormField(
                controller: _currentPage,
                keyboardType: TextInputType.number,
                inputFormatters: digits,
                decoration: const InputDecoration(labelText: 'Current page'),
                validator: _validateCurrentPage,
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        PinkProgressBar(value: progress),
        const SizedBox(height: AppSpacing.xs),
        Text(
          total > 0
              ? '${(progress * 100).floor()}% · '
                    '${(total - current).clamp(0, total)} pages left'
              : 'Add the total pages to track your progress',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _buildAudioFields(List<TextInputFormatter> twoDigits) {
    final hours = [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(4),
    ];
    Widget pair(
      String title,
      TextEditingController h,
      TextEditingController m, {
      String? Function(String?)? validator,
    }) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TextFormField(
              controller: h,
              keyboardType: TextInputType.number,
              inputFormatters: hours,
              decoration: InputDecoration(labelText: '$title (hours)'),
              validator: validator,
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: TextFormField(
              controller: m,
              keyboardType: TextInputType.number,
              inputFormatters: twoDigits,
              decoration: const InputDecoration(labelText: 'Minutes'),
              validator: _validateMinutesPart,
              onChanged: (_) => setState(() {}),
            ),
          ),
        ],
      );
    }

    final total = _totalMinutesValue;
    final progress = _status == ReadingStatus.completed
        ? 1.0
        : total > 0
        ? (_listenedMinutesValue / total).clamp(0.0, 1.0)
        : 0.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        pair('Length', _totalHours, _totalMinutes),
        const SizedBox(height: AppSpacing.md),
        pair(
          'Listened',
          _listenedHours,
          _listenedMinutes,
          validator: _validateListened,
        ),
        const SizedBox(height: AppSpacing.md),
        PinkProgressBar(value: progress),
        const SizedBox(height: AppSpacing.xs),
        Text(
          total > 0
              ? '${(progress * 100).floor()}% listened'
              : 'Add the length to track your listening',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _buildMoreDetails() {
    final hasDetails =
        _isbn13.text.isNotEmpty ||
        _isbn10.text.isNotEmpty ||
        _publisher.text.isNotEmpty ||
        _publishedDate.text.isNotEmpty ||
        _language.text.isNotEmpty ||
        _description.text.isNotEmpty;
    final short = _maxLength(BookRules.maxShortTextLength);
    return SoftCard(
      padding: EdgeInsets.zero,
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        initiallyExpanded: hasDetails,
        leading: const Icon(Icons.info_outline_rounded),
        title: const Text('More details'),
        subtitle: const Text('ISBN, publisher, language, description'),
        childrenPadding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        children: [
          TextFormField(
            controller: _isbn13,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'ISBN-13'),
            validator: _validateIsbn13,
          ),
          const SizedBox(height: AppSpacing.md),
          TextFormField(
            controller: _isbn10,
            keyboardType: TextInputType.text,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(labelText: 'ISBN-10'),
            validator: _validateIsbn10,
          ),
          const SizedBox(height: AppSpacing.md),
          TextFormField(
            controller: _publisher,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Publisher'),
            validator: short,
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextFormField(
                  controller: _publishedDate,
                  decoration: const InputDecoration(
                    labelText: 'Published',
                    hintText: '2019 or 2019-05-14',
                  ),
                  validator: short,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: TextFormField(
                  controller: _language,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Language'),
                  validator: short,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          TextFormField(
            controller: _description,
            minLines: 3,
            maxLines: 8,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Description',
              alignLabelWithHint: true,
            ),
            validator: _maxLength(BookRules.maxLongTextLength),
          ),
        ],
      ),
    );
  }
}

class _GenreSuggestions extends ConsumerWidget {
  const _GenreSuggestions({required this.onSelected});

  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final genres = ref.watch(genresProvider);
    return genres.when(
      skipLoadingOnReload: true,
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (list) {
        if (list.isEmpty) {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm),
          child: Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              for (final genre in list.take(12))
                ActionChip(
                  label: Text(genre),
                  onPressed: () => onSelected(genre),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.icon,
    required this.value,
    required this.onTap,
    this.onClear,
  });

  final String label;
  final IconData icon;
  final DateTime? value;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final date = value;
    return SoftCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: [
          Icon(icon, color: AppColors.primary),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: Theme.of(context).textTheme.bodySmall),
                Text(
                  date == null ? 'Tap to choose' : AppDates.formatDate(date),
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ],
            ),
          ),
          if (date != null && onClear != null)
            IconButton(
              tooltip: 'Clear $label',
              onPressed: onClear,
              icon: const Icon(Icons.close_rounded),
            )
          else
            const Padding(
              padding: EdgeInsets.all(AppSpacing.md),
              child: Icon(Icons.edit_calendar_outlined, size: 20),
            ),
        ],
      ),
    );
  }
}

class _SaveBar extends StatelessWidget {
  const _SaveBar({
    required this.label,
    required this.saving,
    required this.onPressed,
  });

  final String label;
  final bool saving;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.background,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.md,
          ),
          child: ContentFrame(
            maxWidth: AppSpacing.maxFormWidth,
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: saving ? null : onPressed,
                icon: saving
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.onDark,
                        ),
                      )
                    : const Icon(Icons.check_rounded),
                label: Text(label),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
