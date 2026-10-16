# Voices workstream: documentation fragment

Two more voices for narrated reels, **OpenAI** and **Azure AI Speech**. For the
integration step to merge into `reference.md` (the spec's `voice` map, The
command line), `README.md`, `SKILL.md` (the narration workflow: which voice to
pick), `INSTALL.md` (optional keys) and the changelog. How voicing works is in
[`voice.md`](voice.md); only what is new is here.

## Changelog entry

- **OpenAI and Azure voices.** `voice.provider` (and `--provider`) now takes
  `openai` and `azure` beside `kokoro`, `elevenlabs` and `say`. Both are hosted
  voices, keyed from the environment (`OPENAI_API_KEY`; `AZURE_SPEECH_KEY` and
  `AZURE_SPEECH_REGION`), and neither draws a "drafts only" warning: what they
  make may be published under their terms. OpenAI reads the spec's `voice.tone`
  as instructions (`gpt-4o-mini-tts`) and takes a `voice.model`. `doctor` says
  whether each key is set, never its value.

## What you can write

```json
{ "voice": { "provider": "openai", "voice": "marin", "tone": "warm, unhurried, like showing a friend" } }
```

```json
{ "voice": { "provider": "openai", "model": "tts-1-hd", "voice": "nova", "speed": 1.1 } }
```

```json
{ "voice": { "provider": "azure", "voice": "en-GB-SoniaNeural", "speed": 0.95 } }
```

Or without touching the spec: `dart run blaq_reel voice <reel> --provider openai`,
`--provider azure --voice en-ZA-LeahNeural`, `--provider openai --model tts-1-hd`.
Options on the command line replace the spec's, as before. Naming another
provider leaves the spec's `voice` and `speed` behind, but **keeps its `tone`**
(and its `model` when the provider is the spec's own). The studio's
"Voice it again" does the same.

| Key | OpenAI | Azure |
| --- | --- | --- |
| `provider` | `openai` | `azure` |
| `voice` | `alloy` (default), `ash`, `coral`, `echo`, `fable`, `nova`, `onyx`, `sage`, `shimmer`, `ballad`, `verse`, `marin`, `cedar`. `tts-1` and `tts-1-hd` have only the first nine | any Azure neural voice name available in your region; `en-US-AvaMultilingualNeural` by default. Others: `en-US-AndrewMultilingualNeural`, `en-GB-SoniaNeural`, `en-ZA-LeahNeural` |
| `model` | `gpt-4o-mini-tts` (default), `tts-1-hd`, `tts-1` | not used |
| `tone` | `gpt-4o-mini-tts` reads it as instructions ("warm, unhurried"); `tts-1` models cannot, and BlaqReel says so | not used |
| `speed` | `tts-1` models: 0.25 to 4. **`gpt-4o-mini-tts` has no speed control**: BlaqReel does not send one, says so, and asks you to describe the pace in `tone` ("unhurried") or use `tts-1-hd` | 0.5 to 2, sent as SSML `<prosody rate="+25%">`; at 1 the voice's own pace |
| `pace` | words a minute for the voice script's target times; ignored when voicing, as for ElevenLabs | same |

The editor's Voices panel lists both, each with its voices; choosing one sets
`voice.provider` and a first voice.

## Environment

Read from the environment only. They are sent only to `api.openai.com` and
`<region>.tts.speech.microsoft.com`, and never written to a file, a log, a
cache key or an error message (an error body that repeats a key has it cut
out; a redirect is never followed, so a key goes nowhere else).

| Variable | |
| --- | --- |
| `OPENAI_API_KEY` | A key from platform.openai.com/api-keys. Characters or tokens are billed to that account |
| `AZURE_SPEECH_KEY` | One of the two keys of a Speech resource: Azure portal (portal.azure.com), create a Speech resource, "Keys and Endpoint" |
| `AZURE_SPEECH_REGION` | That resource's region id from the same page: `eastus`, `westeurope`, `southafricanorth`. Lowercase, no spaces ("East US" is refused) |

Missing, the command stops before any work and says which variable to set and
where to get it. `doctor`, under "Narration (optional)", says whether each is
set (`OPENAI_API_KEY is set`, `AZURE_SPEECH_REGION is not a region id`); a missing
key never makes `doctor` fail.

## How they sound out and are timed

- OpenAI is asked for `pcm` (raw 24 kHz 16-bit mono samples) and Azure for
  `riff-24khz-16bit-mono-pcm`: both are the take's own format, so no FFmpeg step
  and nothing is resampled. Azure sound at another rate is refused with a
  message, not guessed at.
- Neither reports word times over these endpoints, so, as for Kokoro, the take
  is listened to with whisper.cpp (`brew install whisper-cpp`, then
  `voice setup` for the model). `timing.json`'s `source` is `openai:<voice>` or
  `azure:<voice>`.
- **Cache key** of a line: provider, voice and model (for OpenAI
  `voice@model`, plus a short hash of the tone when the model reads one), speed
  and text. A speed that changes nothing (`gpt-4o-mini-tts`) counts as 1, so
  changing it does not voice, and bill, the lines again. Region and key are not
  part of it.
- Lines are voiced one at a time. A request that does not finish in 60 seconds
  is given up on. A 429 or a 5xx is asked again once, after the `Retry-After`
  the service names (up to 10 seconds) or else 2 seconds; a 429 that means "out
  of credit" is not. Lines already voiced are kept, so run the command again
  after a failure.
- Azure text goes into SSML with `&`, `<` and `>` escaped (and characters XML
  forbids dropped), so a script can say "R&D" or "a < b"; it cannot carry SSML
  tags of its own.

## Cost, licence and limits

| | Cost (checked 2026-10-17) | Limits |
| --- | --- | --- |
| **OpenAI** | `gpt-4o-mini-tts`: $0.60 per million text tokens in and $12 per million audio tokens out. `tts-1`: $15 per million characters; `tts-1-hd`: $30 (OpenAI pricing page). A 70-word reel is about 400 characters: about a cent on `tts-1-hd` | 4096 characters a line (longer lines are refused before any request: split them). Voices are tuned for English. The account's rate limits apply |
| **Azure** | Neural voices $15 per million characters, Neural HD $22 (Azure retail prices, East US). The free tier (F0) gives 0.5 million neural characters a month (Azure pricing page). A 70-word reel is under a cent | Up to 10 minutes of sound a request (a line is far less). Public-cloud regions only: the US Government and 21Vianet endpoints are not supported. Voices differ by region, so a 400 names the voice and the region |

Prices change: check the pages before a large job.

**Terms.** What these services make can be published, and you are bound by the
provider's terms, which BlaqReel cannot summarise for you. In particular,
OpenAI's usage policies require a clear disclosure to viewers that the voice
is AI-generated; say so in the video's description or its end card. Microsoft's
terms for Azure AI Speech apply to Azure voices. (Apple's `say` stays "drafts
only"; Kokoro stays free to publish.) No warning is printed when voicing, since
there is nothing to warn of beyond that.

## Errors worth knowing

- "OPENAI_API_KEY is not set" / "AZURE_SPEECH_KEY and AZURE_SPEECH_REGION are
  not set": export them in the shell that runs BlaqReel (the studio inherits the
  environment it was started in).
- OpenAI 401 is a bad key (OpenAI's own message quotes part of the key, so it
  is never repeated); 403 a project without access to the model; 404 a model
  the key cannot use; 400 naming a voice is an unknown voice; 429 "out of
  credit" needs billing, any other 429 is a rate limit that persisted after one
  retry.
- Azure 401 is a bad key or a key from another region than
  `AZURE_SPEECH_REGION`; 400 usually an unavailable voice for the region; 403 a
  disabled key or a used-up quota; 429 the rate or quota limit.
- "did not answer within 60 seconds", "Could not reach …": the network; run it
  again, the finished lines are cached.

## Checked, and not checked

The requests follow the providers' documentation as it stood on 2026-10-17
(OpenAI's create-speech reference and text-to-speech guide; Microsoft's
text-to-speech REST reference), and are tested against a stand-in service on
this machine: URL, headers, body or SSML, escaping, the sound conversion, every
status, the retry, the timeout and the key never showing. **No live request has
been made to either service** (no keys were available when this was built), so
the first real run of each is the first time the wire format is confirmed.

## For the integration step

- `docs/narration.md`: the `voice` map's `provider` gains `openai` and `azure`,
  and the map gains `model`; the timing `source` list gains `openai:<voice>`
  and `azure:<voice>`; the `doctor` line also reports `OPENAI_API_KEY`,
  `AZURE_SPEECH_KEY` and `AZURE_SPEECH_REGION`; `voice` gains `--model`.
- `voice.md`'s providers table and `--provider` option list gain both.
