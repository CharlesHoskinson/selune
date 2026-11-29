import { STALE_DEMO } from "./mars-data.js";

export const STORY_STEPS = [
  { id: "source", label: "Source" },
  { id: "search", label: "Bounded search" },
  { id: "proof", label: "Model proof" },
  { id: "implementation", label: "Implementation" },
  { id: "change", label: "Source edit" },
];

const escrowChange = STALE_DEMO.token_escrow;
const queueChange = STALE_DEMO.selune_commit_queue;

const CHAPTERS = {
  token_escrow: {
    source: {
      title: "How many tokens must escrow preserve?",
      description: "ESC-001 requires a total of one token across the sender, escrow and recipient accounts. Follow the link from the source statement to Conservation, which pins its exact text by digest.",
      scope: "all",
      nodeIds: ["Conservation"],
      sourceIds: ["ESC-001"],
      selectedId: "Conservation",
      simulateStale: false,
    },
    search: {
      title: "Can the transfer settle, and can the checks catch a fault?",
      description: "Quint exhaustively searches the finite escrow model. The settlement witness reaches a recipient with one token and a receipt. The mutant checks catch a duplicated lock and a missing receipt.",
      scope: 1,
      nodeIds: ["Protocol"],
      sourceIds: [],
      selectedId: "Protocol",
      simulateStale: false,
    },
    proof: {
      title: "What holds in every reachable escrow state?",
      description: "Veil and Lean prove by induction that the model conserves the token, keeps balances nonnegative and requires a receipt for delivery. CombinedSafety joins those three invariants.",
      scope: 2,
      nodeIds: ["Conservation", "NoOverdraft", "DeliveryReceipt", "CombinedSafety"],
      sourceIds: ["ESC-001", "ESC-002", "ESC-003", "ESC-004", "ESC-006", "ESC-007"],
      selectedId: "CombinedSafety",
      simulateStale: false,
    },
    implementation: {
      title: "What does the escrow implementation still owe?",
      description: "Debit proves that subtracting one from a positive natural-number balance decreases it. Three typed journal obligations remain owed. They require that the acknowledged sequence number never decreases and that repeats or reordering leave the result unchanged.",
      scope: 3,
      nodeIds: ["Debit", "JournalMonotone", "JournalReplay", "JournalReorder"],
      sourceIds: ["ESC-005", "ESC-008", "ESC-009", "ESC-010"],
      selectedId: "JournalMonotone",
      simulateStale: false,
    },
    change: {
      title: "What happens if one token becomes two?",
      description: "The simulator changes ‘one token’ to ‘two tokens’ in ESC-001 and recomputes the statement digest. Conservation points to the original digest, so MARS reports stale-source for that row.",
      scope: 2,
      nodeIds: escrowChange.rows,
      sourceIds: [escrowChange.source_label],
      selectedId: escrowChange.block,
      simulateStale: true,
    },
  },
  selune_commit_queue: {
    source: {
      title: "What must the merge queue preserve?",
      description: "SEL-005 requires the queue to preserve five commit invariants through batching, bisection, read-set replay, cancellation and revert. QueueImplementation pins the digest of this statement.",
      scope: "all",
      nodeIds: ["QueueImplementation"],
      sourceIds: ["SEL-005"],
      selectedId: "QueueImplementation",
      simulateStale: false,
    },
    search: {
      title: "Can a candidate reach cancellation?",
      description: "Quint uses seed 2 to sample up to 100 traces of at most 4 steps. Its witness, w_cancelled, reaches a state with a cancelled candidate.",
      scope: 1,
      nodeIds: ["Queue"],
      sourceIds: [],
      selectedId: "Queue",
      simulateStale: false,
    },
    proof: {
      title: "What holds in every reachable queue state?",
      description: "Veil and Lean prove seven model obligations by induction. CombinedSafety joins the invariants for valid revisions, read-set agreement at commit, matching closure evidence, preserved commit history and blocked publication after cancellation.",
      scope: 2,
      nodeIds: [
        "SafeRevision",
        "ReadSetAtCommit",
        "ClosureEvidence",
        "AcceptedHistory",
        "CancelledPublication",
        "FiveInvariants",
        "CombinedSafety",
      ],
      sourceIds: [],
      selectedId: "CombinedSafety",
      simulateStale: false,
    },
    implementation: {
      title: "What still needs proof in the merge queue?",
      description: "QueueImplementation links SEL-005 to the proved model invariants in CombinedSafety. The refinement stays open until a proof shows that each implementation transition preserves all five invariants.",
      scope: 3,
      nodeIds: ["QueueImplementation", "CombinedSafety"],
      sourceIds: ["SEL-005"],
      selectedId: "QueueImplementation",
      simulateStale: false,
    },
    change: {
      title: "What happens if ‘shall’ becomes ‘should’?",
      description: "The simulator changes ‘shall’ to ‘should’ in SEL-005 and recomputes the statement digest. QueueImplementation points to the original digest, so MARS reports stale-source for that row.",
      scope: 3,
      nodeIds: queueChange.rows,
      sourceIds: [queueChange.source_label],
      selectedId: queueChange.block,
      simulateStale: true,
    },
  },
};

export function getStoryChapter(datasetKey, stepId) {
  if (typeof datasetKey !== "string" || !Object.hasOwn(CHAPTERS, datasetKey)) return null;
  const chapters = CHAPTERS[datasetKey];
  if (typeof stepId !== "string" || !Object.hasOwn(chapters, stepId)) return null;
  return chapters[stepId];
}
