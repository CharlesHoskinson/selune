#!/usr/bin/env node
// BachBit local listening server — strictly bound to 127.0.0.1 with HTTP Range (206) streaming.
import http from "node:http";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(__dirname, "..");
const WEB_DIR = __dirname;
const ARTIFACTS_DIR = path.join(REPO_ROOT, "artifacts");
const EXAMPLES_DIR = path.join(REPO_ROOT, "examples");
const FONTS_DIR = path.join(WEB_DIR, "fonts");

const HOST = "127.0.0.1";
const PORT = Number(process.env.PORT || 4175);

const CURATED_META = {
  // === BachBit v2 Compositions (Euterpea + Kulitta + Counterpoint + KTH + 3D Stage) ===
  "bachbit-fugue-dminor": {
    order: 1,
    group: "v2",
    title: "BachBit Fugue & Passacaglia in D Minor",
    subtitle: "3-voice baroque fugue (tonal answer, invertible CS, episodes, stretto), 4th-species cello, felt piano & coupled lute in 5-limit JI",
    lufs: -19.33,
    truePeakDbtp: -1.02,
    lraLu: 10.33,
    musicalityScore: 91.1,
    sections: [
      { startBar: 0, endBar: 6, label: "Solo Intro" },
      { startBar: 6, endBar: 16, label: "Fugue Exposition" },
      { startBar: 16, endBar: 24, label: "Tonnetz Episode" },
      { startBar: 24, endBar: 34, label: "Breath & Climax" },
      { startBar: 34, endBar: 40, label: "Picardy Coda" },
    ],
  },
  "kulitta-cathedral-nocturne": {
    order: 2,
    group: "v2",
    title: "Kulitta Cathedral Nocturne",
    subtitle: "PTGG harmony, Neo-Riemannian chromatic mediant bridge, 1.5-beat silence breath, morphing choir/brass climax & morendo ritardando",
    lufs: -17.31,
    truePeakDbtp: -1.02,
    lraLu: 15.30,
    musicalityScore: 88.4,
    sections: [
      { startBar: 0, endBar: 8, label: "Intimate Dawn" },
      { startBar: 8, endBar: 16, label: "Rising Chamber" },
      { startBar: 16, endBar: 24, label: "Tonnetz Wander" },
      { startBar: 24, endBar: 34, label: "Golden Climax" },
      { startBar: 34, endBar: 40, label: "Morendo Coda" },
    ],
  },
  "midnight-velvet-swing": {
    order: 3,
    group: "v2",
    title: "Midnight Velvet Swing",
    subtitle: "Friberg-Sundström jazz swing pocket, Kulitta rootless OPTIC voicings, 1/f vibrato lead, OU analog drift & physical tape warmth",
    lufs: -16.01,
    truePeakDbtp: -2.65,
    lraLu: 5.89,
    musicalityScore: 88.9,
    sections: [
      { startBar: 0, endBar: 8, label: "Velvet Intro" },
      { startBar: 8, endBar: 16, label: "Head Theme" },
      { startBar: 16, endBar: 26, label: "1/f Solo Chorus" },
      { startBar: 26, endBar: 34, label: "Shout Climax" },
      { startBar: 34, endBar: 40, label: "Late Outro" },
    ],
  },
  "velvet-fractals-19edo": {
    order: 4,
    group: "v2",
    title: "Velvet Fractals II (19-EDO)",
    subtitle: "19-EDO microtonal L-system, IRCAM Factor Oracle, Xenakis Boolean Sieve polymetry, J Dilla pocket & circular Perlin2 Sallen-Key sweeps",
    lufs: -15.58,
    truePeakDbtp: -2.22,
    lraLu: 20.01,
    musicalityScore: 85.9,
    sections: [
      { startBar: 0, endBar: 8, label: "Fractal Seed" },
      { startBar: 8, endBar: 16, label: "Dilla Pocket" },
      { startBar: 16, endBar: 24, label: "Oracle Break" },
      { startBar: 24, endBar: 34, label: "Polymetric Climax" },
      { startBar: 34, endBar: 40, label: "Crystal Decay" },
    ],
  },
  "alpine-eno-chamber": {
    order: 5,
    group: "v2",
    title: "Alpine Dawn Chamber",
    subtitle: "5-limit Just Intonation (beatless 5:4 thirds), 1/f fractal coupled harp, bowed cello 3rd-species counterpoint & wooden flute canon",
    lufs: -20.17,
    truePeakDbtp: -0.98,
    lraLu: 14.86,
    musicalityScore: 84.4,
    sections: [
      { startBar: 0, endBar: 8, label: "Mist Solo" },
      { startBar: 8, endBar: 16, label: "Flute Canon" },
      { startBar: 16, endBar: 24, label: "Meadow 1/f Dance" },
      { startBar: 24, endBar: 34, label: "Summit Bloom" },
      { startBar: 34, endBar: 40, label: "Valley Rest" },
    ],
  },
  // === BachBit v1 Baseline (kept for A/B comparison) ===
  "bachbit-prelude": {
    order: 11,
    group: "v1",
    title: "v1 · BachBit Prelude in D Minor",
    subtitle: "v1 baseline (16-bar static .during() loops) — kept for direct A/B comparison against v2",
    lufs: -15.43,
    truePeakDbtp: -4.00,
    sections: [
      { startBar: 0, endBar: 4, label: "Lute & Pedal" },
      { startBar: 4, endBar: 8, label: "Fugue Subject" },
      { startBar: 8, endBar: 14, label: "Cathedral Chorale" },
      { startBar: 14, endBar: 16, label: "Picardy Cadence" },
    ],
  },
  "moonlight-drive": {
    order: 12,
    group: "v1",
    title: "v1 · Moonlight Drive",
    subtitle: "v1 baseline (16-bar synthwave loop) — kept for A/B comparison",
    lufs: -14.27,
    truePeakDbtp: -1.51,
    sections: [
      { startBar: 0, endBar: 4, label: "Night Pulse" },
      { startBar: 4, endBar: 8, label: "TZFM Arpeggio" },
      { startBar: 8, endBar: 14, label: "Synthwave Drop" },
      { startBar: 14, endBar: 16, label: "Hall Shimmer" },
    ],
  },
  "alpine-morning": {
    order: 13,
    group: "v1",
    title: "v1 · Alpine Morning",
    subtitle: "v1 baseline (16-bar 5-limit JI loop) — kept for A/B comparison",
    lufs: -16.50,
    truePeakDbtp: -3.32,
    sections: [
      { startBar: 0, endBar: 4, label: "Dawn Harp" },
      { startBar: 4, endBar: 8, label: "Marimba & Groove" },
      { startBar: 8, endBar: 14, label: "Full Ensemble" },
      { startBar: 14, endBar: 16, label: "Bell Cadence" },
    ],
  },
  "velvet-fractals": {
    order: 14,
    group: "v1",
    title: "v1 · Velvet Fractals",
    subtitle: "v1 baseline (16-bar 19-EDO loop) — kept for A/B comparison",
    lufs: -13.30,
    truePeakDbtp: -1.02,
    sections: [
      { startBar: 0, endBar: 4, label: "Euclidean Grid" },
      { startBar: 4, endBar: 8, label: "TZFM Bass" },
      { startBar: 8, endBar: 14, label: "19-EDO Swells" },
      { startBar: 14, endBar: 16, label: "Fractal Tail" },
    ],
  },
  "cathedral-sunrise": {
    order: 15,
    group: "v1",
    title: "v1 · Cathedral Sunrise",
    subtitle: "v1 baseline (16-bar 3.4 dB flat dynamic range) — kept for A/B comparison",
    lufs: -14.69,
    truePeakDbtp: -2.47,
    sections: [
      { startBar: 0, endBar: 4, label: "Choir Dawn" },
      { startBar: 4, endBar: 8, label: "Half-Time Swell" },
      { startBar: 8, endBar: 14, label: "Widescreen Climax" },
      { startBar: 14, endBar: 16, label: "C Major Decay" },
    ],
  },
  "kanal-mbt": {
    order: 21,
    group: "studies",
    title: "Kanal-MBT (4-Bar Study)",
    subtitle: "4-bar analog synthwave reference study",
  },
  "dahoam-mbt": {
    order: 22,
    group: "studies",
    title: "Dahoam-MBT (4-Bar Study)",
    subtitle: "4-bar 5-limit Just Intonation acoustic study",
  },
  "walzer-showcase-v3": {
    order: 23,
    group: "studies",
    title: "Walzer Showcase v3 (4-Bar Study)",
    subtitle: "4-bar 19-EDO adaptive score study",
  },
};

const TUNING_LABELS = {
  "5limit": "5-Limit JI",
  "12edo": "12-EDO",
  "19edo": "19-EDO",
  "31edo": "31-EDO",
  "pythagorean": "Pythagorean",
  "meantone": "Meantone",
};

const waveformCache = new Map();
const wavInfoCache = new Map();

function parseWavHeader(buf) {
  if (buf.length < 44 || buf.toString("ascii", 0, 4) !== "RIFF" || buf.toString("ascii", 8, 12) !== "WAVE") {
    throw new Error("Invalid WAV header");
  }
  let offset = 12;
  let sampleRate = 48000;
  let channels = 2;
  let bitsPerSample = 16;
  let dataOffset = 44;
  let dataSize = buf.length - 44;

  while (offset + 8 <= buf.length) {
    const chunkId = buf.toString("ascii", offset, offset + 4);
    const chunkSize = buf.readUInt32LE(offset + 4);
    if (chunkId === "fmt ") {
      channels = buf.readUInt16LE(offset + 10);
      sampleRate = buf.readUInt32LE(offset + 12);
      bitsPerSample = buf.readUInt16LE(offset + 22);
    } else if (chunkId === "data") {
      dataOffset = offset + 8;
      dataSize = Math.min(chunkSize, buf.length - dataOffset);
      break;
    }
    offset += 8 + chunkSize + (chunkSize & 1);
  }

  const bytesPerSample = bitsPerSample / 8;
  const frameSize = channels * bytesPerSample;
  const frames = Math.floor(dataSize / frameSize);
  const duration = frames / sampleRate;

  let peak = 0;
  let sumSq = 0;
  const totalSamples = frames * channels;
  if (bitsPerSample === 16) {
    for (let i = 0; i < totalSamples; i++) {
      const s = buf.readInt16LE(dataOffset + i * 2) / 32768;
      const a = Math.abs(s);
      if (a > peak) peak = a;
      sumSq += s * s;
    }
  }
  const rms = totalSamples > 0 ? Math.sqrt(sumSq / totalSamples) : 0;
  const peakDbfs = 20 * Math.log10(Math.max(peak, 1e-9));
  const rmsDbfs = 20 * Math.log10(Math.max(rms, 1e-9));

  return {
    sampleRate,
    channels,
    bitsPerSample,
    dataOffset,
    dataSize,
    frames,
    duration,
    bytes: buf.length,
    peakDbfs: Number(peakDbfs.toFixed(2)),
    rmsDbfs: Number(rmsDbfs.toFixed(2)),
  };
}

function getWavInfo(id) {
  const wavPath = path.join(ARTIFACTS_DIR, `${id}.wav`);
  const stat = fs.statSync(wavPath);
  const cached = wavInfoCache.get(id);
  if (cached && cached.mtimeMs === stat.mtimeMs && cached.size === stat.size) {
    return cached.info;
  }
  const buf = fs.readFileSync(wavPath);
  const info = parseWavHeader(buf);
  wavInfoCache.set(id, { mtimeMs: stat.mtimeMs, size: stat.size, info });
  return info;
}

function getWaveform(id, bins = 260) {
  const wavPath = path.join(ARTIFACTS_DIR, `${id}.wav`);
  const stat = fs.statSync(wavPath);
  const cacheKey = `${id}:${bins}`;
  const cached = waveformCache.get(cacheKey);
  if (cached && cached.mtimeMs === stat.mtimeMs && cached.size === stat.size) {
    return cached.data;
  }

  const buf = fs.readFileSync(wavPath);
  const info = parseWavHeader(buf);
  const peaksL = new Array(bins).fill(0);
  const peaksR = new Array(bins).fill(0);
  const rmsArr = new Array(bins).fill(0);

  if (info.bitsPerSample === 16 && info.frames > 0) {
    const step = info.frames / bins;
    const ch = info.channels;
    const stride = ch * 2;
    for (let b = 0; b < bins; b++) {
      const f0 = Math.floor(b * step);
      const f1 = Math.min(info.frames, Math.max(f0 + 1, Math.floor((b + 1) * step)));
      let maxL = 0;
      let maxR = 0;
      let sumSq = 0;
      let count = 0;
      const inc = f1 - f0 > 4000 ? 2 : 1;
      for (let f = f0; f < f1; f += inc) {
        const pos = info.dataOffset + f * stride;
        const l = buf.readInt16LE(pos) / 32768;
        const r = ch > 1 ? buf.readInt16LE(pos + 2) / 32768 : l;
        const al = Math.abs(l);
        const ar = Math.abs(r);
        if (al > maxL) maxL = al;
        if (ar > maxR) maxR = ar;
        sumSq += 0.5 * (l * l + r * r);
        count++;
      }
      peaksL[b] = Number(maxL.toFixed(4));
      peaksR[b] = Number(maxR.toFixed(4));
      rmsArr[b] = Number(Math.sqrt(sumSq / Math.max(1, count)).toFixed(4));
    }
  }

  const data = {
    id,
    bins,
    duration: Number(info.duration.toFixed(3)),
    sampleRate: info.sampleRate,
    peaksL,
    peaksR,
    rms: rmsArr,
  };
  waveformCache.set(cacheKey, { mtimeMs: stat.mtimeMs, size: stat.size, data });
  return data;
}

function parseWzr(id) {
  const wzrPath = path.join(EXAMPLES_DIR, `${id}.wzr`);
  if (!fs.existsSync(wzrPath)) return null;
  const src = fs.readFileSync(wzrPath, "utf8");

  // Support both v1 `tempo N` and v2 `tempo_map { 0: N, ... }`
  const tempoDirect = src.match(/^tempo\s+([0-9.]+)/m);
  const tempoMapFirst = src.match(/^tempo_map\s*\{\s*0\s*:\s*([0-9.]+)/m);
  const tempo = Number((tempoDirect || tempoMapFirst || [])[1] || 108);

  // Support both v1 `bars N` and v2 `section name(N)` + `arrange [...]`
  const sectionMap = new Map();
  const sectionRe = /^section\s+([a-zA-Z0-9_]+)\s*\(\s*(\d+)\s*\)\s*\{([\s\S]*?)\}/gm;
  let sm;
  while ((sm = sectionRe.exec(src)) !== null) {
    sectionMap.set(sm[1], { bars: Number(sm[2]), body: sm[3] });
  }
  const arrangeMatch = src.match(/^arrange\s*\[([^\]]+)\]/m);
  let bars = Number((src.match(/^bars\s+(\d+)/m) || [])[1] || 0);
  const arrangeSpans = [];
  if (arrangeMatch) {
    let cur = 0;
    for (const rawName of arrangeMatch[1].split(",")) {
      const name = rawName.trim();
      const info = sectionMap.get(name);
      if (info) {
        arrangeSpans.push({ name, startBar: cur, endBar: cur + info.bars, body: info.body });
        cur += info.bars;
      }
    }
    if (cur > 0) bars = cur;
  }
  if (bars <= 0) bars = 4;

  const scale = (src.match(/^scale\s+"([^"]+)"/m) || [])[1] || "C major";
  const tuningRaw = (src.match(/^tuning\s+"([^"]+)"/m) || [])[1] || "12edo";
  const ceilingMatch = src.match(/ceiling:\s*([-0-9.]+)/);
  const driveMatch = src.match(/drive:\s*([-0-9.]+)/);

  const parts = [];
  const lines = src.split("\n");
  for (const line of lines) {
    // v1: `part_name: ...`
    const m1 = line.match(/^([a-zA-Z0-9_]+)\s*:\s*(.+)$/);
    if (m1) {
      const name = m1[1];
      const body = m1[2];
      const synthMatch = body.match(/\.s\("([^"]+)"\)/) || body.match(/^s\("([^"]+)"\)/);
      const filterMatch = body.match(/\.ftype\("([^"]+)"\)/);
      const duringMatch = body.match(/\.during\(\s*([0-9.]+)\s*,\s*([0-9.]+)\s*\)/);
      const orbitMatch = body.match(/\.orbit\(\s*(\d+)\s*\)/);
      const panMatch = body.match(/\.pan\(\s*([0-9.]+)\s*\)/);
      const isDrum = /^s\(/.test(body.trim());
      parts.push({
        name,
        synth: isDrum ? "drums" : (synthMatch ? synthMatch[1] : "synth"),
        filter: filterMatch ? filterMatch[1] : null,
        startBar: duringMatch ? Number(duringMatch[1]) : 0,
        endBar: duringMatch ? Number(duringMatch[2]) : bars,
        orbit: orbitMatch ? Number(orbitMatch[1]) : 0,
        pan: panMatch ? Number(panMatch[1]) : 0.5,
      });
      continue;
    }

    // v2: `track name = ...`
    const m2 = line.match(/^track\s+([a-zA-Z0-9_]+)\s*=\s*(.+)$/);
    if (m2) {
      const name = m2[1];
      const body = m2[2];
      const synthMatch = body.match(/\.s\("([^"]+)"\)/) || body.match(/^s\("([^"]+)"\)/);
      const stageMatch = body.match(/\.stage\("([^"]+)"\)/);
      const bodyMatch = body.match(/\.body\("([^"]+)"\)/);
      const isDrum = /^s\(/.test(body.trim());
      let startBar = bars;
      let endBar = 0;
      const reName = new RegExp(`\\b${name}\\b`);
      for (const sec of arrangeSpans) {
        if (reName.test(sec.body)) {
          if (sec.startBar < startBar) startBar = sec.startBar;
          if (sec.endBar > endBar) endBar = sec.endBar;
        }
      }
      if (endBar <= startBar) { startBar = 0; endBar = bars; }
      parts.push({
        name,
        synth: isDrum ? "drums" : (synthMatch ? synthMatch[1] : "synth"),
        filter: [bodyMatch ? bodyMatch[1] : null, stageMatch ? stageMatch[1] : null].filter(Boolean).join(" · ") || null,
        startBar,
        endBar,
        orbit: 0,
        pan: 0.5,
      });
      continue;
    }

    // v2: `fugue name {` or `canon name {`
    const m3 = line.match(/^(fugue|canon)\s+([a-zA-Z0-9_]+)\s*\{/);
    if (m3) {
      const kind = m3[1];
      const name = m3[2];
      let startBar = bars;
      let endBar = 0;
      const reName = new RegExp(`\\b${name}\\b`);
      for (const sec of arrangeSpans) {
        if (reName.test(sec.body)) {
          if (sec.startBar < startBar) startBar = sec.startBar;
          if (sec.endBar > endBar) endBar = sec.endBar;
        }
      }
      if (endBar <= startBar) { startBar = 0; endBar = bars; }
      parts.push({
        name,
        synth: kind,
        filter: kind === "fugue" ? "3-voice fg" : "canon",
        startBar,
        endBar,
        orbit: 0,
        pan: 0.5,
      });
    }
  }

  return {
    tempo,
    bars,
    scale,
    tuningRaw,
    tuningLabel: TUNING_LABELS[tuningRaw.toLowerCase()] || tuningRaw,
    masterCeiling: ceilingMatch ? Number(ceilingMatch[1]) : null,
    masterDrive: driveMatch ? Number(driveMatch[1]) : null,
    parts,
    hasWzr: true,
  };
}

function buildTrackCatalog() {
  if (!fs.existsSync(ARTIFACTS_DIR)) return [];
  const wavFiles = fs.readdirSync(ARTIFACTS_DIR).filter((f) => f.endsWith(".wav"));
  const tracks = wavFiles.map((file) => {
    const id = file.replace(/\.wav$/, "");
    const wav = getWavInfo(id);
    const wzr = parseWzr(id);
    const curated = CURATED_META[id] || {};
    const fallbackTitle = id
      .split("-")
      .map((w) => w.charAt(0).toUpperCase() + w.slice(1))
      .join(" ");

    const bars = wzr ? wzr.bars : 4;
    const tempo = wzr ? wzr.tempo : 120;
    const musicalSec = (bars * 4 * 60) / tempo;

    return {
      id,
      order: curated.order ?? 99,
      group: curated.group ?? (bars >= 24 ? "v2" : bars >= 8 ? "v1" : "studies"),
      title: curated.title || fallbackTitle,
      subtitle: curated.subtitle || "Rendered directly by the BachBit MoonBit 1.0 RC1 synthesis engine",
      audioUrl: `/artifacts/${encodeURIComponent(file)}`,
      wzrUrl: wzr ? `/examples/${encodeURIComponent(id + ".wzr")}` : null,
      duration: Number(wav.duration.toFixed(3)),
      musicalDuration: Number(Math.min(wav.duration, musicalSec).toFixed(3)),
      sampleRate: wav.sampleRate,
      channels: wav.channels,
      bitsPerSample: wav.bitsPerSample,
      bytes: wav.bytes,
      peakDbfs: wav.peakDbfs,
      rmsDbfs: wav.rmsDbfs,
      lufs: curated.lufs ?? null,
      truePeakDbtp: curated.truePeakDbtp ?? null,
      lraLu: curated.lraLu ?? null,
      musicalityScore: curated.musicalityScore ?? null,
      tempo,
      bars,
      scale: wzr ? wzr.scale : "—",
      tuning: wzr ? wzr.tuningLabel : "12-EDO",
      tuningRaw: wzr ? wzr.tuningRaw : "12edo",
      masterCeiling: wzr ? wzr.masterCeiling : null,
      masterDrive: wzr ? wzr.masterDrive : null,
      parts: wzr ? wzr.parts : [],
      sections: curated.sections || [{ startBar: 0, endBar: bars, label: `${bars}-Bar Study` }],
    };
  });

  tracks.sort((a, b) => a.order - b.order || a.title.localeCompare(b.title));
  return tracks;
}

function safeName(raw, ext) {
  const decoded = decodeURIComponent(raw);
  if (!/^[a-zA-Z0-9._-]+$/.test(decoded) || decoded.includes("..")) return null;
  if (ext && !decoded.endsWith(ext)) return null;
  return decoded;
}

function sendJson(res, status, obj) {
  const body = JSON.stringify(obj);
  res.writeHead(status, {
    "Content-Type": "application/json; charset=utf-8",
    "Content-Length": Buffer.byteLength(body),
    "Cache-Control": "no-cache",
  });
  res.end(body);
}

function sendStaticFile(req, res, filePath, contentType, cacheControl = "no-cache") {
  if (!fs.existsSync(filePath)) {
    res.writeHead(404, { "Content-Type": "text/plain; charset=utf-8" });
    res.end("Not found");
    return;
  }
  const stat = fs.statSync(filePath);
  const total = stat.size;
  const rangeHeader = req.headers.range;

  if (rangeHeader && /^bytes=/.test(rangeHeader)) {
    const spec = rangeHeader.replace(/^bytes=/, "").split(",")[0].trim();
    const [startStr, endStr] = spec.split("-");
    let start = startStr === "" ? NaN : Number.parseInt(startStr, 10);
    let end = endStr === "" ? NaN : Number.parseInt(endStr, 10);

    if (Number.isNaN(start) && !Number.isNaN(end)) {
      start = Math.max(0, total - end);
      end = total - 1;
    } else if (!Number.isNaN(start) && Number.isNaN(end)) {
      end = total - 1;
    }

    if (Number.isNaN(start) || Number.isNaN(end) || start < 0 || end >= total || start > end) {
      res.writeHead(416, { "Content-Range": `bytes */${total}` });
      res.end();
      return;
    }

    const chunkLength = end - start + 1;
    res.writeHead(206, {
      "Content-Type": contentType,
      "Content-Range": `bytes ${start}-${end}/${total}`,
      "Accept-Ranges": "bytes",
      "Content-Length": chunkLength,
      "Cache-Control": cacheControl,
    });
    if (req.method === "HEAD") {
      res.end();
      return;
    }
    fs.createReadStream(filePath, { start, end }).pipe(res);
    return;
  }

  res.writeHead(200, {
    "Content-Type": contentType,
    "Accept-Ranges": "bytes",
    "Content-Length": total,
    "Cache-Control": cacheControl,
  });
  if (req.method === "HEAD") {
    res.end();
    return;
  }
  fs.createReadStream(filePath).pipe(res);
}

const server = http.createServer((req, res) => {
  if (req.method !== "GET" && req.method !== "HEAD") {
    res.writeHead(405, { "Content-Type": "text/plain; charset=utf-8" });
    res.end("Method not allowed");
    return;
  }

  const url = new URL(req.url || "/", `http://${HOST}:${PORT}`);
  const pathname = url.pathname;

  try {
    if (pathname === "/" || pathname === "/player.html" || pathname === "/index") {
      sendStaticFile(req, res, path.join(WEB_DIR, "player.html"), "text/html; charset=utf-8");
      return;
    }

    if (pathname === "/studio" || pathname === "/studio.html" || pathname === "/index.html") {
      sendStaticFile(req, res, path.join(WEB_DIR, "index.html"), "text/html; charset=utf-8");
      return;
    }

    if (pathname === "/worklet.js") {
      sendStaticFile(req, res, path.join(WEB_DIR, "worklet.js"), "application/javascript; charset=utf-8");
      return;
    }

    if (pathname.startsWith("/fonts/")) {
      const name = safeName(pathname.slice("/fonts/".length), ".woff2");
      if (!name) {
        res.writeHead(400);
        res.end("Bad font path");
        return;
      }
      sendStaticFile(req, res, path.join(FONTS_DIR, name), "font/woff2", "public, max-age=86400");
      return;
    }

    if (pathname === "/api/tracks") {
      const tracks = buildTrackCatalog();
      sendJson(res, 200, { engine: "BachBit v2", sampleRate: 48000, tracks });
      return;
    }

    if (pathname.startsWith("/api/waveform/")) {
      const rawId = pathname.slice("/api/waveform/".length);
      const id = safeName(rawId, null);
      if (!id || !fs.existsSync(path.join(ARTIFACTS_DIR, `${id}.wav`))) {
        sendJson(res, 404, { error: "Track not found" });
        return;
      }
      const binsParam = Number(url.searchParams.get("bins") || 260);
      const bins = Math.max(64, Math.min(512, Number.isFinite(binsParam) ? Math.floor(binsParam) : 260));
      sendJson(res, 200, getWaveform(id, bins));
      return;
    }

    if (pathname.startsWith("/artifacts/")) {
      const name = safeName(pathname.slice("/artifacts/".length), ".wav");
      if (!name) {
        res.writeHead(400);
        res.end("Bad artifact path");
        return;
      }
      sendStaticFile(req, res, path.join(ARTIFACTS_DIR, name), "audio/wav");
      return;
    }

    if (pathname.startsWith("/examples/")) {
      const name = safeName(pathname.slice("/examples/".length), ".wzr");
      if (!name) {
        res.writeHead(400);
        res.end("Bad example path");
        return;
      }
      sendStaticFile(req, res, path.join(EXAMPLES_DIR, name), "text/plain; charset=utf-8");
      return;
    }

    res.writeHead(404, { "Content-Type": "text/plain; charset=utf-8" });
    res.end("Not found");
  } catch (err) {
    res.writeHead(500, { "Content-Type": "application/json; charset=utf-8" });
    res.end(JSON.stringify({ error: String(err && err.message ? err.message : err) }));
  }
});

server.listen(PORT, HOST, () => {
  const tracks = buildTrackCatalog();
  console.log(`BachBit v2 Listening Room listening on http://${HOST}:${PORT}/ (${tracks.length} tracks from ${REPO_ROOT})`);
});
