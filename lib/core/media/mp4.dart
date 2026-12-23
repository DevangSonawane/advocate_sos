import 'dart:typed_data';

/// The codec of every track in an MP4 (`avc1`, `hvc1`, `mp4a`, …), read from
/// its `stsd` boxes. Empty when [b] isn't an MP4.
Set<String> mp4Codecs(Uint8List b) {
  final d = ByteData.sublistView(b);
  final out = <String>{};
  String type(int at) => String.fromCharCodes(b, at, at + 4);

  void walk(int from, int to) {
    var at = from;
    while (at + 8 <= to) {
      var size = d.getUint32(at), head = 8;
      final t = type(at + 4);
      if (size == 1) {
        if (at + 16 > to) return;
        // A 64-bit size; no file here comes near the upper half.
        size = d.getUint32(at + 8) * 0x100000000 + d.getUint32(at + 12);
        head = 16;
      } else if (size == 0) {
        size = to - at;
      }
      if (size < head || at + size > to) return;
      if (const {'moov', 'trak', 'mdia', 'minf', 'stbl'}.contains(t)) {
        walk(at + head, at + size);
      } else if (t == 'stsd') {
        // Version and flags, a count, then one box per format.
        for (var e = at + head + 8; e + 8 <= at + size;) {
          out.add(type(e + 4));
          final n = d.getUint32(e);
          if (n < 8) break;
          e += n;
        }
      }
      at += size;
    }
  }

  walk(0, b.length);
  return out;
}

/// H.264 with AAC (or no) sound: what every phone plays. The server takes
/// videos as they are.
bool isPlayableMp4(Uint8List b) {
  final c = mp4Codecs(b);
  return c.any((x) => x == 'avc1' || x == 'avc3') && c.every(const {'avc1', 'avc3', 'mp4a'}.contains);
}
