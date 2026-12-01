///|
/// Atomic, Deterministic, Idempotent Post-Cell / Post-Wave Dreamscape KG Sync.
/// Supports both `dreamscape sync ...` (`selune dreamscape sync ...`) and
/// `dreamscape kg sync-cell ...`, updating the authoritative SSD SQLite KG
/// (`kg.sqlite`) via `@ramdisk.kg_apply_delta` under the unified state
/// publication lock, with optional atomic `0400` read-only tmpfs hydration.

///|
fn kg_sync_lex_cmp(a : String, b : String) -> Int {
  let ca = a.to_array()
  let cb = b.to_array()
  let n = if ca.length() < cb.length() { ca.length() } else { cb.length() }
  for i = 0; i < n; i = i + 1 {
    if ca[i] < cb[i] {
      return -1
    }
    if ca[i] > cb[i] {
      return 1
    }
  }
  if ca.length() < cb.length() {
    -1
  } else if ca.length() > cb.length() {
    1
  } else {
    0
  }
}

///|
fn kg_sync_dedup_sorted(items : Array[String]) -> Array[String] {
  let copy = items.copy()
  copy.sort_by(kg_sync_lex_cmp)
  let out : Array[String] = []
  for item in copy {
    if out.length() == 0 || out[out.length() - 1] != item {
      out.push(item)
    }
  }
  out
}

///|
fn compute_cell_sync_digest(
  workspace : String,
  wave : String,
  cell_id : String,
  status : String,
  sorted_artifacts : Array[String],
  sorted_receipts : Array[String],
  timestamp_ms : Int64?,
  summary : String,
) -> String {
  let sb = StringBuilder()
  sb.write_string("dreamscape.cell_sync.v1")
  sb.write_char('|')
  sb.write_string(workspace)
  sb.write_char('|')
  sb.write_string(wave)
  sb.write_char('|')
  sb.write_string(cell_id)
  sb.write_char('|')
  sb.write_string(status)
  sb.write_char('|')
  match timestamp_ms {
    Some(ts) => sb.write_string(ts.to_string())
    None => sb.write_string("auto")
  }
  sb.write_char('|')
  sb.write_string(summary)
  sb.write_string("|A:")
  sb.write_string(sorted_artifacts.length().to_string())
  for a in sorted_artifacts {
    sb.write_char('|')
    sb.write_string(a.length().to_string())
    sb.write_char(':')
    sb.write_string(a)
  }
  sb.write_string("|R:")
  sb.write_string(sorted_receipts.length().to_string())
  for r in sorted_receipts {
    sb.write_char('|')
    sb.write_string(r.length().to_string())
    sb.write_char(':')
    sb.write_string(r)
  }
  @ramdisk.sha256_hex(sb.to_string())
}

///|
struct KgSyncLiveSnapshot {
  live_meta : @ramdisk.KgMeta?
  base_generation : Int64
  existing_sync_digest : String?
  existing_synced_at : String?
  prior_cell_props : Array[(String, String, String)]
  prior_cell_edges : Array[(String, String, String)]
  base_delta_id_used : Bool
}

///|
fn kg_sync_read_live_snapshot(
  ssd_kg_path : String,
  workspace : String,
  cell_node_id : String,
  base_delta_id : String,
) -> Result[KgSyncLiveSnapshot, @ramdisk.DreamscapeError] {
  if !@ramdisk.is_file(ssd_kg_path) {
    return Ok({
      live_meta: None,
      base_generation: 0L,
      existing_sync_digest: None,
      existing_synced_at: None,
      prior_cell_props: [],
      prior_cell_edges: [],
      base_delta_id_used: false,
    })
  }
  match @ramdisk.sql_open(ssd_kg_path, read_only=true) {
    Err(e) => Err(e)
    Ok(db) => {
      defer db.close()
      let live_meta = match @ramdisk.kg_read_meta(db, workspace) {
        Err(e) => return Err(e)
        Ok(m) => m
      }
      let base_generation = match live_meta {
        Some(m) => m.generation
        None => 0L
      }
      if live_meta is None {
        return Ok({
          live_meta: None,
          base_generation: 0L,
          existing_sync_digest: None,
          existing_synced_at: None,
          prior_cell_props: [],
          prior_cell_edges: [],
          base_delta_id_used: false,
        })
      }
      let prior_cell_props : Array[(String, String, String)] = []
      let mut existing_sync_digest : String? = None
      let mut existing_synced_at : String? = None
      let st_p = match
        db.prepare(
          "SELECT prop_name, prop_value FROM ont_entity_props WHERE workspace_id = ?1 AND entity_id = ?2 ORDER BY prop_name ASC, prop_value ASC;",
        ) {
        Err(e) => return Err(e)
        Ok(s) => s
      }
      let _ = st_p.bind_text(1, workspace)
      let _ = st_p.bind_text(2, cell_node_id)
      while st_p.step() == @ramdisk.SQLITE_ROW {
        let pname = st_p.col_text(0)
        let pval = st_p.col_text(1)
        prior_cell_props.push((cell_node_id, pname, pval))
        if pname == "sync_digest" {
          existing_sync_digest = Some(pval)
        } else if pname == "synced_at_ms" {
          existing_synced_at = Some(pval)
        }
      }
      st_p.finalize()

      let prior_cell_edges : Array[(String, String, String)] = []
      let st_e = match
        db.prepare(
          "SELECT rel, dst_id FROM kg_edges WHERE workspace_id = ?1 AND src_id = ?2 AND (rel = 'cell_produced_artifact' OR rel = 'cell_attested_receipt') ORDER BY rel ASC, dst_id ASC;",
        ) {
        Err(e) => return Err(e)
        Ok(s) => s
      }
      let _ = st_e.bind_text(1, workspace)
      let _ = st_e.bind_text(2, cell_node_id)
      while st_e.step() == @ramdisk.SQLITE_ROW {
        prior_cell_edges.push((cell_node_id, st_e.col_text(0), st_e.col_text(1)))
      }
      st_e.finalize()

      let st_d = match
        db.prepare(
          "SELECT 1 FROM kg_delta_log WHERE workspace_id = ?1 AND delta_id = ?2;",
        ) {
        Err(e) => return Err(e)
        Ok(s) => s
      }
      let _ = st_d.bind_text(1, workspace)
      let _ = st_d.bind_text(2, base_delta_id)
      let base_delta_id_used = st_d.step() == @ramdisk.SQLITE_ROW
      st_d.finalize()

      Ok({
        live_meta,
        base_generation,
        existing_sync_digest,
        existing_synced_at,
        prior_cell_props,
        prior_cell_edges,
        base_delta_id_used,
      })
    }
  }
}

///|
fn kg_sync_open_verified_hydrate_dir(
  target_mount : String,
  workspace : String,
) -> Result[(@ramdisk.PinnedMountDir, String), @ramdisk.DreamscapeError] {
  if @ramdisk.is_symlink(target_mount) {
    return Err(MountInvalid("refusing symlink scratch mount: " + target_mount))
  }
  let (expected_dev_id, mount_stat) = match
    verify_registered_tmpfs_mount(target_mount) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let origin_check = @ramdisk.select_read_origin(
    Some(mount_stat),
    expected_dev_id,
    Some(1L),
    1L,
  )
  if origin_check.origin != RamTmpfsProjection {
    let reason = match origin_check.fallback_reason {
      Some(r) => r.label()
      None => "tmpfs_ineligible"
    }
    if reason == "tmpfs_block_pressure" || reason == "tmpfs_inode_pressure" {
      return Err(
        CapacityExceeded(
          "refusing kg sync --hydrate on '" +
          target_mount +
          "': tmpfs occupancy exceeds 80 percent cutover (" +
          reason +
          ")",
        ),
      )
    }
    return Err(
      MountInvalid(
        "refusing kg sync --hydrate on '" + target_mount + "': " + reason,
      ),
    )
  }
  let expected_mnt_id = match lookup_expected_mount_identity(target_mount) {
    Ok(Some((_, mnt))) => mnt
    Ok(None) => 0L
    Err(e) => return Err(e)
  }
  let require_tmpfs = cli_mount_stat_override.val is None
  let pin_dev = if require_tmpfs { expected_dev_id } else { 0L }
  let pin_mnt = if require_tmpfs { expected_mnt_id } else { 0L }
  let mount_dir = match
    @ramdisk.open_mount_dirfd(
      target_mount,
      expected_dev_id=pin_dev,
      expected_mnt_id=pin_mnt,
      require_tmpfs~,
    ) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  let ctx_rel = "context"
  let ws_ctx_rel = "context/" + workspace
  match ensure_private_dir_0700_at_dirfd(mount_dir, ctx_rel) {
    Err(e) => {
      mount_dir.close()
      return Err(e)
    }
    Ok(_) => ()
  }
  match ensure_private_dir_0700_at_dirfd(mount_dir, ws_ctx_rel) {
    Err(e) => {
      mount_dir.close()
      return Err(e)
    }
    Ok(_) => ()
  }
  if require_tmpfs {
    match mount_dir.stat(ws_ctx_rel) {
      Ok(cst) if cst.kind == 2 && cst.dev_id == expected_dev_id => ()
      _ => {
        mount_dir.close()
        return Err(
          MountInvalid(
            "context projection directory '" +
            ws_ctx_rel +
            "' does not reside on registered tmpfs dev_id=" +
            expected_dev_id.to_string(),
          ),
        )
      }
    }
  }
  Ok((mount_dir, ws_ctx_rel + "/kg.sqlite"))
}

///|
fn kg_sync_verify_ram_projection(
  mount_dir : @ramdisk.PinnedMountDir,
  target_mount : String,
  ram_kg_rel : String,
  workspace : String,
  expected_meta : @ramdisk.KgMeta,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  match mount_dir.stat(ram_kg_rel) {
    Err(e) => return Err(e)
    Ok(st) =>
      if st.kind != 1 || st.dev_id != st.base_dev_id || (st.mode & 0o777) != 0o400 {
        return Err(
          StorageError(
            "hydrated KG projection failed post-publish confinement/mode verification",
          ),
        )
      }
  }
  let ram_live_path = @ramdisk.path_join(target_mount, ram_kg_rel)
  match @ramdisk.sql_open(ram_live_path, read_only=true) {
    Err(e) => Err(e)
    Ok(rdb) => {
      defer rdb.close()
      match cli_query_pragma_text(rdb, "PRAGMA integrity_check;") {
        Err(e) => return Err(e)
        Ok(ic) =>
          if ic != "ok" && ic != "OK" {
            return Err(
              CorruptStorage(
                "published RAM KG projection failed integrity_check: " + ic,
              ),
            )
          }
      }
      match @ramdisk.kg_read_meta(rdb, workspace) {
        Err(e) => Err(e)
        Ok(Some(rm)) =>
          if rm.generation != expected_meta.generation ||
            !@ramdisk.constant_time_eq_str(
              rm.graph_digest,
              expected_meta.graph_digest,
            ) {
            Err(
              CorruptStorage(
                "published RAM KG projection disagrees with published SSD generation/digest",
              ),
            )
          } else {
            Ok(())
          }
        Ok(None) =>
          Err(CorruptStorage("published RAM KG projection missing kg_meta"))
      }
    }
  }
}

///|
fn kg_sync_format_output(
  workspace : String,
  wave : String,
  cell_id : String,
  cell_node_id : String,
  wave_node_id : String,
  status : String,
  artifacts : Array[String],
  receipts : Array[String],
  synced_at_ms : String,
  sync_digest : String,
  delta_id : String,
  idempotent_replay : Bool,
  meta : @ramdisk.KgMeta,
  ssd_kg_path : String,
  ram_kg_path : String,
  kg_hydrated : Bool,
  json : Bool,
) -> CliOutput {
  if json {
    let fields : Array[(String, String)] = [
      ("ok", "true"),
      ("command", @ramdisk.json_quote("kg sync-cell")),
      ("workspace", @ramdisk.json_quote(workspace)),
      ("wave", @ramdisk.json_quote(wave)),
      ("cell_id", @ramdisk.json_quote(cell_id)),
      ("cell_node_id", @ramdisk.json_quote(cell_node_id)),
      ("wave_node_id", @ramdisk.json_quote(wave_node_id)),
      ("status", @ramdisk.json_quote(status)),
      ("artifacts", @ramdisk.json_str_array(artifacts)),
      ("receipts", @ramdisk.json_str_array(receipts)),
      ("synced_at_ms", synced_at_ms),
      ("sync_digest", @ramdisk.json_quote(sync_digest)),
      ("delta_id", @ramdisk.json_quote(delta_id)),
      ("idempotent_replay", if idempotent_replay { "true" } else { "false" }),
      ("generation", meta.generation.to_string()),
      ("graph_digest", @ramdisk.json_quote(meta.graph_digest)),
      ("kg_hydrated", if kg_hydrated { "true" } else { "false" }),
      ("ssd_path", @ramdisk.json_quote(ssd_kg_path)),
    ]
    if kg_hydrated && ram_kg_path.length() > 0 {
      fields.push(("ram_path", @ramdisk.json_quote(ram_kg_path)))
    }
    return cli_ok(@ramdisk.json_kv_obj(fields))
  }
  let replay_tag = if idempotent_replay { " (idempotent replay)" } else { "" }
  let hyd_tag = if kg_hydrated { " hydrated=" + ram_kg_path } else { "" }
  cli_ok(
    "kg sync-cell workspace=" +
    workspace +
    " wave=" +
    wave +
    " cell=" +
    cell_id +
    " status=" +
    status +
    " generation=" +
    meta.generation.to_string() +
    " digest=" +
    meta.graph_digest +
    hyd_tag +
    replay_tag,
  )
}

///|
fn handle_kg_sync_cell(
  workspace : String,
  cell_id : String,
  wave : String,
  status : String,
  artifacts : Array[String],
  receipts : Array[String],
  timestamp_ms : Int64?,
  summary : String,
  hydrate : Bool,
  mount : String,
  state_dir : String,
  json : Bool,
) -> CliOutput {
  if state_dir.length() > 0 {
    let prev = cli_state_root_override.val
    cli_state_root_override.val = state_dir
    defer {
      cli_state_root_override.val = prev
    }
    return v030_with_state_pub_lock(get_state_root(), json, fn() {
      handle_kg_sync_cell_locked(
        workspace, cell_id, wave, status, artifacts, receipts, timestamp_ms, summary,
        hydrate, mount, json,
      )
    })
  }
  v030_with_state_pub_lock(get_state_root(), json, fn() {
    handle_kg_sync_cell_locked(
      workspace, cell_id, wave, status, artifacts, receipts, timestamp_ms, summary,
      hydrate, mount, json,
    )
  })
}

///|
fn handle_kg_sync_cell_locked(
  workspace : String,
  cell_id : String,
  wave : String,
  status : String,
  artifacts : Array[String],
  receipts : Array[String],
  timestamp_ms : Int64?,
  summary : String,
  hydrate : Bool,
  mount : String,
  json : Bool,
) -> CliOutput {
  let sorted_artifacts = kg_sync_dedup_sorted(artifacts)
  let sorted_receipts = kg_sync_dedup_sorted(receipts)
  let sync_digest = compute_cell_sync_digest(
    workspace, wave, cell_id, status, sorted_artifacts, sorted_receipts,
    timestamp_ms, summary,
  )
  let base_delta_id = "cell-sync:" + sync_digest[:32].to_owned()
  let wave_node_id = "wave:" + wave
  let cell_node_id = "cell:" + wave + ":" + cell_id

  let ws_dir = workspace_state_dir(workspace)
  match @ramdisk.mkdir_p(ws_dir, mode=0o700) {
    Err(e) => return cli_err(e, json)
    Ok(_) => ()
  }
  let ssd_kg_path = workspace_kg_db_path(workspace)
  if @ramdisk.is_symlink(ssd_kg_path) {
    return cli_err(
      StorageError("refusing symlink KG database path: " + ssd_kg_path),
      json,
    )
  }

  let live = match
    kg_sync_read_live_snapshot(ssd_kg_path, workspace, cell_node_id, base_delta_id) {
    Err(e) => return cli_err(e, json)
    Ok(s) => s
  }
  let target_mount = if mount.length() > 0 { mount } else { get_scratch_mount() }

  // Idempotent replay fast-path: cell record already matches `sync_digest` on SSD!
  match (live.live_meta, live.existing_sync_digest) {
    (Some(cur_meta), Some(existing_dig)) if @ramdisk.constant_time_eq_str(
      existing_dig, sync_digest,
    ) => {
      let mut ram_live_path = ""
      if hydrate {
        let (mount_dir, ram_kg_rel) = match
          kg_sync_open_verified_hydrate_dir(target_mount, workspace) {
          Err(e) => return cli_err(e, json)
          Ok(v) => v
        }
        defer mount_dir.close()
        ram_live_path = @ramdisk.path_join(target_mount, ram_kg_rel)
        let already_synced = match
          kg_sync_verify_ram_projection(
            mount_dir, target_mount, ram_kg_rel, workspace, cur_meta,
          ) {
          Ok(_) => true
          Err(_) => false
        }
        if !already_synced {
          let suffix = match @ramdisk.os_random_hex(12) {
            Ok(s) => s
            Err(e) => return cli_err(e, json)
          }
          let db_bytes = match
            @ramdisk.read_file_confined(
              ws_dir,
              "kg.sqlite",
              max_bytes=268_435_456,
            ) {
            Ok(b) => b
            Err(e) => return cli_err(e, json)
          }
          let staged_ram_rel = ram_kg_rel + ".hydrate." + suffix
          let mut ram_published = false
          defer {
            if !ram_published {
              ignore(mount_dir.unlink(staged_ram_rel, ignore_missing=true))
            }
          }
          match mount_dir.write_file(staged_ram_rel, db_bytes, mode=0o600) {
            Err(e) => return cli_err(e, json)
            Ok(_) => ()
          }
          match mount_dir.chmod_fsync(staged_ram_rel, 0o400) {
            Err(e) => return cli_err(e, json)
            Ok(_) => ()
          }
          if cli_kg_hydrate_fail_override.val {
            return cli_err(
              StorageError(
                "injected KG hydration projection failure before atomic publish",
              ),
              json,
            )
          }
          match mount_dir.rename(staged_ram_rel, ram_kg_rel) {
            Err(e) => return cli_err(e, json)
            Ok(_) => ram_published = true
          }
          match cli_remove_sqlite_sidecars_at_dirfd(mount_dir, ram_kg_rel) {
            Err(e) => return cli_err(e, json)
            Ok(_) => ()
          }
          match
            kg_sync_verify_ram_projection(
              mount_dir, target_mount, ram_kg_rel, workspace, cur_meta,
            ) {
            Err(e) => return cli_err(e, json)
            Ok(_) => ()
          }
        }
      }
      let recorded_ts = match live.existing_synced_at {
        Some(s) => s
        None =>
          match timestamp_ms {
            Some(ts) => ts.to_string()
            None => "0"
          }
      }
      return kg_sync_format_output(
        workspace,
        wave,
        cell_id,
        cell_node_id,
        wave_node_id,
        status,
        sorted_artifacts,
        sorted_receipts,
        recorded_ts,
        sync_digest,
        base_delta_id,
        true,
        cur_meta,
        ssd_kg_path,
        ram_live_path,
        hydrate,
        json,
      )
    }
    _ => ()
  }

  let effective_ts_ms = match timestamp_ms {
    Some(ts) => ts
    None => @ramdisk.clock_realtime_ms()
  }
  let delta_id = if live.base_delta_id_used {
    base_delta_id + ":g" + live.base_generation.to_string()
  } else {
    base_delta_id
  }
  let source_id = "dreamscape://cell-sync/" + workspace

  let upsert_classes : Array[@ramdisk.OntClassInput] = [
    { class_id: "CellWave", parent_class_id: None, extra_parents: [], rank_cert: Some(1L) },
    { class_id: "CellRun", parent_class_id: None, extra_parents: [], rank_cert: Some(1L) },
    {
      class_id: "CellArtifact",
      parent_class_id: None,
      extra_parents: [],
      rank_cert: Some(1L),
    },
    {
      class_id: "CellReceipt",
      parent_class_id: None,
      extra_parents: [],
      rank_cert: Some(1L),
    },
  ]
  let upsert_relations : Array[@ramdisk.OntRelationInput] = [
    {
      rel_name: "cell_in_wave",
      domain_class: "CellRun",
      range_class: "CellWave",
      min_card: 0,
      max_card: -1,
    },
    {
      rel_name: "cell_produced_artifact",
      domain_class: "CellRun",
      range_class: "CellArtifact",
      min_card: 0,
      max_card: -1,
    },
    {
      rel_name: "cell_attested_receipt",
      domain_class: "CellRun",
      range_class: "CellReceipt",
      min_card: 0,
      max_card: -1,
    },
  ]
  let upsert_properties : Array[@ramdisk.OntPropertyInput] = [
    { class_id: "CellRun", prop_name: "cell_id", value_type: "string", min_card: 0, max_card: 1 },
    { class_id: "CellRun", prop_name: "wave_id", value_type: "string", min_card: 0, max_card: 1 },
    { class_id: "CellRun", prop_name: "status", value_type: "string", min_card: 0, max_card: 1 },
    { class_id: "CellRun", prop_name: "synced_at_ms", value_type: "int", min_card: 0, max_card: 1 },
    { class_id: "CellRun", prop_name: "sync_digest", value_type: "string", min_card: 0, max_card: 1 },
    { class_id: "CellRun", prop_name: "summary", value_type: "string", min_card: 0, max_card: 1 },
    {
      class_id: "CellArtifact",
      prop_name: "artifact_path",
      value_type: "string",
      min_card: 0,
      max_card: 1,
    },
    {
      class_id: "CellReceipt",
      prop_name: "receipt_digest",
      value_type: "string",
      min_card: 0,
      max_card: 1,
    },
  ]

  let upsert_nodes : Array[@ramdisk.KgNodeInput] = [
    {
      node_id: wave_node_id,
      kind: "CellWave",
      label: "Wave " + wave,
      community_id: Some("waves"),
      god_rank: None,
      source_id,
      source_rev: delta_id,
      trust_class: VerifiedReceipt,
    },
    {
      node_id: cell_node_id,
      kind: "CellRun",
      label: cell_id + " [" + status + "]",
      community_id: Some(wave),
      god_rank: None,
      source_id,
      source_rev: delta_id,
      trust_class: VerifiedReceipt,
    },
  ]
  let upsert_edges : Array[@ramdisk.KgEdgeInput] = [
    {
      src_id: cell_node_id,
      rel: "cell_in_wave",
      dst_id: wave_node_id,
      source_id,
      source_rev: delta_id,
      trust_class: VerifiedReceipt,
    },
  ]
  let upsert_entity_types : Array[@ramdisk.OntEntityTypeInput] = [
    { entity_id: wave_node_id, class_id: "CellWave" },
    { entity_id: cell_node_id, class_id: "CellRun" },
  ]
  let upsert_entity_props : Array[@ramdisk.OntEntityPropInput] = [
    { entity_id: cell_node_id, prop_name: "cell_id", prop_value: cell_id, value_type: "string" },
    { entity_id: cell_node_id, prop_name: "wave_id", prop_value: wave, value_type: "string" },
    { entity_id: cell_node_id, prop_name: "status", prop_value: status, value_type: "string" },
    {
      entity_id: cell_node_id,
      prop_name: "synced_at_ms",
      prop_value: effective_ts_ms.to_string(),
      value_type: "int",
    },
    {
      entity_id: cell_node_id,
      prop_name: "sync_digest",
      prop_value: sync_digest,
      value_type: "string",
    },
  ]
  if summary.length() > 0 {
    upsert_entity_props.push({
      entity_id: cell_node_id,
      prop_name: "summary",
      prop_value: summary,
      value_type: "string",
    })
  }
  for art in sorted_artifacts {
    let art_id = "artifact:" +
      @ramdisk.sha256_hex("artifact|" + art)[:16].to_owned()
    upsert_nodes.push({
      node_id: art_id,
      kind: "CellArtifact",
      label: art,
      community_id: Some(wave),
      god_rank: None,
      source_id,
      source_rev: delta_id,
      trust_class: VerifiedReceipt,
    })
    upsert_edges.push({
      src_id: cell_node_id,
      rel: "cell_produced_artifact",
      dst_id: art_id,
      source_id,
      source_rev: delta_id,
      trust_class: VerifiedReceipt,
    })
    upsert_entity_types.push({ entity_id: art_id, class_id: "CellArtifact" })
    upsert_entity_props.push({
      entity_id: art_id,
      prop_name: "artifact_path",
      prop_value: art,
      value_type: "string",
    })
  }
  for rec in sorted_receipts {
    let rec_id = "receipt:" +
      @ramdisk.sha256_hex("receipt|" + rec)[:16].to_owned()
    upsert_nodes.push({
      node_id: rec_id,
      kind: "CellReceipt",
      label: rec,
      community_id: Some(wave),
      god_rank: None,
      source_id,
      source_rev: delta_id,
      trust_class: VerifiedReceipt,
    })
    upsert_edges.push({
      src_id: cell_node_id,
      rel: "cell_attested_receipt",
      dst_id: rec_id,
      source_id,
      source_rev: delta_id,
      trust_class: VerifiedReceipt,
    })
    upsert_entity_types.push({ entity_id: rec_id, class_id: "CellReceipt" })
    upsert_entity_props.push({
      entity_id: rec_id,
      prop_name: "receipt_digest",
      prop_value: rec,
      value_type: "string",
    })
  }

  let delta : @ramdisk.KgDeltaBatch = {
    workspace_id: workspace,
    delta_id,
    expected_base_generation: live.base_generation,
    new_ontology_version: None,
    ranking_profile: None,
    delete_nodes: [],
    delete_edges: live.prior_cell_edges,
    delete_classes: [],
    delete_subclass_edges: [],
    delete_disjoint: [],
    delete_relations: [],
    delete_properties: [],
    delete_entity_types: [],
    delete_entity_props: live.prior_cell_props,
    upsert_nodes,
    upsert_edges,
    upsert_classes,
    upsert_subclass_edges: [],
    upsert_disjoint: [],
    upsert_relations,
    upsert_properties,
    upsert_entity_types,
    upsert_entity_props,
  }

  let suffix = match @ramdisk.os_random_hex(12) {
    Ok(s) => s
    Err(e) => return cli_err(e, json)
  }
  let staged_ssd_name = ".kg.sync." + suffix + ".sqlite"
  let staged_ssd_path = @ramdisk.path_join(ws_dir, staged_ssd_name)
  let mut ssd_published = false
  defer {
    if !ssd_published {
      cli_cleanup_staged_sqlite(staged_ssd_path)
    }
  }

  // Backup existing authoritative SSD `kg.sqlite` into staged file so all
  // pre-existing domain ontology/nodes/edges are preserved intact!
  if @ramdisk.is_file(ssd_kg_path) {
    let copy_res : Result[Unit, @ramdisk.DreamscapeError] = match
      @ramdisk.sql_open(ssd_kg_path, read_only=true) {
      Err(e) => Err(e)
      Ok(existing_db) => {
        defer existing_db.close()
        existing_db.backup_to_file(staged_ssd_path)
      }
    }
    match copy_res {
      Err(e) => return cli_err(e, json)
      Ok(_) => ()
    }
  }

  let staged_meta_res : Result[@ramdisk.KgMeta, @ramdisk.DreamscapeError] = match
    @ramdisk.sql_open(staged_ssd_path, read_only=false) {
    Err(e) => Err(e)
    Ok(sdb) => {
      defer sdb.close()
      match @ramdisk.kg_init_schema(sdb, mode=SsdAuthoritative) {
        Err(e) => Err(e)
        Ok(_) =>
          match @ramdisk.kg_apply_delta(sdb, delta) {
            Err(e) => Err(e)
            Ok(m) =>
              match cli_query_pragma_text(sdb, "PRAGMA journal_mode = DELETE;") {
                Err(e) => Err(e)
                Ok(_) =>
                  match cli_query_pragma_text(sdb, "PRAGMA integrity_check;") {
                    Err(e) => Err(e)
                    Ok(ic) =>
                      if ic != "ok" && ic != "OK" {
                        Err(
                          CorruptStorage(
                            "staged KG database failed integrity_check: " + ic,
                          ),
                        )
                      } else {
                        match @ramdisk.kg_verify_schema(sdb) {
                          Err(e) => Err(e)
                          Ok(_) =>
                            match @ramdisk.compute_graph_digest(sdb, workspace) {
                              Err(e) => Err(e)
                              Ok(dig) =>
                                if !@ramdisk.constant_time_eq_str(
                                    dig, m.graph_digest,
                                  ) {
                                  Err(
                                    CorruptStorage(
                                      "staged KG graph_digest mismatch before atomic publish",
                                    ),
                                  )
                                } else {
                                  Ok(m)
                                }
                            }
                        }
                      }
                  }
              }
          }
      }
    }
  }
  let meta = match staged_meta_res {
    Ok(m) => m
    Err(e) => return cli_err(e, json)
  }
  match cli_remove_sqlite_sidecars(staged_ssd_path) {
    Err(e) => return cli_err(e, json)
    Ok(_) => ()
  }
  match @ramdisk.chmod(staged_ssd_path, 0o600) {
    Err(e) => return cli_err(e, json)
    Ok(_) => ()
  }
  match @ramdisk.fsync_path(staged_ssd_path) {
    Err(e) => return cli_err(e, json)
    Ok(_) => ()
  }

  if hydrate {
    let (mount_dir, ram_kg_rel) = match
      kg_sync_open_verified_hydrate_dir(target_mount, workspace) {
      Err(e) => return cli_err(e, json)
      Ok(v) => v
    }
    defer mount_dir.close()

    let db_bytes = match
      @ramdisk.read_file_confined(
        ws_dir,
        staged_ssd_name,
        max_bytes=268_435_456,
      ) {
      Ok(b) => b
      Err(e) => return cli_err(e, json)
    }
    let staged_ram_rel = ram_kg_rel + ".hydrate." + suffix
    let mut ram_published = false
    defer {
      if !ram_published {
        ignore(mount_dir.unlink(staged_ram_rel, ignore_missing=true))
      }
    }
    match mount_dir.write_file(staged_ram_rel, db_bytes, mode=0o600) {
      Err(e) => return cli_err(e, json)
      Ok(_) => ()
    }
    match mount_dir.chmod_fsync(staged_ram_rel, 0o400) {
      Err(e) => return cli_err(e, json)
      Ok(_) => ()
    }
    if cli_kg_hydrate_fail_override.val {
      return cli_err(
        StorageError(
          "injected KG hydration projection failure before atomic generation publish",
        ),
        json,
      )
    }
    match read_live_kg_generation_opt(ssd_kg_path, workspace) {
      Err(e) => return cli_err(e, json)
      Ok(live_gen_now) =>
        if live_gen_now.unwrap_or(0L) != live.base_generation {
          return cli_err(
            StaleGeneration(
              "live SSD KG generation changed concurrently before atomic publish",
            ),
            json,
          )
        }
    }
    match register_cli_workspace(workspace) {
      Err(e) => return cli_err(e, json)
      Ok(_) => ()
    }
    match @ramdisk.rename_confined(ws_dir, staged_ssd_name, "kg.sqlite") {
      Err(e) => return cli_err(e, json)
      Ok(_) => ssd_published = true
    }
    ignore(cli_remove_sqlite_sidecars(ssd_kg_path))
    match @ramdisk.fsync_path(ws_dir) {
      Err(e) => return cli_err(e, json)
      Ok(_) => ()
    }
    match mount_dir.rename(staged_ram_rel, ram_kg_rel) {
      Err(e) => return cli_err(e, json)
      Ok(_) => ram_published = true
    }
    match cli_remove_sqlite_sidecars_at_dirfd(mount_dir, ram_kg_rel) {
      Err(e) => return cli_err(e, json)
      Ok(_) => ()
    }
    match
      kg_sync_verify_ram_projection(
        mount_dir, target_mount, ram_kg_rel, workspace, meta,
      ) {
      Err(e) => return cli_err(e, json)
      Ok(_) => ()
    }
    return kg_sync_format_output(
      workspace,
      wave,
      cell_id,
      cell_node_id,
      wave_node_id,
      status,
      sorted_artifacts,
      sorted_receipts,
      effective_ts_ms.to_string(),
      sync_digest,
      delta_id,
      false,
      meta,
      ssd_kg_path,
      @ramdisk.path_join(target_mount, ram_kg_rel),
      true,
      json,
    )
  }

  match read_live_kg_generation_opt(ssd_kg_path, workspace) {
    Err(e) => return cli_err(e, json)
    Ok(live_gen_now) =>
      if live_gen_now.unwrap_or(0L) != live.base_generation {
        return cli_err(
          StaleGeneration(
            "live SSD KG generation changed concurrently before atomic publish",
          ),
          json,
        )
      }
  }
  match register_cli_workspace(workspace) {
    Err(e) => return cli_err(e, json)
    Ok(_) => ()
  }
  match @ramdisk.rename_confined(ws_dir, staged_ssd_name, "kg.sqlite") {
    Err(e) => return cli_err(e, json)
    Ok(_) => ssd_published = true
  }
  ignore(cli_remove_sqlite_sidecars(ssd_kg_path))
  match @ramdisk.fsync_path(ws_dir) {
    Err(e) => return cli_err(e, json)
    Ok(_) => ()
  }
  kg_sync_format_output(
    workspace,
    wave,
    cell_id,
    cell_node_id,
    wave_node_id,
    status,
    sorted_artifacts,
    sorted_receipts,
    effective_ts_ms.to_string(),
    sync_digest,
    delta_id,
    false,
    meta,
    ssd_kg_path,
    "",
    false,
    json,
  )
}
