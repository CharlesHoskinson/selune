# Selûne Cardano Conway Ledger Gate G0–G2 Three-Role Specialist Interrogation & Resolution Transcript

> Synthesized from blinded pre-implementation Gate G0–G2 specialist interrogation on `2026-11-30` BEFORE drafting production MoonBit Conway ledger code:
> - **Formal Methods Engineer & Algebraist Seat:** `CLG-FM-Q1`..`Q4` & `CLG-ALG-Q1`..`Q4`
> - **Cryptographer & Security Engineer Seat:** `CLG-SEC-Q1`..`Q4` & `CLG-ALG-F1`..`F4`
> - **Source Provenance:** 23 pinned upstream `IntersectMBO/cardano-ledger` files at `1aafd91cee9fa83a170cdb44ea5d52003e7cbcb0` (`examples/oracles/cardano-ledger/MANIFEST.sha256`).

---

## Key Architectural Decisions Locked Before Gate G3 Coding

1. **Exact STS Evaluation Order (`CLG-FM-Q1`, `CLG-ALG-F1`):**
   - Per pinned `Ledger.hs:383-457`, a valid transaction runs `CERTS -> GOV` (so `GOV` sees post-certificate DRep/pool/committee state), while `UTXOW -> UTXO -> UTXOS` receives the **pre-`CERTS` certificate snapshot** for deposit/refund calculation!
   - On `Phase2Valid` (`isValid == true` and scripts pass), all UTxO, certificate, governance, withdrawal, fee, and donation effects commit atomically.
   - On `Phase2Invalid` (`isValid == false` and script hook fails), ONLY the collateral settlement commits (`U' = (U \ C) ∪ O_c`, net Ada collateral added to `utxosFees`, return output inserted at `TxIx = outputs.length()`); staged certificates, governance updates, withdrawals, and donations are discarded (`CLG-FM-Q2`, `CLG-SEC-Q2`).
   - Any `Phase1` failure or `ValidationTagMismatch` (`isValid` disagrees with script evaluation) leaves the parent state root completely unchanged (`CLG-FM-Q2`).
2. **CIP-49 `verifyEcdsaSecp256k1Signature` Error-vs-False Split (`CLG-FM-Q4`, `CLG-SEC-Q1`):**
   - Directly invokes `libs/crypto_ecdsa::verify_secp256k1_cip49(pubkey_33, digest_32, sig_64)`:
     - Wrong byte lengths (`pubkey != 33`, `digest != 32`, `sig != 64`) or invalid/off-curve/hybrid 33-byte SEC 1 public key -> `MalformedInputError` (**Plutus builtin evaluation error**, aborting script!).
     - Well-formed inputs with high-$S$ (`s > floor(n/2)`), `r = 0`, `s = 0`, `r >= n`, `s >= n`, or failed equation -> `InvalidSignature` (**Plutus builtin boolean `false`**, which a script such as `not(verify(...))` can branch on!).
   - Full UPLC evaluation, Byron addresses, and Schnorr/other Plutus builtins remain explicitly labeled `unsupported` / `OOS` (`CLG-SEC-Q1`, `CLG-ALG-F4`).
3. **Exact Multi-Asset & Widened Ada Value Conservation (`CLG-ALG-Q1`, `CLG-SEC-Q4`, `CLG-ALG-F1`):**
   - `Coin` and output token quantities use non-negative `UInt64` / widened `UInt128` (`BigInt` / `crypto_core::U256`) sums so summing two `2^63 - 1` inputs or outputs past `2^64` never silently wraps `Int64`!
   - Full preservation equation:
     $$\text{consumed}(U, \text{certState}_{\text{pre}}, tx) = \text{utxoIn} + \text{refunds}_{\text{stored}} + \text{withdrawals} + \text{mint}^+ = \text{utxoOut} + \text{fee} + \text{deposits} + \text{donation} + \text{mint}^- = \text{produced}$$
   - Refunds read the deposit stored at original registration (never the current protocol parameter!).
   - Collateral inputs MAY hold native tokens if and only if the collateral return output restores EVERY non-Ada token (net collateral is Ada-only!), and `collateralBalance * 100 >= fee * collateralPercentage` is checked in widened unsigned arithmetic (`mul_wide_u64`), rejecting script-locked collateral (`ScriptsNotPaidUTxO`).
4. **CIP-1694 Ratification, Zero-Denominator Guard, and `OMap` Ordering (`CLG-FM-Q3`, `CLG-ALG-Q2`, `CLG-ALG-Q3`, `CLG-SEC-Q3`, `CLG-ALG-F2`):**
   - Exact ratification priority order: `NoConfidence > UpdateCommittee > NewConstitution > HardForkInitiation > ParameterChange > TreasuryWithdrawals > InfoAction`, preserving **`OMap` / `OSet` insertion order** for equal-priority ties (never sorting proposals by `GovActionId`!), while ordinary vote maps serialize in canonical sorted key order for 4-target determinism (`SCR-008`).
   - Exact zero-denominator guard (`Ratify.hs:132,177,235`): absent threshold -> accepted; zero threshold (`thresh_num == 0`) -> accepted; positive threshold with `denom == 0` -> **rejected (`false`)**; positive denominator -> exact widened `mul_wide_u64(yes, thresh_den) >= mul_wide_u64(denom, thresh_num)` (never overflowing signed `Int64` at $t = 2^{61} - 1$!).
   - `PrevGovActionId` lineage is strictly per-purpose (`PParamUpdate`, `HardFork`, `Committee`, `Constitution`); enacting an action updates `EnactState` immediately for subsequent actions in the same `RATIFY` fold, delays further actions if delaying (`NoConfidence`, `UpdateCommittee`, `NewConstitution`, `HardForkInitiation`), prunes conflicting siblings + descendants, and refunds every removed/expired proposal's deposit **exactly once** (returning unregistered reward accounts to treasury). `InfoAction` is admitted at `GOV` and expires cleanly without ratifying.
5. **Honest Oracle Provenance vs. Hand-Ported Scenarios (`CLG-ALG-F4`):**
   - The 23 copied upstream Haskell files in `examples/oracles/cardano-ledger/conway/` (`MANIFEST.sha256`, `1aafd91c`) provide **pinned normative rule provenance**.
   - Every scenario in our frozen 4-target test corpus carries an explicit provenance tag: `hand_ported_from_haskell_imp` (traceable to exact `Imp/*.hs` file & line, explicitly NOT claimed as GHC-executed differential output unless executed by a pinned Haskell runner!) vs `unsupported_oos_uplc` for full UPLC evaluator cases.
6. **Parallel `UtxoProfile` Conflict Completeness (`CLG-ALG-F3`, `CLG-ALG-Q4`):**
   - Parallel precheck read/write sets include spend inputs $S$, collateral inputs $C$, reference inputs $R$, collateral return outputs, reward accounts, DRep/committee/proposal global state keys, dormant-epoch counter, and cumulative block caps; any intra-block double-spend or invalid transaction rejects the block identically to serial `BBODY` (`root_equals_serial == true`).
