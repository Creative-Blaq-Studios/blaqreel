/// Azure AI Speech: Microsoft's hosted voices, through the Speech service's
/// REST endpoint. It sends sound and no word times, so a take made with it is
/// listened to, as one made with Kokoro is.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../project.dart';
import 'http.dart';
import 'providers.dart';
import 'wav.dart';

/// The voice used when none is named: a warm American voice that reads other
/// languages too.
const azureDefaultVoice = 'en-US-AvaMultilingualNeural';

/// The sound Azure is asked for: a WAV, 24 kHz, 16-bit, mono.
const azureOutputFormat = 'riff-24khz-16bit-mono-pcm';

/// Whether [region] can be a Speech resource's region id (`eastus`,
/// `southafricanorth`): letters and digits only. It becomes part of the host
/// name the key is sent to, so nothing else is let through.
bool azureRegionIsValid(String region) =>
    RegExp(r'^[a-z0-9]{3,30}$').hasMatch(region);

/// The address text-to-speech requests go to for [region]. Throws a
/// [CliError] when [region] is not a region id.
Uri azureEndpoint(String region) {
  if (!azureRegionIsValid(region)) {
    throw const CliError(
      'AZURE_SPEECH_REGION must be a region id such as eastus, westeurope or '
      'southafricanorth: lowercase, no spaces. It is the region shown for '
      'the Speech resource in the Azure portal.',
    );
  }
  return Uri.https('$region.tts.speech.microsoft.com', '/cognitiveservices/v1');
}

/// [text] as it can sit in SSML: `&`, `<` and `>` written out, and the
/// control characters XML forbids left out.
String ssmlText(String text) => text
    .replaceAll(RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F￾￿]'), '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;');

/// [text] as it can sit in an SSML attribute in single quotes.
String ssmlAttribute(String text) =>
    ssmlText(text).replaceAll("'", '&apos;').replaceAll('"', '&quot;');

/// The language of an Azure voice name: `en-US` for `en-US-AvaMultilingualNeural`.
String azureLang(String voice) =>
    RegExp(r'^([a-z]{2,3}-[A-Za-z0-9]{2,4})-').firstMatch(voice)?.group(1) ??
    'en-US';

/// `prosody`'s rate for a [speed]: `+25%` for 1.25, `-20%` for 0.8. Speeds
/// outside 0.5 to 2 are held to them.
String azureRate(double speed) {
  final pct = ((speed.clamp(0.5, 2.0) - 1) * 100).round();
  return '${pct < 0 ? '-' : '+'}${pct.abs()}%';
}

/// The SSML of a request: [text] said by [voice], at [speed] (1 leaves the
/// voice's own pace alone).
String azureSsml(String text, {required String voice, required double speed}) {
  final said = ssmlText(text);
  final rate = azureRate(speed);
  final body = rate == '+0%' ? said : "<prosody rate='$rate'>$said</prosody>";
  return "<speak version='1.0' xmlns='http://www.w3.org/2001/10/synthesis' "
      "xml:lang='${ssmlAttribute(azureLang(voice))}'>"
      "<voice name='${ssmlAttribute(voice)}'>$body</voice></speak>";
}

/// The line's sound from Azure's reply: a 24 kHz mono WAV. Throws a
/// [CliError] for anything else.
Pcm azureSound(Uint8List body) {
  final Pcm pcm;
  try {
    pcm = Pcm.parse(body);
  } on FormatException {
    throw const CliError('Azure sent audio that is not a WAV file.');
  }
  if (pcm.rate != lineRate) {
    throw CliError('Azure sent audio at ${pcm.rate} Hz, not $lineRate Hz.');
  }
  if (pcm.samples.isEmpty) throw const CliError('Azure sent no audio.');
  return pcm;
}

/// Plain words for an Azure error [status] and [body], with what to do.
String azureErrorMessage(
  int status,
  String body, {
  required String voice,
  required String region,
  String? key,
}) {
  final reason = briefReason(body, secret: key);
  final why = reason == null ? '' : ': $reason';
  final text = switch (status) {
    400 =>
      'Azure rejected the request (400)$why. Check that "$voice" is a voice '
          'available in the region $region.',
    401 =>
      'Azure refused the key (401). Check AZURE_SPEECH_KEY, and that '
          'AZURE_SPEECH_REGION ($region) is the region the Speech resource '
          'was made in.',
    403 =>
      'Azure refused the request (403)$why. The key may be disabled, or the '
          "resource's quota used up (the free tier gives 0.5 million "
          'characters a month).',
    404 =>
      'Azure has nothing at the $region endpoint (404). Check '
          'AZURE_SPEECH_REGION.',
    429 =>
      'Azure is rate-limiting this resource, or its quota is used up (429). '
          'Wait a moment and run the command again; the lines already voiced '
          'are kept.',
    >= 500 =>
      'Azure had a problem on its side ($status)$why. Run the command again '
          'in a minute; the lines already voiced are kept.',
    _ => 'Azure answered $status$why.',
  };
  return redact(text, key);
}

/// Azure AI Speech over HTTPS, with the key from `AZURE_SPEECH_KEY` and the
/// region from `AZURE_SPEECH_REGION`.
///
/// Its terms apply to what it makes; they allow publishing. The key is read
/// from the environment only, sent as a header to
/// `<region>.tts.speech.microsoft.com`, and never written to a log, a file, a
/// cache key or an error message.
class AzureProvider extends SpeechProvider {
  @override
  final String voice;

  /// How long a request may take.
  final Duration timeout;

  /// How long to wait before the one retry.
  final Duration retryDelay;

  final double _asked;

  final String? _key;

  final String? _region;

  /// The service's address in place of the region's. Only a test or a proxy
  /// sets it.
  final Uri? base;

  /// Azure reading [voice] at [speed] (1 is the voice's own pace).
  AzureProvider({
    required this.voice,
    required double speed,
    Map<String, String>? env,
    this.base,
    this.timeout = voiceRequestTimeout,
    this.retryDelay = voiceRetryDelay,
  }) : _asked = speed,
       _key = (env ?? Platform.environment)['AZURE_SPEECH_KEY']?.trim(),
       _region = (env ?? Platform.environment)['AZURE_SPEECH_REGION']
           ?.trim()
           .toLowerCase();

  @override
  String get id => 'azure';

  @override
  double get speed => _asked.clamp(0.5, 2.0).toDouble();

  @override
  void check() {
    final key = _key, region = _region;
    final missing = [
      if (key == null || key.isEmpty) 'AZURE_SPEECH_KEY',
      if (region == null || region.isEmpty) 'AZURE_SPEECH_REGION',
    ];
    if (missing.isNotEmpty) {
      throw CliError(
        '${missing.join(' and ')} ${missing.length > 1 ? 'are' : 'is'} not '
        'set. In the Azure portal (portal.azure.com) create a Speech '
        'resource, then copy one of its keys and its region from "Keys and '
        'Endpoint" and export them in this shell: '
        '`export AZURE_SPEECH_KEY=…` and `export AZURE_SPEECH_REGION=eastus`. '
        'BlaqReel reads them from the environment only and never writes the '
        'key down. For a free voice use `--provider kokoro`.',
      );
    }
    if (!isHeaderSafe(key!)) {
      throw const CliError(
        'AZURE_SPEECH_KEY has a space or a line break in it. Export only the '
        'key itself.',
      );
    }
    azureEndpoint(region!);
  }

  @override
  Future<void> synthesize(
    List<SynthJob> jobs,
    Future<void> Function(SynthJob job) onDone,
  ) async {
    check();
    final region = _region!;
    final uri =
        base?.replace(path: '/cognitiveservices/v1') ?? azureEndpoint(region);
    final client = newVoiceClient();
    try {
      for (final job in jobs) {
        final reply = await postVoice(
          client,
          uri,
          service: 'Azure',
          headers: {
            'ocp-apim-subscription-key': _key!,
            'content-type': 'application/ssml+xml',
            'x-microsoft-outputformat': azureOutputFormat,
            'user-agent': 'blaq_reel',
          },
          body: utf8.encode(azureSsml(job.text, voice: voice, speed: speed)),
          timeout: timeout,
          retryDelay: retryDelay,
        );
        if (reply.status != 200) {
          throw CliError(
            azureErrorMessage(
              reply.status,
              reply.text,
              voice: voice,
              region: region,
              key: _key,
            ),
          );
        }
        File(job.wav).writeAsBytesSync(azureSound(reply.body).toWav());
        await onDone(job);
      }
    } finally {
      client.close(force: true);
    }
  }
}
