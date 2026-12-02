// External ES module for headerless static_client.html route.
// Proves accurate downgrade to StaticPublicClient and hard refusal of isolated signing (WASM-SIGN-023).

import { BrowserStaticPostureProbe } from "../src/worker_controller.mjs";
import { assertIsolatedSigningAdmitted } from "../src/posture.mjs";
import { CustodyMode } from "../src/types.mjs";

// Separate probe-only capability (`R1-11`): probes headerless StaticPublicClient downgrade
// and strictly refuses all secret-capable operations (`sign`, `enroll`, `revoke`).
const probe = new BrowserStaticPostureProbe();
const statusEl = document.getElementById("static-status");

let cachedPosture = null;

async function initStatic() {
  cachedPosture = await probe.probePosture();
  if (statusEl) {
    statusEl.textContent = `Posture: ${cachedPosture.isolation_posture} | docCOI=${cachedPosture.documentCrossOriginIsolated} | workerCOI=${cachedPosture.workerCrossOriginIsolated}`;
  }
}

window.__SELUNE_STATIC__ = {
  ready: initStatic(),
  getPosture: () => cachedPosture,
  tryIsolatedSigningAdmission() {
    try {
      assertIsolatedSigningAdmitted(cachedPosture, { custodyMode: CustodyMode.PersistentOpfs });
      return { admitted: true };
    } catch (err) {
      return { admitted: false, code: err.code, message: err.message, posture: err.posture };
    }
  },
  async trySecretOperationsOnProbe() {
    const out = {};
    for (const op of ["executeSigningAttempt", "enrollPersistentP256", "revokePersistentP256"]) {
      try {
        await probe[op]({});
        out[op] = "ADMITTED";
      } catch (err) {
        out[op] = err.code ?? String(err.message);
      }
    }
    return out;
  },
};
