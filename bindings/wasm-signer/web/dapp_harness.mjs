// External ES module for dapp_harness.html (served on cross-origin 127.0.0.1).
// Tests cross-origin isolated iframe delegation, MessagePort bootstrap, COOP opener severance,
// and opener-independent top-level public handoff + direct-navigation fallback.

import {
  decodeAndMatchPublicHandoffResponse,
  launchTopLevelSignerHandoff,
} from "../src/channel.mjs";
import { PROTOCOL_VERSION } from "../src/types.mjs";
import { buildCanonicalTranscript, generateRandomId128, sha256 } from "../src/framing.mjs";
import { bytesToHex } from "../src/types.mjs";

let activePort = null;

window.__SELUNE_DAPP__ = {
  generateRandomId128,
  buildCanonicalTranscript,
  sha256,
  bytesToHex,
  decodeAndMatchPublicHandoffResponse,
  launchTopLevelSignerHandoff,

  async mountDelegatedFrame(signerOrigin, sessionId, allowAttr = "cross-origin-isolated; publickey-credentials-get 'src'") {
    const mount = document.getElementById("frame-mount");
    mount.innerHTML = "";
    const iframe = document.createElement("iframe");
    iframe.id = "selune-delegated-frame";
    iframe.allow = allowAttr;
    iframe.src = `${signerOrigin}/web/frame.html?parentOrigin=${encodeURIComponent(window.location.origin)}&sessionId=${encodeURIComponent(sessionId)}`;

    const bootedPromise = new Promise((resolve, reject) => {
      const timer = setTimeout(() => reject(new Error("frame_boot_timeout")), 8000);
      const onMsg = (ev) => {
        if (ev.origin === signerOrigin && ev.source === iframe.contentWindow && ev.data?.type === "frame_booted") {
          clearTimeout(timer);
          window.removeEventListener("message", onMsg);
          resolve(ev.data);
        }
      };
      window.addEventListener("message", onMsg);
    });

    mount.appendChild(iframe);
    const booted = await bootedPromise;

    // Bootstrap private MessagePort pinned to exact signerOrigin
    const mc = new MessageChannel();
    activePort = mc.port1;
    const readyPromise = new Promise((resolve, reject) => {
      const timer = setTimeout(() => reject(new Error("frame_port_ready_timeout")), 8000);
      activePort.onmessage = (ev) => {
        if (ev.data?.type === "frame_ready") {
          clearTimeout(timer);
          resolve(ev.data);
        }
      };
    });
    iframe.contentWindow.postMessage(
      { version: PROTOCOL_VERSION, sessionId, type: "bootstrap_port" },
      signerOrigin,
      [mc.port2]
    );
    const ready = await readyPromise;
    return { booted, ready };
  },

  async sendFrameMessage(msg) {
    if (!activePort) throw new Error("No active MessagePort");
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => reject(new Error("frame_msg_timeout")), 8000);
      activePort.onmessage = (ev) => {
        clearTimeout(timer);
        resolve(ev.data);
      };
      activePort.postMessage(msg);
    });
  },
};
