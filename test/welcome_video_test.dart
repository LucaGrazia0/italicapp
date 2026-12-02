import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player/video_player.dart';
import 'package:italicapp/widgets/welcome_video.dart';

class _Player extends VideoPlayerController {
  _Player() : super.asset('assets/video/welcome-guide.mp4');
  bool fail = false;
  @override
  Future<void> initialize() async {
    if (fail) throw StateError('Codec unavailable');
    value = value.copyWith(
      isInitialized: true,
      duration: const Duration(seconds: 22),
      size: const Size(540, 1168),
    );
  }

  @override
  Future<void> setVolume(double volume) async =>
      value = value.copyWith(volume: volume);
  @override
  Future<void> play() async => value = value.copyWith(isPlaying: true);
  @override
  Future<void> pause() async => value = value.copyWith(isPlaying: false);
  @override
  Future<void> seekTo(Duration position) async =>
      value = value.copyWith(position: position);
}

void main() {
  testWidgets('Bundled guide can pause, replay and open the atlas or diary', (
    tester,
  ) async {
    final player = _Player();
    int atlas = 0, diary = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: WelcomeVideo(
          controller: player,
          onFinish: () => diary++,
          onAtlas: () => atlas++,
          onTextGuide: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(player.value.volume, 0);
    expect(player.value.isPlaying, true);
    await tester.tap(find.byTooltip('Pausa'));
    await tester.pumpAndSettle();
    expect(player.value.isPlaying, false);
    await player.seekTo(const Duration(seconds: 22));
    await tester.tap(find.byTooltip('Riproduci'));
    await tester.pumpAndSettle();
    expect(player.value.position, Duration.zero);
    await tester.tap(find.text('Scarica le foto offline'));
    await tester.pumpAndSettle();
    expect(atlas, 1);
    expect(player.value.isPlaying, false);
    await tester.tap(find.text('Apri il diario'));
    await tester.pumpAndSettle();
    expect(diary, 1);
    expect(tester.takeException(), isNull);
  });
  testWidgets('A failed decoder keeps the text guide and skip available', (
    tester,
  ) async {
    final player = _Player()..fail = true;
    int text = 0, diary = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: WelcomeVideo(
          controller: player,
          onFinish: () => diary++,
          onAtlas: () {},
          onTextGuide: () => text++,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apri la guida passo passo'));
    await tester.tap(find.text('Salta'));
    expect(text, 1);
    expect(diary, 1);
    expect(tester.takeException(), isNull);
  });
}
