///|
/// Accessible Jenevelle `kit` Widgets, Keyed VDOM, Scoped TEA Runtime & `ReplayLog`
/// for SelûneCraft (`SCJ-011`..`SCJ-019`).
///
/// Design invariants:
/// - Pure, deeply immutable `MenuModel` so `@jweb.ReplayLog` and `@jweb.TestHarness`
///   time-travel reconstruction never aliases mutable widget state.
/// - Every player-controlled string renders exclusively via `@jweb.vtext` and
///   validated `@jweb.vel` attributes (zero `innerHTML`, zero inline `style=`,
///   zero `on*` handlers).
/// - Zero target-specific FFI: compiles identically across `native`, `js`, and `wasm-gc`
///   with 0-byte `.mbti` parity.

///|
pub const DEFAULT_FALLBACK_FOCUS_ID : String = "sc-focus-fallback"

///|
pub const DEFAULT_TOAST_MAX_VISIBLE : Int32 = 4

///|
pub const DEFAULT_TOAST_DURATION_MS : Int32 = 4000

///|
pub const INVENTORY_SLOT_FALLBACK_ID : String = "sc-inv-slot-0"

///|
/// Identifies a top-layer accessible modal dialog managed by `MenuModel` (`SCJ-011`).
#derive(Eq, Debug)
pub(all) enum ModalKind {
  Pause
  Settings
  WorldSlots
  RecipeJournal
  ConfirmDiscard
  ConfirmDeleteWorld(String)
}

///|
pub fn ModalKind::dialog_id(self : ModalKind) -> String {
  match self {
    Pause => "sc-dialog-pause"
    Settings => "sc-dialog-settings"
    WorldSlots => "sc-dialog-worlds"
    RecipeJournal => "sc-dialog-recipes"
    ConfirmDiscard => "sc-dialog-confirm-discard"
    ConfirmDeleteWorld(wid) => "sc-dialog-confirm-delete-" + wid
  }
}

///|
pub fn ModalKind::title_id(self : ModalKind) -> String {
  self.dialog_id() + "-title"
}

///|
pub fn ModalKind::desc_id(self : ModalKind) -> String {
  self.dialog_id() + "-desc"
}

///|
pub fn ModalKind::close_btn_id(self : ModalKind) -> String {
  self.dialog_id() + "-close"
}

///|
pub fn ModalKind::title_text(self : ModalKind) -> String {
  match self {
    Pause => "Game Paused"
    Settings => "Settings & Audio"
    WorldSlots => "Saved Worlds"
    RecipeJournal => "Recipe Journal"
    ConfirmDiscard => "Unsaved World Edits"
    ConfirmDeleteWorld(_) => "Delete Saved World"
  }
}

///|
pub fn ModalKind::kind_slug(self : ModalKind) -> String {
  match self {
    Pause => "pause"
    Settings => "settings"
    WorldSlots => "worlds"
    RecipeJournal => "recipes"
    ConfirmDiscard => "confirm-discard"
    ConfirmDeleteWorld(_) => "confirm-delete"
  }
}

///|
/// Stacked modal entry combining `@kit.DialogState` and `@kit.FocusTrapState` (`SCJ-011`, `SCJ-012`).
#derive(Eq, Debug)
pub(all) struct DialogStackEntry {
  kind : ModalKind
  dialog : @kit.DialogState
  focus_trap : @kit.FocusTrapState
  dismissible : Bool
}

///|
/// Actions exposed by the per-slot keyboard-operated `@kit.MenuState` (`SCJ-014`).
#derive(Eq, Debug)
pub(all) enum WorldSlotAction {
  LoadWorld
  ExportWorld
  RenameWorld
  DeleteWorld
}

///|
pub fn WorldSlotAction::slug(self : WorldSlotAction) -> String {
  match self {
    LoadWorld => "load"
    ExportWorld => "export"
    RenameWorld => "rename"
    DeleteWorld => "delete"
  }
}

///|
/// World slot view row passed from `browser_host.mbt` / IndexedDB store (`SCJ-014`, `SCJ-017`).
#derive(Eq, Debug)
pub(all) struct WorldSlotRow {
  id : String
  name : String
  seed : String
  mode : String
  difficulty : String
  rev : Int32
  voxel_edits : Int32
  inv_items : Int32
  is_active : Bool
  has_unsaved_edits : Bool
  can_load : Bool
  can_export : Bool
  can_rename : Bool
  can_delete : Bool
}

///|
pub fn WorldSlotRow::new(
  id : String,
  name : String,
  seed~ : String = "42",
  mode~ : String = "Survival",
  difficulty~ : String = "Moonmeadow",
  rev~ : Int32 = 1,
  voxel_edits~ : Int32 = 0,
  inv_items~ : Int32 = 0,
  is_active~ : Bool = false,
  has_unsaved_edits~ : Bool = false,
  can_load~ : Bool = true,
  can_export~ : Bool = true,
  can_rename~ : Bool = true,
  can_delete~ : Bool = true,
) -> WorldSlotRow {
  {
    id,
    name,
    seed,
    mode,
    difficulty,
    rev,
    voxel_edits,
    inv_items,
    is_active,
    has_unsaved_edits,
    can_load,
    can_export,
    can_rename,
    can_delete,
  }
}

///|
pub fn world_menu_trigger_id(world_id : String) -> String {
  "sc-world-menu-trigger-" + world_id
}

///|
pub fn world_menu_id(world_id : String) -> String {
  "sc-world-menu-" + world_id
}

///|
pub fn world_menu_item_id(world_id : String, action : WorldSlotAction) -> String {
  "sc-world-action-" + action.slug() + "-" + world_id
}

///|
/// Active per-slot `@kit.MenuState` with trigger identity for focus restoration (`SCJ-014`).
#derive(Eq, Debug)
pub(all) struct WorldActionMenuState {
  world_id : String
  trigger_id : String
  menu : @kit.MenuState
}

///|
/// Storage persistence state displayed inside World Slots (`SCJ-009`).
#derive(Eq, Debug)
pub(all) enum PersistenceStatus {
  PersistenceUnknown
  PersistenceGranted
  PersistenceDenied
  PersistenceUnavailable(String)
}

///|
/// Quota and persistence view model for World Slots (`SCJ-009`, `SCJ-017`).
#derive(Eq, Debug)
pub(all) struct StorageQuotaView {
  usage_bytes : Int64
  quota_bytes : Int64
  available_bytes : Int64
  estimate_available : Bool
  persistence : PersistenceStatus
  warning_message : String?
  failed_save_world_id : String?
}

///|
pub fn StorageQuotaView::unknown() -> StorageQuotaView {
  {
    usage_bytes: 0L,
    quota_bytes: 0L,
    available_bytes: 0L,
    estimate_available: false,
    persistence: PersistenceUnknown,
    warning_message: None,
    failed_save_world_id: None,
  }
}

///|
pub fn StorageQuotaView::from_estimate(
  usage_bytes : Int64,
  quota_bytes : Int64,
  persistence~ : PersistenceStatus = PersistenceUnknown,
  warning_message~ : String? = None,
  failed_save_world_id~ : String? = None,
) -> StorageQuotaView {
  let avail = if quota_bytes > usage_bytes {
    quota_bytes - usage_bytes
  } else {
    0L
  }
  {
    usage_bytes,
    quota_bytes,
    available_bytes: avail,
    estimate_available: true,
    persistence,
    warning_message,
    failed_save_world_id,
  }
}

///|
/// Recipe Journal section tabs (`SCJ-013`).
#derive(Eq, Debug)
pub(all) enum RecipeTabSection {
  InventorySection
  CraftingTableSection
  FurnaceSection
  SurvivalGuideSection
}

///|
pub fn RecipeTabSection::index(self : RecipeTabSection) -> Int32 {
  match self {
    InventorySection => 0
    CraftingTableSection => 1
    FurnaceSection => 2
    SurvivalGuideSection => 3
  }
}

///|
pub fn RecipeTabSection::from_index(idx : Int32) -> RecipeTabSection {
  match idx {
    0 => InventorySection
    1 => CraftingTableSection
    2 => FurnaceSection
    _ => SurvivalGuideSection
  }
}

///|
pub fn RecipeTabSection::tab_id(self : RecipeTabSection) -> String {
  match self {
    InventorySection => "sc-recipe-tab-inventory"
    CraftingTableSection => "sc-recipe-tab-table"
    FurnaceSection => "sc-recipe-tab-furnace"
    SurvivalGuideSection => "sc-recipe-tab-survival"
  }
}

///|
pub fn RecipeTabSection::panel_id(self : RecipeTabSection) -> String {
  match self {
    InventorySection => "sc-recipe-panel-inventory"
    CraftingTableSection => "sc-recipe-panel-table"
    FurnaceSection => "sc-recipe-panel-furnace"
    SurvivalGuideSection => "sc-recipe-panel-survival"
  }
}

///|
pub fn RecipeTabSection::label(self : RecipeTabSection) -> String {
  match self {
    InventorySection => "Inventory (2x2)"
    CraftingTableSection => "Crafting Table (3x3)"
    FurnaceSection => "Furnace Smelting"
    SurvivalGuideSection => "Survival & Expeditions"
  }
}

///|
/// Maps the active `@ui_vm.ActiveScreen` to the matching default Recipe Journal tab.
pub fn recipe_section_for_screen(
  screen : @ui_vm.ActiveScreen,
) -> RecipeTabSection {
  match screen {
    Inventory => InventorySection
    Crafting => CraftingTableSection
    Furnace => FurnaceSection
    Chest | None => SurvivalGuideSection
  }
}

///|
/// Immutable crafting/guide recipe row for keyed VDOM rendering (`SCJ-013`).
#derive(Eq, Debug)
pub(all) struct RecipeEntryView {
  id : String
  output_name : String
  output_count : Int32
  needs_table : Bool
  craftable : Bool
  shapeless : Bool
  width : Int32
  height : Int32
  pattern_labels : Array[String]
  missing_labels : Array[String]
  category_note : String
}

///|
/// Immutable furnace recipe guide row (`SCJ-013`).
#derive(Eq, Debug)
pub(all) struct FurnaceGuideRow {
  input_name : String
  output_name : String
  note : String
  active : Bool
}

///|
/// Immutable furnace smelting inspection view (`SCJ-013`).
#derive(Eq, Debug)
pub(all) struct FurnaceGuideView {
  primed : Bool
  active_title : String
  next_input_name : String
  expected_output_name : String
  hint : String
  entries : Array[FurnaceGuideRow]
}

///|
/// Full read-only snapshot of all four Recipe Journal tabs (`SCJ-013`).
#derive(Eq, Debug)
pub(all) struct RecipeJournalSnapshot {
  inventory_recipes : Array[RecipeEntryView]
  table_recipes : Array[RecipeEntryView]
  furnace_guide : FurnaceGuideView
  survival_entries : Array[RecipeEntryView]
}

///|
fn recipe_entry_from_inspection(
  ins : @survival.RecipeInspection,
  category_note : String,
) -> RecipeEntryView {
  let pattern_labels : Array[String] = []
  for cell in ins.pattern {
    match cell {
      Some(it) => pattern_labels.push(it.display_name())
      None => pattern_labels.push("")
    }
  }
  let missing_labels : Array[String] = []
  for m in ins.missing {
    if m.missing > 0 {
      missing_labels.push(m.missing.to_string() + " " + m.item.display_name())
    }
  }
  {
    id: ins.id,
    output_name: ins.output.display_name(),
    output_count: ins.output_count,
    needs_table: ins.needs_table,
    craftable: ins.craftable,
    shapeless: ins.shapeless,
    width: ins.width,
    height: ins.height,
    pattern_labels,
    missing_labels,
    category_note,
  }
}

///|
fn furnace_guide_from_inspection(
  info : @survival.FurnaceInspection,
) -> FurnaceGuideView {
  let entries : Array[FurnaceGuideRow] = []
  for r in info.recipes {
    entries.push({
      input_name: r.input_name,
      output_name: r.output_name,
      note: r.note,
      active: r.active,
    })
  }
  {
    primed: info.primed,
    active_title: info.active_title,
    next_input_name: info.next_input_name,
    expected_output_name: info.expected_output_name,
    hint: info.hint,
    entries,
  }
}

///|
/// Builds a complete read-only Recipe Journal snapshot directly from Survival Depth
/// `@survival.Inventory` and `@survival.Furnace` without mutating either (`SCJ-013`).
pub fn build_recipe_snapshot(
  inv : @survival.Inventory,
  furnace : @survival.Furnace,
) -> RecipeJournalSnapshot {
  let inventory_recipes : Array[RecipeEntryView] = []
  for r in @survival.recipes_for_station("inventory") {
    match @survival.inspect_crafting_recipe(r.id, inv) {
      Some(ins) =>
        inventory_recipes.push(recipe_entry_from_inspection(ins, "2x2 Hand"))
      None => ()
    }
  }
  let table_recipes : Array[RecipeEntryView] = []
  for r in @survival.recipes_for_station("crafting") {
    match @survival.inspect_crafting_recipe(r.id, inv) {
      Some(ins) =>
        table_recipes.push(
          recipe_entry_from_inspection(
            ins,
            if ins.needs_table { "3x3 Table" } else { "2x2 or 3x3" },
          ),
        )
      None => ()
    }
  }
  let furnace_guide = furnace_guide_from_inspection(
    @survival.inspect_furnace_recipes(furnace),
  )
  let survival_entries : Array[RecipeEntryView] = []
  let featured_ids : Array[(String, String)] = [
    ("wood_pickaxe", "Tool Tier 1 · Wood"),
    ("stone_pickaxe", "Tool Tier 2 · Stone"),
    ("iron_pickaxe", "Tool Tier 2+ · Iron Recovery"),
    ("moonsteel_pickaxe", "Tool Tier 3 · Moonsteel"),
    ("silverfire_pickaxe", "Tool Tier 4 · Silverfire"),
    ("torch", "Shelter & Light"),
    ("door", "Shelter Enclosure"),
    ("lantern", "Permanent Light Fixture"),
    ("chest", "Expedition Supply Cache"),
  ]
  for pair in featured_ids {
    let (rid, note) = pair
    match @survival.inspect_crafting_recipe(rid, inv) {
      Some(ins) =>
        survival_entries.push(recipe_entry_from_inspection(ins, note))
      None => ()
    }
  }
  // Crop & expedition supply readiness entries from live read-only inventory counts
  let starroot_count = inv.total_count(@survival.Starroot)
  let cutting_count = inv.total_count(@survival.StarrootCutting)
  let baked_count = inv.total_count(@survival.BakedStarroot)
  let berry_count = inv.total_count(@survival.Moonberry)
  let mutton_count = inv.total_count(@survival.GlowMutton)
  survival_entries.push({
    id: "guide_crops_starroot",
    output_name: "Starroot Crops & Rations",
    output_count: 1,
    needs_table: false,
    craftable: starroot_count > 0 ||
    cutting_count > 0 ||
    baked_count > 0 ||
    berry_count > 0 ||
    mutton_count > 0,
    shapeless: true,
    width: 3,
    height: 1,
    pattern_labels: [
      "Starroot: " + starroot_count.to_string(),
      "Cuttings: " + cutting_count.to_string(),
      "Cooked/Berries: " + (baked_count + berry_count + mutton_count).to_string(),
    ],
    missing_labels: if starroot_count +
      cutting_count +
      baked_count +
      berry_count +
      mutton_count ==
      0 {
      ["Gather Moonberries or replant Starroot Cuttings"]
    } else {
      []
    },
    category_note: "Crops & Sustenance",
  })
  survival_entries.push({
    id: "guide_expedition_shrine",
    output_name: "Shrine & Outpost Expeditions",
    output_count: 1,
    needs_table: false,
    craftable: inv.total_count(@survival.Torch) > 0 &&
    inv.total_count(@survival.Door) > 0,
    shapeless: true,
    width: 2,
    height: 1,
    pattern_labels: [
      "Torches: " + inv.total_count(@survival.Torch).to_string(),
      "Doors: " + inv.total_count(@survival.Door).to_string(),
    ],
    missing_labels: if inv.total_count(@survival.Torch) == 0 ||
      inv.total_count(@survival.Door) == 0 {
      ["Shelter requires walls, roof, closed door, and light"]
    } else {
      []
    },
    category_note: "Expeditions & Beacons",
  })
  { inventory_recipes, table_recipes, furnace_guide, survival_entries }
}

///|
/// Severity level for the `@kit.ToastQueue`-backed notification stack (`SCJ-015`).
#derive(Eq, Debug)
pub(all) enum ToastLevel {
  ToastInfo
  ToastSuccess
  ToastWarning
  ToastError
}

///|
pub fn ToastLevel::to_kit_severity(self : ToastLevel) -> @kit.ToastSeverity {
  match self {
    ToastInfo => @kit.Info
    ToastSuccess => @kit.Success
    ToastWarning => @kit.Warning
    ToastError => @kit.Error
  }
}

///|
pub fn ToastLevel::is_assertive(self : ToastLevel) -> Bool {
  match self {
    ToastWarning | ToastError => true
    ToastInfo | ToastSuccess => false
  }
}

///|
pub fn ToastLevel::css_modifier(self : ToastLevel) -> String {
  match self {
    ToastInfo => "sc-toast--info"
    ToastSuccess => "sc-toast--success"
    ToastWarning => "sc-toast--warning"
    ToastError => "sc-toast--error"
  }
}

///|
/// Pure immutable snapshot of an active toast item (`SCJ-015`, `SCJ-019`).
#derive(Eq, Debug)
pub(all) struct ToastNotice {
  id : String
  message : String
  level : ToastLevel
  duration_ms : Int32
  remaining_ms : Int32
  paused : Bool
  dedupe_key : String?
}

///|
pub fn ToastNotice::to_kit_item(self : ToastNotice) -> @kit.ToastItem {
  {
    id: self.id,
    message: self.message,
    severity: self.level.to_kit_severity(),
    duration_ms: self.duration_ms,
    remaining_ms: self.remaining_ms,
    paused: self.paused,
  }
}

///|
/// Emits WAI-ARIA live-region attributes via `@kit.toast_attrs`:
/// - `ToastInfo` / `ToastSuccess` -> `role="status"`, `aria-live="polite"`, `aria-atomic="true"`
/// - `ToastWarning` / `ToastError` -> `role="alert"`, `aria-live="assertive"`, `aria-atomic="true"`
pub fn ToastNotice::attrs(self : ToastNotice) -> Array[(String, String)] {
  @kit.toast_attrs(self.to_kit_item())
}

///|
/// Focus transition command emitted for Wave-2 `browser_host.mbt` and Jenevelle `Runtime` (`SCJ-012`, `SCJ-014`).
#derive(Eq, Debug)
pub(all) enum FocusCommand {
  NoFocus
  FocusElement(String)
  RestoreFocus(preferred~ : String?, fallback~ : String)
}

///|
pub fn FocusCommand::target_id(self : FocusCommand) -> String? {
  match self {
    NoFocus => None
    FocusElement(id) => Some(id)
    RestoreFocus(preferred~, fallback~) =>
      match preferred {
        Some(p) => Some(p)
        None => Some(fallback)
      }
  }
}

///|
/// Typed outcome of an async world-store operation (`SCJ-010`, `SCJ-018`, `SCJ-019`).
#derive(Eq, Debug)
pub(all) enum AsyncStorageOutcome {
  SaveSucceeded(rev~ : Int32)
  SaveConflict(expected_rev~ : Int32, actual_rev~ : Int32)
  SaveQuotaExceeded(detail~ : String)
  SaveFailed(detail~ : String)
  LoadSucceeded(rev~ : Int32)
  LoadFailed(detail~ : String)
  ExportSucceeded(filename~ : String)
  ExportFailed(detail~ : String)
  RenameSucceeded(new_name~ : String)
  RenameFailed(detail~ : String)
  DeleteSucceeded
  DeleteFailed(detail~ : String)
  PersistenceResult(PersistenceStatus)
}

///|
/// Visible save-conflict banner state allowing reload or export of in-memory edits (`SCJ-004`, `SCJ-019`).
#derive(Eq, Debug)
pub(all) struct SaveConflictNotice {
  world_id : String
  expected_rev : Int32
  actual_rev : Int32
  message : String
}

///|
/// Identifies a live control inside the Settings modal (`SCJ-011`, `SCJ-016`).
#derive(Eq, Debug)
pub(all) enum SettingControlKind {
  Sensitivity
  Fov
  RenderDistance
  InvertY
  VolMaster
  VolMusic
  VolAmbience
  VolSfx
}

///|
fn setting_kind_from_control_id(id : String) -> SettingControlKind? {
  match id {
    "sc-settings-sensitivity" => Some(Sensitivity)
    "sc-settings-fov" => Some(Fov)
    "sc-settings-render-dist" => Some(RenderDistance)
    "sc-settings-invert-y" => Some(InvertY)
    "sc-settings-vol-master" => Some(VolMaster)
    "sc-settings-vol-music" => Some(VolMusic)
    "sc-settings-vol-ambience" => Some(VolAmbience)
    "sc-settings-vol-sfx" => Some(VolSfx)
    _ => None
  }
}

///|
fn step_int_setting(
  cur : Int32,
  step : Int32,
  min_v : Int32,
  max_v : Int32,
  dir : Int32,
) -> Int32 {
  let d = if dir < 0 { -step } else { step }
  let next = cur + d
  if next > max_v {
    min_v
  } else if next < min_v {
    max_v
  } else {
    next
  }
}

///|
/// Mutates one setting in `cfg` by `step_dir` (`+1` or `-1`) through the clamped
/// `@host_kernel.HostSettings` model (`SCJ-011`, `SCJ-016`).
pub fn adjust_host_setting(
  cfg : @host_kernel.HostSettings,
  kind : SettingControlKind,
  step_dir : Int32,
) -> @host_kernel.HostSettings {
  match kind {
    Sensitivity => {
      let cur_tenths = (cfg.sensitivity * 10.0 + 0.5).to_int()
      let next_tenths = step_int_setting(cur_tenths, 1, 4, 25, step_dir)
      @host_kernel.HostSettings::new(
        sensitivity=next_tenths.to_double() / 10.0,
        invert_y=cfg.invert_y,
        fov=cfg.fov,
        render_distance=cfg.render_distance,
        vol_master=cfg.vol_master,
        vol_music=cfg.vol_music,
        vol_ambience=cfg.vol_ambience,
        vol_sfx=cfg.vol_sfx,
      )
    }
    Fov =>
      @host_kernel.HostSettings::new(
        sensitivity=cfg.sensitivity,
        invert_y=cfg.invert_y,
        fov=step_int_setting(
          cfg.fov,
          4,
          @host_kernel.MIN_FOV,
          @host_kernel.MAX_FOV,
          step_dir,
        ),
        render_distance=cfg.render_distance,
        vol_master=cfg.vol_master,
        vol_music=cfg.vol_music,
        vol_ambience=cfg.vol_ambience,
        vol_sfx=cfg.vol_sfx,
      )
    RenderDistance =>
      @host_kernel.HostSettings::new(
        sensitivity=cfg.sensitivity,
        invert_y=cfg.invert_y,
        fov=cfg.fov,
        render_distance=step_int_setting(
          cfg.render_distance,
          8,
          @host_kernel.MIN_RENDER_DISTANCE,
          @host_kernel.MAX_RENDER_DISTANCE,
          step_dir,
        ),
        vol_master=cfg.vol_master,
        vol_music=cfg.vol_music,
        vol_ambience=cfg.vol_ambience,
        vol_sfx=cfg.vol_sfx,
      )
    InvertY =>
      @host_kernel.HostSettings::new(
        sensitivity=cfg.sensitivity,
        invert_y=!cfg.invert_y,
        fov=cfg.fov,
        render_distance=cfg.render_distance,
        vol_master=cfg.vol_master,
        vol_music=cfg.vol_music,
        vol_ambience=cfg.vol_ambience,
        vol_sfx=cfg.vol_sfx,
      )
    VolMaster =>
      @host_kernel.HostSettings::new(
        sensitivity=cfg.sensitivity,
        invert_y=cfg.invert_y,
        fov=cfg.fov,
        render_distance=cfg.render_distance,
        vol_master=step_int_setting(
          cfg.vol_master,
          10,
          @host_kernel.MIN_VOLUME,
          @host_kernel.MAX_VOLUME,
          step_dir,
        ),
        vol_music=cfg.vol_music,
        vol_ambience=cfg.vol_ambience,
        vol_sfx=cfg.vol_sfx,
      )
    VolMusic =>
      @host_kernel.HostSettings::new(
        sensitivity=cfg.sensitivity,
        invert_y=cfg.invert_y,
        fov=cfg.fov,
        render_distance=cfg.render_distance,
        vol_master=cfg.vol_master,
        vol_music=step_int_setting(
          cfg.vol_music,
          5,
          @host_kernel.MIN_VOLUME,
          @host_kernel.MAX_VOLUME,
          step_dir,
        ),
        vol_ambience=cfg.vol_ambience,
        vol_sfx=cfg.vol_sfx,
      )
    VolAmbience =>
      @host_kernel.HostSettings::new(
        sensitivity=cfg.sensitivity,
        invert_y=cfg.invert_y,
        fov=cfg.fov,
        render_distance=cfg.render_distance,
        vol_master=cfg.vol_master,
        vol_music=cfg.vol_music,
        vol_ambience=step_int_setting(
          cfg.vol_ambience,
          5,
          @host_kernel.MIN_VOLUME,
          @host_kernel.MAX_VOLUME,
          step_dir,
        ),
        vol_sfx=cfg.vol_sfx,
      )
    VolSfx =>
      @host_kernel.HostSettings::new(
        sensitivity=cfg.sensitivity,
        invert_y=cfg.invert_y,
        fov=cfg.fov,
        render_distance=cfg.render_distance,
        vol_master=cfg.vol_master,
        vol_music=cfg.vol_music,
        vol_ambience=cfg.vol_ambience,
        vol_sfx=step_int_setting(
          cfg.vol_sfx,
          5,
          @host_kernel.MIN_VOLUME,
          @host_kernel.MAX_VOLUME,
          step_dir,
        ),
      )
  }
}

///|
fn format_sensitivity_text(v : Double) -> String {
  let tenths = (v * 10.0 + 0.5).to_int()
  (tenths / 10).to_string() + "." + (tenths % 10).to_string() + "×"
}

///|
/// Typed side-effect commands emitted by `update_menu_pure` for `browser_host.mbt` (`SCJ-011`..`SCJ-019`).
#derive(Eq, Debug)
pub(all) enum MenuEffect {
  ClearHeldGameplayInput
  SetBackgroundInert(Bool)
  ApplyFocus(FocusCommand)
  RequestSaveWorld(world_id~ : String, request_id~ : Int32)
  RequestLoadWorld(world_id~ : String, request_id~ : Int32)
  RequestExportWorld(world_id~ : String, in_memory~ : Bool, request_id~ : Int32)
  RequestRenameWorld(world_id~ : String, new_name~ : String, request_id~ : Int32)
  RequestDeleteWorld(world_id~ : String, request_id~ : Int32)
  RequestStoragePersistence
  RequestRefreshWorldSlots
  RequestQuitToTitle(discard_unsaved~ : Bool)
  ApplyHostSettings(@host_kernel.HostSettings)
  ResumeGameplay
  CloseInventoryOverlay
  ActivateInventorySlot(shift~ : Bool)
  AnnounceToast(id~ : String, message~ : String, level~ : ToastLevel, assertive~ : Bool)
}

///|
/// Active scope identified by `route_menu_key` (`SCJ-016`).
#derive(Eq, Debug)
pub(all) enum KeyRouteScope {
  GameplayScope
  ModalDialogScope(ModalKind)
  WorldMenuScope(String)
  RecipeTabsScope
  SettingsInputScope(String)
  InventorySlotScope
}

///|
/// Result of pure scoped keyboard routing (`SCJ-016`).
#derive(Eq, Debug)
pub(all) enum KeyRouteDecision {
  PassToGameplay
  ConsumeInScope(scope~ : KeyRouteScope, msg~ : MenuMsg?, prevent_default~ : Bool)
}

///|
/// Typed TEA messages for the SelûneCraft menu subsystem (`SCJ-018`, `SCJ-019`).
#derive(Eq, Debug)
pub(all) enum MenuMsg {
  OpenModal(kind~ : ModalKind, opener_ref~ : String?, fallback_ref~ : String?)
  CloseTopModal
  CloseAllModals
  ModalKeyDown(@jweb.KeyPayload, active_element_id~ : String?)
  SetActiveFocus(String?)
  OpenWorldMenu(world_id~ : String, trigger_id~ : String)
  CloseWorldMenu
  WorldMenuKeyDown(@jweb.KeyPayload, now_ms~ : Double)
  ActivateWorldMenuItem(world_id~ : String, action~ : WorldSlotAction)
  ExportQuotaBackupClicked(world_id~ : String)
  SelectRecipeTab(Int32)
  RecipeTabsKeyDown(@jweb.KeyPayload)
  SelectRecipeEntry(String)
  SyncWorldSlots(slots~ : Array[WorldSlotRow], active_world_id~ : String)
  WorldRowDeleted(world_id~ : String)
  BeginRenameWorld(world_id~ : String, draft_name~ : String)
  UpdateRenameDraft(String)
  SubmitRenameWorld
  CancelRenameWorld
  SetStorageQuota(StorageQuotaView)
  RequestPersistenceClicked
  EnqueueToast(message~ : String, level~ : ToastLevel, duration_ms~ : Int32, dedupe_key~ : String?)
  DismissToast(String)
  PauseToast(String)
  ResumeToast(String)
  TickToasts(Int32)
  SyncRecipeSnapshot(RecipeJournalSnapshot)
  SettingsFocusChanged(input_id~ : String?)
  AdjustSetting(kind~ : SettingControlKind, step_dir~ : Int32)
  SyncSettings(@host_kernel.HostSettings)
  InventoryOverlayStateChanged(open~ : Bool, focused_slot_id~ : String?)
  BeginSaveWorld(world_id~ : String)
  RequestQuitClicked(has_unsaved_edits~ : Bool)
  ConfirmDiscardQuit
  AsyncStorageCompleted(request_id~ : Int32, world_id~ : String, outcome~ : AsyncStorageOutcome)
  NoOp
}

///|
/// Pure, immutable TEA state for Pause, Settings, World Slots, Recipe Journal Tabs,
/// World Action Menu, Toast Queue, and scoped focus restoration (`SCJ-011`..`SCJ-019`).
#derive(Eq, Debug)
pub(all) struct MenuModel {
  modal_stack : Array[DialogStackEntry]
  background_inert : Bool
  active_focus_id : String?
  world_slots : Array[WorldSlotRow]
  active_world_id : String
  open_world_menu : WorldActionMenuState?
  renaming_world_id : String?
  rename_draft : String
  storage_quota : StorageQuotaView
  settings : @host_kernel.HostSettings
  recipe_tabs : @kit.TabsState
  recipe_snapshot : RecipeJournalSnapshot
  selected_recipe_id : String
  toasts : Array[ToastNotice]
  toast_max_visible : Int32
  next_toast_seq : Int32
  focused_settings_input : String?
  inventory_overlay_open : Bool
  inventory_focused_slot_id : String?
  next_request_id : Int32
  inflight_save_request_id : Int32?
  inflight_load_request_id : Int32?
  inflight_export_request_id : Int32?
  inflight_delete_request_id : Int32?
  inflight_rename_request_id : Int32?
  save_conflict : SaveConflictNotice?
  stale_completions_ignored : Int32
  transition_count : Int32
  last_effects : Array[MenuEffect]
}

///|
/// Builds the default `@kit.TabsState` in `Manual` activation mode for the 4 Recipe Journal sections (`SCJ-013`).
pub fn default_recipe_tabs(
  initial_section~ : RecipeTabSection = InventorySection,
) -> @kit.TabsState {
  let items : Array[@kit.TabItem] = [
    @kit.TabItem::new(
      InventorySection.tab_id(),
      InventorySection.panel_id(),
      InventorySection.label(),
    ),
    @kit.TabItem::new(
      CraftingTableSection.tab_id(),
      CraftingTableSection.panel_id(),
      CraftingTableSection.label(),
    ),
    @kit.TabItem::new(
      FurnaceSection.tab_id(),
      FurnaceSection.panel_id(),
      FurnaceSection.label(),
    ),
    @kit.TabItem::new(
      SurvivalGuideSection.tab_id(),
      SurvivalGuideSection.panel_id(),
      SurvivalGuideSection.label(),
    ),
  ]
  @kit.TabsState::new(
    "sc-recipe-tablist",
    items,
    selected_index=initial_section.index(),
    activation=@kit.Manual,
  )
}

///|
pub fn MenuModel::new(
  world_slots~ : Array[WorldSlotRow] = [],
  active_world_id~ : String = "",
  storage_quota~ : StorageQuotaView = StorageQuotaView::unknown(),
  settings~ : @host_kernel.HostSettings = @host_kernel.HostSettings::defaults(),
  recipe_snapshot~ : RecipeJournalSnapshot = build_recipe_snapshot(
    @survival.Inventory::new_survival_starter(),
    @survival.Furnace::new(),
  ),
  toast_max_visible~ : Int32 = DEFAULT_TOAST_MAX_VISIBLE,
) -> MenuModel {
  let default_sel = if !recipe_snapshot.inventory_recipes.is_empty() {
    recipe_snapshot.inventory_recipes[0].id
  } else {
    ""
  }
  let cap = if toast_max_visible < 1 { 1 } else { toast_max_visible }
  {
    modal_stack: [],
    background_inert: false,
    active_focus_id: Some(DEFAULT_FALLBACK_FOCUS_ID),
    world_slots,
    active_world_id,
    open_world_menu: None,
    renaming_world_id: None,
    rename_draft: "",
    storage_quota,
    settings: settings.clamped(),
    recipe_tabs: default_recipe_tabs(),
    recipe_snapshot,
    selected_recipe_id: default_sel,
    toasts: [],
    toast_max_visible: cap,
    next_toast_seq: 1,
    focused_settings_input: None,
    inventory_overlay_open: false,
    inventory_focused_slot_id: None,
    next_request_id: 1,
    inflight_save_request_id: None,
    inflight_load_request_id: None,
    inflight_export_request_id: None,
    inflight_delete_request_id: None,
    inflight_rename_request_id: None,
    save_conflict: None,
    stale_completions_ignored: 0,
    transition_count: 0,
    last_effects: [],
  }
}

///|
pub fn MenuModel::top_modal(self : MenuModel) -> DialogStackEntry? {
  let n = self.modal_stack.length()
  if n == 0 {
    None
  } else {
    Some(self.modal_stack[n - 1])
  }
}

///|
pub fn MenuModel::has_open_modal(self : MenuModel) -> Bool {
  !self.modal_stack.is_empty()
}

///|
pub fn MenuModel::is_modal_open(self : MenuModel, kind : ModalKind) -> Bool {
  for entry in self.modal_stack {
    if entry.kind == kind {
      return true
    }
  }
  false
}

///|
pub fn MenuModel::selected_recipe_section(self : MenuModel) -> RecipeTabSection {
  RecipeTabSection::from_index(self.recipe_tabs.selected_index)
}

///|
pub fn MenuModel::focused_recipe_section(self : MenuModel) -> RecipeTabSection {
  RecipeTabSection::from_index(self.recipe_tabs.focused_index)
}

///|
fn find_world_slot_index(slots : Array[WorldSlotRow], world_id : String) -> Int {
  for i = 0; i < slots.length(); i = i + 1 {
    if slots[i].id == world_id {
      return i
    }
  }
  -1
}

///|
fn find_world_slot(
  slots : Array[WorldSlotRow],
  world_id : String,
) -> WorldSlotRow? {
  for slot in slots {
    if slot.id == world_id {
      return Some(slot)
    }
  }
  None
}

///|
fn focusable_ids_for_modal(
  kind : ModalKind,
  slots : Array[WorldSlotRow],
  renaming_world_id : String?,
  recipe_tabs : @kit.TabsState,
  recipe_snapshot : RecipeJournalSnapshot,
  save_conflict : SaveConflictNotice?,
  failed_save_world_id : String?,
) -> Array[String] {
  match kind {
    Pause =>
      [
        "sc-pause-resume",
        "sc-pause-save",
        "sc-pause-worlds",
        "sc-pause-settings",
        "sc-pause-recipes",
        "sc-pause-quit",
        kind.close_btn_id(),
      ]
    Settings =>
      [
        "sc-settings-sensitivity",
        "sc-settings-fov",
        "sc-settings-render-dist",
        "sc-settings-invert-y",
        "sc-settings-vol-master",
        "sc-settings-vol-music",
        "sc-settings-vol-ambience",
        "sc-settings-vol-sfx",
        kind.close_btn_id(),
      ]
    WorldSlots => {
      let ids : Array[String] = []
      if save_conflict is Some(_) {
        ids.push("sc-conflict-reload")
        ids.push("sc-conflict-export")
      }
      ids.push("sc-worlds-request-persist")
      if failed_save_world_id is Some(_) {
        ids.push("sc-quota-export-backup")
      }
      for row in slots {
        ids.push(world_menu_trigger_id(row.id))
        if renaming_world_id == Some(row.id) {
          ids.push("sc-rename-input-" + row.id)
          ids.push("sc-rename-submit-" + row.id)
          ids.push("sc-rename-cancel-" + row.id)
        }
      }
      ids.push(kind.close_btn_id())
      ids
    }
    RecipeJournal => {
      let ids : Array[String] = []
      let active_tab_idx = if recipe_tabs.focused_index >= 0 &&
        recipe_tabs.focused_index < recipe_tabs.tabs.length() {
        recipe_tabs.focused_index
      } else {
        0
      }
      if active_tab_idx < recipe_tabs.tabs.length() {
        ids.push(recipe_tabs.tabs[active_tab_idx].id)
      }
      let sel_idx = if recipe_tabs.selected_index >= 0 &&
        recipe_tabs.selected_index < recipe_tabs.tabs.length() {
        recipe_tabs.selected_index
      } else {
        0
      }
      if sel_idx < recipe_tabs.tabs.length() {
        ids.push(recipe_tabs.tabs[sel_idx].panel_id)
      }
      let entries = if sel_idx == 0 {
        recipe_snapshot.inventory_recipes
      } else if sel_idx == 1 {
        recipe_snapshot.table_recipes
      } else {
        []
      }
      for entry in entries {
        ids.push("sc-recipe-entry-" + entry.id)
      }
      ids.push(kind.close_btn_id())
      ids
    }
    ConfirmDiscard =>
      ["sc-discard-save-retry", "sc-discard-confirm", kind.close_btn_id()]
    ConfirmDeleteWorld(wid) =>
      [
        "sc-delete-confirm-" + wid,
        "sc-delete-cancel-" + wid,
        kind.close_btn_id(),
      ]
  }
}

///|
fn is_static_launcher_target(id : String) -> Bool {
  id == DEFAULT_FALLBACK_FOCUS_ID ||
  id == "sc-btn-pause" ||
  id == "sc-btn-settings" ||
  id == "sc-btn-worlds" ||
  id == "sc-btn-recipes" ||
  id == "gl-canvas" ||
  id == "btn-play" ||
  id == "btn-resume-save"
}

///|
fn is_focus_target_available_in_stack(
  stack : Array[DialogStackEntry],
  slots : Array[WorldSlotRow],
  renaming_world_id : String?,
  recipe_tabs : @kit.TabsState,
  recipe_snapshot : RecipeJournalSnapshot,
  save_conflict : SaveConflictNotice?,
  failed_save_world_id : String?,
  target_id : String,
) -> Bool {
  if stack.is_empty() {
    return is_static_launcher_target(target_id)
  }
  let top = stack[stack.length() - 1]
  if target_id == top.dialog.id {
    return true
  }
  let valid = focusable_ids_for_modal(
    top.kind,
    slots,
    renaming_world_id,
    recipe_tabs,
    recipe_snapshot,
    save_conflict,
    failed_save_world_id,
  )
  for id in valid {
    if id == target_id {
      return true
    }
  }
  false
}

///|
/// Deterministically resolves focus restoration when a modal/menu closes or a referenced
/// world row disappears (`SCJ-012`, `SCJ-014`).
pub fn resolve_restoration_focus(
  model : MenuModel,
  preferred : String?,
  fallback : String?,
  deleted_world_index~ : Int = -1,
) -> FocusCommand {
  let default_fb = match model.top_modal() {
    Some(top) =>
      if top.focus_trap.focusable_ids.is_empty() {
        top.dialog.id
      } else {
        top.focus_trap.focusable_ids[0]
      }
    None => DEFAULT_FALLBACK_FOCUS_ID
  }
  match preferred {
    Some(pref) =>
      if is_focus_target_available_in_stack(
          model.modal_stack,
          model.world_slots,
          model.renaming_world_id,
          model.recipe_tabs,
          model.recipe_snapshot,
          model.save_conflict,
          model.storage_quota.failed_save_world_id,
          pref,
        ) {
        return RestoreFocus(preferred=Some(pref), fallback=default_fb)
      }
    None => ()
  }
  // If preferred was a vanished world slot trigger, deterministically focus the neighbor row trigger!
  if model.top_modal() is Some(top) && top.kind == WorldSlots {
    if !model.world_slots.is_empty() {
      let idx = if deleted_world_index >= 0 &&
        deleted_world_index < model.world_slots.length() {
        deleted_world_index
      } else if deleted_world_index >= model.world_slots.length() {
        model.world_slots.length() - 1
      } else {
        0
      }
      let neighbor_id = world_menu_trigger_id(model.world_slots[idx].id)
      return RestoreFocus(preferred=None, fallback=neighbor_id)
    }
    return RestoreFocus(preferred=None, fallback=WorldSlots.close_btn_id())
  }
  match fallback {
    Some(fb) =>
      if is_focus_target_available_in_stack(
          model.modal_stack,
          model.world_slots,
          model.renaming_world_id,
          model.recipe_tabs,
          model.recipe_snapshot,
          model.save_conflict,
          model.storage_quota.failed_save_world_id,
          fb,
        ) {
        return RestoreFocus(preferred=None, fallback=fb)
      }
    None => ()
  }
  RestoreFocus(preferred=None, fallback=default_fb)
}

///|
fn refresh_modal_stack_traps(
  stack : Array[DialogStackEntry],
  slots : Array[WorldSlotRow],
  renaming_world_id : String?,
  recipe_tabs : @kit.TabsState,
  recipe_snapshot : RecipeJournalSnapshot,
  save_conflict : SaveConflictNotice?,
  failed_save_world_id : String?,
) -> Array[DialogStackEntry] {
  let out : Array[DialogStackEntry] = []
  for entry in stack {
    let ids = focusable_ids_for_modal(
      entry.kind,
      slots,
      renaming_world_id,
      recipe_tabs,
      recipe_snapshot,
      save_conflict,
      failed_save_world_id,
    )
    let updated_trap = entry.focus_trap.set_focusable_ids(ids)
    out.push({ ..entry, focus_trap: updated_trap })
  }
  out
}

///|
fn build_world_action_menu(
  row : WorldSlotRow,
  trigger_id : String,
) -> WorldActionMenuState {
  let export_label = if row.is_active && row.has_unsaved_edits {
    "Export In-Memory Backup"
  } else {
    "Export Stored Backup"
  }
  let items : Array[@kit.MenuItem] = [
    @kit.MenuItem::new(
      world_menu_item_id(row.id, LoadWorld),
      "Load World",
      disabled=!row.can_load,
    ),
    @kit.MenuItem::new(
      world_menu_item_id(row.id, ExportWorld),
      export_label,
      disabled=!row.can_export,
    ),
    @kit.MenuItem::new(
      world_menu_item_id(row.id, RenameWorld),
      "Rename World",
      disabled=!row.can_rename,
    ),
    @kit.MenuItem::new(
      world_menu_item_id(row.id, DeleteWorld),
      "Delete World",
      disabled=!row.can_delete,
    ),
  ]
  {
    world_id: row.id,
    trigger_id,
    menu: @kit.MenuState::new(world_menu_id(row.id), items, open=true),
  }
}

///|
fn parse_world_action_from_item_id(
  world_id : String,
  item_id : String,
) -> WorldSlotAction? {
  if item_id == world_menu_item_id(world_id, LoadWorld) {
    Some(LoadWorld)
  } else if item_id == world_menu_item_id(world_id, ExportWorld) {
    Some(ExportWorld)
  } else if item_id == world_menu_item_id(world_id, RenameWorld) {
    Some(RenameWorld)
  } else if item_id == world_menu_item_id(world_id, DeleteWorld) {
    Some(DeleteWorld)
  } else {
    None
  }
}

///|
/// Rehydrates a fresh `@kit.ToastQueue` from pure `ToastNotice` entries, applies
/// `op`, and returns a freshly snapshotted immutable `Array[ToastNotice]` (`SCJ-015`, `SCJ-019`).
fn with_kit_toast_queue(
  notices : Array[ToastNotice],
  max_visible : Int32,
  next_seq : Int32,
  op : (@kit.ToastQueue) -> Unit,
) -> (Array[ToastNotice], Int32) {
  let dedupes : Map[String, String?] = Map([])
  let q = @kit.ToastQueue::new(max_visible~)
  for n in notices {
    dedupes[n.id] = n.dedupe_key
    let pushed = q.push(
      n.message,
      severity=n.level.to_kit_severity(),
      duration_ms=n.duration_ms,
      id=Some(n.id),
    )
    pushed.remaining_ms = n.remaining_ms
    pushed.paused = n.paused
  }
  op(q)
  let out : Array[ToastNotice] = []
  for item in q.items() {
    let lvl = match item.severity {
      @kit.Info => ToastInfo
      @kit.Success => ToastSuccess
      @kit.Warning => ToastWarning
      @kit.Error => ToastError
    }
    let dk = match dedupes.get(item.id) {
      Some(v) => v
      None => None
    }
    out.push({
      id: item.id,
      message: item.message,
      level: lvl,
      duration_ms: item.duration_ms,
      remaining_ms: item.remaining_ms,
      paused: item.paused,
      dedupe_key: dk,
    })
  }
  (out, next_seq)
}

///|
fn enqueue_toast_internal(
  model : MenuModel,
  message : String,
  level : ToastLevel,
  duration_ms : Int32,
  dedupe_key : String?,
  effects : Array[MenuEffect],
) -> MenuModel {
  // Single-announcement guarantee: skip duplicate active notice with identical dedupe key + text
  match dedupe_key {
    Some(dk) =>
      for existing in model.toasts {
        if existing.dedupe_key == Some(dk) &&
          existing.message == message &&
          existing.level == level {
          return model
        }
      }
    None => ()
  }
  let new_id = "sc-toast-" + model.next_toast_seq.to_string()
  let next_seq = model.next_toast_seq + 1
  let (next_toasts_raw, _) = with_kit_toast_queue(
    model.toasts,
    model.toast_max_visible,
    next_seq,
    fn(q) {
      ignore(
        q.push(
          message,
          severity=level.to_kit_severity(),
          duration_ms~,
          id=Some(new_id),
        ),
      )
    },
  )
  // Attach dedupe_key to the newly created notice
  let next_toasts : Array[ToastNotice] = []
  for t in next_toasts_raw {
    if t.id == new_id {
      next_toasts.push({ ..t, dedupe_key })
    } else {
      next_toasts.push(t)
    }
  }
  effects.push(
    AnnounceToast(
      id=new_id,
      message~,
      level~,
      assertive=level.is_assertive(),
    ),
  )
  { ..model, toasts: next_toasts, next_toast_seq: next_seq }
}

///|
/// Resolves the deterministic fallback focus target inside an open inventory/container overlay (`SCJ-016`).
pub fn resolve_inventory_focus_fallback(
  model : MenuModel,
  active_element_id : String?,
) -> String {
  match active_element_id {
    Some(id) if !id.is_empty() && id != "gl-canvas" && id != "body" => id
    _ =>
      match model.inventory_focused_slot_id {
        Some(slot_id) if !slot_id.is_empty() => slot_id
        _ => INVENTORY_SLOT_FALLBACK_ID
      }
  }
}

///|
/// Tracks held gameplay movement/mining keys and guarantees modal open or window blur
/// clears held gameplay input until physical release + fresh press (`SCJ-011`, `SCJ-016`).
#derive(Eq, Debug)
pub(all) struct HeldGameplayKeys {
  held_codes : Array[String]
  suppressed_until_release : Array[String]
}

///|
pub fn HeldGameplayKeys::new() -> HeldGameplayKeys {
  { held_codes: [], suppressed_until_release: [] }
}

///|
fn array_contains_str(xs : Array[String], target : String) -> Bool {
  for x in xs {
    if x == target {
      return true
    }
  }
  false
}

///|
fn array_without_str(xs : Array[String], target : String) -> Array[String] {
  let out : Array[String] = []
  for x in xs {
    if x != target {
      out.push(x)
    }
  }
  out
}

///|
pub fn HeldGameplayKeys::is_held(
  self : HeldGameplayKeys,
  code : String,
) -> Bool {
  array_contains_str(self.held_codes, code)
}

///|
pub fn HeldGameplayKeys::on_key_down(
  self : HeldGameplayKeys,
  code : String,
  repeat : Bool,
) -> (HeldGameplayKeys, Bool) {
  if repeat ||
    array_contains_str(self.suppressed_until_release, code) ||
    array_contains_str(self.held_codes, code) {
    return (self, false)
  }
  let next_held = self.held_codes.copy()
  next_held.push(code)
  ({ ..self, held_codes: next_held }, true)
}

///|
pub fn HeldGameplayKeys::on_key_up(
  self : HeldGameplayKeys,
  code : String,
) -> HeldGameplayKeys {
  {
    held_codes: array_without_str(self.held_codes, code),
    suppressed_until_release: array_without_str(
      self.suppressed_until_release,
      code,
    ),
  }
}

///|
/// Clears all currently held gameplay keys when a modal opens (`ClearHeldGameplayInput`)
/// and suppresses them until each key receives a real `keyup` (`SCJ-011`, `SCJ-016`).
pub fn HeldGameplayKeys::clear_on_modal_open(
  self : HeldGameplayKeys,
) -> HeldGameplayKeys {
  let next_sup = self.suppressed_until_release.copy()
  for code in self.held_codes {
    if !array_contains_str(next_sup, code) {
      next_sup.push(code)
    }
  }
  { held_codes: [], suppressed_until_release: next_sup }
}

///|
fn is_recipe_tab_element(id : String) -> Bool {
  id == "sc-recipe-tablist" ||
  id == InventorySection.tab_id() ||
  id == CraftingTableSection.tab_id() ||
  id == FurnaceSection.tab_id() ||
  id == SurvivalGuideSection.tab_id()
}

///|
fn is_space_key(key : @jweb.KeyPayload) -> Bool {
  key.key == " " || key.key == "Spacebar" || key.code == "Space"
}

///|
/// Pure scoped keyboard routing predicate (`SCJ-016`).
///
/// Routing priority (highest to lowest):
/// 1. Open `WorldActionMenu` (`WorldMenuScope`)
/// 2. Active rename text input or focused settings input (`SettingsInputScope`)
/// 3. Focused Recipe Journal tablist (`RecipeTabsScope`)
/// 4. Top open modal dialog (`ModalDialogScope`)
/// 5. Open inventory/container overlay (`InventorySlotScope`)
/// 6. Gameplay (`GameplayScope`: Escape opens Pause; all gameplay keys pass through)
pub fn route_menu_key(
  model : MenuModel,
  key : @jweb.KeyPayload,
  active_element_id~ : String? = None,
  is_text_input~ : Bool = false,
) -> KeyRouteDecision {
  let eff_active = match active_element_id {
    Some(_) => active_element_id
    None => model.active_focus_id
  }
  // 0. Never hijack IME composition events; keep them inside modal/input if open
  if key.composing {
    match model.top_modal() {
      Some(top) =>
        return ConsumeInScope(
          scope=ModalDialogScope(top.kind),
          msg=None,
          prevent_default=false,
        )
      None =>
        if is_text_input {
          return ConsumeInScope(
            scope=SettingsInputScope(eff_active.unwrap_or("input")),
            msg=None,
            prevent_default=false,
          )
        } else {
          return PassToGameplay
        }
    }
  }
  // 1. Open World Action Menu owns arrows, Home/End, Enter/Space, Escape, typeahead
  match model.open_world_menu {
    Some(wm) => {
      if key.key == "Escape" {
        if key.repeat {
          return ConsumeInScope(
            scope=WorldMenuScope(wm.world_id),
            msg=None,
            prevent_default=true,
          )
        }
        return ConsumeInScope(
          scope=WorldMenuScope(wm.world_id),
          msg=Some(WorldMenuKeyDown(key, now_ms=0.0)),
          prevent_default=true,
        )
      }
      if key.key == "Enter" || is_space_key(key) {
        if key.repeat {
          return ConsumeInScope(
            scope=WorldMenuScope(wm.world_id),
            msg=None,
            prevent_default=true,
          )
        }
        return ConsumeInScope(
          scope=WorldMenuScope(wm.world_id),
          msg=Some(WorldMenuKeyDown(key, now_ms=0.0)),
          prevent_default=true,
        )
      }
      if key.key == "ArrowDown" ||
        key.key == "ArrowUp" ||
        key.key == "Home" ||
        key.key == "End" {
        return ConsumeInScope(
          scope=WorldMenuScope(wm.world_id),
          msg=Some(WorldMenuKeyDown(key, now_ms=0.0)),
          prevent_default=true,
        )
      }
      if key.key == "Tab" {
        // Closing menu on Tab returns focus cleanly before moving focus
        return ConsumeInScope(
          scope=WorldMenuScope(wm.world_id),
          msg=Some(CloseWorldMenu),
          prevent_default=true,
        )
      }
      if key.key.length() == 1 && !key.ctrl && !key.alt && !key.meta {
        return ConsumeInScope(
          scope=WorldMenuScope(wm.world_id),
          msg=Some(WorldMenuKeyDown(key, now_ms=0.0)),
          prevent_default=true,
        )
      }
      return ConsumeInScope(
        scope=WorldMenuScope(wm.world_id),
        msg=None,
        prevent_default=true,
      )
    }
    None => ()
  }
  // 2. Rename input or focused settings input consumes typing keys without leaking to gameplay
  let in_rename = model.renaming_world_id is Some(_)
  let in_settings_input = is_text_input || model.focused_settings_input is Some(_)
  if in_rename || in_settings_input {
    let scope_id = match model.renaming_world_id {
      Some(wid) => "sc-rename-input-" + wid
      None =>
        match model.focused_settings_input {
          Some(sid) => sid
          None => eff_active.unwrap_or("settings-input")
        }
    }
    if key.key == "Tab" {
      match model.top_modal() {
        Some(top) =>
          return ConsumeInScope(
            scope=ModalDialogScope(top.kind),
            msg=Some(ModalKeyDown(key, active_element_id=eff_active)),
            prevent_default=true,
          )
        None =>
          return ConsumeInScope(
            scope=SettingsInputScope(scope_id),
            msg=None,
            prevent_default=false,
          )
      }
    }
    if key.key == "Escape" {
      if key.repeat {
        return ConsumeInScope(
          scope=SettingsInputScope(scope_id),
          msg=None,
          prevent_default=true,
        )
      }
      if in_rename {
        return ConsumeInScope(
          scope=SettingsInputScope(scope_id),
          msg=Some(CancelRenameWorld),
          prevent_default=true,
        )
      }
      match model.top_modal() {
        Some(top) =>
          return ConsumeInScope(
            scope=ModalDialogScope(top.kind),
            msg=Some(ModalKeyDown(key, active_element_id=eff_active)),
            prevent_default=true,
          )
        None =>
          return ConsumeInScope(
            scope=SettingsInputScope(scope_id),
            msg=Some(SettingsFocusChanged(input_id=None)),
            prevent_default=true,
          )
      }
    }
    if in_rename && key.key == "Enter" {
      if key.repeat {
        return ConsumeInScope(
          scope=SettingsInputScope(scope_id),
          msg=None,
          prevent_default=true,
        )
      }
      return ConsumeInScope(
        scope=SettingsInputScope(scope_id),
        msg=Some(SubmitRenameWorld),
        prevent_default=true,
      )
    }
    if !in_rename &&
      (key.key == "ArrowRight" ||
      key.key == "ArrowUp" ||
      key.key == "ArrowLeft" ||
      key.key == "ArrowDown") {
      match setting_kind_from_control_id(scope_id) {
        Some(skind) => {
          let dir = if key.key == "ArrowLeft" || key.key == "ArrowDown" {
            -1
          } else {
            1
          }
          return ConsumeInScope(
            scope=SettingsInputScope(scope_id),
            msg=Some(AdjustSetting(kind=skind, step_dir=dir)),
            prevent_default=true,
          )
        }
        None => ()
      }
    }
    return ConsumeInScope(
      scope=SettingsInputScope(scope_id),
      msg=None,
      prevent_default=false,
    )
  }
  // 3. Top open modal dialog (with RecipeJournal tabs specialization)
  match model.top_modal() {
    Some(top) => {
      if top.kind == RecipeJournal {
        let on_tab = match eff_active {
          Some(id) => is_recipe_tab_element(id)
          None => false
        }
        if on_tab &&
          (key.key == "ArrowLeft" ||
          key.key == "ArrowRight" ||
          key.key == "Home" ||
          key.key == "End" ||
          key.key == "Enter" ||
          is_space_key(key)) {
          if (key.key == "Enter" || is_space_key(key)) && key.repeat {
            return ConsumeInScope(
              scope=RecipeTabsScope,
              msg=None,
              prevent_default=true,
            )
          }
          return ConsumeInScope(
            scope=RecipeTabsScope,
            msg=Some(RecipeTabsKeyDown(key)),
            prevent_default=true,
          )
        }
      }
      if key.key == "Tab" {
        return ConsumeInScope(
          scope=ModalDialogScope(top.kind),
          msg=Some(ModalKeyDown(key, active_element_id=eff_active)),
          prevent_default=true,
        )
      }
      if key.key == "Escape" {
        if key.repeat {
          return ConsumeInScope(
            scope=ModalDialogScope(top.kind),
            msg=None,
            prevent_default=true,
          )
        }
        return ConsumeInScope(
          scope=ModalDialogScope(top.kind),
          msg=Some(ModalKeyDown(key, active_element_id=eff_active)),
          prevent_default=true,
        )
      }
      // Consume all remaining keys so gameplay stays strictly inert while a modal is open
      return ConsumeInScope(
        scope=ModalDialogScope(top.kind),
        msg=None,
        prevent_default=false,
      )
    }
    None => ()
  }
  // 4. Open Inventory / Container overlay (keyboard focus fallback + slot activation)
  if model.inventory_overlay_open {
    if key.key == "Escape" || key.code == "KeyE" || key.key == "e" || key.key == "E" {
      if key.repeat {
        return ConsumeInScope(
          scope=InventorySlotScope,
          msg=None,
          prevent_default=true,
        )
      }
      return ConsumeInScope(
        scope=InventorySlotScope,
        msg=Some(InventoryOverlayStateChanged(open=false, focused_slot_id=None)),
        prevent_default=true,
      )
    }
    if key.key == "Enter" || is_space_key(key) {
      if key.repeat {
        return ConsumeInScope(
          scope=InventorySlotScope,
          msg=None,
          prevent_default=true,
        )
      }
      let target = resolve_inventory_focus_fallback(model, eff_active)
      return ConsumeInScope(
        scope=InventorySlotScope,
        msg=Some(SetActiveFocus(Some(target))),
        prevent_default=true,
      )
    }
    if key.key == "Tab" {
      let target = resolve_inventory_focus_fallback(model, eff_active)
      return ConsumeInScope(
        scope=InventorySlotScope,
        msg=Some(SetActiveFocus(Some(target))),
        prevent_default=false,
      )
    }
    // Keep movement/mining keys out of gameplay while inventory screen owns focus
    return ConsumeInScope(
      scope=InventorySlotScope,
      msg=None,
      prevent_default=true,
    )
  }
  // 5. Gameplay scope: Escape opens Pause; all gameplay keys pass straight through
  if key.key == "Escape" {
    if key.repeat {
      return ConsumeInScope(
        scope=GameplayScope,
        msg=None,
        prevent_default=true,
      )
    }
    return ConsumeInScope(
      scope=GameplayScope,
      msg=Some(
        OpenModal(
          kind=Pause,
          opener_ref=Some(DEFAULT_FALLBACK_FOCUS_ID),
          fallback_ref=Some(DEFAULT_FALLBACK_FOCUS_ID),
        ),
      ),
      prevent_default=true,
    )
  }
  PassToGameplay
}

///|
fn open_modal_internal(
  model : MenuModel,
  kind : ModalKind,
  opener_ref : String?,
  fallback_ref : String?,
  effects : Array[MenuEffect],
) -> MenuModel {
  let was_inert = model.background_inert
  let focusables = focusable_ids_for_modal(
    kind,
    model.world_slots,
    model.renaming_world_id,
    model.recipe_tabs,
    model.recipe_snapshot,
    model.save_conflict,
    model.storage_quota.failed_save_world_id,
  )
  let initial_focus = if focusables.is_empty() {
    kind.dialog_id()
  } else {
    focusables[0]
  }
  let resolved_opener = match opener_ref {
    Some(_) => opener_ref
    None => model.active_focus_id
  }
  let resolved_fallback = match fallback_ref {
    Some(_) => fallback_ref
    None => Some(DEFAULT_FALLBACK_FOCUS_ID)
  }
  let dlg0 = @kit.DialogState::new(
    kind.dialog_id(),
    kind.title_id(),
    described_by=Some(kind.desc_id()),
    opener_ref=resolved_opener,
    fallback_ref=resolved_fallback,
    initial_focus_ref=Some(initial_focus),
  )
  let dlg_tr = dlg0.open_dialog(opener_ref=resolved_opener)
  let trap0 = @kit.FocusTrapState::new(kind.dialog_id(), focusables)
  let trap_tr = trap0.activate(previous_focus_id=resolved_opener)
  let dismissible = match kind {
    ConfirmDiscard => false
    _ => true
  }
  // If same kind is already on top, bring focus cleanly without duplicating stack entry
  let next_stack = model.modal_stack.copy()
  let mut replaced = false
  for i = 0; i < next_stack.length(); i = i + 1 {
    if next_stack[i].kind == kind {
      next_stack[i] = {
        kind,
        dialog: dlg_tr.state,
        focus_trap: trap_tr.state,
        dismissible,
      }
      replaced = true
      break
    }
  }
  if !replaced {
    next_stack.push({
      kind,
      dialog: dlg_tr.state,
      focus_trap: trap_tr.state,
      dismissible,
    })
  }
  // SCJ-011: opening any dialog ALWAYS clears held gameplay input & makes background inert
  effects.push(ClearHeldGameplayInput)
  if !was_inert {
    effects.push(SetBackgroundInert(true))
  }
  let focus_target = match trap_tr.next_focus_id {
    Some(id) => id
    None => dlg_tr.focus_target.unwrap_or(kind.dialog_id())
  }
  effects.push(ApplyFocus(FocusElement(focus_target)))
  if kind == WorldSlots {
    effects.push(RequestRefreshWorldSlots)
  }
  {
    ..model,
    modal_stack: next_stack,
    background_inert: true,
    active_focus_id: Some(focus_target),
    open_world_menu: None,
    renaming_world_id: None,
    rename_draft: "",
    focused_settings_input: None,
  }
}

///|
fn close_top_modal_internal(
  model : MenuModel,
  effects : Array[MenuEffect],
  deleted_world_index~ : Int = -1,
) -> MenuModel {
  let n = model.modal_stack.length()
  if n == 0 {
    return model
  }
  let top = model.modal_stack[n - 1]
  let dlg_tr = top.dialog.close_dialog()
  let trap_tr = top.focus_trap.deactivate()
  let next_stack : Array[DialogStackEntry] = []
  for i = 0; i < n - 1; i = i + 1 {
    next_stack.push(model.modal_stack[i])
  }
  let still_inert = !next_stack.is_empty()
  if !still_inert && model.background_inert {
    effects.push(SetBackgroundInert(false))
  }
  let preferred = match dlg_tr.focus_target {
    Some(p) => Some(p)
    None => trap_tr.next_focus_id
  }
  let base_next : MenuModel = {
    ..model,
    modal_stack: next_stack,
    background_inert: still_inert,
    open_world_menu: None,
    renaming_world_id: None,
    rename_draft: "",
    focused_settings_input: None,
  }
  let focus_cmd = resolve_restoration_focus(
    base_next,
    preferred,
    top.dialog.fallback_ref,
    deleted_world_index~,
  )
  effects.push(ApplyFocus(focus_cmd))
  if !still_inert && top.kind == Pause {
    effects.push(ResumeGameplay)
  }
  { ..base_next, active_focus_id: focus_cmd.target_id() }
}

///|
fn activate_world_action_internal(
  model : MenuModel,
  world_id : String,
  action : WorldSlotAction,
  trigger_id : String,
  effects : Array[MenuEffect],
) -> MenuModel {
  let row = match find_world_slot(model.world_slots, world_id) {
    Some(r) => r
    None => return { ..model, open_world_menu: None }
  }
  match action {
    LoadWorld => {
      if !row.can_load {
        return model
      }
      let req_id = model.next_request_id
      effects.push(RequestLoadWorld(world_id~, request_id=req_id))
      let base : MenuModel = {
        ..model,
        open_world_menu: None,
        next_request_id: req_id + 1,
        inflight_load_request_id: Some(req_id),
      }
      let fc = resolve_restoration_focus(
        base,
        Some(trigger_id),
        Some(WorldSlots.close_btn_id()),
      )
      effects.push(ApplyFocus(fc))
      { ..base, active_focus_id: fc.target_id() }
    }
    ExportWorld => {
      if !row.can_export {
        return model
      }
      let req_id = model.next_request_id
      let in_mem = row.is_active && row.has_unsaved_edits
      effects.push(
        RequestExportWorld(world_id~, in_memory=in_mem, request_id=req_id),
      )
      let base : MenuModel = {
        ..model,
        open_world_menu: None,
        next_request_id: req_id + 1,
        inflight_export_request_id: Some(req_id),
      }
      let fc = resolve_restoration_focus(
        base,
        Some(trigger_id),
        Some(WorldSlots.close_btn_id()),
      )
      effects.push(ApplyFocus(fc))
      { ..base, active_focus_id: fc.target_id() }
    }
    RenameWorld => {
      if !row.can_rename {
        return model
      }
      let input_id = "sc-rename-input-" + world_id
      let next_stack = refresh_modal_stack_traps(
        model.modal_stack,
        model.world_slots,
        Some(world_id),
        model.recipe_tabs,
        model.recipe_snapshot,
        model.save_conflict,
        model.storage_quota.failed_save_world_id,
      )
      effects.push(ApplyFocus(FocusElement(input_id)))
      {
        ..model,
        modal_stack: next_stack,
        open_world_menu: None,
        renaming_world_id: Some(world_id),
        rename_draft: row.name,
        active_focus_id: Some(input_id),
      }
    }
    DeleteWorld => {
      if !row.can_delete {
        return model
      }
      open_modal_internal(
        { ..model, open_world_menu: None },
        ConfirmDeleteWorld(world_id),
        Some(trigger_id),
        Some(WorldSlots.close_btn_id()),
        effects,
      )
    }
  }
}

///|
/// Pure TEA transition returning the next immutable `MenuModel` and exact ordered
/// `Array[MenuEffect]` (`SCJ-011`..`SCJ-019`).
pub fn update_menu_pure(
  model : MenuModel,
  msg : MenuMsg,
) -> (MenuModel, Array[MenuEffect]) {
  let effects : Array[MenuEffect] = []
  let next_model = match msg {
    NoOp => model
    OpenModal(kind~, opener_ref~, fallback_ref~) =>
      open_modal_internal(model, kind, opener_ref, fallback_ref, effects)
    CloseTopModal => close_top_modal_internal(model, effects)
    CloseAllModals => {
      let mut cur = model
      while cur.has_open_modal() {
        cur = close_top_modal_internal(cur, effects)
      }
      if cur.focused_settings_input is Some(_) {
        { ..cur, focused_settings_input: None }
      } else {
        cur
      }
    }
    ModalKeyDown(key, active_element_id~) =>
      match model.top_modal() {
        None => model
        Some(top) => {
          if key.key == "Escape" {
            if key.repeat || !top.dismissible {
              model
            } else {
              let tr = top.dialog.handle_key(key)
              if tr.closed_via_escape {
                close_top_modal_internal(model, effects)
              } else {
                model
              }
            }
          } else if key.key == "Tab" {
            let eff_active = match active_element_id {
              Some(_) => active_element_id
              None => model.active_focus_id
            }
            let trap_tr = top.focus_trap.handle_key(
              key,
              active_element_id=eff_active,
            )
            let next_stack = model.modal_stack.copy()
            next_stack[next_stack.length() - 1] = {
              ..top,
              focus_trap: trap_tr.state,
            }
            match trap_tr.next_focus_id {
              Some(fid) => {
                effects.push(ApplyFocus(FocusElement(fid)))
                { ..model, modal_stack: next_stack, active_focus_id: Some(fid) }
              }
              None => { ..model, modal_stack: next_stack }
            }
          } else {
            model
          }
        }
      }
    SetActiveFocus(fid) => {
      let next_inv = if model.inventory_overlay_open {
        fid
      } else {
        model.inventory_focused_slot_id
      }
      let next_settings_focus = match fid {
        Some(id) if setting_kind_from_control_id(id) is Some(_) =>
          model.focused_settings_input
        _ => None
      }
      {
        ..model,
        active_focus_id: fid,
        inventory_focused_slot_id: next_inv,
        focused_settings_input: next_settings_focus,
      }
    }
    OpenWorldMenu(world_id~, trigger_id~) =>
      match find_world_slot(model.world_slots, world_id) {
        None => model
        Some(row) => {
          // Toggle off if already open on the same slot
          match model.open_world_menu {
            Some(existing) if existing.world_id == world_id => {
              let base = { ..model, open_world_menu: None }
              let fc = resolve_restoration_focus(
                base,
                Some(existing.trigger_id),
                Some(WorldSlots.close_btn_id()),
              )
              effects.push(ApplyFocus(fc))
              { ..base, active_focus_id: fc.target_id() }
            }
            _ => {
              let wm = build_world_action_menu(row, trigger_id)
              effects.push(ApplyFocus(FocusElement(wm.menu.id)))
              {
                ..model,
                open_world_menu: Some(wm),
                active_focus_id: Some(wm.menu.id),
              }
            }
          }
        }
      }
    CloseWorldMenu =>
      match model.open_world_menu {
        None => model
        Some(wm) => {
          let base = { ..model, open_world_menu: None }
          let fc = resolve_restoration_focus(
            base,
            Some(wm.trigger_id),
            Some(WorldSlots.close_btn_id()),
          )
          effects.push(ApplyFocus(fc))
          { ..base, active_focus_id: fc.target_id() }
        }
      }
    WorldMenuKeyDown(key, now_ms~) =>
      match model.open_world_menu {
        None => model
        Some(wm) => {
          // Single-shot activation guard against repeated Enter/Space/Escape holds
          if key.repeat &&
            (key.key == "Enter" || is_space_key(key) || key.key == "Escape") {
            model
          } else {
            let norm_key = if is_space_key(key) {
              { ..key, key: " " }
            } else {
              key
            }
            let (next_menu, outcome) = wm.menu.handle_key(norm_key, now_ms~)
            match outcome {
              @kit.NoChange =>
                { ..model, open_world_menu: Some({ ..wm, menu: next_menu }) }
              @kit.ActiveChanged(_) =>
                { ..model, open_world_menu: Some({ ..wm, menu: next_menu }) }
              @kit.Dismissed => {
                let base = { ..model, open_world_menu: None }
                let fc = resolve_restoration_focus(
                  base,
                  Some(wm.trigger_id),
                  Some(WorldSlots.close_btn_id()),
                )
                effects.push(ApplyFocus(fc))
                { ..base, active_focus_id: fc.target_id() }
              }
              @kit.Activated(index=_, item_id~) =>
                match parse_world_action_from_item_id(wm.world_id, item_id) {
                  Some(act) =>
                    activate_world_action_internal(
                      model,
                      wm.world_id,
                      act,
                      wm.trigger_id,
                      effects,
                    )
                  None => { ..model, open_world_menu: None }
                }
            }
          }
        }
      }
    ActivateWorldMenuItem(world_id~, action~) =>
      // Single-shot: only fire if menu is currently open for this world OR direct delete confirm
      match model.open_world_menu {
        Some(wm) if wm.world_id == world_id && wm.menu.open =>
          activate_world_action_internal(
            model,
            world_id,
            action,
            wm.trigger_id,
            effects,
          )
        _ =>
          match action {
            DeleteWorld =>
              if model.top_modal() is Some(top) &&
                top.kind == ConfirmDeleteWorld(world_id) {
                let req_id = model.next_request_id
                effects.push(RequestDeleteWorld(world_id~, request_id=req_id))
                {
                  ..model,
                  next_request_id: req_id + 1,
                  inflight_delete_request_id: Some(req_id),
                }
              } else {
                model
              }
            _ => model
          }
      }
    ExportQuotaBackupClicked(world_id~) => {
      let req_id = model.next_request_id
      let in_mem = world_id == model.active_world_id
      effects.push(
        RequestExportWorld(world_id~, in_memory=in_mem, request_id=req_id),
      )
      {
        ..model,
        next_request_id: req_id + 1,
        inflight_export_request_id: Some(req_id),
      }
    }
    SelectRecipeTab(idx) => {
      let tr = model.recipe_tabs.select(idx)
      let next_stack = refresh_modal_stack_traps(
        model.modal_stack,
        model.world_slots,
        model.renaming_world_id,
        tr.state,
        model.recipe_snapshot,
        model.save_conflict,
        model.storage_quota.failed_save_world_id,
      )
      let journal_is_top = !model.inventory_overlay_open &&
        (match model.top_modal() {
          Some(top) => top.kind == RecipeJournal
          None => false
        })
      match tr.focus_tab_id {
        Some(tid) if journal_is_top => {
          effects.push(ApplyFocus(FocusElement(tid)))
          {
            ..model,
            recipe_tabs: tr.state,
            modal_stack: next_stack,
            active_focus_id: Some(tid),
          }
        }
        _ => { ..model, recipe_tabs: tr.state, modal_stack: next_stack }
      }
    }
    RecipeTabsKeyDown(key) => {
      let norm_key = if is_space_key(key) { { ..key, key: " " } } else { key }
      let tr = model.recipe_tabs.handle_key(norm_key)
      let next_stack = refresh_modal_stack_traps(
        model.modal_stack,
        model.world_slots,
        model.renaming_world_id,
        tr.state,
        model.recipe_snapshot,
        model.save_conflict,
        model.storage_quota.failed_save_world_id,
      )
      match tr.focus_tab_id {
        Some(tid) => {
          effects.push(ApplyFocus(FocusElement(tid)))
          {
            ..model,
            recipe_tabs: tr.state,
            modal_stack: next_stack,
            active_focus_id: Some(tid),
          }
        }
        None => { ..model, recipe_tabs: tr.state, modal_stack: next_stack }
      }
    }
    SelectRecipeEntry(rid) => { ..model, selected_recipe_id: rid }
    SyncWorldSlots(slots~, active_world_id~) => {
      let open_menu = match model.open_world_menu {
        Some(wm) =>
          if find_world_slot(slots, wm.world_id) is Some(_) {
            Some(wm)
          } else {
            None
          }
        None => None
      }
      let next_renaming = match model.renaming_world_id {
        Some(rw) =>
          if find_world_slot(slots, rw) is Some(_) {
            Some(rw)
          } else {
            None
          }
        None => None
      }
      // Clear stale quota failure & warning when active_world_id switches away from failed_save_world_id (`SCJ-009`)
      let next_quota : StorageQuotaView = match
        model.storage_quota.failed_save_world_id {
        Some(failed_wid) if failed_wid != active_world_id =>
          {
            ..model.storage_quota,
            failed_save_world_id: None,
            warning_message: None,
          }
        _ => model.storage_quota
      }
      let next_stack = refresh_modal_stack_traps(
        model.modal_stack,
        slots,
        next_renaming,
        model.recipe_tabs,
        model.recipe_snapshot,
        model.save_conflict,
        next_quota.failed_save_world_id,
      )
      let base : MenuModel = {
        ..model,
        world_slots: slots,
        active_world_id,
        storage_quota: next_quota,
        open_world_menu: open_menu,
        renaming_world_id: next_renaming,
        modal_stack: next_stack,
      }
      // Only relocate focus when WorldSlots is the active top modal and no other
      // overlay (such as Inventory) owns focus (`SC2-NAV-013`). Never steal focus
      // from an open Inventory modal, other dialog, or gameplay on slot refresh!
      let worlds_modal_is_top = !base.inventory_overlay_open &&
        (match base.top_modal() {
          Some(top) => top.kind == WorldSlots
          None => false
        })
      if !worlds_modal_is_top {
        base
      } else {
        match model.active_focus_id {
          Some(af) =>
            if !is_focus_target_available_in_stack(
                base.modal_stack,
                base.world_slots,
                base.renaming_world_id,
                base.recipe_tabs,
                base.recipe_snapshot,
                base.save_conflict,
                base.storage_quota.failed_save_world_id,
                af,
              ) {
              let fc = resolve_restoration_focus(
                base,
                None,
                Some(WorldSlots.close_btn_id()),
              )
              effects.push(ApplyFocus(fc))
              { ..base, active_focus_id: fc.target_id() }
            } else {
              base
            }
          None => base
        }
      }
    }
    WorldRowDeleted(world_id~) => {
      let deleted_idx = find_world_slot_index(model.world_slots, world_id)
      let remaining : Array[WorldSlotRow] = []
      for r in model.world_slots {
        if r.id != world_id {
          remaining.push(r)
        }
      }
      let next_active = if model.active_world_id == world_id {
        ""
      } else {
        model.active_world_id
      }
      let next_menu = match model.open_world_menu {
        Some(wm) if wm.world_id == world_id => None
        other => other
      }
      let next_renaming = if model.renaming_world_id == Some(world_id) {
        None
      } else {
        model.renaming_world_id
      }
      let next_stack = refresh_modal_stack_traps(
        model.modal_stack,
        remaining,
        next_renaming,
        model.recipe_tabs,
        model.recipe_snapshot,
        model.save_conflict,
        model.storage_quota.failed_save_world_id,
      )
      let updated : MenuModel = {
        ..model,
        world_slots: remaining,
        active_world_id: next_active,
        open_world_menu: next_menu,
        renaming_world_id: next_renaming,
        modal_stack: next_stack,
      }
      // If Delete confirmation dialog for this world is on top, close it with neighbor fallback!
      match updated.top_modal() {
        Some(top) if top.kind == ConfirmDeleteWorld(world_id) =>
          close_top_modal_internal(
            updated,
            effects,
            deleted_world_index=deleted_idx,
          )
        _ => {
          let lost_focus = match updated.active_focus_id {
            Some(af) =>
              !is_focus_target_available_in_stack(
                updated.modal_stack,
                updated.world_slots,
                updated.renaming_world_id,
                updated.recipe_tabs,
                updated.recipe_snapshot,
                updated.save_conflict,
                updated.storage_quota.failed_save_world_id,
                af,
              )
            None => false
          }
          if lost_focus || model.open_world_menu is Some(_) {
            let fc = resolve_restoration_focus(
              updated,
              None,
              Some(WorldSlots.close_btn_id()),
              deleted_world_index=deleted_idx,
            )
            effects.push(ApplyFocus(fc))
            { ..updated, active_focus_id: fc.target_id() }
          } else {
            updated
          }
        }
      }
    }
    BeginRenameWorld(world_id~, draft_name~) =>
      match find_world_slot(model.world_slots, world_id) {
        None => model
        Some(_) => {
          let input_id = "sc-rename-input-" + world_id
          let next_stack = refresh_modal_stack_traps(
            model.modal_stack,
            model.world_slots,
            Some(world_id),
            model.recipe_tabs,
            model.recipe_snapshot,
            model.save_conflict,
            model.storage_quota.failed_save_world_id,
          )
          effects.push(ApplyFocus(FocusElement(input_id)))
          {
            ..model,
            modal_stack: next_stack,
            open_world_menu: None,
            renaming_world_id: Some(world_id),
            rename_draft: draft_name,
            active_focus_id: Some(input_id),
          }
        }
      }
    UpdateRenameDraft(draft) => { ..model, rename_draft: draft }
    SubmitRenameWorld =>
      match model.renaming_world_id {
        None => model
        Some(wid) => {
          let trimmed = model.rename_draft.trim().to_owned()
          if trimmed.is_empty() {
            enqueue_toast_internal(
              model,
              "World name cannot be empty.",
              ToastWarning,
              DEFAULT_TOAST_DURATION_MS,
              Some("rename-empty"),
              effects,
            )
          } else {
            let req_id = model.next_request_id
            effects.push(
              RequestRenameWorld(
                world_id=wid,
                new_name=trimmed,
                request_id=req_id,
              ),
            )
            let next_stack = refresh_modal_stack_traps(
              model.modal_stack,
              model.world_slots,
              None,
              model.recipe_tabs,
              model.recipe_snapshot,
              model.save_conflict,
              model.storage_quota.failed_save_world_id,
            )
            let base : MenuModel = {
              ..model,
              modal_stack: next_stack,
              renaming_world_id: None,
              rename_draft: "",
              next_request_id: req_id + 1,
              inflight_rename_request_id: Some(req_id),
            }
            let fc = resolve_restoration_focus(
              base,
              Some(world_menu_trigger_id(wid)),
              Some(WorldSlots.close_btn_id()),
            )
            effects.push(ApplyFocus(fc))
            { ..base, active_focus_id: fc.target_id() }
          }
        }
      }
    CancelRenameWorld =>
      match model.renaming_world_id {
        None => model
        Some(wid) => {
          let next_stack = refresh_modal_stack_traps(
            model.modal_stack,
            model.world_slots,
            None,
            model.recipe_tabs,
            model.recipe_snapshot,
            model.save_conflict,
            model.storage_quota.failed_save_world_id,
          )
          let base : MenuModel = {
            ..model,
            modal_stack: next_stack,
            renaming_world_id: None,
            rename_draft: "",
          }
          let fc = resolve_restoration_focus(
            base,
            Some(world_menu_trigger_id(wid)),
            Some(WorldSlots.close_btn_id()),
          )
          effects.push(ApplyFocus(fc))
          { ..base, active_focus_id: fc.target_id() }
        }
      }
    SetStorageQuota(quota) => {
      let next_stack = refresh_modal_stack_traps(
        model.modal_stack,
        model.world_slots,
        model.renaming_world_id,
        model.recipe_tabs,
        model.recipe_snapshot,
        model.save_conflict,
        quota.failed_save_world_id,
      )
      { ..model, storage_quota: quota, modal_stack: next_stack }
    }
    RequestPersistenceClicked => {
      effects.push(RequestStoragePersistence)
      model
    }
    EnqueueToast(message~, level~, duration_ms~, dedupe_key~) =>
      enqueue_toast_internal(
        model,
        message,
        level,
        duration_ms,
        dedupe_key,
        effects,
      )
    DismissToast(id) => {
      let (next_toasts, next_seq) = with_kit_toast_queue(
        model.toasts,
        model.toast_max_visible,
        model.next_toast_seq,
        fn(q) { ignore(q.dismiss(id)) },
      )
      { ..model, toasts: next_toasts, next_toast_seq: next_seq }
    }
    PauseToast(id) => {
      let (next_toasts, next_seq) = with_kit_toast_queue(
        model.toasts,
        model.toast_max_visible,
        model.next_toast_seq,
        fn(q) { ignore(q.pause(id)) },
      )
      { ..model, toasts: next_toasts, next_toast_seq: next_seq }
    }
    ResumeToast(id) => {
      let (next_toasts, next_seq) = with_kit_toast_queue(
        model.toasts,
        model.toast_max_visible,
        model.next_toast_seq,
        fn(q) { ignore(q.resume_toast(id)) },
      )
      { ..model, toasts: next_toasts, next_toast_seq: next_seq }
    }
    TickToasts(elapsed_ms) => {
      let (next_toasts, next_seq) = with_kit_toast_queue(
        model.toasts,
        model.toast_max_visible,
        model.next_toast_seq,
        fn(q) { ignore(q.tick(elapsed_ms)) },
      )
      { ..model, toasts: next_toasts, next_toast_seq: next_seq }
    }
    SyncRecipeSnapshot(snap) => {
      let next_stack = refresh_modal_stack_traps(
        model.modal_stack,
        model.world_slots,
        model.renaming_world_id,
        model.recipe_tabs,
        snap,
        model.save_conflict,
        model.storage_quota.failed_save_world_id,
      )
      { ..model, recipe_snapshot: snap, modal_stack: next_stack }
    }
    SettingsFocusChanged(input_id~) => {
      let norm = match input_id {
        Some(s) if s.length() > 0 => Some(s)
        _ => None
      }
      { ..model, focused_settings_input: norm }
    }
    AdjustSetting(kind~, step_dir~) => {
      let next_cfg = adjust_host_setting(model.settings, kind, step_dir)
      effects.push(ApplyHostSettings(next_cfg))
      { ..model, settings: next_cfg }
    }
    SyncSettings(cfg) => { ..model, settings: cfg.clamped() }
    InventoryOverlayStateChanged(open~, focused_slot_id~) => {
      if open {
        effects.push(ClearHeldGameplayInput)
        let target = match focused_slot_id {
          Some(s) if !s.is_empty() => s
          _ => INVENTORY_SLOT_FALLBACK_ID
        }
        effects.push(ApplyFocus(FocusElement(target)))
        {
          ..model,
          inventory_overlay_open: true,
          inventory_focused_slot_id: Some(target),
          active_focus_id: Some(target),
          focused_settings_input: None,
        }
      } else {
        effects.push(CloseInventoryOverlay)
        let fc = RestoreFocus(
          preferred=Some(DEFAULT_FALLBACK_FOCUS_ID),
          fallback=DEFAULT_FALLBACK_FOCUS_ID,
        )
        effects.push(ApplyFocus(fc))
        {
          ..model,
          inventory_overlay_open: false,
          inventory_focused_slot_id: None,
          active_focus_id: fc.target_id(),
          focused_settings_input: None,
        }
      }
    }
    BeginSaveWorld(world_id~) => {
      let req_id = model.next_request_id
      effects.push(RequestSaveWorld(world_id~, request_id=req_id))
      {
        ..model,
        next_request_id: req_id + 1,
        inflight_save_request_id: Some(req_id),
      }
    }
    RequestQuitClicked(has_unsaved_edits~) =>
      if has_unsaved_edits {
        open_modal_internal(
          model,
          ConfirmDiscard,
          Some("sc-pause-quit"),
          Some(Pause.close_btn_id()),
          effects,
        )
      } else {
        effects.push(RequestQuitToTitle(discard_unsaved=false))
        model
      }
    ConfirmDiscardQuit => {
      effects.push(RequestQuitToTitle(discard_unsaved=true))
      close_top_modal_internal(model, effects)
    }
    AsyncStorageCompleted(request_id~, world_id~, outcome~) =>
      handle_async_storage_completed(
        model,
        request_id,
        world_id,
        outcome,
        effects,
      )
  }
  let final_model : MenuModel = {
    ..next_model,
    transition_count: model.transition_count + 1,
    last_effects: effects.copy(),
  }
  (final_model, effects)
}

///|
fn handle_async_storage_completed(
  model : MenuModel,
  request_id : Int32,
  world_id : String,
  outcome : AsyncStorageOutcome,
  effects : Array[MenuEffect],
) -> MenuModel {
  match outcome {
    SaveSucceeded(rev~) => {
      if model.inflight_save_request_id != Some(request_id) {
        return {
          ..model,
          stale_completions_ignored: model.stale_completions_ignored + 1,
        }
      }
      let next_slots : Array[WorldSlotRow] = []
      for s in model.world_slots {
        if s.id == world_id {
          next_slots.push({ ..s, rev, has_unsaved_edits: false })
        } else {
          next_slots.push(s)
        }
      }
      let cleared_failed = model.storage_quota.failed_save_world_id ==
        Some(world_id)
      let next_quota : StorageQuotaView = if cleared_failed {
        {
          ..model.storage_quota,
          failed_save_world_id: None,
          warning_message: None,
        }
      } else {
        model.storage_quota
      }
      let next_stack = refresh_modal_stack_traps(
        model.modal_stack,
        next_slots,
        model.renaming_world_id,
        model.recipe_tabs,
        model.recipe_snapshot,
        None,
        next_quota.failed_save_world_id,
      )
      let base : MenuModel = {
        ..model,
        world_slots: next_slots,
        storage_quota: next_quota,
        modal_stack: next_stack,
        inflight_save_request_id: None,
        save_conflict: None,
      }
      enqueue_toast_internal(
        base,
        "Saved world " + world_id + " (rev " + rev.to_string() + ").",
        ToastSuccess,
        DEFAULT_TOAST_DURATION_MS,
        Some("save-ok-" + world_id + "-" + rev.to_string()),
        effects,
      )
    }
    SaveConflict(expected_rev~, actual_rev~) => {
      if model.inflight_save_request_id != Some(request_id) {
        return {
          ..model,
          stale_completions_ignored: model.stale_completions_ignored + 1,
        }
      }
      let msg = "Save conflict on " +
        world_id +
        ": expected rev " +
        expected_rev.to_string() +
        ", found rev " +
        actual_rev.to_string() +
        ". In-memory edits preserved; reload or export."
      let conflict : SaveConflictNotice = {
        world_id,
        expected_rev,
        actual_rev,
        message: msg,
      }
      let next_stack = refresh_modal_stack_traps(
        model.modal_stack,
        model.world_slots,
        model.renaming_world_id,
        model.recipe_tabs,
        model.recipe_snapshot,
        Some(conflict),
        model.storage_quota.failed_save_world_id,
      )
      let base : MenuModel = {
        ..model,
        modal_stack: next_stack,
        inflight_save_request_id: None,
        save_conflict: Some(conflict),
      }
      enqueue_toast_internal(
        base,
        msg,
        ToastError,
        0,
        Some("save-conflict-" + world_id + "-" + actual_rev.to_string()),
        effects,
      )
    }
    SaveQuotaExceeded(detail~) => {
      if model.inflight_save_request_id != Some(request_id) {
        return {
          ..model,
          stale_completions_ignored: model.stale_completions_ignored + 1,
        }
      }
      let msg = "Storage quota exceeded while saving " +
        world_id +
        ": " +
        detail +
        " Export a backup file to preserve edits."
      let next_quota : StorageQuotaView = {
        ..model.storage_quota,
        warning_message: Some(msg),
        failed_save_world_id: Some(world_id),
      }
      let next_stack = refresh_modal_stack_traps(
        model.modal_stack,
        model.world_slots,
        model.renaming_world_id,
        model.recipe_tabs,
        model.recipe_snapshot,
        model.save_conflict,
        next_quota.failed_save_world_id,
      )
      let base : MenuModel = {
        ..model,
        storage_quota: next_quota,
        modal_stack: next_stack,
        inflight_save_request_id: None,
      }
      enqueue_toast_internal(
        base,
        msg,
        ToastError,
        0,
        Some("quota-" + world_id),
        effects,
      )
    }
    SaveFailed(detail~) => {
      if model.inflight_save_request_id != Some(request_id) {
        return {
          ..model,
          stale_completions_ignored: model.stale_completions_ignored + 1,
        }
      }
      let base = { ..model, inflight_save_request_id: None }
      enqueue_toast_internal(
        base,
        "Save failed for " + world_id + ": " + detail,
        ToastError,
        DEFAULT_TOAST_DURATION_MS,
        None,
        effects,
      )
    }
    LoadSucceeded(rev~) => {
      if model.inflight_load_request_id != Some(request_id) {
        return {
          ..model,
          stale_completions_ignored: model.stale_completions_ignored + 1,
        }
      }
      let next_slots : Array[WorldSlotRow] = []
      for s in model.world_slots {
        if s.id == world_id {
          next_slots.push({ ..s, rev, is_active: true, has_unsaved_edits: false })
        } else {
          next_slots.push({ ..s, is_active: false })
        }
      }
      // Switching or reloading worlds replaces in-memory edits, so clear stale quota-failure recovery (`SCJ-009`)
      let next_quota : StorageQuotaView = match
        model.storage_quota.failed_save_world_id {
        Some(_) =>
          {
            ..model.storage_quota,
            failed_save_world_id: None,
            warning_message: None,
          }
        None => model.storage_quota
      }
      let next_stack = refresh_modal_stack_traps(
        model.modal_stack,
        next_slots,
        model.renaming_world_id,
        model.recipe_tabs,
        model.recipe_snapshot,
        None,
        next_quota.failed_save_world_id,
      )
      let base_loaded : MenuModel = {
        ..model,
        world_slots: next_slots,
        active_world_id: world_id,
        storage_quota: next_quota,
        modal_stack: next_stack,
        inflight_load_request_id: None,
        save_conflict: None,
      }
      let base : MenuModel = match model.active_focus_id {
        Some(af) =>
          if !is_focus_target_available_in_stack(
              base_loaded.modal_stack,
              base_loaded.world_slots,
              base_loaded.renaming_world_id,
              base_loaded.recipe_tabs,
              base_loaded.recipe_snapshot,
              base_loaded.save_conflict,
              base_loaded.storage_quota.failed_save_world_id,
              af,
            ) {
            let fc = resolve_restoration_focus(
              base_loaded,
              None,
              Some(WorldSlots.close_btn_id()),
            )
            effects.push(ApplyFocus(fc))
            { ..base_loaded, active_focus_id: fc.target_id() }
          } else {
            base_loaded
          }
        None => base_loaded
      }
      enqueue_toast_internal(
        base,
        "Loaded world " + world_id + " (rev " + rev.to_string() + ").",
        ToastSuccess,
        DEFAULT_TOAST_DURATION_MS,
        Some("load-ok-" + world_id + "-" + rev.to_string()),
        effects,
      )
    }
    LoadFailed(detail~) => {
      if model.inflight_load_request_id != Some(request_id) {
        return {
          ..model,
          stale_completions_ignored: model.stale_completions_ignored + 1,
        }
      }
      let base = { ..model, inflight_load_request_id: None }
      enqueue_toast_internal(
        base,
        "Could not load world " + world_id + ": " + detail,
        ToastError,
        DEFAULT_TOAST_DURATION_MS,
        None,
        effects,
      )
    }
    ExportSucceeded(filename~) => {
      if model.inflight_export_request_id != Some(request_id) {
        return {
          ..model,
          stale_completions_ignored: model.stale_completions_ignored + 1,
        }
      }
      let base = { ..model, inflight_export_request_id: None }
      enqueue_toast_internal(
        base,
        "Exported backup " + filename,
        ToastSuccess,
        DEFAULT_TOAST_DURATION_MS,
        Some("export-ok-" + filename),
        effects,
      )
    }
    ExportFailed(detail~) => {
      if model.inflight_export_request_id != Some(request_id) {
        return {
          ..model,
          stale_completions_ignored: model.stale_completions_ignored + 1,
        }
      }
      let base = { ..model, inflight_export_request_id: None }
      enqueue_toast_internal(
        base,
        "Export failed: " + detail,
        ToastError,
        DEFAULT_TOAST_DURATION_MS,
        None,
        effects,
      )
    }
    RenameSucceeded(new_name~) => {
      if model.inflight_rename_request_id != Some(request_id) {
        return {
          ..model,
          stale_completions_ignored: model.stale_completions_ignored + 1,
        }
      }
      let next_slots : Array[WorldSlotRow] = []
      for s in model.world_slots {
        if s.id == world_id {
          next_slots.push({ ..s, name: new_name })
        } else {
          next_slots.push(s)
        }
      }
      let base : MenuModel = {
        ..model,
        world_slots: next_slots,
        inflight_rename_request_id: None,
      }
      enqueue_toast_internal(
        base,
        "Renamed world to " + new_name,
        ToastSuccess,
        DEFAULT_TOAST_DURATION_MS,
        None,
        effects,
      )
    }
    RenameFailed(detail~) => {
      if model.inflight_rename_request_id != Some(request_id) {
        return {
          ..model,
          stale_completions_ignored: model.stale_completions_ignored + 1,
        }
      }
      let base = { ..model, inflight_rename_request_id: None }
      enqueue_toast_internal(
        base,
        "Rename failed: " + detail,
        ToastError,
        DEFAULT_TOAST_DURATION_MS,
        None,
        effects,
      )
    }
    DeleteSucceeded => {
      if model.inflight_delete_request_id != Some(request_id) {
        return {
          ..model,
          stale_completions_ignored: model.stale_completions_ignored + 1,
        }
      }
      let deleted_idx = find_world_slot_index(model.world_slots, world_id)
      let remaining : Array[WorldSlotRow] = []
      for r in model.world_slots {
        if r.id != world_id {
          remaining.push(r)
        }
      }
      let next_stack = refresh_modal_stack_traps(
        model.modal_stack,
        remaining,
        None,
        model.recipe_tabs,
        model.recipe_snapshot,
        model.save_conflict,
        model.storage_quota.failed_save_world_id,
      )
      let base : MenuModel = {
        ..model,
        world_slots: remaining,
        active_world_id: if model.active_world_id == world_id {
          ""
        } else {
          model.active_world_id
        },
        open_world_menu: None,
        inflight_delete_request_id: None,
        modal_stack: next_stack,
      }
      let after_close = match base.top_modal() {
        Some(top) if top.kind == ConfirmDeleteWorld(world_id) =>
          close_top_modal_internal(
            base,
            effects,
            deleted_world_index=deleted_idx,
          )
        _ => base
      }
      enqueue_toast_internal(
        after_close,
        "Deleted saved world " + world_id + ".",
        ToastInfo,
        DEFAULT_TOAST_DURATION_MS,
        Some("delete-ok-" + world_id),
        effects,
      )
    }
    DeleteFailed(detail~) => {
      if model.inflight_delete_request_id != Some(request_id) {
        return {
          ..model,
          stale_completions_ignored: model.stale_completions_ignored + 1,
        }
      }
      let base = { ..model, inflight_delete_request_id: None }
      enqueue_toast_internal(
        base,
        "Delete failed: " + detail,
        ToastError,
        DEFAULT_TOAST_DURATION_MS,
        None,
        effects,
      )
    }
    PersistenceResult(status) => {
      let next_quota : StorageQuotaView = {
        ..model.storage_quota,
        persistence: status,
      }
      let base = { ..model, storage_quota: next_quota }
      match status {
        PersistenceGranted =>
          enqueue_toast_internal(
            base,
            "Persistent browser storage granted.",
            ToastSuccess,
            DEFAULT_TOAST_DURATION_MS,
            Some("persist-granted"),
            effects,
          )
        PersistenceDenied =>
          enqueue_toast_internal(
            base,
            "Persistent storage denied; saves remain available.",
            ToastWarning,
            DEFAULT_TOAST_DURATION_MS,
            Some("persist-denied"),
            effects,
          )
        PersistenceUnavailable(reason) =>
          enqueue_toast_internal(
            base,
            "Storage persistence unavailable: " + reason,
            ToastInfo,
            DEFAULT_TOAST_DURATION_MS,
            Some("persist-unavailable"),
            effects,
          )
        PersistenceUnknown => base
      }
    }
  }
}

///|
/// Translates a `MenuEffect` into a Jenevelle `@jweb.Command[MenuMsg]`, invoking
/// `on_effect` once per emitted effect (`SCJ-018`).
pub fn effect_to_command(
  eff : MenuEffect,
  on_effect : (MenuEffect) -> Unit,
) -> @jweb.Command[MenuMsg] {
  let cmd_key = match eff {
    ClearHeldGameplayInput => "clear-held-input"
    SetBackgroundInert(_) => "inert"
    ApplyFocus(_) => "focus"
    RequestSaveWorld(..) => "save"
    RequestLoadWorld(..) => "load"
    RequestExportWorld(..) => "export"
    RequestRenameWorld(..) => "rename"
    RequestDeleteWorld(..) => "delete"
    RequestStoragePersistence => "persist"
    RequestRefreshWorldSlots => "refresh-slots"
    RequestQuitToTitle(_) => "quit-title"
    ApplyHostSettings(_) => "apply-host-settings"
    ResumeGameplay => "resume-gameplay"
    CloseInventoryOverlay => "close-inv"
    ActivateInventorySlot(_) => "activate-inv-slot"
    AnnounceToast(..) => "toast"
  }
  let notify_cmd = @jweb.Command::perform_scoped(
    "sc-menu",
    cmd_key,
    @jweb.Latest,
    fn(_dispatch) {
      on_effect(eff)
      @jweb.AbortHandle::noop()
    },
  )
  match eff {
    ApplyFocus(fc) =>
      match fc.target_id() {
        Some(ref_id) =>
          @jweb.Command::batch([notify_cmd, @jweb.Command::focus(ref_id)])
        None => notify_cmd
      }
    _ => notify_cmd
  }
}

///|
/// TEA `update` function directly compatible with `@jweb.Runtime::mount` and `@jweb.TestHarness::mount` (`SCJ-018`, `SCJ-019`).
pub fn update_menu_tea(
  model : MenuModel,
  msg : MenuMsg,
) -> (MenuModel, Array[@jweb.Command[MenuMsg]]) {
  let (next_model, effects) = update_menu_pure(model, msg)
  let cmds : Array[@jweb.Command[MenuMsg]] = []
  for eff in effects {
    match eff {
      ApplyFocus(fc) =>
        match fc.target_id() {
          Some(ref_id) => cmds.push(@jweb.Command::focus(ref_id))
          None => ()
        }
      _ => ()
    }
  }
  (next_model, cmds)
}

///|
fn escape_key_payload() -> @jweb.KeyPayload {
  {
    key: "Escape",
    code: "Escape",
    ctrl: false,
    alt: false,
    shift: false,
    meta: false,
    repeat: false,
    composing: false,
  }
}

///|
/// Scoped Jenevelle TEA subscriptions for modal holds and Escape handling (`SCJ-011`, `SCJ-018`).
pub fn menu_subscriptions(model : MenuModel) -> Array[@jweb.SubSpec[MenuMsg]] {
  let subs : Array[@jweb.SubSpec[MenuMsg]] = []
  match model.top_modal() {
    Some(top) => {
      subs.push(
        @jweb.sub_modal_hold("sc-modal-hold-" + top.dialog.id, top.dialog.id),
      )
      match model.open_world_menu {
        Some(wm) =>
          subs.push(
            @jweb.sub_shortcut(
              "sc-menu-escape-" + wm.world_id,
              "Escape",
              WorldMenuKeyDown(escape_key_payload(), now_ms=0.0),
              while_modal=true,
            ),
          )
        None =>
          subs.push(
            @jweb.sub_shortcut(
              "sc-dialog-escape-" + top.dialog.id,
              "Escape",
              ModalKeyDown(
                escape_key_payload(),
                active_element_id=model.active_focus_id,
              ),
              while_modal=true,
            ),
          )
      }
    }
    None =>
      if !model.inventory_overlay_open {
        subs.push(
          @jweb.sub_shortcut(
            "sc-pause-shortcut",
            "Escape",
            OpenModal(
              kind=Pause,
              opener_ref=Some(DEFAULT_FALLBACK_FOCUS_ID),
              fallback_ref=Some(DEFAULT_FALLBACK_FOCUS_ID),
            ),
            while_modal=false,
          ),
        )
      }
  }
  subs
}

///|
/// Replays a message sequence purely from `init_model` and returns the final
/// `MenuModel` plus the exact ordered `Array[MenuEffect]` (`SCJ-019`).
pub fn replay_menu_sequence(
  init_model : MenuModel,
  messages : Array[MenuMsg],
) -> (MenuModel, Array[MenuEffect]) {
  let mut cur = init_model
  let all_effects : Array[MenuEffect] = []
  for msg in messages {
    let (next_m, effs) = update_menu_pure(cur, msg)
    cur = next_m
    for e in effs {
      all_effects.push(e)
    }
  }
  (cur, all_effects)
}

///|
/// Formats a byte count cleanly in KiB / MiB for quota display (`SCJ-009`).
pub fn format_bytes_label(bytes : Int64) -> String {
  if bytes < 0L {
    return "0 B"
  }
  let mib = 1048576L
  let kib = 1024L
  if bytes >= mib {
    let whole = bytes / mib
    let tenths = bytes % mib * 10L / mib
    whole.to_string() + "." + tenths.to_string() + " MiB"
  } else if bytes >= kib {
    let whole = bytes / kib
    whole.to_string() + " KiB"
  } else {
    bytes.to_string() + " B"
  }
}

///|
fn render_storage_quota_vnode(
  quota : StorageQuotaView,
) -> @jweb.VNode[MenuMsg] {
  let usage_line = if quota.estimate_available {
    "Storage: " +
    format_bytes_label(quota.usage_bytes) +
    " used / " +
    format_bytes_label(quota.quota_bytes) +
    " quota (" +
    format_bytes_label(quota.available_bytes) +
    " available)"
  } else {
    "Storage quota estimate unavailable in this browser."
  }
  let persist_line = match quota.persistence {
    PersistenceUnknown => "Persistence: Not requested"
    PersistenceGranted => "Persistence: Granted (durable)"
    PersistenceDenied => "Persistence: Denied (best-effort saves active)"
    PersistenceUnavailable(reason) => "Persistence: Unavailable (" + reason + ")"
  }
  let children : Array[@jweb.VNode[MenuMsg]] = [
    @jweb.vel("div", attrs=[("class", "sc-quota-summary")], children=[
      @jweb.vel("p", attrs=[("class", "sc-quota-line")], children=[
        @jweb.vtext(usage_line),
      ]),
      @jweb.vel("p", attrs=[("class", "sc-quota-line")], children=[
        @jweb.vtext(persist_line),
      ]),
    ]),
    @jweb.vel(
      "button",
      attrs=[
        ("id", "sc-worlds-request-persist"),
        ("type", "button"),
        ("class", "sc-btn sc-btn--secondary"),
      ],
      ref_id=Some("sc-worlds-request-persist"),
      handlers=[
        @jweb.on_event("click", fn(_) { Some(RequestPersistenceClicked) }),
      ],
      children=[@jweb.vtext("Request Persistent Storage")],
    ),
  ]
  match quota.warning_message {
    Some(warn) =>
      children.push(
        @jweb.vel(
          "p",
          attrs=[("class", "sc-quota-warning"), ("role", "alert")],
          children=[@jweb.vtext(warn)],
        ),
      )
    None => ()
  }
  match quota.failed_save_world_id {
    Some(failed_wid) =>
      children.push(
        @jweb.vel(
          "button",
          key=Some("sc-quota-export-backup"),
          attrs=[
            ("id", "sc-quota-export-backup"),
            ("type", "button"),
            ("class", "sc-btn sc-btn--primary sc-quota-export-btn"),
            ("data-failed-world-id", failed_wid),
          ],
          ref_id=Some("sc-quota-export-backup"),
          handlers=[
            @jweb.on_event("click", fn(_) {
              Some(ExportQuotaBackupClicked(world_id=failed_wid))
            }),
          ],
          children=[@jweb.vtext("Export World Backup (.slnbk)")],
        ),
      )
    None => ()
  }
  @jweb.vel(
    "div",
    attrs=[
      ("id", "sc-storage-quota-bar"),
      ("class", "sc-quota-bar"),
      ("data-estimate-available", if quota.estimate_available { "true" } else { "false" }),
    ],
    children~,
  )
}

///|
fn render_world_action_menu_vnode(
  wm : WorldActionMenuState,
) -> @jweb.VNode[MenuMsg] {
  let menu_attrs = wm.menu.menu_attrs()
  menu_attrs.push(("class", "sc-menu-list"))
  menu_attrs.push(("aria-labelledby", wm.trigger_id))
  let item_nodes : Array[@jweb.VNode[MenuMsg]] = []
  for i = 0; i < wm.menu.items.length(); i = i + 1 {
    let item = wm.menu.items[i]
    let attrs = wm.menu.item_attrs(i)
    let is_active = i == wm.menu.active_index
    let cls = "sc-menu-item" +
      (if is_active { " is-active" } else { "" }) +
      (if item.disabled { " is-disabled" } else { "" })
    attrs.push(("class", cls))
    attrs.push(("type", "button"))
    let item_handlers : Array[@jweb.EventHandler[MenuMsg]] = []
    if !item.disabled {
      match parse_world_action_from_item_id(wm.world_id, item.id) {
        Some(act) =>
          item_handlers.push(
            @jweb.on_event("click", fn(_) {
              Some(ActivateWorldMenuItem(world_id=wm.world_id, action=act))
            }),
          )
        None => ()
      }
    }
    item_nodes.push(
      @jweb.vel(
        "button",
        key=Some(item.id),
        attrs~,
        ref_id=Some(item.id),
        handlers=item_handlers,
        children=[@jweb.vtext(item.label)],
      ),
    )
  }
  @jweb.vel(
    "div",
    key=Some(wm.menu.id),
    attrs=menu_attrs,
    ref_id=Some(wm.menu.id),
    children=item_nodes,
  )
}

///|
fn render_world_slots_body(model : MenuModel) -> Array[@jweb.VNode[MenuMsg]] {
  let out : Array[@jweb.VNode[MenuMsg]] = []
  match model.save_conflict {
    Some(conflict) =>
      out.push(
        @jweb.vel(
          "div",
          key=Some("sc-conflict-banner"),
          attrs=[
            ("id", "sc-save-conflict-banner"),
            ("class", "sc-conflict-banner"),
            ("role", "alert"),
          ],
          children=[
            @jweb.vel("p", attrs=[("class", "sc-conflict-text")], children=[
              @jweb.vtext(conflict.message),
            ]),
            @jweb.vel("div", attrs=[("class", "sc-conflict-actions")], children=[
              @jweb.vel(
                "button",
                attrs=[
                  ("id", "sc-conflict-reload"),
                  ("type", "button"),
                  ("class", "sc-btn sc-btn--secondary"),
                ],
                ref_id=Some("sc-conflict-reload"),
                handlers=[
                  @jweb.on_event("click", fn(_) {
                    Some(
                      OpenWorldMenu(
                        world_id=conflict.world_id,
                        trigger_id=world_menu_trigger_id(conflict.world_id),
                      ),
                    )
                  }),
                ],
                children=[@jweb.vtext("Reload Latest")],
              ),
              @jweb.vel(
                "button",
                attrs=[
                  ("id", "sc-conflict-export"),
                  ("type", "button"),
                  ("class", "sc-btn sc-btn--primary"),
                ],
                ref_id=Some("sc-conflict-export"),
                handlers=[
                  @jweb.on_event("click", fn(_) {
                    Some(BeginSaveWorld(world_id=conflict.world_id))
                  }),
                ],
                children=[@jweb.vtext("Export In-Memory Edits")],
              ),
            ]),
          ],
        ),
      )
    None => ()
  }
  out.push(render_storage_quota_vnode(model.storage_quota))
  if model.world_slots.is_empty() {
    out.push(
      @jweb.vel("p", attrs=[("class", "mbt-worlds-empty")], children=[
        @jweb.vtext("No saved browser worlds yet."),
      ]),
    )
  } else {
    let rows : Array[@jweb.VNode[MenuMsg]] = []
    for row in model.world_slots {
      let trig_id = world_menu_trigger_id(row.id)
      let menu_open_here = match model.open_world_menu {
        Some(wm) => wm.world_id == row.id && wm.menu.open
        None => false
      }
      let row_cls = "mbt-world-row" +
        (if row.is_active { " is-active" } else { "" })
      let meta_summary = "Seed " +
        row.seed +
        " · " +
        row.mode +
        " · " +
        row.difficulty +
        " · rev " +
        row.rev.to_string() +
        " · edits " +
        row.voxel_edits.to_string()
      let row_children : Array[@jweb.VNode[MenuMsg]] = [
        @jweb.vel("div", attrs=[("class", "mbt-world-meta")], children=[
          @jweb.vel("strong", children=[@jweb.vtext(row.name)]),
          @jweb.vel("span", children=[@jweb.vtext(meta_summary)]),
        ]),
        @jweb.vel("div", attrs=[("class", "mbt-world-actions sc-menu-anchor")], children=[
          @jweb.vel(
            "button",
            attrs=[
              ("id", trig_id),
              ("type", "button"),
              ("class", "mbt-btn-mini sc-menu-trigger"),
              ("aria-haspopup", "menu"),
              ("aria-expanded", if menu_open_here { "true" } else { "false" }),
              ("aria-controls", world_menu_id(row.id)),
              ("aria-label", "Actions for " + row.name),
            ],
            ref_id=Some(trig_id),
            handlers=[
              @jweb.on_event("click", fn(_) {
                Some(OpenWorldMenu(world_id=row.id, trigger_id=trig_id))
              }),
              @jweb.on_event("keydown", fn(ev) {
                match ev {
                  @jweb.Key(kp) =>
                    if !menu_open_here &&
                      !kp.repeat &&
                      (kp.key == "ArrowDown" ||
                      kp.key == "Enter" ||
                      is_space_key(kp)) {
                      Some(OpenWorldMenu(world_id=row.id, trigger_id=trig_id))
                    } else {
                      None
                    }
                  _ => None
                }
              }),
            ],
            children=[@jweb.vtext("Actions")],
          ),
        ]),
      ]
      match model.open_world_menu {
        Some(wm) if wm.world_id == row.id && wm.menu.open =>
          row_children.push(render_world_action_menu_vnode(wm))
        _ => ()
      }
      if model.renaming_world_id == Some(row.id) {
        let inp_id = "sc-rename-input-" + row.id
        let sub_id = "sc-rename-submit-" + row.id
        let can_id = "sc-rename-cancel-" + row.id
        row_children.push(
          @jweb.vel(
            "div",
            key=Some("rename-" + row.id),
            attrs=[("class", "sc-rename-row")],
            children=[
              @jweb.vel(
                "input",
                attrs=[
                  ("id", inp_id),
                  ("type", "text"),
                  ("class", "mbt-outpost-input sc-rename-input"),
                  ("aria-label", "New name for " + row.name),
                  ("value", model.rename_draft),
                ],
                props=[@jweb.StrProp("value", model.rename_draft)],
                ref_id=Some(inp_id),
                handlers=[
                  @jweb.on_event("input", fn(ev) {
                    match ev {
                      @jweb.Input(ip) => Some(UpdateRenameDraft(ip.value))
                      _ => None
                    }
                  }),
                ],
              ),
              @jweb.vel(
                "button",
                attrs=[
                  ("id", sub_id),
                  ("type", "button"),
                  ("class", "mbt-btn-mini"),
                ],
                ref_id=Some(sub_id),
                handlers=[
                  @jweb.on_event("click", fn(_) { Some(SubmitRenameWorld) }),
                ],
                children=[@jweb.vtext("Save Name")],
              ),
              @jweb.vel(
                "button",
                attrs=[
                  ("id", can_id),
                  ("type", "button"),
                  ("class", "mbt-btn-mini"),
                ],
                ref_id=Some(can_id),
                handlers=[
                  @jweb.on_event("click", fn(_) { Some(CancelRenameWorld) }),
                ],
                children=[@jweb.vtext("Cancel")],
              ),
            ],
          ),
        )
      }
      rows.push(
        @jweb.vel(
          "li",
          key=Some("world-row-" + row.id),
          attrs=[("class", row_cls), ("data-world-id", row.id)],
          children=row_children,
        ),
      )
    }
    out.push(
      @jweb.vel(
        "ul",
        attrs=[
          ("id", "sc-world-slots-list"),
          ("class", "mbt-worlds-items"),
          ("aria-label", "Saved Worlds"),
        ],
        children=rows,
      ),
    )
  }
  out
}

///|
fn pattern_cols_class(width : Int32) -> String {
  if width <= 1 {
    "mbt-journal-pattern mbt-journal-pattern--cols-1"
  } else if width == 2 {
    "mbt-journal-pattern mbt-journal-pattern--cols-2"
  } else {
    "mbt-journal-pattern mbt-journal-pattern--cols-3"
  }
}

///|
fn render_recipe_entry_list(
  entries : Array[RecipeEntryView],
  selected_id : String,
) -> Array[@jweb.VNode[MenuMsg]] {
  let active_id = if selected_id.is_empty() && !entries.is_empty() {
    entries[0].id
  } else {
    selected_id
  }
  let mut selected_entry : RecipeEntryView? = None
  let btns : Array[@jweb.VNode[MenuMsg]] = []
  for entry in entries {
    let is_sel = entry.id == active_id
    if is_sel {
      selected_entry = Some(entry)
    }
    let cls = "mbt-journal-btn" +
      (if entry.craftable { " is-ready" } else { "" }) +
      (if is_sel { " is-selected" } else { "" })
    let rid = entry.id
    btns.push(
      @jweb.vel(
        "button",
        key=Some("recipe-btn-" + rid),
        attrs=[
          ("id", "sc-recipe-entry-" + rid),
          ("type", "button"),
          ("class", cls),
          ("aria-pressed", if is_sel { "true" } else { "false" }),
          ("data-recipe-id", rid),
        ],
        ref_id=Some("sc-recipe-entry-" + rid),
        handlers=[@jweb.on_event("click", fn(_) { Some(SelectRecipeEntry(rid)) })],
        children=[@jweb.vtext(entry.output_name)],
      ),
    )
  }
  if selected_entry is None && !entries.is_empty() {
    selected_entry = Some(entries[0])
  }
  let out : Array[@jweb.VNode[MenuMsg]] = [
    @jweb.vel("div", attrs=[("class", "mbt-journal-list")], children=btns),
  ]
  match selected_entry {
    Some(ins) => {
      let title_text = if ins.output_count > 1 {
        ins.output_name + " x" + ins.output_count.to_string()
      } else {
        ins.output_name
      }
      let status_node = if ins.craftable {
        @jweb.vel("span", attrs=[("class", "mbt-journal-ready")], children=[
          @jweb.vtext("Ready"),
        ])
      } else {
        let missing_buf = StringBuilder()
        missing_buf.write_string("Missing: ")
        for i = 0; i < ins.missing_labels.length(); i = i + 1 {
          if i > 0 {
            missing_buf.write_string(", ")
          }
          missing_buf.write_string(ins.missing_labels[i])
        }
        @jweb.vel("span", attrs=[("class", "mbt-journal-missing")], children=[
          @jweb.vtext(missing_buf.to_string()),
        ])
      }
      let cell_nodes : Array[@jweb.VNode[MenuMsg]] = []
      for i = 0; i < ins.pattern_labels.length(); i = i + 1 {
        let lbl = ins.pattern_labels[i]
        if lbl.is_empty() {
          cell_nodes.push(
            @jweb.vel(
              "span",
              key=Some("cell-" + i.to_string()),
              attrs=[("class", "mbt-journal-cell is-empty")],
              children=[@jweb.vtext("·")],
            ),
          )
        } else {
          cell_nodes.push(
            @jweb.vel(
              "span",
              key=Some("cell-" + i.to_string()),
              attrs=[("class", "mbt-journal-cell")],
              children=[@jweb.vtext(lbl)],
            ),
          )
        }
      }
      out.push(
        @jweb.vel("div", attrs=[("class", "mbt-journal-detail")], children=[
          @jweb.vel("div", attrs=[("class", "sc-recipe-detail-head")], children=[
            @jweb.vel("strong", children=[@jweb.vtext(title_text)]),
            @jweb.vtext(" · "),
            @jweb.vel("span", attrs=[("class", "sc-recipe-category")], children=[
              @jweb.vtext(ins.category_note),
            ]),
            @jweb.vtext(" · "),
            status_node,
          ]),
          @jweb.vel(
            "div",
            attrs=[
              ("class", pattern_cols_class(ins.width)),
              ("data-shapeless", if ins.shapeless { "true" } else { "false" }),
            ],
            children=cell_nodes,
          ),
        ]),
      )
    }
    None => ()
  }
  out
}

///|
fn render_furnace_guide_panel(
  guide : FurnaceGuideView,
) -> Array[@jweb.VNode[MenuMsg]] {
  let rows : Array[@jweb.VNode[MenuMsg]] = []
  for i = 0; i < guide.entries.length(); i = i + 1 {
    let e = guide.entries[i]
    let cls = "sc-furnace-row" + (if e.active { " is-active" } else { "" })
    rows.push(
      @jweb.vel(
        "li",
        key=Some("furnace-recipe-" + i.to_string()),
        attrs=[("class", cls)],
        children=[
          @jweb.vel("strong", children=[@jweb.vtext(e.input_name)]),
          @jweb.vtext(" -> "),
          @jweb.vel("span", children=[@jweb.vtext(e.output_name)]),
          @jweb.vtext(" · "),
          @jweb.vel("span", attrs=[("class", "sc-furnace-note")], children=[
            @jweb.vtext(e.note),
          ]),
        ],
      ),
    )
  }
  [
    @jweb.vel("div", attrs=[("class", "mbt-journal-detail")], children=[
      @jweb.vel("p", children=[
        @jweb.vel("strong", children=[@jweb.vtext(guide.active_title)]),
        @jweb.vtext(" — "),
        @jweb.vtext(guide.hint),
      ]),
      @jweb.vel("p", attrs=[("class", "sc-furnace-next")], children=[
        @jweb.vtext("Next input: "),
        @jweb.vel("strong", children=[@jweb.vtext(guide.next_input_name)]),
        @jweb.vtext(" -> Output: "),
        @jweb.vel("strong", children=[@jweb.vtext(guide.expected_output_name)]),
      ]),
    ]),
    @jweb.vel("ul", attrs=[("class", "sc-furnace-list")], children=rows),
  ]
}

///|
/// Renders the Recipe Journal with `@kit.TabsState` (`SCJ-013`, `SCJ-017`).
pub fn view_recipe_journal(
  model : MenuModel,
  handle_keys~ : Bool = true,
) -> @jweb.VNode[MenuMsg] {
  let tabs = model.recipe_tabs
  let tablist_attrs = tabs.tablist_attrs()
  tablist_attrs.push(("class", "sc-tablist"))
  tablist_attrs.push(("aria-label", "Recipe Journal Sections"))
  let tab_buttons : Array[@jweb.VNode[MenuMsg]] = []
  for i = 0; i < tabs.tabs.length(); i = i + 1 {
    let tab = tabs.tabs[i]
    let attrs = tabs.tab_attrs(i)
    let is_sel = i == tabs.selected_index
    let is_foc = i == tabs.focused_index
    let cls = "sc-tab" +
      (if is_sel { " is-selected" } else { "" }) +
      (if is_foc { " is-focused" } else { "" })
    attrs.push(("class", cls))
    attrs.push(("type", "button"))
    let idx = i
    let tab_handlers : Array[@jweb.EventHandler[MenuMsg]] = [
      @jweb.on_event("click", fn(_) { Some(SelectRecipeTab(idx)) }),
    ]
    if handle_keys {
      tab_handlers.push(
        @jweb.on_event("keydown", fn(ev) {
          match ev {
            @jweb.Key(kp) => Some(RecipeTabsKeyDown(kp))
            _ => None
          }
        }),
      )
    }
    tab_buttons.push(
      @jweb.vel(
        "button",
        key=Some(tab.id),
        attrs~,
        ref_id=Some(tab.id),
        handlers=tab_handlers,
        children=[@jweb.vtext(tab.label)],
      ),
    )
  }
  let panels : Array[@jweb.VNode[MenuMsg]] = []
  for i = 0; i < tabs.tabs.length(); i = i + 1 {
    let tab = tabs.tabs[i]
    let attrs = tabs.panel_attrs(i)
    let is_sel = i == tabs.selected_index
    attrs.push(
      ("class", "sc-tab-panel" + (if !is_sel { " hidden" } else { "" })),
    )
    let panel_children = match RecipeTabSection::from_index(i) {
      InventorySection =>
        render_recipe_entry_list(
          model.recipe_snapshot.inventory_recipes,
          model.selected_recipe_id,
        )
      CraftingTableSection =>
        render_recipe_entry_list(
          model.recipe_snapshot.table_recipes,
          model.selected_recipe_id,
        )
      FurnaceSection =>
        render_furnace_guide_panel(model.recipe_snapshot.furnace_guide)
      SurvivalGuideSection =>
        render_recipe_entry_list(
          model.recipe_snapshot.survival_entries,
          model.selected_recipe_id,
        )
    }
    panels.push(
      @jweb.vel(
        "section",
        key=Some(tab.panel_id),
        attrs~,
        ref_id=Some(tab.panel_id),
        children=panel_children,
      ),
    )
  }
  @jweb.vel(
    "div",
    attrs=[("id", "sc-recipe-journal"), ("class", "mbt-journal sc-tabs")],
    children=[
      @jweb.vel("div", attrs=tablist_attrs, children=tab_buttons),
      @jweb.vel("div", attrs=[("class", "sc-tab-panels")], children=panels),
    ],
  )
}

///|
fn render_dialog_body(
  model : MenuModel,
  kind : ModalKind,
) -> Array[@jweb.VNode[MenuMsg]] {
  match kind {
    Pause =>
      [
        @jweb.vel("div", attrs=[("class", "sc-dialog-actions")], children=[
          @jweb.vel(
            "button",
            attrs=[
              ("id", "sc-pause-resume"),
              ("type", "button"),
              ("class", "sc-btn sc-btn--primary"),
            ],
            ref_id=Some("sc-pause-resume"),
            handlers=[@jweb.on_event("click", fn(_) { Some(CloseTopModal) })],
            children=[@jweb.vtext("Resume World")],
          ),
          @jweb.vel(
            "button",
            attrs=[
              ("id", "sc-pause-save"),
              ("type", "button"),
              ("class", "sc-btn sc-btn--secondary"),
            ],
            ref_id=Some("sc-pause-save"),
            handlers=[
              @jweb.on_event("click", fn(_) {
                Some(BeginSaveWorld(world_id=model.active_world_id))
              }),
            ],
            children=[@jweb.vtext("Save World")],
          ),
          @jweb.vel(
            "button",
            attrs=[
              ("id", "sc-pause-worlds"),
              ("type", "button"),
              ("class", "sc-btn sc-btn--secondary"),
            ],
            ref_id=Some("sc-pause-worlds"),
            handlers=[
              @jweb.on_event("click", fn(_) {
                Some(
                  OpenModal(
                    kind=WorldSlots,
                    opener_ref=Some("sc-pause-worlds"),
                    fallback_ref=Some("sc-pause-resume"),
                  ),
                )
              }),
            ],
            children=[@jweb.vtext("World Slots")],
          ),
          @jweb.vel(
            "button",
            attrs=[
              ("id", "sc-pause-settings"),
              ("type", "button"),
              ("class", "sc-btn sc-btn--secondary"),
            ],
            ref_id=Some("sc-pause-settings"),
            handlers=[
              @jweb.on_event("click", fn(_) {
                Some(
                  OpenModal(
                    kind=Settings,
                    opener_ref=Some("sc-pause-settings"),
                    fallback_ref=Some("sc-pause-resume"),
                  ),
                )
              }),
            ],
            children=[@jweb.vtext("Settings")],
          ),
          @jweb.vel(
            "button",
            attrs=[
              ("id", "sc-pause-recipes"),
              ("type", "button"),
              ("class", "sc-btn sc-btn--secondary"),
            ],
            ref_id=Some("sc-pause-recipes"),
            handlers=[
              @jweb.on_event("click", fn(_) {
                Some(
                  OpenModal(
                    kind=RecipeJournal,
                    opener_ref=Some("sc-pause-recipes"),
                    fallback_ref=Some("sc-pause-resume"),
                  ),
                )
              }),
            ],
            children=[@jweb.vtext("Recipe Journal")],
          ),
          @jweb.vel(
            "button",
            attrs=[
              ("id", "sc-pause-quit"),
              ("type", "button"),
              ("class", "sc-btn sc-btn--danger"),
            ],
            ref_id=Some("sc-pause-quit"),
            handlers=[
              @jweb.on_event("click", fn(_) {
                Some(RequestQuitClicked(has_unsaved_edits=false))
              }),
            ],
            children=[@jweb.vtext("Quit to Title")],
          ),
        ]),
      ]
    Settings => {
      let cfg = model.settings
      [
        @jweb.vel(
          "div",
          attrs=[("class", "sc-settings-grid")],
          handlers=[
            @jweb.on_event("focusout", fn(_) {
              Some(SettingsFocusChanged(input_id=None))
            }),
          ],
          children=[
          render_settings_focus_control(
            "sc-settings-sensitivity",
            "Mouse Sensitivity",
            format_sensitivity_text(cfg.sensitivity),
            Sensitivity,
          ),
          render_settings_focus_control(
            "sc-settings-fov",
            "Field of View",
            cfg.fov.to_string() + "°",
            Fov,
          ),
          render_settings_focus_control(
            "sc-settings-render-dist",
            "Render Distance",
            cfg.render_distance.to_string() + "b",
            RenderDistance,
          ),
          render_settings_focus_control(
            "sc-settings-invert-y",
            "Invert Y-Axis",
            if cfg.invert_y { "On" } else { "Off" },
            InvertY,
          ),
          render_settings_focus_control(
            "sc-settings-vol-master",
            "Master Volume",
            cfg.vol_master.to_string() + "%",
            VolMaster,
          ),
          render_settings_focus_control(
            "sc-settings-vol-music",
            "Music Volume",
            cfg.vol_music.to_string() + "%",
            VolMusic,
          ),
          render_settings_focus_control(
            "sc-settings-vol-ambience",
            "Ambience Volume",
            cfg.vol_ambience.to_string() + "%",
            VolAmbience,
          ),
          render_settings_focus_control(
            "sc-settings-vol-sfx",
            "SFX Volume",
            cfg.vol_sfx.to_string() + "%",
            VolSfx,
          ),
        ]),
      ]
    }
    WorldSlots => render_world_slots_body(model)
    RecipeJournal => [view_recipe_journal(model, handle_keys=false)]
    ConfirmDiscard =>
      [
        @jweb.vel("p", attrs=[("class", "sc-dialog-copy")], children=[
          @jweb.vtext(
            "The latest save did not finish committing. Retry saving or discard unsaved edits to quit.",
          ),
        ]),
        @jweb.vel("div", attrs=[("class", "sc-dialog-actions")], children=[
          @jweb.vel(
            "button",
            attrs=[
              ("id", "sc-discard-save-retry"),
              ("type", "button"),
              ("class", "sc-btn sc-btn--primary"),
            ],
            ref_id=Some("sc-discard-save-retry"),
            handlers=[
              @jweb.on_event("click", fn(_) {
                Some(BeginSaveWorld(world_id=model.active_world_id))
              }),
            ],
            children=[@jweb.vtext("Retry Save")],
          ),
          @jweb.vel(
            "button",
            attrs=[
              ("id", "sc-discard-confirm"),
              ("type", "button"),
              ("class", "sc-btn sc-btn--danger"),
            ],
            ref_id=Some("sc-discard-confirm"),
            handlers=[@jweb.on_event("click", fn(_) { Some(ConfirmDiscardQuit) })],
            children=[@jweb.vtext("Discard & Quit")],
          ),
        ]),
      ]
    ConfirmDeleteWorld(wid) => {
      let world_name = match find_world_slot(model.world_slots, wid) {
        Some(r) => r.name
        None => wid
      }
      [
        @jweb.vel("p", attrs=[("class", "sc-dialog-copy")], children=[
          @jweb.vtext("Permanently delete saved world "),
          @jweb.vel("strong", children=[@jweb.vtext(world_name)]),
          @jweb.vtext("?"),
        ]),
        @jweb.vel("div", attrs=[("class", "sc-dialog-actions")], children=[
          @jweb.vel(
            "button",
            attrs=[
              ("id", "sc-delete-confirm-" + wid),
              ("type", "button"),
              ("class", "sc-btn sc-btn--danger"),
            ],
            ref_id=Some("sc-delete-confirm-" + wid),
            handlers=[
              @jweb.on_event("click", fn(_) {
                Some(ActivateWorldMenuItem(world_id=wid, action=DeleteWorld))
              }),
            ],
            children=[@jweb.vtext("Delete World")],
          ),
          @jweb.vel(
            "button",
            attrs=[
              ("id", "sc-delete-cancel-" + wid),
              ("type", "button"),
              ("class", "sc-btn sc-btn--secondary"),
            ],
            ref_id=Some("sc-delete-cancel-" + wid),
            handlers=[@jweb.on_event("click", fn(_) { Some(CloseTopModal) })],
            children=[@jweb.vtext("Cancel")],
          ),
        ]),
      ]
    }
  }
}

///|
fn render_settings_focus_control(
  id : String,
  label : String,
  value_text : String,
  kind : SettingControlKind,
) -> @jweb.VNode[MenuMsg] {
  @jweb.vel(
    "button",
    key=Some(id),
    attrs=[
      ("id", id),
      ("type", "button"),
      ("class", "sc-settings-control"),
      ("data-setting-value", value_text),
      ("aria-label", label + ": " + value_text),
    ],
    ref_id=Some(id),
    handlers=[
      @jweb.on_event("click", fn(_) { Some(AdjustSetting(kind~, step_dir=1)) }),
      @jweb.on_event("focus", fn(_) {
        Some(SettingsFocusChanged(input_id=Some(id)))
      }),
      @jweb.on_event("blur", fn(_) {
        Some(SettingsFocusChanged(input_id=None))
      }),
      @jweb.on_event("focusout", fn(_) {
        Some(SettingsFocusChanged(input_id=None))
      }),
    ],
    children=[@jweb.vtext(label + ": " + value_text)],
  )
}

///|
/// Renders one stacked `@kit.DialogState` + `@kit.FocusTrapState` modal (`SCJ-011`, `SCJ-012`, `SCJ-017`).
pub fn view_dialog_modal(
  model : MenuModel,
  entry : DialogStackEntry,
  is_top : Bool,
) -> @jweb.VNode[MenuMsg] {
  let attrs = entry.dialog.dialog_attrs()
  attrs.push(
    (
      "class",
      "sc-dialog sc-focus-trap sc-dialog--" +
      entry.kind.kind_slug() +
      (if is_top { " is-top" } else { " is-stacked-behind" }),
    ),
  )
  attrs.push(("data-modal-kind", entry.kind.kind_slug()))
  attrs.push(("data-modal-top", if is_top { "true" } else { "false" }))
  attrs.push(
    (
      "data-focus-trap",
      if is_top && entry.focus_trap.is_active() { "active" } else { "inactive" },
    ),
  )
  if !is_top {
    attrs.push(("aria-hidden", "true"))
    attrs.push(("inert", ""))
  }
  let close_id = entry.kind.close_btn_id()
  let header = @jweb.vel("header", attrs=[("class", "sc-dialog-header")], children=[
    @jweb.vel(
      "h2",
      attrs=[("id", entry.kind.title_id()), ("class", "sc-dialog-title")],
      children=[@jweb.vtext(entry.kind.title_text())],
    ),
    @jweb.vel(
      "button",
      attrs=[
        ("id", close_id),
        ("type", "button"),
        ("class", "sc-dialog-close"),
        ("aria-label", "Close " + entry.kind.title_text()),
      ],
      ref_id=Some(close_id),
      handlers=[@jweb.on_event("click", fn(_) { Some(CloseTopModal) })],
      children=[@jweb.vtext("Close")],
    ),
  ])
  let desc = @jweb.vel(
    "p",
    attrs=[("id", entry.kind.desc_id()), ("class", "sc-sr-only")],
    children=[
      @jweb.vtext(
        entry.kind.title_text() + " modal dialog. Use Tab to navigate controls.",
      ),
    ],
  )
  let body_children = render_dialog_body(model, entry.kind)
  let body = @jweb.vel("div", attrs=[("class", "sc-dialog-body")], children=body_children)
  @jweb.vel(
    "div",
    key=Some(entry.dialog.id),
    attrs~,
    ref_id=Some(entry.dialog.id),
    handlers=[
      @jweb.on_event("keydown", fn(ev) {
        match ev {
          @jweb.Key(kp) =>
            if is_top {
              match route_menu_key(model, kp) {
                ConsumeInScope(msg=Some(m), ..) => Some(m)
                _ => None
              }
            } else {
              None
            }
          _ => None
        }
      }),
    ],
    children=[header, desc, body],
  )
}

///|
/// Renders the independent `@kit.ToastQueue` live-region stack (`SCJ-015`, `SCJ-017`).
/// Uses `role="status"` / `aria-live="polite"` for routine notices and
/// `role="alert"` / `aria-live="assertive"` for errors/warnings, staying strictly
/// independent from `#mbt-gameplay-captions` and never stealing focus.
pub fn view_toast_region(model : MenuModel) -> @jweb.VNode[MenuMsg] {
  let modal_open = model.has_open_modal()
  let items : Array[@jweb.VNode[MenuMsg]] = []
  for toast in model.toasts {
    let attrs = toast.attrs()
    attrs.push(("class", "sc-toast " + toast.level.css_modifier()))
    let tid = toast.id
    let btn_attrs : Array[(String, String)] = [
      ("type", "button"),
      ("class", "sc-toast-dismiss"),
      ("tabindex", "-1"),
      ("aria-label", "Dismiss notice"),
    ]
    let btn_handlers : Array[@jweb.EventHandler[MenuMsg]] = []
    if modal_open {
      // Keep live-region announcements active while blocking focus escape during open modals (`SCJ-012`, `SCJ-015`)
      btn_attrs.push(("disabled", ""))
      btn_attrs.push(("aria-disabled", "true"))
      btn_attrs.push(("data-modal-contained", "true"))
    } else {
      btn_handlers.push(@jweb.on_event("click", fn(_) { Some(DismissToast(tid)) }))
    }
    items.push(
      @jweb.vel(
        "div",
        key=Some(tid),
        attrs~,
        children=[
          @jweb.vel("span", attrs=[("class", "sc-toast-text")], children=[
            @jweb.vtext(toast.message),
          ]),
          @jweb.vel(
            "button",
            attrs=btn_attrs,
            handlers=btn_handlers,
            children=[@jweb.vtext("×")],
          ),
        ],
      ),
    )
  }
  @jweb.vel(
    "section",
    key=Some("sc-toast-region"),
    attrs=[
      ("id", "sc-toast-region"),
      (
        "class",
        "sc-toast-region" + (if modal_open { " is-modal-open" } else { "" }),
      ),
      ("aria-label", "Notifications"),
      ("data-region", "toast-queue"),
      ("data-modal-open", if modal_open { "true" } else { "false" }),
    ],
    children=items,
  )
}

///|
/// Root keyed VDOM view for the scoped SelûneCraft Jenevelle menu runtime (`SCJ-011`..`SCJ-018`).
pub fn view_menu_root(model : MenuModel) -> @jweb.VNode[MenuMsg] {
  let bg_attrs : Array[(String, String)] = [
    ("id", "sc-menu-background-shell"),
    (
      "class",
      "sc-menu-bg-shell" + (if model.background_inert { " is-inert" } else { "" }),
    ),
    ("data-background-inert", if model.background_inert { "true" } else { "false" }),
  ]
  if model.background_inert {
    bg_attrs.push(("inert", ""))
    bg_attrs.push(("aria-hidden", "true"))
  }
  let bg_shell = @jweb.vel(
    "div",
    key=Some("sc-menu-bg-shell"),
    attrs=bg_attrs,
    children=[
      @jweb.vel(
        "button",
        attrs=[
          ("id", DEFAULT_FALLBACK_FOCUS_ID),
          ("type", "button"),
          ("class", "sc-focus-fallback"),
          ("tabindex", "-1"),
          ("aria-label", "Return focus to game viewport"),
        ],
        ref_id=Some(DEFAULT_FALLBACK_FOCUS_ID),
        children=[@jweb.vtext("Game Viewport")],
      ),
      @jweb.vel(
        "button",
        attrs=[
          ("id", "sc-btn-pause"),
          ("type", "button"),
          ("class", "sc-launcher-trigger"),
        ],
        ref_id=Some("sc-btn-pause"),
        handlers=[
          @jweb.on_event("click", fn(_) {
            Some(
              OpenModal(
                kind=Pause,
                opener_ref=Some("sc-btn-pause"),
                fallback_ref=Some(DEFAULT_FALLBACK_FOCUS_ID),
              ),
            )
          }),
        ],
        children=[@jweb.vtext("Pause")],
      ),
      @jweb.vel(
        "button",
        attrs=[
          ("id", "sc-btn-settings"),
          ("type", "button"),
          ("class", "sc-launcher-trigger"),
        ],
        ref_id=Some("sc-btn-settings"),
        handlers=[
          @jweb.on_event("click", fn(_) {
            Some(
              OpenModal(
                kind=Settings,
                opener_ref=Some("sc-btn-settings"),
                fallback_ref=Some(DEFAULT_FALLBACK_FOCUS_ID),
              ),
            )
          }),
        ],
        children=[@jweb.vtext("Settings")],
      ),
      @jweb.vel(
        "button",
        attrs=[
          ("id", "sc-btn-worlds"),
          ("type", "button"),
          ("class", "sc-launcher-trigger"),
        ],
        ref_id=Some("sc-btn-worlds"),
        handlers=[
          @jweb.on_event("click", fn(_) {
            Some(
              OpenModal(
                kind=WorldSlots,
                opener_ref=Some("sc-btn-worlds"),
                fallback_ref=Some(DEFAULT_FALLBACK_FOCUS_ID),
              ),
            )
          }),
        ],
        children=[@jweb.vtext("Worlds")],
      ),
      @jweb.vel(
        "button",
        attrs=[
          ("id", "sc-btn-recipes"),
          ("type", "button"),
          ("class", "sc-launcher-trigger"),
        ],
        ref_id=Some("sc-btn-recipes"),
        handlers=[
          @jweb.on_event("click", fn(_) {
            Some(
              OpenModal(
                kind=RecipeJournal,
                opener_ref=Some("sc-btn-recipes"),
                fallback_ref=Some(DEFAULT_FALLBACK_FOCUS_ID),
              ),
            )
          }),
        ],
        children=[@jweb.vtext("Recipes")],
      ),
    ],
  )
  let modal_nodes : Array[@jweb.VNode[MenuMsg]] = []
  let n_modals = model.modal_stack.length()
  for i = 0; i < n_modals; i = i + 1 {
    let entry = model.modal_stack[i]
    modal_nodes.push(view_dialog_modal(model, entry, i == n_modals - 1))
  }
  let modal_layer = @jweb.vel(
    "div",
    key=Some("sc-modal-layer"),
    attrs=[
      ("id", "sc-modal-layer"),
      (
        "class",
        "sc-inert-backdrop" + (if n_modals == 0 { " hidden" } else { " is-open" }),
      ),
      ("data-modal-depth", n_modals.to_string()),
    ],
    children=modal_nodes,
  )
  @jweb.vel(
    "div",
    attrs=[
      ("id", "sc-menu-shell"),
      ("class", "sc-menu-shell"),
      ("data-background-inert", if model.background_inert { "true" } else { "false" }),
    ],
    children=[bg_shell, modal_layer, view_toast_region(model)],
  )
}

///|
/// Scoped TEA controller mounting `MenuModel` onto any Jenevelle `@jweb.Host`
/// (`BrowserHost` in Wave-2 `browser_host.mbt`, `TestHost` in multi-target tests) (`SCJ-018`).
///
/// Guarantees:
/// - Single typed message path (`dispatch`)
/// - Exact-once command execution per emitted `MenuEffect`
/// - Clean `unmount` freeing all listeners, modal holds, and DOM refs so remounting
///   never duplicates listeners or retains stale handles.
pub struct MenuController[H] {
  runtime : @jweb.Runtime[MenuModel, MenuMsg, H]
  pending_effects : Array[MenuEffect]
  recorded_effects : Array[MenuEffect]
}

///|
pub fn[H : @jweb.Host] MenuController::mount(
  host : H,
  root_node : @jweb.NodeId,
  initial~ : MenuModel = MenuModel::new(),
  on_effect~ : (MenuEffect) -> Unit = fn(_) { () },
  auto_flush~ : Bool = true,
) -> Result[MenuController[H], @jweb.HostError] {
  let pending_effects : Array[MenuEffect] = []
  let recorded_effects : Array[MenuEffect] = []
  let sink = fn(eff : MenuEffect) {
    pending_effects.push(eff)
    recorded_effects.push(eff)
    on_effect(eff)
  }
  let tea_update = fn(
    m : MenuModel,
    msg : MenuMsg,
  ) -> (MenuModel, Array[@jweb.Command[MenuMsg]]) {
    let (next_m, effs) = update_menu_pure(m, msg)
    let cmds : Array[@jweb.Command[MenuMsg]] = []
    for eff in effs {
      cmds.push(effect_to_command(eff, sink))
    }
    (next_m, cmds)
  }
  match
    @jweb.Runtime::mount(
      host,
      root_node,
      initial,
      tea_update,
      view_menu_root,
      subscriptions=menu_subscriptions,
      auto_flush~,
    ) {
    Ok(runtime) => Ok({ runtime, pending_effects, recorded_effects })
    Err(e) => Err(e)
  }
}

///|
pub fn[H : @jweb.Host] MenuController::dispatch(
  self : MenuController[H],
  msg : MenuMsg,
) -> Unit {
  if !self.runtime.is_mounted() {
    return
  }
  self.runtime.dispatch(msg)
}

///|
pub fn[H : @jweb.Host] MenuController::flush(
  self : MenuController[H],
) -> Result[Int32, @jweb.HostError] {
  self.runtime.flush()
}

///|
pub fn[H : @jweb.Host] MenuController::settle(
  self : MenuController[H],
  max_steps~ : Int32 = 64,
) -> Result[Int32, @jweb.HostError] {
  self.runtime.settle(max_steps)
}

///|
pub fn[H] MenuController::model(self : MenuController[H]) -> MenuModel {
  self.runtime.model()
}

///|
pub fn[H] MenuController::runtime(
  self : MenuController[H],
) -> @jweb.Runtime[MenuModel, MenuMsg, H] {
  self.runtime
}

///|
pub fn[H] MenuController::is_mounted(self : MenuController[H]) -> Bool {
  self.runtime.is_mounted()
}

///|
/// Drains newly emitted `MenuEffect`s since the previous drain call (for pull-based browser hosts).
pub fn[H] MenuController::drain_effects(
  self : MenuController[H],
) -> Array[MenuEffect] {
  let out = self.pending_effects.copy()
  self.pending_effects.clear()
  out
}

///|
/// Returns the complete ordered history of executed `MenuEffect`s on this mounted controller.
pub fn[H] MenuController::recorded_effects(
  self : MenuController[H],
) -> Array[MenuEffect] {
  self.recorded_effects.copy()
}

///|
/// Unmounts the scoped TEA runtime, releasing all DOM handles, listeners, and modal holds (`SCJ-018`).
pub fn[H : @jweb.Host] MenuController::unmount(
  self : MenuController[H],
) -> Unit {
  self.runtime.unmount()
  self.pending_effects.clear()
}

///|
test "SC2-NAV-013: SyncWorldSlots never steals focus from open Inventory or non-WorldSlots modals" {
  let rows1 = [
    WorldSlotRow::new("w1", "Meadow Alpha", seed="42", is_active=true),
    WorldSlotRow::new("w2", "Canyon Beta", seed="99"),
  ]
  let rows2 = [WorldSlotRow::new("w2", "Canyon Beta", seed="99", is_active=true)]
  let init = MenuModel::new(world_slots=rows1, active_world_id="w1")
  // 1. Open Inventory overlay: SyncWorldSlots MUST emit zero ApplyFocus effects and keep slot focus!
  let (in_inv, _) = update_menu_pure(
    init,
    InventoryOverlayStateChanged(open=true, focused_slot_id=Some("inv-slot-3")),
  )
  let (after_sync_inv, inv_effs) = update_menu_pure(
    in_inv,
    SyncWorldSlots(slots=rows2, active_world_id="w2"),
  )
  let mut stole_focus = false
  for eff in inv_effs {
    if eff is ApplyFocus(_) {
      stole_focus = true
    }
  }
  assert_false(stole_focus)
  assert_eq(after_sync_inv.active_focus_id, Some("inv-slot-3"))
  assert_eq(after_sync_inv.inventory_focused_slot_id, Some("inv-slot-3"))
  // 2. Open Pause modal: SyncWorldSlots MUST NOT steal Pause focus!
  let (in_pause, _) = update_menu_pure(
    init,
    OpenModal(kind=Pause, opener_ref=Some("sc-btn-pause"), fallback_ref=None),
  )
  let pause_focus = in_pause.active_focus_id
  let (after_sync_pause, pause_effs) = update_menu_pure(
    in_pause,
    SyncWorldSlots(slots=rows2, active_world_id="w2"),
  )
  for eff in pause_effs {
    assert_false(eff is ApplyFocus(_))
  }
  assert_eq(after_sync_pause.active_focus_id, pause_focus)
  // 3. When WorldSlots IS top modal and the focused row vanishes, focus STILL relocates cleanly!
  let (in_worlds, _) = update_menu_pure(
    init,
    OpenModal(
      kind=WorldSlots,
      opener_ref=Some("sc-btn-worlds"),
      fallback_ref=None,
    ),
  )
  let (on_w1, _) = update_menu_pure(
    in_worlds,
    SetActiveFocus(Some(world_menu_trigger_id("w1"))),
  )
  let (after_vanish, vanish_effs) = update_menu_pure(
    on_w1,
    SyncWorldSlots(slots=rows2, active_world_id="w2"),
  )
  let mut relocated = false
  for eff in vanish_effs {
    if eff is ApplyFocus(_) {
      relocated = true
    }
  }
  assert_true(relocated)
  assert_eq(after_vanish.active_focus_id, Some(world_menu_trigger_id("w2")))
}

///|
test "SC2-NAV-007/013: focusout, SetActiveFocus, CloseAllModals, and Inventory reset focused_settings_input" {
  let base = MenuModel::new()
  let (s1, _) = update_menu_pure(
    base,
    SettingsFocusChanged(input_id=Some("opt-fov")),
  )
  assert_eq(s1.focused_settings_input, Some("opt-fov"))
  // Empty string normalizes to None
  let (s_empty, _) = update_menu_pure(
    s1,
    SettingsFocusChanged(input_id=Some("")),
  )
  assert_eq(s_empty.focused_settings_input, None)
  // Moving active focus away from settings control clears focused_settings_input
  let (s_canvas, _) = update_menu_pure(s1, SetActiveFocus(Some("gl-canvas")))
  assert_eq(s_canvas.focused_settings_input, None)
  // CloseAllModals clears focused_settings_input even when modal_stack is empty
  let (s_closed, _) = update_menu_pure(s1, CloseAllModals)
  assert_eq(s_closed.focused_settings_input, None)
  // Opening Inventory clears focused_settings_input
  let (s_inv, _) = update_menu_pure(
    s1,
    InventoryOverlayStateChanged(open=true, focused_slot_id=None),
  )
  assert_eq(s_inv.focused_settings_input, None)
}
