import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../data_sources/published_data.dart';

/// Share codes: what a user copies out of one device and pastes into
/// another. `<kind><version>.<payload>`: one lower-case letter, a number, and
/// the raw-deflated payload as unpadded base64url, such as `p1.q1YqVrIy0lEq`.
///
/// Every character is safe in a URL query. The payload is the caller's own
/// (compact JSON or packed bytes) and carries no UID, name or e-mail. Kinds in
/// use: `p` plan, `r` roster, `s` simulator layout, `d` Stronghold Protocol
/// deck.

/// Longest code that is read, in characters.
const maxShareCodeLength = 16384;

/// Largest payload a code may hold once inflated.
const maxSharePayloadBytes = 256 * 1024;

/// Throws [ShareCodeException] ([ShareCodeError.tooLarge]) when
/// [decodeShareCode] would refuse the result for its size.
String encodeShareCode({
  required String kind,
  required int version,
  required List<int> payload,
}) {
  if (!_kindPattern.hasMatch(kind)) {
    throw ArgumentError.value(kind, 'kind', 'one lower-case letter');
  }
  if (version < 1 || version > _maxVersion) {
    throw ArgumentError.value(version, 'version');
  }
  if (payload.length > maxSharePayloadBytes) {
    throw const ShareCodeException(ShareCodeError.tooLarge);
  }
  final deflated = Deflate(payload, level: Deflate.BEST_COMPRESSION).getBytes();
  final text = base64Url.encode(deflated).replaceAll('=', '');
  final code = '$kind$version.$text';
  if (code.length > maxShareCodeLength) {
    throw const ShareCodeException(ShareCodeError.tooLarge);
  }
  return code;
}

final class ShareCode {
  const ShareCode({
    required this.kind,
    required this.version,
    required this.payload,
  });

  final String kind;
  final int version;
  final Uint8List payload;
}

enum ShareCodeError {
  /// Not a code, or a damaged one (cut off while copying).
  malformed,

  /// A code of something else, such as a roster pasted into the plan.
  wrongKind,

  /// Written by a newer version of the app.
  newerVersion,

  /// Longer than any code this app writes.
  tooLarge,
}

final class ShareCodeException implements Exception {
  const ShareCodeException(this.error);

  final ShareCodeError error;

  @override
  String toString() => 'ShareCodeException(${error.name})';
}

/// Throws [ShareCodeException] and nothing else, whatever [text] is.
///
/// A code holds no checksum: a changed character can still inflate to other
/// bytes, so the caller checks the payload like any other input.
ShareCode decodeShareCode(
  String text, {
  required String kind,
  required int maxVersion,
}) {
  if (text.length > maxShareCodeLength) {
    throw const ShareCodeException(ShareCodeError.tooLarge);
  }
  // Mail and chat programs break long lines.
  final match = _codePattern.firstMatch(text.replaceAll(_whitespace, ''));
  if (match == null) {
    throw const ShareCodeException(ShareCodeError.malformed);
  }
  if (match[1] != kind) {
    throw const ShareCodeException(ShareCodeError.wrongKind);
  }
  final version = int.parse(match[2]!);
  if (version > maxVersion) {
    throw const ShareCodeException(ShareCodeError.newerVersion);
  }
  return ShareCode(
    kind: kind,
    version: version,
    payload: _inflate(match[3]!),
  );
}

/// The code in what a user pasted: the code itself, or a link that has it
/// as query parameter [parameter] (also after `#`). Null when there is none.
///
/// Both may be broken over several lines, as mail and chat programs do.
String? findShareCode(String input, {required String parameter}) {
  final name = parameter.split('').map(RegExp.escape).join(_mayBreak);
  final link = RegExp(
    '[?&]$_mayBreak$name$_mayBreak=$_mayBreak($_codeSource)',
  ).firstMatch(input);
  if (link != null) {
    return _joinLines(input, link);
  }
  final code = input.replaceAll(_whitespace, '');
  return _codePattern.hasMatch(code) ? code : null;
}

/// The code of [link], which ends where [input] has the first character no
/// code has. If that is a line break and the code is not whole, the lines
/// after it are added until it is. A code that never gets whole stays as it
/// was found: what follows may be another sentence.
String _joinLines(String input, Match link) {
  final found = link[1]!.replaceAll(_whitespace, '');
  var code = found;
  var end = link.end;
  for (var line = 0;
      line < _maxCodeLines && code.length <= maxShareCodeLength;
      line++) {
    if (_isWhole(code)) {
      return code;
    }
    final next = _nextLine.matchAsPrefix(input, end);
    if (next == null) {
      break;
    }
    code += next[1]!;
    end = next.end;
  }
  return found;
}

bool _isWhole(String code) {
  try {
    _inflate(code.substring(code.indexOf('.') + 1));
    return true;
  } on ShareCodeException {
    return false;
  }
}

/// `<site>/#<route>?<parameter>=<code>`: the page [route] (`/plan`) of the
/// published web app. The part after `#` never reaches the server.
Uri shareCodeLink(String route, String parameter, String code) {
  final query = Uri(queryParameters: {parameter: code}).query;
  return PublishedData.baseUri.resolve('../').replace(
        fragment: '$route?$query',
      );
}

const _maxVersion = 999999999;

/// A line break, with the white space around it, or nothing.
const _mayBreak = r'(?:[ \t]*[\r\n]\s*)?';

/// A code up to the end of its first line of payload.
const _codeSource = '[a-z]$_mayBreak[1-9](?:$_mayBreak[0-9]){0,8}'
    '$_mayBreak\\.$_mayBreak[A-Za-z0-9_-]+';

/// The longest code in lines of 40 characters, and the line the link is on.
const _maxCodeLines = maxShareCodeLength ~/ 40 + 2;

final _kindPattern = RegExp(r'^[a-z]$');
final _whitespace = RegExp(r'\s+');
final _nextLine = RegExp(r'[ \t]*[\r\n]\s*([A-Za-z0-9_-]+)');
final _codePattern = RegExp(r'^([a-z])([1-9][0-9]{0,8})\.([A-Za-z0-9_-]+)$');

Uint8List _inflate(String text) {
  try {
    final deflated = base64Url.decode(base64Url.normalize(text));
    // [Inflate] looks ahead by the longest code of a block, and stops early
    // where the data ends sooner: zlib's checksum hides that, raw data needs
    // a few bytes behind it.
    final padded = Uint8List(deflated.length + _lookAhead)..setAll(0, deflated);
    final input = InputStream(padded);
    final output = _LimitedOutput(maxSharePayloadBytes);
    Inflate.stream(input, output);
    // It reports neither a cut-off nor a damaged stream. A whole one ends
    // with its last byte.
    if (input.offset != deflated.length) {
      throw const ShareCodeException(ShareCodeError.malformed);
    }
    // Nor does it report a stored block that ends behind its length: one
    // type byte, the length, and the length's complement.
    if (output.length == 0 &&
        deflated.length == 5 &&
        (deflated[1] != 0 || deflated[2] != 0)) {
      throw const ShareCodeException(ShareCodeError.malformed);
    }
    return Uint8List.fromList(output.getBytes());
  } on ShareCodeException {
    rethrow;
  } catch (_) {
    // A damaged stream also makes [Inflate] read outside its tables or its
    // output, which are errors and not exceptions.
    throw const ShareCodeException(ShareCodeError.malformed);
  }
}

const _lookAhead = 4;

/// Stops [Inflate] once [limit] bytes are written: 16,384 characters can
/// hold some 13 MB of zeros.
class _LimitedOutput extends OutputStream {
  _LimitedOutput(this.limit) : super(size: math.min(limit, 0x8000));

  final int limit;

  void _reserve(int bytes) {
    if (length + bytes > limit) {
      throw const ShareCodeException(ShareCodeError.tooLarge);
    }
  }

  @override
  void writeByte(int value) {
    _reserve(1);
    super.writeByte(value);
  }

  @override
  void writeBytes(List<int> bytes, [int? len]) {
    _reserve(len ?? bytes.length);
    super.writeBytes(bytes, len);
  }

  @override
  void writeInputStream(InputStreamBase stream) {
    _reserve(stream.length);
    super.writeInputStream(stream);
  }
}
