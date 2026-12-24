# What it learns a voice with

The app starts from a net that knows "Claude" from many voices, and teaches it one more: yours.

- `everybody.bin`: that net. Alone it finds the name about two out of three times, so the app only uses it as a start.
- `others.lzma`: 10,000 short sounds of other people, a third of them with the name. They keep the net from forgetting what is not the name.
- `talk.m4a`: five minutes of people reading, to mix behind your voice.
- `checker.bin`: listens a second time when the small net believes it heard the name. Its layers are those of Google's
  [speech embedding](https://tfhub.dev/google/speech_embedding/1), [Apache 2.0](https://www.apache.org/licenses/LICENSE-2.0), changed: trained further on the name, and on sighs, snoring, coughs and doors.
- `known.lzma`: what these layers found in sounds of other people, and in sounds that are no words. Learning your voice needs them.
- `sounds.txt`: who made those sounds. They are from [FSD50K](https://zenodo.org/records/4060432), only the ones under CC0 and CC BY.

Made from [LibriSpeech](https://www.openslr.org/12) and the [Multilingual Spoken Words Corpus](https://mlcommons.org/datasets/multilingual-spoken-words/),
both [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), and from voices of [Kokoro](https://huggingface.co/hexgrad/Kokoro-82M),
Apache 2.0. LibriSpeech is by Vassil Panayotov, Guoguo Chen, Daniel Povey and Sanjeev Khudanpur. The sounds were cut, mixed and turned into
numbers. Nobody who uses the app is in these files.
