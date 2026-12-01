///|
/// Bridge lifting any checked `hoskinson/agentic_protocol_vocab` protocol into a
/// validated Silverfire Freyd/SMC `ValidatedStringDiagram`:
/// - `SF-CAT-14`: Fallback (`term=None`) reconstructs the checked `ProtocolTerm`
///   with exact effect aliases from `checked.declared_effects` and verifies full
///   re-elaboration equality against `checked.description_digest`, `inputs`, `outputs`,
///   and `declared_effects` (rejecting mismatched/multi-path checked records!).
/// - `SF-CAT-15`: `ProtocolTerm::Branch` fails explicitly on the single-diagram API
///   (`UnsupportedBranchTerm`), while `string_diagrams_from_checked_branches` lifts
///   BOTH left and right alternatives cleanly.
/// - `SF-CAT-16`: State rails are keyed by `(slot_kind, checked_alias)` so distinct
///   aliases map to distinct rails and shared aliases share one ordered rail, with
///   100% parity between explicit-term and fallback modes.
/// - `SF-CAT-17`: `WireKind` constructor discriminant is embedded into both `wire_base_name`
///   and canonical `Tagged` tags so `Authority("demo")` and `Opaque("demo")` NEVER collide.
/// - Audit `SF-CAT-16`: Secret-bearing wire kinds (`Key`, `Nonce`, `Share`, `Plaintext`,
///   secret `Authority`/`Opaque`) lift deterministically as `Visibility::Secret`, and
///   mixed-I/O steps carry explicit checked `public_output_deps` (`SF-CAT-02`).

///|
pub fn wire_discipline_from_use_policy(p : @pv.UsePolicy) -> WireDiscipline {
  match p {
    OneUse => Linear
    Discardable => Affine
    Copyable => Cartesian
  }
}

///|
/// Authoritative per-step confidentiality / flow policy (`R2-05`).
/// The bridge NEVER auto-synthesizes `declassifies = true` or `public_output_deps`
/// from port colors; callers declare explicit authorized flows here.
#derive(Eq, Debug)
pub(all) struct StepFlowPolicy {
  declassifies : Bool
  public_output_deps : Array[(Int, Array[Int])]
}

///|
/// Authoritative visibility & declassification policy for lifting `@pv.Port`
/// (`R2-05`). Intrinsic secret kinds (`Key | Nonce | Share | Plaintext`) are
/// ALWAYS `Secret` and intrinsic public kinds (`Ciphertext | Commitment |
/// Signature | Transcript | Receipt`) are ALWAYS `Public`. Parameterized
/// `Opaque(tag)` and `Authority(tag)` ports look up `wire_base_name(p.wire)` in
/// `port_visibilities` and **FAIL CLOSED as `Secret`** when undeclared (zero
/// name-prefix heuristics!).
pub(all) struct BridgeVisibilityPolicy {
  port_visibilities : Map[String, Visibility]
  step_flows : Map[String, StepFlowPolicy]
}

///|
pub fn BridgeVisibilityPolicy::empty() -> BridgeVisibilityPolicy {
  { port_visibilities: Map([]), step_flows: Map([]) }
}

///|
/// Authoritative visibility and declassification policy for the ECDSA custody
/// signing pipelines (`ECDSA-015`..`ECDSA-019`, `R2-05`).
pub fn BridgeVisibilityPolicy::ecdsa_signing(
  curve : @pv.EcdsaCurve,
) -> BridgeVisibilityPolicy {
  let ports = @pv.ecdsa_signing_ports(curve)
  let pv_map : Map[String, Visibility] = Map([])
  pv_map.set(wire_base_name(ports.key_use.wire), Secret)
  pv_map.set(wire_base_name(ports.prehashed_cap.wire), Secret)
  pv_map.set(wire_base_name(ports.ephemeral_k.wire), Secret)
  pv_map.set(wire_base_name(ports.raw_prehashed_digest.wire), Public)
  pv_map.set(wire_base_name(ports.authorized_prehashed_digest.wire), Public)
  pv_map.set(wire_base_name(ports.digest_mod_n.wire), Public)
  pv_map.set(wire_base_name(ports.candidate_sig.wire), Public)
  pv_map.set(wire_base_name(ports.verified_sig.wire), Public)
  pv_map.set(wire_base_name(ports.pending_record.wire), Public)

  let flows : Map[String, StepFlowPolicy] = Map([])
  flows.set("authorize", { declassifies: false, public_output_deps: [(1, [1])] })
  flows.set("bind_transcript", {
    declassifies: false,
    public_output_deps: [(1, [1])],
  })
  flows.set("authorize_prehashed", {
    declassifies: false,
    public_output_deps: [(2, [2])],
  })
  flows.set("bind_prehashed_digest", {
    declassifies: false,
    public_output_deps: [(1, [2])],
  })
  flows.set("reserve", { declassifies: false, public_output_deps: [(1, [1])] })
  flows.set("derive_k", { declassifies: false, public_output_deps: [(1, [1])] })
  flows.set("sign_core", { declassifies: true, public_output_deps: [] })
  { port_visibilities: pv_map, step_flows: flows }
}

///|
/// Authoritative cryptographic visibility classification from `@pv.WireKind` (`R2-05`).
/// Intrinsic secret/public wire kinds classify directly; parameterized `Opaque` and
/// `Authority` ports consult `policy.port_visibilities` and fail closed as `Secret`
/// when undeclared (ZERO name-prefix heuristics!).
pub fn infer_visibility_from_vocab_port(
  p : @pv.Port,
  policy? : BridgeVisibilityPolicy = BridgeVisibilityPolicy::empty(),
) -> Visibility {
  match p.wire {
    Key | Nonce | Share | Plaintext => Secret
    Ciphertext | Commitment | Signature | Transcript | Receipt => Public
    Authority(_) | Opaque(_) =>
      match policy.port_visibilities.get(wire_base_name(p.wire)) {
        Some(v) => v
        None => Secret
      }
  }
}

///|
fn extract_curve_tag(domain : String) -> String? {
  if domain.has_prefix("ecdsa.") {
    let suffix = domain[6:].to_owned()
    if suffix.length() > 0 {
      return Some(suffix)
    }
  }
  None
}

///|
fn wire_kind_discriminant(w : @pv.WireKind) -> String {
  match w {
    Plaintext => "Plaintext"
    Key => "Key"
    Nonce => "Nonce"
    Ciphertext => "Ciphertext"
    Commitment => "Commitment"
    Share => "Share"
    Signature => "Signature"
    Transcript => "Transcript"
    Receipt => "Receipt"
    Authority(_) => "Authority"
    Opaque(_) => "Opaque"
  }
}

///|
/// Injective wire base name including constructor discriminant on parameterized kinds (`SF-CAT-17`).
pub fn wire_base_name(w : @pv.WireKind) -> String {
  match w {
    Plaintext => "Plaintext"
    Key => "Key"
    Nonce => "Nonce"
    Ciphertext => "Ciphertext"
    Commitment => "Commitment"
    Share => "Share"
    Signature => "Signature"
    Transcript => "Transcript"
    Receipt => "Receipt"
    Authority(tag) => "Authority:" + tag
    Opaque(tag) => "Opaque:" + tag
  }
}

///|
/// Convert a frozen `@pv.Port` into a structured `TypeExpr::Tagged` preserving
/// `wire_kind`, `suite`, `domain`, `role`, `context`, `curve`, and `authority` tags (`SF-CAT-17`).
pub fn type_expr_from_vocab_port(p : @pv.Port) -> TypeExpr {
  let tags : Array[(String, String)] = [
    ("wire_kind", wire_kind_discriminant(p.wire)),
    ("suite", @pv.suite_label(p.suite)),
    ("domain", p.domain),
    ("role", p.role),
    ("context", p.context),
  ]
  match extract_curve_tag(p.domain) {
    Some(curve) => tags.push(("curve", curve))
    None => ()
  }
  match p.authority_id {
    Some(auth) => tags.push(("authority", auth))
    None => ()
  }
  Tagged(wire_base_name(p.wire), sort_tag_pairs(tags))
}

///|
pub fn cat_port_from_vocab_port(
  name : String,
  p : @pv.Port,
  policy? : BridgeVisibilityPolicy = BridgeVisibilityPolicy::empty(),
) -> CatPort {
  CatPort::make(
    name,
    type_expr_from_vocab_port(p),
    wire_discipline_from_use_policy(p.use_policy),
    visibility=infer_visibility_from_vocab_port(p, policy~),
  )
}

///|
fn short_port_name(p : @pv.Port, idx : Int) -> String {
  let base = wire_base_name(p.wire)
  if base.length() > 0 {
    base
  } else {
    "p" + idx.to_string()
  }
}

///|
/// Key every shared state/effect rail strictly by its canonical resource alias
/// (`R2-04`, matching `libs/protocol_vocab/composition.mbt:1149-1164`) so
/// `ReadState("ledger")@store` and `WriteState("ledger")@store` serialize onto
/// ONE ordered shared resource rail while preserving read/write kind as step metadata!
fn rail_name_for_alias(alias_name : String) -> String {
  alias_name
}

///|
fn lift_primitive_step(
  prim_id : String,
  aliases : Array[String],
  registry : @pv.PrimitiveRegistry,
  policy : BridgeVisibilityPolicy,
  binding : DiagramBinding,
) -> Result[StringDiagram, CatError] {
  let decl = match registry.lookup(prim_id) {
    Some(d) => d
    None => return Err(UnknownReference(prim_id))
  }
  if aliases.length() != decl.effect_slots.length() {
    return Err(
      BindingMismatch(
        "primitive '" +
        prim_id +
        "' expects " +
        decl.effect_slots.length().to_string() +
        " effect alias(es), got " +
        aliases.length().to_string(),
      ),
    )
  }
  let ins : Array[CatPort] = []
  for i = 0; i < decl.inputs.length(); i = i + 1 {
    ins.push(
      cat_port_from_vocab_port(
        short_port_name(decl.inputs[i], i),
        decl.inputs[i],
        policy~,
      ),
    )
  }
  let outs : Array[CatPort] = []
  for i = 0; i < decl.outputs.length(); i = i + 1 {
    outs.push(
      cat_port_from_vocab_port(
        short_port_name(decl.outputs[i], i),
        decl.outputs[i],
        policy~,
      ),
    )
  }
  let rails : Array[String] = []
  let eff_meta : Array[String] = []
  for i = 0; i < decl.effect_slots.length(); i = i + 1 {
    let rn = rail_name_for_alias(aliases[i])
    eff_meta.push(decl.effect_slots[i].label() + "@" + aliases[i])
    if !rails.contains(rn) {
      rails.push(rn)
    }
  }
  let box_cls : BoxClass = if !rails.is_empty() {
    Effectful(rails)
  } else if prim_id == "derive_k" {
    Causal
  } else {
    Pure
  }

  // R2-05: Authoritative per-step declassification & public-output-dependency lookup ONLY
  // (NEVER auto-synthesize `declassifies = true` or `public_output_deps` from port colors!).
  let (declass, pub_deps) : (Bool, Array[(Int, Array[Int])]) = match
    policy.step_flows.get(prim_id) {
    Some(flow) =>
      (
        flow.declassifies,
        flow.public_output_deps.map(fn(pair) { (pair.0, pair.1.copy()) }),
      )
    None => (false, [])
  }

  let op_label = if eff_meta.is_empty() {
    decl.clause_id
  } else {
    decl.clause_id + "[" + join_strs(eff_meta, ",") + "]"
  }
  let ev_summary = if eff_meta.is_empty() {
    "Checked primitive '" + prim_id + "' (" + decl.kind.label() + ")"
  } else {
    "Checked primitive '" +
    prim_id +
    "' (" +
    decl.kind.label() +
    "; effects: " +
    join_strs(eff_meta, ", ") +
    ")"
  }
  let ev = [
    make_evidence(
      SpecClause,
      decl.clause_id,
      "protocol_vocab:" + prim_id,
      ev_summary,
    ),
  ]
  Ok(
    morphism_box(
      prim_id,
      prim_id,
      op_label,
      rails,
      ins,
      outs,
      box_class=Some(box_cls),
      declassifies=declass,
      public_output_deps=pub_deps,
      evidence=ev,
      binding~,
    ),
  )
}

///|
fn lift_conversion_step(
  conv_id : String,
  profile : @pv.ProtocolProfile,
  policy : BridgeVisibilityPolicy,
  binding : DiagramBinding,
) -> Result[StringDiagram, CatError] {
  let conv = match profile.lookup_conversion(conv_id) {
    Some(c) => c
    None => return Err(UnknownReference(conv_id))
  }
  let inp = cat_port_from_vocab_port(
    short_port_name(conv.from, 0),
    conv.from,
    policy~,
  )
  let out = cat_port_from_vocab_port(
    short_port_name(conv.to, 0),
    conv.to,
    policy~,
  )
  let (declass, pub_deps) : (Bool, Array[(Int, Array[Int])]) = match
    policy.step_flows.get("convert:" + conv_id) {
    Some(flow) =>
      (
        flow.declassifies,
        flow.public_output_deps.map(fn(pair) { (pair.0, pair.1.copy()) }),
      )
    None => (false, [])
  }
  let ev = [
    make_evidence(
      SpecClause,
      conv.clause_id,
      "protocol_vocab:convert:" + conv_id,
      "Explicit profile boundary conversion '" + conv_id + "'",
    ),
  ]
  Ok(
    morphism_box(
      "conv_" + conv_id,
      conv_id,
      conv.clause_id,
      [],
      [inp],
      [out],
      box_class=Some(Pure),
      declassifies=declass,
      public_output_deps=pub_deps,
      evidence=ev,
      binding~,
    ),
  )
}

///|
fn lift_protocol_term(
  term : @pv.ProtocolTerm,
  profile : @pv.ProtocolProfile,
  registry : @pv.PrimitiveRegistry,
  policy : BridgeVisibilityPolicy,
  binding : DiagramBinding,
) -> Result[StringDiagram, CatError] {
  match term {
    Unit => Ok(id_diagram([], binding~))
    Identity(p) =>
      Ok(
        id_diagram(
          [cat_port_from_vocab_port(short_port_name(p, 0), p, policy~)],
          binding~,
        ),
      )
    Step(prim_id, aliases) =>
      lift_primitive_step(prim_id, aliases, registry, policy, binding)
    Convert(conv_id) => lift_conversion_step(conv_id, profile, policy, binding)
    Swap(a, b) =>
      Ok(
        swap_box(
          cat_port_from_vocab_port(short_port_name(a, 0), a, policy~),
          cat_port_from_vocab_port(short_port_name(b, 1), b, policy~),
          binding~,
        ),
      )
    Copy(p) =>
      Ok(
        copy_spider(
          cat_port_from_vocab_port(short_port_name(p, 0), p, policy~),
          binding~,
        ),
      )
    Drop(p) =>
      Ok(
        discard_spider(
          cat_port_from_vocab_port(short_port_name(p, 0), p, policy~),
          binding~,
        ),
      )
    Seq(left, right) => {
      let ld = match lift_protocol_term(left, profile, registry, policy, binding) {
        Err(e) => return Err(e)
        Ok(d) => d
      }
      let rd = match
        lift_protocol_term(right, profile, registry, policy, binding) {
        Err(e) => return Err(e)
        Ok(d) => d
      }
      seq(ld, rd, binding=Some(binding))
    }
    Tensor(left, right) => {
      let ld = match lift_protocol_term(left, profile, registry, policy, binding) {
        Err(e) => return Err(e)
        Ok(d) => d
      }
      let rd = match
        lift_protocol_term(right, profile, registry, policy, binding) {
        Err(e) => return Err(e)
        Ok(d) => d
      }
      tensor(ld, rd, binding=Some(binding))
    }
    // SF-CAT-15: Never silently drop the right branch on the single-diagram API!
    Branch(lbl, _, _) => Err(UnsupportedBranchTerm(lbl))
  }
}

///|
fn split_str_char(s : String, sep : Char) -> Array[String] {
  let out : Array[String] = []
  let cur = StringBuilder()
  for ch in s {
    if ch == sep {
      out.push(cur.to_string())
      cur.reset()
    } else {
      cur.write_char(ch)
    }
  }
  out.push(cur.to_string())
  out
}

///|
/// Reconstruct a right-associated sequential `@pv.ProtocolTerm` from a single-path
/// `CheckedProtocol`'s `terminal_paths[0].path_id` and `declared_effects` (`SF-CAT-14`, `SF-CAT-16`).
fn reconstruct_seq_term_from_checked(
  checked : @pv.CheckedProtocol,
  registry : @pv.PrimitiveRegistry,
) -> Result[@pv.ProtocolTerm, CatError] {
  if checked.terminal_paths.length() != 1 {
    return Err(
      BindingMismatch(
        "fallback string_diagram_from_checked requires exactly 1 terminal path (got " +
        checked.terminal_paths.length().to_string() +
        "); pass explicit ProtocolTerm or use string_diagrams_from_checked_branches",
      ),
    )
  }
  let segments = split_str_char(checked.terminal_paths[0].path_id, ';')
  let steps : Array[@pv.ProtocolTerm] = []
  let mut eff_cursor = 0
  for seg in segments {
    if seg.has_prefix("step:") {
      let pid = seg[5:].to_owned()
      let decl = match registry.lookup(pid) {
        Some(d) => d
        None => return Err(UnknownReference(pid))
      }
      let aliases : Array[String] = []
      for slot_i = 0; slot_i < decl.effect_slots.length(); slot_i = slot_i + 1 {
        if eff_cursor >= checked.declared_effects.length() {
          return Err(
            BindingMismatch(
              "declared_effects exhausted while reconstructing aliases for step '" +
              pid +
              "'",
            ),
          )
        }
        let de = checked.declared_effects[eff_cursor]
        if de.kind != decl.effect_slots[slot_i] {
          return Err(
            BindingMismatch(
              "declared effect kind mismatch on step '" + pid + "'",
            ),
          )
        }
        aliases.push(de.alias_name)
        eff_cursor = eff_cursor + 1
      }
      steps.push(@pv.ProtocolTerm::Step(pid, aliases))
    } else if seg.has_prefix("convert:") {
      let cid = seg[8:].to_owned()
      steps.push(@pv.ProtocolTerm::Convert(cid))
    } else {
      return Err(
        BindingMismatch(
          "cannot reconstruct non-sequential path segment '" +
          seg +
          "' without explicit ProtocolTerm",
        ),
      )
    }
  }
  if eff_cursor != checked.declared_effects.length() {
    return Err(
      BindingMismatch(
        "checked.declared_effects count disagrees with reconstructed terminal path",
      ),
    )
  }
  if steps.is_empty() {
    return Err(BindingMismatch("checked protocol has empty path"))
  }
  // Build right-associated Seq matching `ecdsa_signing_protocol_term()`
  let mut term = steps[steps.length() - 1]
  for i = steps.length() - 2; i >= 0; i = i - 1 {
    term = @pv.ProtocolTerm::Seq(steps[i], term)
  }
  Ok(term)
}

///|
fn make_vocab_binding(
  checked : @pv.CheckedProtocol,
  live_prof_d : @ct.Digest32,
  live_reg_d : @ct.Digest32,
  diagram_id : String,
  title : String,
  subtitle : String,
  domain : String,
) -> DiagramBinding {
  let did = if diagram_id == "" { checked.protocol_id } else { diagram_id }
  let ttl = if title == "" { checked.protocol_id } else { title }
  let sub = if subtitle == "" {
    "Lifted from protocol_vocab (" + checked.profile_id + ")"
  } else {
    subtitle
  }
  let rev_d = @pv.sha256_utf8(
    did +
    ":" +
    checked.description_digest.to_hex() +
    ":" +
    live_prof_d.to_hex() +
    ":" +
    live_reg_d.to_hex(),
  )
  {
    schema_version: 1,
    diagram_id: did,
    title: ttl,
    subtitle: sub,
    domain,
    description_digest: checked.description_digest,
    checked_term_digest: checked.description_digest,
    profile_digest: live_prof_d,
    registry_digest: live_reg_d,
    revision_digest: rev_d,
  }
}

///|
/// Lift a checked `libs/protocol_vocab` `CheckedProtocol` into a validated Silverfire
/// Freyd/SMC `ValidatedStringDiagram` (`SF-CAT-14`..`SF-CAT-17`).
pub fn string_diagram_from_checked(
  checked : @pv.CheckedProtocol,
  profile : @pv.ProtocolProfile,
  registry : @pv.PrimitiveRegistry,
  term? : @pv.ProtocolTerm? = None,
  visibility_policy? : BridgeVisibilityPolicy = BridgeVisibilityPolicy::empty(),
  diagram_id? : String = "",
  title? : String = "",
  subtitle? : String = "",
  domain? : String = "protocol_vocab",
) -> Result[ValidatedStringDiagram, CatError] {
  let live_prof_d = profile.digest()
  let live_reg_d = registry.digest()
  if checked.profile_id != profile.profile_id ||
    checked.profile_revision != profile.revision ||
    checked.registry_revision != registry.revision ||
    !ct_digests_equal(checked.profile_digest, live_prof_d) ||
    !ct_digests_equal(checked.registry_digest, live_reg_d) {
    return Err(
      BindingMismatch(
        "CheckedProtocol does not match supplied ProtocolProfile or PrimitiveRegistry digest/revision",
      ),
    )
  }

  let binding = make_vocab_binding(
    checked,
    live_prof_d,
    live_reg_d,
    diagram_id,
    title,
    subtitle,
    domain,
  )

  let verified_term : @pv.ProtocolTerm = match term {
    Some(t) => t
    None =>
      match reconstruct_seq_term_from_checked(checked, registry) {
        Err(e) => return Err(e)
        Ok(t) => t
      }
  }

  // SF-CAT-14: Re-elaborate BOTH explicit and reconstructed terms and bind strictly to `checked.description_digest`!
  let rechecked = try {
    @pv.elaborate(checked.protocol_id, verified_term, profile, registry)
  } catch {
    _ =>
      return Err(
        BindingMismatch(
          "ProtocolTerm failed elaboration against profile/registry",
        ),
      )
  }
  if !ct_digests_equal(
      rechecked.description_digest,
      checked.description_digest,
    ) ||
    rechecked.inputs != checked.inputs ||
    rechecked.outputs != checked.outputs ||
    rechecked.declared_effects != checked.declared_effects {
    return Err(
      BindingMismatch(
        "re-elaborated ProtocolTerm does not match CheckedProtocol description_digest, boundary, or declared effects",
      ),
    )
  }

  let raw_diagram = match
    lift_protocol_term(
      verified_term,
      profile,
      registry,
      visibility_policy,
      binding,
    ) {
    Err(e) => return Err(e)
    Ok(d) => d
  }
  validate_string_diagram(raw_diagram)
}

///|
fn expand_branch_terms(
  term : @pv.ProtocolTerm,
) -> Array[(String, @pv.ProtocolTerm)] {
  match term {
    Branch(lbl, left, right) => {
      let out : Array[(String, @pv.ProtocolTerm)] = []
      for lc in expand_branch_terms(left) {
        let k = if lc.0 == "" { lbl + ".left" } else { lbl + ".left/" + lc.0 }
        out.push((k, lc.1))
      }
      for rc in expand_branch_terms(right) {
        let k = if rc.0 == "" { lbl + ".right" } else { lbl + ".right/" + rc.0 }
        out.push((k, rc.1))
      }
      out
    }
    Seq(l, r) => {
      let out : Array[(String, @pv.ProtocolTerm)] = []
      for lc in expand_branch_terms(l) {
        for rc in expand_branch_terms(r) {
          let k = if lc.0 == "" {
            rc.0
          } else if rc.0 == "" {
            lc.0
          } else {
            lc.0 + ";" + rc.0
          }
          out.push((k, @pv.ProtocolTerm::Seq(lc.1, rc.1)))
        }
      }
      out
    }
    Tensor(l, r) => {
      let out : Array[(String, @pv.ProtocolTerm)] = []
      for lc in expand_branch_terms(l) {
        for rc in expand_branch_terms(r) {
          let k = if lc.0 == "" {
            rc.0
          } else if rc.0 == "" {
            lc.0
          } else {
            lc.0 + "||" + rc.0
          }
          out.push((k, @pv.ProtocolTerm::Tensor(lc.1, rc.1)))
        }
      }
      out
    }
    other => [("", other)]
  }
}

///|
/// Enumerate and lift EVERY branch alternative of a `ProtocolTerm::Branch` into
/// separate validated `ValidatedStringDiagram` cases preserving both alternatives
/// and common boundary binding (`SF-CAT-15`).
pub fn string_diagrams_from_checked_branches(
  checked : @pv.CheckedProtocol,
  profile : @pv.ProtocolProfile,
  registry : @pv.PrimitiveRegistry,
  term : @pv.ProtocolTerm,
  visibility_policy? : BridgeVisibilityPolicy = BridgeVisibilityPolicy::empty(),
  diagram_id? : String = "",
  title? : String = "",
  subtitle? : String = "",
  domain? : String = "protocol_vocab",
) -> Result[Array[(String, ValidatedStringDiagram)], CatError] {
  let live_prof_d = profile.digest()
  let live_reg_d = registry.digest()
  if checked.profile_id != profile.profile_id ||
    checked.profile_revision != profile.revision ||
    checked.registry_revision != registry.revision ||
    !ct_digests_equal(checked.profile_digest, live_prof_d) ||
    !ct_digests_equal(checked.registry_digest, live_reg_d) {
    return Err(
      BindingMismatch(
        "CheckedProtocol does not match supplied ProtocolProfile or PrimitiveRegistry",
      ),
    )
  }
  let rechecked = try {
    @pv.elaborate(checked.protocol_id, term, profile, registry)
  } catch {
    _ => return Err(BindingMismatch("ProtocolTerm failed elaboration"))
  }
  if !ct_digests_equal(rechecked.description_digest, checked.description_digest) {
    return Err(BindingMismatch("ProtocolTerm digest disagrees with CheckedProtocol"))
  }

  let base_binding = make_vocab_binding(
    checked,
    live_prof_d,
    live_reg_d,
    diagram_id,
    title,
    subtitle,
    domain,
  )
  let cases = expand_branch_terms(term)
  let results : Array[(String, ValidatedStringDiagram)] = []
  for pair in cases {
    let (case_id, branch_term) = pair
    let label = if case_id == "" { "main" } else { case_id }
    let case_binding : DiagramBinding = {
      ..base_binding,
      diagram_id: base_binding.diagram_id + ":" + label,
      subtitle: base_binding.subtitle + " [" + label + "]",
    }
    let raw = match
      lift_protocol_term(
        branch_term,
        profile,
        registry,
        visibility_policy,
        case_binding,
      ) {
      Err(e) => return Err(e)
      Ok(d) => d
    }
    match validate_string_diagram(raw) {
      Err(e) => return Err(e)
      Ok(v) => results.push((label, v))
    }
  }
  Ok(results)
}
