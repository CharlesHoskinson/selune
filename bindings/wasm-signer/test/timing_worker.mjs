// TEST-ONLY Dedicated Worker for scoped browser timing measurements (`WASM-SIGN-051`, `R1-15`).
// Loads the pinned `/v/<64-hex>/src/{wasm_loader,types}.mjs` modules strictly inside an
// isolated Dedicated Worker (`self.crossOriginIsolated === true`) and measures both the
// real MoonBit Wasm target (`ws_sign_once`) and the intentionally leaky variable-time control.

self.addEventListener("message", async (ev) => {
  const { bundleTag, pubA, pubB, targetN, controlN } = ev.data ?? {};
  try {
    const modUrl = `/v/${bundleTag}/src/wasm_loader.mjs`;
    const typesUrl = `/v/${bundleTag}/src/types.mjs`;
    const { instantiatePinnedWasmSigner } = await import(modUrl);
    const { ABI_CONSTANTS, ProfileId, SigningProfile } = await import(typesUrl);

    const secA = new Uint8Array(32);
    secA[31] = 1;
    const secB = new Uint8Array(32).fill(0xff);
    secB[0] = 0x7f;
    const pkA = new Uint8Array(pubA);
    const pkB = new Uint8Array(pubB);
    const dig = new Uint8Array(32).fill(0x5a);
    const profileId = ProfileId[SigningProfile.Secp256k1Cip49Digest];

    const runSign = async (sec, pk) => {
      const w = await instantiatePinnedWasmSigner();
      const view = w.assertActive();
      const ent = new Uint8Array(ABI_CONSTANTS.ENTROPY_LEN);
      self.crypto.getRandomValues(ent);
      for (let i = 0; i < 256; i += 32) ent[i] |= 1;
      view.set(sec, ABI_CONSTANTS.SECRET_KEY_PTR);
      view.set(ent, ABI_CONSTANTS.ENTROPY_PTR);
      view.set(pk, ABI_CONSTANTS.PUBKEY_IN_PTR);
      view.set(dig, ABI_CONSTANTS.DIGEST_IN_PTR);
      const brc = w.exports.ws_begin(profileId, 33, 32, 256, ABI_CONSTANTS.ATTEMPT_FLAG_PREHASH_CAP);
      if (brc !== 0) throw new Error(`ws_begin failed: ${brc}`);
      const t0 = performance.now();
      const src = w.exports.ws_sign_once();
      const t1 = performance.now();
      if (src !== 0) throw new Error(`ws_sign_once failed: ${src}`);
      w.exports.ws_clear();
      w.lockOutReentry();
      view.fill(0);
      return Math.round((t1 - t0) * 1e6); // ns
    };

    for (let i = 0; i < 8; i += 1) {
      await runSign(i % 2 === 0 ? secA : secB, i % 2 === 0 ? pkA : pkB);
    }
    const targetA = [];
    const targetB = [];
    for (let i = 0; i < targetN; i += 1) {
      if (i % 2 === 0) {
        targetA.push(await runSign(secA, pkA));
        targetB.push(await runSign(secB, pkB));
      } else {
        targetB.push(await runSign(secB, pkB));
        targetA.push(await runSign(secA, pkA));
      }
    }

    const leakyOp = (sec, d) => {
      let acc = 0;
      for (let i = 0; i < sec.length; i += 1) {
        let b = sec[i];
        for (let bit = 0; bit < 8; bit += 1) {
          if ((b & 1) !== 0) {
            for (let k = 0; k < 256; k += 1) {
              acc = (acc * 33 + d[(i + k) & 31] + k) | 0;
            }
          }
          b >>>= 1;
        }
      }
      return acc;
    };

    let sink = 0;
    for (let i = 0; i < 20; i += 1) {
      sink ^= leakyOp(i % 2 === 0 ? secA : secB, dig);
    }
    const ctrlA = [];
    const ctrlB = [];
    for (let i = 0; i < controlN; i += 1) {
      const t0 = performance.now();
      sink ^= leakyOp(secA, dig);
      const t1 = performance.now();
      ctrlA.push(Math.round((t1 - t0) * 1e6));
      const t2 = performance.now();
      sink ^= leakyOp(secB, dig);
      const t3 = performance.now();
      ctrlB.push(Math.round((t3 - t2) * 1e6));
    }

    self.postMessage({
      ok: true,
      executionScope: "dedicated_worker",
      measuredWorkerUrl: new URL(self.location.href).pathname,
      workerCrossOriginIsolated: Boolean(self.crossOriginIsolated),
      workerIsSecureContext: Boolean(self.isSecureContext),
      pinnedModuleUrl: modUrl,
      targetA,
      targetB,
      ctrlA,
      ctrlB,
      sink,
    });
  } catch (err) {
    self.postMessage({
      ok: false,
      error: String(err?.message ?? err),
    });
  }
});
