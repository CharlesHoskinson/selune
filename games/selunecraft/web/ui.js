/**
 * SelûneCraft v2 — Survival & Creative HUD, Vitals & Modal Screen Manager (`web/ui.js`)
 *
 * Manages:
 * - Survival HUD: 10 hearts (20 HP), 10 hunger drumsticks (20 hunger), 10 oxygen bubbles,
 *   8-phase Selûne lunar glyph, mining progress bar, 9-slot hotbar with stack counts & durability bars
 * - Interactive Modal Screens:
 *     - `inventory`: 36 player slots (27 backpack + 9 hotbar) + 2×2 hand crafting (`36..39`)
 *     - `crafting`: Moonstone Crafting Table 3×3 (`36..44`) + 36 player slots
 *     - `furnace`: Silverfire Furnace (input 0, fuel 1, output 2, animated flame & progress, inv `3..38`)
 *     - `chest`: Moonstone Chest (27 chest slots `0..26` + 36 player slots `27..62`)
 *     - `death`: Cause of death + Respawn at Moonstone Shrine
 * - Graceful v1 fallback when running against the v1 ESM bundle before v2 engine merge
 */

import { HOTBAR_ITEMS, renderTileIconDataUrl, renderItemIconDataUrl } from "./atlas.js";
import { LUNAR_PHASE_NAMES } from "./webgl.js";

function heartSvg(fillState) {
  // fillState: 2 = full, 1 = half, 0 = empty
  const bg = "#1c2a44";
  const fg = "#ff5c7c";
  const hi = "#ffb3c2";
  if (fillState === 2) {
    return `<svg class="vital-icon" viewBox="0 0 16 16" aria-hidden="true"><path d="M8 14.2S2 10.4 2 5.8A3.3 3.3 0 0 1 8 4a3.3 3.3 0 0 1 6 1.8c0 4.6-6 8.4-6 8.4z" fill="${fg}" stroke="#4a1020" stroke-width="1.1"/><circle cx="5.4" cy="5.6" r="1.1" fill="${hi}"/></svg>`;
  }
  if (fillState === 1) {
    return `<svg class="vital-icon" viewBox="0 0 16 16" aria-hidden="true"><defs><clipPath id="hc"><rect x="0" y="0" width="8" height="16"/></clipPath></defs><path d="M8 14.2S2 10.4 2 5.8A3.3 3.3 0 0 1 8 4a3.3 3.3 0 0 1 6 1.8c0 4.6-6 8.4-6 8.4z" fill="${bg}" stroke="#4a1020" stroke-width="1.1"/><path d="M8 14.2S2 10.4 2 5.8A3.3 3.3 0 0 1 8 4a3.3 3.3 0 0 1 6 1.8c0 4.6-6 8.4-6 8.4z" fill="${fg}" clip-path="url(#hc)"/></svg>`;
  }
  return `<svg class="vital-icon" viewBox="0 0 16 16" aria-hidden="true"><path d="M8 14.2S2 10.4 2 5.8A3.3 3.3 0 0 1 8 4a3.3 3.3 0 0 1 6 1.8c0 4.6-6 8.4-6 8.4z" fill="${bg}" stroke="#35507a" stroke-width="1.1"/></svg>`;
}

function hungerSvg(fillState) {
  const bg = "#1c2a44";
  const fg = "#f59e0b";
  const bone = "#e5ecf5";
  if (fillState === 2) {
    return `<svg class="vital-icon" viewBox="0 0 16 16" aria-hidden="true"><ellipse cx="9.6" cy="6.6" rx="4.6" ry="3.8" fill="${fg}" stroke="#573108" stroke-width="1.1"/><path d="M5.4 9.6L3 12m0 0l-1-1m1 1l1 1" stroke="${bone}" stroke-width="1.7" stroke-linecap="round"/></svg>`;
  }
  if (fillState === 1) {
    return `<svg class="vital-icon" viewBox="0 0 16 16" aria-hidden="true"><ellipse cx="9.6" cy="6.6" rx="4.6" ry="3.8" fill="${bg}" stroke="#573108" stroke-width="1.1"/><path d="M9.6 2.8a4.6 3.8 0 0 0 0 7.6z" fill="${fg}"/><path d="M5.4 9.6L3 12" stroke="${bone}" stroke-width="1.7" stroke-linecap="round"/></svg>`;
  }
  return `<svg class="vital-icon" viewBox="0 0 16 16" aria-hidden="true"><ellipse cx="9.6" cy="6.6" rx="4.6" ry="3.8" fill="${bg}" stroke="#35507a" stroke-width="1.1"/><path d="M5.4 9.6L3 12" stroke="#536888" stroke-width="1.5" stroke-linecap="round"/></svg>`;
}

function bubbleSvg(filled) {
  if (filled) {
    return `<svg class="vital-icon" viewBox="0 0 16 16" aria-hidden="true"><circle cx="8" cy="8" r="5.5" fill="rgba(56,189,248,0.28)" stroke="#38bdf8" stroke-width="1.3"/><circle cx="6.2" cy="6.1" r="1.4" fill="#d6f6ff"/></svg>`;
  }
  return `<svg class="vital-icon" viewBox="0 0 16 16" aria-hidden="true"><circle cx="8" cy="8" r="5.5" fill="none" stroke="#2d476c" stroke-width="1.1" stroke-dasharray="2 2"/></svg>`;
}

function lunarPhaseSvg(phaseIdx) {
  const p = ((phaseIdx % 8) + 8) % 8;
  // Crisp miniature SVG disc for each of the 8 Selûne phases
  const shapes = [
    `<circle cx="8" cy="8" r="6" fill="#14223d" stroke="#768ead" stroke-width="1.2"/>`,
    `<circle cx="8" cy="8" r="6" fill="#14223d" stroke="#a7bad4" stroke-width="1"/><path d="M8 2a6 6 0 0 1 0 12 3.8 6 0 0 0 0-12z" fill="#dce7f5"/>`,
    `<circle cx="8" cy="8" r="6" fill="#14223d" stroke="#a7bad4" stroke-width="1"/><path d="M8 2a6 6 0 0 1 0 12z" fill="#dce7f5"/>`,
    `<circle cx="8" cy="8" r="6" fill="#dce7f5" stroke="#a7bad4" stroke-width="1"/><path d="M8 2a6 6 0 0 0 0 12 3.2 6 0 0 1 0-12z" fill="#14223d"/>`,
    `<circle cx="8" cy="8" r="6" fill="#e8f6ff" stroke="#38e8c6" stroke-width="1.3"/>`,
    `<circle cx="8" cy="8" r="6" fill="#dce7f5" stroke="#a7bad4" stroke-width="1"/><path d="M8 2a6 6 0 0 1 0 12 3.2 6 0 0 0 0-12z" fill="#14223d"/>`,
    `<circle cx="8" cy="8" r="6" fill="#14223d" stroke="#a7bad4" stroke-width="1"/><path d="M8 2a6 6 0 0 0 0 12z" fill="#dce7f5"/>`,
    `<circle cx="8" cy="8" r="6" fill="#14223d" stroke="#a7bad4" stroke-width="1"/><path d="M8 2a6 6 0 0 0 0 12 3.8 6 0 0 1 0-12z" fill="#dce7f5"/>`,
  ];
  return `<svg viewBox="0 0 16 16" width="13" height="13">${shapes[p]}</svg>`;
}

function durabilityColor(ratio) {
  if (ratio > 0.5) return "#38e8c6";
  if (ratio > 0.22) return "#fbbf24";
  return "#ff5c7c";
}

function safeJsonParse(raw, fallback = null) {
  if (!raw || typeof raw !== "string") return fallback;
  try {
    return JSON.parse(raw);
  } catch {
    return fallback;
  }
}

export class GameUI {
  constructor({ mbt, audio, atlasPixels, onSelectSlot, onCloseScreen, onRespawn, onToast }) {
    this.mbt = mbt;
    this.audio = audio;
    this.atlasPixels = atlasPixels;
    this.onSelectSlot = onSelectSlot;
    this.onCloseScreen = onCloseScreen;
    this.onRespawn = onRespawn;
    this.onToast = onToast || (() => {});

    this.activeScreen = null; // null | "inventory" | "crafting" | "furnace" | "chest"
    this.containerPos = null; // { x, y, z }
    this.lastInventory = null;
    this.lastVitalsKey = "";
    this.lastLunarKey = "";
    this.lastHotbarKey = "";
    this.deathShown = false;

    // Local fallback slots for standalone v1 testing (before v2 engine lands)
    this.v1FallbackSlots = new Array(36).fill(null);
    for (let i = 0; i < HOTBAR_ITEMS.length; i++) {
      const h = HOTBAR_ITEMS[i];
      this.v1FallbackSlots[i] = {
        id: h.name.toLowerCase().replace(/\s+/g, "_"),
        name: h.name,
        count: 64,
        durability: 0,
        maxDurability: 0,
        tile: h.tileId,
        blockId: h.blockId,
        isTool: false,
        isFood: false,
      };
    }

    this.dom = {
      hotbar: document.getElementById("hotbar"),
      hotbarLabel: document.getElementById("hotbar-label"),
      vitalsWrap: document.getElementById("survival-vitals"),
      hearts: document.getElementById("vitals-hearts"),
      hunger: document.getElementById("vitals-hunger"),
      oxygen: document.getElementById("vitals-oxygen"),
      lunarIcon: document.getElementById("hud-lunar-icon"),
      lunarName: document.getElementById("hud-lunar-name"),
      miningBarWrap: document.getElementById("mining-bar-wrap"),
      miningBarFill: document.getElementById("mining-bar-fill"),
      backdrop: document.getElementById("screen-backdrop"),
      screenInventory: document.getElementById("screen-inventory"),
      screenCrafting: document.getElementById("screen-crafting"),
      screenFurnace: document.getElementById("screen-furnace"),
      screenChest: document.getElementById("screen-chest"),
      screenDeath: document.getElementById("screen-death"),
      deathCause: document.getElementById("death-cause"),
      btnRespawn: document.getElementById("btn-respawn"),
      cursorStack: document.getElementById("cursor-stack"),
      cursorImg: document.getElementById("cursor-stack-img"),
      cursorCount: document.getElementById("cursor-stack-count"),
      // Grids
      invCraftGrid: document.getElementById("inv-craft-grid"),
      invCraftOut: document.getElementById("inv-craft-out"),
      invBackpack: document.getElementById("inv-backpack-grid"),
      invHotbar: document.getElementById("inv-hotbar-grid"),
      tableCraftGrid: document.getElementById("table-craft-grid"),
      tableCraftOut: document.getElementById("table-craft-out"),
      tableBackpack: document.getElementById("table-backpack-grid"),
      tableHotbar: document.getElementById("table-hotbar-grid"),
      furnaceInput: document.getElementById("furnace-slot-input"),
      furnaceFuel: document.getElementById("furnace-slot-fuel"),
      furnaceOutput: document.getElementById("furnace-slot-output"),
      furnaceStatus: document.getElementById("furnace-status-pill"),
      furnaceFlameFill: document.getElementById("furnace-flame-fill"),
      furnaceBurnLabel: document.getElementById("furnace-burn-label"),
      furnaceProgressFill: document.getElementById("furnace-progress-fill"),
      furnaceProgressLabel: document.getElementById("furnace-progress-label"),
      furnaceBackpack: document.getElementById("furnace-backpack-grid"),
      furnaceHotbar: document.getElementById("furnace-hotbar-grid"),
      chestPosLabel: document.getElementById("chest-pos-label"),
      chestStorage: document.getElementById("chest-storage-grid"),
      chestBackpack: document.getElementById("chest-backpack-grid"),
      chestHotbar: document.getElementById("chest-hotbar-grid"),
    };

    this._bindModalEvents();
    this._buildInitialHotbar();
  }

  _bindModalEvents() {
    if (this.dom.backdrop) {
      this.dom.backdrop.addEventListener("contextmenu", (e) => e.preventDefault());
      this.dom.backdrop.addEventListener("mousedown", (e) => {
        if (e.target === this.dom.backdrop) {
          this.closeScreen();
        }
      });
    }
    const closeBtns = document.querySelectorAll("[data-close-screen]");
    for (const btn of closeBtns) {
      btn.addEventListener("click", () => this.closeScreen());
    }
    if (this.dom.btnRespawn) {
      this.dom.btnRespawn.addEventListener("click", () => {
        if (this.audio) this.audio.playShrineChime();
        if (this.onRespawn) this.onRespawn();
      });
    }
    window.addEventListener("mousemove", (e) => {
      if (this.activeScreen && this.dom.cursorStack && !this.dom.cursorStack.classList.contains("hidden")) {
        this.dom.cursorStack.style.left = `${e.clientX}px`;
        this.dom.cursorStack.style.top = `${e.clientY}px`;
      }
    });
  }

  _buildInitialHotbar() {
    if (!this.dom.hotbar) return;
    this.dom.hotbar.innerHTML = "";
    for (let i = 0; i < 9; i++) {
      const slotBtn = document.createElement("button");
      slotBtn.type = "button";
      slotBtn.className = "hotbar-slot" + (i === 0 ? " selected" : "");
      slotBtn.dataset.slot = String(i);
      slotBtn.addEventListener("click", (e) => {
        e.stopPropagation();
        if (this.onSelectSlot) this.onSelectSlot(i);
      });
      this.dom.hotbar.appendChild(slotBtn);
    }
    this.renderHotbar(this.v1FallbackSlots, 0, "survival");
  }

  isModalOpen() {
    return this.activeScreen !== null || this.deathShown;
  }

  hasV2Inventory() {
    return typeof this.mbt.mc_inventory === "function";
  }

  fetchInventory() {
    if (!this.hasV2Inventory()) {
      return {
        slots: this.v1FallbackSlots,
        cursor: null,
        craftGrid: new Array(9).fill(null),
        selected: 0,
      };
    }
    const parsed = safeJsonParse(this.mbt.mc_inventory());
    if (parsed && Array.isArray(parsed.slots)) {
      this.lastInventory = parsed;
      return parsed;
    }
    return this.lastInventory || {
      slots: this.v1FallbackSlots,
      cursor: null,
      craftGrid: new Array(9).fill(null),
      selected: 0,
    };
  }

  getSelectedSlotItem(selectedIdx) {
    const inv = this.lastInventory || this.fetchInventory();
    const idx = Math.max(0, Math.min(8, selectedIdx | 0));
    return (inv && Array.isArray(inv.slots) ? inv.slots[idx] : null) || null;
  }

  /* ---- HUD Vitals, Lunar Phase, Mining Bar & Hotbar ---- */

  renderVitals({ health = 20, hunger = 20, oxygen = 10, eyeInWater = false, mode = "survival" }) {
    if (!this.dom.vitalsWrap) return;
    const isCreative = mode === 1 || String(mode).toLowerCase() === "creative";
    this.dom.vitalsWrap.classList.toggle("hidden", isCreative);
    if (isCreative) return;

    const hp = Math.max(0, Math.min(20, Math.round(health)));
    const hg = Math.max(0, Math.min(20, Math.round(hunger)));
    const ox = Math.max(0, Math.min(10, Math.round(oxygen)));
    const showO2 = Boolean(eyeInWater) || ox < 10;
    const key = `${hp}|${hg}|${ox}|${showO2 ? 1 : 0}`;
    if (key === this.lastVitalsKey) return;
    this.lastVitalsKey = key;

    if (this.dom.hearts) {
      let html = "";
      for (let i = 0; i < 10; i++) {
        const rem = hp - i * 2;
        html += heartSvg(rem >= 2 ? 2 : rem === 1 ? 1 : 0);
      }
      this.dom.hearts.innerHTML = html;
      this.dom.hearts.dataset.value = String(hp);
    }

    if (this.dom.hunger) {
      let html = "";
      for (let i = 0; i < 10; i++) {
        const rem = hg - i * 2;
        html += hungerSvg(rem >= 2 ? 2 : rem === 1 ? 1 : 0);
      }
      this.dom.hunger.innerHTML = html;
      this.dom.hunger.dataset.value = String(hg);
    }

    if (this.dom.oxygen) {
      this.dom.oxygen.classList.toggle("hidden", !showO2);
      if (showO2) {
        let html = "";
        for (let i = 0; i < 10; i++) {
          html += bubbleSvg(i < ox);
        }
        this.dom.oxygen.innerHTML = html;
        this.dom.oxygen.dataset.value = String(ox);
      }
    }
  }

  renderLunarPhase(phaseIdx, phaseName = null) {
    const p = ((phaseIdx | 0) % 8 + 8) % 8;
    const name = phaseName || LUNAR_PHASE_NAMES[p] || "Waxing Crescent";
    const key = `${p}|${name}`;
    if (key === this.lastLunarKey) return;
    this.lastLunarKey = key;
    if (this.dom.lunarIcon) this.dom.lunarIcon.innerHTML = lunarPhaseSvg(p);
    if (this.dom.lunarName) this.dom.lunarName.textContent = name;
  }

  updateMiningBar(mining, breakStage = 0) {
    if (!this.dom.miningBarWrap || !this.dom.miningBarFill) return;
    const active = Boolean((mining && mining.active) || breakStage > 0);
    this.dom.miningBarWrap.classList.toggle("hidden", !active);
    if (!active) return;
    let pct = 0;
    if (mining && mining.required_ms > 0) {
      pct = Math.max(0, Math.min(100, (mining.elapsed_ms / mining.required_ms) * 100));
    } else {
      pct = Math.max(0, Math.min(100, breakStage * 25));
    }
    this.dom.miningBarFill.style.width = `${pct.toFixed(1)}%`;
  }

  renderHotbar(slots, selectedIdx, mode = "survival") {
    if (!this.dom.hotbar) return;
    const sel = Math.max(0, Math.min(8, selectedIdx | 0));
    const isCreative = mode === 1 || String(mode).toLowerCase() === "creative";
    const hotbarSlice = Array.isArray(slots) ? slots.slice(0, 9) : this.v1FallbackSlots.slice(0, 9);

    const sig =
      `${sel}|${isCreative ? 1 : 0}|` +
      hotbarSlice.map((s) => (s ? `${s.id}:${s.count}:${s.durability}` : "-")).join(",");
    if (sig === this.lastHotbarKey) return;
    this.lastHotbarKey = sig;

    const nodes = this.dom.hotbar.querySelectorAll(".hotbar-slot");
    nodes.forEach((btn, idx) => {
      const item = hotbarSlice[idx] || null;
      btn.classList.toggle("selected", idx === sel);
      btn.innerHTML = "";
      const num = document.createElement("span");
      num.className = "slot-num";
      num.textContent = String(idx + 1);
      btn.appendChild(num);

      if (item) {
        btn.title = `[${idx + 1}] ${item.name || item.id}` + (item.isTool && item.maxDurability ? ` (${item.durability}/${item.maxDurability})` : "");
        this._populateSlotVisuals(btn, item, isCreative);
      } else {
        btn.title = `[${idx + 1}] Empty`;
      }
    });

    const activeItem = hotbarSlice[sel];
    if (this.dom.hotbarLabel) {
      if (activeItem) {
        const durTxt =
          activeItem.isTool && activeItem.maxDurability > 0
            ? ` · ${activeItem.durability}/${activeItem.maxDurability}`
            : !isCreative && activeItem.count > 1
            ? ` ×${activeItem.count}`
            : "";
        this.dom.hotbarLabel.textContent = `${activeItem.name || activeItem.id}${durTxt}`;
      } else {
        this.dom.hotbarLabel.textContent = "Hand";
      }
    }
  }

  _populateSlotVisuals(el, slot, hideCount = false) {
    if (!slot) return;
    const url = renderItemIconDataUrl(this.atlasPixels, slot);
    if (url) {
      const img = document.createElement("img");
      img.src = url;
      img.alt = slot.name || slot.id || "";
      el.appendChild(img);
    }
    if (!hideCount && typeof slot.count === "number" && slot.count > 1) {
      const cnt = document.createElement("span");
      cnt.className = "slot-count";
      cnt.textContent = String(slot.count);
      el.appendChild(cnt);
    }
    if (slot.isTool && slot.maxDurability > 0 && slot.durability < slot.maxDurability) {
      const ratio = Math.max(0, Math.min(1, slot.durability / slot.maxDurability));
      const track = document.createElement("span");
      track.className = "slot-dur-track";
      const fill = document.createElement("span");
      fill.className = "slot-dur-fill";
      fill.style.width = `${(ratio * 100).toFixed(0)}%`;
      fill.style.background = durabilityColor(ratio);
      track.appendChild(fill);
      el.appendChild(track);
    }
  }

  _renderCursorStack(cursor) {
    if (!this.dom.cursorStack) return;
    if (!cursor || !this.activeScreen) {
      this.dom.cursorStack.classList.add("hidden");
      return;
    }
    this.dom.cursorStack.classList.remove("hidden");
    if (this.dom.cursorImg) {
      this.dom.cursorImg.src = renderItemIconDataUrl(this.atlasPixels, cursor);
      this.dom.cursorImg.alt = cursor.name || cursor.id || "";
    }
    if (this.dom.cursorCount) {
      this.dom.cursorCount.textContent = cursor.count > 1 ? String(cursor.count) : "";
    }
  }

  /* ---- Interactive Screen Lifecycle ---- */

  openScreen(name, pos = null) {
    this.activeScreen = name;
    this.containerPos = pos;
    if (document.pointerLockElement && document.exitPointerLock) {
      try {
        document.exitPointerLock();
      } catch {}
    }
    if (this.dom.backdrop) this.dom.backdrop.classList.remove("hidden");
    this.dom.screenInventory?.classList.toggle("hidden", name !== "inventory");
    this.dom.screenCrafting?.classList.toggle("hidden", name !== "crafting");
    this.dom.screenFurnace?.classList.toggle("hidden", name !== "furnace");
    this.dom.screenChest?.classList.toggle("hidden", name !== "chest");
    if (this.audio) {
      if (name === "chest") this.audio.playChestOpen(pos);
      else this.audio.playUiClick();
    }
    this.refreshActiveScreen();
  }

  closeScreen(notify = true) {
    if (!this.activeScreen) return;
    this.activeScreen = null;
    this.containerPos = null;
    this.dom.backdrop?.classList.add("hidden");
    this.dom.screenInventory?.classList.add("hidden");
    this.dom.screenCrafting?.classList.add("hidden");
    this.dom.screenFurnace?.classList.add("hidden");
    this.dom.screenChest?.classList.add("hidden");
    this.dom.cursorStack?.classList.add("hidden");
    if (typeof this.mbt.mc_close_container === "function") {
      try {
        this.mbt.mc_close_container();
      } catch {}
    }
    if (notify && this.onCloseScreen) this.onCloseScreen();
  }

  _makeSlotButton(slot, onMouseDown) {
    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = "inv-slot";
    if (slot) {
      btn.title = `${slot.name || slot.id}` + (slot.count > 1 ? ` ×${slot.count}` : "");
      this._populateSlotVisuals(btn, slot, false);
    }
    btn.addEventListener("contextmenu", (e) => e.preventDefault());
    btn.addEventListener("mousedown", (e) => {
      e.preventDefault();
      e.stopPropagation();
      const button = e.button === 2 ? 1 : 0;
      onMouseDown(button, Boolean(e.shiftKey));
    });
    return btn;
  }

  _handleInvSlotClick(slotIdx, button, shift) {
    if (this.audio) this.audio.playUiClick();
    if (typeof this.mbt.mc_inv_click === "function") {
      this.mbt.mc_inv_click(slotIdx, button, shift);
    }
    this.refreshActiveScreen();
  }

  _handleCraftConfirm(gridSize) {
    if (typeof this.mbt.mc_craft_confirm !== "function") return;
    const ok = this.mbt.mc_craft_confirm(gridSize);
    if (ok > 0) {
      if (this.audio) this.audio.playCraft();
    } else {
      this.onToast("No free inventory slot for crafted item", 1800);
    }
    this.refreshActiveScreen();
  }

  _renderPlayerInvGrids(backpackEl, hotbarEl, slots, clickHandler) {
    if (backpackEl) {
      backpackEl.innerHTML = "";
      for (let i = 9; i < 36; i++) {
        backpackEl.appendChild(this._makeSlotButton(slots[i] || null, (b, sh) => clickHandler(i, b, sh)));
      }
    }
    if (hotbarEl) {
      hotbarEl.innerHTML = "";
      for (let i = 0; i < 9; i++) {
        hotbarEl.appendChild(this._makeSlotButton(slots[i] || null, (b, sh) => clickHandler(i, b, sh)));
      }
    }
  }

  refreshActiveScreen() {
    if (!this.activeScreen) return;
    const inv = this.fetchInventory();
    const slots = inv.slots || [];
    const craftGrid = inv.craftGrid || [];
    this._renderCursorStack(inv.cursor || null);

    if (this.activeScreen === "inventory") {
      // 2x2 Hand Crafting: flat [0, 1, 2, 3] -> mc_inv_click slots 36..39 (contract #194)
      if (this.dom.invCraftGrid) {
        this.dom.invCraftGrid.innerHTML = "";
        for (let i = 0; i < 4; i++) {
          this.dom.invCraftGrid.appendChild(
            this._makeSlotButton(craftGrid[i] || null, (b, sh) => this._handleInvSlotClick(36 + i, b, sh))
          );
        }
      }
      if (this.dom.invCraftOut) {
        this.dom.invCraftOut.innerHTML = "";
        const preview =
          typeof this.mbt.mc_craft_preview === "function" ? safeJsonParse(this.mbt.mc_craft_preview(2)) : null;
        const outBtn = this._makeSlotButton(preview, () => this._handleCraftConfirm(2));
        if (preview) outBtn.classList.add("craft-ready");
        this.dom.invCraftOut.appendChild(outBtn);
      }
      this._renderPlayerInvGrids(this.dom.invBackpack, this.dom.invHotbar, slots, (idx, b, sh) =>
        this._handleInvSlotClick(idx, b, sh)
      );
      return;
    }

    if (this.activeScreen === "crafting") {
      // 3x3 Moonstone Crafting Table: slots 36..44
      if (this.dom.tableCraftGrid) {
        this.dom.tableCraftGrid.innerHTML = "";
        for (let i = 0; i < 9; i++) {
          this.dom.tableCraftGrid.appendChild(
            this._makeSlotButton(craftGrid[i] || null, (b, sh) => this._handleInvSlotClick(36 + i, b, sh))
          );
        }
      }
      if (this.dom.tableCraftOut) {
        this.dom.tableCraftOut.innerHTML = "";
        const preview =
          typeof this.mbt.mc_craft_preview === "function" ? safeJsonParse(this.mbt.mc_craft_preview(3)) : null;
        const outBtn = this._makeSlotButton(preview, () => this._handleCraftConfirm(3));
        if (preview) outBtn.classList.add("craft-ready");
        this.dom.tableCraftOut.appendChild(outBtn);
      }
      this._renderPlayerInvGrids(this.dom.tableBackpack, this.dom.tableHotbar, slots, (idx, b, sh) =>
        this._handleInvSlotClick(idx, b, sh)
      );
      return;
    }

    if (this.activeScreen === "furnace" && this.containerPos) {
      const { x, y, z } = this.containerPos;
      const fState =
        typeof this.mbt.mc_furnace_state === "function"
          ? safeJsonParse(this.mbt.mc_furnace_state(x, y, z))
          : null;
      const st = fState || {
        input: null,
        fuel: null,
        output: null,
        burn_left_ms: 0,
        burn_total_ms: 15000,
        progress_ms: 0,
        smelt_total_ms: 10000,
        state: "Idle",
      };
      const onFurnaceClick = (slotIdx, b, sh) => {
        if (this.audio) this.audio.playUiClick();
        if (typeof this.mbt.mc_furnace_click === "function") {
          this.mbt.mc_furnace_click(slotIdx, b, sh);
        }
        this.refreshActiveScreen();
      };
      if (this.dom.furnaceInput) {
        this.dom.furnaceInput.innerHTML = "";
        this.dom.furnaceInput.appendChild(this._makeSlotButton(st.input || null, (b, sh) => onFurnaceClick(0, b, sh)));
      }
      if (this.dom.furnaceFuel) {
        this.dom.furnaceFuel.innerHTML = "";
        this.dom.furnaceFuel.appendChild(this._makeSlotButton(st.fuel || null, (b, sh) => onFurnaceClick(1, b, sh)));
      }
      if (this.dom.furnaceOutput) {
        this.dom.furnaceOutput.innerHTML = "";
        this.dom.furnaceOutput.appendChild(this._makeSlotButton(st.output || null, (b, sh) => onFurnaceClick(2, b, sh)));
      }
      const isBurning = String(st.state || "").toLowerCase() === "burning" || st.burn_left_ms > 0;
      if (this.dom.furnaceStatus) {
        this.dom.furnaceStatus.textContent = isBurning ? "Burning" : "Idle";
        this.dom.furnaceStatus.classList.toggle("burning", isBurning);
      }
      const burnDenom = Math.max(1, st.burn_total_ms || 15000);
      const burnPct = Math.max(0, Math.min(100, (st.burn_left_ms / burnDenom) * 100));
      if (this.dom.furnaceFlameFill) this.dom.furnaceFlameFill.style.height = `${burnPct.toFixed(1)}%`;
      if (this.dom.furnaceBurnLabel) this.dom.furnaceBurnLabel.textContent = `${(st.burn_left_ms / 1000).toFixed(1)}s`;

      const smeltDenom = Math.max(1, st.smelt_total_ms || 10000);
      const smeltPct = Math.max(0, Math.min(100, (st.progress_ms / smeltDenom) * 100));
      if (this.dom.furnaceProgressFill) this.dom.furnaceProgressFill.style.width = `${smeltPct.toFixed(1)}%`;
      if (this.dom.furnaceProgressLabel) this.dom.furnaceProgressLabel.textContent = `${Math.round(smeltPct)}%`;

      this._renderPlayerInvGrids(this.dom.furnaceBackpack, this.dom.furnaceHotbar, slots, (invIdx, b, sh) =>
        onFurnaceClick(3 + invIdx, b, sh)
      );
      return;
    }

    if (this.activeScreen === "chest" && this.containerPos) {
      const { x, y, z } = this.containerPos;
      if (this.dom.chestPosLabel) this.dom.chestPosLabel.textContent = `Position (${x}, ${y}, ${z})`;
      const chest =
        typeof this.mbt.mc_chest_open === "function"
          ? safeJsonParse(this.mbt.mc_chest_open(x, y, z))
          : { slots: new Array(27).fill(null) };
      const cSlots = (chest && Array.isArray(chest.slots) ? chest.slots : new Array(27).fill(null));
      const onChestClick = (slotIdx, b, sh) => {
        if (this.audio) this.audio.playUiClick();
        if (typeof this.mbt.mc_chest_click === "function") {
          this.mbt.mc_chest_click(slotIdx, b, sh);
        }
        this.refreshActiveScreen();
      };
      if (this.dom.chestStorage) {
        this.dom.chestStorage.innerHTML = "";
        for (let i = 0; i < 27; i++) {
          this.dom.chestStorage.appendChild(
            this._makeSlotButton(cSlots[i] || null, (b, sh) => onChestClick(i, b, sh))
          );
        }
      }
      this._renderPlayerInvGrids(this.dom.chestBackpack, this.dom.chestHotbar, slots, (invIdx, b, sh) =>
        onChestClick(27 + invIdx, b, sh)
      );
    }
  }

  updateDeathScreen(dead, cause = "") {
    const shouldShow = Boolean(dead);
    if (shouldShow === this.deathShown) return;
    this.deathShown = shouldShow;
    if (shouldShow) {
      this.closeScreen(false);
      if (document.pointerLockElement && document.exitPointerLock) {
        try {
          document.exitPointerLock();
        } catch {}
      }
      if (this.dom.deathCause) {
        this.dom.deathCause.textContent = cause || "You perished beneath the moonlit sky.";
      }
      this.dom.screenDeath?.classList.remove("hidden");
    } else {
      this.dom.screenDeath?.classList.add("hidden");
    }
  }
}

export { renderTileIconDataUrl };
