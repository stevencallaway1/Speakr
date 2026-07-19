# Third-Party Licenses

Speakr bundles the following third-party components. Nothing else is bundled;
all other functionality uses macOS system frameworks (Vision, ScreenCaptureKit,
AVFoundation, Accessibility, Carbon hotkey APIs).

| Component | Version | License | Source |
|---|---|---|---|
| sherpa-onnx (`libsherpa-onnx-c-api.dylib`) | v1.13.4 | Apache-2.0 | https://github.com/k2-fsa/sherpa-onnx |
| ONNX Runtime (`libonnxruntime.1.27.0.dylib`) | 1.27.0 | MIT | https://github.com/microsoft/onnxruntime |
| Kokoro-82M model weights (`model.int8.onnx`, `voices.bin`) | v1.0 (multi-lang packaging by k2-fsa) | Apache-2.0 | https://huggingface.co/hexgrad/Kokoro-82M |
| espeak-ng data (`espeak-ng-data/`, and G2P code compiled into the sherpa-onnx dylib) | bundled with sherpa-onnx | **GPL-3.0** | https://github.com/espeak-ng/espeak-ng |
| Chinese lexicon/dict files (`dict/`, `lexicon-*.txt`, `*.fst`) | bundled with model package | Apache-2.0 (sherpa-onnx packaging) | k2-fsa releases |
| Misaki lexicons (en) | via sherpa-onnx kokoro packaging | Apache-2.0 | https://github.com/hexgrad/misaki |

## The GPL-3.0 note (read before distributing binaries)

sherpa-onnx's TTS build compiles espeak-ng (GPL-3.0) into
`libsherpa-onnx-c-api.dylib`. Distributing Speakr binaries publicly therefore
carries GPL obligations for that library: provide the license text, and make
the corresponding source (sherpa-onnx + its espeak-ng fork, both public on
GitHub) available to recipients. For personal/internal builds this is moot.
Obtain legal review before commercial distribution, or replace the espeak-ng
G2P path (e.g. a non-GPL phonemizer) in a future release.

## Attribution requirements shipped in-app

The About tab in Settings credits Kokoro and sherpa-onnx. License texts:
- Apache-2.0: https://www.apache.org/licenses/LICENSE-2.0
- MIT: https://opensource.org/license/mit
- GPL-3.0: https://www.gnu.org/licenses/gpl-3.0.html
