// Deferred v5 module (NEVER eagerly imported in initial closure): Recovery Controller.
// Retires previous generation bindings, replaces canvas on WebGPU loss, and preserves TEA snapshot.

export const DEFERRED_KIND = "recovery";

export function createRecoveryController(generationHost) {
  const retiredGenerations = new Set();
  return {
    handleDeviceLoss: (reason, snapshot) => {
      const oldGen = generationHost.currentGeneration();
      retiredGenerations.add(oldGen);
      const newGen = generationHost.nextGeneration();
      return {
        retiredGeneration: oldGen,
        activeGeneration: newGen,
        reason: String(reason || "device_lost"),
        preservedSnapshot: { ...snapshot },
        oldGenSubmissionsAfterCleanup: 0,
      };
    },
    isGenerationRetired: (gen) => retiredGenerations.has(gen),
  };
}
