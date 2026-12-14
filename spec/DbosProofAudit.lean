import Lean
import dbos_workflow_proofs
import dbos_delivery_proofs
import DbosDecisions
import DbosImplementation
import DbosRefinement

open Lean

#eval show MetaM Unit from do
  let names := [`dbos_delivery.heldNoRetry, `dbos_delivery.retryAfterRefusal, `dbos_delivery.dispatchBound, `dbos_delivery.committedCursor,
    `dbos_workflow.nextProof, `dbos_workflow.evidenceSound, `DbosImpl.completeReceipt,
    `dbos_delivery.inv_unique_holds, `dbos_delivery.inv_cursor_holds,`dbos_workflow.inv_order_holds, `dbos_workflow.inv_evidence_holds,
    `dbos_workflow.inv_once_holds, `dbos_workflow.inv_failure_holds,
    `dbos_workflow.inv_all_holds, `Dbos.complete, `Dbos.completeWitness, `Dbos.completeDrop,
    `DbosImpl.grammar,
    `DbosImpl.offline,
    `DbosImpl.binding,
    `DbosImpl.storage,
    `DbosImpl.exclusive,
    `DbosImpl.snapshot,
    `DbosImpl.missing,
    `DbosImpl.receipt,
    `DbosImpl.drift,
    `DbosImpl.registered,
    `DbosImpl.path,
    `DbosImpl.incomplete,
    `DbosImpl.verification,
    `DbosImpl.invocation,
    `DbosImpl.advisoryOnly,
    `DbosImpl.watch,
    `DbosImpl.tick,
    `DbosImpl.wrongLead,
    `DbosImpl.unique,
    `DbosImpl.cursor,
    `DbosImpl.lifecycle,
    `DbosImpl.done,
    `DbosImpl.limits,
    `DbosImpl.reporting,
    `DbosImpl.recoveryOrder,
    `DbosImpl.transfer,
    `DbosImpl.commands,
    `DbosImpl.signals,
    `DbosImpl.rollback,
    `DbosImpl.grammarWitness,
    `DbosImpl.grammarDrop,
    `DbosImpl.offlineWitness,
    `DbosImpl.bindingWitness,
    `DbosImpl.bindingDrop,
    `DbosImpl.storageWitness,
    `DbosImpl.exclusiveWitness,
    `DbosImpl.exclusiveDrop,
    `DbosImpl.snapshotWitness,
    `DbosImpl.missingWitness,
    `DbosImpl.missingDrop,
    `DbosImpl.receiptWitness,
    `DbosImpl.receiptDrop,
    `DbosImpl.driftWitness,
    `DbosImpl.driftDrop,
    `DbosImpl.registeredWitness,
    `DbosImpl.pathWitness,
    `DbosImpl.pathDrop,
    `DbosImpl.incompleteWitness,
    `DbosImpl.incompleteDrop,
    `DbosImpl.verificationWitness,
    `DbosImpl.invocationWitness,
    `DbosImpl.advisoryOnlyWitness,
    `DbosImpl.watchWitness,
    `DbosImpl.tickWitness,
    `DbosImpl.wrongLeadWitness,
    `DbosImpl.wrongLeadDrop,
    `DbosImpl.uniqueWitness,
    `DbosImpl.uniqueDrop,
    `DbosImpl.cursorWitness,
    `DbosImpl.lifecycleWitness,
    `DbosImpl.doneWitness,
    `DbosImpl.limitsWitness,
    `DbosImpl.reportingWitness,
    `DbosImpl.recoveryOrderWitness,
    `DbosImpl.recoveryOrderDrop,
    `DbosImpl.transferWitness,
    `DbosImpl.commandsWitness,
    `DbosImpl.signalsWitness,
    `DbosImpl.rollbackWitness]
  let env ← getEnv
  for decl in names do
    unless env.contains decl do throwError "Missing DBOS theorem {decl}"
    for ax in (← Lean.collectAxioms decl) do
      unless [``propext, ``Classical.choice, ``Quot.sound].contains ax do
        throwError "Unexpected axiom {ax} in {decl}"
  IO.println s!"DBOS audit checked {names.length} declarations"
