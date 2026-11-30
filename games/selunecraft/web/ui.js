/**
 * SelûneCraft v2 — Thin HUD & Modal DOM Shim (`web/ui.js`)
 * Keeps only DOM refs, modal listeners, and DOM reconciliation;
 * delegates vitals/lunar SVGs, mining bar, hotbar & modal slot view-models to MoonBit.
 */

import { renderTileIconDataUrl, renderItemIconDataUrl } from "./atlas.js";

const parseJson = (raw, fb = null) => { if (!raw || typeof raw !== "string") return fb; try { return JSON.parse(raw); } catch { return fb; } };

export const BEARING_PRECISION_RAD = 0.01;

export function quantizeBearingRad(bearingRad, precision = BEARING_PRECISION_RAD) {
  const step = Number.isFinite(precision) && precision > 0 ? precision : BEARING_PRECISION_RAD;
  const num = Number.isFinite(bearingRad) ? bearingRad : 0;
  const rounded = Math.round(num / step) * step;
  const normalized = Object.is(rounded, -0) ? 0 : rounded;
  const decimals = Math.max(0, Math.min(6, Math.ceil(-Math.log10(step))));
  return `${normalized.toFixed(decimals)}rad`;
}

const _textCache = new WeakMap();
const _classCache = new WeakMap();
const _styleCache = new WeakMap();

export function setTextIfChanged(el, value) {
  if (!el) return false;
  const next = value == null ? "" : String(value);
  if (_textCache.get(el) === next) return false;
  _textCache.set(el, next);
  if (el.textContent !== next) {
    el.textContent = next;
    return true;
  }
  return false;
}

export function setClassNameIfChanged(el, className) {
  if (!el) return false;
  const next = className == null ? "" : String(className);
  if (_classCache.get(el) === next) return false;
  _classCache.set(el, next);
  if (el.className !== next) {
    el.className = next;
    return true;
  }
  return false;
}

export function setStylePropertyIfChanged(el, prop, value, priority = "") {
  if (!el?.style) return false;
  const next = value == null ? "" : String(value);
  let propMap = _styleCache.get(el);
  if (!propMap) {
    propMap = new Map();
    _styleCache.set(el, propMap);
  }
  const cacheVal = priority ? `${next}!${priority}` : next;
  if (propMap.get(prop) === cacheVal) return false;
  propMap.set(prop, cacheVal);
  el.style.setProperty(prop, next, priority);
  return true;
}

export function setDestinationBearing(journeyEl, bearingRad, hasTarget = true, precision = BEARING_PRECISION_RAD) {
  if (!journeyEl) return false;
  let mutated = false;
  const wantDest = Boolean(hasTarget);
  if (journeyEl.classList?.contains("has-destination") !== wantDest) {
    journeyEl.classList?.toggle("has-destination", wantDest);
    mutated = true;
  }
  const quantized = quantizeBearingRad(wantDest ? bearingRad : 0, precision);
  if (setStylePropertyIfChanged(journeyEl, "--destination-bearing", quantized)) {
    mutated = true;
  }
  return mutated;
}

const DOM_IDS = {
  hotbar: "hotbar", hotbarLabel: "hotbar-label", vitalsWrap: "survival-vitals",
  hearts: "vitals-hearts", hunger: "vitals-hunger", oxygen: "vitals-oxygen",
  lunarIcon: "hud-lunar-icon", lunarName: "hud-lunar-name",
  miningBarWrap: "mining-bar-wrap", miningBarFill: "mining-bar-fill",
  journey: "journey", journeyTitle: "journey-title", journeyHint: "journey-hint", journeyDistance: "journey-distance",
  hudFps: "hud-fps", hudPos: "hud-pos", hudChunks: "hud-chunks", hudQuads: "hud-quads",
  hudMode: "hud-mode", hudSky: "hud-sky", hudBiome: "hud-biome", hudTarget: "hud-target", hudCounts: "hud-counts",
  backdrop: "screen-backdrop", screenInventory: "screen-inventory",
  screenCrafting: "screen-crafting", screenFurnace: "screen-furnace",
  screenChest: "screen-chest", screenDeath: "screen-death",
  deathCause: "death-cause", btnRespawn: "btn-respawn",
  cursorStack: "cursor-stack", cursorImg: "cursor-stack-img", cursorCount: "cursor-stack-count",
  invCraftGrid: "inv-craft-grid", invCraftOut: "inv-craft-out", invBackpack: "inv-backpack-grid", invHotbar: "inv-hotbar-grid",
  tableCraftGrid: "table-craft-grid", tableCraftOut: "table-craft-out", tableBackpack: "table-backpack-grid", tableHotbar: "table-hotbar-grid",
  furnaceInput: "furnace-slot-input", furnaceFuel: "furnace-slot-fuel", furnaceOutput: "furnace-slot-output",
  furnaceStatus: "furnace-status-pill", furnaceFlameFill: "furnace-flame-fill", furnaceBurnLabel: "furnace-burn-label",
  furnaceProgressFill: "furnace-progress-fill", furnaceProgressLabel: "furnace-progress-label",
  furnaceBackpack: "furnace-backpack-grid", furnaceHotbar: "furnace-hotbar-grid",
  chestPosLabel: "chest-pos-label", chestStorage: "chest-storage-grid", chestBackpack: "chest-backpack-grid", chestHotbar: "chest-hotbar-grid",
};

export class GameUI {
  constructor({ mbt, audio, atlasPixels, onSelectSlot, onCloseScreen, onRespawn, onToast }) {
    Object.assign(this, { mbt, audio, atlasPixels, onSelectSlot, onCloseScreen, onRespawn, onToast: onToast || (() => {}) });
    this.activeScreen = this.containerPos = this.lastInventory = null;
    this.lastVitalsKey = this.lastLunarKey = this.lastHotbarKey = "";
    this.lastHotbarRaw = "";
    this.lastHotbarSelected = -1;
    this.lastHotbarMode = "";
    this.lastHotbarLabel = "";
    this.lastInventoryRaw = "";
    this.lastMiningKey = "";
    this.lastMiningRaw = "";
    this.lastMiningVisible = null;
    this.lastMiningWidth = "";
    this.lastVitalsVisible = null;
    this.lastHeartsHtml = "";
    this.lastHungerHtml = "";
    this.lastShowOxygen = null;
    this.lastOxygenHtml = "";
    this.lastLunarSvg = "";
    this.lastLunarName = "";
    this.lastScreenRaw = "";
    this.lastFurnaceSlotSig = "";
    this.lastFurnaceMeterSig = "";
    this.lastFurnaceStatus = "";
    this.lastFurnaceBurning = null;
    this.lastFurnaceBurnHeight = "";
    this.lastFurnaceBurnLabel = "";
    this.lastFurnaceSmeltWidth = "";
    this.lastFurnaceSmeltLabel = "";
    this.lastCursorX = null;
    this.lastCursorY = null;
    this.lastBearingCss = null;
    this.lastHasDestination = null;
    this.lastJourneyVisible = null;
    this.deathShown = false;
    this.dom = Object.fromEntries(Object.entries(DOM_IDS).map(([k, id]) => [k, document.getElementById(id)]));
    this._installJourneyBearingGuard();
    this._bindModalEvents();
    this._buildInitialHotbar();
  }

  _installJourneyBearingGuard() {
    const style = this.dom.journey?.style;
    if (!style || style.__scBearingGuarded || typeof style.setProperty !== "function") return;
    const origSetProperty = style.setProperty.bind(style);
    const origRemoveProperty = typeof style.removeProperty === "function" ? style.removeProperty.bind(style) : null;
    const self = this;
    try {
      Object.defineProperty(style, "__scBearingGuarded", { value: true, configurable: true });
      Object.defineProperty(style, "setProperty", {
        configurable: true,
        writable: true,
        value(prop, val, priority = "") {
          if (prop === "--destination-bearing") {
            const raw = val == null ? "" : String(val).trim();
            let next = raw;
            if (raw.endsWith("rad")) {
              const num = Number.parseFloat(raw.slice(0, -3));
              if (Number.isFinite(num)) next = quantizeBearingRad(num, BEARING_PRECISION_RAD);
            } else if (raw !== "") {
              const num = Number(raw);
              if (Number.isFinite(num)) next = quantizeBearingRad(num, BEARING_PRECISION_RAD);
            }
            if (next === self.lastBearingCss && priority === "") return;
            self.lastBearingCss = next;
            origSetProperty(prop, next, priority);
            return;
          }
          origSetProperty(prop, val, priority);
        },
      });
      if (origRemoveProperty) {
        Object.defineProperty(style, "removeProperty", {
          configurable: true,
          writable: true,
          value(prop) {
            if (prop === "--destination-bearing") self.lastBearingCss = null;
            return origRemoveProperty(prop);
          },
        });
      }
    } catch {
      // ignore non-configurable style objects
    }
  }

  _bindModalEvents() {
    this.dom.backdrop?.addEventListener("contextmenu", (e) => e.preventDefault());
    this.dom.backdrop?.addEventListener("mousedown", (e) => { if (e.target === this.dom.backdrop) this.closeScreen(); });
    document.querySelectorAll("[data-close-screen]").forEach((b) => b.addEventListener("click", () => this.closeScreen()));
    this.dom.btnRespawn?.addEventListener("click", () => { this.audio?.playShrineChime(); this.onRespawn?.(); });
    window.addEventListener("mousemove", (e) => {
      if (this.activeScreen && this.dom.cursorStack && !this.dom.cursorStack.classList.contains("hidden")) {
        if (e.clientX !== this.lastCursorX) {
          this.lastCursorX = e.clientX;
          this.dom.cursorStack.style.left = `${e.clientX}px`;
        }
        if (e.clientY !== this.lastCursorY) {
          this.lastCursorY = e.clientY;
          this.dom.cursorStack.style.top = `${e.clientY}px`;
        }
      }
    });
  }

  _buildInitialHotbar() {
    if (!this.dom.hotbar) return;
    this.dom.hotbar.replaceChildren();
    for (let i = 0; i < 9; i++) {
      const btn = document.createElement("button");
      btn.type = "button"; btn.className = "hotbar-slot" + (i === 0 ? " selected" : ""); btn.dataset.slot = String(i);
      btn.addEventListener("click", (e) => { e.stopPropagation(); this.onSelectSlot?.(i); });
      this.dom.hotbar.appendChild(btn);
    }
  }

  isModalOpen() {
    return this.activeScreen !== null ||
      this.deathShown ||
      window.__SELUNECRAFT_MBT__?.isMenuModalOpen?.() === "true";
  }
  hasV2Inventory() { return typeof this.mbt.mc_inventory === "function"; }

  fetchInventory() {
    const raw = this.mbt.mc_inventory();
    if (typeof raw === "string" && raw === this.lastInventoryRaw && this.lastInventory) {
      return this.lastInventory;
    }
    const parsed = parseJson(raw);
    if (parsed && Array.isArray(parsed.slots)) {
      this.lastInventoryRaw = typeof raw === "string" ? raw : "";
      this.lastInventory = parsed;
      return parsed;
    }
    return this.lastInventory || { slots: new Array(36).fill(null), cursor: null, craftGrid: new Array(9).fill(null), selected: 0 };
  }

  getSelectedSlotItem(idx) {
    const inv = this.lastInventory || this.fetchInventory();
    return inv.slots[Math.max(0, Math.min(8, idx | 0))] || null;
  }

  renderVitals({ health = 20, hunger = 20, oxygen = 10, eyeInWater = false, mode = "survival" }) {
    if (!this.dom.vitalsWrap) return;
    const isCreative = mode === 1 || String(mode).toLowerCase() === "creative";
    const key = `${Math.round(health)}|${Math.round(hunger)}|${Math.round(oxygen)}|${eyeInWater ? 1 : 0}|${isCreative ? 1 : 0}`;
    if (key === this.lastVitalsKey) return;
    this.lastVitalsKey = key;
    const v = parseJson(this.mbt.mc_ui_vitals_html(health, hunger, oxygen, Boolean(eyeInWater), isCreative));
    if (!v) return;
    const visible = Boolean(v.visible);
    if (visible !== this.lastVitalsVisible) {
      this.lastVitalsVisible = visible;
      this.dom.vitalsWrap.classList.toggle("hidden", !visible);
    }
    if (!visible) return;
    if (this.dom.hearts && v.heartsHtml !== this.lastHeartsHtml) {
      this.lastHeartsHtml = v.heartsHtml;
      this.dom.hearts.innerHTML = v.heartsHtml;
      this.dom.hearts.dataset.value = String(v.health);
    }
    if (this.dom.hunger && v.hungerHtml !== this.lastHungerHtml) {
      this.lastHungerHtml = v.hungerHtml;
      this.dom.hunger.innerHTML = v.hungerHtml;
      this.dom.hunger.dataset.value = String(v.hunger);
    }
    if (this.dom.oxygen) {
      const showOx = Boolean(v.showOxygen);
      if (showOx !== this.lastShowOxygen) {
        this.lastShowOxygen = showOx;
        this.dom.oxygen.classList.toggle("hidden", !showOx);
      }
      if (showOx && v.oxygenHtml !== this.lastOxygenHtml) {
        this.lastOxygenHtml = v.oxygenHtml;
        this.dom.oxygen.innerHTML = v.oxygenHtml;
        this.dom.oxygen.dataset.value = String(v.oxygen);
      }
    }
  }

  renderLunarPhase(phaseIdx, phaseName = "") {
    const key = `${phaseIdx | 0}|${phaseName || ""}`;
    if (key === this.lastLunarKey) return;
    this.lastLunarKey = key;
    const lun = parseJson(this.mbt.mc_ui_lunar_html(phaseIdx | 0, phaseName || ""));
    if (!lun) return;
    if (this.dom.lunarIcon && lun.svg !== this.lastLunarSvg) {
      this.lastLunarSvg = lun.svg;
      this.dom.lunarIcon.innerHTML = lun.svg;
    }
    if (this.dom.lunarName && lun.name !== this.lastLunarName) {
      this.lastLunarName = lun.name;
      this.dom.lunarName.textContent = lun.name;
    }
  }

  updateMiningBar(mining, breakStage = 0) {
    if (!this.dom.miningBarWrap || !this.dom.miningBarFill) return;
    const active = Boolean(mining?.active);
    const elapsed = active ? (mining?.elapsed_ms || 0) | 0 : 0;
    const required = active ? (mining?.required_ms || 0) | 0 : 0;
    const stage = active ? (breakStage | 0) : 0;
    const key = `${active ? 1 : 0}|${elapsed}|${required}|${stage}`;
    if (key === this.lastMiningKey) return;
    this.lastMiningKey = key;
    const raw = this.mbt.mc_ui_mining_vm(active, elapsed, required, stage);
    if (typeof raw === "string" && raw === this.lastMiningRaw) return;
    this.lastMiningRaw = typeof raw === "string" ? raw : "";
    const m = parseJson(raw);
    if (!m) return;
    const visible = Boolean(m.visible);
    if (visible !== this.lastMiningVisible) {
      this.lastMiningVisible = visible;
      this.dom.miningBarWrap.classList.toggle("hidden", !visible);
    }
    if (visible && m.width !== this.lastMiningWidth) {
      this.lastMiningWidth = m.width;
      this.dom.miningBarFill.style.width = m.width;
    }
  }

  _populateSlotVm(el, vm) {
    if (!vm?.occupied) return;
    const url = renderItemIconDataUrl(this.atlasPixels, vm);
    if (url) { const img = document.createElement("img"); img.src = url; img.alt = vm.name || vm.id || ""; el.appendChild(img); }
    if (vm.countLabel) { const c = document.createElement("span"); c.className = "slot-count"; c.textContent = vm.countLabel; el.appendChild(c); }
    if (vm.durBar?.visible) {
      const tr = document.createElement("span"), fl = document.createElement("span");
      tr.className = "slot-dur-track"; fl.className = "slot-dur-fill";
      fl.style.width = vm.durBar.width; fl.style.background = vm.durBar.color;
      tr.appendChild(fl); el.appendChild(tr);
    }
  }

  renderHotbar(_slots, selectedIdx, mode = "survival") {
    if (!this.dom.hotbar) return;
    const raw = this.mbt.mc_ui_frame_vm("", 0, 0, 0, false, "");
    const sel = selectedIdx | 0;
    const modeKey = String(mode ?? "survival");
    if (typeof raw === "string" && raw === this.lastHotbarRaw && sel === this.lastHotbarSelected && modeKey === this.lastHotbarMode) {
      return;
    }
    this.lastHotbarRaw = typeof raw === "string" ? raw : "";
    this.lastHotbarSelected = sel;
    this.lastHotbarMode = modeKey;
    const hb = parseJson(raw)?.hotbar;
    if (!hb) return;
    const sig = `${hb.selected}|${hb.creative}|${sel}|${modeKey}|` + hb.slots.map((s) => (s.occupied ? `${s.id}:${s.count}:${s.durability || 0}` : "-")).join(",");
    if (sig === this.lastHotbarKey) return;
    this.lastHotbarKey = sig;
    this.dom.hotbar.querySelectorAll(".hotbar-slot").forEach((btn, idx) => {
      const s = hb.slots[idx];
      btn.classList.toggle("selected", Boolean(s?.selected));
      btn.replaceChildren();
      const num = document.createElement("span"); num.className = "slot-num"; num.textContent = s?.num || String(idx + 1);
      btn.appendChild(num); btn.title = s?.tooltip || `[${idx + 1}] Empty`;
      this._populateSlotVm(btn, s);
    });
    const nextLabel = hb.label || "Hand";
    if (this.dom.hotbarLabel && nextLabel !== this.lastHotbarLabel) {
      this.lastHotbarLabel = nextLabel;
      this.dom.hotbarLabel.textContent = nextLabel;
    }
  }

  renderDestinationBearing(bearingRad, hasTarget = true, precision = BEARING_PRECISION_RAD) {
    const journeyEl = this.dom.journey;
    if (!journeyEl) return false;
    let mutated = false;
    const wantDest = Boolean(hasTarget);
    if (wantDest !== this.lastHasDestination) {
      this.lastHasDestination = wantDest;
      journeyEl.classList.toggle("has-destination", wantDest);
      mutated = true;
    }
    const nextBearing = quantizeBearingRad(wantDest ? bearingRad : 0, precision);
    if (nextBearing !== this.lastBearingCss) {
      journeyEl.style.setProperty("--destination-bearing", nextBearing);
      this.lastBearingCss = nextBearing;
      mutated = true;
    }
    return mutated;
  }

  renderJourney({ quest, playing = false, playerX = 0, playerZ = 0, camYaw = 0, instructions = null } = {}) {
    const journeyEl = this.dom.journey;
    if (!journeyEl) return false;
    let mutated = false;
    if (instructions) {
      for (const instruction of instructions) {
        const relevant = quest?.stage === instruction.dataset?.journeyStage;
        const shouldHide = !relevant;
        if (instruction.classList?.contains("hidden") !== shouldHide) {
          instruction.classList.toggle("hidden", shouldHide);
          mutated = true;
        }
        if (relevant && setTextIfChanged(instruction, quest.hint)) mutated = true;
      }
    }
    const visible = Boolean(playing && quest && !this.isModalOpen());
    if (visible !== this.lastJourneyVisible) {
      this.lastJourneyVisible = visible;
      journeyEl.classList.toggle("hidden", !visible);
      mutated = true;
    }
    if (!visible) return mutated;
    if (setTextIfChanged(this.dom.journeyTitle, quest.title)) mutated = true;
    if (setTextIfChanged(this.dom.journeyHint, quest.hint)) mutated = true;
    const hasTarget = Number.isFinite(quest.x) && Number.isFinite(quest.z) && Number.isFinite(quest.distance);
    const distance = hasTarget ? `${Math.round(quest.distance)} m` : "";
    if (setTextIfChanged(this.dom.journeyDistance, distance)) mutated = true;
    const bearing = hasTarget ? Math.atan2(playerX - quest.x, quest.z - playerZ) + camYaw : 0;
    if (this.renderDestinationBearing(bearing, hasTarget, BEARING_PRECISION_RAD)) mutated = true;
    return mutated;
  }

  renderHudTelemetry({ fps, pos, chunks, quads, mode, sky, isNight, biome, target, counts } = {}) {
    let mutated = false;
    if (fps !== undefined && setTextIfChanged(this.dom.hudFps, fps)) mutated = true;
    if (pos !== undefined && setTextIfChanged(this.dom.hudPos, pos)) mutated = true;
    if (chunks !== undefined && setTextIfChanged(this.dom.hudChunks, chunks)) mutated = true;
    if (quads !== undefined && setTextIfChanged(this.dom.hudQuads, quads)) mutated = true;
    if (mode !== undefined && setTextIfChanged(this.dom.hudMode, mode)) mutated = true;
    if (sky !== undefined && setTextIfChanged(this.dom.hudSky, sky)) mutated = true;
    if (isNight !== undefined && setClassNameIfChanged(this.dom.hudSky, isNight ? "val val-amethyst" : "val")) mutated = true;
    if (biome !== undefined && setTextIfChanged(this.dom.hudBiome, biome)) mutated = true;
    if (target !== undefined && setTextIfChanged(this.dom.hudTarget, target)) mutated = true;
    if (counts !== undefined && setTextIfChanged(this.dom.hudCounts, counts)) mutated = true;
    return mutated;
  }

  _renderCursorVm(cursor) {
    if (!this.dom.cursorStack) return;
    if (!cursor?.visible || !this.activeScreen) { this.dom.cursorStack.classList.add("hidden"); return; }
    this.dom.cursorStack.classList.remove("hidden");
    if (this.dom.cursorImg) { this.dom.cursorImg.src = renderItemIconDataUrl(this.atlasPixels, cursor.slot); this.dom.cursorImg.alt = cursor.slot.name || cursor.slot.id || ""; }
    if (this.dom.cursorCount) setTextIfChanged(this.dom.cursorCount, cursor.countLabel || "");
  }

  openScreen(name, pos = null) {
    this.activeScreen = name; this.containerPos = pos;
    this.lastScreenRaw = "";
    this.lastFurnaceSlotSig = ""; this.lastFurnaceMeterSig = "";
    this.lastFurnaceStatus = ""; this.lastFurnaceBurning = null;
    this.lastFurnaceBurnHeight = ""; this.lastFurnaceBurnLabel = "";
    this.lastFurnaceSmeltWidth = ""; this.lastFurnaceSmeltLabel = "";
    try { if (document.pointerLockElement) document.exitPointerLock?.(); } catch {}
    if (name === "furnace" && pos) this.mbt.mc_furnace_state(pos.x, pos.y, pos.z);
    if (name === "chest" && pos) this.mbt.mc_chest_open(pos.x, pos.y, pos.z);
    this.dom.backdrop?.classList.remove("hidden");
    for (const [k, s] of [["screenInventory", "inventory"], ["screenCrafting", "crafting"], ["screenFurnace", "furnace"], ["screenChest", "chest"]]) {
      this.dom[k]?.classList.toggle("hidden", name !== s);
    }
    if (this.audio) { if (name === "chest") this.audio.playChestOpen(pos); else this.audio.playUiClick(); }
    this.refreshActiveScreen(false);
    window.__SELUNECRAFT_MBT__?.onContainerScreenChanged?.(name);
  }

  closeScreen(notify = true) {
    if (!this.activeScreen) return;
    this.activeScreen = this.containerPos = null;
    this.lastScreenRaw = "";
    this.lastFurnaceSlotSig = ""; this.lastFurnaceMeterSig = "";
    this.lastCursorX = null; this.lastCursorY = null;
    for (const k of ["backdrop", "screenInventory", "screenCrafting", "screenFurnace", "screenChest", "cursorStack"]) this.dom[k]?.classList.add("hidden");
    try { this.mbt.mc_close_container(); } catch {}
    window.__SELUNECRAFT_MBT__?.onContainerScreenChanged?.("");
    if (notify) this.onCloseScreen?.();
  }

  _makeSlotButton(vm, onMouseDown) {
    const btn = document.createElement("button");
    btn.type = "button"; btn.className = "inv-slot";
    if (vm?.occupied) { btn.title = vm.tooltip || vm.name || vm.id || ""; this._populateSlotVm(btn, vm); }
    btn.addEventListener("contextmenu", (e) => e.preventDefault());
    btn.addEventListener("mousedown", (e) => { e.preventDefault(); e.stopPropagation(); onMouseDown(e.button === 2 ? 1 : 0, Boolean(e.shiftKey)); });
    return btn;
  }

  _renderSlotList(el, vms, onClick, assignFirstFallbackId = false) {
    if (!el || !Array.isArray(vms)) return;
    el.replaceChildren();
    let firstAssigned = false;
    for (const s of vms) {
      const btn = this._makeSlotButton(s, (b, sh) => onClick(s.index, b, sh));
      if (assignFirstFallbackId && !firstAssigned) {
        btn.id = "sc-inv-slot-0";
        firstAssigned = true;
      }
      el.appendChild(btn);
    }
  }

  _invClick(slotIdx, button, shift) { this.audio?.playUiClick(); this.mbt.mc_inv_click(slotIdx, button, shift); this.refreshActiveScreen(); }

  _craftConfirm(gridSize) {
    if (this.mbt.mc_craft_confirm(gridSize) > 0) this.audio?.playCraft();
    else this.onToast("No free inventory slot for crafted item", 1800);
    this.refreshActiveScreen();
  }

  _furnaceSlotSignature(vm) {
    const f = vm.furnace;
    const keyOf = (s) => s?.occupied ? `${s.id || ""}:${s.count || 0}:${s.durability ?? ""}:${s.tileId ?? ""}` : "_";
    const listKey = (arr) => Array.isArray(arr) ? arr.map(keyOf).join(",") : "";
    const cur = vm.cursor?.visible ? `1:${keyOf(vm.cursor.slot)}:${vm.cursor.countLabel || ""}` : "0";
    return `${keyOf(f.input)}|${keyOf(f.fuel)}|${keyOf(f.output)}|${listKey(vm.inventory?.backpack)}|${listKey(vm.inventory?.hotbar)}|${cur}`;
  }

  refreshActiveScreen(fromFrameLoop = false) {
    if (!this.activeScreen) return;
    const pos = this.containerPos || { x: 0, y: 0, z: 0 };
    const raw = this.mbt.mc_ui_frame_vm(this.activeScreen, pos.x | 0, pos.y | 0, pos.z | 0, this.deathShown, "");
    if (fromFrameLoop && typeof raw === "string" && raw === this.lastScreenRaw) return;
    this.lastScreenRaw = typeof raw === "string" ? raw : "";
    const vm = parseJson(raw);
    if (!vm) return;

    if (this.activeScreen === "furnace" && vm.furnace) {
      const f = vm.furnace;
      const slotSig = this._furnaceSlotSignature(vm);
      const meterSig = `${f.status}|${Boolean(f.burning)}|${f.burnHeight}|${f.burnLabel}|${f.smeltWidth}|${f.smeltLabel}`;
      if (fromFrameLoop && slotSig === this.lastFurnaceSlotSig && meterSig === this.lastFurnaceMeterSig) {
        return;
      }
      if (meterSig !== this.lastFurnaceMeterSig) {
        this.lastFurnaceMeterSig = meterSig;
        if (this.dom.furnaceStatus) {
          if (f.status !== this.lastFurnaceStatus) { this.lastFurnaceStatus = f.status; this.dom.furnaceStatus.textContent = f.status; }
          const burning = Boolean(f.burning);
          if (burning !== this.lastFurnaceBurning) { this.lastFurnaceBurning = burning; this.dom.furnaceStatus.classList.toggle("burning", burning); }
        }
        if (this.dom.furnaceFlameFill && f.burnHeight !== this.lastFurnaceBurnHeight) {
          this.lastFurnaceBurnHeight = f.burnHeight;
          this.dom.furnaceFlameFill.style.height = f.burnHeight;
        }
        if (this.dom.furnaceBurnLabel && f.burnLabel !== this.lastFurnaceBurnLabel) {
          this.lastFurnaceBurnLabel = f.burnLabel;
          this.dom.furnaceBurnLabel.textContent = f.burnLabel;
        }
        if (this.dom.furnaceProgressFill && f.smeltWidth !== this.lastFurnaceSmeltWidth) {
          this.lastFurnaceSmeltWidth = f.smeltWidth;
          this.dom.furnaceProgressFill.style.width = f.smeltWidth;
        }
        if (this.dom.furnaceProgressLabel && f.smeltLabel !== this.lastFurnaceSmeltLabel) {
          this.lastFurnaceSmeltLabel = f.smeltLabel;
          this.dom.furnaceProgressLabel.textContent = f.smeltLabel;
        }
      }
      if (!fromFrameLoop || slotSig !== this.lastFurnaceSlotSig) {
        this.lastFurnaceSlotSig = slotSig;
        this.fetchInventory();
        this._renderCursorVm(vm.cursor);
        const onClick = (slot, b, sh) => { this.audio?.playUiClick(); this.mbt.mc_furnace_click(slot, b, sh); this.refreshActiveScreen(false); };
        for (const [el, s, idx] of [[this.dom.furnaceInput, f.input, 0], [this.dom.furnaceFuel, f.fuel, 1], [this.dom.furnaceOutput, f.output, 2]]) {
          if (el) {
            el.replaceChildren();
            const btn = this._makeSlotButton(s, (b, sh) => onClick(idx, b, sh));
            if (idx === 0) btn.id = "sc-inv-slot-0";
            el.appendChild(btn);
          }
        }
        this._renderSlotList(this.dom.furnaceBackpack, vm.inventory.backpack, (i, b, sh) => onClick(3 + i, b, sh));
        this._renderSlotList(this.dom.furnaceHotbar, vm.inventory.hotbar, (i, b, sh) => onClick(3 + i, b, sh));
      }
      return;
    }

    this.fetchInventory();
    this._renderCursorVm(vm.cursor);

    if (this.activeScreen === "inventory" || this.activeScreen === "crafting") {
      const t = this.activeScreen === "crafting";
      this._renderSlotList(t ? this.dom.tableCraftGrid : this.dom.invCraftGrid, vm.inventory.craftGrid, (i, b, sh) => this._invClick(i, b, sh));
      const outEl = t ? this.dom.tableCraftOut : this.dom.invCraftOut;
      if (outEl) {
        outEl.replaceChildren();
        const btn = this._makeSlotButton(vm.inventory.craftPreview, () => this._craftConfirm(t ? 3 : 2));
        if (vm.inventory.craftReady) btn.classList.add("craft-ready");
        outEl.appendChild(btn);
      }
      this._renderSlotList(t ? this.dom.tableBackpack : this.dom.invBackpack, vm.inventory.backpack, (i, b, sh) => this._invClick(i, b, sh), true);
      this._renderSlotList(t ? this.dom.tableHotbar : this.dom.invHotbar, vm.inventory.hotbar, (i, b, sh) => this._invClick(i, b, sh));
      return;
    }

    if (this.activeScreen === "chest" && vm.chest) {
      const c = vm.chest, onClick = (slot, b, sh) => { this.audio?.playUiClick(); this.mbt.mc_chest_click(slot, b, sh); this.refreshActiveScreen(); };
      if (this.dom.chestPosLabel) setTextIfChanged(this.dom.chestPosLabel, c.posLabel);
      this._renderSlotList(this.dom.chestStorage, c.slots, onClick, true);
      this._renderSlotList(this.dom.chestBackpack, vm.inventory.backpack, (i, b, sh) => onClick(27 + i, b, sh));
      this._renderSlotList(this.dom.chestHotbar, vm.inventory.hotbar, (i, b, sh) => onClick(27 + i, b, sh));
    }
  }

  updateDeathScreen(dead, cause = "") {
    const show = Boolean(dead);
    if (show === this.deathShown) return;
    this.deathShown = show;
    if (show) {
      this.closeScreen(false);
      try { if (document.pointerLockElement) document.exitPointerLock?.(); } catch {}
      const vm = parseJson(this.mbt.mc_ui_frame_vm("", 0, 0, 0, true, cause || ""));
      if (this.dom.deathCause) this.dom.deathCause.textContent = vm?.death?.cause || "You perished beneath the moonlit sky.";
      this.dom.screenDeath?.classList.remove("hidden");
    } else this.dom.screenDeath?.classList.add("hidden");
  }
}

export { renderTileIconDataUrl };
