///|
/// Dreamscape v0.3.0 Direct CLI Deployment Boundary & Isolated-Daemon Guard
/// (`DMT-022`, `SOL-MULTITENANT-CA-DESIGN.md` Section 1).
///
/// Enforces:
/// - `DirectCli` serves trusted single-owner local use ONLY, ALWAYS states its
///   explicit same-UID trust boundary in status/validation output, and REFUSES
///   the hostile-tenant or fleet deployment profile (exit 3).
/// - `IsolatedDaemon` requires strict service-UID and tenant-UID identity
///   separation, `SO_PEERCRED` peer binding, service-only state/signer access,
///   distinct UIDs across mutually untrusted tenants, and isolated tenant tmpfs.
/// - `Fleet` requires all `IsolatedDaemon` per-host checks plus control-plane
///   enrollment and instance-bound identity.

///|
pub const DIRECT_CLI_SAME_UID_BOUNDARY_NOTICE : String = "Direct CLI mode operates under the caller's UID. Any same-UID process with access to Dreamscape state or session keys can bypass the CLI or impersonate a session. Direct CLI provides NO hostile-tenant isolation; deploy IsolatedDaemon with distinct service and tenant UIDs for mutually untrusted tenants."

///|
#derive(Eq, Debug)
pub(all) enum TenantTrustProfile {
  SingleOwnerTrustedLocal
  MultiTenantHostile
  FleetMultiHost
}

///|
pub fn TenantTrustProfile::label(self : TenantTrustProfile) -> String {
  match self {
    SingleOwnerTrustedLocal => "single_owner_trusted_local"
    MultiTenantHostile => "multi_tenant_hostile"
    FleetMultiHost => "fleet_multi_host"
  }
}

///|
pub fn deployment_mode_label(mode : @contracts.DeploymentMode) -> String {
  match mode {
    @contracts.DeploymentMode::DirectCli => "direct_cli"
    @contracts.DeploymentMode::IsolatedDaemon => "isolated_daemon"
    @contracts.DeploymentMode::Fleet => "fleet"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct TenantIdentityBinding {
  tenant_id : String
  uid : Int
  has_isolated_tmpfs : Bool
  signer_isolated : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct DeploymentProfileConfig {
  mode : @contracts.DeploymentMode
  trust_profile : TenantTrustProfile
  service_uid : Int
  tenants : Array[TenantIdentityBinding]
  master_anchor_owner_protected : Bool
  socket_peercred_enabled : Bool
  state_dir_outside_client_access : Bool
  instance_id_hex : String
  host_id : String
  control_plane_enrolled : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct DeploymentValidationReport {
  mode : @contracts.DeploymentMode
  trust_profile : TenantTrustProfile
  admitted : Bool
  hostile_tenant_isolation : Bool
  same_uid_boundary : Bool
  same_uid_boundary_notice : String
  service_uid : Int
  tenant_count : Int
  denial_code : @contracts.DenialCode?
  error_code : String
  exit_code : Int
  diagnostics : Array[String]
}

///|
fn make_refused_report(
  cfg : DeploymentProfileConfig,
  same_uid_boundary : Bool,
  same_uid_notice : String,
  err : MigrationError,
  diagnostics : Array[String],
) -> DeploymentValidationReport {
  {
    mode: cfg.mode,
    trust_profile: cfg.trust_profile,
    admitted: false,
    hostile_tenant_isolation: false,
    same_uid_boundary,
    same_uid_boundary_notice: same_uid_notice,
    service_uid: cfg.service_uid,
    tenant_count: cfg.tenants.length(),
    denial_code: Some(err.denial_code),
    error_code: err.code,
    exit_code: err.exit_code(),
    diagnostics,
  }
}

///|
/// Validate a Dreamscape deployment profile against `DMT-022` and return both
/// an admission decision and a complete structured report (including explicit
/// same-UID boundary disclosure for `DirectCli`).
pub fn validate_deployment_profile(
  cfg : DeploymentProfileConfig,
) -> Result[DeploymentValidationReport, (MigrationError, DeploymentValidationReport)] {
  if !is_valid_hex128(cfg.instance_id_hex) {
    let e = err_invalid(
      "INVALID_INSTANCE_ID",
      "Deployment profile requires a valid 32-hex Dreamscape instance ID.",
    )
    return Err(
      (
        e,
        make_refused_report(
          cfg,
          cfg.mode == @contracts.DeploymentMode::DirectCli,
          if cfg.mode == @contracts.DeploymentMode::DirectCli {
            DIRECT_CLI_SAME_UID_BOUNDARY_NOTICE
          } else {
            ""
          },
          e,
          ["invalid instance_id_hex"],
        ),
      ),
    )
  }
  if cfg.service_uid < 0 {
    let e = err_invalid(
      "INVALID_SERVICE_UID",
      "Service UID must be non-negative.",
    )
    return Err(
      (
        e,
        make_refused_report(
          cfg,
          cfg.mode == @contracts.DeploymentMode::DirectCli,
          if cfg.mode == @contracts.DeploymentMode::DirectCli {
            DIRECT_CLI_SAME_UID_BOUNDARY_NOTICE
          } else {
            ""
          },
          e,
          ["negative service_uid"],
        ),
      ),
    )
  }
  let seen_tenants : Map[String, Bool] = Map([])
  for t in cfg.tenants {
    if !is_valid_tenant_label(t.tenant_id) {
      let e = err_invalid(
        "INVALID_TENANT_LABEL",
        "Invalid tenant label in deployment profile: " + t.tenant_id,
      )
      return Err(
        (
          e,
          make_refused_report(
            cfg,
            cfg.mode == @contracts.DeploymentMode::DirectCli,
            if cfg.mode == @contracts.DeploymentMode::DirectCli {
              DIRECT_CLI_SAME_UID_BOUNDARY_NOTICE
            } else {
              ""
            },
            e,
            ["invalid tenant_id: " + t.tenant_id],
          ),
        ),
      )
    }
    if t.uid < 0 {
      let e = err_invalid(
        "INVALID_TENANT_UID",
        "Tenant UID must be non-negative for tenant:" + t.tenant_id,
      )
      return Err(
        (
          e,
          make_refused_report(
            cfg,
            cfg.mode == @contracts.DeploymentMode::DirectCli,
            if cfg.mode == @contracts.DeploymentMode::DirectCli {
              DIRECT_CLI_SAME_UID_BOUNDARY_NOTICE
            } else {
              ""
            },
            e,
            ["negative uid for tenant:" + t.tenant_id],
          ),
        ),
      )
    }
    if seen_tenants.get(t.tenant_id) is Some(_) {
      let e = err_invalid(
        "DUPLICATE_TENANT_BINDING",
        "Duplicate tenant binding in deployment profile: " + t.tenant_id,
      )
      return Err(
        (
          e,
          make_refused_report(
            cfg,
            cfg.mode == @contracts.DeploymentMode::DirectCli,
            if cfg.mode == @contracts.DeploymentMode::DirectCli {
              DIRECT_CLI_SAME_UID_BOUNDARY_NOTICE
            } else {
              ""
            },
            e,
            ["duplicate tenant:" + t.tenant_id],
          ),
        ),
      )
    }
    seen_tenants.set(t.tenant_id, true)
  }

  match cfg.mode {
    @contracts.DeploymentMode::DirectCli => {
      // Direct CLI MUST refuse hostile-tenant and fleet deployment profiles
      // while explicitly disclosing its same-UID trust boundary (`DMT-022`).
      if cfg.trust_profile == MultiTenantHostile {
        let e = err_auth(
          "DIRECT_CLI_HOSTILE_TENANT_REFUSED",
          "Direct CLI mode refuses the hostile-tenant deployment profile. " +
          DIRECT_CLI_SAME_UID_BOUNDARY_NOTICE,
        )
        return Err(
          (
            e,
            make_refused_report(
              cfg,
              true,
              DIRECT_CLI_SAME_UID_BOUNDARY_NOTICE,
              e,
              [
                "profile=multi_tenant_hostile refused under direct_cli",
                DIRECT_CLI_SAME_UID_BOUNDARY_NOTICE,
              ],
            ),
          ),
        )
      }
      if cfg.trust_profile == FleetMultiHost {
        let e = err_auth(
          "DIRECT_CLI_FLEET_REFUSED",
          "Direct CLI mode refuses multi-host fleet deployment. " +
          DIRECT_CLI_SAME_UID_BOUNDARY_NOTICE,
        )
        return Err(
          (
            e,
            make_refused_report(
              cfg,
              true,
              DIRECT_CLI_SAME_UID_BOUNDARY_NOTICE,
              e,
              [
                "profile=fleet_multi_host refused under direct_cli",
                DIRECT_CLI_SAME_UID_BOUNDARY_NOTICE,
              ],
            ),
          ),
        )
      }
      // Even if trust_profile claims SingleOwnerTrustedLocal, reject distinct
      // OS UIDs in DirectCli mode because DirectCli runs under one caller UID.
      for t in cfg.tenants {
        if t.uid != cfg.service_uid {
          let e = err_auth(
            "DIRECT_CLI_MULTI_UID_REFUSED",
            "Direct CLI mode operates under one trusted caller UID and cannot isolate distinct tenant UIDs; use IsolatedDaemon.",
          )
          return Err(
            (
              e,
              make_refused_report(
                cfg,
                true,
                DIRECT_CLI_SAME_UID_BOUNDARY_NOTICE,
                e,
                [
                  "tenant:" +
                  t.tenant_id +
                  " uid=" +
                  t.uid.to_string() +
                  " differs from direct_cli caller uid=" +
                  cfg.service_uid.to_string(),
                  DIRECT_CLI_SAME_UID_BOUNDARY_NOTICE,
                ],
              ),
            ),
          )
        }
      }
      let diags : Array[String] = [DIRECT_CLI_SAME_UID_BOUNDARY_NOTICE]
      if !cfg.master_anchor_owner_protected {
        diags.push(
          "advisory: pin Master CA anchor in an owner-protected directory where available",
        )
      }
      Ok({
        mode: cfg.mode,
        trust_profile: cfg.trust_profile,
        admitted: true,
        hostile_tenant_isolation: false,
        same_uid_boundary: true,
        same_uid_boundary_notice: DIRECT_CLI_SAME_UID_BOUNDARY_NOTICE,
        service_uid: cfg.service_uid,
        tenant_count: cfg.tenants.length(),
        denial_code: None,
        error_code: "",
        exit_code: 0,
        diagnostics: diags,
      })
    }

    @contracts.DeploymentMode::IsolatedDaemon
    | @contracts.DeploymentMode::Fleet => {
      // IsolatedDaemon and Fleet MUST enforce service and tenant identity
      // separation (`DMT-022`), SO_PEERCRED, and out-of-client state/signer
      // boundaries.
      if cfg.tenants.length() == 0 {
        let e = err_invalid(
          "DAEMON_NO_TENANTS_CONFIGURED",
          "Isolated daemon profile requires at least one enrolled tenant identity.",
        )
        return Err(
          (
            e,
            make_refused_report(
              cfg,
              false,
              "",
              e,
              ["no enrolled tenants configured"],
            ),
          ),
        )
      }
      if !cfg.socket_peercred_enabled {
        let e = err_auth(
          "DAEMON_PEERCRED_REQUIRED",
          "Isolated daemon mode requires Unix socket SO_PEERCRED identity binding.",
        )
        return Err(
          (
            e,
            make_refused_report(
              cfg,
              false,
              "",
              e,
              ["socket_peercred_enabled=false"],
            ),
          ),
        )
      }
      if !cfg.state_dir_outside_client_access {
        let e = err_auth(
          "DAEMON_STATE_ISOLATION_REQUIRED",
          "Isolated daemon state directory must be outside client/tenant access.",
        )
        return Err(
          (
            e,
            make_refused_report(
              cfg,
              false,
              "",
              e,
              ["state_dir_outside_client_access=false"],
            ),
          ),
        )
      }
      if !cfg.master_anchor_owner_protected {
        let e = err_auth(
          "MASTER_ANCHOR_UNPROTECTED",
          "Isolated daemon requires an owner-protected pinned Master CA trust anchor.",
        )
        return Err(
          (
            e,
            make_refused_report(
              cfg,
              false,
              "",
              e,
              ["master_anchor_owner_protected=false"],
            ),
          ),
        )
      }

      // Check service UID != every tenant UID, plus distinct UIDs across
      // mutually untrusted tenants and per-tenant tmpfs/signer isolation.
      let used_tenant_uids : Map[Int, String] = Map([])
      for t in cfg.tenants {
        if t.uid == cfg.service_uid {
          let e = err_auth(
            "DAEMON_SERVICE_TENANT_UID_COLLISION",
            "Isolated daemon requires service UID (" +
            cfg.service_uid.to_string() +
            ") to be distinct from tenant:" +
            t.tenant_id +
            " UID.",
          )
          return Err(
            (
              e,
              make_refused_report(
                cfg,
                true,
                "Service UID collides with tenant:" +
                t.tenant_id +
                "; identity separation violated.",
                e,
                [
                  "service_uid=" +
                  cfg.service_uid.to_string() +
                  " collides with tenant:" +
                  t.tenant_id,
                ],
              ),
            ),
          )
        }
        if !t.signer_isolated {
          let e = err_auth(
            "DAEMON_SIGNER_ISOLATION_REQUIRED",
            "Signer endpoint must remain outside tenant access for tenant:" +
            t.tenant_id,
          )
          return Err(
            (
              e,
              make_refused_report(
                cfg,
                false,
                "",
                e,
                ["signer_isolated=false for tenant:" + t.tenant_id],
              ),
            ),
          )
        }
        if cfg.trust_profile == MultiTenantHostile ||
          cfg.trust_profile == FleetMultiHost {
          if !t.has_isolated_tmpfs {
            let e = err_auth(
              "HOSTILE_TENANT_TMPFS_ISOLATION_REQUIRED",
              "Hostile-tenant profile requires an isolated registered tmpfs mount for tenant:" +
              t.tenant_id,
            )
            return Err(
              (
                e,
                make_refused_report(
                  cfg,
                  false,
                  "",
                  e,
                  ["has_isolated_tmpfs=false for tenant:" + t.tenant_id],
                ),
              ),
            )
          }
          match used_tenant_uids.get(t.uid) {
            Some(other_tenant) => {
              let e = err_auth(
                "HOSTILE_TENANT_UID_COLLISION",
                "Mutually untrusted tenants '" +
                other_tenant +
                "' and '" +
                t.tenant_id +
                "' must run under distinct OS UIDs.",
              )
              return Err(
                (
                  e,
                  make_refused_report(
                    cfg,
                    true,
                    "Hostile tenants share UID " + t.uid.to_string(),
                    e,
                    [
                      "uid=" +
                      t.uid.to_string() +
                      " shared by " +
                      other_tenant +
                      " and " +
                      t.tenant_id,
                    ],
                  ),
                ),
              )
            }
            None => used_tenant_uids.set(t.uid, t.tenant_id)
          }
        }
      }

      if cfg.mode == @contracts.DeploymentMode::Fleet {
        if cfg.host_id.length() == 0 {
          let e = err_invalid(
            "FLEET_HOST_ID_REQUIRED",
            "Fleet deployment requires a non-empty host identifier.",
          )
          return Err(
            (e, make_refused_report(cfg, false, "", e, ["empty host_id"])),
          )
        }
        if !cfg.control_plane_enrolled {
          let e = err_auth(
            "FLEET_CONTROL_PLANE_UNENROLLED",
            "Fleet host must be enrolled through the owner control plane before admission.",
          )
          return Err(
            (
              e,
              make_refused_report(
                cfg,
                false,
                "",
                e,
                ["control_plane_enrolled=false"],
              ),
            ),
          )
        }
      }

      Ok({
        mode: cfg.mode,
        trust_profile: cfg.trust_profile,
        admitted: true,
        hostile_tenant_isolation: true,
        same_uid_boundary: false,
        same_uid_boundary_notice: "",
        service_uid: cfg.service_uid,
        tenant_count: cfg.tenants.length(),
        denial_code: None,
        error_code: "",
        exit_code: 0,
        diagnostics: [
          "service_uid=" +
          cfg.service_uid.to_string() +
          " isolated from " +
          cfg.tenants.length().to_string() +
          " tenant principal(s)",
          "so_peercred=enabled",
        ],
      })
    }
  }
}

///|
/// Render deterministic machine-readable CLI status JSON for `DMT-022`.
pub fn render_deployment_status_json(
  report : DeploymentValidationReport,
) -> String {
  json_kv_obj([
    ("mode", json_quote(deployment_mode_label(report.mode))),
    ("trust_profile", json_quote(report.trust_profile.label())),
    ("admitted", json_bool(report.admitted)),
    ("hostile_tenant_isolation", json_bool(report.hostile_tenant_isolation)),
    ("same_uid_boundary", json_bool(report.same_uid_boundary)),
    ("same_uid_boundary_notice", json_quote(report.same_uid_boundary_notice)),
    ("service_uid", report.service_uid.to_string()),
    ("tenant_count", report.tenant_count.to_string()),
    ("error_code", json_quote(report.error_code)),
    ("exit_code", report.exit_code.to_string()),
    ("diagnostics", json_str_array(report.diagnostics)),
  ])
}
