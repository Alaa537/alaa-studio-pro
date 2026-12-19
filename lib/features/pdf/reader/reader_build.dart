part of 'pdf_reader_pro.dart';

/// Reader layout (chrome stack + the three page layouts), split from the
/// main state class to keep files reviewable.
extension _ReaderBuild on _PdfReaderProState {
  Widget _buildReader(BuildContext context) {
    final mode = _effectiveMode(context);
    return Stack(
      children: [
        Positioned.fill(child: _buildPages(context, mode)),
        if (_state.brightness < 1)
          Positioned.fill(
            child: IgnorePointer(
              child: ColoredBox(
                color: Colors.black.withValues(
                  alpha: (1 - _state.brightness) * 0.75,
                ),
              ),
            ),
          ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: AnimatedSlide(
            offset: _chromeVisible ? Offset.zero : const Offset(0, -1.2),
            duration: const Duration(milliseconds: 220),
            child: ReaderTopBar(
              title: widget.name,
              bookmarked: _state.bookmarks.contains(_page),
              annotating: _annotateMode,
              onBack: () => Navigator.pop(context),
              onSearch: _openSearch,
              onToggleBookmark: () {
                final next = {..._state.bookmarks};
                if (!next.remove(_page)) next.add(_page);
                _updateState(_state.copyWith(bookmarks: next));
              },
              onBookmarks: () async {
                final page = await showBookmarksSheet(
                  context,
                  bookmarks: _state.bookmarks,
                  onRemove: (p) => _updateState(
                    _state.copyWith(bookmarks: {..._state.bookmarks}..remove(p)),
                  ),
                );
                if (page != null) _goToPage(page);
              },
              onDisplaySettings: () => showDisplaySettingsSheet(
                context,
                state: _state,
                onChanged: (next) {
                  final modeChanged = next.mode != _mode;
                  _updateState(next);
                  if (modeChanged) {
                    WidgetsBinding.instance.addPostFrameCallback(
                      (_) => _jumpToPage(_page, animate: false),
                    );
                  }
                },
              ),
              onToggleAnnotate: _toggleAnnotate,
              onShare: () async {
                try {
                  await shareFile(widget.path);
                } catch (e) {
                  if (context.mounted) showError(context, e, 'المشاركة');
                }
              },
            ),
          ),
        ),
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: AnimatedSlide(
            offset: _chromeVisible ? Offset.zero : const Offset(0, 1.4),
            duration: const Duration(milliseconds: 220),
            child: _annotateMode
                ? SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: AnnotationToolbar(
                        engine: _engine,
                        saving: _saving,
                        onSaveCopy: _saveAnnotatedCopy,
                        onClearPage: () => _engine.clearPage(_page),
                      ),
                    ),
                  )
                : ReaderBottomBar(
                    page: _page,
                    pageCount: _pageCount,
                    onPageSelected: _goToPage,
                    onSliderPage: (page) {
                      _onPageChanged(page);
                      _jumpToPage(page, animate: false);
                    },
                    onIndicatorTap: () async {
                      final page = await showGoToPageDialog(
                        context,
                        pageCount: _pageCount,
                        current: _page,
                      );
                      if (page != null) _goToPage(page);
                    },
                  ),
          ),
        ),
      ],
    );
  }

  List<(double, double, double, double)> _highlightsFor(int page) => [
    for (final hit in _hits)
      if (hit.page == page && hit.rectNorm != null) hit.rectNorm!,
  ];

  Widget _pageWidget(int page) => ReaderPage(
    renderer: _renderer,
    page: page,
    theme: _state.theme,
    engine: _engine,
    onTextTap: _onTextTap,
    highlights: _highlightsFor(page),
  );

  Widget _buildPages(BuildContext context, ReaderMode mode) {
    switch (mode) {
      case ReaderMode.vertical:
        return LayoutBuilder(
          builder: (context, constraints) {
            _verticalWidth = constraints.maxWidth;
            return ZoomablePage(
              annotating: _annotateMode,
              panOnlyWhenZoomed: true,
              onTap: () => _rebuild(() => _chromeVisible = !_chromeVisible),
              child: ListView.builder(
                controller: _scrollController,
                physics: _annotateMode
                    ? const NeverScrollableScrollPhysics()
                    : const ClampingScrollPhysics(),
                padding: const EdgeInsets.only(top: 72, bottom: 96),
                itemCount: _pageCount,
                itemBuilder: (context, i) => Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  child: _pageWidget(i),
                ),
              ),
            );
          },
        );
      case ReaderMode.horizontal:
        _pageController ??= PageController(initialPage: _page);
        return PageView.builder(
          controller: _pageController,
          physics: _annotateMode
              ? const NeverScrollableScrollPhysics()
              : const PageScrollPhysics(),
          itemCount: _pageCount,
          onPageChanged: _onPageChanged,
          itemBuilder: (context, i) => Padding(
            padding: const EdgeInsets.fromLTRB(12, 64, 12, 84),
            child: ZoomablePage(
              annotating: _annotateMode,
              onTap: () => _rebuild(() => _chromeVisible = !_chromeVisible),
              child: Center(child: _pageWidget(i)),
            ),
          ),
        );
      case ReaderMode.spread:
        _spreadController ??= PageController(initialPage: _page ~/ 2);
        final spreads = (_pageCount + 1) ~/ 2;
        return PageView.builder(
          controller: _spreadController,
          physics: _annotateMode
              ? const NeverScrollableScrollPhysics()
              : const PageScrollPhysics(),
          itemCount: spreads,
          onPageChanged: (s) =>
              _onPageChanged((s * 2).clamp(0, _pageCount - 1)),
          itemBuilder: (context, s) {
            final first = s * 2;
            final second = first + 1;
            return Padding(
              padding: const EdgeInsets.fromLTRB(12, 64, 12, 84),
              child: ZoomablePage(
                annotating: _annotateMode,
                onTap: () =>
                    _rebuild(() => _chromeVisible = !_chromeVisible),
                child: Row(
                  // RTL: first child sits on the right, like an Arabic book.
                  children: [
                    Expanded(child: Center(child: _pageWidget(first))),
                    const SizedBox(width: 10),
                    Expanded(
                      child: second < _pageCount
                          ? Center(child: _pageWidget(second))
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            );
          },
        );
    }
  }
}
