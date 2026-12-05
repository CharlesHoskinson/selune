# Selûne Web v3

## Why

Will an edit survive menu Save, Reload, and Resume after MoonBit replaces the browser runtime? That depends on when a save becomes durable and which world a worker reply can change. Move storage, worker, and frame decisions from JavaScript to MoonBit. Keep browser calls behind generated adapters.

## Scope

Extend Jenevelle for MoonBit `1.0.0-rc1+3c0520448` with zero external library dependencies. Use the release pins in `toolchain.lock` and `spec/lean-toolchain`. Run the same public interfaces through fault-injectable native ports, browser JS, and both Wasm-GC flavors. The JS target runs compiler output from MoonBit. The Wasm-GC flavors use JS string builtins or bounded UTF-16 copying.

Replace the seven production modules with MoonBit packages. Count newline-terminated lines at RC10b reference commit `31157e7303233ca8ffa0d91b768cd415c2e187ed` (code commit `e92bc962cc640b6456d63f03e279e0e3b7973950`). Apply the retirement gate to `games/selunecraft/web` and the production closure under `site/play`.

| File under `games/selunecraft/web` | Reference lines | Hand-written lines after retirement | Retirement gate |
| --- | ---: | ---: | --- |
| `atlas.js` | 72 | 0 | SWB3-058 |
| `gen_worker.js` | 457 | 0 | SWB3-059 |
| `ui.js` | 612 | 0 | SWB3-060 |
| `opfs_regions.js` | 819 | 0 | SWB3-061 |
| `webgl.js` | 1,500 | 0 | SWB3-062 |
| `main.js` | 2,844 | 0 | SWB3-063 |
| `audio.js` | 3,837 | 0 | SWB3-064 |
| Total | 10,141 | 0 | SWB3-071 |

The RC9 save-resume persistence and packed-shader uniform defects are already closed at RC10b commit `e92bc962`. Their checks remain mandatory regression gates for the pure-MoonBit rewrite. The production build ships zero hand-written game, render, glTF, audio, OPFS, or UI JavaScript.

## Release contract

Use ABI version 3. Verify all 256 bits of the domain-separated SHA-256 operation and import manifest before start. Deliver a strict Content Security Policy (CSP) HTML shell with one external module and zero inline scripts, handlers, or `eval` paths. Permit `wasm-unsafe-eval` only in the explicit Wasm-instantiation profile.

Limit reachable generated loader, bridge, and worker-bootstrap JS to 16,384 Brotli bytes per flavor. Count each distinct final module URL once, including manifest-resolved dynamic imports and the worker entry graph. Count mixed bootstrap and application files in full. Use Node zlib Brotli quality 11 and window 22 on raw UTF-8 bytes. Each exception requires a written numeric limit and the exact SHA-256 bundle digest. Keep the original scopes for SWB2 startup timing and incremental bridge size.

Use the [SC3 traceability table](specs/selunecraft-moonbit-web-migration/spec.md#sc3-traceability) to route regression gates. Preserve old terrain, edits, inventory, and player position through full v2-to-v3 save migration in v3.0. The v3.0 horizon gate checks a deferral record. Schedule the reduced-detail cache, border checks, and `SC3-B-010` runtime acceptance for v3.1.

## Non-goals

Gameplay redesign, new worlds or assets, general-purpose WebIDL coverage, and live switching of save authority are outside this change. Keep the existing v2 save format readable through the migration path.

## Migration phases

1. Pin the release contracts and the acceptance runner. Capture reference fixtures from the pinned checkout.
2. Build the independent Jenevelle ports and the shared generated boundary. Run the formal model and fault-injection gates.
3. Replace the seven modules behind their retirement gates. Exercise the browser release artifacts in both shell roots.
4. Run save migration, live browser parity, and rollback. Publish receipts for the exact production artifacts.
