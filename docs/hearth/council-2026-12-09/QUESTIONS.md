# Council packet: Hearth (MoonBit port of Bevy v0.20.1), owner decisions

Context: Hearth is a MoonBit port of Bevy v0.20.1 that must run natively (MoonBit native backend) and in the browser (MoonBit wasm-gc through the Jenevelle bridge, ABI v3, WebGL2). The owner set the goal: FULL behavioural parity with Bevy on both targets; names may differ, behaviour may not. Exceptions are allowed only for behaviour that cannot be ported, with evidence. Nothing is implemented yet; these are specs.

Material (read-only; use rg -n then 40-120 line windows; do not read files over 20 KB whole):
- Specs: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-*/ (proposal.md has the "Parity exceptions" table; design.md has boundary tables and "bridge gaps"; specs/*/spec.md hold requirements by id)
- Phase-1 spec: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/selune-bevy-port/ ; wiring spec: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/jenevelle-wasm-gc-wiring/ (JWG-008 is the 2D canvas requirement)
- Inventories: /home/charl/code/selune-cells-bevy/run/council/tree/docs/bevy-port/INVENTORY.md, /home/charl/code/selune-cells-bevy/run/council/tree/docs/jenevelle-wasm-gc/WIRING-GAPS.md
- Worker receipts with findings: /home/charl/code/selune-cells-bevy/run/council/receipts/*.json
- 3D open questions: /home/charl/code/selune-cells-bevy/run/council/HTD-QUESTIONS.md (ids D01..)
- Bevy source: /home/charl/code/selune-cells-bevy/inputs/bevy-v0.20.1
- MoonBit toolchain on this machine: ~/.moon (core library under ~/.moon/lib/core)

Answer EVERY question below. For each, give a decision, a rationale (<=400 chars) and evidence (file:line, or "judgement" when it is a policy call).

Q1 Parity exceptions. For each of: EXC-HEA-001, EXC-HEA-002, EXC-HEA-003, EXC-HEB-001, EXC-HEB-002, EXC-HEB-003, EXC-HEB-004, EXC-HAS-001, EXC-HRN-001, EXC-HRN-002, EXC-HRN-003, EXC-HRN-004, EXC-HRN-005, EXC-HUI-001, EXC-HTD-001, EXC-HTD-002, EXC-HTD-003: decision accept | reject (write requirements instead; say how) | modify (say how). Find each in the proposal.md of its change.
Q2 Native host: how should native MoonBit reach the GPU, OS windows, input and threads? Options include wgpu-native through C FFI, Vulkan through C, SDL3/GLFW + wgpu-native, or other. Decide, and say whether native threads through C FFI should be probed before accepting the thread exceptions.
Q3 Browser bridge gaps: widen the Jenevelle wiring spec (JWG) to cover the missing ops the Hearth design.md files list (fetch, uniform buffers, MRT, wheel/focus events, clipboard, local storage, monotonic clock, crypto random, PCM audio, readback, etc.)? Decide scope: all, a named subset now, or a separate change; and whether WebGPU should be added as a second browser backend for compute/storage features.
Q4 JWG-008 (2D canvas ops): drop, keep, or narrow (e.g. only cursor-image and screenshot-download ops)? Note it changes the ABI v3 digest.
Q5 Bevy bugs: for each, decision copy-bevy | fix (state the fixed behaviour):
  Q5a HFD-116 sphere closest_point wrong for off-origin spheres
  Q5b HAS-077 asset load started twice
  Q5c HXT-174 3D line segments ignore perspective width
  Q5d HXT-082 2D grid draws zero-length segments
  Q5e HTD-100/HTD-101 meshlet errors exit the process with code 1
  Also give a general rule for future Bevy-bug findings.
Q6 Smaller items:
  Q6a HEA-001: keep the fixed 64-bit entity id layout (Bevy test entity_const) or only the round trip (Bevy docs say opaque)?
  Q6b DLSS licence (NVIDIA NGX SDK, proprietary): include as optional native-only feature, exception, or drop?
  Q6c Bevy's WebGL2 limits (1 directional light, 1 cascade, TAA/SSR/DoF etc. not on wasm): keep as requirements on both targets, or make wasm-gc exceptions?
  Q6d Each 3D question D01.. in HTD-QUESTIONS.md: answer each.
  Q6e Four reflection titles that no longer match (HRF-055, HRF-069, HRF-175, HRF-208): rename (and update anchors) or keep?
Q7 Process:
  Q7a Install the Node playwright package (local, npm) to drive the already-cached headless Chrome for the wasm-gc frame-loop test: yes or no?
  Q7b Start implementation now (Hearth phase-1 core natively + the v3 MoonBit bridge generator), or after a further spec pass?

Output: your final message (or the output file named in your instructions) must be ONLY JSON Lines, one object per answer, no prose, no code fence:
{"q":"Q1/EXC-HEA-001","decision":"accept|reject|modify|copy-bevy|fix|yes|no|<short phrase>","answer":"<=300 chars","rationale":"<=400 chars","evidence":"path:line or judgement"}
Use q ids exactly: Q1/<EXC id>, Q2, Q3, Q4, Q5a..Q5e, Q5-rule, Q6a, Q6b, Q6c, Q6d/D01.., Q6e/HRF-055 etc., Q7a, Q7b.
