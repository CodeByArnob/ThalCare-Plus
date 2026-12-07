import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Local-only extraction for text-based PDF attachments. No network fallback.
class CareChatAttachmentHandler {
  CareChatAttachmentHandler({
    Future<String?> Function(Uint8List bytes)? extractPdf,
  }) : _extractPdf = extractPdf;

  final Future<String?> Function(Uint8List bytes)? _extractPdf;

  Future<String?> extractPdfText(Uint8List bytes) async {
    if (_extractPdf != null) return _extractPdf(bytes);
    final text = extractPdfTextFromBytes(bytes).trim();
    return text.isEmpty ? null : text;
  }
}

/// Best-effort local extraction for text-based PDFs. Scanned/image PDFs
/// return empty so the caller can ask for a photo or pasted text.
String extractPdfTextFromBytes(Uint8List bytes) {
  if (bytes.length < 5) return '';
  final header = latin1.decode(bytes.sublist(0, 5), allowInvalid: true);
  if (!header.startsWith('%PDF')) return '';

  final buffer = StringBuffer();
  final marker = utf8.encode('stream');
  final endMarker = utf8.encode('endstream');
  var i = 0;
  while (i < bytes.length) {
    final start = _indexOfBytes(bytes, marker, i);
    if (start < 0) break;
    var dataStart = start + marker.length;
    if (dataStart < bytes.length && bytes[dataStart] == 13) dataStart++;
    if (dataStart < bytes.length && bytes[dataStart] == 10) dataStart++;
    final end = _indexOfBytes(bytes, endMarker, dataStart);
    if (end < 0) break;
    final dictStart = _lastIndexOf(bytes, '<<'.codeUnits, start);
    final dict = dictStart >= 0
        ? latin1.decode(bytes.sublist(dictStart, start), allowInvalid: true)
        : '';
    var payload = bytes.sublist(dataStart, end);
    if (dict.toLowerCase().contains('/flatedecode')) {
      try {
        payload = Uint8List.fromList(ZLibDecoder().convert(payload));
      } catch (_) {
        i = end + endMarker.length;
        continue;
      }
    }
    buffer.write(_pdfStreamToText(latin1.decode(payload, allowInvalid: true)));
    buffer.write('\n');
    i = end + endMarker.length;
  }

  if (buffer.isEmpty) {
    final raw = latin1.decode(bytes, allowInvalid: true);
    buffer.write(_pdfStreamToText(raw));
  }
  return buffer.toString();
}

int _indexOfBytes(Uint8List haystack, List<int> needle, int from) {
  if (needle.isEmpty || from >= haystack.length) return -1;
  final first = needle.first;
  for (var i = from; i <= haystack.length - needle.length; i++) {
    if (haystack[i] != first) continue;
    var match = true;
    for (var j = 1; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) {
        match = false;
        break;
      }
    }
    if (match) return i;
  }
  return -1;
}

int _lastIndexOf(Uint8List haystack, List<int> needle, int toExclusive) {
  for (var i = toExclusive - needle.length; i >= 0; i--) {
    var match = true;
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) {
        match = false;
        break;
      }
    }
    if (match) return i;
  }
  return -1;
}

String _pdfStreamToText(String stream) {
  final out = StringBuffer();
  for (final match in RegExp(r'\((?:\\.|[^\\)])*\)\s*Tj').allMatches(stream)) {
    out.write(_unescapePdfLiteral(match.group(0)!));
    out.write(' ');
  }
  for (final match in RegExp(
    r'\[(.*?)\]\s*TJ',
    dotAll: true,
  ).allMatches(stream)) {
    final inner = match.group(1) ?? '';
    for (final lit in RegExp(r'\((?:\\.|[^\\)])*\)').allMatches(inner)) {
      out.write(_unescapePdfLiteral(lit.group(0)!));
      out.write(' ');
    }
  }
  return out.toString();
}

String _unescapePdfLiteral(String token) {
  var s = token;
  if (s.endsWith('Tj')) s = s.substring(0, s.length - 2).trim();
  if (s.startsWith('(') && s.endsWith(')')) {
    s = s.substring(1, s.length - 1);
  }
  return s
      .replaceAll(r'\n', '\n')
      .replaceAll(r'\r', '\n')
      .replaceAll(r'\t', ' ')
      .replaceAll(r'\(', '(')
      .replaceAll(r'\)', ')')
      .replaceAll(r'\\', r'\');
}
