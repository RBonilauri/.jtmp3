import 'package:jtmp3/core/play_order.dart';
import 'package:jtmp3/core/song.dart';
import 'package:jtmp3/data/natif.dart';

class FakeNatif implements Natif {
  FakeNatif({this.dir = '/absent/jtmp3', this.waiting});

  String dir;
  String? waiting;
  bool canPin = true;
  int pins = 0;
  PlayMode? mode;
  void Function(String)? press;
  final shown = <(String?, String?, bool)>[];

  @override
  Future<String> filesDir() async => dir;
  @override
  Future<void> show({
    String? title,
    String? artist,
    String? cover,
    required bool playing,
    required PlayMode mode,
  }) async {
    shown.add((title, artist, playing));
    this.mode = mode;
  }

  @override
  Future<String?> listen(void Function(String command) onCommand) async {
    press = onCommand;
    return waiting;
  }

  @override
  Future<bool> pin() async {
    pins++;
    return canPin;
  }
}

/// Téléphone à cinq bandes ; [levels] donne le volume mesuré par morceau.
class FakeTools implements SoundTools {
  FakeTools({this.supported = true, this.levels = const {}});

  bool supported;
  Map<String, double> levels;
  final measured = <String>[];
  final applied = <(List<double>, double)>[];

  @override
  Future<EqualizerInfo?> equalizer(int session) async =>
      supported
          ? (
            bands: [60.0, 230.0, 910.0, 3600.0, 14000.0],
            min: -15.0,
            max: 15.0,
          )
          : null;
  @override
  Future<void> apply(int session, List<double> gains, double boost) async =>
      applied.add((gains, boost));
  @override
  Future<double?> loudness(Song song) async {
    measured.add(song.id);
    return levels[song.id];
  }
}
