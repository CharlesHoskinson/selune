///|
/// HTML-first SSR shell, `RouteTable`, `Hydrator`-compatible VDOM views for all
/// four Impeccable surface modes (`Experience`, `Operate`, `Read`, `Persuade`),
/// strict-CSP document serializer, and positive/negative control validators
/// (`SWB4-029`, `SWB4-031`, `SWB4-032`, `SWB4-035`, `SWB4-036`, `SWB4-037`, `SWB4-039`).

///|
pub let pinned_scene_revision_sha256 : String = "a3878669dc6f2048804109181d93856f770c4f7710c748e217486369bc332f22"

///|
pub let strict_csp_policy : String = "default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self'; img-src 'self'; font-src 'self'; connect-src 'self'; worker-src 'self'; object-src 'none'; base-uri 'none'; frame-ancestors 'none'"

///|
pub let strict_csp_meta_policy : String = "default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self'; img-src 'self'; font-src 'self'; connect-src 'self'; worker-src 'self'; object-src 'none'; base-uri 'none'"

///|
#derive(Eq, Debug)
pub(all) enum V4Route {
  ExperienceScene(scene_id~ : String, clip_id~ : String, checkpoint~ : Int)
  OperateWorkbench
  ReadReport
  PersuadeEntry
  NotFound(String)
}

///|
fn parse_non_neg_int(raw : String) -> Int {
  if raw.length() == 0 {
    return 0
  }
  let mut acc = 0
  for i = 0; i < raw.length(); i = i + 1 {
    let cu = raw.code_unit_at(i).to_int()
    if cu < 48 || cu > 57 {
      return 0
    }
    acc = acc * 10 + (cu - 48)
  }
  acc
}

///|
/// Builds Jenevelle's `RouteTable[V4Route]` covering Experience, Operate, Read,
/// Persuade, clip routes, and checkpoint routes.
pub fn build_v4_route_table() -> @web.RouteTable[V4Route] {
  let table : @web.RouteTable[V4Route] = @web.RouteTable::new(fn(p) {
    NotFound(p)
  })
  table.add("/", fn(_params, _q, _h) {
    Some(
      ExperienceScene(
        scene_id="asymmetric_rig",
        clip_id="walk_cycle_01",
        checkpoint=0,
      ),
    )
  })
  table.add("/scene/:scene_id", fn(params, _q, _h) {
    let sid = params.get("scene_id").unwrap_or("asymmetric_rig")
    Some(ExperienceScene(scene_id=sid, clip_id="walk_cycle_01", checkpoint=0))
  })
  table.add("/scene/:scene_id/clip/:clip_id", fn(params, _q, _h) {
    let sid = params.get("scene_id").unwrap_or("asymmetric_rig")
    let cid = params.get("clip_id").unwrap_or("walk_cycle_01")
    Some(ExperienceScene(scene_id=sid, clip_id=cid, checkpoint=0))
  })
  table.add("/scene/:scene_id/checkpoint/:cp", fn(params, _q, _h) {
    let sid = params.get("scene_id").unwrap_or("asymmetric_rig")
    let cp = parse_non_neg_int(params.get("cp").unwrap_or("0"))
    Some(ExperienceScene(scene_id=sid, clip_id="walk_cycle_01", checkpoint=cp))
  })
  table.add("/operate", fn(_params, _q, _h) { Some(OperateWorkbench) })
  table.add("/read", fn(_params, _q, _h) { Some(ReadReport) })
  table.add("/entry", fn(_params, _q, _h) { Some(PersuadeEntry) })
  table
}

///|
/// Creates the deterministic pinned skinned-GLB scene model used across SSR,
/// unit tests, and the multi-browser D1-D5 / P1-P3 QA suite.
pub fn default_pinned_scene_model(
  surface~ : SurfaceMode = Experience,
  theme~ : ThemeMode = AstralMidnight,
  reduced_motion~ : Bool = false,
  clip_id~ : String = "walk_cycle_01",
  checkpoint_idx~ : Int = 0,
  backend~ : BackendKind = WebGL2,
  inspector_open~ : Bool = true,
) -> ShellModel {
  let clips : Array[ClipInfo] = [
    {
      id: "walk_cycle_01",
      label: "walk_cycle_01",
      duration_ms: 1000,
      total_frames: 24,
      route_href: "/scene/asymmetric_rig/clip/walk_cycle_01",
    },
    {
      id: "walk_cycle_01_slow",
      label: "walk_cycle_01_slow",
      duration_ms: 2000,
      total_frames: 24,
      route_href: "/scene/asymmetric_rig/clip/walk_cycle_01_slow",
    },
    {
      id: "walk_cycle_01_step",
      label: "walk_cycle_01_step",
      duration_ms: 1000,
      total_frames: 24,
      route_href: "/scene/asymmetric_rig/clip/walk_cycle_01_step",
    },
  ]
  let mut active_clip_index = 0
  for i = 0; i < clips.length(); i = i + 1 {
    if clips[i].id == clip_id {
      active_clip_index = i
      break
    }
  }
  let checkpoints : Array[Checkpoint] = [
    {
      index: 0,
      frame: 0,
      time_ms: 0,
      label: "K0 Frame 0/24",
      preview_url: "/assets/checkpoint-0.png",
      description: "Rational sample 0/24 (0.000s) · Rest contact pose for RigPrimary and RigSecondary.",
    },
    {
      index: 1,
      frame: 6,
      time_ms: 250,
      label: "K1 Frame 6/24",
      preview_url: "/assets/checkpoint-1.png",
      description: "Rational sample 6/24 (0.250s) · Root stride shift and asymmetric arm swing.",
    },
    {
      index: 2,
      frame: 12,
      time_ms: 500,
      label: "K2 Frame 12/24",
      preview_url: "/assets/checkpoint-2.png",
      description: "Rational sample 12/24 (0.500s) · Mid-cycle spine twist and beacon_tip peak.",
    },
    {
      index: 3,
      frame: 18,
      time_ms: 750,
      label: "K3 Frame 18/24",
      preview_url: "/assets/checkpoint-3.png",
      description: "Rational sample 18/24 (0.750s) · Counter-swing recovery across both rigs.",
    },
    {
      index: 4,
      frame: 24,
      time_ms: 1000,
      label: "K4 Frame 24/24",
      preview_url: "/assets/checkpoint-4.png",
      description: "Rational sample 24/24 (1.000s) · Cycle closure matching sample 0/24.",
    },
  ]
  let clamped_cp = if checkpoint_idx < 0 {
    0
  } else if checkpoint_idx >= checkpoints.length() {
    checkpoints.length() - 1
  } else {
    checkpoint_idx
  }
  let cp = checkpoints[clamped_cp]
  let tabs = @kit.TabsState::new(
    "inspector-tabs",
    [
      @kit.TabItem::new("tab-scene", "panel-scene", "Scene"),
      @kit.TabItem::new("tab-evidence", "panel-evidence", "Evidence"),
      @kit.TabItem::new("tab-validation", "panel-validation", "Validation"),
      @kit.TabItem::new("tab-provenance", "panel-provenance", "Provenance"),
    ],
    selected_index=0,
    activation=@kit.TabActivationMode::Automatic,
  )
  let menu = @kit.MenuState::new(
    "scene-actions-menu",
    [
      @kit.MenuItem::new("menu-switch-webgl2", "Switch to WebGL2"),
      @kit.MenuItem::new("menu-toggle-step", "Toggle Step Mode"),
      @kit.MenuItem::new("menu-sim-loss", "Simulate Context Loss"),
      @kit.MenuItem::new("menu-open-dialog", "Open Recovery Dialog"),
    ],
    open=false,
  )
  let popover = @kit.PopoverState::new(
    "scene-actions-popover",
    "btn-scene-actions",
    has_popup="menu",
  )
  let dialog = @kit.DialogState::new(
    "recovery-dialog",
    "recovery-dialog-title",
    described_by=Some("recovery-dialog-desc"),
    opener_ref=Some("btn-open-recovery"),
    fallback_ref=Some("btn-play-toggle"),
    initial_focus_ref=Some("btn-dialog-close"),
  )
  let focus_trap = @kit.FocusTrapState::new(
    "recovery-dialog",
    ["btn-dialog-close", "btn-dialog-retry-gpu", "btn-dialog-step-view"],
  )
  let validation_form = @kit.FormState::new()
  validation_form.register_field(
    "revision_digest",
    initial_value=pinned_scene_revision_sha256,
    input_id=Some("input-revision-digest"),
    error_id=Some("error-revision-digest"),
  )
  // Default ALL Live Candidate Artifact Ledger rows strictly to `unknown` / `Created` (R2-M01).
  // Verified on-disk receipts keyed to the running tree MUST be injected via `apply_verified_evidence_json`.
  let assets : Array[AssetRow] = []
  let default_candidates : Array[(String, String)] = [
    ("asymmetric_rig.glb", "skinned-glb"),
    ("asymmetric_rig_meta.json", "blender-meta"),
    ("v4_runtime.wasm", "wasm-gc-module"),
    ("v4_browser_bridge.mjs", "moonbit-bridge"),
    ("spec/jenevelle_v4/receipt.json", "formal-receipt"),
    ("libs/jenevelle/v4_bench/receipt.json", "bench-receipt"),
    ("libs/jenevelle/v4_gltf/receipt.json", "gltf-receipt"),
    ("libs/jenevelle/v4_publish/receipt.json", "publish-receipt"),
    ("tools/jenevelle-v4-blender/export/receipt.json", "blender-receipt"),
    ("webgpu_native_device_evidence", "gpu-probe"),
  ]
  for i = 0; i < 64; i = i + 1 {
    let (lbl, kind_str) = if i < default_candidates.length() {
      default_candidates[i]
    } else {
      (
        "candidate_track_" + (i + 1).to_string(),
        if i % 3 == 0 { "skinned-mesh" } else if i % 3 == 1 { "animation-clip" } else { "contact-sheet" },
      )
    }
    assets.push({
      id: "asset-" + (i + 1).to_string(),
      label: lbl,
      kind: kind_str,
      cell_state: Created,
      verdict: Unknown,
    })
  }
  let asset_list = match
    @kit.VirtualListState::new("asset-virtual-list", assets.length(), 48, 6, overscan=2) {
    Ok(vl) => vl
    Err(_) => abort("valid virtual list parameters")
  }
  // Default ALL Live Candidate Evidence rows strictly to `unknown` until verified
  // on-disk receipts keyed to the running tree & artifact digests are supplied (R2-M01).
  let unverified_scope = "unverified · no digest-matched receipt supplied"
  let evidence : Array[EvidenceRecord] = [
    { id: "EV-01", requirement_id: "SWB4-001", verdict: Unknown, scope: unverified_scope },
    { id: "EV-02", requirement_id: "SWB4-022", verdict: Unknown, scope: unverified_scope },
    { id: "EV-03", requirement_id: "SWB4-029", verdict: Unknown, scope: unverified_scope },
    { id: "EV-04", requirement_id: "SWB4-030", verdict: Unknown, scope: unverified_scope },
    { id: "EV-05", requirement_id: "SWB4-041", verdict: Unknown, scope: unverified_scope },
    { id: "EV-06", requirement_id: "SWB4-062", verdict: Unknown, scope: unverified_scope },
    { id: "EV-07", requirement_id: "SWB4-242", verdict: Unknown, scope: unverified_scope },
    { id: "EV-08", requirement_id: "SWB4-245", verdict: Unknown, scope: unverified_scope },
  ]
  {
    scene_id: "asymmetric_rig",
    scene_title: "Asymmetric Skinned Rig Inspection",
    scene_description: "Khronos-validated Blender 5.3.0 asymmetric skinned glTF fixture (RigPrimary + RigSecondary, 60 triangles, Act_WalkCycle01 at 24 fps) decoded by compiled MoonBit v4_gltf and v4_scene under strict CSP.",
    revision_sha256: pinned_scene_revision_sha256,
    fixture_scope: "Blender 5.3.0 GLB · asymmetric_rig.glb · 2 skinned rigs · 24 fps",
    surface,
    theme,
    backend,
    fallback_reason: if backend == StaticFallback {
      "GPU backend unavailable; static checkpoint fallback active."
    } else {
      ""
    },
    context_lost: false,
    reduced_motion,
    playback_mode: if reduced_motion { Step } else { Continuous },
    playing: false,
    raf_active: false,
    audio_active: false,
    document_hidden: false,
    clips,
    active_clip_index,
    checkpoints,
    current_frame: cp.frame,
    current_time_ms: cp.time_ms,
    selected_bone: "spine_upper",
    bones: [
      "root",
      "spine_upper",
      "arm_right_asym",
      "sec_root",
      "beacon_tip",
    ],
    camera_bookmark: {
      name: "MainShotCam (50mm)",
      yaw_deg: 31,
      pitch_deg: 16,
      distance_cm: 420,
    },
    inspector_open,
    focused_control_id: "btn-play-toggle",
    tabs,
    menu,
    popover,
    dialog,
    focus_trap,
    validation_form,
    asset_list,
    toasts: @kit.ToastQueue::new(),
    evidence,
    assets,
    refusal: None,
    polite_live: {
      priority: Polite,
      message: "Checkpoint " + cp.label + " ready on " + backend.label(),
      seq: 1,
    },
    assertive_live: { priority: Assertive, message: "", seq: 0 },
    live_seq: 1,
    startup_marks: [],
  }
}

///|
fn render_header(model : ShellModel) -> @web.VNode[ShellMsg] {
  let theme_toggle_label = match model.theme {
    AstralMidnight => "Switch to Celestial Vellum"
    CelestialVellum => "Switch to Astral Midnight"
  }
  let theme_icon = match model.theme {
    AstralMidnight => UiIcon::ThemeSun
    CelestialVellum => UiIcon::ThemeMoon
  }
  let nav_links : Array[(SurfaceMode, String)] = [
    (Experience, "Viewport"),
    (Operate, "Workbench"),
    (Read, "Report"),
    (Persuade, "Entry"),
  ]
  let nav_nodes : Array[@web.VNode[ShellMsg]] = []
  for item in nav_links {
    let attrs : Array[(String, String)] = [
      ("class", "jv-nav-link"),
      ("href", item.0.route_path() + "?theme=" + model.theme.attr_value()),
      ("data-surface-link", item.0.label()),
    ]
    if item.0 == model.surface {
      attrs.push(("aria-current", "page"))
    }
    nav_nodes.push(@web.vel("a", attrs~, children=[@web.vtext(item.1)]))
  }
  let popover_attrs : Array[(String, String)] = [
    ("class", "jv-popover"),
    ("id", model.popover.id),
    ("role", "menu"),
    ("aria-label", "Scene actions"),
  ]
  if !model.popover.is_open() {
    popover_attrs.push(("hidden", ""))
  }
  let menu_nodes : Array[@web.VNode[ShellMsg]] = []
  for i = 0; i < model.menu.items.length(); i = i + 1 {
    let mi = model.menu.items[i]
    let item_attrs = model.menu.item_attrs(i)
    item_attrs.push(("class", "jv-menu-item"))
    item_attrs.push(("type", "button"))
    item_attrs.push(("data-menu-action", mi.id))
    if i == model.menu.active_index {
      item_attrs.push(("data-active", "true"))
    }
    menu_nodes.push(
      @web.vel("button", attrs=item_attrs, children=[@web.vtext(mi.label)]),
    )
  }
  let action_children : Array[@web.VNode[ShellMsg]] = [
    @web.vel(
      "button",
      attrs=[
        ("id", "btn-theme-switch"),
        ("type", "button"),
        ("class", "jv-btn jv-btn-outline"),
        ("aria-label", theme_toggle_label),
        ("data-action", "toggle-theme"),
      ],
      children=[
        render_ui_icon(theme_icon),
        @web.vel("span", children=[@web.vtext(model.theme.display_label())]),
      ],
    ),
  ]
  if model.surface == Experience {
    let pop_trigger_attrs = model.popover.trigger_attrs()
    pop_trigger_attrs.push(("id", "btn-scene-actions"))
    pop_trigger_attrs.push(("type", "button"))
    pop_trigger_attrs.push(("class", "jv-btn jv-btn-outline"))
    pop_trigger_attrs.push(("aria-label", "Open Scene Actions"))
    pop_trigger_attrs.push(("data-action", "toggle-menu"))
    action_children.push(
      @web.vel(
        "button",
        attrs=pop_trigger_attrs,
        children=[
          render_ui_icon(UiIcon::Menu),
          @web.vel("span", children=[@web.vtext("Actions")]),
        ],
      ),
    )
    action_children.push(
      @web.vel(
        "button",
        attrs=[
          ("id", "btn-inspector-toggle"),
          ("type", "button"),
          ("class", "jv-btn jv-btn-tonal"),
          ("aria-expanded", if model.inspector_open { "true" } else { "false" }),
          ("aria-controls", "scene-inspector"),
          ("aria-label", "Toggle Inspector"),
          ("data-action", "toggle-inspector"),
        ],
        children=[
          render_ui_icon(UiIcon::Inspector),
          @web.vel("span", children=[@web.vtext("Inspector")]),
        ],
      ),
    )
    action_children.push(
      @web.vel("div", attrs=popover_attrs, children=menu_nodes),
    )
  }
  let title_node = if model.surface == Experience {
    @web.vel("h1", attrs=[("class", "jv-brand-title")], children=[
      @web.vtext(model.scene_title),
    ])
  } else {
    @web.vel("span", attrs=[("class", "jv-brand-title")], children=[
      @web.vtext("Jenevelle v4"),
    ])
  }
  @web.vel(
    "header",
    attrs=[("class", "jv-header"), ("role", "banner")],
    children=[
      @web.vel("div", attrs=[("class", "jv-brand")], children=[title_node]),
      @web.vel(
        "nav",
        attrs=[("class", "jv-nav"), ("aria-label", "Primary navigation")],
        children=nav_nodes,
      ),
      @web.vel(
        "div",
        attrs=[("class", "jv-header-actions")],
        children=action_children,
      ),
    ],
  )
}

///|
fn render_inspector(
  model : ShellModel,
  compact_for_operate~ : Bool = false,
) -> @web.VNode[ShellMsg] {
  let tab_buttons : Array[@web.VNode[ShellMsg]] = []
  for i = 0; i < model.tabs.tabs.length(); i = i + 1 {
    let t = model.tabs.tabs[i]
    let attrs = model.tabs.tab_attrs(i)
    attrs.push(("class", "jv-tab"))
    attrs.push(("type", "button"))
    attrs.push(("data-tab-index", i.to_string()))
    tab_buttons.push(@web.vel("button", attrs~, children=[@web.vtext(t.label)]))
  }
  let clip_links : Array[@web.VNode[ShellMsg]] = []
  for c in model.clips {
    let is_cur = c.id == model.active_clip().id
    let attrs : Array[(String, String)] = [
      ("class", "jv-nav-link"),
      ("href", c.route_href + "?theme=" + model.theme.attr_value()),
      ("data-clip-id", c.id),
    ]
    if is_cur {
      attrs.push(("aria-current", "true"))
    }
    clip_links.push(@web.vel("a", attrs~, children=[@web.vtext(c.label)]))
  }
  let cp_links : Array[@web.VNode[ShellMsg]] = []
  for cp in model.checkpoints {
    cp_links.push(
      @web.vel(
        "a",
        attrs=[
          ("class", "jv-nav-link"),
          (
            "href",
            "/scene/" +
            model.scene_id +
            "/checkpoint/" +
            cp.index.to_string() +
            "?theme=" +
            model.theme.attr_value(),
          ),
          ("data-checkpoint-index", cp.index.to_string()),
        ],
        children=[@web.vtext(cp.label)],
      ),
    )
  }
  let bone_buttons : Array[@web.VNode[ShellMsg]] = []
  for b in model.bones {
    let sel = b == model.selected_bone
    bone_buttons.push(
      @web.vel(
        "button",
        attrs=[
          ("type", "button"),
          ("class", if sel { "jv-btn jv-btn-tonal" } else { "jv-btn jv-btn-outline" }),
          ("aria-pressed", if sel { "true" } else { "false" }),
          ("data-bone", b),
        ],
        children=[@web.vtext(b)],
      ),
    )
  }
  let panel0_attrs = model.tabs.panel_attrs(0)
  panel0_attrs.push(("class", "jv-tabpanel"))
  if model.tabs.selected_index != 0 {
    panel0_attrs.push(("hidden", ""))
  }
  let panel0_children : Array[@web.VNode[ShellMsg]] = [
    @web.vel("h2", attrs=[("class", "jv-panel-heading")], children=[
      @web.vtext("Scene Summary"),
    ]),
    @web.vel("p", children=[@web.vtext(model.scene_description)]),
    @web.vel(
      "dl",
      attrs=[("class", "jv-kv-list")],
      children=[
        @web.vel("dt", children=[@web.vtext("Active Clip")]),
        @web.vel("dd", attrs=[("id", "inspector-clip"), ("class", "jv-mono")], children=[
          @web.vtext(model.active_clip().label),
        ]),
        @web.vel("dt", children=[@web.vtext("Checkpoint")]),
        @web.vel("dd", attrs=[("id", "inspector-checkpoint")], children=[
          @web.vtext(model.active_checkpoint().label),
        ]),
        @web.vel("dt", children=[@web.vtext("Selected Bone")]),
        @web.vel("dd", attrs=[("id", "inspector-bone"), ("class", "jv-mono")], children=[
          @web.vtext(model.selected_bone),
        ]),
        @web.vel("dt", children=[@web.vtext("Camera Bookmark")]),
        @web.vel("dd", children=[@web.vtext(model.camera_bookmark.name)]),
        @web.vel("dt", children=[@web.vtext("Fixture Scope")]),
        @web.vel("dd", children=[@web.vtext(model.fixture_scope)]),
      ],
    ),
    @web.vel("h3", attrs=[("class", "jv-panel-heading")], children=[
      @web.vtext("Clips"),
    ]),
    @web.vel("div", attrs=[("class", "jv-link-row")], children=clip_links),
  ]
  if !compact_for_operate {
    panel0_children.push(
      @web.vel("h3", attrs=[("class", "jv-panel-heading")], children=[
        @web.vtext("Checkpoints"),
      ]),
    )
    panel0_children.push(
      @web.vel("div", attrs=[("class", "jv-link-row")], children=cp_links),
    )
    panel0_children.push(
      @web.vel("h3", attrs=[("class", "jv-panel-heading")], children=[
        @web.vtext("Rig Bones"),
      ]),
    )
    panel0_children.push(
      @web.vel("div", attrs=[("class", "jv-link-row")], children=bone_buttons),
    )
  }
  panel0_children.push(
    @web.vel(
      "div",
      attrs=[("class", "jv-link-row")],
      children=[
        @web.vel(
          "button",
          attrs=[
            ("id", "btn-open-recovery"),
            ("type", "button"),
            ("class", "jv-btn jv-btn-outline"),
            ("data-action", "open-dialog"),
          ],
          children=[@web.vtext("Open Recovery Dialog")],
        ),
        @web.vel(
          "button",
          attrs=[
            ("id", "btn-disabled-sample"),
            ("type", "button"),
            ("class", "jv-btn jv-btn-outline"),
            ("disabled", ""),
            ("aria-disabled", "true"),
            ("aria-describedby", "disabled-reason-note"),
          ],
          children=[@web.vtext("Export Unverified")],
        ),
      ],
    ),
  )
  panel0_children.push(
    @web.vel(
      "p",
      attrs=[("id", "disabled-reason-note")],
      children=[
        @web.vtext("Export stays disabled until MARS evidence gates pass."),
      ],
    ),
  )
  let panel0 = @web.vel("section", attrs=panel0_attrs, children=panel0_children)

  let vocab_badge_items : Array[@web.VNode[ShellMsg]] = []
  for v in all_evidence_verdicts() {
    vocab_badge_items.push(
      @web.vel(
        "li",
        children=[
          render_evidence_badge(v, context_label="Vocabulary reference"),
        ],
      ),
    )
  }
  let vlist_rows : Array[@web.VNode[ShellMsg]] = []
  let win = model.asset_list.window()
  let end_idx = if win.end_idx < model.assets.length() {
    win.end_idx
  } else {
    model.assets.length()
  }
  for i = win.start_idx; i < end_idx; i = i + 1 {
    let row = model.assets[i]
    let rattrs = model.asset_list.item_attrs(i)
    rattrs.push(("class", "jv-vlist-row"))
    rattrs.push(("data-asset-id", row.id))
    vlist_rows.push(
      @web.vel(
        "div",
        attrs=rattrs,
        children=[
          @web.vel(
            "span",
            attrs=[("class", "jv-status-item")],
            children=[
              lunar_cell_icon(row.cell_state),
              @web.vel("span", attrs=[("class", "jv-mono")], children=[
                @web.vtext(row.label),
              ]),
            ],
          ),
          render_evidence_badge(row.verdict, context_label=row.label),
        ],
      ),
    )
  }
  let vlist_attrs = model.asset_list.list_attrs()
  vlist_attrs.push(("class", "jv-vlist"))
  vlist_attrs.push(("aria-label", "Asset and Evidence Virtual List"))
  vlist_attrs.push(("tabindex", "0"))
  let panel1_attrs = model.tabs.panel_attrs(1)
  panel1_attrs.push(("class", "jv-tabpanel"))
  if model.tabs.selected_index != 1 {
    panel1_attrs.push(("hidden", ""))
  }
  let panel1 = @web.vel(
    "section",
    attrs=panel1_attrs,
    children=[
      @web.vel("h2", attrs=[("class", "jv-panel-heading")], children=[
        @web.vtext("Verdict Vocabulary Demonstration (fixed showcase — 10-value lattice)"),
      ]),
      @web.vel("p", children=[
        @web.vtext(
          "Fixed demonstration showcase of all ten non-upgradable verdict states (not live candidate status).",
        ),
      ]),
      @web.vel(
        "ul",
        attrs=[
          ("class", "jv-badge-grid"),
          ("id", "evidence-badge-catalog"),
          ("data-evidence-kind", "demonstration-vocabulary-showcase"),
        ],
        children=vocab_badge_items,
      ),
      @web.vel("h3", attrs=[("class", "jv-panel-heading")], children=[
        @web.vtext("Live Candidate Artifact Ledger (receipt-verified)"),
      ]),
      @web.vel("div", attrs=vlist_attrs, children=vlist_rows),
    ],
  )

  let refusal_node = match model.refusal {
    Some(r) =>
      @web.vel(
        "div",
        attrs=[
          ("id", "inspector-refusal-box"),
          ("class", "jv-field-error"),
          ("data-refusal-code", r.code),
        ],
        children=[
          render_evidence_badge(r.verdict, context_label=r.code),
          @web.vel("p", children=[
            @web.vtext(r.code + ": " + r.reason),
          ]),
        ],
      )
    None =>
      @web.vel(
        "div",
        attrs=[
          ("id", "inspector-refusal-box"),
          ("class", "jv-field-error"),
          ("hidden", ""),
        ],
        children=[
          @web.vel("span", attrs=[("id", "inspector-refusal-badge")]),
          @web.vel("p", attrs=[("id", "inspector-refusal-reason")], children=[]),
        ],
      )
  }
  let field_attrs = model.validation_form.field_attrs("revision_digest")
  field_attrs.push(("class", "jv-input"))
  field_attrs.push(("type", "text"))
  field_attrs.push(("name", "revision_digest"))
  field_attrs.push(("value", model.validation_form.value("revision_digest")))
  let err_attrs = model.validation_form.error_attrs("revision_digest")
  err_attrs.push(("class", "jv-field-error"))
  let has_err = match model.validation_form.field("revision_digest") {
    Some(f) => f.error is Some(_)
    None => false
  }
  let err_text = match model.validation_form.field("revision_digest") {
    Some(f) =>
      match f.error {
        Some(e) => e.message
        None => ""
      }
    None => ""
  }
  if !has_err {
    err_attrs.push(("hidden", ""))
  }
  let panel2_attrs = model.tabs.panel_attrs(2)
  panel2_attrs.push(("class", "jv-tabpanel"))
  if model.tabs.selected_index != 2 {
    panel2_attrs.push(("hidden", ""))
  }
  let panel2 = @web.vel(
    "section",
    attrs=panel2_attrs,
    children=[
      @web.vel("h2", attrs=[("class", "jv-panel-heading")], children=[
        @web.vtext("Validation Summary"),
      ]),
      @web.vel("p", attrs=[("id", "validation-summary-text")], children=[
        @web.vtext(
          "Strict CSP active, pinned ABI verified, malformed GLB extensions and stale revisions are rejected before activation.",
        ),
      ]),
      refusal_node,
      @web.vel(
        "form",
        attrs=[("id", "revision-validation-form"), ("class", "jv-form")],
        children=[
          @web.vel(
            "div",
            attrs=[("class", "jv-field")],
            children=[
              @web.vel(
                "label",
                attrs=[("class", "jv-label"), ("for", "input-revision-digest")],
                children=[@web.vtext("Revision SHA-256 Digest")],
              ),
              @web.vel("input", attrs=field_attrs),
              @web.vel("div", attrs=err_attrs, children=[@web.vtext(err_text)]),
            ],
          ),
          @web.vel(
            "div",
            attrs=[("class", "jv-link-row")],
            children=[
              @web.vel(
                "button",
                attrs=[
                  ("id", "btn-validate-glb"),
                  ("type", "submit"),
                  ("class", "jv-btn jv-btn-primary"),
                ],
                children=[@web.vtext("Validate GLB")],
              ),
              @web.vel(
                "button",
                attrs=[
                  ("id", "btn-load-malformed-glb"),
                  ("type", "button"),
                  ("class", "jv-btn jv-btn-outline"),
                  ("data-action", "load-malformed-glb"),
                ],
                children=[@web.vtext("Test Malformed Extension GLB")],
              ),
              @web.vel(
                "button",
                attrs=[
                  ("id", "btn-test-stale-reload"),
                  ("type", "button"),
                  ("class", "jv-btn jv-btn-outline"),
                  ("data-action", "test-stale-reload"),
                ],
                children=[@web.vtext("Test Stale Hot-Reload")],
              ),
            ],
          ),
        ],
      ),
    ],
  )

  let panel3_attrs = model.tabs.panel_attrs(3)
  panel3_attrs.push(("class", "jv-tabpanel"))
  if model.tabs.selected_index != 3 {
    panel3_attrs.push(("hidden", ""))
  }
  let panel3 = @web.vel(
    "section",
    attrs=panel3_attrs,
    children=[
      @web.vel("h2", attrs=[("class", "jv-panel-heading")], children=[
        @web.vtext("Revision Provenance"),
      ]),
      @web.vel(
        "dl",
        attrs=[("class", "jv-kv-list")],
        children=[
          @web.vel("dt", children=[@web.vtext("Scene Revision SHA-256")]),
          @web.vel("dd", attrs=[("id", "provenance-digest"), ("class", "jv-mono")], children=[
            @web.vtext(model.revision_sha256),
          ]),
          @web.vel("dt", children=[@web.vtext("Graphics Backend")]),
          @web.vel("dd", attrs=[("id", "provenance-backend"), ("class", "jv-mono")], children=[
            @web.vtext(model.backend.label()),
          ]),
          @web.vel("dt", children=[@web.vtext("Playback Mode")]),
          @web.vel("dd", attrs=[("id", "provenance-playback-mode"), ("class", "jv-mono")], children=[
            @web.vtext(model.playback_mode.label()),
          ]),
          @web.vel("dt", children=[@web.vtext("CSP Mode")]),
          @web.vel("dd", attrs=[("class", "jv-mono")], children=[
            @web.vtext("strict-self-no-inline-no-eval"),
          ]),
        ],
      ),
    ],
  )

  let tablist_attrs = model.tabs.tablist_attrs()
  tablist_attrs.push(("class", "jv-tablist"))
  tablist_attrs.push(("aria-label", "Scene Inspector Sections"))
  @web.vel(
    "aside",
    attrs=[
      ("id", "scene-inspector"),
      ("class", "jv-inspector"),
      ("aria-label", "Scene and Evidence Inspector"),
    ],
    children=[
      @web.vel("div", attrs=tablist_attrs, children=tab_buttons),
      panel0,
      panel1,
      panel2,
      panel3,
    ],
  )
}

///|
fn render_dialog(model : ShellModel) -> @web.VNode[ShellMsg] {
  let attrs = model.dialog.dialog_attrs()
  attrs.push(("class", "jv-dialog"))
  if model.dialog.is_open() {
    attrs.push(("open", ""))
  }
  @web.vel(
    "dialog",
    attrs~,
    children=[
      @web.vel(
        "div",
        attrs=[("class", "jv-dialog-header")],
        children=[
          @web.vel(
            "h2",
            attrs=[("id", "recovery-dialog-title")],
            children=[@web.vtext("Graphics Context Recovery")],
          ),
          @web.vel(
            "button",
            attrs=[
              ("id", "btn-dialog-close"),
              ("type", "button"),
              ("class", "jv-btn jv-btn-outline"),
              ("aria-label", "Close Recovery Dialog"),
              ("data-action", "close-dialog"),
            ],
            children=[render_ui_icon(UiIcon::Close)],
          ),
        ],
      ),
      @web.vel(
        "p",
        attrs=[("id", "recovery-dialog-desc")],
        children=[
          @web.vtext(
            "Active clip, timestamp, selected bone, and camera bookmark remain intact across WebGPU, WebGL2, and Static Fallback transitions.",
          ),
        ],
      ),
      @web.vel(
        "div",
        attrs=[("class", "jv-dialog-actions")],
        children=[
          @web.vel(
            "button",
            attrs=[
              ("id", "btn-dialog-retry-gpu"),
              ("type", "button"),
              ("class", "jv-btn jv-btn-primary"),
              ("data-action", "retry-gpu"),
            ],
            children=[@web.vtext("Retry GPU Context")],
          ),
          @web.vel(
            "button",
            attrs=[
              ("id", "btn-dialog-step-view"),
              ("type", "button"),
              ("class", "jv-btn jv-btn-tonal"),
              ("data-action", "continue-step"),
            ],
            children=[@web.vtext("Continue in Step View")],
          ),
        ],
      ),
    ],
  )
}

///|
fn render_experience_surface(model : ShellModel) -> @web.VNode[ShellMsg] {
  let clip = model.active_clip()
  let cp = model.active_checkpoint()
  let play_label = if model.reduced_motion || model.playback_mode == Step {
    "Step Frame"
  } else if model.playing {
    "Pause Clip"
  } else {
    "Play Clip"
  }
  let play_icon = if model.reduced_motion || model.playback_mode == Step {
    UiIcon::Step
  } else if model.playing {
    UiIcon::Pause
  } else {
    UiIcon::Play
  }
  let refusal_overlay_attrs : Array[(String, String)] = [
    ("id", "viewport-refusal-overlay"),
    ("class", "jv-viewport-overlay"),
    ("data-kind", "refusal"),
    ("role", "alert"),
  ]
  let refusal_children : Array[@web.VNode[ShellMsg]] = match model.refusal {
    Some(r) =>
      [
        @web.vel(
          "div",
          attrs=[("class", "jv-status-item")],
          children=[
            render_evidence_badge(r.verdict, context_label=r.code),
            @web.vel("span", attrs=[("id", "viewport-refusal-text")], children=[
              @web.vtext(r.code + ": " + r.reason),
            ]),
          ],
        ),
        @web.vel(
          "div",
          attrs=[("class", "jv-overlay-actions")],
          children=[
            @web.vel(
              "button",
              attrs=[
                ("id", "btn-clear-refusal"),
                ("type", "button"),
                ("class", "jv-btn jv-btn-outline"),
                ("data-action", "clear-refusal"),
              ],
              children=[@web.vtext("Dismiss Refusal")],
            ),
          ],
        ),
      ]
    None => {
      refusal_overlay_attrs.push(("hidden", ""))
      [
        @web.vel(
          "div",
          attrs=[("class", "jv-status-item")],
          children=[
            @web.vel("span", attrs=[("id", "viewport-refusal-badge")]),
            @web.vel("span", attrs=[("id", "viewport-refusal-text")], children=[]),
          ],
        ),
      ]
    }
  }
  let show_recovery = model.context_lost || model.backend == StaticFallback
  let recovery_overlay_attrs : Array[(String, String)] = [
    ("id", "viewport-recovery-overlay"),
    ("class", "jv-viewport-overlay"),
    ("data-kind", "recovery"),
  ]
  if !show_recovery {
    recovery_overlay_attrs.push(("hidden", ""))
  }
  let recovery_text = if model.fallback_reason.length() > 0 {
    model.fallback_reason
  } else {
    "Static checkpoint fallback active."
  }
  let time_str = format_time_ms(model.current_time_ms) +
    " / " +
    format_time_ms(clip.duration_ms) +
    " · Frame " +
    model.current_frame.to_string()
  let stage_column = @web.vel(
    "div",
    attrs=[("class", "jv-stage-column")],
    children=[
      @web.vel("div", attrs=refusal_overlay_attrs, children=refusal_children),
      @web.vel(
        "div",
        attrs=recovery_overlay_attrs,
        children=[
          @web.vel("span", attrs=[("id", "viewport-recovery-text")], children=[
            @web.vtext(recovery_text),
          ]),
          @web.vel(
            "div",
            attrs=[("class", "jv-overlay-actions")],
            children=[
              @web.vel(
                "button",
                attrs=[
                  ("id", "btn-retry-gpu"),
                  ("type", "button"),
                  ("class", "jv-btn jv-btn-primary"),
                  ("data-action", "retry-gpu"),
                ],
                children=[@web.vtext("Retry GPU Context")],
              ),
              @web.vel(
                "button",
                attrs=[
                  ("id", "btn-continue-step"),
                  ("type", "button"),
                  ("class", "jv-btn jv-btn-tonal"),
                  ("data-action", "continue-step"),
                ],
                children=[@web.vtext("Continue in Step View")],
              ),
            ],
          ),
        ],
      ),
      @web.vel(
        "section",
        attrs=[
          ("id", "viewport-frame"),
          ("class", "jv-viewport-frame"),
          ("aria-label", "3D Scene and Animation Viewport"),
          ("data-backend", model.backend.attr_value()),
          ("data-hydrated", "false"),
          ("data-playback-mode", model.playback_mode.label()),
        ],
        children=[
          @web.vel(
            "canvas",
            attrs=[
              ("id", "scene-canvas"),
              ("class", "jv-canvas"),
              ("width", "960"),
              ("height", "540"),
              ("role", "img"),
              (
                "aria-label",
                "Interactive 3D scene viewport for " +
                model.scene_title +
                ", clip " +
                clip.label +
                ", checkpoint " +
                cp.label,
              ),
            ],
          ),
          @web.vel(
            "figure",
            attrs=[("id", "static-keyframe-figure"), ("class", "jv-static-figure")],
            children=[
              @web.vel(
                "img",
                attrs=[
                  ("id", "static-keyframe-img"),
                  ("class", "jv-preview-img"),
                  ("src", cp.preview_url),
                  ("width", "960"),
                  ("height", "540"),
                  (
                    "alt",
                    "Static checkpoint render for " +
                    model.scene_title +
                    ": " +
                    cp.label +
                    " (" +
                    cp.description +
                    ")",
                  ),
                ],
              ),
              @web.vel(
                "figcaption",
                attrs=[("id", "static-keyframe-caption"), ("class", "jv-figure-caption")],
                children=[
                  @web.vtext(
                    cp.label +
                    " · " +
                    cp.description +
                    " · Revision " +
                    model.revision_sha256,
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      @web.vel(
        "section",
        attrs=[
          ("id", "timeline-bar"),
          ("class", "jv-timeline"),
          ("aria-label", "Playback Timeline Controls"),
        ],
        children=[
          @web.vel(
            "div",
            attrs=[("class", "jv-timeline-controls")],
            children=[
              @web.vel(
                "button",
                attrs=[
                  ("id", "btn-play-toggle"),
                  ("type", "button"),
                  ("class", "jv-btn jv-btn-primary"),
                  ("aria-pressed", if model.playing { "true" } else { "false" }),
                  ("data-action", "toggle-play"),
                ],
                children=[
                  render_ui_icon(play_icon),
                  @web.vel("span", attrs=[("id", "btn-play-label")], children=[
                    @web.vtext(play_label),
                  ]),
                ],
              ),
              @web.vel(
                "button",
                attrs=[
                  ("id", "btn-prev-keyframe"),
                  ("type", "button"),
                  ("class", "jv-btn jv-btn-tonal"),
                  ("aria-label", "Previous Keyframe"),
                  ("data-action", "prev-keyframe"),
                ],
                children=[
                  render_ui_icon(UiIcon::PrevKeyframe),
                  @web.vel("span", children=[@web.vtext("Previous Keyframe")]),
                ],
              ),
              @web.vel(
                "button",
                attrs=[
                  ("id", "btn-next-keyframe"),
                  ("type", "button"),
                  ("class", "jv-btn jv-btn-tonal"),
                  ("aria-label", "Next Keyframe"),
                  ("data-action", "next-keyframe"),
                ],
                children=[
                  @web.vel("span", children=[@web.vtext("Next Keyframe")]),
                  render_ui_icon(UiIcon::NextKeyframe),
                ],
              ),
            ],
          ),
          @web.vel(
            "div",
            attrs=[("class", "jv-scrubber-wrap")],
            children=[
              @web.vel(
                "label",
                attrs=[("class", "jv-sr-only"), ("for", "timeline-scrubber")],
                children=[@web.vtext("Timeline Frame Scrubber")],
              ),
              @web.vel(
                "input",
                attrs=[
                  ("id", "timeline-scrubber"),
                  ("class", "jv-scrubber"),
                  ("type", "range"),
                  ("min", "0"),
                  ("max", clip.total_frames.to_string()),
                  ("step", "1"),
                  ("value", model.current_frame.to_string()),
                  ("aria-label", "Timeline Frame Scrubber"),
                  ("aria-valuetext", model.scrubber_valuetext()),
                ],
              ),
              @web.vel(
                "output",
                attrs=[
                  ("id", "timeline-readout"),
                  ("class", "jv-mono jv-time-readout"),
                  ("for", "timeline-scrubber"),
                ],
                children=[@web.vtext(time_str)],
              ),
            ],
          ),
        ],
      ),
      @web.vel(
        "section",
        attrs=[
          ("id", "scene-state-caption"),
          ("class", "jv-scene-status"),
          ("aria-label", "Active Scene State"),
        ],
        children=[
          @web.vel(
            "span",
            attrs=[("class", "jv-status-item")],
            children=[
              @web.vtext("Clip: "),
              @web.vel("strong", attrs=[("id", "state-clip"), ("class", "jv-mono")], children=[
                @web.vtext(clip.label),
              ]),
            ],
          ),
          @web.vel(
            "span",
            attrs=[("class", "jv-status-item")],
            children=[
              @web.vtext("Checkpoint: "),
              @web.vel("strong", attrs=[("id", "state-checkpoint")], children=[
                @web.vtext(cp.label),
              ]),
            ],
          ),
          @web.vel(
            "span",
            attrs=[("class", "jv-status-item")],
            children=[
              @web.vtext("Bone: "),
              @web.vel("strong", attrs=[("id", "state-bone"), ("class", "jv-mono")], children=[
                @web.vtext(model.selected_bone),
              ]),
            ],
          ),
          @web.vel(
            "span",
            attrs=[("class", "jv-status-item")],
            children=[
              @web.vtext("Backend: "),
              @web.vel("strong", attrs=[("id", "state-backend"), ("class", "jv-mono")], children=[
                @web.vtext(model.backend.label()),
              ]),
            ],
          ),
          @web.vel(
            "span",
            attrs=[("class", "jv-status-item")],
            children=[
              @web.vtext("Rev: "),
              @web.vel("span", attrs=[("id", "state-revision"), ("class", "jv-mono")], children=[
                @web.vtext(model.revision_sha256.unsafe_substring(start=0, end=12)),
              ]),
            ],
          ),
        ],
      ),
    ],
  )
  @web.vel(
    "div",
    attrs=[("class", "jv-shell-experience"), ("data-surface-mode", "Experience")],
    children=[
      @web.vel("a", attrs=[("class", "jv-skip-link"), ("href", "#main-workspace")], children=[
        @web.vtext("Skip to viewport"),
      ]),
      render_header(model),
      @web.vel(
        "main",
        attrs=[
          ("id", "main-workspace"),
          ("class", "jv-exp-workspace"),
          ("data-inspector-open", if model.inspector_open { "true" } else { "false" }),
        ],
        children=[stage_column, render_inspector(model)],
      ),
      render_dialog(model),
      @web.vel(
        "div",
        attrs=[
          ("id", "live-polite"),
          ("class", "jv-sr-only"),
          ("aria-live", "polite"),
          ("aria-atomic", "true"),
        ],
        children=[@web.vtext(model.polite_live.message)],
      ),
      @web.vel(
        "div",
        attrs=[
          ("id", "live-assertive"),
          ("class", "jv-sr-only"),
          ("aria-live", "assertive"),
          ("aria-atomic", "true"),
        ],
        children=[@web.vtext(model.assertive_live.message)],
      ),
      @web.vel(
        "div",
        attrs=[("id", "toast-region"), ("class", "jv-toast-region"), ("aria-label", "Notifications")],
        children=[],
      ),
    ],
  )
}

///|
fn render_operate_surface(model : ShellModel) -> @web.VNode[ShellMsg] {
  let rows : Array[@web.VNode[ShellMsg]] = []
  for i = 0; i < 10 && i < model.assets.length(); i = i + 1 {
    let a = model.assets[i]
    rows.push(
      @web.vel(
        "tr",
        children=[
          @web.vel("td", attrs=[("class", "jv-mono")], children=[@web.vtext(a.id)]),
          @web.vel("td", attrs=[("class", "jv-mono")], children=[@web.vtext(a.label)]),
          @web.vel("td", children=[@web.vtext(a.kind)]),
          @web.vel(
            "td",
            children=[
              @web.vel(
                "span",
                attrs=[("class", "jv-status-item")],
                children=[
                  lunar_cell_icon(a.cell_state),
                  @web.vtext(a.cell_state.label()),
                ],
              ),
            ],
          ),
          @web.vel("td", children=[render_evidence_badge(a.verdict, context_label=a.label)]),
        ],
      ),
    )
  }
  @web.vel(
    "div",
    attrs=[("data-surface-mode", "Operate")],
    children=[
      render_header(model),
      @web.vel(
        "main",
        attrs=[("id", "main-workspace"), ("class", "jv-operate-main")],
        children=[
          @web.vel(
            "section",
            attrs=[("class", "jv-pane"), ("aria-label", "Asset and Blender Job Queue")],
            children=[
              @web.vel("h1", children=[@web.vtext("Asset and Evidence Workbench")]),
              @web.vel("p", children=[@web.vtext(model.fixture_scope)]),
              @web.vel(
                "div",
                attrs=[("class", "jv-link-row")],
                children=[
                  @web.vel(
                    "button",
                    attrs=[
                      ("id", "btn-operate-validate"),
                      ("type", "button"),
                      ("class", "jv-btn jv-btn-primary"),
                    ],
                    children=[@web.vtext("Validate GLB")],
                  ),
                  @web.vel(
                    "button",
                    attrs=[
                      ("id", "btn-operate-cancel"),
                      ("type", "button"),
                      ("class", "jv-btn jv-btn-outline"),
                    ],
                    children=[@web.vtext("Cancel Job")],
                  ),
                  @web.vel(
                    "button",
                    attrs=[
                      ("id", "btn-operate-restore"),
                      ("type", "button"),
                      ("class", "jv-btn jv-btn-tonal"),
                    ],
                    children=[@web.vtext("Restore Snapshot")],
                  ),
                ],
              ),
              @web.vel(
                "div",
                attrs=[("class", "jv-table-wrap")],
                children=[
                  @web.vel(
                    "table",
                    attrs=[("class", "jv-table"), ("id", "operate-candidate-table"), ("data-evidence-kind", "live-receipt-backed")],
                    children=[
                      @web.vel(
                        "thead",
                        children=[
                          @web.vel(
                            "tr",
                            children=[
                              @web.vel("th", attrs=[("scope", "col")], children=[@web.vtext("ID")]),
                              @web.vel("th", attrs=[("scope", "col")], children=[@web.vtext("Asset")]),
                              @web.vel("th", attrs=[("scope", "col")], children=[@web.vtext("Kind")]),
                              @web.vel("th", attrs=[("scope", "col")], children=[@web.vtext("Cell Phase")]),
                              @web.vel("th", attrs=[("scope", "col")], children=[@web.vtext("Verdict")]),
                            ],
                          ),
                        ],
                      ),
                      @web.vel("tbody", children=rows),
                    ],
                  ),
                ],
              ),
            ],
          ),
          render_inspector(model, compact_for_operate=true),
        ],
      ),
    ],
  )
}

///|
fn render_read_surface(model : ShellModel) -> @web.VNode[ShellMsg] {
  let ev_rows : Array[@web.VNode[ShellMsg]] = []
  for ev in model.evidence {
    ev_rows.push(
      @web.vel(
        "tr",
        children=[
          @web.vel("td", attrs=[("class", "jv-mono")], children=[@web.vtext(ev.requirement_id)]),
          @web.vel("td", children=[@web.vtext(ev.scope)]),
          @web.vel("td", children=[render_evidence_badge(ev.verdict, context_label=ev.requirement_id)]),
        ],
      ),
    )
  }
  let cp = model.active_checkpoint()
  @web.vel(
    "div",
    attrs=[("data-surface-mode", "Read")],
    children=[
      render_header(model),
      @web.vel(
        "main",
        attrs=[("id", "main-workspace"), ("class", "jv-read-main")],
        children=[
          @web.vel("h1", children=[@web.vtext("Shot Criteria and Provenance Report")]),
          @web.vel("p", children=[
            @web.vtext(
              "This report binds the pinned skinned glTF fixture to its deterministic checkpoints, strict-CSP rendering contracts, and non-upgradable ten-value evidence status ledger.",
            ),
          ]),
          @web.vel(
            "p",
            children=[
              @web.vtext("Revision digest: "),
              @web.vel("code", attrs=[("id", "read-revision-digest")], children=[
                @web.vtext(model.revision_sha256),
              ]),
            ],
          ),
          @web.vel("h2", children=[@web.vtext("Checkpoint Contact Preview")]),
          @web.vel(
            "figure",
            attrs=[("class", "jv-read-figure")],
            children=[
              @web.vel(
                "img",
                attrs=[
                  ("class", "jv-preview-img"),
                  ("src", cp.preview_url),
                  ("width", "960"),
                  ("height", "540"),
                  ("alt", "Captioned static contact sheet frame for " + cp.label),
                ],
              ),
              @web.vel("figcaption", children=[
                @web.vtext(cp.label + " · " + cp.description + " · " + model.fixture_scope),
              ]),
            ],
          ),
          @web.vel("h2", children=[@web.vtext("Live Candidate Evidence Traceability")]),
          @web.vel("p", children=[
            @web.vtext(
              "Rows below are populated strictly from digest-verified on-disk receipts keyed to the running tree; any unverified, missing, or stale entry renders unknown.",
            ),
          ]),
          @web.vel(
            "div",
            attrs=[("class", "jv-table-wrap")],
            children=[
              @web.vel(
                "table",
                attrs=[("class", "jv-table"), ("id", "live-candidate-evidence-table"), ("data-evidence-kind", "live-receipt-backed")],
                children=[
                  @web.vel(
                    "thead",
                    children=[
                      @web.vel(
                        "tr",
                        children=[
                          @web.vel("th", attrs=[("scope", "col")], children=[@web.vtext("Requirement")]),
                          @web.vel("th", attrs=[("scope", "col")], children=[@web.vtext("Evidence Scope")]),
                          @web.vel("th", attrs=[("scope", "col")], children=[@web.vtext("Verdict")]),
                        ],
                      ),
                    ],
                  ),
                  @web.vel("tbody", children=ev_rows),
                ],
              ),
            ],
          ),
          @web.vel(
            "p",
            children=[
              @web.vel(
                "a",
                attrs=[
                  ("class", "jv-btn jv-btn-primary"),
                  ("href", "/?theme=" + model.theme.attr_value()),
                ],
                children=[@web.vtext("Verify Provenance")],
              ),
            ],
          ),
        ],
      ),
    ],
  )
}

///|
fn render_persuade_surface(model : ShellModel) -> @web.VNode[ShellMsg] {
  let cp = model.active_checkpoint()
  @web.vel(
    "div",
    attrs=[("data-surface-mode", "Persuade")],
    children=[
      render_header(model),
      @web.vel(
        "main",
        attrs=[("id", "main-workspace"), ("class", "jv-persuade-main")],
        children=[
          @web.vel(
            "div",
            attrs=[("class", "jv-persuade-copy")],
            children=[
              @web.vel("h1", attrs=[("class", "jv-wordmark")], children=[
                @web.vtext("Jenevelle v4"),
              ]),
              @web.vel("p", children=[
                @web.vtext(
                  "Inspect pinned skinned glTF animation fixtures with strict CSP, deterministic Step fallback, and audited evidence provenance.",
                ),
              ]),
              @web.vel(
                "p",
                attrs=[("class", "jv-mono")],
                children=[@web.vtext(model.fixture_scope)],
              ),
              @web.vel(
                "a",
                attrs=[
                  ("id", "btn-open-scene"),
                  ("class", "jv-btn jv-btn-primary"),
                  ("href", "/?theme=" + model.theme.attr_value()),
                ],
                children=[@web.vtext("Open Scene")],
              ),
            ],
          ),
          @web.vel(
            "figure",
            attrs=[("class", "jv-read-figure")],
            children=[
              @web.vel(
                "img",
                attrs=[
                  ("class", "jv-preview-img"),
                  ("src", cp.preview_url),
                  ("width", "960"),
                  ("height", "540"),
                  ("alt", "Pinned Astralis skinned rig reference frame"),
                ],
              ),
              @web.vel("figcaption", children=[
                @web.vtext("Pinned reference checkpoint · Revision " + model.revision_sha256.unsafe_substring(start=0, end=12)),
              ]),
            ],
          ),
        ],
      ),
    ],
  )
}

///|
/// Pure MoonBit VNode tree for the active surface mode.
pub fn render_shell_vnode(model : ShellModel) -> @web.VNode[ShellMsg] {
  match model.surface {
    Experience => render_experience_surface(model)
    Operate => render_operate_surface(model)
    Read => render_read_surface(model)
    Persuade => render_persuade_surface(model)
  }
}

///|
fn parse_lunar_cell_state(raw : String) -> LunarCellState {
  match raw {
    "Running" => Running
    "Submitted" => Submitted
    "Abandoned" => Abandoned
    "Sealed" => Sealed
    "Reclaimed" => Reclaimed
    _ => Created
  }
}

///|
fn json_field_string(obj : Map[String, Json], key : String, fallback : String) -> String {
  match obj.get(key) {
    Some(String(s)) => s
    _ => fallback
  }
}

///|
fn escape_json_str(s : String) -> String {
  let buf = StringBuilder()
  for i = 0; i < s.length(); i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    if cu == 34 {
      buf.write_string("\\\"")
    } else if cu == 92 {
      buf.write_string("\\\\")
    } else if cu == 10 {
      buf.write_string("\\n")
    } else if cu == 13 {
      buf.write_string("\\r")
    } else if cu == 9 {
      buf.write_string("\\t")
    } else {
      buf.write_char(Int::unsafe_to_char(cu))
    }
  }
  buf.to_string()
}

///|
/// Applies digest-verified live candidate evidence JSON to a `ShellModel` (`R2-M01`).
/// When `live_evidence_json` is empty, invalid, or omits rows, EVERY candidate row
/// strictly remains `Unknown` (never hard-coded `Passed` or `Proved`).
pub fn apply_verified_evidence_json(
  model : ShellModel,
  live_evidence_json : String,
) -> ShellModel {
  if live_evidence_json.length() == 0 {
    return model
  }
  let parsed = @json.parse(live_evidence_json, reject_duplicate_keys=true) catch {
    _ => return model
  }
  let root = match parsed {
    Object(m) => m
    _ => return model
  }
  let next_evidence : Array[EvidenceRecord] = match root.get("evidence") {
    Some(Array(items)) =>
      if items.length() == 0 {
        model.evidence
      } else {
        let out : Array[EvidenceRecord] = []
        for idx = 0; idx < items.length(); idx = idx + 1 {
          match items[idx] {
            Object(em) => {
              let id = json_field_string(em, "id", "EV-" + (idx + 1).to_string())
              let req = json_field_string(em, "requirement_id", "SWB4-UNBOUND")
              let verdict_raw = json_field_string(em, "verdict", "unknown")
              let verdict = match EvidenceVerdict::parse(verdict_raw) {
                Some(v) => v
                None => Unknown
              }
              let scope = json_field_string(
                em,
                "scope",
                "unverified · missing receipt scope",
              )
              out.push({ id, requirement_id: req, verdict, scope })
            }
            _ => ()
          }
        }
        if out.length() > 0 { out } else { model.evidence }
      }
    _ => model.evidence
  }
  let next_assets : Array[AssetRow] = match root.get("assets") {
    Some(Array(items)) =>
      if items.length() == 0 {
        model.assets
      } else {
        let out : Array[AssetRow] = []
        for idx = 0; idx < items.length(); idx = idx + 1 {
          match items[idx] {
            Object(am) => {
              let id = json_field_string(am, "id", "asset-" + (idx + 1).to_string())
              let label = json_field_string(am, "label", "candidate_" + (idx + 1).to_string())
              let kind = json_field_string(am, "kind", "artifact")
              let cell_state = parse_lunar_cell_state(
                json_field_string(am, "cell_state", "Created"),
              )
              let verdict = match
                EvidenceVerdict::parse(json_field_string(am, "verdict", "unknown")) {
                Some(v) => v
                None => Unknown
              }
              out.push({ id, label, kind, cell_state, verdict })
            }
            _ => ()
          }
        }
        // Pad to 64 rows for virtual-list scrolling, strictly `Unknown` / `Created`
        for j = out.length(); j < 64; j = j + 1 {
          out.push({
            id: "asset-" + (j + 1).to_string(),
            label: "unverified_slot_" + (j + 1).to_string(),
            kind: "unverified-slot",
            cell_state: Created,
            verdict: Unknown,
          })
        }
        out
      }
    _ => model.assets
  }
  { ..model, evidence: next_evidence, assets: next_assets }
}

///|
fn serialize_hydration_state_json(model : ShellModel) -> String {
  let clip = model.active_clip()
  let cp = model.active_checkpoint()
  let buf = StringBuilder()
  buf.write_string("{\"sceneId\":\"")
  buf.write_string(escape_json_str(model.scene_id))
  buf.write_string("\",\"revisionSha256\":\"")
  buf.write_string(escape_json_str(model.revision_sha256))
  buf.write_string("\",\"surface\":\"")
  buf.write_string(escape_json_str(model.surface.label()))
  buf.write_string("\",\"theme\":\"")
  buf.write_string(escape_json_str(model.theme.attr_value()))
  buf.write_string("\",\"backend\":\"")
  buf.write_string(escape_json_str(model.backend.attr_value()))
  buf.write_string("\",\"reducedMotion\":")
  buf.write_string(if model.reduced_motion { "true" } else { "false" })
  buf.write_string(",\"clipId\":\"")
  buf.write_string(escape_json_str(clip.id))
  buf.write_string("\",\"totalFrames\":")
  buf.write_string(clip.total_frames.to_string())
  buf.write_string(",\"durationMs\":")
  buf.write_string(clip.duration_ms.to_string())
  buf.write_string(",\"currentFrame\":")
  buf.write_string(model.current_frame.to_string())
  buf.write_string(",\"checkpointIndex\":")
  buf.write_string(cp.index.to_string())
  buf.write_string(",\"selectedBone\":\"")
  buf.write_string(escape_json_str(model.selected_bone))
  buf.write_string("\",\"cameraBookmark\":{\"name\":\"")
  buf.write_string(escape_json_str(model.camera_bookmark.name))
  buf.write_string("\",\"yawDeg\":")
  buf.write_string(model.camera_bookmark.yaw_deg.to_string())
  buf.write_string(",\"pitchDeg\":")
  buf.write_string(model.camera_bookmark.pitch_deg.to_string())
  buf.write_string(",\"distanceCm\":")
  buf.write_string(model.camera_bookmark.distance_cm.to_string())
  buf.write_string("},\"inspectorOpen\":")
  buf.write_string(if model.inspector_open { "true" } else { "false" })
  buf.write_string(",\"liveAssets\":[")
  for i = 0; i < model.assets.length(); i = i + 1 {
    let a = model.assets[i]
    if i > 0 {
      buf.write_string(",")
    }
    buf.write_string("{\"id\":\"")
    buf.write_string(escape_json_str(a.id))
    buf.write_string("\",\"label\":\"")
    buf.write_string(escape_json_str(a.label))
    buf.write_string("\",\"verdict\":\"")
    buf.write_string(escape_json_str(a.verdict.label()))
    buf.write_string("\"}")
  }
  buf.write_string("]}")
  buf.to_string()
}

///|
/// Renders a complete HTML-first strict-CSP document (`SWB4-029`, `SWB4-037`).
/// All body markup passes through `@web.render_vnode_to_html` enforcing Jenevelle's
/// shared `SafetyError` policy (zero raw `<script>`/`<style>`, zero `on*`, zero `innerHTML`).
pub fn render_ssr_document(model : ShellModel) -> Result[String, @web.SafetyError] {
  let body_html = match @web.render_vnode_to_html(render_shell_vnode(model)) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let state_json = @web.escape_script_json(serialize_hydration_state_json(model))
  let page_title = @web.escape_html_text(
    model.scene_title + " · " + model.surface.label() + " · Jenevelle v4",
  )
  let doc = "<!DOCTYPE html>\n<html lang=\"en\" data-theme=\"" +
    model.theme.attr_value() +
    "\">\n<head>\n" +
    "  <meta charset=\"utf-8\">\n" +
    "  <meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n" +
    "  <meta http-equiv=\"Content-Security-Policy\" content=\"" +
    @web.escape_html_attr(strict_csp_meta_policy) +
    "\">\n" +
    "  <title>" +
    page_title +
    "</title>\n" +
    "  <link rel=\"stylesheet\" href=\"/assets/selune-v4.css\">\n" +
    "</head>\n<body>\n" +
    "<div id=\"jenevelle-root\">" +
    body_html +
    "</div>\n" +
    "<script id=\"jenevelle-v4-state\" type=\"application/json\">" +
    state_json +
    "</script>\n" +
    "<script type=\"module\" src=\"/assets/shell-runtime.mjs\"></script>\n" +
    "</body>\n</html>\n"
  Ok(doc)
}

///|
/// Routes an incoming HTTP path + theme query + verified on-disk evidence JSON
/// into a complete SSR HTML document (`R2-M01`).
pub fn render_route_document_with_evidence(
  route_path : String,
  theme_raw : String,
  query_raw : String,
  live_evidence_json : String,
) -> Result[String, @web.SafetyError] {
  let table = build_v4_route_table()
  let (route, _) = table.match_path(route_path, query=query_raw)
  let theme = ThemeMode::parse(theme_raw)
  let reduced = contains_ascii_ci(query_raw, "reduced=1") ||
    contains_ascii_ci(query_raw, "reduced=true")
  let static_only = contains_ascii_ci(query_raw, "backend=static")
  let webgpu_pref = contains_ascii_ci(query_raw, "backend=webgpu")
  let backend = if static_only {
    StaticFallback
  } else if webgpu_pref {
    WebGPU
  } else {
    WebGL2
  }
  let base_model = match route {
    ExperienceScene(clip_id~, checkpoint~, ..) =>
      default_pinned_scene_model(
        surface=Experience,
        theme~,
        reduced_motion=reduced,
        clip_id~,
        checkpoint_idx=checkpoint,
        backend~,
      )
    OperateWorkbench =>
      default_pinned_scene_model(surface=Operate, theme~, reduced_motion=reduced, backend~)
    ReadReport =>
      default_pinned_scene_model(surface=Read, theme~, reduced_motion=reduced, backend~)
    PersuadeEntry =>
      default_pinned_scene_model(surface=Persuade, theme~, reduced_motion=reduced, backend~)
    NotFound(_) =>
      default_pinned_scene_model(surface=Experience, theme~, reduced_motion=reduced, backend~)
  }
  let model = apply_verified_evidence_json(base_model, live_evidence_json)
  render_ssr_document(model)
}

///|
/// Routes an incoming HTTP path + theme query into a complete SSR HTML document.
/// With no verified receipt evidence supplied, all Live Candidate Evidence rows
/// strictly render `unknown` (`R2-M01`).
pub fn render_route_document(
  route_path : String,
  theme_raw : String,
  query_raw : String,
) -> Result[String, @web.SafetyError] {
  render_route_document_with_evidence(route_path, theme_raw, query_raw, "")
}

///|
/// Strict CSP & production shell safety audit (`SWB4-037`).
/// Rejects `eval(`, `new Function`, `innerHTML`, `outerHTML`, inline event handlers,
/// executable inline `<script>` tags, and external third-party font/script CDNs.
pub fn validate_csp_clean(html : String, js_source : String) -> Result[Unit, String] {
  if contains_ascii_ci(js_source, "eval(") {
    return Err("CSP violation: eval() found in runtime script")
  }
  if contains_ascii_ci(js_source, "new function") {
    return Err("CSP violation: new Function found in runtime script")
  }
  if contains_ascii_ci(js_source, "innerhtml") || contains_ascii_ci(js_source, "outerhtml") {
    return Err("CSP violation: innerHTML/outerHTML found in runtime script")
  }
  if contains_ascii_ci(html, "onclick=") ||
    contains_ascii_ci(html, "onload=") ||
    contains_ascii_ci(html, "onerror=") ||
    contains_ascii_ci(html, "javascript:") {
    return Err("CSP violation: inline event handler or javascript: URL in HTML")
  }
  if contains_ascii_ci(html, "unsafe-inline") || contains_ascii_ci(html, "unsafe-eval") {
    // Note: 'wasm-unsafe-eval' contains substring 'unsafe-eval'; allow only 'wasm-unsafe-eval'
    if contains_ascii_ci(html, "'unsafe-eval'") || contains_ascii_ci(html, "unsafe-inline") {
      return Err("CSP violation: unsafe-inline or 'unsafe-eval' directive found")
    }
  }
  if contains_ascii_ci(html, "fonts.googleapis.com") ||
    contains_ascii_ci(html, "cdn.jsdelivr.net") ||
    contains_ascii_ci(html, "unpkg.com") {
    return Err("CSP violation: external third-party CDN URL found")
  }
  // Check that every <script tag in HTML either has src= or type="application/json"
  let n = html.length()
  let mut i = 0
  while i + 7 < n {
    if contains_ascii_ci(html.unsafe_substring(start=i, end=i + 7), "<script") {
      let mut end_tag = i + 7
      while end_tag < n && html.code_unit_at(end_tag).to_int() != 62 {
        end_tag = end_tag + 1
      }
      let open_tag = html.unsafe_substring(start=i, end=end_tag)
      if !contains_ascii_ci(open_tag, "src=") &&
        !contains_ascii_ci(open_tag, "application/json") {
        return Err("CSP violation: executable inline <script> tag found")
      }
      i = end_tag + 1
    } else {
      i = i + 1
    }
  }
  Ok(())
}

///|
/// Verifies HTML-first semantic completeness without JavaScript (`SWB4-029`).
pub fn validate_semantic_first_response(
  html : String,
  expected_revision_sha256 : String,
) -> Result[Unit, String] {
  if !contains_ascii_ci(html, "<h1") {
    return Err("missing semantic <h1> heading in first HTML response")
  }
  if !contains_ascii_ci(html, "<nav") {
    return Err("missing semantic <nav> landmark in first HTML response")
  }
  if !contains_ascii_ci(html, "/clip/") || !contains_ascii_ci(html, "/checkpoint/") {
    return Err("missing clip or checkpoint navigation links in first HTML response")
  }
  if !contains_ascii_ci(html, expected_revision_sha256) {
    return Err("missing scene revision SHA-256 digest in first HTML response")
  }
  if !contains_ascii_ci(html, "validation summary") {
    return Err("missing validation summary in first HTML response")
  }
  if !contains_ascii_ci(html, "<img") || !contains_ascii_ci(html, "checkpoint-") {
    return Err("missing static checkpoint preview image in first HTML response")
  }
  Ok(())
}

///|
fn count_occurrences(haystack : String, needle : String) -> Int {
  let hn = haystack.length()
  let nn = needle.length()
  if nn == 0 || nn > hn {
    return 0
  }
  let mut count = 0
  let mut i = 0
  while i <= hn - nn {
    let mut ok = true
    for j = 0; j < nn; j = j + 1 {
      if haystack.code_unit_at(i + j) != needle.code_unit_at(j) {
        ok = false
        break
      }
    }
    if ok {
      count = count + 1
      i = i + nn
    } else {
      i = i + 1
    }
  }
  count
}

///|
/// Verifies Impeccable surface primary action and copy discipline (`SWB4-036`).
pub fn validate_surface_primary_action(
  surface : SurfaceMode,
  html : String,
) -> Result[Unit, String] {
  let expected = surface.primary_action_label()
  if !contains_ascii_ci(html, expected) &&
    !(surface == Experience && contains_ascii_ci(html, "step frame")) {
    return Err(
      "missing declared primary action '" +
      expected +
      "' for surface " +
      surface.label(),
    )
  }
  if surface == Persuade {
    let primary_cta_count = count_occurrences(html, "jv-btn-primary")
    if primary_cta_count != 1 {
      return Err(
        "Persuade surface must have exactly one primary CTA, found " +
        primary_cta_count.to_string(),
      )
    }
  }
  if surface == Read {
    let h1_count = count_occurrences(html, "<h1")
    if h1_count != 1 {
      return Err(
        "Read surface must not repeat top-level heading banners (found " +
        h1_count.to_string() +
        " <h1> tags)",
      )
    }
  }
  Ok(())
}
