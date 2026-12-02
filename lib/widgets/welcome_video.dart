import 'dart:async';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../theme/app_theme.dart';

class WelcomeVideo extends StatefulWidget {
  const WelcomeVideo({
    super.key,
    required this.onFinish,
    required this.onAtlas,
    required this.onTextGuide,
    this.controller,
  });
  final VoidCallback onFinish, onAtlas, onTextGuide;
  final VideoPlayerController? controller;
  @override
  State<WelcomeVideo> createState() => _WelcomeVideoState();
}

class _WelcomeVideoState extends State<WelcomeVideo>
    with WidgetsBindingObserver {
  late final player =
      widget.controller ??
      VideoPlayerController.asset(
        'assets/video/welcome-guide.mp4',
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
  bool failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    player.addListener(refresh);
    unawaited(start());
  }

  Future<void> start() async {
    try {
      await player.initialize();
      if (!mounted) return;
      await player.setVolume(0);
      if (!mounted) return;
      // Respect reduced motion; the user can still start playback explicitly.
      if (!MediaQuery.disableAnimationsOf(context)) await player.play();
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  void refresh() {
    if (mounted) setState(() {});
  }

  void pauseAnd(VoidCallback action) {
    unawaited(player.pause());
    action();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) unawaited(player.pause());
  }

  Future<void> toggle() async {
    if (player.value.isPlaying) {
      await player.pause();
      return;
    }
    if (player.value.position >= player.value.duration) {
      await player.seekTo(Duration.zero);
    }
    await player.play();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    player.removeListener(refresh);
    if (widget.controller == null) unawaited(player.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final value = player.value;
    final unavailable = failed || value.hasError;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Guida rapida'),
        actions: [
          TextButton(
            onPressed: () => pauseAnd(widget.onFinish),
            child: const Text('Salta'),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Column(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: unavailable
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.menu_book_outlined,
                                  size: 48,
                                  color: AppTheme.forest,
                                ),
                                const SizedBox(height: 12),
                                const Text(
                                  'Il video non è disponibile su questo dispositivo.',
                                ),
                                TextButton(
                                  onPressed: widget.onTextGuide,
                                  child: const Text(
                                    'Apri la guida passo passo',
                                  ),
                                ),
                              ],
                            ),
                          )
                        : !value.isInitialized
                        ? const Center(child: CircularProgressIndicator())
                        : Center(
                            child: AspectRatio(
                              aspectRatio: value.aspectRatio,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(22),
                                child: VideoPlayer(player),
                              ),
                            ),
                          ),
                  ),
                ),
                if (value.isInitialized && !unavailable) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: VideoProgressIndicator(
                      player,
                      allowScrubbing: true,
                      colors: const VideoProgressColors(
                        playedColor: AppTheme.forest,
                      ),
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        tooltip: value.isPlaying ? 'Pausa' : 'Riproduci',
                        onPressed: toggle,
                        icon: Icon(
                          value.isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                        ),
                      ),
                      Text(
                        '${value.position.inSeconds} / ${value.duration.inSeconds} s',
                      ),
                      IconButton(
                        tooltip: 'Riguarda il video',
                        onPressed: () async {
                          await player.seekTo(Duration.zero);
                          await player.play();
                        },
                        icon: const Icon(Icons.replay_rounded),
                      ),
                    ],
                  ),
                ],
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => pauseAnd(widget.onAtlas),
                        icon: const Icon(Icons.download_outlined),
                        label: const Text('Scarica le foto offline'),
                      ),
                      const SizedBox(height: 6),
                      FilledButton.icon(
                        onPressed: () => pauseAnd(widget.onFinish),
                        icon: const Icon(Icons.auto_stories_outlined),
                        label: const Text('Apri il diario'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
