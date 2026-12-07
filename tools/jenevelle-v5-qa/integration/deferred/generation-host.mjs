// Deferred v5 module (NEVER eagerly imported in initial closure): Generation Host.
// Owns renderer generation counter and checked 8-tuple frame-input validation.

export const DEFERRED_KIND = "generation_host";

export function createGenerationHost(initialGeneration = 1) {
  let generation = initialGeneration;
  let activeTicket = 0;
  return {
    currentGeneration: () => generation,
    nextGeneration: () => {
      generation += 1;
      return generation;
    },
    nextTicket: () => {
      activeTicket += 1;
      return activeTicket;
    },
    verifyReplyIdentity: (expected, reply) =>
      Boolean(
        reply &&
          reply.tree === expected.tree &&
          reply.scene_revision === expected.scene_revision &&
          reply.artifact_sha256 === expected.artifact_sha256 &&
          reply.clip === expected.clip &&
          reply.scene_ticket === expected.scene_ticket &&
          reply.renderer_generation === generation &&
          reply.profile_sha256 === expected.profile_sha256,
      ),
  };
}
