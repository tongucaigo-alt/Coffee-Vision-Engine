part of 'contribution_home.dart';

extension _UmayHomeGuides on _ContributionHomeState {
  Widget _buildAtlas() {
    final inFlow = _flowOpen && _draft != null;
    final id = inFlow
        ? 'photos'
        : _hasTarot && _tab == 1
        ? 'tarot'
        : _hasMoon && _tab == _moonTab
        ? 'moon-home'
        : _tab == _historyTab
        ? (_recordsSection == 1 ? 'tarot-records' : 'records')
        : _tab == _settingsTab
        ? 'settings'
        : 'home';
    final definition = umayAppGuides.where((g) => g.id == id).first;
    final replay = UmayGuideScope.maybeOf(context)?.requestedReplay;
    final wallet = DreamStoneScope.watch(context);
    final moonLocked =
        id == 'moon-home' &&
        DreamStoneScope.enabled(context) &&
        wallet?.moonOpen != true;
    return UmayGuideOnce(
      id: id,
      steps: id == 'photos' && _draft != null
          ? umayPhotoStepsFor(
              photoCount: _draft!.photos.length,
              cupCount: _draft!.photos
                  .where((p) => p.surface != PhotoSurface.saucer)
                  .length,
            )
          : definition.steps,
      markSeenOnFinish: id == 'moon-home',
      ready:
          !moonLocked &&
          !(id == 'moon-home' &&
              replay != null &&
              replay.startsWith('moon-') &&
              replay != id) &&
          !_loading &&
          !_atlasBusy &&
          _error == null &&
          (!inFlow ||
              _draft!.photos.isNotEmpty &&
                  _checkingPhotos.isEmpty &&
                  _galleryError == null),
      child: Builder(
        builder: (guideContext) => _buildAtlasContent(
          guideBlocksBack: UmayGuideScope.isShowingOf(guideContext),
        ),
      ),
    );
  }

  Future<void> _openUmayGuides() async {
    final controller = UmayGuideScope.maybeOf(context);
    if (controller == null) {
      await widget.onOpenGuide?.call();
      return;
    }
    final id = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => UmayGuidesHub(controller: controller)),
    );
    if (!mounted || id == null) return;
    if (id == 'legacy') {
      await widget.onOpenGuide?.call();
      return;
    }
    // Return to the root before replay: Settings > Görünüm must not cover it.
    final homeRoute = ModalRoute.of(context);
    if (homeRoute != null) {
      Navigator.of(context).popUntil((route) => identical(route, homeRoute));
    }
    if (id == 'home') {
      controller.requestReplay('home');
      _change(() {
        _flowOpen = false;
        _tab = 0;
      });
      return;
    }
    if (id == 'annotation') {
      await showUmayLesson(
        context,
        id: id,
        steps: umayAnnotationSteps,
        force: true,
        builder: (presented, finish) =>
            UmayAnnotationGuide(onPresented: presented, onFinish: finish),
      );
      return;
    }
    if (id == 'camera') {
      await showUmayLesson(
        context,
        id: id,
        steps: umayCameraSteps,
        force: true,
        builder: (presented, finish) =>
            UmayCameraGuide(onPresented: presented, onFinish: finish),
      );
      return;
    }
    final definition = umayAppGuides.firstWhere((guide) => guide.id == id);
    // Lessons own disposable illustrations, never a live result, wallet or lock.
    final steps = id == 'photos'
        ? umayPhotoStepsFor(
            photoCount: _draft?.photos.length ?? 2,
            cupCount:
                _draft?.photos
                    .where((p) => p.surface != PhotoSurface.saucer)
                    .length ??
                2,
          )
        : id == 'tarot'
        ? umayTarotStepsFor(canResume: false)
        : definition.steps;
    await showUmayLesson(
      context,
      id: id,
      steps: steps,
      force: true,
      builder: (presented, finish) => UmayGuideIllustration(
        title: definition.title,
        steps: steps,
        onPresented: presented,
        onFinish: finish,
      ),
    );
  }
}
