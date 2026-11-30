///|
/// Dreamscape v0.2.0 flat-state snapshot model, isolated owner-authorized
/// legacy reader, read-only v0.2.0 inspection mode, and canonical 4-workspace
/// unit-test fixture builder (`DMT-021`, `DMT-029`).
///
/// NOTE (`RB-02`): `LegacyV02StateTree` and `build_canonical_four_workspace_fixture`
/// provide the deterministic in-memory unit-test fixture model for exercising
/// shadow-import invariants and multi-boundary crash simulation. The production
/// on-disk POSIX filesystem migration & atomic cutover path consumed by
/// `libs/ramdisk/cmd/` lives in `fs_cutover.mbt` (`execute_filesystem_shadow_cutover`,
/// `read_active_format_mode_from_disk`, `is_v030_cutover_active_on_disk`).
///
/// Models the four live co-resident v0.2.0 workspaces observed in
/// `FIELD-OBSERVATIONS-20261129.md`:
///   - `pfm`
///   - `ws-selune-crypto`
///   - `ws-jenevelle-v2`
///   - `ws-selunecraft-jenevelle`
/// alongside legacy HMAC owner keys, consumed nonces, shared broker keys, and
/// live leases that MUST be excluded during migration to v0.3.0.

///|
#derive(Eq, Debug)
pub(all) struct LegacyArtifact {
  rel_path : String
  payload : String
  generation : Int64
  view_rev : Int64
  tier0_row_count : Int
  sha256_hex : String
}

///|
#derive(Eq, Debug)
pub(all) struct LegacyKgSnapshot {
  rel_path : String
  payload : String
  generation : Int64
  node_count : Int
  edge_count : Int
  graph_digest_hex : String
  sha256_hex : String
}

///|
#derive(Eq, Debug)
pub(all) struct LegacyK15Head {
  rel_path : String
  payload : String
  event_count : Int
  holder_id : String
  holder_epoch : Int64
  durable_anchor_head_hash : String
  legacy_store_mac_hex : String
  mac_verified_by_owner_reader : Bool
  sha256_hex : String
}

///|
#derive(Eq, Debug)
pub(all) struct LegacyStageReg {
  rel_path : String
  origin_dir : String
  dest_dir : String
  reg_digest_hex : String
}

///|
#derive(Eq, Debug)
pub(all) struct LegacyCheckpointRecord {
  checkpoint_id : String
  digest_hex : String
  created_at_ms : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct LegacyWorkspaceSnapshot {
  workspace_id : String
  authority_db : LegacyArtifact?
  kg_db : LegacyKgSnapshot?
  k15_head : LegacyK15Head?
  stage_reg : LegacyStageReg?
  checkpoints : Array[LegacyCheckpointRecord]
}

///|
#derive(Eq, Debug)
pub(all) struct LegacyMountRecord {
  mount_path : String
  dev_id : Int64
  is_tmpfs : Bool
  noswap : Bool
  is_private : Bool
  symlink_free : Bool
  block_occupancy_pct : Int
  inode_occupancy_pct : Int
}

///|
#derive(Eq, Debug)
pub(all) struct LegacyLeaseRecord {
  lease_id : String
  workspace_id : String
  session_id : String
  legacy_hmac_hex : String
}

///|
#derive(Eq, Debug)
pub(all) struct LegacyV02StateTree {
  state_dir : String
  quiesced : Bool
  workspaces : Array[LegacyWorkspaceSnapshot]
  mount_registry : LegacyMountRecord?
  legacy_projections : Array[String]
  owner_hmac_key_present : Bool
  owner_hmac_key_fingerprint : String
  consumed_nonces : Array[String]
  legacy_broker_key_present : Bool
  legacy_leases : Array[LegacyLeaseRecord]
}

///|
#derive(Eq, Debug)
pub(all) struct OwnerSnapshotApproval {
  owner_principal : String
  source_state_dir : String
  snapshot_digest_hex : String
  instance_id_hex : String
  approved_at_ms : Int64
}

///|
#derive(Eq, Debug)
pub(all) enum V020InspectOp {
  ListWorkspaces
  InspectWorkspaceDigest(String)
  InspectK15Head(String)
  AttemptWrite(String)
  AttemptPin(String)
  AttemptFlush(String)
  AttemptTransfer(String)
}

///|
#derive(Eq, Debug)
pub(all) struct V020WorkspaceSummary {
  workspace_id : String
  authority_digest_hex : String
  kg_digest_hex : String
  kg_graph_digest_hex : String
  k15_head_hash : String
  checkpoint_count : Int
  has_stage_reg : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct V020InspectionView {
  format_version : String
  read_only : Bool
  source_state_dir : String
  snapshot_digest_hex : String
  workspaces : Array[V020WorkspaceSummary]
  excluded_secret_artifact_count : Int
}

///|
pub fn compute_workspace_snapshot_digest(
  ws : LegacyWorkspaceSnapshot,
) -> String {
  let sb = StringBuilder(capacity=512)
  sb.write_string("dreamscape.v02.workspace.v1|")
  sb.write_string(len_prefixed(ws.workspace_id))
  sb.write_char('|')
  match ws.authority_db {
    Some(a) => {
      sb.write_string("auth:")
      sb.write_string(a.sha256_hex)
      sb.write_char(':')
      sb.write_string(a.generation.to_string())
      sb.write_char(':')
      sb.write_string(a.view_rev.to_string())
      sb.write_char(':')
      sb.write_string(a.tier0_row_count.to_string())
    }
    None => sb.write_string("auth:none")
  }
  sb.write_char('|')
  match ws.kg_db {
    Some(k) => {
      sb.write_string("kg:")
      sb.write_string(k.sha256_hex)
      sb.write_char(':')
      sb.write_string(k.graph_digest_hex)
      sb.write_char(':')
      sb.write_string(k.generation.to_string())
      sb.write_char(':')
      sb.write_string(k.node_count.to_string())
      sb.write_char(':')
      sb.write_string(k.edge_count.to_string())
    }
    None => sb.write_string("kg:none")
  }
  sb.write_char('|')
  match ws.k15_head {
    Some(h) => {
      sb.write_string("k15:")
      sb.write_string(h.sha256_hex)
      sb.write_char(':')
      sb.write_string(h.durable_anchor_head_hash)
      sb.write_char(':')
      sb.write_string(len_prefixed(h.holder_id))
      sb.write_char(':')
      sb.write_string(h.holder_epoch.to_string())
      sb.write_char(':')
      sb.write_string(h.event_count.to_string())
    }
    None => sb.write_string("k15:none")
  }
  sb.write_char('|')
  match ws.stage_reg {
    Some(s) => {
      sb.write_string("stage:")
      sb.write_string(len_prefixed(s.origin_dir))
      sb.write_char(':')
      sb.write_string(len_prefixed(s.dest_dir))
      sb.write_char(':')
      sb.write_string(s.reg_digest_hex)
    }
    None => sb.write_string("stage:none")
  }
  sb.write_char('|')
  sb.write_string("ckpts:")
  sb.write_string(ws.checkpoints.length().to_string())
  for c in ws.checkpoints {
    sb.write_char(',')
    sb.write_string(len_prefixed(c.checkpoint_id))
    sb.write_char(':')
    sb.write_string(c.digest_hex)
    sb.write_char(':')
    sb.write_string(c.created_at_ms.to_string())
  }
  sha256_hex(sb.to_string())
}

///|
/// Compute a deterministic SHA-256 digest over the importable contents of a
/// flat v0.2.0 state tree (workspace IDs, authority DBs, KG DBs, verified K15
/// heads, stage registrations, and checkpoint histories — deliberately NOT
/// binding excluded secret HMAC keys, nonces, or ephemeral leases).
pub fn compute_legacy_snapshot_digest(tree : LegacyV02StateTree) -> String {
  let sb = StringBuilder(capacity=512)
  sb.write_string("dreamscape.v02.snapshot.v1|")
  sb.write_string(len_prefixed(tree.state_dir))
  sb.write_char('|')
  sb.write_string(tree.workspaces.length().to_string())
  for ws in tree.workspaces {
    sb.write_char('|')
    sb.write_string(len_prefixed(ws.workspace_id))
    sb.write_char('=')
    sb.write_string(compute_workspace_snapshot_digest(ws))
  }
  sha256_hex(sb.to_string())
}

///|
/// Verify a flat v0.2.0 state snapshot using an isolated owner-authorized
/// legacy reader. Fails closed on unauthorized reader, duplicate/invalid
/// workspace IDs, SHA-256 mismatch on any authority/KG/K15 payload, or
/// unverified legacy K15 MAC.
pub fn verify_legacy_snapshot(
  tree : LegacyV02StateTree,
  owner_reader_authorized : Bool,
) -> Result[String, MigrationError] {
  if !owner_reader_authorized {
    return Err(
      err_auth(
        "LEGACY_READER_UNAUTHORIZED",
        "Reading v0.2.0 legacy state requires an isolated owner-authorized reader.",
      ),
    )
  }
  if !is_valid_abs_path(tree.state_dir) {
    return Err(
      err_invalid(
        "INVALID_SOURCE_STATE_DIR",
        "Legacy v0.2.0 source state directory must be a clean absolute path.",
      ),
    )
  }
  if tree.workspaces.length() == 0 {
    return Err(
      err_invalid(
        "EMPTY_LEGACY_SNAPSHOT",
        "Legacy v0.2.0 snapshot must contain at least one registered workspace.",
      ),
    )
  }
  let seen : Map[String, Bool] = Map([])
  for ws in tree.workspaces {
    if !is_valid_workspace_id(ws.workspace_id) {
      return Err(
        err_invalid(
          "INVALID_WORKSPACE_ID",
          "Legacy workspace ID violates Dreamscape identifier syntax: " +
          ws.workspace_id,
        ),
      )
    }
    if seen.get(ws.workspace_id) is Some(_) {
      return Err(
        err_invalid(
          "DUPLICATE_WORKSPACE_ID",
          "Legacy snapshot contains duplicate workspace ID: " + ws.workspace_id,
        ),
      )
    }
    seen.set(ws.workspace_id, true)
    match ws.authority_db {
      Some(a) => {
        if a.generation < 0L || a.view_rev < 0L || a.tier0_row_count < 0 {
          return Err(
            err_invalid(
              "INVALID_LEGACY_AUTHORITY_META",
              "Negative authority metadata in workspace " + ws.workspace_id,
            ),
          )
        }
        let actual = sha256_hex(a.payload)
        if !is_valid_sha256_hex(a.sha256_hex) ||
          !constant_time_eq_str(actual, a.sha256_hex) {
          return Err(
            err_runtime(
              "MIGRATION_DIGEST_MISMATCH",
              "Authority database SHA-256 mismatch in legacy workspace " +
              ws.workspace_id,
            ),
          )
        }
      }
      None => ()
    }
    match ws.kg_db {
      Some(k) => {
        if k.generation < 0L || k.node_count < 0 || k.edge_count < 0 {
          return Err(
            err_invalid(
              "INVALID_LEGACY_KG_META",
              "Negative KG metadata in workspace " + ws.workspace_id,
            ),
          )
        }
        if !is_valid_sha256_hex(k.graph_digest_hex) {
          return Err(
            err_invalid(
              "INVALID_LEGACY_KG_DIGEST",
              "Malformed KG graph digest in legacy workspace " + ws.workspace_id,
            ),
          )
        }
        let actual = sha256_hex(k.payload)
        if !is_valid_sha256_hex(k.sha256_hex) ||
          !constant_time_eq_str(actual, k.sha256_hex) {
          return Err(
            err_runtime(
              "MIGRATION_DIGEST_MISMATCH",
              "KG database SHA-256 mismatch in legacy workspace " +
              ws.workspace_id,
            ),
          )
        }
      }
      None => ()
    }
    match ws.k15_head {
      Some(h) => {
        if h.event_count < 0 || h.holder_epoch < 0L || h.holder_id.length() == 0 {
          return Err(
            err_invalid(
              "INVALID_LEGACY_K15_META",
              "Malformed K15 head metadata in legacy workspace " +
              ws.workspace_id,
            ),
          )
        }
        if !is_valid_sha256_hex(h.durable_anchor_head_hash) ||
          !is_valid_sha256_hex(h.legacy_store_mac_hex) {
          return Err(
            err_invalid(
              "INVALID_LEGACY_K15_DIGEST",
              "K15 anchor head or legacy MAC is not a valid 64-hex digest in workspace " +
              ws.workspace_id,
            ),
          )
        }
        if !h.mac_verified_by_owner_reader {
          return Err(
            err_auth(
              "UNVERIFIED_LEGACY_K15_HEAD",
              "Legacy K15 event log failed owner-reader MAC verification in workspace " +
              ws.workspace_id,
            ),
          )
        }
        let actual = sha256_hex(h.payload)
        if !is_valid_sha256_hex(h.sha256_hex) ||
          !constant_time_eq_str(actual, h.sha256_hex) {
          return Err(
            err_runtime(
              "MIGRATION_DIGEST_MISMATCH",
              "K15 event store SHA-256 mismatch in legacy workspace " +
              ws.workspace_id,
            ),
          )
        }
      }
      None => ()
    }
    match ws.stage_reg {
      Some(s) => {
        if !is_valid_abs_path(s.origin_dir) || !is_valid_abs_path(s.dest_dir) {
          return Err(
            err_invalid(
              "INVALID_STAGE_REG_PATH",
              "Invalid stage registration path in legacy workspace " +
              ws.workspace_id,
            ),
          )
        }
        if !is_valid_sha256_hex(s.reg_digest_hex) {
          return Err(
            err_invalid(
              "INVALID_STAGE_REG_DIGEST",
              "Invalid stage registration digest in legacy workspace " +
              ws.workspace_id,
            ),
          )
        }
      }
      None => ()
    }
    for ckpt in ws.checkpoints {
      if ckpt.checkpoint_id.length() == 0 ||
        !is_valid_sha256_hex(ckpt.digest_hex) {
        return Err(
          err_invalid(
            "INVALID_CHECKPOINT_RECORD",
            "Malformed checkpoint history entry in legacy workspace " +
            ws.workspace_id,
          ),
        )
      }
    }
  }
  Ok(compute_legacy_snapshot_digest(tree))
}

///|
/// Explicitly selected read-only v0.2.0 compatibility inspection path
/// (`SOL-MULTITENANT-CA-DESIGN.md` Section 6, `DMT-021`).
pub fn inspect_v020_readonly(
  tree : LegacyV02StateTree,
  explicit_compat_mode : Bool,
  owner_reader_authorized : Bool,
) -> Result[V020InspectionView, MigrationError] {
  if !explicit_compat_mode {
    return Err(
      err_auth(
        "LEGACY_COMPAT_MODE_REQUIRED",
        "Inspecting a v0.2.0 tree requires explicit read-only v0.2.0 compatibility mode selection.",
      ),
    )
  }
  let snap_digest = match verify_legacy_snapshot(tree, owner_reader_authorized) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  let summaries : Array[V020WorkspaceSummary] = []
  for ws in tree.workspaces {
    let auth_d = match ws.authority_db {
      Some(a) => a.sha256_hex
      None => ""
    }
    let (kg_d, graph_d) = match ws.kg_db {
      Some(k) => (k.sha256_hex, k.graph_digest_hex)
      None => ("", "")
    }
    let k15_d = match ws.k15_head {
      Some(h) => h.durable_anchor_head_hash
      None => ""
    }
    summaries.push({
      workspace_id: ws.workspace_id,
      authority_digest_hex: auth_d,
      kg_digest_hex: kg_d,
      kg_graph_digest_hex: graph_d,
      k15_head_hash: k15_d,
      checkpoint_count: ws.checkpoints.length(),
      has_stage_reg: ws.stage_reg is Some(_),
    })
  }
  let mut excluded_count = tree.consumed_nonces.length() +
    tree.legacy_leases.length()
  if tree.owner_hmac_key_present {
    excluded_count = excluded_count + 1
  }
  if tree.legacy_broker_key_present {
    excluded_count = excluded_count + 1
  }
  Ok({
    format_version: FORMAT_VERSION_V020,
    read_only: true,
    source_state_dir: tree.state_dir,
    snapshot_digest_hex: snap_digest,
    workspaces: summaries,
    excluded_secret_artifact_count: excluded_count,
  })
}

///|
/// Execute a command under the explicitly selected read-only v0.2.0 inspection
/// path. All mutating operations are unconditionally denied with exit 3 and
/// zero state changes.
pub fn execute_v020_readonly_op(
  tree : LegacyV02StateTree,
  explicit_compat_mode : Bool,
  owner_reader_authorized : Bool,
  op : V020InspectOp,
) -> Result[String, MigrationError] {
  match op {
    AttemptWrite(ws)
    | AttemptPin(ws)
    | AttemptFlush(ws)
    | AttemptTransfer(ws) =>
      return Err(
        err_auth(
          "LEGACY_INSPECTION_READ_ONLY",
          "v0.2.0 compatibility path is strictly read-only; mutation refused for workspace " +
          ws,
        ),
      )
    _ => ()
  }
  let view = match
    inspect_v020_readonly(tree, explicit_compat_mode, owner_reader_authorized) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match op {
    ListWorkspaces => {
      let ids : Array[String] = []
      for w in view.workspaces {
        ids.push(w.workspace_id)
      }
      Ok(
        json_kv_obj([
          ("format_version", json_quote(view.format_version)),
          ("read_only", "true"),
          ("snapshot_digest_hex", json_quote(view.snapshot_digest_hex)),
          ("workspaces", json_str_array(ids)),
        ]),
      )
    }
    InspectWorkspaceDigest(ws_id) => {
      for w in view.workspaces {
        if w.workspace_id == ws_id {
          return Ok(
            json_kv_obj([
              ("workspace_id", json_quote(w.workspace_id)),
              ("authority_digest_hex", json_quote(w.authority_digest_hex)),
              ("kg_digest_hex", json_quote(w.kg_digest_hex)),
              ("kg_graph_digest_hex", json_quote(w.kg_graph_digest_hex)),
              ("k15_head_hash", json_quote(w.k15_head_hash)),
              ("read_only", "true"),
            ]),
          )
        }
      }
      Err(
        err_invalid(
          "LEGACY_WORKSPACE_NOT_FOUND",
          "Workspace not present in v0.2.0 snapshot: " + ws_id,
        ),
      )
    }
    InspectK15Head(ws_id) => {
      for w in view.workspaces {
        if w.workspace_id == ws_id {
          return Ok(
            json_kv_obj([
              ("workspace_id", json_quote(w.workspace_id)),
              ("k15_head_hash", json_quote(w.k15_head_hash)),
              ("read_only", "true"),
            ]),
          )
        }
      }
      Err(
        err_invalid(
          "LEGACY_WORKSPACE_NOT_FOUND",
          "Workspace not present in v0.2.0 snapshot: " + ws_id,
        ),
      )
    }
    _ =>
      Err(
        err_auth(
          "LEGACY_INSPECTION_READ_ONLY",
          "v0.2.0 compatibility path is strictly read-only.",
        ),
      )
  }
}

///|
fn make_legacy_artifact(
  rel_path : String,
  payload : String,
  generation : Int64,
  view_rev : Int64,
  tier0_row_count : Int,
) -> LegacyArtifact {
  {
    rel_path,
    payload,
    generation,
    view_rev,
    tier0_row_count,
    sha256_hex: sha256_hex(payload),
  }
}

///|
fn make_legacy_kg(
  rel_path : String,
  payload : String,
  generation : Int64,
  node_count : Int,
  edge_count : Int,
) -> LegacyKgSnapshot {
  let graph_digest_hex = sha256_hex(
    "kg-graph|" +
    generation.to_string() +
    "|" +
    node_count.to_string() +
    "|" +
    edge_count.to_string() +
    "|" +
    payload,
  )
  {
    rel_path,
    payload,
    generation,
    node_count,
    edge_count,
    graph_digest_hex,
    sha256_hex: sha256_hex(payload),
  }
}

///|
fn make_legacy_k15(
  rel_path : String,
  payload : String,
  event_count : Int,
  holder_id : String,
  holder_epoch : Int64,
) -> LegacyK15Head {
  let head = sha256_hex(
    "k15-head|" +
    holder_id +
    "|" +
    holder_epoch.to_string() +
    "|" +
    event_count.to_string() +
    "|" +
    payload,
  )
  let mac = sha256_hex("legacy-v02-mac|" + head)
  {
    rel_path,
    payload,
    event_count,
    holder_id,
    holder_epoch,
    durable_anchor_head_hash: head,
    legacy_store_mac_hex: mac,
    mac_verified_by_owner_reader: true,
    sha256_hex: sha256_hex(payload),
  }
}

///|
/// Build the canonical 4-workspace v0.2.0 fixture (`DMT-029`,
/// `FIELD-OBSERVATIONS-20261129.md`):
///   1. `pfm` (authority + KG + verified K15 epoch-1 head + stage reg + 5 ckpts)
///   2. `ws-selune-crypto` (authority + 93KB-scale KG + verified K15 epoch-0 head + stage reg + 2 ckpts)
///   3. `ws-jenevelle-v2` (authority + KG, no legacy K15 log)
///   4. `ws-selunecraft-jenevelle` (KG-only workspace, preserving ID and KG digest)
/// Includes populated legacy HMAC owner key, consumed nonces, shared broker key,
/// and live leases so migration tests actively prove their exclusion.
pub fn build_canonical_four_workspace_fixture() -> LegacyV02StateTree {
  let pfm_ckpts : Array[LegacyCheckpointRecord] = [
    {
      checkpoint_id: "ckpt-000001",
      digest_hex: sha256_hex("pfm-ckpt-1"),
      created_at_ms: 1795990001000L,
    },
    {
      checkpoint_id: "ckpt-000002",
      digest_hex: sha256_hex("pfm-ckpt-2"),
      created_at_ms: 1795990061000L,
    },
    {
      checkpoint_id: "ckpt-000003",
      digest_hex: sha256_hex("pfm-ckpt-3"),
      created_at_ms: 1795990121000L,
    },
    {
      checkpoint_id: "ckpt-000004",
      digest_hex: sha256_hex("pfm-ckpt-4"),
      created_at_ms: 1795990181000L,
    },
    {
      checkpoint_id: "ckpt-000005",
      digest_hex: sha256_hex("pfm-ckpt-5"),
      created_at_ms: 1795990241000L,
    },
  ]
  let pfm : LegacyWorkspaceSnapshot = {
    workspace_id: "pfm",
    authority_db: Some(
      make_legacy_artifact(
        "workspaces/pfm/authority.sqlite",
        "SQLITE3_PFM_AUTHORITY_GEN_5_TIER0_PINNED_V020",
        5L,
        12L,
        4,
      ),
    ),
    kg_db: Some(
      make_legacy_kg(
        "workspaces/pfm/kg.sqlite",
        "SQLITE3_PFM_KG_GEN_3_NODES_88_EDGES_194",
        3L,
        88,
        194,
      ),
    ),
    k15_head: Some(
      make_legacy_k15(
        "workspaces/pfm/k15_events.json",
        "{\"workspace\":\"pfm\",\"events\":[{\"seq\":1,\"kind\":\"HandoffEpochTransferEvent\",\"prev_epoch\":0,\"next_epoch\":1,\"holder\":\"pfm-muse\"}]}",
        2,
        "pfm-muse",
        1L,
      ),
    ),
    stage_reg: Some({
      rel_path: "staged/pfm.reg",
      origin_dir: "/home/hoskinson/pfm-repo",
      dest_dir: "/mnt/ai-scratch/workspaces/pfm",
      reg_digest_hex: sha256_hex("staged/pfm.reg|v020"),
    }),
    checkpoints: pfm_ckpts,
  }

  let crypto_ws : LegacyWorkspaceSnapshot = {
    workspace_id: "ws-selune-crypto",
    authority_db: Some(
      make_legacy_artifact(
        "workspaces/ws-selune-crypto/authority.sqlite",
        "SQLITE3_CRYPTO_AUTHORITY_GEN_5_TIER0_PINNED_V020",
        5L,
        9L,
        6,
      ),
    ),
    kg_db: Some(
      make_legacy_kg(
        "workspaces/ws-selune-crypto/kg.sqlite",
        "SQLITE3_CRYPTO_KG_GEN_5_NODES_362_EDGES_652_CLOSED_WORLD",
        5L,
        362,
        652,
      ),
    ),
    k15_head: Some(
      make_legacy_k15(
        "workspaces/ws-selune-crypto/k15_events.json",
        "{\"workspace\":\"ws-selune-crypto\",\"events\":[{\"seq\":1,\"kind\":\"Genesis\",\"holder\":\"crypto-coord\",\"epoch\":0}]}",
        1,
        "crypto-coord",
        0L,
      ),
    ),
    stage_reg: Some({
      rel_path: "staged/ws-selune-crypto.reg",
      origin_dir: "/home/hoskinson/selune-crypto-research",
      dest_dir: "/mnt/ai-scratch/workspaces/ws-selune-crypto",
      reg_digest_hex: sha256_hex("staged/ws-selune-crypto.reg|v020"),
    }),
    checkpoints: [
      {
        checkpoint_id: "ckpt-000001",
        digest_hex: sha256_hex("crypto-ckpt-1"),
        created_at_ms: 1795991000000L,
      },
      {
        checkpoint_id: "ckpt-000002",
        digest_hex: sha256_hex("crypto-ckpt-2"),
        created_at_ms: 1795991900000L,
      },
    ],
  }

  let jenevelle : LegacyWorkspaceSnapshot = {
    workspace_id: "ws-jenevelle-v2",
    authority_db: Some(
      make_legacy_artifact(
        "workspaces/ws-jenevelle-v2/authority.sqlite",
        "SQLITE3_JENEVELLE_V2_AUTHORITY_GEN_2_TIER0_PINNED_V020",
        2L,
        4L,
        2,
      ),
    ),
    kg_db: Some(
      make_legacy_kg(
        "workspaces/ws-jenevelle-v2/kg.sqlite",
        "SQLITE3_JENEVELLE_V2_KG_GEN_2_NODES_114_EDGES_240",
        2L,
        114,
        240,
      ),
    ),
    k15_head: None,
    stage_reg: None,
    checkpoints: [],
  }

  let selunecraft : LegacyWorkspaceSnapshot = {
    workspace_id: "ws-selunecraft-jenevelle",
    authority_db: None,
    kg_db: Some(
      make_legacy_kg(
        "workspaces/ws-selunecraft-jenevelle/kg.sqlite",
        "SQLITE3_SELUNECRAFT_KG_GEN_1_NODES_129_EDGES_286",
        1L,
        129,
        286,
      ),
    ),
    k15_head: None,
    stage_reg: None,
    checkpoints: [],
  }

  {
    state_dir: "/home/hoskinson/.local/share/dreamscape",
    quiesced: true,
    workspaces: [pfm, crypto_ws, jenevelle, selunecraft],
    mount_registry: Some({
      mount_path: "/mnt/ai-scratch",
      dev_id: 94L,
      is_tmpfs: true,
      noswap: true,
      is_private: true,
      symlink_free: true,
      block_occupancy_pct: 12,
      inode_occupancy_pct: 4,
    }),
    legacy_projections: [
      "/mnt/ai-scratch/context/pfm",
      "/mnt/ai-scratch/context/ws-selune-crypto",
    ],
    owner_hmac_key_present: true,
    owner_hmac_key_fingerprint: sha256_hex("legacy-v020-owner-hmac-key-fp"),
    consumed_nonces: [
      "nonce-v020-001",
      "nonce-v020-002",
      "nonce-v020-003",
    ],
    legacy_broker_key_present: true,
    legacy_leases: [
      {
        lease_id: "lease-v020-pfm-m1",
        workspace_id: "pfm",
        session_id: "pfm-M1-r1-20261129",
        legacy_hmac_hex: sha256_hex("legacy-lease-mac-pfm-m1"),
      },
      {
        lease_id: "lease-v020-crypto-s1",
        workspace_id: "ws-selune-crypto",
        session_id: "crypto-seat-1",
        legacy_hmac_hex: sha256_hex("legacy-lease-mac-crypto-s1"),
      },
    ],
  }
}
