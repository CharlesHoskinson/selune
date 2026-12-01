///|
/// Exported JS ESM entrypoints for `site/cardano-lab/cardano_mbt.mjs`.

///|
#export_name("cardano_conway_info")
pub fn cardano_conway_info() -> String {
  @conway.demo_conway_info_json()
}

///|
#export_name("cardano_step_utxo_scenario")
pub fn cardano_step_utxo_scenario(scenario_id : String) -> String {
  @conway.demo_utxo_scenario_json(scenario_id)
}

///|
#export_name("cardano_eval_gov_tally")
pub fn cardano_eval_gov_tally(
  cc_yes : Int,
  cc_no : Int,
  cc_resigned : Int,
  cc_min_size : Int,
  drep_yes_ada : Int,
  drep_no_ada : Int,
  drep_abstain_ada : Int,
  drep_expired_ada : Int,
  spo_yes_ada : Int,
  spo_no_ada : Int,
  bootstrap : Bool,
  delaying_already_set : Bool,
) -> String {
  @conway.demo_eval_gov_tally_json(
    cc_yes,
    cc_no,
    cc_resigned,
    cc_min_size,
    drep_yes_ada,
    drep_no_ada,
    drep_abstain_ada,
    drep_expired_ada,
    spo_yes_ada,
    spo_no_ada,
    bootstrap,
    delaying_already_set,
  )
}

///|
#export_name("cardano_eval_utxo_conservation")
pub fn cardano_eval_utxo_conservation(
  inputs_ada : Int,
  refunds_ada : Int,
  withdrawals_ada : Int,
  outputs_ada : Int,
  fee_ada : Int,
  deposits_ada : Int,
  donation_ada : Int,
  phase2_valid : Bool,
  col_in_ada : Int,
  col_ret_ada : Int,
  col_pct : Int,
) -> String {
  @conway.demo_eval_utxo_conservation_json(
    inputs_ada,
    refunds_ada,
    withdrawals_ada,
    outputs_ada,
    fee_ada,
    deposits_ada,
    donation_ada,
    phase2_valid,
    col_in_ada,
    col_ret_ada,
    col_pct,
  )
}

///|
#export_name("cardano_step_gov_scenario")
pub fn cardano_step_gov_scenario(scenario_id : String) -> String {
  @conway.demo_step_gov_scenario_json(scenario_id)
}

///|
#export_name("cardano_multi_epoch_trace")
pub fn cardano_multi_epoch_trace() -> String {
  @conway.demo_multi_epoch_trace_json()
}
