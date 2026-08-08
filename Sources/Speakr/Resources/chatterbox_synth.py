#!/usr/bin/env python3
import argparse
import pathlib
import sys


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--text-file", required=True)
    parser.add_argument("--output", required=True)
    parser.add_argument("--reference", required=True)
    parser.add_argument("--model", required=True, choices=["chatterbox-turbo"])
    parser.add_argument("--speed", required=False, default="1.0")
    args = parser.parse_args()

    text = pathlib.Path(args.text_file).read_text(encoding="utf-8").strip()
    if not text:
        print("No text provided.", file=sys.stderr)
        return 2

    try:
        import torch
        import torchaudio as ta
        import chatterbox.tts_turbo as tts_turbo
        from chatterbox.tts_turbo import ChatterboxTurboTTS
    except Exception as exc:
        print(f"Could not import Chatterbox runtime: {exc}", file=sys.stderr)
        return 3

    class NoOpWatermarker:
        def apply_watermark(self, wav, sample_rate):
            return wav

    if getattr(tts_turbo.perth, "PerthImplicitWatermarker", None) is None:
        tts_turbo.perth.PerthImplicitWatermarker = NoOpWatermarker

    devices = ["mps", "cpu"] if torch.backends.mps.is_available() else ["cpu"]
    errors = []

    for device in devices:
        try:
            model = ChatterboxTurboTTS.from_pretrained(device=device)
            wav = model.generate(text, audio_prompt_path=args.reference)
            ta.save(args.output, wav.cpu(), model.sr)
            return 0
        except Exception as exc:
            errors.append(f"{device}: {type(exc).__name__}: {exc}")

    print("Chatterbox failed on all devices. " + " | ".join(errors), file=sys.stderr)
    return 4


if __name__ == "__main__":
    raise SystemExit(main())
