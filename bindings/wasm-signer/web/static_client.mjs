// External ES module for headerless static_client.html route.
// Proves accurate downgrade to StaticPublicClient and hard refusal of isolated signing (WASM-SIGN-023).

import { BrowserHardenedWasmSignerController } from "../src/worker_controller.mjs";
import { assertIsolatedSigningAdmitted } from "../src/posture.mjs";
import { CustodyMode } from "../src/types.mjs";

// Non-hardened static public client: explicitly opts out of pinned hardened worker URLs
// solely to probe headerless StaticPublicClient downgrade (hardened signing stays refused).
const controller = new BrowserHardenedWasmSignerController({
  requirePinnedWorkerUrls: false,
  useImmutableWorkerUrl: false,
});
const statusEl = document.getElementById("static-status");

let cachedPosture = null;

async function initStatic() {
  cachedPosture = await controller.probePosture();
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
};
