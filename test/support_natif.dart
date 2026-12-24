import 'package:jtmp3/core/play_order.dart';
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
