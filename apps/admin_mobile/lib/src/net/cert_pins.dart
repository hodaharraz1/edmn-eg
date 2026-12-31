import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';

/// MOBILE-REL-01 (SEC-163) + FIX-PIN-01: certificate pinning for the Admin app only.
///
/// A pin is the SHA-256 of the certificate's SubjectPublicKeyInfo (SPKI), base64. Pinning the public key
/// instead of the whole certificate means a routine certificate renewal (same key) does not brick the app.
///
/// Pins are given per host, and a host may carry more than one pin so a key can be rotated:
///   --dart-define=EDMN_ADMIN_CERT_PINS="api.example.com=sha256/AAA,sha256/BBB;*.example.com=sha256/CCC"
/// An entry with no host is the old format and applies to every host; it is kept only so existing
/// build scripts keep working, and it is deprecated.
const _pinsDefine = String.fromEnvironment('EDMN_ADMIN_CERT_PINS', defaultValue: '');

/// Parsed pin configuration: host -> accepted SPKI pins, plus legacy host-agnostic pins.
class CertPinPolicy {
  CertPinPolicy._(this.byHost, this.forAnyHost);

  final Map<String, List<String>> byHost;
  final List<String> forAnyHost;

  /// `host=pin[,pin];host=pin` -- `*.suffix` matches any host ending with `.suffix`.
  static CertPinPolicy parse(String raw) {
    final byHost = <String, List<String>>{};
    final any = <String>[];
    for (final entry in raw.split(';')) {
      final e = entry.trim();
      if (e.isEmpty) continue;
      final eq = e.indexOf('=');
      final pins = (eq < 0 ? e : e.substring(eq + 1))
          .split(',')
          .map((p) => p.trim().replaceFirst('sha256/', ''))
          .where((p) => p.isNotEmpty)
          .toList();
      if (pins.isEmpty) continue;
      if (eq < 0) {
        any.addAll(pins);
      } else {
        final host = e.substring(0, eq).trim().toLowerCase();
        if (host.isNotEmpty) byHost[host] = pins;
      }
    }
    return CertPinPolicy._(byHost, any);
  }

  bool get isEmpty => byHost.isEmpty && forAnyHost.isEmpty;

  /// Accepted pins for [host]; empty means this build has no pin for it.
  List<String> pinsFor(String host) {
    final h = host.toLowerCase();
    final exact = byHost[h];
    if (exact != null) return exact;
    for (final e in byHost.entries) {
      if (e.key.startsWith('*.') && h.endsWith(e.key.substring(1))) return e.value;
    }
    return forAnyHost;
  }
}

/// The pin of [cert]: base64 SHA-256 of its SubjectPublicKeyInfo.
String spkiPinOf(X509Certificate cert) => base64Encode(sha256.convert(spkiDerOf(cert.der)).bytes);

/// The exact DER bytes of the SubjectPublicKeyInfo inside an X.509 certificate.
///
/// Certificate ::= SEQUENCE { tbsCertificate, signatureAlgorithm, signatureValue }
/// TBSCertificate ::= SEQUENCE { version [0] OPTIONAL, serialNumber, signature, issuer, validity,
///                              subject, subjectPublicKeyInfo, ... }
Uint8List spkiDerOf(List<int> certificateDer) {
  final b = Uint8List.fromList(certificateDer);
  final top = _derChildren(b, 0);
  if (top.isEmpty) throw const FormatException('DER: empty certificate');
  final tbs = _derChildren(b, top.first);
  final fields = tbs.isNotEmpty && (b[tbs.first] & 0xe0) == 0xa0 ? tbs.sublist(1) : tbs;
  if (fields.length < 6) throw const FormatException('DER: truncated TBSCertificate');
  final spki = fields[5];
  if (b[spki] != 0x30) throw const FormatException('DER: subjectPublicKeyInfo is not a SEQUENCE');
  return Uint8List.sublistView(b, spki, _derEnd(b, spki));
}

/// Offsets of the DER elements directly inside the element that starts at [start].
List<int> _derChildren(Uint8List b, int start) {
  final out = <int>[];
  var i = _derContentStart(b, start);
  final end = _derEnd(b, start);
  while (i < end) {
    out.add(i);
    i = _derEnd(b, i);
  }
  return out;
}

int _derContentStart(Uint8List b, int start) {
  if (start + 2 > b.length) throw const FormatException('DER: truncated element');
  var i = start + 1;
  final first = b[i++];
  if (first & 0x80 != 0) {
    final n = first & 0x7f;
    if (n == 0 || n > 4 || i + n > b.length) throw const FormatException('DER: unsupported length');
    i += n;
  }
  return i;
}

int _derEnd(Uint8List b, int start) {
  if (start + 2 > b.length) throw const FormatException('DER: truncated element');
  var i = start + 1;
  final first = b[i++];
  var len = first;
  if (first & 0x80 != 0) {
    final n = first & 0x7f;
    if (n == 0 || n > 4 || i + n > b.length) throw const FormatException('DER: unsupported length');
    len = 0;
    for (var k = 0; k < n; k++) {
      len = (len << 8) | b[i++];
    }
  }
  final end = i + len;
  if (end > b.length) throw const FormatException('DER: element runs past the buffer');
  return end;
}

/// Returns a pinning adapter, or null when this build is not required to pin (local/staging without pins).
///
/// [production] must be the build environment. A production build with no pins gets an adapter that
/// refuses every TLS connection: it fails closed instead of silently trusting the platform store.
HttpClientAdapter? buildPinnedAdapter({required bool production}) {
  final policy = CertPinPolicy.parse(_pinsDefine);
  if (policy.isEmpty) return production ? _refusingAdapter() : null;
  final adapter = IOHttpClientAdapter();
  adapter.createHttpClient = () {
    final client = HttpClient(context: SecurityContext(withTrustedRoots: true));
    client.badCertificateCallback = (X509Certificate cert, String host, int port) => policy.pinsFor(host).contains(spkiPinOf(cert));
    return client;
  };
  adapter.validateCertificate = (cert, host, port) => cert != null && policy.pinsFor(host).contains(spkiPinOf(cert));
  return adapter;
}

/// Refuses every TLS connection. Used when a production build carries no pins.
HttpClientAdapter _refusingAdapter() {
  final adapter = IOHttpClientAdapter();
  adapter.createHttpClient = () => HttpClient(context: SecurityContext(withTrustedRoots: true));
  adapter.validateCertificate = (cert, host, port) => false;
  return adapter;
}
