# BachBit Rendered Audio Artifacts

Rendered 48 kHz 16-bit stereo PCM WAV compositions live in this directory (`*.wav` is gitignored so binary audio does not bloat the repository).

Regenerate all 5 BachBit v2 showcase WAVs deterministically from `examples/*.wzr`:

```bash
cd bachbit
moon build --target native --release src/cmd/bachbit_render
./_build/native/release/build/cmd/bachbit_render/bachbit_render.exe
```

Listen in the browser via the local `127.0.0.1` Range streaming player:

```bash
PORT=4175 node bachbit/web/serve.mjs
# http://127.0.0.1:4175/
```
