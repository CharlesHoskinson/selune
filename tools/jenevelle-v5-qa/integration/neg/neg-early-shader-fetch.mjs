// Negative control (`SWB5-123` / `SWB5-124`): deliberately fetches a deferred shader
// synchronously BEFORE first semantic paint and control hydration.
await fetch("/assets/v5/deferred/early-unlisted-shader.mjs", { cache: "no-store" }).then((r) => r.text());
window.__earlyFetchDone = true;
