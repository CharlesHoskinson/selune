var $reinterpret_view = new DataView(new ArrayBuffer(8));
function $i64_reinterpret_f64(a) {
  $reinterpret_view.setBigUint64(0, BigInt.asUintN(64, a), false);
  return $reinterpret_view.getFloat64(0, false);
}
function $f32_reinterpret_i32(a) {
  $reinterpret_view.setInt32(0, a, true);
  return $reinterpret_view.getFloat32(0, true);
}
function _M0TP39hoskinson9jenevelle10v5__postfx10LinearRgba(param0, param1, param2, param3) {
  this.r = param0;
  this.g = param1;
  this.b = param2;
  this.a = param3;
}
function _M0TPB5ArrayGsE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError21InvalidObservedLimits(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError21InvalidObservedLimits.prototype.$tag = 0;
function _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError29ObservedLimitBelowPortableCap(param0, param1, param2) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
}
_M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError29ObservedLimitBelowPortableCap.prototype.$tag = 1;
function _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError21TextureBudgetExceeded(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError21TextureBudgetExceeded.prototype.$tag = 2;
function _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError21SamplerBudgetExceeded(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError21SamplerBudgetExceeded.prototype.$tag = 3;
function _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError26PostPassUnitBudgetExceeded(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError26PostPassUnitBudgetExceeded.prototype.$tag = 4;
function _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError19UnitIndexOutOfRange(param0, param1, param2) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
}
_M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError19UnitIndexOutOfRange.prototype.$tag = 5;
function _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError20DuplicateTextureUnit(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError20DuplicateTextureUnit.prototype.$tag = 6;
function _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError20DuplicateSamplerUnit(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError20DuplicateSamplerUnit.prototype.$tag = 7;
function _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError27FixedUnitPlacementViolation(param0, param1, param2) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
}
_M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError27FixedUnitPlacementViolation.prototype.$tag = 8;
function _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError29ShadowSamplerMustBeComparison(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError29ShadowSamplerMustBeComparison.prototype.$tag = 9;
function _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError21Unit15PolicyViolation(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError21Unit15PolicyViolation.prototype.$tag = 10;
function _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError20SummaryCountMismatch(param0, param1, param2) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
}
_M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError20SummaryCountMismatch.prototype.$tag = 11;
function _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError19IncompatiblePacking(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError19IncompatiblePacking.prototype.$tag = 12;
function _M0DTPB6ResultGUiiERP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGUiiERP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGUiiERP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGUiiERP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE2Ok.prototype.$tag = 1;
function _M0TP39hoskinson9jenevelle12v5__parallax23ParallaxViewportProfile(param0, param1, param2, param3, param4) {
  this.max_visible_width = param0;
  this.max_ahead = param1;
  this.gameplay_z = param2;
  this.gameplay_ahead = param3;
  this.gameplay_repeat_spares = param4;
}
function _M0TPC13ref3RefGiE(param0) {
  this.val = param0;
}
function _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError14NonFiniteInput(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError14NonFiniteInput.prototype.$tag = 0;
function _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError15InvalidRational(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError15InvalidRational.prototype.$tag = 1;
function _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError11InvalidZoom(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError11InvalidZoom.prototype.$tag = 2;
function _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError17NonPositiveGrowth(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError17NonPositiveGrowth.prototype.$tag = 3;
function _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError24ForegroundDepthViolation(param0, param1, param2) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
}
_M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError24ForegroundDepthViolation.prototype.$tag = 4;
function _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError27ForegroundMarginNotElevated(param0, param1, param2) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
}
_M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError27ForegroundMarginNotElevated.prototype.$tag = 5;
function _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16InvalidDimension(param0, param1, param2) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
}
_M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16InvalidDimension.prototype.$tag = 6;
function _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError21NonDividingChunkWidth(param0, param1, param2) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
}
_M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError21NonDividingChunkWidth.prototype.$tag = 7;
function _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError17AheadBelowMinimum(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError17AheadBelowMinimum.prototype.$tag = 8;
function _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16CapacityExceeded(param0, param1, param2) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
}
_M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16CapacityExceeded.prototype.$tag = 9;
function _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError18StaleFrameRevision(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError18StaleFrameRevision.prototype.$tag = 10;
function _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError23StaleRendererGeneration(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError23StaleRendererGeneration.prototype.$tag = 11;
function _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError21StaleViewportSnapshot(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError21StaleViewportSnapshot.prototype.$tag = 12;
function _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError17InvalidFrameInput(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError17InvalidFrameInput.prototype.$tag = 13;
function _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError20InvalidHazeParameter(param0, param1, param2) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
}
_M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError20InvalidHazeParameter.prototype.$tag = 14;
function _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError13EmptySkyImage(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError13EmptySkyImage.prototype.$tag = 15;
function _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16DuplicateLayerId(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16DuplicateLayerId.prototype.$tag = 16;
function _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError23StagingAllocationFailed(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError23StagingAllocationFailed.prototype.$tag = 17;
function _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError18ShaderAbiViolation(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError18ShaderAbiViolation.prototype.$tag = 18;
function _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError20EvidenceGateRejected(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError20EvidenceGateRejected.prototype.$tag = 19;
function _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok.prototype.$tag = 1;
function _M0TPC16string10StringView(param0, param1, param2) {
  this.str = param0;
  this.start = param1;
  this.end = param2;
}
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax22EmittedParallaxShadersRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax22EmittedParallaxShadersRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax22EmittedParallaxShadersRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax22EmittedParallaxShadersRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok.prototype.$tag = 1;
function _M0TPB9ArrayViewGUiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerEE(param0, param1, param2) {
  this.buf = param0;
  this.start = param1;
  this.end = param2;
}
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok.prototype.$tag = 1;
function _M0TP39hoskinson9jenevelle12v5__parallax15LayerHazeConfig(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9) {
  this.mode = param0;
  this.amount = param1;
  this.mist = param2;
  this.strength = param3;
  this.art_top = param4;
  this.art_bottom = param5;
  this.art_height = param6;
  this.atlas_offset_y = param7;
  this.atlas_tex_height = param8;
  this.has_visible_art = param9;
}
function _M0DTP39hoskinson9jenevelle12v5__parallax12ParallaxMode8Anchored() {}
_M0DTP39hoskinson9jenevelle12v5__parallax12ParallaxMode8Anchored.prototype.$tag = 0;
var _M0DTP39hoskinson9jenevelle12v5__parallax12ParallaxMode8Anchored__ = new _M0DTP39hoskinson9jenevelle12v5__parallax12ParallaxMode8Anchored();
function _M0DTP39hoskinson9jenevelle12v5__parallax12ParallaxMode6Repeat(param0, param1, param2, param3, param4) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
  this._3 = param3;
  this._4 = param4;
}
_M0DTP39hoskinson9jenevelle12v5__parallax12ParallaxMode6Repeat.prototype.$tag = 1;
function _M0DTP39hoskinson9jenevelle12v5__parallax12ParallaxMode11StripChunks(param0, param1, param2, param3, param4) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
  this._3 = param3;
  this._4 = param4;
}
_M0DTP39hoskinson9jenevelle12v5__parallax12ParallaxMode11StripChunks.prototype.$tag = 2;
function _M0DTP39hoskinson9jenevelle12v5__parallax12ParallaxMode12SparseChunks(param0, param1, param2, param3, param4, param5) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
  this._3 = param3;
  this._4 = param4;
  this._5 = param5;
}
_M0DTP39hoskinson9jenevelle12v5__parallax12ParallaxMode12SparseChunks.prototype.$tag = 3;
function _M0DTPB6ResultGURP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax8RationalERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGURP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax8RationalERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGURP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax8RationalERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGURP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax8RationalERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok.prototype.$tag = 1;
function _M0DTPB6ResultGURPC16bigint6BigIntRPC16bigint6BigIntERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGURPC16bigint6BigIntRPC16bigint6BigIntERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGURPC16bigint6BigIntRPC16bigint6BigIntERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGURPC16bigint6BigIntRPC16bigint6BigIntERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok.prototype.$tag = 1;
function _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok.prototype.$tag = 1;
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok.prototype.$tag = 1;
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax9SkyRowLutRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax9SkyRowLutRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax9SkyRowLutRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax9SkyRowLutRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok.prototype.$tag = 1;
function _M0DTP39hoskinson9jenevelle6canvas11CanvasError15NotBootstrapped() {}
_M0DTP39hoskinson9jenevelle6canvas11CanvasError15NotBootstrapped.prototype.$tag = 0;
function _M0DTP39hoskinson9jenevelle6canvas11CanvasError8Disposed() {}
_M0DTP39hoskinson9jenevelle6canvas11CanvasError8Disposed.prototype.$tag = 1;
function _M0DTP39hoskinson9jenevelle6canvas11CanvasError15InvalidViewport(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle6canvas11CanvasError15InvalidViewport.prototype.$tag = 2;
function _M0DTP39hoskinson9jenevelle6canvas11CanvasError10StaleEpoch(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle6canvas11CanvasError10StaleEpoch.prototype.$tag = 3;
function _M0DTP39hoskinson9jenevelle6canvas11CanvasError19FrameAlreadyPending() {}
_M0DTP39hoskinson9jenevelle6canvas11CanvasError19FrameAlreadyPending.prototype.$tag = 4;
function _M0DTP39hoskinson9jenevelle6canvas11CanvasError15HostUnavailable(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle6canvas11CanvasError15HostUnavailable.prototype.$tag = 5;
function _M0DTPB6ResultGRP39hoskinson9jenevelle6canvas16ViewportSnapshotRP39hoskinson9jenevelle6canvas11CanvasErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle6canvas16ViewportSnapshotRP39hoskinson9jenevelle6canvas11CanvasErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRP39hoskinson9jenevelle6canvas16ViewportSnapshotRP39hoskinson9jenevelle6canvas11CanvasErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle6canvas16ViewportSnapshotRP39hoskinson9jenevelle6canvas11CanvasErrorE2Ok.prototype.$tag = 1;
function _M0TP39hoskinson9jenevelle10v5__render14RationalSample(param0, param1) {
  this.num = param0;
  this.den = param1;
}
function _M0DTPB6ResultGURP39hoskinson9jenevelle10v5__render21BackendExecutionClassRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGURP39hoskinson9jenevelle10v5__render21BackendExecutionClassRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGURP39hoskinson9jenevelle10v5__render21BackendExecutionClassRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGURP39hoskinson9jenevelle10v5__render21BackendExecutionClassRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok.prototype.$tag = 1;
function $oob() {
  throw new Error("Index out of bounds");
}
class $PanicError extends Error {}
function $panic(message) {
  throw new $PanicError(message);
}
function _M0TPB13StringBuilder(param0) {
  this.val = param0;
}
var _M0FPB12random__seed = () => {
  const cryptoObj = globalThis.crypto;
  if (cryptoObj != null && typeof cryptoObj.getRandomValues === "function") {
    try {
      const array = new Uint32Array(1);
      cryptoObj.getRandomValues(array);
      return array[0] | 0; // Convert to signed 32
    } catch (_) {
      // The host refuses Web Crypto here, e.g. Workers at module load
    }
  }
  return Math.floor(Math.random() * 0x100000000) | 0; // Fallback to Math.random
};
var _M0FPB19int__to__string__js = (x, radix) => {
  return x.toString(radix);
};
var _M0FPB21int64__to__string__js = (num, radix) => BigInt.asIntN(64, num).toString(radix);
function $makebytes(a, b) {
  const arr = new Uint8Array(a);
  if (b !== 0) {
    arr.fill(b);
  }
  return arr;
}
function $make_array_len_and_init(a, b) {
  const arr = new Array(a);
  arr.fill(b);
  return arr;
}
var _M0FPB13js__index__of = (s, start, end, p) => {
  if (end - start < p.length) return -1;
  if (end === s.length) return s.indexOf(p, start);
  const i = s.substring(start, end).indexOf(p);
  return i < 0 ? i : start + i;
};
var _M0FPB13js__substring = (s, start, end) => start === 0 && end === s.length ? s : s.substring(start, end);
var _M0FPB22js__code__unit__string = (c) => String.fromCharCode(c);
function _M0TPB5ArrayGcE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TPB3MapGiiE(param0, param1, param2, param3, param4, param5, param6) {
  this.entries = param0;
  this.size = param1;
  this.capacity = param2;
  this.capacity_mask = param3;
  this.grow_at = param4;
  this.head = param5;
  this.tail = param6;
}
function _M0TPB3MapGibE(param0, param1, param2, param3, param4, param5, param6) {
  this.entries = param0;
  this.size = param1;
  this.capacity = param2;
  this.capacity_mask = param3;
  this.grow_at = param4;
  this.head = param5;
  this.tail = param6;
}
function _M0TPB3MapGsbE(param0, param1, param2, param3, param4, param5, param6) {
  this.entries = param0;
  this.size = param1;
  this.capacity = param2;
  this.capacity_mask = param3;
  this.grow_at = param4;
  this.head = param5;
  this.tail = param6;
}
function _M0TPB3MapGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(param0, param1, param2, param3, param4, param5, param6) {
  this.entries = param0;
  this.size = param1;
  this.capacity = param2;
  this.capacity_mask = param3;
  this.grow_at = param4;
  this.head = param5;
  this.tail = param6;
}
function _M0TPB3MapGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(param0, param1, param2, param3, param4, param5, param6) {
  this.entries = param0;
  this.size = param1;
  this.capacity = param2;
  this.capacity_mask = param3;
  this.grow_at = param4;
  this.head = param5;
  this.tail = param6;
}
function _M0TPB5EntryGiiE(param0, param1, param2, param3, param4, param5) {
  this.prev = param0;
  this.next = param1;
  this.psl = param2;
  this.hash = param3;
  this.key = param4;
  this.value = param5;
}
function _M0TPB5EntryGibE(param0, param1, param2, param3, param4, param5) {
  this.prev = param0;
  this.next = param1;
  this.psl = param2;
  this.hash = param3;
  this.key = param4;
  this.value = param5;
}
function _M0TPB5EntryGsbE(param0, param1, param2, param3, param4, param5) {
  this.prev = param0;
  this.next = param1;
  this.psl = param2;
  this.hash = param3;
  this.key = param4;
  this.value = param5;
}
function _M0TPB5EntryGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(param0, param1, param2, param3, param4, param5) {
  this.prev = param0;
  this.next = param1;
  this.psl = param2;
  this.hash = param3;
  this.key = param4;
  this.value = param5;
}
function _M0TPB5EntryGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(param0, param1, param2, param3, param4, param5) {
  this.prev = param0;
  this.next = param1;
  this.psl = param2;
  this.hash = param3;
  this.key = param4;
  this.value = param5;
}
var $bytes_literal$0 = new Uint8Array();
function _M0TPB12MutArrayViewGiE(param0, param1, param2) {
  this.buf = param0;
  this.start = param1;
  this.end = param2;
}
function _M0TPB12MutArrayViewGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(param0, param1, param2) {
  this.buf = param0;
  this.start = param1;
  this.end = param2;
}
function _M0TPB8MutLocalGiE(param0) {
  this.val = param0;
}
var _M0MPC16bigint6BigInt9from__int = (x) => BigInt(x);
var _M0MPC16bigint6BigInt21js__to__string__radix = (x, radix) => x.toString(radix);
var _M0MPC16bigint6BigInt11compare__js = (x, y) => x < y ? -1 : x > y ? 1 : 0;
var _M0MPC16bigint6BigInt9equal__js = (x, y) => x === y;
var _M0MPC16bigint6BigInt11from__int64 = (x) => BigInt.asIntN(64, x);
var _M0MPC16bigint6BigInt12op__neg__ffi = (x) => -x;
var _M0MPC16bigint6BigInt12op__add__ffi = (x, y) => x + y;
var _M0MPC16bigint6BigInt12op__sub__ffi = (x, y) => x - y;
var _M0MPC16bigint6BigInt12op__mul__ffi = (x, y) => x * y;
var _M0MPC16bigint6BigInt12op__div__ffi = (x, y) => x / y;
var _M0MPC16bigint6BigInt12op__mod__ffi = (x, y) => x % y;
var _M0MPC16bigint6BigInt7js__shr = (x, y) => x >> BigInt(y);
var _M0MPC16bigint6BigInt8to__uint = (x) => Number(BigInt.asUintN(32, x)) | 0;
var _M0MPC16bigint6BigInt7to__int = (x) => Number(BigInt.asIntN(32, x));
function _M0TP39hoskinson9jenevelle6canvas16ViewportSnapshot(param0, param1, param2, param3, param4, param5) {
  this.css_width = param0;
  this.css_height = param1;
  this.dpr = param2;
  this.backing_width = param3;
  this.backing_height = param4;
  this.snapshot_id = param5;
}
var _M0FP39hoskinson9jenevelle3src12js__rt__boot = () => {
  if (globalThis.__selune_web_rt) return;
  const rt = {
    next: 1,
    els: new Map(),
    primary: new WeakMap(),
    lnext: 1,
    listeners: new Map(),
    files: null,
    alloc(el) {
      if (!el) return 0;
      const id = rt.next++;
      rt.els.set(id, el);
      if (!rt.primary.has(el)) rt.primary.set(el, id);
      return id;
    },
    allocTemp(el) {
      if (!el) return 0;
      const id = rt.next++;
      rt.els.set(id, el);
      return id;
    },
    get(h) {
      return h > 0 ? (rt.els.get(h) || null) : null;
    },
    canonical(h) {
      const el = rt.get(h);
      return el ? (rt.primary.get(el) || 0) : 0;
    },
    same(a, b) {
      const ea = rt.get(a);
      const eb = rt.get(b);
      return ea !== null && ea === eb;
    },
    release(h) {
      if (h > 0) {
        const el = rt.els.get(h);
        rt.els.delete(h);
        if (el && rt.primary.get(el) === h) rt.primary.delete(el);
      }
    },
    normEvent(ev) {
      const t = ev && ev.target ? ev.target : null;
      return JSON.stringify({
        type: ev && ev.type ? String(ev.type) : "",
        key: ev && typeof ev.key === "string" ? ev.key : "",
        code: ev && typeof ev.code === "string" ? ev.code : "",
        ctrl: !!(ev && ev.ctrlKey),
        alt: !!(ev && ev.altKey),
        shift: !!(ev && ev.shiftKey),
        meta: !!(ev && ev.metaKey),
        repeat: !!(ev && ev.repeat),
        composing: !!(ev && ev.isComposing),
        defaultPrevented: !!(ev && ev.defaultPrevented),
        clientX: ev && typeof ev.clientX === "number" ? ev.clientX : 0,
        clientY: ev && typeof ev.clientY === "number" ? ev.clientY : 0,
        button: ev && typeof ev.button === "number" ? ev.button : 0,
        buttons: ev && typeof ev.buttons === "number" ? ev.buttons : 0,
        pointerId: ev && typeof ev.pointerId === "number" ? ev.pointerId : 0,
        value: t && typeof t.value === "string" ? t.value : "",
        selectionStart: t && typeof t.selectionStart === "number" ? t.selectionStart : -1,
        selectionEnd: t && typeof t.selectionEnd === "number" ? t.selectionEnd : -1,
        detail: ev && ev.detail != null ? (typeof ev.detail === "string" ? ev.detail : JSON.stringify(ev.detail)) : ""
      });
    },
    addListener(h, type, cap, pas, cb) {
      const e = rt.get(h);
      if (!e || typeof e.addEventListener !== "function") return 0;
      const fn = (ev) => {
        const prevent = cb(rt.normEvent(ev));
        if (!pas && prevent && ev && typeof ev.preventDefault === "function") ev.preventDefault();
      };
      e.addEventListener(type, fn, { capture: !!cap, passive: !!pas });
      const id = rt.lnext++;
      rt.listeners.set(id, () => e.removeEventListener(type, fn, { capture: !!cap }));
      return id;
    },
    addDocListener(type, cap, pas, cb) {
      if (typeof document === "undefined" || typeof document.addEventListener !== "function") return 0;
      const fn = (ev) => {
        const th = rt.allocTemp(ev && ev.target ? ev.target : null);
        let prevent = false;
        try {
          prevent = cb(th, rt.normEvent(ev));
        } finally {
          rt.release(th);
        }
        if (!pas && prevent && ev && typeof ev.preventDefault === "function") ev.preventDefault();
      };
      document.addEventListener(type, fn, { capture: !!cap, passive: !!pas });
      const id = rt.lnext++;
      rt.listeners.set(id, () => document.removeEventListener(type, fn, { capture: !!cap }));
      return id;
    },
    rmListener(id) {
      const rm = rt.listeners.get(id);
      if (rm) { rt.listeners.delete(id); try { rm(); } catch (_) {} }
    },
    addPopstate(cb) {
      if (typeof window === "undefined" || typeof window.addEventListener !== "function") return 0;
      const fn = () => cb(typeof location !== "undefined" ? String(location.href || "") : "");
      window.addEventListener("popstate", fn);
      const id = rt.lnext++;
      rt.listeners.set(id, () => window.removeEventListener("popstate", fn));
      return id;
    },
    addStorage(cb) {
      if (typeof window === "undefined" || typeof window.addEventListener !== "function") return 0;
      const fn = (ev) => cb(ev && ev.key != null ? String(ev.key) : "", ev && ev.newValue != null ? "F:" + String(ev.newValue) : "A");
      window.addEventListener("storage", fn);
      const id = rt.lnext++;
      rt.listeners.set(id, () => window.removeEventListener("storage", fn));
      return id;
    },
    addMedia(q, cb) {
      if (typeof window === "undefined" || typeof window.matchMedia !== "function") return 0;
      const mql = window.matchMedia(q);
      const fn = (ev) => cb(!!ev.matches);
      mql.addEventListener("change", fn);
      const id = rt.lnext++;
      rt.listeners.set(id, () => mql.removeEventListener("change", fn));
      return id;
    },
    lockRequest(name, on_ok, on_err) {
      if (typeof window === "undefined" || typeof navigator === "undefined" || !navigator.locks || typeof navigator.locks.request !== "function") {
        on_err(0, "web_lock_request");
        return () => {};
      }
      const ac = typeof AbortController === "function" ? new AbortController() : null;
      const opts = ac ? { signal: ac.signal } : {};
      let done = false;
      navigator.locks.request(name, opts, () => {
        if (!done) { done = true; on_ok(); }
      }).catch((err) => {
        if (!done) {
          done = true;
          const isAbort = err && err.name === "AbortError";
          on_err(isAbort ? 1 : 2, err ? String(err.message || err) : "lock_error");
        }
      });
      return () => { if (!done && ac) ac.abort(); };
    },
    resumeAudio(h, on_ok, on_err) {
      const ctx = rt.get(h);
      if (!ctx || typeof ctx.resume !== "function") { on_err(0, "audio_context_resume"); return () => {}; }
      let cancelled = false;
      try {
        Promise.resolve(ctx.resume()).then(() => {
          if (!cancelled) on_ok();
        }, (err) => {
          if (!cancelled) on_err(2, err ? String(err.message || err) : "audio_unlock_rejected");
        });
      } catch (err) {
        on_err(2, err ? String(err.message || err) : "audio_unlock_rejected");
      }
      return () => { cancelled = true; };
    },
    readFileText(name, on_ok, on_err) {
      if (typeof window === "undefined" || typeof FileReader !== "function") {
        on_err(0, "file_read_text_async");
        return () => {};
      }
      const files = rt.files || null;
      const f = files && typeof files.get === "function" ? files.get(name) : null;
      if (!f) { on_err(2, "NotFound:" + name); return () => {}; }
      let cancelled = false;
      Promise.resolve(f.text()).then((txt) => {
        if (!cancelled) on_ok(String(txt));
      }, (err) => {
        if (!cancelled) on_err(2, err ? String(err.message || err) : "file_read_error");
      });
      return () => { cancelled = true; };
    }
  };
  globalThis.__selune_web_rt = rt;
};
function _M0TPB5ArrayGyE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TPB9ArrayViewGyE(param0, param1, param2) {
  this.buf = param0;
  this.start = param1;
  this.end = param2;
}
var _M0FP39hoskinson9jenevelle3idb13js__idb__boot = () => {
  if (globalThis.__selune_idb_rt) return;
  const rt = {
    nextConn: 1,
    nextTx: 1,
    nextBlobId: 1,
    nextSub: 1,
    nextStash: 1,
    conns: new Map(),
    txs: new Map(),
    subs: new Map(),
    stash: new Map(),
    stashBytes(u8) {
      const id = rt.nextStash++;
      const copy = u8 instanceof Uint8Array
        ? new Uint8Array(u8.buffer, u8.byteOffset, u8.byteLength).slice()
        : new Uint8Array(0);
      rt.stash.set(id, copy);
      return id;
    },
    takeBytes(id) {
      const v = rt.stash.get(id);
      rt.stash.delete(id);
      return v instanceof Uint8Array ? v : new Uint8Array(0);
    },
    dropBytes(id) {
      rt.stash.delete(id);
    },
    releaseSpec(spec) {
      if (!spec || typeof spec !== "object") return;
      if (Array.isArray(spec)) {
        for (let i = 0; i < spec.length; i++) rt.releaseSpec(spec[i]);
        return;
      }
      if (typeof spec.sid === "number") {
        rt.stash.delete(spec.sid | 0);
      }
      for (const k of Object.keys(spec)) {
        const v = spec[k];
        if (v && typeof v === "object") rt.releaseSpec(v);
      }
    },
    defineOwn(obj, k, v) {
      Object.defineProperty(obj, k, {
        value: v,
        enumerable: true,
        writable: true,
        configurable: true,
      });
    },
    isReservedKeyPath(kp) {
      if (kp == null) return false;
      if (Array.isArray(kp)) return kp.some((item) => rt.isReservedKeyPath(item));
      const parts = String(kp).split(".");
      for (let i = 0; i < parts.length; i++) {
        if (parts[i].startsWith("__selune_")) return true;
      }
      return false;
    },
    isPlainObject(v) {
      if (!v || typeof v !== "object" || Array.isArray(v)) return false;
      if (typeof Blob !== "undefined" && v instanceof Blob) return false;
      if (v instanceof ArrayBuffer || ArrayBuffer.isView(v)) return false;
      const proto = Object.getPrototypeOf(v);
      return proto === Object.prototype || proto === null;
    },
    isInternalEnvelope(v) {
      if (!rt.isPlainObject(v)) return false;
      return (
        (Object.prototype.hasOwnProperty.call(v, "__selune_text_val") && v.__selune_text_val === true) ||
        (Object.prototype.hasOwnProperty.call(v, "__selune_v2_envelope") && v.__selune_v2_envelope === "blob")
      );
    },
    isStoredJsonObject(v) {
      return rt.isPlainObject(v) && !rt.isInternalEnvelope(v);
    },
    needsEscapeKey(k) {
      return k === "__selune_text_val" || k === "__selune_v2_envelope" || k.startsWith("__selune_esc_");
    },
    escapeJsonObj(v) {
      if (!rt.isPlainObject(v)) return v;
      const keys = Object.keys(v);
      let any = false;
      for (let i = 0; i < keys.length; i++) {
        if (rt.needsEscapeKey(keys[i])) {
          any = true;
          break;
        }
      }
      if (!any) return v;
      const out = {};
      for (let i = 0; i < keys.length; i++) {
        const k = keys[i];
        rt.defineOwn(out, rt.needsEscapeKey(k) ? ("__selune_esc_" + k) : k, v[k]);
      }
      return out;
    },
    unescapeJsonObj(v) {
      if (!rt.isStoredJsonObject(v)) return v;
      const keys = Object.keys(v);
      let any = false;
      for (let i = 0; i < keys.length; i++) {
        if (keys[i].startsWith("__selune_esc_")) {
          any = true;
          break;
        }
      }
      if (!any) return v;
      const out = {};
      for (let i = 0; i < keys.length; i++) {
        const k = keys[i];
        rt.defineOwn(out, k.startsWith("__selune_esc_") ? k.slice("__selune_esc_".length) : k, v[k]);
      }
      return out;
    },
    isValidIdbKey(k) {
      if (typeof k === "number") return Number.isFinite(k);
      if (typeof k === "string") return true;
      if (k instanceof Date) return !Number.isNaN(k.getTime());
      if (k instanceof ArrayBuffer || ArrayBuffer.isView(k)) return true;
      if (Array.isArray(k)) return k.every((item) => rt.isValidIdbKey(item));
      return false;
    },
    extractInlineKey(val, keyPath) {
      if (keyPath == null) return { ok: false, key: undefined };
      if (rt.isReservedKeyPath(keyPath)) return { ok: false, key: undefined };
      if (Array.isArray(keyPath)) {
        const out = [];
        for (const kp of keyPath) {
          const sub = rt.extractInlineKey(val, kp);
          if (!sub.ok) return { ok: false, key: undefined };
          out.push(sub.key);
        }
        return { ok: true, key: out };
      }
      const kpStr = String(keyPath);
      if (rt.isInternalEnvelope(val)) return { ok: false, key: undefined };
      // Extract directly from `val` (the exact object passed to IndexedDB `put`/`add`),
      // never an unescaped copy, so browser validation and IndexedDB always agree 100%.
      const base = val;
      if (kpStr.length === 0) {
        return rt.isValidIdbKey(base) ? { ok: true, key: base } : { ok: false, key: undefined };
      }
      if (!rt.isPlainObject(base) && typeof base !== "string") return { ok: false, key: undefined };
      const parts = kpStr.split(".");
      let cur = base;
      for (const p of parts) {
        if (typeof cur === "string") {
          if (p !== "length") return { ok: false, key: undefined };
          cur = cur.length;
          continue;
        }
        if (!cur || typeof cur !== "object" || !Object.prototype.hasOwnProperty.call(cur, p)) {
          return { ok: false, key: undefined };
        }
        cur = cur[p];
      }
      return rt.isValidIdbKey(cur) ? { ok: true, key: cur } : { ok: false, key: undefined };
    },
    validateInlineKey(os, k, v) {
      if (os.keyPath == null) return;
      const ext = rt.extractInlineKey(v, os.keyPath);
      if (!ext.ok) {
        throw new Error("DataError: inline key missing or invalid at keyPath '" + String(os.keyPath) + "' in store " + String(os.name || ""));
      }
      if (rt.compareKeys(k, ext.key) !== 0) {
        throw new Error("DataError: inline key mismatch for store " + String(os.name || "") + " at keyPath '" + String(os.keyPath) + "'");
      }
    },
    decodeKey(spec) {
      if (!spec || typeof spec !== "object") return 0;
      if (spec.t === "i") return spec.v | 0;
      if (spec.t === "s") return String(spec.v);
      if (spec.t === "b") return rt.takeBytes(spec.sid);
      if (spec.t === "c" && Array.isArray(spec.v)) {
        return spec.v.map((item) => rt.decodeKey(item));
      }
      return 0;
    },
    encodeKey(k) {
      if (typeof k === "number") return { t: "i", v: k | 0 };
      if (typeof k === "string") return { t: "s", v: k };
      if (k instanceof ArrayBuffer) {
        const id = rt.stashBytes(new Uint8Array(k));
        return { t: "b", sid: id };
      }
      if (ArrayBuffer.isView(k)) {
        const u8 = new Uint8Array(k.buffer, k.byteOffset, k.byteLength);
        const id = rt.stashBytes(u8);
        return { t: "b", sid: id };
      }
      if (Array.isArray(k)) {
        return { t: "c", v: k.map((item) => rt.encodeKey(item)) };
      }
      return { t: "s", v: String(k) };
    },
    decodeValWithFallback(spec, txEntry) {
      if (!spec || typeof spec !== "object") return { val: null, blobFallback: null };
      if (spec.t === "j") {
        return { val: rt.escapeJsonObj(JSON.parse(spec.v)), blobFallback: null };
      }
      if (spec.t === "t") {
        return { val: { __selune_text_val: true, v: String(spec.v) }, blobFallback: null };
      }
      if (spec.t === "b") {
        return { val: rt.takeBytes(spec.sid), blobFallback: null };
      }
      if (spec.t === "blob") {
        const u8 = rt.takeBytes(spec.sid);
        const mime = String(spec.mime || "");
        const fallback = { __selune_v2_envelope: "blob", mime, bytes: u8 };
        if (typeof Blob !== "undefined") {
          return { val: new Blob([u8], { type: mime }), blobFallback: fallback };
        }
        return { val: fallback, blobFallback: null };
      }
      if (spec.t === "pending_blob_ref") {
        const adapterId = typeof spec.adapterId === "string" ? spec.adapterId : "";
        const txToken = spec.txToken | 0;
        const pid = spec.pid | 0;
        const txMatches =
          txEntry != null &&
          !txEntry.done &&
          typeof txEntry.adapterId === "string" &&
          txEntry.adapterId.length > 0 &&
          txEntry.adapterId === adapterId &&
          (txEntry.txToken | 0) > 0 &&
          (txEntry.txToken | 0) === txToken &&
          Array.isArray(txEntry.pendingBlobs);
        const pending = txMatches
          ? txEntry.pendingBlobs.find((item) => item.adapterId === adapterId && (item.txToken | 0) === txToken && (item.pid | 0) === pid)
          : null;
        if (!pending) {
          throw new Error("InvalidPendingBlobRef: pending blob (" + adapterId + ":" + String(txToken) + ":" + String(pid) + ") is not valid in this transaction");
        }
        if (pending.blob !== null && typeof Blob !== "undefined" && pending.blob instanceof Blob) {
          const fb = pending.fallbackBytes instanceof Uint8Array
            ? { __selune_v2_envelope: "blob", mime: pending.mime, bytes: pending.fallbackBytes }
            : null;
          return { val: pending.blob, blobFallback: fb };
        }
        if (pending.fallbackBytes instanceof Uint8Array) {
          const fallback = { __selune_v2_envelope: "blob", mime: pending.mime, bytes: pending.fallbackBytes };
          if (typeof Blob !== "undefined") {
            return { val: new Blob([pending.fallbackBytes], { type: pending.mime }), blobFallback: fallback };
          }
          return { val: fallback, blobFallback: null };
        }
        throw new Error("InvalidPendingBlobRef: pending blob " + String(pid) + " has no backing data");
      }
      return { val: null, blobFallback: null };
    },
    putOrAddWithFallback(os, isAdd, v, k, blobFallback, onOk, onErr) {
      const invoke = (valToWrite) => {
        if (isAdd) {
          return os.keyPath != null ? os.add(valToWrite) : os.add(valToWrite, k);
        }
        return os.keyPath != null ? os.put(valToWrite) : os.put(valToWrite, k);
      };
      const attach = (req, allowFallback) => {
        req.onsuccess = () => onOk();
        req.onerror = (ev) => {
          const err = req.error;
          if (allowFallback && blobFallback !== null && err && err.name === "DataCloneError") {
            if (ev && typeof ev.preventDefault === "function") ev.preventDefault();
            if (ev && typeof ev.stopPropagation === "function") ev.stopPropagation();
            try {
              const retryReq = invoke(blobFallback);
              attach(retryReq, false);
            } catch (retryErr) {
              onErr(retryErr);
            }
            return;
          }
          onErr(err);
        };
      };
      let req;
      let usedFallback = false;
      try {
        req = invoke(v);
      } catch (e) {
        // Safari Private Browsing / WebKit MemoryIDBBackingStore throws DataCloneError on Blob
        if (blobFallback !== null && e && e.name === "DataCloneError") {
          usedFallback = true;
          req = invoke(blobFallback);
        } else {
          throw e;
        }
      }
      attach(req, !usedFallback);
    },
    encodeValSync(val, txEntry) {
      if (val === undefined) return { t: "none" };
      const pendingBlobs = txEntry && Array.isArray(txEntry.pendingBlobs) ? txEntry.pendingBlobs : [];
      const adapterId = txEntry && typeof txEntry.adapterId === "string" ? txEntry.adapterId : "";
      const txToken = txEntry && typeof txEntry.txToken === "number" ? (txEntry.txToken | 0) : 0;
      if (typeof Blob !== "undefined" && val instanceof Blob) {
        const pid = rt.nextBlobId++;
        const mime = String(val.type || "");
        const size = typeof val.size === "number" ? (Math.max(0, Math.min(2147483647, val.size)) | 0) : 0;
        pendingBlobs.push({ adapterId, txToken, pid, blob: val, fallbackBytes: null, mime, size });
        return { t: "pending_blob", adapterId, txToken, pid, mime, size };
      }
      if (val instanceof Uint8Array) {
        const id = rt.stashBytes(val);
        return { t: "b", sid: id };
      }
      if (val instanceof ArrayBuffer) {
        const id = rt.stashBytes(new Uint8Array(val));
        return { t: "b", sid: id };
      }
      if (ArrayBuffer.isView(val)) {
        const id = rt.stashBytes(new Uint8Array(val.buffer, val.byteOffset, val.byteLength));
        return { t: "b", sid: id };
      }
      if (rt.isPlainObject(val) && Object.prototype.hasOwnProperty.call(val, "__selune_text_val") && val.__selune_text_val === true) {
        return { t: "t", v: String(val.v || "") };
      }
      if (rt.isPlainObject(val) && Object.prototype.hasOwnProperty.call(val, "__selune_v2_envelope") && val.__selune_v2_envelope === "blob") {
        const raw = val.bytes;
        const u8 = raw instanceof Uint8Array
          ? new Uint8Array(raw.buffer, raw.byteOffset, raw.byteLength).slice()
          : raw instanceof ArrayBuffer
            ? new Uint8Array(raw).slice()
            : ArrayBuffer.isView(raw)
              ? new Uint8Array(raw.buffer, raw.byteOffset, raw.byteLength).slice()
              : new Uint8Array(0);
        const pid = rt.nextBlobId++;
        const mime = String(val.mime || "");
        const size = Math.max(0, Math.min(2147483647, u8.byteLength)) | 0;
        pendingBlobs.push({ adapterId, txToken, pid, blob: null, fallbackBytes: u8, mime, size });
        return { t: "pending_blob", adapterId, txToken, pid, mime, size };
      }
      const unescaped = rt.isStoredJsonObject(val) ? rt.unescapeJsonObj(val) : val;
      return { t: "j", v: JSON.stringify(unescaped) };
    },
    makeKeyRange(spec) {
      if (!spec || spec.t === "unbounded") return undefined;
      if (typeof IDBKeyRange === "undefined") return undefined;
      if (spec.t === "only") return IDBKeyRange.only(rt.decodeKey(spec.k));
      if (spec.t === "lo") return IDBKeyRange.lowerBound(rt.decodeKey(spec.k), !!spec.open);
      if (spec.t === "hi") return IDBKeyRange.upperBound(rt.decodeKey(spec.k), !!spec.open);
      if (spec.t === "bound") {
        return IDBKeyRange.bound(
          rt.decodeKey(spec.lo),
          rt.decodeKey(spec.hi),
          !!spec.loOpen,
          !!spec.hiOpen
        );
      }
      return undefined;
    },
    keyTypeRank(k) {
      // Exact W3C IndexedDB key ordering: Number < Date < String < Binary < Array
      if (typeof k === "number") return 0;
      if (k instanceof Date) return 1;
      if (typeof k === "string") return 2;
      if (k instanceof ArrayBuffer || ArrayBuffer.isView(k)) return 3;
      if (Array.isArray(k)) return 4;
      return 5;
    },
    compareKeys(a, b) {
      if (typeof indexedDB !== "undefined" && indexedDB && typeof indexedDB.cmp === "function") {
        return indexedDB.cmp(a, b);
      }
      const ra = rt.keyTypeRank(a);
      const rb = rt.keyTypeRank(b);
      if (ra !== rb) return ra < rb ? -1 : 1;
      if (ra === 0) return a < b ? -1 : a > b ? 1 : 0;
      if (ra === 1) {
        const ta = a.getTime();
        const tb = b.getTime();
        return ta < tb ? -1 : ta > tb ? 1 : 0;
      }
      if (ra === 2) {
        const m = Math.min(a.length, b.length);
        for (let i = 0; i < m; i++) {
          const ca = a.charCodeAt(i);
          const cb = b.charCodeAt(i);
          if (ca !== cb) return ca < cb ? -1 : 1;
        }
        return a.length < b.length ? -1 : a.length > b.length ? 1 : 0;
      }
      if (ra === 3) {
        const ua = a instanceof ArrayBuffer ? new Uint8Array(a) : new Uint8Array(a.buffer, a.byteOffset, a.byteLength);
        const ub = b instanceof ArrayBuffer ? new Uint8Array(b) : new Uint8Array(b.buffer, b.byteOffset, b.byteLength);
        const m = Math.min(ua.length, ub.length);
        for (let i = 0; i < m; i++) {
          if (ua[i] !== ub[i]) return ua[i] < ub[i] ? -1 : 1;
        }
        return ua.length < ub.length ? -1 : ua.length > ub.length ? 1 : 0;
      }
      if (ra === 4) {
        const m = Math.min(a.length, b.length);
        for (let i = 0; i < m; i++) {
          const c = rt.compareKeys(a[i], b[i]);
          if (c !== 0) return c;
        }
        return a.length < b.length ? -1 : a.length > b.length ? 1 : 0;
      }
      return 0;
    },
    readBlobBytes(blob) {
      if (typeof blob.arrayBuffer === "function") {
        return blob.arrayBuffer().then((buf) => new Uint8Array(buf));
      }
      return new Promise((resolve, reject) => {
        const fr = new FileReader();
        fr.onload = () => resolve(new Uint8Array(fr.result));
        fr.onerror = () => reject(fr.error || new Error("FileReader failed"));
        fr.readAsArrayBuffer(blob);
      });
    },
    classifyErr(err, fallbackCode) {
      const name = err && err.name ? String(err.name) : "";
      const msg = err && err.message ? String(err.message) : String(err || "idb_error");
      if (name === "QuotaExceededError") return { code: 5, msg };
      if (name === "VersionError") return { code: 2, msg };
      if (name === "AbortError") return { code: fallbackCode, msg };
      return { code: fallbackCode, msg: name ? name + ": " + msg : msg };
    }
  };
  globalThis.__selune_idb_rt = rt;
};
function _M0TP39hoskinson9jenevelle10v5__shader19ObservedStageLimits(param0, param1, param2, param3, param4) {
  this.backend = param0;
  this.max_sampled_textures_per_shader_stage = param1;
  this.max_samplers_per_shader_stage = param2;
  this.gl_max_texture_image_units = param3;
  this.null_reason = param4;
}
function _M0DTPB6ResultGfRP39hoskinson9jenevelle10v5__shader8AbiErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGfRP39hoskinson9jenevelle10v5__shader8AbiErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGfRP39hoskinson9jenevelle10v5__shader8AbiErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGfRP39hoskinson9jenevelle10v5__shader8AbiErrorE2Ok.prototype.$tag = 1;
function _M0DTP39hoskinson9jenevelle10v5__shader8AbiError14NonFiniteFloat(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__shader8AbiError14NonFiniteFloat.prototype.$tag = 0;
function _M0DTP39hoskinson9jenevelle10v5__shader8AbiError16InvalidAlphaMode(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__shader8AbiError16InvalidAlphaMode.prototype.$tag = 1;
function _M0DTP39hoskinson9jenevelle10v5__shader8AbiError16InvalidSlotIndex(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__shader8AbiError16InvalidSlotIndex.prototype.$tag = 2;
function _M0DTP39hoskinson9jenevelle10v5__shader8AbiError31InconsistentInfiniteAttenuation(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__shader8AbiError31InconsistentInfiniteAttenuation.prototype.$tag = 3;
function _M0DTP39hoskinson9jenevelle10v5__shader8AbiError17InvalidByteLength(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__shader8AbiError17InvalidByteLength.prototype.$tag = 4;
function _M0DTP39hoskinson9jenevelle10v5__shader8AbiError22NonZeroReservedPadding(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__shader8AbiError22NonZeroReservedPadding.prototype.$tag = 5;
function _M0DTP39hoskinson9jenevelle10v5__shader8AbiError15UvTableOverflow(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__shader8AbiError15UvTableOverflow.prototype.$tag = 6;
function _M0DTP39hoskinson9jenevelle10v5__shader8AbiError23MaterialUvFlipForbidden(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__shader8AbiError23MaterialUvFlipForbidden.prototype.$tag = 7;
function _M0DTP39hoskinson9jenevelle10v5__shader8AbiError20InvalidUnitReference(param0, param1, param2) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
}
_M0DTP39hoskinson9jenevelle10v5__shader8AbiError20InvalidUnitReference.prototype.$tag = 8;
function _M0DTP39hoskinson9jenevelle10v5__shader8AbiError16InvalidLightType(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__shader8AbiError16InvalidLightType.prototype.$tag = 9;
function _M0DTP39hoskinson9jenevelle10v5__shader8AbiError16InvalidAlignment(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__shader8AbiError16InvalidAlignment.prototype.$tag = 10;
function _M0DTP39hoskinson9jenevelle10v5__shader8AbiError22AlignmentLimitExceeded(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__shader8AbiError22AlignmentLimitExceeded.prototype.$tag = 11;
function _M0DTP39hoskinson9jenevelle10v5__shader8AbiError17OffsetOutOfBounds(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__shader8AbiError17OffsetOutOfBounds.prototype.$tag = 12;
function _M0DTP39hoskinson9jenevelle10v5__shader8AbiError22UnalignedDynamicOffset(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__shader8AbiError22UnalignedDynamicOffset.prototype.$tag = 13;
function _M0DTP39hoskinson9jenevelle10v5__shader8AbiError21ReflectedSizeMismatch(param0, param1, param2) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
}
_M0DTP39hoskinson9jenevelle10v5__shader8AbiError21ReflectedSizeMismatch.prototype.$tag = 14;
function _M0DTP39hoskinson9jenevelle10v5__shader8AbiError23ReflectedOffsetMismatch(param0, param1, param2) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
}
_M0DTP39hoskinson9jenevelle10v5__shader8AbiError23ReflectedOffsetMismatch.prototype.$tag = 15;
function _M0DTP39hoskinson9jenevelle10v5__shader8AbiError23ReflectedStrideMismatch(param0, param1, param2) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
}
_M0DTP39hoskinson9jenevelle10v5__shader8AbiError23ReflectedStrideMismatch.prototype.$tag = 16;
function _M0DTP39hoskinson9jenevelle10v5__shader8AbiError24ReflectedBindingMismatch(param0, param1, param2) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
}
_M0DTP39hoskinson9jenevelle10v5__shader8AbiError24ReflectedBindingMismatch.prototype.$tag = 17;
function _M0DTP39hoskinson9jenevelle10v5__shader8AbiError16SentinelMismatch(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__shader8AbiError16SentinelMismatch.prototype.$tag = 18;
function _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render10FrameInputRP39hoskinson9jenevelle10v5__render20FrameValidationErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render10FrameInputRP39hoskinson9jenevelle10v5__render20FrameValidationErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render10FrameInputRP39hoskinson9jenevelle10v5__render20FrameValidationErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render10FrameInputRP39hoskinson9jenevelle10v5__render20FrameValidationErrorE2Ok.prototype.$tag = 1;
function _M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError11InvalidTree(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError11InvalidTree.prototype.$tag = 0;
function _M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError26InvalidSceneRevisionDigest(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError26InvalidSceneRevisionDigest.prototype.$tag = 1;
function _M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError21InvalidArtifactDigest(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError21InvalidArtifactDigest.prototype.$tag = 2;
function _M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError9EmptyClip() {}
_M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError9EmptyClip.prototype.$tag = 3;
var _M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError9EmptyClip__ = new _M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError9EmptyClip();
function _M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError21InvalidRationalSample(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError21InvalidRationalSample.prototype.$tag = 4;
function _M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError19NegativeSceneTicket(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError19NegativeSceneTicket.prototype.$tag = 5;
function _M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError26NegativeRendererGeneration(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError26NegativeRendererGeneration.prototype.$tag = 6;
function _M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError20InvalidProfileDigest(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError20InvalidProfileDigest.prototype.$tag = 7;
function _M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError16StaleSceneTicket(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError16StaleSceneTicket.prototype.$tag = 8;
function _M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError23StaleRendererGeneration(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError23StaleRendererGeneration.prototype.$tag = 9;
function _M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError13FieldMismatch(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError13FieldMismatch.prototype.$tag = 10;
function _M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError23InvalidBufferDescriptor(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError23InvalidBufferDescriptor.prototype.$tag = 11;
function _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordRP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordRP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordRP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordRP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE2Ok.prototype.$tag = 1;
function _M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError18EmptyRequirementId() {}
_M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError18EmptyRequirementId.prototype.$tag = 0;
var _M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError18EmptyRequirementId__ = new _M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError18EmptyRequirementId();
function _M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError16EmptyReceiptPath() {}
_M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError16EmptyReceiptPath.prototype.$tag = 1;
var _M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError16EmptyReceiptPath__ = new _M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError16EmptyReceiptPath();
function _M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError20InvalidReceiptSha256(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError20InvalidReceiptSha256.prototype.$tag = 2;
function _M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError21RequirementIdMismatch(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError21RequirementIdMismatch.prototype.$tag = 3;
function _M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError22DuplicateRequirementId(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError22DuplicateRequirementId.prototype.$tag = 4;
function _M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError24MissingLedgerRequirement(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError24MissingLedgerRequirement.prototype.$tag = 5;
function _M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError23UnexpectedRequirementId(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError23UnexpectedRequirementId.prototype.$tag = 6;
function _M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError19ReceiptPathMismatch(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError19ReceiptPathMismatch.prototype.$tag = 7;
function _M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError21ReceiptDigestMismatch(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError21ReceiptDigestMismatch.prototype.$tag = 8;
function _M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError23KernelAttachmentRefused(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError23KernelAttachmentRefused.prototype.$tag = 9;
function _M0TP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecord(param0, param1, param2, param3, param4, param5, param6) {
  this.requirement_id = param0;
  this.candidate_tree = param1;
  this.scope = param2;
  this.verdict = param3;
  this.tier = param4;
  this.receipt_path = param5;
  this.receipt_sha256 = param6;
}
function $i32_reinterpret_f32(a) {
  $reinterpret_view.setFloat32(0, a, true);
  return $reinterpret_view.getInt32(0, true);
}
function _M0DTPB6ResultGzRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGzRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGzRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGzRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok.prototype.$tag = 1;
function _M0TP39hoskinson9jenevelle12v5__parallax22EmittedParallaxShaders(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9, param10, param11, param12, param13, param14, param15, param16) {
  this.backend = param0;
  this.abi_descriptor_sha256 = param1;
  this.frame_ubo_bytes = param2;
  this.layer_ubo_bytes = param3;
  this.layer_ubo_wgsl_group = param4;
  this.layer_ubo_wgsl_binding = param5;
  this.layer_ubo_glsl_point = param6;
  this.texture_count = param7;
  this.sampler_count = param8;
  this.vertex_source = param9;
  this.fragment_source = param10;
  this.vertex_sha256 = param11;
  this.fragment_sha256 = param12;
  this.display_vertex_source = param13;
  this.display_fragment_source = param14;
  this.display_vertex_sha256 = param15;
  this.display_fragment_sha256 = param16;
}
function _M0TP39hoskinson9jenevelle12v5__parallax8Rational(param0, param1) {
  this.num = param0;
  this.den = param1;
}
function _M0DTPB6ResultGiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok.prototype.$tag = 1;
function _M0DTPB6ResultGOiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGOiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGOiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGOiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok.prototype.$tag = 1;
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok.prototype.$tag = 1;
function _M0TP39hoskinson9jenevelle12v5__parallax14ChunkPoolState(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9, param10, param11, param12, param13, param14, param15, param16, param17, param18) {
  this.layer_id = param0;
  this.max_capacity = param1;
  this.active_slots = param2;
  this.active_sprites = param3;
  this.next_slot_id = param4;
  this.next_sprite_id = param5;
  this.initial_filled = param6;
  this.initial_indices = param7;
  this.initial_slot_ids = param8;
  this.outbound_live_slot_ids = param9;
  this.post_fill_slot_spawns = param10;
  this.post_fill_slot_frees = param11;
  this.post_fill_sprite_spawns = param12;
  this.post_fill_sprite_frees = param13;
  this.total_slot_allocations = param14;
  this.total_sprite_allocations = param15;
  this.double_free_violations = param16;
  this.rolled_back_stagings = param17;
  this.staging_fault_after = param18;
}
function _M0TPB9ArrayViewGUiiEE(param0, param1, param2) {
  this.buf = param0;
  this.start = param1;
  this.end = param2;
}
function _M0TPB5ArrayGiE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TPB9ArrayViewGUibEE(param0, param1, param2) {
  this.buf = param0;
  this.start = param1;
  this.end = param2;
}
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok.prototype.$tag = 1;
function _M0TPB9ArrayViewGUsbEE(param0, param1, param2) {
  this.buf = param0;
  this.start = param1;
  this.end = param2;
}
function _M0TPB9ArrayViewGUsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateEE(param0, param1, param2) {
  this.buf = param0;
  this.start = param1;
  this.end = param2;
}
function _M0TPB5ArrayGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TP39hoskinson9jenevelle12v5__parallax15ParallaxPlanner(param0, param1, param2, param3, param4, param5, param6) {
  this.profile = param0;
  this.layers = param1;
  this.chunk_pools = param2;
  this.last_scene_ticket = param3;
  this.last_renderer_generation = param4;
  this.last_viewport_snapshot_id = param5;
  this.active_plan = param6;
}
function _M0DTPB6ResultGURP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax8RationalERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGURP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax8RationalERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGURP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax8RationalERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGURP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax8RationalERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok.prototype.$tag = 1;
function _M0DTPB6ResultGUiiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGUiiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGUiiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGUiiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok.prototype.$tag = 1;
function _M0DTP39hoskinson9jenevelle12v5__parallax17SparseSlotContent5Empty() {}
_M0DTP39hoskinson9jenevelle12v5__parallax17SparseSlotContent5Empty.prototype.$tag = 0;
var _M0DTP39hoskinson9jenevelle12v5__parallax17SparseSlotContent5Empty__ = new _M0DTP39hoskinson9jenevelle12v5__parallax17SparseSlotContent5Empty();
function _M0DTP39hoskinson9jenevelle12v5__parallax17SparseSlotContent5Piece(param0) {
  this._0 = param0;
}
_M0DTP39hoskinson9jenevelle12v5__parallax17SparseSlotContent5Piece.prototype.$tag = 1;
function _M0DTPB6ResultGURPC16bigint6BigIntRP39hoskinson9jenevelle12v5__parallax8RationalERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGURPC16bigint6BigIntRP39hoskinson9jenevelle12v5__parallax8RationalERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGURPC16bigint6BigIntRP39hoskinson9jenevelle12v5__parallax8RationalERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGURPC16bigint6BigIntRP39hoskinson9jenevelle12v5__parallax8RationalERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok.prototype.$tag = 1;
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax19ChunkReconcileDeltaRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax19ChunkReconcileDeltaRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax19ChunkReconcileDeltaRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax19ChunkReconcileDeltaRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok.prototype.$tag = 1;
function _M0TPB5ArrayGUiiEE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TP39hoskinson9jenevelle12v5__parallax19ChunkReconcileDelta(param0, param1, param2, param3, param4, param5, param6, param7, param8) {
  this.first = param0;
  this.last = param1;
  this.live_slot_count = param2;
  this.live_sprite_count = param3;
  this.retained_slots = param4;
  this.spawned_slots = param5;
  this.freed_slots = param6;
  this.spawned_sprites = param7;
  this.freed_sprites = param8;
}
function _M0DTPB6ResultGURPC16bigint6BigIntiiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGURPC16bigint6BigIntiiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGURPC16bigint6BigIntiiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGURPC16bigint6BigIntiiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok.prototype.$tag = 1;
function _M0TPB5ArrayGRP39hoskinson9jenevelle12v5__parallax22ParallaxLayerPlacementE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TPB5ArrayGUsiiRP39hoskinson9jenevelle12v5__parallax12ParallaxModeEE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TP39hoskinson9jenevelle12v5__parallax22ParallaxLayerPlacement(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9, param10, param11, param12, param13, param14, param15, param16, param17, param18, param19, param20, param21, param22, param23, param24, param25, param26) {
  this.layer_id = param0;
  this.plane = param1;
  this.z_order = param2;
  this.authored_ordinal = param3;
  this.grow_exact = param4;
  this.layer_scale_exact = param5;
  this.pivot_x = param6;
  this.pivot_y = param7;
  this.visible_left_x = param8;
  this.visible_right_x = param9;
  this.visible_top_y = param10;
  this.visible_bottom_y = param11;
  this.layer_origin_x = param12;
  this.layer_origin_y = param13;
  this.screen_offset_x = param14;
  this.screen_offset_y = param15;
  this.backing_offset_x = param16;
  this.backing_offset_y = param17;
  this.phase_x_q = param18;
  this.phase_x_r = param19;
  this.phase_y_q = param20;
  this.phase_y_r = param21;
  this.chunk_first = param22;
  this.chunk_last = param23;
  this.window_capacity_bound = param24;
  this.repeat_span_count_x = param25;
  this.skip_draw = param26;
}
function _M0TPB5ArrayGRP39hoskinson9jenevelle12v5__parallax18ParallaxDrawRecordE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TP39hoskinson9jenevelle12v5__parallax18ParallaxDrawRecord(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9, param10, param11, param12, param13, param14, param15, param16, param17, param18, param19, param20, param21, param22, param23, param24, param25, param26, param27, param28) {
  this.layer_id = param0;
  this.asset_id = param1;
  this.asset_sha256 = param2;
  this.plane = param3;
  this.z_order = param4;
  this.authored_ordinal = param5;
  this.art_scale = param6;
  this.viewport_local_x = param7;
  this.viewport_local_y = param8;
  this.draw_width = param9;
  this.draw_height = param10;
  this.uv_offset_x = param11;
  this.uv_offset_y = param12;
  this.uv_scale_x = param13;
  this.uv_scale_y = param14;
  this.repeat_x = param15;
  this.repeat_y = param16;
  this.haze_mode = param17;
  this.haze_amount = param18;
  this.haze_mist = param19;
  this.haze_strength = param20;
  this.art_top = param21;
  this.art_bottom = param22;
  this.art_height = param23;
  this.atlas_offset_y = param24;
  this.atlas_tex_height = param25;
  this.chunk_idx = param26;
  this.sparse_variant = param27;
  this.layer_ubo_bytes = param28;
}
function _M0TP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlan(param0, param1, param2, param3, param4, param5) {
  this.schema_version = param0;
  this.snapshot = param1;
  this.sky_lut_sha256 = param2;
  this.placements = param3;
  this.draws = param4;
  this.plan_digest_sha256 = param5;
}
function _M0TP39hoskinson9jenevelle10v5__render25VerifiedReceiptAttachment(param0, param1, param2, param3) {
  this.request = param0;
  this.observed_requirement_id = param1;
  this.expected_receipt_path = param2;
  this.rehashed_receipt_sha256 = param3;
}
function _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__postfx10LinearRgbaE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TP39hoskinson9jenevelle12v5__parallax9SkyRowLut(param0, param1, param2, param3) {
  this.asset_id = param0;
  this.height = param1;
  this.rows = param2;
  this.lut_sha256 = param3;
}
function _M0DTPB6ResultGURP39hoskinson9jenevelle10v5__postfx10LinearRgbaiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGURP39hoskinson9jenevelle10v5__postfx10LinearRgbaiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err.prototype.$tag = 0;
function _M0DTPB6ResultGURP39hoskinson9jenevelle10v5__postfx10LinearRgbaiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPB6ResultGURP39hoskinson9jenevelle10v5__postfx10LinearRgbaiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok.prototype.$tag = 1;
function _M0TP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfig(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9, param10, param11, param12, param13, param14) {
  this.layer_id = param0;
  this.asset_id = param1;
  this.asset_sha256 = param2;
  this.plane = param3;
  this.z_order = param4;
  this.authored_ordinal = param5;
  this.scroll_x = param6;
  this.scroll_y = param7;
  this.art_scale = param8;
  this.art_width = param9;
  this.art_height = param10;
  this.vertical_offset_px = param11;
  this.mode = param12;
  this.haze = param13;
  this.bypass_haze = param14;
}
function _M0TP39hoskinson9jenevelle12v5__parallax22ParallaxCameraSnapshot(param0, param1, param2, param3, param4, param5) {
  this.frame = param0;
  this.viewport = param1;
  this.center_x = param2;
  this.center_y = param3;
  this.zoom = param4;
  this.haze_strength_override = param5;
}
function _M0TP39hoskinson9jenevelle10v5__render10FrameInput(param0, param1, param2, param3, param4, param5, param6, param7) {
  this.tree = param0;
  this.scene_revision = param1;
  this.artifact_sha256 = param2;
  this.clip = param3;
  this.rational_sample = param4;
  this.scene_ticket = param5;
  this.renderer_generation = param6;
  this.profile_sha256 = param7;
}
function _M0DTPC16option6OptionGdE4None() {}
_M0DTPC16option6OptionGdE4None.prototype.$tag = 0;
function _M0DTPC16option6OptionGdE4Some(param0) {
  this._0 = param0;
}
_M0DTPC16option6OptionGdE4Some.prototype.$tag = 1;
function _M0TP39hoskinson9jenevelle10v5__render26HardwareAdapterObservation(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9, param10) {
  this.adapter_present = param0;
  this.is_fallback_adapter = param1;
  this.vendor = param2;
  this.architecture = param3;
  this.device = param4;
  this.description = param5;
  this.native_submit_verified = param6;
  this.host_graphics_corroborated = param7;
  this.known_software_renderer = param8;
  this.webgl2_live = param9;
  this.static_checkpoint_rendered = param10;
}
function _M0TP39hoskinson9jenevelle10v5__render24ReceiptAttachmentRequest(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9, param10) {
  this.requirement_id = param0;
  this.candidate_tree = param1;
  this.receipt_tree = param2;
  this.expected_scope = param3;
  this.receipt_scope = param4;
  this.observed_verdict = param5;
  this.claimed_verdict = param6;
  this.observed_tier = param7;
  this.claimed_tier = param8;
  this.receipt_path = param9;
  this.receipt_sha256 = param10;
}
var _M0FP092moonbitlang_2fcore_2fbuiltin_2fStringBuilder_24as_24_40moonbitlang_2fcore_2fbuiltin_2eLogger = { method_0: _M0IPB13StringBuilderPB6Logger13write__string, method_1: _M0IP016_24default__implPB6Logger16write__substringGRPB13StringBuilderE, method_2: _M0IPB13StringBuilderPB6Logger11write__view, method_3: _M0IPB13StringBuilderPB6Logger11write__char, method_4: _M0IP016_24default__implPB6Logger28write__string__interpolationGRPB13StringBuilderE, method_5: _M0IP016_24default__implPB6Logger5writeGRPB13StringBuilderE };
var _M0FPB18double__max__value = $i64_reinterpret_f64(9218868437227405311n);
var _M0FPB18double__min__value = $i64_reinterpret_f64(18442240474082181119n);
var _M0FPC15float10min__value = $f32_reinterpret_i32(-8388609);
var _M0FPC15float10max__value = $f32_reinterpret_i32(2139095039);
var _M0FPC16double8infinity = $i64_reinterpret_f64(9218868437227405312n);
var _M0FPC16double13neg__infinity = $i64_reinterpret_f64(18442240474082181120n);
var _M0FP39hoskinson9jenevelle20v5__parallax__proofs28euclidean__div__mod__checkedN5tupleS1382 = { _0: false, _1: 0, _2: 0 };
var _M0FP39hoskinson9jenevelle20v5__parallax__proofs30max__window__capacity__checkedN5tupleS1437 = { _0: false, _1: 0 };
var _M0FP39hoskinson9jenevelle10v5__proofs18align__up__checkedN5tupleS1454 = { _0: false, _1: 0 };
var _M0FP39hoskinson9jenevelle10v5__proofs18align__up__checkedN5tupleS1455 = { _0: false, _1: 0 };
var _M0FP39hoskinson9jenevelle10v5__proofs23checked__record__offsetN5tupleS1471 = { _0: false, _1: 0 };
var _M0FP39hoskinson9jenevelle10v5__proofs23checked__record__offsetN5tupleS1472 = { _0: false, _1: 0 };
var _M0FP39hoskinson9jenevelle10v5__proofs23checked__record__offsetN5tupleS1473 = { _0: false, _1: 0 };
var _M0MP39hoskinson9jenevelle10v5__postfx10LinearRgba5blackN6recordS1550 = new _M0TP39hoskinson9jenevelle10v5__postfx10LinearRgba(0, 0, 0, 1);
var _M0FP39hoskinson9jenevelle3idb9sha256__k = [1116352408, 1899447441, -1245643825, -373957723, 961987163, 1508970993, -1841331548, -1424204075, -670586216, 310598401, 607225278, 1426881987, 1925078388, -2132889090, -1680079193, -1046744716, -459576895, -272742522, 264347078, 604807628, 770255983, 1249150122, 1555081692, 1996064986, -1740746414, -1473132947, -1341970488, -1084653625, -958395405, -710438585, 113926993, 338241895, 666307205, 773529912, 1294757372, 1396182291, 1695183700, 1986661051, -2117940946, -1838011259, -1564481375, -1474664885, -1035236496, -949202525, -778901479, -694614492, -200395387, 275423344, 430227734, 506948616, 659060556, 883997877, 958139571, 1322822218, 1537002063, 1747873779, 1955562222, 2024104815, -2067236844, -1933114872, -1866530822, -1538233109, -1090935817, -965641998];
var _M0FP39hoskinson9jenevelle3idb19sha256__hex__digits = new _M0TPB5ArrayGsE(["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "a", "b", "c", "d", "e", "f"], 16);
var _M0FP39hoskinson9jenevelle10v5__shader31portable__webgpu__stage__limitsN6constrS1642 = 16;
var _M0FP39hoskinson9jenevelle10v5__shader31portable__webgpu__stage__limitsN6constrS1643 = 16;
var _M0FP39hoskinson9jenevelle10v5__shader31portable__webgl2__stage__limitsN6constrS1644 = 16;
var _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS1645 = new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError21InvalidObservedLimits("null_reason must explain unavailable cross-API fields");
var _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS1646 = new _M0DTPB6ResultGUiiERP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(_M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS1645);
var _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS1647 = new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError21InvalidObservedLimits("WebGPU receipt must keep gl_max_texture_image_units null");
var _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS1648 = new _M0DTPB6ResultGUiiERP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(_M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS1647);
var _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS1649 = new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError21InvalidObservedLimits("WebGPU receipt requires both maxSampledTexturesPerShaderStage and maxSamplersPerShaderStage");
var _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS1650 = new _M0DTPB6ResultGUiiERP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(_M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS1649);
var _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN5tupleS1651 = { _0: 16, _1: 16 };
var _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS1652 = new _M0DTPB6ResultGUiiERP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE2Ok(_M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN5tupleS1651);
var _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS1653 = new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError21InvalidObservedLimits("WebGL2 receipt must keep WebGPU stage limits null");
var _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS1654 = new _M0DTPB6ResultGUiiERP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(_M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS1653);
var _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN5tupleS1655 = { _0: 16, _1: 16 };
var _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS1656 = new _M0DTPB6ResultGUiiERP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE2Ok(_M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN5tupleS1655);
var _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS1657 = new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError21InvalidObservedLimits("WebGL2 receipt requires MAX_TEXTURE_IMAGE_UNITS");
var _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS1658 = new _M0DTPB6ResultGUiiERP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(_M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS1657);
var _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS1688 = 0;
var _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS1689 = 1;
var _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS1690 = 2;
var _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS1691 = 3;
var _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS1692 = 4;
var _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS1693 = 5;
var _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS1694 = 6;
var _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS1695 = 7;
var _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS1696 = 8;
var _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS1697 = 9;
var _M0MP39hoskinson9jenevelle12v5__parallax23ParallaxViewportProfile7defaultN6recordS1734 = new _M0TP39hoskinson9jenevelle12v5__parallax23ParallaxViewportProfile(4096, 16, 0, 2, 2);
var _M0FP49hoskinson9jenevelle12v5__parallax10js__export16bridge__sha__hex = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb";
var _M0FP49hoskinson9jenevelle12v5__parallax10js__export17next__session__id = new _M0TPC13ref3RefGiE(1);
var _M0FP39hoskinson9jenevelle20v5__parallax__proofs33inclusive__chunk__window__checkedN5tupleS1419 = { _0: false, _1: 0, _2: 0 };
var _M0FP39hoskinson9jenevelle20v5__parallax__proofs33inclusive__chunk__window__checkedN5tupleS1420 = { _0: false, _1: 0, _2: 0 };
var _M0FP39hoskinson9jenevelle20v5__parallax__proofs29chunk__strip__offset__checkedN5tupleS1403 = { _0: false, _1: 0, _2: 0, _3: 0 };
var _M0FP39hoskinson9jenevelle20v5__parallax__proofs29chunk__strip__offset__checkedN5tupleS1404 = { _0: false, _1: 0, _2: 0, _3: 0 };
(() => {
  _M0FP39hoskinson9jenevelle20v5__parallax__proofs39wit__euclidean__positive__and__negative();
  _M0FP39hoskinson9jenevelle20v5__parallax__proofs29drop__euclidean__zero__period();
  _M0FP39hoskinson9jenevelle20v5__parallax__proofs33drop__euclidean__negative__period();
  _M0FP39hoskinson9jenevelle20v5__parallax__proofs38wit__strip__chunk__divisible__positive();
  _M0FP39hoskinson9jenevelle20v5__parallax__proofs31drop__strip__chunk__nondividing();
  _M0FP39hoskinson9jenevelle20v5__parallax__proofs40wit__chunk__strip__offset__negative__idx();
  _M0FP39hoskinson9jenevelle20v5__parallax__proofs39drop__chunk__strip__offset__nondividing();
  _M0FP39hoskinson9jenevelle20v5__parallax__proofs41wit__inclusive__chunk__window__spritecook();
  _M0FP39hoskinson9jenevelle20v5__parallax__proofs47drop__inclusive__chunk__window__ahead__below__2();
  _M0FP39hoskinson9jenevelle20v5__parallax__proofs46drop__inclusive__chunk__window__zero__chunk__w();
  _M0FP39hoskinson9jenevelle20v5__parallax__proofs38wit__max__window__capacity__spritecook();
  _M0FP39hoskinson9jenevelle20v5__parallax__proofs44drop__max__window__capacity__ahead__below__2();
  _M0FP39hoskinson9jenevelle20v5__parallax__proofs37wit__window__fits__capacity__positive();
  _M0FP39hoskinson9jenevelle20v5__parallax__proofs38drop__window__fits__capacity__exceeded();
  _M0FP39hoskinson9jenevelle20v5__parallax__proofs33wit__foreground__policy__positive();
  _M0FP39hoskinson9jenevelle20v5__parallax__proofs36drop__foreground__policy__bad__depth();
  _M0FP39hoskinson9jenevelle20v5__parallax__proofs47drop__foreground__policy__non__elevated__margin();
})();
(() => {
  _M0FP39hoskinson9jenevelle10v5__proofs33wit__align__up__checked__positive();
  _M0FP39hoskinson9jenevelle10v5__proofs41drop__align__up__checked__zero__alignment();
  _M0FP39hoskinson9jenevelle10v5__proofs41drop__align__up__checked__limit__exceeded();
  _M0FP39hoskinson9jenevelle10v5__proofs34drop__align__up__checked__overflow();
  _M0FP39hoskinson9jenevelle10v5__proofs38wit__checked__record__offset__positive();
  _M0FP39hoskinson9jenevelle10v5__proofs39drop__checked__record__offset__cap__511();
  _M0FP39hoskinson9jenevelle10v5__proofs48drop__checked__record__offset__product__overflow();
  _M0FP39hoskinson9jenevelle10v5__proofs42drop__checked__record__offset__bad__stride();
  _M0FP39hoskinson9jenevelle10v5__proofs36wit__owns__disjoint__slice__positive();
  _M0FP39hoskinson9jenevelle10v5__proofs36drop__owns__disjoint__slice__overlap();
  _M0FP39hoskinson9jenevelle10v5__proofs41drop__owns__disjoint__slice__stale__owner();
  _M0FP39hoskinson9jenevelle10v5__proofs40drop__owns__disjoint__slice__exceed__cap();
  _M0FP39hoskinson9jenevelle10v5__proofs33wit__fits__byte__budget__positive();
  _M0FP39hoskinson9jenevelle10v5__proofs39drop__fits__byte__budget__over__by__one();
  _M0FP39hoskinson9jenevelle10v5__proofs34drop__fits__byte__budget__negative();
  _M0FP39hoskinson9jenevelle10v5__proofs34drop__fits__byte__budget__overflow();
  _M0FP39hoskinson9jenevelle10v5__proofs32wit__graph__admissible__positive();
  _M0FP39hoskinson9jenevelle10v5__proofs43drop__graph__admissible__no__final__resolve();
  _M0FP39hoskinson9jenevelle10v5__proofs37drop__graph__admissible__rw__feedback();
  _M0FP39hoskinson9jenevelle10v5__proofs43drop__graph__admissible__stale__target__gen();
  _M0FP39hoskinson9jenevelle10v5__proofs45drop__graph__admissible__unsupported__profile();
  _M0FP39hoskinson9jenevelle10v5__proofs39wit__capture__identity__equal__positive();
  _M0FP39hoskinson9jenevelle10v5__proofs36drop__capture__identity__equal__clip();
  _M0FP39hoskinson9jenevelle10v5__proofs38drop__capture__identity__equal__sample();
  _M0FP39hoskinson9jenevelle10v5__proofs45drop__capture__identity__equal__asset__digest();
  _M0FP39hoskinson9jenevelle10v5__proofs46drop__capture__identity__equal__color__profile();
  _M0FP39hoskinson9jenevelle10v5__proofs32wit__generation__equal__positive();
  _M0FP39hoskinson9jenevelle10v5__proofs34drop__generation__equal__preceding();
  _M0FP39hoskinson9jenevelle10v5__proofs36wit__can__attach__evidence__positive();
  _M0FP39hoskinson9jenevelle10v5__proofs33drop__can__attach__evidence__tree();
  _M0FP39hoskinson9jenevelle10v5__proofs42drop__can__attach__evidence__tier__upgrade();
  _M0FP39hoskinson9jenevelle10v5__proofs34drop__can__attach__evidence__scope();
  _M0FP39hoskinson9jenevelle10v5__proofs45drop__can__attach__evidence__verdict__upgrade();
})();
(() => {
  _M0FP39hoskinson9jenevelle3src12js__rt__boot();
})();
(() => {
  _M0FP39hoskinson9jenevelle3idb13js__idb__boot();
})();
var _M0MPC16string10StringView4findN6constrS442 = 0;
var _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6constrS1773 = new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError18ShaderAbiViolation("ABI descriptor SHA-256 mismatch");
var _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6constrS1774 = new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6constrS1773);
var _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6constrS1775 = new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError18ShaderAbiViolation("parallax UBO byte layout mismatch");
var _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6constrS1776 = new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6constrS1775);
var _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6constrS1777 = new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError18ShaderAbiViolation("parallax UBO logical binding mismatch");
var _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6constrS1778 = new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6constrS1777);
var _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6constrS1779 = new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError18ShaderAbiViolation("fragment texture/sampler budget exceeded");
var _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6constrS1780 = new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6constrS1779);
var _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6recordS1781 = new _M0TPC16string10StringView("linear_to_srgb_ch", 0, 17);
var _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6constrS1782 = new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError18ShaderAbiViolation("layer fragment shader must not encode sRGB before alpha composition");
var _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6constrS1783 = new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6constrS1782);
var _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6recordS1784 = new _M0TPC16string10StringView("@group(1) @binding(0)", 0, 21);
var _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6recordS1785 = new _M0TPC16string10StringView("t_sky_lut", 0, 9);
var _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6recordS1786 = new _M0TPC16string10StringView("linear_to_srgb_ch", 0, 17);
var _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6constrS1787 = new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError18ShaderAbiViolation("WGSL parallax shader missing required ABI symbols");
var _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6constrS1788 = new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6constrS1787);
var _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6recordS1789 = new _M0TPC16string10StringView("#version 300 es", 0, 15);
var _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6recordS1790 = new _M0TPC16string10StringView("#version 300 es", 0, 15);
var _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6recordS1791 = new _M0TPC16string10StringView("u_sky_lut_tex", 0, 13);
var _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6recordS1792 = new _M0TPC16string10StringView("linear_to_srgb_ch", 0, 17);
var _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6constrS1793 = new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError18ShaderAbiViolation("GLSL ES 3.00 parallax shader missing required ABI symbols");
var _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6constrS1794 = new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6constrS1793);
var _M0FP39hoskinson9jenevelle12v5__parallax31emit__parallax__shader__programN6constrS1797 = new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError18ShaderAbiViolation("observed stage limits below portable v5 floor");
var _M0FP39hoskinson9jenevelle12v5__parallax31emit__parallax__shader__programN6constrS1798 = new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax22EmittedParallaxShadersRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_M0FP39hoskinson9jenevelle12v5__parallax31emit__parallax__shader__programN6constrS1797);
var _M0FP39hoskinson9jenevelle12v5__parallax31emit__parallax__shader__programN6constrS1799 = new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError18ShaderAbiViolation("parallax fragment units exceed stage limits");
var _M0FP39hoskinson9jenevelle12v5__parallax31emit__parallax__shader__programN6constrS1800 = new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax22EmittedParallaxShadersRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_M0FP39hoskinson9jenevelle12v5__parallax31emit__parallax__shader__programN6constrS1799);
var _M0FPB4seed = _M0FPB12random__seed();
const _bind = [];
var _M0FP49hoskinson9jenevelle12v5__parallax10js__export16active__sessions = _M0MPB3Map3MapGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(new _M0TPB9ArrayViewGUiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerEE(_bind, 0, 0), undefined);
var _M0FP39hoskinson9jenevelle12v5__parallax8bi__zero = _M0MPC16bigint6BigInt9from__int(0);
var _M0FP39hoskinson9jenevelle12v5__parallax7bi__one = _M0MPC16bigint6BigInt9from__int(1);
var _M0FP39hoskinson9jenevelle12v5__parallax7bi__ten = _M0MPC16bigint6BigInt9from__int(10);
var _M0FP39hoskinson9jenevelle12v5__parallax19rational__normalizeN6constrS1952 = new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError15InvalidRational("zero denominator");
var _M0FP39hoskinson9jenevelle12v5__parallax19rational__normalizeN6constrS1953 = new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_M0FP39hoskinson9jenevelle12v5__parallax19rational__normalizeN6constrS1952);
var _M0MP39hoskinson9jenevelle12v5__parallax8Rational21from__decimal__stringN6constrS2574 = new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError15InvalidRational("empty decimal string");
var _M0MP39hoskinson9jenevelle12v5__parallax8Rational21from__decimal__stringN6constrS2575 = new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_M0MP39hoskinson9jenevelle12v5__parallax8Rational21from__decimal__stringN6constrS2574);
var _M0FP49hoskinson9jenevelle12v5__parallax10js__export27make__bridge__scene__layersN9far__hazeS2712 = new _M0TP39hoskinson9jenevelle12v5__parallax15LayerHazeConfig(1, 0.8, 0.2, 1, 40, 140, 180, 0, 180, true);
var _M0FP49hoskinson9jenevelle12v5__parallax10js__export27make__bridge__scene__layersN9mid__hazeS2713 = new _M0TP39hoskinson9jenevelle12v5__parallax15LayerHazeConfig(1, 0.45, 0.2, 1, 60, 160, 180, 0, 180, true);
var _M0FP49hoskinson9jenevelle12v5__parallax10js__export27make__bridge__scene__layersN10near__hazeS2714 = new _M0TP39hoskinson9jenevelle12v5__parallax15LayerHazeConfig(2, 0.2, 0.15, 1, 80, 170, 180, 0, 180, true);
var _M0FP49hoskinson9jenevelle12v5__parallax10js__export27make__bridge__scene__layersN6constrS2715 = new _M0DTP39hoskinson9jenevelle12v5__parallax12ParallaxMode6Repeat(256, 180, true, false, 2);
var _M0FP49hoskinson9jenevelle12v5__parallax10js__export27make__bridge__scene__layersN6constrS2716 = new _M0DTP39hoskinson9jenevelle12v5__parallax12ParallaxMode6Repeat(256, 180, true, false, 2);
var _M0FP49hoskinson9jenevelle12v5__parallax10js__export27make__bridge__scene__layersN6constrS2717 = new _M0DTP39hoskinson9jenevelle12v5__parallax12ParallaxMode11StripChunks(384, 64, 2, false, 180);
var _M0FP49hoskinson9jenevelle12v5__parallax10js__export27make__bridge__scene__layersN6constrS2718 = new _M0DTP39hoskinson9jenevelle12v5__parallax12ParallaxMode6Repeat(256, 180, true, false, 2);
var _M0FP49hoskinson9jenevelle12v5__parallax10js__export27make__bridge__scene__layersN6constrS2719 = new _M0DTP39hoskinson9jenevelle12v5__parallax12ParallaxMode6Repeat(256, 180, true, false, 4);
var _M0FP49hoskinson9jenevelle12v5__parallax10js__export27make__bridge__scene__layersN11atlas__hazeS2720 = new _M0TP39hoskinson9jenevelle12v5__parallax15LayerHazeConfig(2, 0.8, 0.2, 1, 10, 30, 40, 40, 160, true);
var _M0FP39hoskinson9jenevelle12v5__parallax29validate__layer__haze__configN6constrS1846 = new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError14NonFiniteInput("haze.amount");
var _M0FP39hoskinson9jenevelle12v5__parallax29validate__layer__haze__configN6constrS1847 = new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_M0FP39hoskinson9jenevelle12v5__parallax29validate__layer__haze__configN6constrS1846);
var _M0FP39hoskinson9jenevelle12v5__parallax29validate__layer__haze__configN6constrS1848 = new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError14NonFiniteInput("haze.mist");
var _M0FP39hoskinson9jenevelle12v5__parallax29validate__layer__haze__configN6constrS1849 = new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_M0FP39hoskinson9jenevelle12v5__parallax29validate__layer__haze__configN6constrS1848);
var _M0FP39hoskinson9jenevelle12v5__parallax29validate__layer__haze__configN6constrS1850 = new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError14NonFiniteInput("haze.strength");
var _M0FP39hoskinson9jenevelle12v5__parallax29validate__layer__haze__configN6constrS1851 = new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_M0FP39hoskinson9jenevelle12v5__parallax29validate__layer__haze__configN6constrS1850);
var _M0MP39hoskinson9jenevelle12v5__parallax8Rational3divN6constrS1960 = new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError15InvalidRational("division by zero");
var _M0MP39hoskinson9jenevelle12v5__parallax8Rational3divN6constrS1961 = new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_M0MP39hoskinson9jenevelle12v5__parallax8Rational3divN6constrS1960);
var _M0FP39hoskinson9jenevelle12v5__parallax21compute__zoom__growthN6constrS2049 = new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError11InvalidZoom("camera zoom must be strictly positive");
var _M0FP39hoskinson9jenevelle12v5__parallax21compute__zoom__growthN6constrS2050 = new _M0DTPB6ResultGURP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax8RationalERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_M0FP39hoskinson9jenevelle12v5__parallax21compute__zoom__growthN6constrS2049);
var _M0FP39hoskinson9jenevelle12v5__parallax14bi__proof__min = _M0MPC16bigint6BigInt9from__int(-1073741823);
var _M0FP39hoskinson9jenevelle12v5__parallax12bi__i64__min = _M0MPC16bigint6BigInt11from__int64(9223372036854775809n);
var _M0FP39hoskinson9jenevelle12v5__parallax12bi__i64__max = _M0MPC16bigint6BigInt11from__int64(9223372036854775807n);
var _M0FP39hoskinson9jenevelle12v5__parallax14bi__proof__max = _M0MPC16bigint6BigInt9from__int(1073741823);
var _M0FP39hoskinson9jenevelle12v5__parallax27euclidean__div__mod__bigintN6constrS1992 = new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16InvalidDimension("", "period", 0);
var _M0FP39hoskinson9jenevelle12v5__parallax27euclidean__div__mod__bigintN6constrS1993 = new _M0DTPB6ResultGURPC16bigint6BigIntRPC16bigint6BigIntERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_M0FP39hoskinson9jenevelle12v5__parallax27euclidean__div__mod__bigintN6constrS1992);
var _M0FP39hoskinson9jenevelle12v5__parallax7bi__two = _M0MPC16bigint6BigInt9from__int(2);
var _M0FP39hoskinson9jenevelle12v5__parallax12bi__win__min = _M0MPC16bigint6BigInt9from__int(-536870911);
var _M0FP39hoskinson9jenevelle12v5__parallax12bi__win__max = _M0MPC16bigint6BigInt9from__int(536870911);
var _M0FP39hoskinson9jenevelle12v5__parallax27bigint__to__double__checkedN6constrS2188 = new _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(0);
var _M0MP39hoskinson9jenevelle12v5__parallax15ParallaxPlanner13commit__frameN6constrS2219 = new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError17InvalidFrameInput("v5_render frame validation failed");
var _M0MP39hoskinson9jenevelle12v5__parallax15ParallaxPlanner13commit__frameN6constrS2220 = new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_M0MP39hoskinson9jenevelle12v5__parallax15ParallaxPlanner13commit__frameN6constrS2219);
var _M0MP39hoskinson9jenevelle12v5__parallax15ParallaxPlanner13commit__frameN6constrS2221 = new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError14NonFiniteInput("haze_strength_override");
var _M0MP39hoskinson9jenevelle12v5__parallax15ParallaxPlanner13commit__frameN6constrS2222 = new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_M0MP39hoskinson9jenevelle12v5__parallax15ParallaxPlanner13commit__frameN6constrS2221);
var _M0MP39hoskinson9jenevelle12v5__parallax15ParallaxPlanner13commit__frameN6constrS2223 = new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError11InvalidZoom("camera zoom must be strictly positive");
var _M0MP39hoskinson9jenevelle12v5__parallax15ParallaxPlanner13commit__frameN6constrS2224 = new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_M0MP39hoskinson9jenevelle12v5__parallax15ParallaxPlanner13commit__frameN6constrS2223);
var _M0MP39hoskinson9jenevelle12v5__parallax15ParallaxPlanner13commit__frameN6constrS2225 = new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError14NonFiniteInput("backing_offset");
var _M0MP39hoskinson9jenevelle12v5__parallax15ParallaxPlanner13commit__frameN6constrS2226 = new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_M0MP39hoskinson9jenevelle12v5__parallax15ParallaxPlanner13commit__frameN6constrS2225);
var _M0FP39hoskinson9jenevelle12v5__parallax28build__sky__row__lut__linearN6constrS2625 = new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError13EmptySkyImage("sky width and height must be strictly positive");
var _M0FP39hoskinson9jenevelle12v5__parallax28build__sky__row__lut__linearN6constrS2626 = new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax9SkyRowLutRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_M0FP39hoskinson9jenevelle12v5__parallax28build__sky__row__lut__linearN6constrS2625);
var _M0FP39hoskinson9jenevelle12v5__parallax28build__sky__row__lut__linearN6constrS2627 = new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError13EmptySkyImage("sky pixel buffer length does not match width*height");
var _M0FP39hoskinson9jenevelle12v5__parallax28build__sky__row__lut__linearN6constrS2628 = new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax9SkyRowLutRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_M0FP39hoskinson9jenevelle12v5__parallax28build__sky__row__lut__linearN6constrS2627);
var _M0FP39hoskinson9jenevelle12v5__parallax28build__sky__row__lut__linearN6constrS2629 = new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError14NonFiniteInput("sky_pixel_rgb");
var _M0FP39hoskinson9jenevelle12v5__parallax28build__sky__row__lut__linearN6constrS2630 = new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax9SkyRowLutRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_M0FP39hoskinson9jenevelle12v5__parallax28build__sky__row__lut__linearN6constrS2629);
var _M0FP39hoskinson9jenevelle6canvas27compute__viewport__snapshotN6constrS1369 = new _M0DTP39hoskinson9jenevelle6canvas11CanvasError15InvalidViewport("non-positive css viewport dimensions");
var _M0FP39hoskinson9jenevelle6canvas27compute__viewport__snapshotN6constrS1370 = new _M0DTPB6ResultGRP39hoskinson9jenevelle6canvas16ViewportSnapshotRP39hoskinson9jenevelle6canvas11CanvasErrorE3Err(_M0FP39hoskinson9jenevelle6canvas27compute__viewport__snapshotN6constrS1369);
var _M0FP39hoskinson9jenevelle6canvas27compute__viewport__snapshotN6constrS1371 = new _M0DTP39hoskinson9jenevelle6canvas11CanvasError15InvalidViewport("invalid device pixel ratio");
var _M0FP39hoskinson9jenevelle6canvas27compute__viewport__snapshotN6constrS1372 = new _M0DTPB6ResultGRP39hoskinson9jenevelle6canvas16ViewportSnapshotRP39hoskinson9jenevelle6canvas11CanvasErrorE3Err(_M0FP39hoskinson9jenevelle6canvas27compute__viewport__snapshotN6constrS1371);
var _M0FP39hoskinson9jenevelle6canvas27compute__viewport__snapshotN6constrS1373 = new _M0DTP39hoskinson9jenevelle6canvas11CanvasError15InvalidViewport("backing dimensions out of bounds");
var _M0FP39hoskinson9jenevelle6canvas27compute__viewport__snapshotN6constrS1374 = new _M0DTPB6ResultGRP39hoskinson9jenevelle6canvas16ViewportSnapshotRP39hoskinson9jenevelle6canvas11CanvasErrorE3Err(_M0FP39hoskinson9jenevelle6canvas27compute__viewport__snapshotN6constrS1373);
var _M0FP49hoskinson9jenevelle12v5__parallax10js__export25parallax__session__commitN6recordS2759 = new _M0TP39hoskinson9jenevelle10v5__render14RationalSample(0, 1);
var _M0FP39hoskinson9jenevelle12v5__parallax35admit__verified__parallax__evidenceN6constrS2547 = new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError20EvidenceGateRejected("empty receipt payload refused");
var _M0FP39hoskinson9jenevelle12v5__parallax35admit__verified__parallax__evidenceN6constrS2548 = new _M0DTPB6ResultGURP39hoskinson9jenevelle10v5__render21BackendExecutionClassRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_M0FP39hoskinson9jenevelle12v5__parallax35admit__verified__parallax__evidenceN6constrS2547);
var _M0FP39hoskinson9jenevelle12v5__parallax35admit__verified__parallax__evidenceN6constrS2549 = new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError20EvidenceGateRejected("receipt tree does not match committed frame tree");
var _M0FP39hoskinson9jenevelle12v5__parallax35admit__verified__parallax__evidenceN6constrS2550 = new _M0DTPB6ResultGURP39hoskinson9jenevelle10v5__render21BackendExecutionClassRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_M0FP39hoskinson9jenevelle12v5__parallax35admit__verified__parallax__evidenceN6constrS2549);
var _M0FP39hoskinson9jenevelle12v5__parallax35admit__verified__parallax__evidenceN6constrS2551 = new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError20EvidenceGateRejected("receipt bytes do not bind active candidate tree");
var _M0FP39hoskinson9jenevelle12v5__parallax35admit__verified__parallax__evidenceN6constrS2552 = new _M0DTPB6ResultGURP39hoskinson9jenevelle10v5__render21BackendExecutionClassRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_M0FP39hoskinson9jenevelle12v5__parallax35admit__verified__parallax__evidenceN6constrS2551);
var _M0FP39hoskinson9jenevelle12v5__parallax35admit__verified__parallax__evidenceN6constrS2553 = new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError20EvidenceGateRejected("receipt bytes do not bind observed renderer generation");
var _M0FP39hoskinson9jenevelle12v5__parallax35admit__verified__parallax__evidenceN6constrS2554 = new _M0DTPB6ResultGURP39hoskinson9jenevelle10v5__render21BackendExecutionClassRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_M0FP39hoskinson9jenevelle12v5__parallax35admit__verified__parallax__evidenceN6constrS2553);
var _M0FP39hoskinson9jenevelle12v5__parallax35admit__verified__parallax__evidenceN6constrS2555 = new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError20EvidenceGateRejected("v5_render verified receipt admission rejected (digest, path, scope, or verdict mismatch)");
var _M0FP39hoskinson9jenevelle12v5__parallax35admit__verified__parallax__evidenceN6constrS2556 = new _M0DTPB6ResultGURP39hoskinson9jenevelle10v5__render21BackendExecutionClassRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_M0FP39hoskinson9jenevelle12v5__parallax35admit__verified__parallax__evidenceN6constrS2555);
var _M0FP49hoskinson9jenevelle12v5__parallax10js__export43parallax__session__admit__verified__receiptN6constrS2798 = true;
var _M0FP49hoskinson9jenevelle12v5__parallax10js__export43parallax__session__admit__verified__receiptN6constrS2799 = false;
var _M0FP39hoskinson9jenevelle12v5__parallax21compute__haze__weightN6constrS2651 = new _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(0);
function _M0FPB13consume4__acc(acc, input) {
  const _p = (acc >>> 0) + ((Math.imul(input, -1028477379) | 0) >>> 0) | 0;
  return Math.imul(_p << 17 | (_p >>> 15 | 0), 668265263) | 0;
}
function _M0MPC15array10FixedArray12unsafe__blitGRPB17UnsafeMaybeUninitGcEE(dst, dst_offset, src, src_offset, len) {
  if (dst === src && dst_offset < src_offset) {
    let _tmp = 0;
    while (true) {
      const i = _tmp;
      if (i < len) {
        const _tmp$2 = dst_offset + i | 0;
        const _tmp$3 = src_offset + i | 0;
        if (_tmp$2 >>> 0 < dst.length) {
          dst[_tmp$2] = _tmp$3 >>> 0 < src.length ? src[_tmp$3] : $oob();
        } else {
          $oob();
        }
        _tmp = i + 1 | 0;
        continue;
      } else {
        return;
      }
    }
  } else {
    let _tmp = len - 1 | 0;
    let _tmp$2 = len > 0;
    while (true) {
      const i = _tmp;
      const _more = _tmp$2;
      if (_more) {
        const _tmp$3 = dst_offset + i | 0;
        const _tmp$4 = src_offset + i | 0;
        if (_tmp$3 >>> 0 < dst.length) {
          dst[_tmp$3] = _tmp$4 >>> 0 < src.length ? src[_tmp$4] : $oob();
        } else {
          $oob();
        }
        _tmp = i - 1 | 0;
        _tmp$2 = i > 0;
        continue;
      } else {
        return;
      }
    }
  }
}
function _M0MPC15array10FixedArray12unsafe__blitGRPB17UnsafeMaybeUninitGiEE(dst, dst_offset, src, src_offset, len) {
  if (dst === src && dst_offset < src_offset) {
    let _tmp = 0;
    while (true) {
      const i = _tmp;
      if (i < len) {
        const _tmp$2 = dst_offset + i | 0;
        const _tmp$3 = src_offset + i | 0;
        if (_tmp$2 >>> 0 < dst.length) {
          dst[_tmp$2] = _tmp$3 >>> 0 < src.length ? src[_tmp$3] : $oob();
        } else {
          $oob();
        }
        _tmp = i + 1 | 0;
        continue;
      } else {
        return;
      }
    }
  } else {
    let _tmp = len - 1 | 0;
    let _tmp$2 = len > 0;
    while (true) {
      const i = _tmp;
      const _more = _tmp$2;
      if (_more) {
        const _tmp$3 = dst_offset + i | 0;
        const _tmp$4 = src_offset + i | 0;
        if (_tmp$3 >>> 0 < dst.length) {
          dst[_tmp$3] = _tmp$4 >>> 0 < src.length ? src[_tmp$4] : $oob();
        } else {
          $oob();
        }
        _tmp = i - 1 | 0;
        _tmp$2 = i > 0;
        continue;
      } else {
        return;
      }
    }
  }
}
function _M0MPC15array10FixedArray12unsafe__blitGRPB17UnsafeMaybeUninitGUsiiRP39hoskinson9jenevelle12v5__parallax12ParallaxModeEEE(dst, dst_offset, src, src_offset, len) {
  if (dst === src && dst_offset < src_offset) {
    let _tmp = 0;
    while (true) {
      const i = _tmp;
      if (i < len) {
        const _tmp$2 = dst_offset + i | 0;
        const _tmp$3 = src_offset + i | 0;
        if (_tmp$2 >>> 0 < dst.length) {
          dst[_tmp$2] = _tmp$3 >>> 0 < src.length ? src[_tmp$3] : $oob();
        } else {
          $oob();
        }
        _tmp = i + 1 | 0;
        continue;
      } else {
        return;
      }
    }
  } else {
    let _tmp = len - 1 | 0;
    let _tmp$2 = len > 0;
    while (true) {
      const i = _tmp;
      const _more = _tmp$2;
      if (_more) {
        const _tmp$3 = dst_offset + i | 0;
        const _tmp$4 = src_offset + i | 0;
        if (_tmp$3 >>> 0 < dst.length) {
          dst[_tmp$3] = _tmp$4 >>> 0 < src.length ? src[_tmp$4] : $oob();
        } else {
          $oob();
        }
        _tmp = i - 1 | 0;
        _tmp$2 = i > 0;
        continue;
      } else {
        return;
      }
    }
  }
}
function _M0MPC15array10FixedArray12unsafe__blitGRPB17UnsafeMaybeUninitGyEE(dst, dst_offset, src, src_offset, len) {
  if (dst === src && dst_offset < src_offset) {
    let _tmp = 0;
    while (true) {
      const i = _tmp;
      if (i < len) {
        const _tmp$2 = dst_offset + i | 0;
        const _tmp$3 = src_offset + i | 0;
        if (_tmp$2 >>> 0 < dst.length) {
          dst[_tmp$2] = _tmp$3 >>> 0 < src.length ? src[_tmp$3] : $oob();
        } else {
          $oob();
        }
        _tmp = i + 1 | 0;
        continue;
      } else {
        return;
      }
    }
  } else {
    let _tmp = len - 1 | 0;
    let _tmp$2 = len > 0;
    while (true) {
      const i = _tmp;
      const _more = _tmp$2;
      if (_more) {
        const _tmp$3 = dst_offset + i | 0;
        const _tmp$4 = src_offset + i | 0;
        if (_tmp$3 >>> 0 < dst.length) {
          dst[_tmp$3] = _tmp$4 >>> 0 < src.length ? src[_tmp$4] : $oob();
        } else {
          $oob();
        }
        _tmp = i - 1 | 0;
        _tmp$2 = i > 0;
        continue;
      } else {
        return;
      }
    }
  }
}
function _M0MPB18UninitializedArray12unsafe__blitGRP39hoskinson9jenevelle12v5__parallax22ParallaxLayerPlacementE(dst, dst_offset, src, src_offset, len) {
  _M0MPC15array10FixedArray12unsafe__blitGRPB17UnsafeMaybeUninitGUsiiRP39hoskinson9jenevelle12v5__parallax12ParallaxModeEEE(dst, dst_offset, src, src_offset, len);
}
function _M0MPB18UninitializedArray12unsafe__blitGyE(dst, dst_offset, src, src_offset, len) {
  _M0MPC15array10FixedArray12unsafe__blitGRPB17UnsafeMaybeUninitGyEE(dst, dst_offset, src, src_offset, len);
}
function _M0MPB18UninitializedArray12unsafe__blitGcE(dst, dst_offset, src, src_offset, len) {
  _M0MPC15array10FixedArray12unsafe__blitGRPB17UnsafeMaybeUninitGcEE(dst, dst_offset, src, src_offset, len);
}
function _M0MPB18UninitializedArray12unsafe__blitGiE(dst, dst_offset, src, src_offset, len) {
  _M0MPC15array10FixedArray12unsafe__blitGRPB17UnsafeMaybeUninitGiEE(dst, dst_offset, src, src_offset, len);
}
function _M0MPB18UninitializedArray23unsafe__make__and__blitGRP39hoskinson9jenevelle12v5__parallax22ParallaxLayerPlacementE(src, allocate_len, src_offset, dst_offset, blit_len) {
  const dst = new Array(allocate_len);
  _M0MPB18UninitializedArray12unsafe__blitGRP39hoskinson9jenevelle12v5__parallax22ParallaxLayerPlacementE(dst, dst_offset, src, src_offset, blit_len);
  return dst;
}
function _M0MPB18UninitializedArray23unsafe__make__and__blitGyE(src, allocate_len, src_offset, dst_offset, blit_len) {
  const dst = new Uint8Array(allocate_len);
  _M0MPB18UninitializedArray12unsafe__blitGyE(dst, dst_offset, src, src_offset, blit_len);
  return dst;
}
function _M0MPB18UninitializedArray23unsafe__make__and__blitGcE(src, allocate_len, src_offset, dst_offset, blit_len) {
  const dst = new Array(allocate_len);
  _M0MPB18UninitializedArray12unsafe__blitGcE(dst, dst_offset, src, src_offset, blit_len);
  return dst;
}
function _M0MPB18UninitializedArray23unsafe__make__and__blitGiE(src, allocate_len, src_offset, dst_offset, blit_len) {
  const dst = new Array(allocate_len);
  _M0MPB18UninitializedArray12unsafe__blitGiE(dst, dst_offset, src, src_offset, blit_len);
  return dst;
}
function _M0MPB13StringBuilder13write__objectGiE(self, obj) {
  _M0IP016_24default__implPB4Show6outputGiE(obj, { self: self, method_table: _M0FP092moonbitlang_2fcore_2fbuiltin_2fStringBuilder_24as_24_40moonbitlang_2fcore_2fbuiltin_2eLogger });
}
function _M0MPB18UninitializedArray23make__and__blit_2einnerGyE(src, allocate_len, len, src_offset, dst_offset) {
  let _tmp;
  if (allocate_len >= 0) {
    let _tmp$2;
    if (len >= 0) {
      let _tmp$3;
      const _p = src.length;
      if (src_offset >= 0 && src_offset <= (_p - len | 0)) {
        _tmp$3 = dst_offset >= 0 && dst_offset <= (allocate_len - len | 0);
      } else {
        _tmp$3 = false;
      }
      _tmp$2 = _tmp$3;
    } else {
      _tmp$2 = false;
    }
    _tmp = _tmp$2;
  } else {
    _tmp = false;
  }
  if (_tmp) {
    return _M0MPB18UninitializedArray23unsafe__make__and__blitGyE(src, allocate_len, src_offset, dst_offset, len);
  } else {
    const _string_builder = _M0MPB13StringBuilder21StringBuilder_2einner(8);
    const _p = "bounds check failed: allocate_len = ";
    _string_builder.val = `${_string_builder.val}${_p}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, allocate_len);
    const _p$2 = ", src_offset = ";
    _string_builder.val = `${_string_builder.val}${_p$2}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, src_offset);
    const _p$3 = ", dst_offset = ";
    _string_builder.val = `${_string_builder.val}${_p$3}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, dst_offset);
    const _p$4 = ", len = ";
    _string_builder.val = `${_string_builder.val}${_p$4}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, len);
    const _p$5 = ", src.length = ";
    _string_builder.val = `${_string_builder.val}${_p$5}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, src.length);
    return $panic(_string_builder.val);
  }
}
function _M0MPB18UninitializedArray23make__and__blit_2einnerGRP39hoskinson9jenevelle12v5__parallax22ParallaxLayerPlacementE(src, allocate_len, len, src_offset, dst_offset) {
  let _tmp;
  if (allocate_len >= 0) {
    let _tmp$2;
    if (len >= 0) {
      let _tmp$3;
      const _p = src.length;
      if (src_offset >= 0 && src_offset <= (_p - len | 0)) {
        _tmp$3 = dst_offset >= 0 && dst_offset <= (allocate_len - len | 0);
      } else {
        _tmp$3 = false;
      }
      _tmp$2 = _tmp$3;
    } else {
      _tmp$2 = false;
    }
    _tmp = _tmp$2;
  } else {
    _tmp = false;
  }
  if (_tmp) {
    return _M0MPB18UninitializedArray23unsafe__make__and__blitGRP39hoskinson9jenevelle12v5__parallax22ParallaxLayerPlacementE(src, allocate_len, src_offset, dst_offset, len);
  } else {
    const _string_builder = _M0MPB13StringBuilder21StringBuilder_2einner(8);
    const _p = "bounds check failed: allocate_len = ";
    _string_builder.val = `${_string_builder.val}${_p}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, allocate_len);
    const _p$2 = ", src_offset = ";
    _string_builder.val = `${_string_builder.val}${_p$2}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, src_offset);
    const _p$3 = ", dst_offset = ";
    _string_builder.val = `${_string_builder.val}${_p$3}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, dst_offset);
    const _p$4 = ", len = ";
    _string_builder.val = `${_string_builder.val}${_p$4}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, len);
    const _p$5 = ", src.length = ";
    _string_builder.val = `${_string_builder.val}${_p$5}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, src.length);
    return $panic(_string_builder.val);
  }
}
function _M0MPB18UninitializedArray23make__and__blit_2einnerGcE(src, allocate_len, len, src_offset, dst_offset) {
  let _tmp;
  if (allocate_len >= 0) {
    let _tmp$2;
    if (len >= 0) {
      let _tmp$3;
      const _p = src.length;
      if (src_offset >= 0 && src_offset <= (_p - len | 0)) {
        _tmp$3 = dst_offset >= 0 && dst_offset <= (allocate_len - len | 0);
      } else {
        _tmp$3 = false;
      }
      _tmp$2 = _tmp$3;
    } else {
      _tmp$2 = false;
    }
    _tmp = _tmp$2;
  } else {
    _tmp = false;
  }
  if (_tmp) {
    return _M0MPB18UninitializedArray23unsafe__make__and__blitGcE(src, allocate_len, src_offset, dst_offset, len);
  } else {
    const _string_builder = _M0MPB13StringBuilder21StringBuilder_2einner(8);
    const _p = "bounds check failed: allocate_len = ";
    _string_builder.val = `${_string_builder.val}${_p}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, allocate_len);
    const _p$2 = ", src_offset = ";
    _string_builder.val = `${_string_builder.val}${_p$2}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, src_offset);
    const _p$3 = ", dst_offset = ";
    _string_builder.val = `${_string_builder.val}${_p$3}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, dst_offset);
    const _p$4 = ", len = ";
    _string_builder.val = `${_string_builder.val}${_p$4}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, len);
    const _p$5 = ", src.length = ";
    _string_builder.val = `${_string_builder.val}${_p$5}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, src.length);
    return $panic(_string_builder.val);
  }
}
function _M0MPB18UninitializedArray23make__and__blit_2einnerGiE(src, allocate_len, len, src_offset, dst_offset) {
  let _tmp;
  if (allocate_len >= 0) {
    let _tmp$2;
    if (len >= 0) {
      let _tmp$3;
      const _p = src.length;
      if (src_offset >= 0 && src_offset <= (_p - len | 0)) {
        _tmp$3 = dst_offset >= 0 && dst_offset <= (allocate_len - len | 0);
      } else {
        _tmp$3 = false;
      }
      _tmp$2 = _tmp$3;
    } else {
      _tmp$2 = false;
    }
    _tmp = _tmp$2;
  } else {
    _tmp = false;
  }
  if (_tmp) {
    return _M0MPB18UninitializedArray23unsafe__make__and__blitGiE(src, allocate_len, src_offset, dst_offset, len);
  } else {
    const _string_builder = _M0MPB13StringBuilder21StringBuilder_2einner(8);
    const _p = "bounds check failed: allocate_len = ";
    _string_builder.val = `${_string_builder.val}${_p}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, allocate_len);
    const _p$2 = ", src_offset = ";
    _string_builder.val = `${_string_builder.val}${_p$2}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, src_offset);
    const _p$3 = ", dst_offset = ";
    _string_builder.val = `${_string_builder.val}${_p$3}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, dst_offset);
    const _p$4 = ", len = ";
    _string_builder.val = `${_string_builder.val}${_p$4}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, len);
    const _p$5 = ", src.length = ";
    _string_builder.val = `${_string_builder.val}${_p$5}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, src.length);
    return $panic(_string_builder.val);
  }
}
function _M0MPB13StringBuilder21StringBuilder_2einner(capacity) {
  return capacity >= 0 ? new _M0TPB13StringBuilder("") : $panic("capacity must be non-negative");
}
function _M0IPB13StringBuilderPB6Logger11write__char(self, ch) {
  self.val = `${self.val}${String.fromCodePoint(ch)}`;
}
function _M0IPB13StringBuilderPB6Logger13write__string(self, str) {
  self.val = `${self.val}${str}`;
}
function _M0IP016_24default__implPB2Eq10not__equalGRP39hoskinson9jenevelle10v5__render15EvidenceVerdictE(x, y) {
  return !_M0IP39hoskinson9jenevelle10v5__render15EvidenceVerdictPB2Eq5equal(x, y);
}
function _M0IP016_24default__implPB2Eq10not__equalGRP39hoskinson9jenevelle10v5__render13EvidenceScopeE(x, y) {
  return !_M0IP39hoskinson9jenevelle10v5__render13EvidenceScopePB2Eq5equal(x, y);
}
function _M0IP016_24default__implPB2Eq10not__equalGRPC16bigint6BigIntE(x, y) {
  return !_M0IPC16bigint6BigIntPB2Eq5equal(x, y);
}
function _M0IP016_24default__implPB2Eq10not__equalGRP39hoskinson9jenevelle12v5__parallax13ParallaxPlaneE(x, y) {
  return !_M0IP39hoskinson9jenevelle12v5__parallax13ParallaxPlanePB2Eq5equal(x, y);
}
function _M0IP016_24default__implPB2Eq10not__equalGRP39hoskinson9jenevelle12v5__parallax11HazeRowModeE(x, y) {
  return !_M0IP39hoskinson9jenevelle12v5__parallax11HazeRowModePB2Eq5equal(x, y);
}
function _M0IP016_24default__implPB2Eq10not__equalGRP39hoskinson9jenevelle10v5__render21BackendExecutionClassE(x, y) {
  return !_M0IP39hoskinson9jenevelle10v5__render21BackendExecutionClassPB2Eq5equal(x, y);
}
function _M0IP016_24default__implPB7Compare2ltGRPC16bigint6BigIntE(x, y) {
  return _M0IPC16bigint6BigIntPB7Compare7compare(x, y) < 0;
}
function _M0IP016_24default__implPB7Compare2gtGRPC16bigint6BigIntE(x, y) {
  return _M0IPC16bigint6BigIntPB7Compare7compare(x, y) > 0;
}
function _M0IP016_24default__implPB7Compare2leGRPC16bigint6BigIntE(x, y) {
  return _M0IPC16bigint6BigIntPB7Compare7compare(x, y) <= 0;
}
function _M0IP016_24default__implPB7Compare2geGRPC16bigint6BigIntE(x, y) {
  return _M0IPC16bigint6BigIntPB7Compare7compare(x, y) >= 0;
}
function _M0FPB14avalanche__acc(acc) {
  let acc$2 = acc;
  acc$2 = acc$2 ^ (acc$2 >>> 15 | 0);
  acc$2 = Math.imul(acc$2, -2048144777) | 0;
  acc$2 = acc$2 ^ (acc$2 >>> 13 | 0);
  acc$2 = Math.imul(acc$2, -1028477379) | 0;
  acc$2 = acc$2 ^ (acc$2 >>> 16 | 0);
  return acc$2;
}
function _M0FPB13finalize__acc(acc) {
  return _M0FPB14avalanche__acc(acc);
}
function _M0IP016_24default__implPB6Logger28write__string__interpolationGRPB13StringBuilderE(self, show) {
  show.method_table.method_0(show.self, { self: self, method_table: _M0FP092moonbitlang_2fcore_2fbuiltin_2fStringBuilder_24as_24_40moonbitlang_2fcore_2fbuiltin_2eLogger });
}
function _M0IP016_24default__implPB6Logger5writeGRPB13StringBuilderE(self, show) {
  show.method_table.method_0(show.self, { self: self, method_table: _M0FP092moonbitlang_2fcore_2fbuiltin_2fStringBuilder_24as_24_40moonbitlang_2fcore_2fbuiltin_2eLogger });
}
function _M0MPC16string6String21clamped__view_2einner(self, start, end) {
  const len = self.length;
  let lo;
  if (start <= 0) {
    lo = 0;
  } else {
    if (start >= len) {
      lo = len;
    } else {
      let _tmp;
      const _p = self.charCodeAt(start);
      if (_p >= 56320 && _p <= 57343) {
        const _p$2 = self.charCodeAt(start - 1 | 0);
        _tmp = _p$2 >= 55296 && _p$2 <= 56319;
      } else {
        _tmp = false;
      }
      if (_tmp) {
        lo = start + 1 | 0;
      } else {
        lo = start;
      }
    }
  }
  let hi;
  if (end === undefined) {
    hi = len;
  } else {
    const _Some = end;
    const _e = _Some;
    if (_e <= 0) {
      hi = 0;
    } else {
      if (_e >= len) {
        hi = len;
      } else {
        let _tmp;
        const _p = self.charCodeAt(_e);
        if (_p >= 56320 && _p <= 57343) {
          const _p$2 = self.charCodeAt(_e - 1 | 0);
          _tmp = _p$2 >= 55296 && _p$2 <= 56319;
        } else {
          _tmp = false;
        }
        if (_tmp) {
          hi = _e - 1 | 0;
        } else {
          hi = _e;
        }
      }
    }
  }
  return lo >= hi ? new _M0TPC16string10StringView(self, lo, lo) : new _M0TPC16string10StringView(self, lo, hi);
}
function _M0IP016_24default__implPB6Logger16write__substringGRPB13StringBuilderE(self, value, start, len) {
  _M0IPB13StringBuilderPB6Logger11write__view(self, _M0MPC16string6String21clamped__view_2einner(value, start, start + len | 0));
}
function _M0IP016_24default__implPB4Show6outputGiE(self, logger) {
  logger.method_table.method_0(logger.self, _M0IPC13int3IntPB4Show10to__string(self));
}
function _M0MPC13int3Int18to__string_2einner(self, radix) {
  return _M0FPB19int__to__string__js(self, radix);
}
function _M0MPC15int645Int6418to__string_2einner(self, radix) {
  return _M0FPB21int64__to__string__js(self, radix);
}
function _M0MPC16string10StringView9to__owned(self) {
  return self.str.substring(self.start, self.end);
}
function _M0IPB13StringBuilderPB6Logger11write__view(self, str) {
  self.val = `${self.val}${_M0MPC16string10StringView9to__owned(str)}`;
}
function _M0FPB19kmp__failure__table(pattern) {
  const m = pattern.end - pattern.start | 0;
  const table = $make_array_len_and_init(m, 0);
  let k = 0;
  let _tmp = 1;
  while (true) {
    const i = _tmp;
    if (i < m) {
      const c = pattern.str.charCodeAt(pattern.start + i | 0);
      while (true) {
        if (k > 0 && c !== pattern.str.charCodeAt(pattern.start + k | 0)) {
          const _tmp$2 = k - 1 | 0;
          k = _tmp$2 >>> 0 < table.length ? table[_tmp$2] : $oob();
          continue;
        } else {
          break;
        }
      }
      if (c === pattern.str.charCodeAt(pattern.start + k | 0)) {
        k = k + 1 | 0;
      }
      if (i >>> 0 < table.length) {
        table[i] = k;
      } else {
        $oob();
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return table;
}
function _M0FPB24find__pattern__kmp__from(target, pattern, start) {
  const n = target.end - target.start | 0;
  const m = pattern.end - pattern.start | 0;
  const table = _M0FPB19kmp__failure__table(pattern);
  let k = 0;
  let _tmp = start;
  while (true) {
    const i = _tmp;
    if (i < n) {
      const c = target.str.charCodeAt(target.start + i | 0);
      while (true) {
        if (k > 0 && c !== pattern.str.charCodeAt(pattern.start + k | 0)) {
          const _tmp$2 = k - 1 | 0;
          k = _tmp$2 >>> 0 < table.length ? table[_tmp$2] : $oob();
          continue;
        } else {
          break;
        }
      }
      if (c === pattern.str.charCodeAt(pattern.start + k | 0)) {
        k = k + 1 | 0;
      }
      if (k === m) {
        return (i - m | 0) + 1 | 0;
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return undefined;
}
function _M0FPB36find__two__anchor__candidate__scalar(data, start, candidate_end, first, last_offset, last) {
  let _tmp = start;
  while (true) {
    const pos = _tmp;
    if (pos < candidate_end) {
      if (data.charCodeAt(pos) === first && data.charCodeAt(pos + last_offset | 0) === last) {
        return pos;
      }
      _tmp = pos + 1 | 0;
      continue;
    } else {
      return -1;
    }
  }
}
function _M0FPB42find__two__anchor__candidate__from__string(data, start, candidate_end, first, last_offset, last) {
  return _M0FPB36find__two__anchor__candidate__scalar(data, start, candidate_end, first, last_offset, last);
}
function _M0FPB21string__ranges__equal(left, left_start, right, right_start, length) {
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < length) {
      if (left.charCodeAt(left_start + i | 0) !== right.charCodeAt(right_start + i | 0)) {
        return false;
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return true;
}
function _M0FPB22find__by__two__anchors(target, pattern) {
  const target_len = target.end - target.start | 0;
  const pattern_len = pattern.end - pattern.start | 0;
  const target_start = target.start;
  const pattern_start = pattern.start;
  const last_offset = pattern_len - 1 | 0;
  const candidate_end = ((target_start + target_len | 0) - pattern_len | 0) + 1 | 0;
  const first = pattern.str.charCodeAt(pattern.start);
  const last = pattern.str.charCodeAt(pattern.start + last_offset | 0);
  const middle_len = last_offset - 1 | 0;
  let _tmp = target_start;
  let _tmp$2 = 0;
  while (true) {
    const pos = _tmp;
    const failures = _tmp$2;
    if (pos < candidate_end) {
      const found = _M0FPB42find__two__anchor__candidate__from__string(target.str, pos, candidate_end, first, last_offset, last);
      if (found < 0) {
        return undefined;
      }
      if (_M0FPB21string__ranges__equal(target.str, found + 1 | 0, pattern.str, pattern_start + 1 | 0, middle_len)) {
        return found - target_start | 0;
      }
      const failures$2 = failures + 1 | 0;
      const scanned = found - target_start | 0;
      if (failures$2 > 64 || failures$2 > (4 + (scanned / 8 | 0) | 0)) {
        return _M0FPB24find__pattern__kmp__from(target, pattern, scanned + 1 | 0);
      }
      _tmp = found + 1 | 0;
      _tmp$2 = failures$2;
      continue;
    } else {
      return undefined;
    }
  }
}
function _M0FPB13find__pattern(target, pattern) {
  if ((pattern.end - pattern.start | 0) <= 250) {
    const target_start = target.start;
    const pattern_start = pattern.start;
    const found = _M0FPB13js__index__of(target.str, target_start, target_start + (target.end - target.start | 0) | 0, _M0FPB13js__substring(pattern.str, pattern_start, pattern_start + (pattern.end - pattern.start | 0) | 0));
    return found < 0 ? undefined : found - target_start | 0;
  } else {
    return _M0FPB22find__by__two__anchors(target, pattern);
  }
}
function _M0FPB24find__code__unit__scalar(data, start, end, code) {
  let _tmp = start;
  while (true) {
    const pos = _tmp;
    if (pos < end) {
      if (data.charCodeAt(pos) === code) {
        return pos;
      }
      _tmp = pos + 1 | 0;
      continue;
    } else {
      return -1;
    }
  }
}
function _M0FPB30find__code__unit__from__string(data, start, end, code) {
  return (end - start | 0) <= 8 ? _M0FPB24find__code__unit__scalar(data, start, end, code) : _M0FPB13js__index__of(data, start, end, _M0FPB22js__code__unit__string(code));
}
function _M0FPB28find__code__unit__from__view(target, start, end, code) {
  const target_start = target.start;
  const found = _M0FPB30find__code__unit__from__string(target.str, target_start + start | 0, target_start + end | 0, code);
  return found < 0 ? -1 : found - target_start | 0;
}
function _M0MPC16string10StringView16find__code__unit(self, code) {
  const found = _M0FPB28find__code__unit__from__view(self, 0, self.end - self.start | 0, code);
  return found < 0 ? undefined : found;
}
function _M0MPC16string10StringView4find(self, str) {
  const pattern_len = str.end - str.start | 0;
  switch (pattern_len) {
    case 0: {
      return _M0MPC16string10StringView4findN6constrS442;
    }
    case 1: {
      return _M0MPC16string10StringView16find__code__unit(self, str.str.charCodeAt(str.start));
    }
    default: {
      return pattern_len > (self.end - self.start | 0) ? undefined : _M0FPB13find__pattern(self, str);
    }
  }
}
function _M0MPC15array5Array13Array_2einnerGcE(capacity) {
  return capacity >= 0 ? (capacity === 0 ? new _M0TPB5ArrayGcE([], 0) : new _M0TPB5ArrayGcE(new Array(capacity), 0)) : $panic("capacity must be non-negative");
}
function _M0FPB23array__growth__capacity(current, len, required) {
  if (required < len) {
    $panic("Array capacity overflow");
  }
  const start = current === 0 ? 8 : current;
  let _tmp = start;
  while (true) {
    const space = _tmp;
    if (space < required) {
      const next = Math.imul(space, 2) | 0;
      if (next <= space) {
        return required;
      }
      _tmp = next;
      continue;
    } else {
      return space;
    }
  }
}
function _M0MPC15array5Array8capacityGyE(self) {
  return self.buf.length;
}
function _M0MPC15array5Array8capacityGRP39hoskinson9jenevelle12v5__parallax22ParallaxLayerPlacementE(self) {
  return self.buf.length;
}
function _M0MPC15array5Array8capacityGcE(self) {
  return self.buf.length;
}
function _M0MPC15array5Array8capacityGiE(self) {
  return self.buf.length;
}
function _M0MPC15array5Array14resize__bufferGyE(self, new_capacity) {
  const old_buf = self.buf;
  self.buf = new Uint8Array([]);
  const len = self.len;
  const copy_len = len < new_capacity ? len : new_capacity;
  const new_buf = _M0MPB18UninitializedArray23make__and__blit_2einnerGyE(old_buf, new_capacity, copy_len, 0, 0);
  self.buf = new_buf;
}
function _M0MPC15array5Array14resize__bufferGRP39hoskinson9jenevelle12v5__parallax22ParallaxLayerPlacementE(self, new_capacity) {
  const old_buf = self.buf;
  self.buf = [];
  const len = self.len;
  const copy_len = len < new_capacity ? len : new_capacity;
  const new_buf = _M0MPB18UninitializedArray23make__and__blit_2einnerGRP39hoskinson9jenevelle12v5__parallax22ParallaxLayerPlacementE(old_buf, new_capacity, copy_len, 0, 0);
  self.buf = new_buf;
}
function _M0MPC15array5Array14resize__bufferGcE(self, new_capacity) {
  const old_buf = self.buf;
  self.buf = [];
  const len = self.len;
  const copy_len = len < new_capacity ? len : new_capacity;
  const new_buf = _M0MPB18UninitializedArray23make__and__blit_2einnerGcE(old_buf, new_capacity, copy_len, 0, 0);
  self.buf = new_buf;
}
function _M0MPC15array5Array14resize__bufferGiE(self, new_capacity) {
  const old_buf = self.buf;
  self.buf = [];
  const len = self.len;
  const copy_len = len < new_capacity ? len : new_capacity;
  const new_buf = _M0MPB18UninitializedArray23make__and__blit_2einnerGiE(old_buf, new_capacity, copy_len, 0, 0);
  self.buf = new_buf;
}
function _M0MPC15array5Array7reallocGyE(self, required) {
  const old_cap = _M0MPC15array5Array8capacityGyE(self);
  const new_cap = _M0FPB23array__growth__capacity(old_cap, self.len, required);
  _M0MPC15array5Array14resize__bufferGyE(self, new_cap);
}
function _M0MPC15array5Array7reallocGRP39hoskinson9jenevelle12v5__parallax22ParallaxLayerPlacementE(self, required) {
  const old_cap = _M0MPC15array5Array8capacityGRP39hoskinson9jenevelle12v5__parallax22ParallaxLayerPlacementE(self);
  const new_cap = _M0FPB23array__growth__capacity(old_cap, self.len, required);
  _M0MPC15array5Array14resize__bufferGRP39hoskinson9jenevelle12v5__parallax22ParallaxLayerPlacementE(self, new_cap);
}
function _M0MPC15array5Array7reallocGcE(self, required) {
  const old_cap = _M0MPC15array5Array8capacityGcE(self);
  const new_cap = _M0FPB23array__growth__capacity(old_cap, self.len, required);
  _M0MPC15array5Array14resize__bufferGcE(self, new_cap);
}
function _M0MPC15array5Array7reallocGiE(self, required) {
  const old_cap = _M0MPC15array5Array8capacityGiE(self);
  const new_cap = _M0FPB23array__growth__capacity(old_cap, self.len, required);
  _M0MPC15array5Array14resize__bufferGiE(self, new_cap);
}
function _M0MPC15array5Array4pushGyE(self, value) {
  if (self.len === self.buf.length) {
    _M0MPC15array5Array7reallocGyE(self, self.len + 1 | 0);
  }
  const length = self.len;
  self.buf[length] = value;
  self.len = length + 1 | 0;
}
function _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__parallax22ParallaxLayerPlacementE(self, value) {
  if (self.len === self.buf.length) {
    _M0MPC15array5Array7reallocGRP39hoskinson9jenevelle12v5__parallax22ParallaxLayerPlacementE(self, self.len + 1 | 0);
  }
  const length = self.len;
  self.buf[length] = value;
  self.len = length + 1 | 0;
}
function _M0MPC15array5Array4pushGcE(self, value) {
  if (self.len === self.buf.length) {
    _M0MPC15array5Array7reallocGcE(self, self.len + 1 | 0);
  }
  const length = self.len;
  self.buf[length] = value;
  self.len = length + 1 | 0;
}
function _M0MPC15array5Array4pushGiE(self, value) {
  if (self.len === self.buf.length) {
    _M0MPC15array5Array7reallocGiE(self, self.len + 1 | 0);
  }
  const length = self.len;
  self.buf[length] = value;
  self.len = length + 1 | 0;
}
function _M0FPB36string__contains__code__unit__scalar(str, start, end, code) {
  let _tmp = start;
  while (true) {
    const i = _tmp;
    if (i < end) {
      if (str.charCodeAt(i) === code) {
        return true;
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return false;
}
function _M0FPB28string__contains__code__unit(str, start, end, code) {
  return _M0FPB36string__contains__code__unit__scalar(str, start, end, code);
}
function _M0MPC16string10StringView20contains__code__unit(self, code) {
  return _M0FPB28string__contains__code__unit(self.str, self.start, self.end, code);
}
function _M0MPC16string10StringView8contains(self, str) {
  const _bind$2 = str.end - str.start | 0;
  switch (_bind$2) {
    case 0: {
      return true;
    }
    case 1: {
      return _M0MPC16string10StringView20contains__code__unit(self, str.str.charCodeAt(str.start));
    }
    default: {
      const _bind$3 = _M0MPC16string10StringView4find(self, str);
      return !(_bind$3 === undefined);
    }
  }
}
function _M0MPC16string6String8contains(self, str) {
  return _M0MPC16string10StringView8contains(new _M0TPC16string10StringView(self, 0, self.length), str);
}
function _M0MPC16string6String9to__array(self) {
  const chars = _M0MPC15array5Array13Array_2einnerGcE(self.length);
  const _bind$2 = self.length;
  let _tmp = 0;
  while (true) {
    const _string_index = _tmp;
    if (_string_index < _bind$2) {
      let _decoded_next_string_index;
      let _decoded_char;
      _L: {
        const _bind$3 = self.charCodeAt(_string_index);
        if (_bind$3 >= 55296 && _bind$3 <= 56319 && (_string_index + 1 | 0) < _bind$2) {
          const _bind$4 = self.charCodeAt(_string_index + 1 | 0);
          if (_bind$4 >= 56320 && _bind$4 <= 57343) {
            const _tmp$2 = _string_index + 2 | 0;
            const _p = (((Math.imul(_bind$3 - 55296 | 0, 1024) | 0) + _bind$4 | 0) - 56320 | 0) + 65536 | 0;
            _decoded_next_string_index = _tmp$2;
            _decoded_char = _p;
            break _L;
          } else {
            const _tmp$2 = _string_index + 1 | 0;
            const _p = _bind$3;
            _decoded_next_string_index = _tmp$2;
            _decoded_char = _p;
            break _L;
          }
        } else {
          const _tmp$2 = _string_index + 1 | 0;
          const _p = _bind$3;
          _decoded_next_string_index = _tmp$2;
          _decoded_char = _p;
          break _L;
        }
      }
      _M0MPC15array5Array4pushGcE(chars, _decoded_char);
      _tmp = _decoded_next_string_index;
      continue;
    } else {
      break;
    }
  }
  return chars;
}
function _M0IPC13int3IntPB4Show10to__string(self) {
  return _M0MPC13int3Int18to__string_2einner(self, 10);
}
function _M0MPC16option6Option10unwrap__orGiE(self, default$$) {
  if (self === undefined) {
    return default$$;
  } else {
    const _Some = self;
    const _t = _Some;
    return _t;
  }
}
function _M0FPB21calc__grow__threshold(capacity) {
  return (Math.imul(capacity / 16 | 0, 13) | 0) + ((Math.imul(capacity % 16 | 0, 13) | 0) / 16 | 0) | 0;
}
function _M0MPC13int3Int20next__power__of__two(self) {
  if (self >= 0) {
    if (self <= 1) {
      return 1;
    }
    if (self > 1073741824) {
      return 1073741824;
    }
    return (2147483647 >> (Math.clz32(self - 1 | 0) - 1 | 0)) + 1 | 0;
  } else {
    return $panic();
  }
}
function _M0FPB8new__mapGiiE(capacity) {
  const capacity$2 = _M0MPC13int3Int20next__power__of__two(capacity);
  const _bind$2 = capacity$2 - 1 | 0;
  const _bind$3 = _M0FPB21calc__grow__threshold(capacity$2);
  const _bind$4 = $make_array_len_and_init(capacity$2, undefined);
  const _bind$5 = undefined;
  return new _M0TPB3MapGiiE(_bind$4, 0, capacity$2, _bind$2, _bind$3, _bind$5, -1);
}
function _M0FPB8new__mapGibE(capacity) {
  const capacity$2 = _M0MPC13int3Int20next__power__of__two(capacity);
  const _bind$2 = capacity$2 - 1 | 0;
  const _bind$3 = _M0FPB21calc__grow__threshold(capacity$2);
  const _bind$4 = $make_array_len_and_init(capacity$2, undefined);
  const _bind$5 = undefined;
  return new _M0TPB3MapGibE(_bind$4, 0, capacity$2, _bind$2, _bind$3, _bind$5, -1);
}
function _M0FPB8new__mapGsbE(capacity) {
  const capacity$2 = _M0MPC13int3Int20next__power__of__two(capacity);
  const _bind$2 = capacity$2 - 1 | 0;
  const _bind$3 = _M0FPB21calc__grow__threshold(capacity$2);
  const _bind$4 = $make_array_len_and_init(capacity$2, undefined);
  const _bind$5 = undefined;
  return new _M0TPB3MapGsbE(_bind$4, 0, capacity$2, _bind$2, _bind$3, _bind$5, -1);
}
function _M0FPB8new__mapGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(capacity) {
  const capacity$2 = _M0MPC13int3Int20next__power__of__two(capacity);
  const _bind$2 = capacity$2 - 1 | 0;
  const _bind$3 = _M0FPB21calc__grow__threshold(capacity$2);
  const _bind$4 = $make_array_len_and_init(capacity$2, undefined);
  const _bind$5 = undefined;
  return new _M0TPB3MapGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(_bind$4, 0, capacity$2, _bind$2, _bind$3, _bind$5, -1);
}
function _M0FPB8new__mapGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(capacity) {
  const capacity$2 = _M0MPC13int3Int20next__power__of__two(capacity);
  const _bind$2 = capacity$2 - 1 | 0;
  const _bind$3 = _M0FPB21calc__grow__threshold(capacity$2);
  const _bind$4 = $make_array_len_and_init(capacity$2, undefined);
  const _bind$5 = undefined;
  return new _M0TPB3MapGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(_bind$4, 0, capacity$2, _bind$2, _bind$3, _bind$5, -1);
}
function _M0FPB21capacity__for__length(length) {
  if (length <= _M0FPB21calc__grow__threshold(1073741824)) {
    let capacity = _M0MPC13int3Int20next__power__of__two(length);
    if (length > _M0FPB21calc__grow__threshold(capacity)) {
      capacity = Math.imul(capacity, 2) | 0;
    }
    return capacity;
  } else {
    return $panic("Map capacity overflow");
  }
}
function _M0MPB3Map20add__entry__to__tailGiiE(self, idx, entry) {
  const _bind$2 = self.tail;
  if (_bind$2 === -1) {
    self.head = entry;
  } else {
    const _tmp = self.entries;
    const _p = _bind$2 >>> 0 < _tmp.length ? _tmp[_bind$2] : $oob();
    let _tmp$2;
    if (_p === undefined) {
      _tmp$2 = $panic();
    } else {
      const _p$2 = _p;
      _tmp$2 = _p$2;
    }
    _tmp$2.next = entry;
  }
  self.tail = idx;
  self.entries[idx] = entry;
  self.size = self.size + 1 | 0;
}
function _M0MPB3Map20add__entry__to__tailGibE(self, idx, entry) {
  const _bind$2 = self.tail;
  if (_bind$2 === -1) {
    self.head = entry;
  } else {
    const _tmp = self.entries;
    const _p = _bind$2 >>> 0 < _tmp.length ? _tmp[_bind$2] : $oob();
    let _tmp$2;
    if (_p === undefined) {
      _tmp$2 = $panic();
    } else {
      const _p$2 = _p;
      _tmp$2 = _p$2;
    }
    _tmp$2.next = entry;
  }
  self.tail = idx;
  self.entries[idx] = entry;
  self.size = self.size + 1 | 0;
}
function _M0MPB3Map20add__entry__to__tailGsbE(self, idx, entry) {
  const _bind$2 = self.tail;
  if (_bind$2 === -1) {
    self.head = entry;
  } else {
    const _tmp = self.entries;
    const _p = _bind$2 >>> 0 < _tmp.length ? _tmp[_bind$2] : $oob();
    let _tmp$2;
    if (_p === undefined) {
      _tmp$2 = $panic();
    } else {
      const _p$2 = _p;
      _tmp$2 = _p$2;
    }
    _tmp$2.next = entry;
  }
  self.tail = idx;
  self.entries[idx] = entry;
  self.size = self.size + 1 | 0;
}
function _M0MPB3Map20add__entry__to__tailGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(self, idx, entry) {
  const _bind$2 = self.tail;
  if (_bind$2 === -1) {
    self.head = entry;
  } else {
    const _tmp = self.entries;
    const _p = _bind$2 >>> 0 < _tmp.length ? _tmp[_bind$2] : $oob();
    let _tmp$2;
    if (_p === undefined) {
      _tmp$2 = $panic();
    } else {
      const _p$2 = _p;
      _tmp$2 = _p$2;
    }
    _tmp$2.next = entry;
  }
  self.tail = idx;
  self.entries[idx] = entry;
  self.size = self.size + 1 | 0;
}
function _M0MPB3Map20add__entry__to__tailGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(self, idx, entry) {
  const _bind$2 = self.tail;
  if (_bind$2 === -1) {
    self.head = entry;
  } else {
    const _tmp = self.entries;
    const _p = _bind$2 >>> 0 < _tmp.length ? _tmp[_bind$2] : $oob();
    let _tmp$2;
    if (_p === undefined) {
      _tmp$2 = $panic();
    } else {
      const _p$2 = _p;
      _tmp$2 = _p$2;
    }
    _tmp$2.next = entry;
  }
  self.tail = idx;
  self.entries[idx] = entry;
  self.size = self.size + 1 | 0;
}
function _M0MPB3Map10set__entryGiiE(self, entry, new_idx) {
  const _bind$2 = entry.next;
  if (_bind$2 === undefined) {
    self.tail = new_idx;
  } else {
    const _Some = _bind$2;
    const _next = _Some;
    _next.prev = new_idx;
  }
  self.entries[new_idx] = entry;
}
function _M0MPB3Map10set__entryGibE(self, entry, new_idx) {
  const _bind$2 = entry.next;
  if (_bind$2 === undefined) {
    self.tail = new_idx;
  } else {
    const _Some = _bind$2;
    const _next = _Some;
    _next.prev = new_idx;
  }
  self.entries[new_idx] = entry;
}
function _M0MPB3Map10set__entryGsbE(self, entry, new_idx) {
  const _bind$2 = entry.next;
  if (_bind$2 === undefined) {
    self.tail = new_idx;
  } else {
    const _Some = _bind$2;
    const _next = _Some;
    _next.prev = new_idx;
  }
  self.entries[new_idx] = entry;
}
function _M0MPB3Map10set__entryGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(self, entry, new_idx) {
  const _bind$2 = entry.next;
  if (_bind$2 === undefined) {
    self.tail = new_idx;
  } else {
    const _Some = _bind$2;
    const _next = _Some;
    _next.prev = new_idx;
  }
  self.entries[new_idx] = entry;
}
function _M0MPB3Map10set__entryGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(self, entry, new_idx) {
  const _bind$2 = entry.next;
  if (_bind$2 === undefined) {
    self.tail = new_idx;
  } else {
    const _Some = _bind$2;
    const _next = _Some;
    _next.prev = new_idx;
  }
  self.entries[new_idx] = entry;
}
function _M0MPB3Map10push__awayGiiE(self, idx, entry) {
  let _tmp = entry.psl + 1 | 0;
  let _tmp$2 = idx + 1 & self.capacity_mask;
  let _tmp$3 = entry;
  while (true) {
    const psl = _tmp;
    const idx$2 = _tmp$2;
    const entry$2 = _tmp$3;
    const _bind$2 = self.entries[idx$2];
    if (_bind$2 === undefined) {
      entry$2.psl = psl;
      _M0MPB3Map10set__entryGiiE(self, entry$2, idx$2);
      return;
    } else {
      const _Some = _bind$2;
      const _curr_entry = _Some;
      if (psl > _curr_entry.psl) {
        entry$2.psl = psl;
        _M0MPB3Map10set__entryGiiE(self, entry$2, idx$2);
        _tmp = _curr_entry.psl + 1 | 0;
        _tmp$2 = idx$2 + 1 & self.capacity_mask;
        _tmp$3 = _curr_entry;
        continue;
      } else {
        _tmp = psl + 1 | 0;
        _tmp$2 = idx$2 + 1 & self.capacity_mask;
        continue;
      }
    }
  }
}
function _M0MPB3Map10push__awayGibE(self, idx, entry) {
  let _tmp = entry.psl + 1 | 0;
  let _tmp$2 = idx + 1 & self.capacity_mask;
  let _tmp$3 = entry;
  while (true) {
    const psl = _tmp;
    const idx$2 = _tmp$2;
    const entry$2 = _tmp$3;
    const _bind$2 = self.entries[idx$2];
    if (_bind$2 === undefined) {
      entry$2.psl = psl;
      _M0MPB3Map10set__entryGibE(self, entry$2, idx$2);
      return;
    } else {
      const _Some = _bind$2;
      const _curr_entry = _Some;
      if (psl > _curr_entry.psl) {
        entry$2.psl = psl;
        _M0MPB3Map10set__entryGibE(self, entry$2, idx$2);
        _tmp = _curr_entry.psl + 1 | 0;
        _tmp$2 = idx$2 + 1 & self.capacity_mask;
        _tmp$3 = _curr_entry;
        continue;
      } else {
        _tmp = psl + 1 | 0;
        _tmp$2 = idx$2 + 1 & self.capacity_mask;
        continue;
      }
    }
  }
}
function _M0MPB3Map10push__awayGsbE(self, idx, entry) {
  let _tmp = entry.psl + 1 | 0;
  let _tmp$2 = idx + 1 & self.capacity_mask;
  let _tmp$3 = entry;
  while (true) {
    const psl = _tmp;
    const idx$2 = _tmp$2;
    const entry$2 = _tmp$3;
    const _bind$2 = self.entries[idx$2];
    if (_bind$2 === undefined) {
      entry$2.psl = psl;
      _M0MPB3Map10set__entryGsbE(self, entry$2, idx$2);
      return;
    } else {
      const _Some = _bind$2;
      const _curr_entry = _Some;
      if (psl > _curr_entry.psl) {
        entry$2.psl = psl;
        _M0MPB3Map10set__entryGsbE(self, entry$2, idx$2);
        _tmp = _curr_entry.psl + 1 | 0;
        _tmp$2 = idx$2 + 1 & self.capacity_mask;
        _tmp$3 = _curr_entry;
        continue;
      } else {
        _tmp = psl + 1 | 0;
        _tmp$2 = idx$2 + 1 & self.capacity_mask;
        continue;
      }
    }
  }
}
function _M0MPB3Map10push__awayGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(self, idx, entry) {
  let _tmp = entry.psl + 1 | 0;
  let _tmp$2 = idx + 1 & self.capacity_mask;
  let _tmp$3 = entry;
  while (true) {
    const psl = _tmp;
    const idx$2 = _tmp$2;
    const entry$2 = _tmp$3;
    const _bind$2 = self.entries[idx$2];
    if (_bind$2 === undefined) {
      entry$2.psl = psl;
      _M0MPB3Map10set__entryGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(self, entry$2, idx$2);
      return;
    } else {
      const _Some = _bind$2;
      const _curr_entry = _Some;
      if (psl > _curr_entry.psl) {
        entry$2.psl = psl;
        _M0MPB3Map10set__entryGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(self, entry$2, idx$2);
        _tmp = _curr_entry.psl + 1 | 0;
        _tmp$2 = idx$2 + 1 & self.capacity_mask;
        _tmp$3 = _curr_entry;
        continue;
      } else {
        _tmp = psl + 1 | 0;
        _tmp$2 = idx$2 + 1 & self.capacity_mask;
        continue;
      }
    }
  }
}
function _M0MPB3Map10push__awayGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(self, idx, entry) {
  let _tmp = entry.psl + 1 | 0;
  let _tmp$2 = idx + 1 & self.capacity_mask;
  let _tmp$3 = entry;
  while (true) {
    const psl = _tmp;
    const idx$2 = _tmp$2;
    const entry$2 = _tmp$3;
    const _bind$2 = self.entries[idx$2];
    if (_bind$2 === undefined) {
      entry$2.psl = psl;
      _M0MPB3Map10set__entryGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(self, entry$2, idx$2);
      return;
    } else {
      const _Some = _bind$2;
      const _curr_entry = _Some;
      if (psl > _curr_entry.psl) {
        entry$2.psl = psl;
        _M0MPB3Map10set__entryGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(self, entry$2, idx$2);
        _tmp = _curr_entry.psl + 1 | 0;
        _tmp$2 = idx$2 + 1 & self.capacity_mask;
        _tmp$3 = _curr_entry;
        continue;
      } else {
        _tmp = psl + 1 | 0;
        _tmp$2 = idx$2 + 1 & self.capacity_mask;
        continue;
      }
    }
  }
}
function _M0MPB3Map20rehash__place__entryGiiE(self, outer) {
  const hash = outer.hash;
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const psl = _tmp;
    const idx = _tmp$2;
    const _bind$2 = self.entries[idx];
    if (_bind$2 === undefined) {
      outer.psl = psl;
      outer.prev = self.tail;
      _M0MPB3Map20add__entry__to__tailGiiE(self, idx, outer);
      return undefined;
    } else {
      const _Some = _bind$2;
      const _curr = _Some;
      if (psl > _curr.psl) {
        _M0MPB3Map10push__awayGiiE(self, idx, _curr);
        outer.psl = psl;
        outer.prev = self.tail;
        _M0MPB3Map20add__entry__to__tailGiiE(self, idx, outer);
        return undefined;
      } else {
        _tmp = psl + 1 | 0;
        _tmp$2 = idx + 1 & self.capacity_mask;
        continue;
      }
    }
  }
}
function _M0MPB3Map20rehash__place__entryGibE(self, outer) {
  const hash = outer.hash;
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const psl = _tmp;
    const idx = _tmp$2;
    const _bind$2 = self.entries[idx];
    if (_bind$2 === undefined) {
      outer.psl = psl;
      outer.prev = self.tail;
      _M0MPB3Map20add__entry__to__tailGibE(self, idx, outer);
      return undefined;
    } else {
      const _Some = _bind$2;
      const _curr = _Some;
      if (psl > _curr.psl) {
        _M0MPB3Map10push__awayGibE(self, idx, _curr);
        outer.psl = psl;
        outer.prev = self.tail;
        _M0MPB3Map20add__entry__to__tailGibE(self, idx, outer);
        return undefined;
      } else {
        _tmp = psl + 1 | 0;
        _tmp$2 = idx + 1 & self.capacity_mask;
        continue;
      }
    }
  }
}
function _M0MPB3Map20rehash__place__entryGsbE(self, outer) {
  const hash = outer.hash;
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const psl = _tmp;
    const idx = _tmp$2;
    const _bind$2 = self.entries[idx];
    if (_bind$2 === undefined) {
      outer.psl = psl;
      outer.prev = self.tail;
      _M0MPB3Map20add__entry__to__tailGsbE(self, idx, outer);
      return undefined;
    } else {
      const _Some = _bind$2;
      const _curr = _Some;
      if (psl > _curr.psl) {
        _M0MPB3Map10push__awayGsbE(self, idx, _curr);
        outer.psl = psl;
        outer.prev = self.tail;
        _M0MPB3Map20add__entry__to__tailGsbE(self, idx, outer);
        return undefined;
      } else {
        _tmp = psl + 1 | 0;
        _tmp$2 = idx + 1 & self.capacity_mask;
        continue;
      }
    }
  }
}
function _M0MPB3Map20rehash__place__entryGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(self, outer) {
  const hash = outer.hash;
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const psl = _tmp;
    const idx = _tmp$2;
    const _bind$2 = self.entries[idx];
    if (_bind$2 === undefined) {
      outer.psl = psl;
      outer.prev = self.tail;
      _M0MPB3Map20add__entry__to__tailGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(self, idx, outer);
      return undefined;
    } else {
      const _Some = _bind$2;
      const _curr = _Some;
      if (psl > _curr.psl) {
        _M0MPB3Map10push__awayGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(self, idx, _curr);
        outer.psl = psl;
        outer.prev = self.tail;
        _M0MPB3Map20add__entry__to__tailGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(self, idx, outer);
        return undefined;
      } else {
        _tmp = psl + 1 | 0;
        _tmp$2 = idx + 1 & self.capacity_mask;
        continue;
      }
    }
  }
}
function _M0MPB3Map20rehash__place__entryGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(self, outer) {
  const hash = outer.hash;
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const psl = _tmp;
    const idx = _tmp$2;
    const _bind$2 = self.entries[idx];
    if (_bind$2 === undefined) {
      outer.psl = psl;
      outer.prev = self.tail;
      _M0MPB3Map20add__entry__to__tailGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(self, idx, outer);
      return undefined;
    } else {
      const _Some = _bind$2;
      const _curr = _Some;
      if (psl > _curr.psl) {
        _M0MPB3Map10push__awayGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(self, idx, _curr);
        outer.psl = psl;
        outer.prev = self.tail;
        _M0MPB3Map20add__entry__to__tailGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(self, idx, outer);
        return undefined;
      } else {
        _tmp = psl + 1 | 0;
        _tmp$2 = idx + 1 & self.capacity_mask;
        continue;
      }
    }
  }
}
function _M0MPB3Map4growGiiE(self) {
  const old_head = self.head;
  const new_capacity = self.capacity << 1;
  self.entries = $make_array_len_and_init(new_capacity, undefined);
  self.capacity = new_capacity;
  self.capacity_mask = new_capacity - 1 | 0;
  self.grow_at = _M0FPB21calc__grow__threshold(self.capacity);
  self.size = 0;
  self.head = undefined;
  self.tail = -1;
  let _tmp = old_head;
  while (true) {
    const x = _tmp;
    if (x === undefined) {
      return;
    } else {
      const _Some = x;
      const _e = _Some;
      const next_in_chain = _e.next;
      _e.next = undefined;
      _M0MPB3Map20rehash__place__entryGiiE(self, _e);
      _tmp = next_in_chain;
      continue;
    }
  }
}
function _M0MPB3Map4growGibE(self) {
  const old_head = self.head;
  const new_capacity = self.capacity << 1;
  self.entries = $make_array_len_and_init(new_capacity, undefined);
  self.capacity = new_capacity;
  self.capacity_mask = new_capacity - 1 | 0;
  self.grow_at = _M0FPB21calc__grow__threshold(self.capacity);
  self.size = 0;
  self.head = undefined;
  self.tail = -1;
  let _tmp = old_head;
  while (true) {
    const x = _tmp;
    if (x === undefined) {
      return;
    } else {
      const _Some = x;
      const _e = _Some;
      const next_in_chain = _e.next;
      _e.next = undefined;
      _M0MPB3Map20rehash__place__entryGibE(self, _e);
      _tmp = next_in_chain;
      continue;
    }
  }
}
function _M0MPB3Map4growGsbE(self) {
  const old_head = self.head;
  const new_capacity = self.capacity << 1;
  self.entries = $make_array_len_and_init(new_capacity, undefined);
  self.capacity = new_capacity;
  self.capacity_mask = new_capacity - 1 | 0;
  self.grow_at = _M0FPB21calc__grow__threshold(self.capacity);
  self.size = 0;
  self.head = undefined;
  self.tail = -1;
  let _tmp = old_head;
  while (true) {
    const x = _tmp;
    if (x === undefined) {
      return;
    } else {
      const _Some = x;
      const _e = _Some;
      const next_in_chain = _e.next;
      _e.next = undefined;
      _M0MPB3Map20rehash__place__entryGsbE(self, _e);
      _tmp = next_in_chain;
      continue;
    }
  }
}
function _M0MPB3Map4growGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(self) {
  const old_head = self.head;
  const new_capacity = self.capacity << 1;
  self.entries = $make_array_len_and_init(new_capacity, undefined);
  self.capacity = new_capacity;
  self.capacity_mask = new_capacity - 1 | 0;
  self.grow_at = _M0FPB21calc__grow__threshold(self.capacity);
  self.size = 0;
  self.head = undefined;
  self.tail = -1;
  let _tmp = old_head;
  while (true) {
    const x = _tmp;
    if (x === undefined) {
      return;
    } else {
      const _Some = x;
      const _e = _Some;
      const next_in_chain = _e.next;
      _e.next = undefined;
      _M0MPB3Map20rehash__place__entryGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(self, _e);
      _tmp = next_in_chain;
      continue;
    }
  }
}
function _M0MPB3Map4growGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(self) {
  const old_head = self.head;
  const new_capacity = self.capacity << 1;
  self.entries = $make_array_len_and_init(new_capacity, undefined);
  self.capacity = new_capacity;
  self.capacity_mask = new_capacity - 1 | 0;
  self.grow_at = _M0FPB21calc__grow__threshold(self.capacity);
  self.size = 0;
  self.head = undefined;
  self.tail = -1;
  let _tmp = old_head;
  while (true) {
    const x = _tmp;
    if (x === undefined) {
      return;
    } else {
      const _Some = x;
      const _e = _Some;
      const next_in_chain = _e.next;
      _e.next = undefined;
      _M0MPB3Map20rehash__place__entryGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(self, _e);
      _tmp = next_in_chain;
      continue;
    }
  }
}
function _M0MPB3Map15set__with__hashGiiE(self, key, value, hash) {
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const psl = _tmp;
    const idx = _tmp$2;
    const _bind$2 = self.entries[idx];
    if (_bind$2 === undefined) {
      if (self.size >= self.grow_at) {
        _M0MPB3Map4growGiiE(self);
        _tmp = 0;
        _tmp$2 = hash & self.capacity_mask;
        continue;
      }
      const _bind$3 = self.tail;
      const _bind$4 = undefined;
      const entry = new _M0TPB5EntryGiiE(_bind$3, _bind$4, psl, hash, key, value);
      _M0MPB3Map20add__entry__to__tailGiiE(self, idx, entry);
      return undefined;
    } else {
      const _Some = _bind$2;
      const _curr_entry = _Some;
      if (_curr_entry.hash === hash && _curr_entry.key === key) {
        _curr_entry.value = value;
        return undefined;
      }
      if (psl > _curr_entry.psl) {
        if (self.size >= self.grow_at) {
          _M0MPB3Map4growGiiE(self);
          _tmp = 0;
          _tmp$2 = hash & self.capacity_mask;
          continue;
        }
        _M0MPB3Map10push__awayGiiE(self, idx, _curr_entry);
        const _bind$3 = self.tail;
        const _bind$4 = undefined;
        const entry = new _M0TPB5EntryGiiE(_bind$3, _bind$4, psl, hash, key, value);
        _M0MPB3Map20add__entry__to__tailGiiE(self, idx, entry);
        return undefined;
      }
      _tmp = psl + 1 | 0;
      _tmp$2 = idx + 1 & self.capacity_mask;
      continue;
    }
  }
}
function _M0MPB3Map15set__with__hashGibE(self, key, value, hash) {
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const psl = _tmp;
    const idx = _tmp$2;
    const _bind$2 = self.entries[idx];
    if (_bind$2 === undefined) {
      if (self.size >= self.grow_at) {
        _M0MPB3Map4growGibE(self);
        _tmp = 0;
        _tmp$2 = hash & self.capacity_mask;
        continue;
      }
      const _bind$3 = self.tail;
      const _bind$4 = undefined;
      const entry = new _M0TPB5EntryGibE(_bind$3, _bind$4, psl, hash, key, value);
      _M0MPB3Map20add__entry__to__tailGibE(self, idx, entry);
      return undefined;
    } else {
      const _Some = _bind$2;
      const _curr_entry = _Some;
      if (_curr_entry.hash === hash && _curr_entry.key === key) {
        _curr_entry.value = value;
        return undefined;
      }
      if (psl > _curr_entry.psl) {
        if (self.size >= self.grow_at) {
          _M0MPB3Map4growGibE(self);
          _tmp = 0;
          _tmp$2 = hash & self.capacity_mask;
          continue;
        }
        _M0MPB3Map10push__awayGibE(self, idx, _curr_entry);
        const _bind$3 = self.tail;
        const _bind$4 = undefined;
        const entry = new _M0TPB5EntryGibE(_bind$3, _bind$4, psl, hash, key, value);
        _M0MPB3Map20add__entry__to__tailGibE(self, idx, entry);
        return undefined;
      }
      _tmp = psl + 1 | 0;
      _tmp$2 = idx + 1 & self.capacity_mask;
      continue;
    }
  }
}
function _M0MPB3Map15set__with__hashGsbE(self, key, value, hash) {
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const psl = _tmp;
    const idx = _tmp$2;
    const _bind$2 = self.entries[idx];
    if (_bind$2 === undefined) {
      if (self.size >= self.grow_at) {
        _M0MPB3Map4growGsbE(self);
        _tmp = 0;
        _tmp$2 = hash & self.capacity_mask;
        continue;
      }
      const _bind$3 = self.tail;
      const _bind$4 = undefined;
      const entry = new _M0TPB5EntryGsbE(_bind$3, _bind$4, psl, hash, key, value);
      _M0MPB3Map20add__entry__to__tailGsbE(self, idx, entry);
      return undefined;
    } else {
      const _Some = _bind$2;
      const _curr_entry = _Some;
      if (_curr_entry.hash === hash && _curr_entry.key === key) {
        _curr_entry.value = value;
        return undefined;
      }
      if (psl > _curr_entry.psl) {
        if (self.size >= self.grow_at) {
          _M0MPB3Map4growGsbE(self);
          _tmp = 0;
          _tmp$2 = hash & self.capacity_mask;
          continue;
        }
        _M0MPB3Map10push__awayGsbE(self, idx, _curr_entry);
        const _bind$3 = self.tail;
        const _bind$4 = undefined;
        const entry = new _M0TPB5EntryGsbE(_bind$3, _bind$4, psl, hash, key, value);
        _M0MPB3Map20add__entry__to__tailGsbE(self, idx, entry);
        return undefined;
      }
      _tmp = psl + 1 | 0;
      _tmp$2 = idx + 1 & self.capacity_mask;
      continue;
    }
  }
}
function _M0MPB3Map15set__with__hashGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(self, key, value, hash) {
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const psl = _tmp;
    const idx = _tmp$2;
    const _bind$2 = self.entries[idx];
    if (_bind$2 === undefined) {
      if (self.size >= self.grow_at) {
        _M0MPB3Map4growGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(self);
        _tmp = 0;
        _tmp$2 = hash & self.capacity_mask;
        continue;
      }
      const _bind$3 = self.tail;
      const _bind$4 = undefined;
      const entry = new _M0TPB5EntryGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(_bind$3, _bind$4, psl, hash, key, value);
      _M0MPB3Map20add__entry__to__tailGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(self, idx, entry);
      return undefined;
    } else {
      const _Some = _bind$2;
      const _curr_entry = _Some;
      if (_curr_entry.hash === hash && _curr_entry.key === key) {
        _curr_entry.value = value;
        return undefined;
      }
      if (psl > _curr_entry.psl) {
        if (self.size >= self.grow_at) {
          _M0MPB3Map4growGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(self);
          _tmp = 0;
          _tmp$2 = hash & self.capacity_mask;
          continue;
        }
        _M0MPB3Map10push__awayGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(self, idx, _curr_entry);
        const _bind$3 = self.tail;
        const _bind$4 = undefined;
        const entry = new _M0TPB5EntryGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(_bind$3, _bind$4, psl, hash, key, value);
        _M0MPB3Map20add__entry__to__tailGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(self, idx, entry);
        return undefined;
      }
      _tmp = psl + 1 | 0;
      _tmp$2 = idx + 1 & self.capacity_mask;
      continue;
    }
  }
}
function _M0MPB3Map15set__with__hashGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(self, key, value, hash) {
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const psl = _tmp;
    const idx = _tmp$2;
    const _bind$2 = self.entries[idx];
    if (_bind$2 === undefined) {
      if (self.size >= self.grow_at) {
        _M0MPB3Map4growGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(self);
        _tmp = 0;
        _tmp$2 = hash & self.capacity_mask;
        continue;
      }
      const _bind$3 = self.tail;
      const _bind$4 = undefined;
      const entry = new _M0TPB5EntryGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(_bind$3, _bind$4, psl, hash, key, value);
      _M0MPB3Map20add__entry__to__tailGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(self, idx, entry);
      return undefined;
    } else {
      const _Some = _bind$2;
      const _curr_entry = _Some;
      if (_curr_entry.hash === hash && _curr_entry.key === key) {
        _curr_entry.value = value;
        return undefined;
      }
      if (psl > _curr_entry.psl) {
        if (self.size >= self.grow_at) {
          _M0MPB3Map4growGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(self);
          _tmp = 0;
          _tmp$2 = hash & self.capacity_mask;
          continue;
        }
        _M0MPB3Map10push__awayGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(self, idx, _curr_entry);
        const _bind$3 = self.tail;
        const _bind$4 = undefined;
        const entry = new _M0TPB5EntryGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(_bind$3, _bind$4, psl, hash, key, value);
        _M0MPB3Map20add__entry__to__tailGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(self, idx, entry);
        return undefined;
      }
      _tmp = psl + 1 | 0;
      _tmp$2 = idx + 1 & self.capacity_mask;
      continue;
    }
  }
}
function _M0MPB3Map3setGiiE(self, key, value) {
  _M0MPB3Map15set__with__hashGiiE(self, key, value, _M0IPC13int3IntPB4Hash4hash(key));
}
function _M0MPB3Map3setGibE(self, key, value) {
  _M0MPB3Map15set__with__hashGibE(self, key, value, _M0IPC13int3IntPB4Hash4hash(key));
}
function _M0MPB3Map3setGsbE(self, key, value) {
  _M0MPB3Map15set__with__hashGsbE(self, key, value, _M0IPC16string6StringPB4Hash4hash(key));
}
function _M0MPB3Map3setGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(self, key, value) {
  _M0MPB3Map15set__with__hashGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(self, key, value, _M0IPC16string6StringPB4Hash4hash(key));
}
function _M0MPB3Map3setGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(self, key, value) {
  _M0MPB3Map15set__with__hashGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(self, key, value, _M0IPC13int3IntPB4Hash4hash(key));
}
function _M0MPB3Map3MapGiiE(arr, capacity) {
  const length = arr.end - arr.start | 0;
  let capacity$2;
  if (capacity === undefined) {
    capacity$2 = length === 0 ? 8 : _M0FPB21capacity__for__length(length);
  } else {
    const _Some = capacity;
    const _capacity = _Some;
    capacity$2 = _capacity >= 0 ? _M0FPB21capacity__for__length(_capacity > length ? _capacity : length) : $panic("capacity must be non-negative");
  }
  const m = _M0FPB8new__mapGiiE(capacity$2);
  const _bind$2 = arr.end - arr.start | 0;
  let _tmp = 0;
  while (true) {
    const _ = _tmp;
    if (_ < _bind$2) {
      const e = arr.buf[arr.start + _ | 0];
      _M0MPB3Map3setGiiE(m, e._0, e._1);
      _tmp = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return m;
}
function _M0MPB3Map3MapGibE(arr, capacity) {
  const length = arr.end - arr.start | 0;
  let capacity$2;
  if (capacity === undefined) {
    capacity$2 = length === 0 ? 8 : _M0FPB21capacity__for__length(length);
  } else {
    const _Some = capacity;
    const _capacity = _Some;
    capacity$2 = _capacity >= 0 ? _M0FPB21capacity__for__length(_capacity > length ? _capacity : length) : $panic("capacity must be non-negative");
  }
  const m = _M0FPB8new__mapGibE(capacity$2);
  const _bind$2 = arr.end - arr.start | 0;
  let _tmp = 0;
  while (true) {
    const _ = _tmp;
    if (_ < _bind$2) {
      const e = arr.buf[arr.start + _ | 0];
      _M0MPB3Map3setGibE(m, e._0, e._1);
      _tmp = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return m;
}
function _M0MPB3Map3MapGsbE(arr, capacity) {
  const length = arr.end - arr.start | 0;
  let capacity$2;
  if (capacity === undefined) {
    capacity$2 = length === 0 ? 8 : _M0FPB21capacity__for__length(length);
  } else {
    const _Some = capacity;
    const _capacity = _Some;
    capacity$2 = _capacity >= 0 ? _M0FPB21capacity__for__length(_capacity > length ? _capacity : length) : $panic("capacity must be non-negative");
  }
  const m = _M0FPB8new__mapGsbE(capacity$2);
  const _bind$2 = arr.end - arr.start | 0;
  let _tmp = 0;
  while (true) {
    const _ = _tmp;
    if (_ < _bind$2) {
      const e = arr.buf[arr.start + _ | 0];
      _M0MPB3Map3setGsbE(m, e._0, e._1);
      _tmp = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return m;
}
function _M0MPB3Map3MapGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(arr, capacity) {
  const length = arr.end - arr.start | 0;
  let capacity$2;
  if (capacity === undefined) {
    capacity$2 = length === 0 ? 8 : _M0FPB21capacity__for__length(length);
  } else {
    const _Some = capacity;
    const _capacity = _Some;
    capacity$2 = _capacity >= 0 ? _M0FPB21capacity__for__length(_capacity > length ? _capacity : length) : $panic("capacity must be non-negative");
  }
  const m = _M0FPB8new__mapGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(capacity$2);
  const _bind$2 = arr.end - arr.start | 0;
  let _tmp = 0;
  while (true) {
    const _ = _tmp;
    if (_ < _bind$2) {
      const e = arr.buf[arr.start + _ | 0];
      _M0MPB3Map3setGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(m, e._0, e._1);
      _tmp = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return m;
}
function _M0MPB3Map3MapGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(arr, capacity) {
  const length = arr.end - arr.start | 0;
  let capacity$2;
  if (capacity === undefined) {
    capacity$2 = length === 0 ? 8 : _M0FPB21capacity__for__length(length);
  } else {
    const _Some = capacity;
    const _capacity = _Some;
    capacity$2 = _capacity >= 0 ? _M0FPB21capacity__for__length(_capacity > length ? _capacity : length) : $panic("capacity must be non-negative");
  }
  const m = _M0FPB8new__mapGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(capacity$2);
  const _bind$2 = arr.end - arr.start | 0;
  let _tmp = 0;
  while (true) {
    const _ = _tmp;
    if (_ < _bind$2) {
      const e = arr.buf[arr.start + _ | 0];
      _M0MPB3Map3setGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(m, e._0, e._1);
      _tmp = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return m;
}
function _M0MPB3Map3getGiiE(self, key) {
  const hash = _M0IPC13int3IntPB4Hash4hash(key);
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const i = _tmp;
    const idx = _tmp$2;
    const _bind$2 = self.entries[idx];
    if (_bind$2 === undefined) {
      return undefined;
    } else {
      const _Some = _bind$2;
      const _entry = _Some;
      if (_entry.hash === hash && _entry.key === key) {
        return _entry.value;
      }
      if (i > _entry.psl) {
        return undefined;
      }
      _tmp = i + 1 | 0;
      _tmp$2 = idx + 1 & self.capacity_mask;
      continue;
    }
  }
}
function _M0MPB3Map3getGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(self, key) {
  const hash = _M0IPC16string6StringPB4Hash4hash(key);
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const i = _tmp;
    const idx = _tmp$2;
    const _bind$2 = self.entries[idx];
    if (_bind$2 === undefined) {
      return undefined;
    } else {
      const _Some = _bind$2;
      const _entry = _Some;
      if (_entry.hash === hash && _entry.key === key) {
        return _entry.value;
      }
      if (i > _entry.psl) {
        return undefined;
      }
      _tmp = i + 1 | 0;
      _tmp$2 = idx + 1 & self.capacity_mask;
      continue;
    }
  }
}
function _M0MPB3Map3getGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(self, key) {
  const hash = _M0IPC13int3IntPB4Hash4hash(key);
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const i = _tmp;
    const idx = _tmp$2;
    const _bind$2 = self.entries[idx];
    if (_bind$2 === undefined) {
      return undefined;
    } else {
      const _Some = _bind$2;
      const _entry = _Some;
      if (_entry.hash === hash && _entry.key === key) {
        return _entry.value;
      }
      if (i > _entry.psl) {
        return undefined;
      }
      _tmp = i + 1 | 0;
      _tmp$2 = idx + 1 & self.capacity_mask;
      continue;
    }
  }
}
function _M0MPB3Map8containsGiiE(self, key) {
  const hash = _M0IPC13int3IntPB4Hash4hash(key);
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const i = _tmp;
    const idx = _tmp$2;
    const _bind$2 = self.entries[idx];
    if (_bind$2 === undefined) {
      return false;
    } else {
      const _Some = _bind$2;
      const _entry = _Some;
      if (_entry.hash === hash && _entry.key === key) {
        return true;
      }
      if (i > _entry.psl) {
        return false;
      }
      _tmp = i + 1 | 0;
      _tmp$2 = idx + 1 & self.capacity_mask;
      continue;
    }
  }
}
function _M0MPB3Map8containsGsbE(self, key) {
  const hash = _M0IPC16string6StringPB4Hash4hash(key);
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const i = _tmp;
    const idx = _tmp$2;
    const _bind$2 = self.entries[idx];
    if (_bind$2 === undefined) {
      return false;
    } else {
      const _Some = _bind$2;
      const _entry = _Some;
      if (_entry.hash === hash && _entry.key === key) {
        return true;
      }
      if (i > _entry.psl) {
        return false;
      }
      _tmp = i + 1 | 0;
      _tmp$2 = idx + 1 & self.capacity_mask;
      continue;
    }
  }
}
function _M0MPB3Map13remove__entryGiiE(self, entry) {
  const _bind$2 = entry.prev;
  if (_bind$2 === -1) {
    self.head = entry.next;
  } else {
    const _tmp = self.entries;
    const _p = _bind$2 >>> 0 < _tmp.length ? _tmp[_bind$2] : $oob();
    let _tmp$2;
    if (_p === undefined) {
      _tmp$2 = $panic();
    } else {
      const _p$2 = _p;
      _tmp$2 = _p$2;
    }
    _tmp$2.next = entry.next;
  }
  const _bind$3 = entry.next;
  if (_bind$3 === undefined) {
    self.tail = entry.prev;
    return;
  } else {
    const _Some = _bind$3;
    const _next = _Some;
    _next.prev = entry.prev;
    return;
  }
}
function _M0MPB3Map13remove__entryGibE(self, entry) {
  const _bind$2 = entry.prev;
  if (_bind$2 === -1) {
    self.head = entry.next;
  } else {
    const _tmp = self.entries;
    const _p = _bind$2 >>> 0 < _tmp.length ? _tmp[_bind$2] : $oob();
    let _tmp$2;
    if (_p === undefined) {
      _tmp$2 = $panic();
    } else {
      const _p$2 = _p;
      _tmp$2 = _p$2;
    }
    _tmp$2.next = entry.next;
  }
  const _bind$3 = entry.next;
  if (_bind$3 === undefined) {
    self.tail = entry.prev;
    return;
  } else {
    const _Some = _bind$3;
    const _next = _Some;
    _next.prev = entry.prev;
    return;
  }
}
function _M0MPB3Map11shift__backGiiE(self, idx) {
  let _tmp = idx;
  while (true) {
    const cur = _tmp;
    const next = cur + 1 & self.capacity_mask;
    _L: {
      const _bind$2 = self.entries[next];
      if (_bind$2 === undefined) {
        break _L;
      } else {
        const _Some = _bind$2;
        const _x = _Some;
        const _x$2 = _x.psl;
        if (_x$2 === 0) {
          break _L;
        } else {
          _x.psl = _x.psl - 1 | 0;
          _M0MPB3Map10set__entryGiiE(self, _x, cur);
          _tmp = next;
          continue;
        }
      }
    }
    self.entries[cur] = undefined;
    return;
  }
}
function _M0MPB3Map11shift__backGibE(self, idx) {
  let _tmp = idx;
  while (true) {
    const cur = _tmp;
    const next = cur + 1 & self.capacity_mask;
    _L: {
      const _bind$2 = self.entries[next];
      if (_bind$2 === undefined) {
        break _L;
      } else {
        const _Some = _bind$2;
        const _x = _Some;
        const _x$2 = _x.psl;
        if (_x$2 === 0) {
          break _L;
        } else {
          _x.psl = _x.psl - 1 | 0;
          _M0MPB3Map10set__entryGibE(self, _x, cur);
          _tmp = next;
          continue;
        }
      }
    }
    self.entries[cur] = undefined;
    return;
  }
}
function _M0MPB3Map18remove__with__hashGiiE(self, key, hash) {
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const i = _tmp;
    const idx = _tmp$2;
    const _bind$2 = self.entries[idx];
    if (_bind$2 === undefined) {
      return;
    } else {
      const _Some = _bind$2;
      const _entry = _Some;
      if (_entry.hash === hash && _entry.key === key) {
        _M0MPB3Map13remove__entryGiiE(self, _entry);
        _M0MPB3Map11shift__backGiiE(self, idx);
        self.size = self.size - 1 | 0;
        return;
      }
      if (i > _entry.psl) {
        return;
      }
      _tmp = i + 1 | 0;
      _tmp$2 = idx + 1 & self.capacity_mask;
      continue;
    }
  }
}
function _M0MPB3Map18remove__with__hashGibE(self, key, hash) {
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const i = _tmp;
    const idx = _tmp$2;
    const _bind$2 = self.entries[idx];
    if (_bind$2 === undefined) {
      return;
    } else {
      const _Some = _bind$2;
      const _entry = _Some;
      if (_entry.hash === hash && _entry.key === key) {
        _M0MPB3Map13remove__entryGibE(self, _entry);
        _M0MPB3Map11shift__backGibE(self, idx);
        self.size = self.size - 1 | 0;
        return;
      }
      if (i > _entry.psl) {
        return;
      }
      _tmp = i + 1 | 0;
      _tmp$2 = idx + 1 & self.capacity_mask;
      continue;
    }
  }
}
function _M0MPB3Map6removeGiiE(self, key) {
  _M0MPB3Map18remove__with__hashGiiE(self, key, _M0IPC13int3IntPB4Hash4hash(key));
}
function _M0MPB3Map6removeGibE(self, key) {
  _M0MPB3Map18remove__with__hashGibE(self, key, _M0IPC13int3IntPB4Hash4hash(key));
}
function _M0IPC16string6StringPB4Hash4hash(self) {
  let acc = (_M0FPB4seed >>> 0) + (374761393 >>> 0) | 0;
  const _bind$2 = self.length;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < _bind$2) {
      acc = (acc >>> 0) + (4 >>> 0) | 0;
      const v = self.charCodeAt(i);
      acc = _M0FPB13consume4__acc(acc, v);
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return _M0FPB13finalize__acc(acc);
}
function _M0IPC13int3IntPB4Hash4hash(self) {
  const acc = (((_M0FPB4seed >>> 0) + (374761393 >>> 0) | 0) >>> 0) + (4 >>> 0) | 0;
  return _M0FPB13finalize__acc(_M0FPB13consume4__acc(acc, self));
}
function _M0MPC16double6Double7to__int(self) {
  return self !== self ? 0 : self >= 2147483647 ? 2147483647 : self <= -2147483648 ? -2147483648 : self | 0;
}
function _M0MPC16double6Double5floor(_tmp) {
  return Math.floor(_tmp);
}
function _M0MPC15bytes5Bytes11from__array(arr) {
  const len = arr.end - arr.start | 0;
  if (len === 0) {
    return $bytes_literal$0;
  }
  const result = _M0MPB18UninitializedArray23unsafe__make__and__blitGyE(arr.buf, len, arr.start, 0, len);
  return result;
}
function _M0MPC15array12MutArrayView4swapGiE(arr, i, j) {
  const temp = arr.buf[arr.start + i | 0];
  arr.buf[arr.start + i | 0] = arr.buf[arr.start + j | 0];
  arr.buf[arr.start + j | 0] = temp;
}
function _M0MPC15array12MutArrayView4swapGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(arr, i, j) {
  const temp = arr.buf[arr.start + i | 0];
  arr.buf[arr.start + i | 0] = arr.buf[arr.start + j | 0];
  arr.buf[arr.start + j | 0] = temp;
}
function _M0MPC15array12MutArrayView5sliceGiE(arr, start, end) {
  const _bind$2 = arr.end - arr.start | 0;
  if (start < 0 || (start > end || end > _bind$2)) {
    $panic();
  }
  return new _M0TPB12MutArrayViewGiE(arr.buf, start + arr.start | 0, end + arr.start | 0);
}
function _M0MPC15array12MutArrayView5sliceGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(arr, start, end) {
  const _bind$2 = arr.end - arr.start | 0;
  if (start < 0 || (start > end || end > _bind$2)) {
    $panic();
  }
  return new _M0TPB12MutArrayViewGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(arr.buf, start + arr.start | 0, end + arr.start | 0);
}
function _M0MPC15array12MutArrayView14rev__in__placeGiE(arr) {
  const len = arr.end - arr.start | 0;
  const mid_len = len / 2 | 0;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < mid_len) {
      const j = (len - i | 0) - 1 | 0;
      const temp = arr.buf[arr.start + i | 0];
      arr.buf[arr.start + i | 0] = arr.buf[arr.start + j | 0];
      arr.buf[arr.start + j | 0] = temp;
      _tmp = i + 1 | 0;
      continue;
    } else {
      return;
    }
  }
}
function _M0MPC15array12MutArrayView14rev__in__placeGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(arr) {
  const len = arr.end - arr.start | 0;
  const mid_len = len / 2 | 0;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < mid_len) {
      const j = (len - i | 0) - 1 | 0;
      const temp = arr.buf[arr.start + i | 0];
      arr.buf[arr.start + i | 0] = arr.buf[arr.start + j | 0];
      arr.buf[arr.start + j | 0] = temp;
      _tmp = i + 1 | 0;
      continue;
    } else {
      return;
    }
  }
}
function _M0FPB17fixed__get__limit(len) {
  let _tmp = len;
  let _tmp$2 = 0;
  while (true) {
    const len$2 = _tmp;
    const limit = _tmp$2;
    if (len$2 > 0) {
      _tmp = len$2 / 2 | 0;
      _tmp$2 = limit + 1 | 0;
      continue;
    } else {
      return limit;
    }
  }
}
function _M0FPB19fixed__bubble__sortGiE(arr) {
  const _bind$2 = arr.end - arr.start | 0;
  let _tmp = 1;
  while (true) {
    const i = _tmp;
    if (i < _bind$2) {
      let _tmp$2 = i;
      while (true) {
        const j = _tmp$2;
        if (j > 0 && arr.buf[arr.start + (j - 1 | 0) | 0] > arr.buf[arr.start + j | 0]) {
          _M0MPC15array12MutArrayView4swapGiE(arr, j, j - 1 | 0);
          _tmp$2 = j - 1 | 0;
          continue;
        } else {
          break;
        }
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      return;
    }
  }
}
function _M0FPB20fixed__choose__pivotN7sort__2S1163GiE(_env, a, b) {
  const arr = _env._1;
  const swaps = _env._0;
  if (arr.buf[arr.start + a | 0] > arr.buf[arr.start + b | 0]) {
    _M0MPC15array12MutArrayView4swapGiE(arr, a, b);
    swaps.val = swaps.val + 1 | 0;
    return;
  } else {
    return;
  }
}
function _M0FPB20fixed__choose__pivotN7sort__3S1164GiE(_env, a, b, c) {
  _M0FPB20fixed__choose__pivotN7sort__2S1163GiE(_env, a, b);
  _M0FPB20fixed__choose__pivotN7sort__2S1163GiE(_env, b, c);
  _M0FPB20fixed__choose__pivotN7sort__2S1163GiE(_env, a, b);
}
function _M0FPB20fixed__choose__pivotGiE(arr) {
  const len = arr.end - arr.start | 0;
  const swaps = new _M0TPB8MutLocalGiE(0);
  const b = Math.imul(len / 4 | 0, 2) | 0;
  if (len >= 8) {
    const a = Math.imul(len / 4 | 0, 1) | 0;
    const c = Math.imul(len / 4 | 0, 3) | 0;
    const _env = { _0: swaps, _1: arr };
    if (len > 50) {
      _M0FPB20fixed__choose__pivotN7sort__3S1164GiE(_env, a - 1 | 0, a, a + 1 | 0);
      _M0FPB20fixed__choose__pivotN7sort__3S1164GiE(_env, b - 1 | 0, b, b + 1 | 0);
      _M0FPB20fixed__choose__pivotN7sort__3S1164GiE(_env, c - 1 | 0, c, c + 1 | 0);
    }
    _M0FPB20fixed__choose__pivotN7sort__3S1164GiE(_env, a, b, c);
  }
  if (swaps.val === 12) {
    _M0MPC15array12MutArrayView14rev__in__placeGiE(arr);
    return { _0: (len - b | 0) - 1 | 0, _1: true };
  } else {
    return { _0: b, _1: swaps.val === 0 };
  }
}
function _M0FPB17fixed__sift__downGiE(arr, index) {
  const len = arr.end - arr.start | 0;
  let _tmp = index;
  let _tmp$2 = (Math.imul(index, 2) | 0) + 1 | 0;
  while (true) {
    const index$2 = _tmp;
    const child = _tmp$2;
    if (child < len) {
      const child$2 = (child + 1 | 0) < len && arr.buf[arr.start + child | 0] < arr.buf[arr.start + (child + 1 | 0) | 0] ? child + 1 | 0 : child;
      if (arr.buf[arr.start + index$2 | 0] >= arr.buf[arr.start + child$2 | 0]) {
        return undefined;
      }
      _M0MPC15array12MutArrayView4swapGiE(arr, index$2, child$2);
      _tmp = child$2;
      _tmp$2 = (Math.imul(child$2, 2) | 0) + 1 | 0;
      continue;
    } else {
      return;
    }
  }
}
function _M0FPB17fixed__heap__sortGiE(arr) {
  const len = arr.end - arr.start | 0;
  const _bind$2 = len / 2 | 0;
  let _tmp = _bind$2 - 1 | 0;
  let _tmp$2 = _bind$2 > 0;
  while (true) {
    const i = _tmp;
    const _more = _tmp$2;
    if (_more) {
      _M0FPB17fixed__sift__downGiE(arr, i);
      _tmp = i - 1 | 0;
      _tmp$2 = i > 0;
      continue;
    } else {
      break;
    }
  }
  let _tmp$3 = len - 1 | 0;
  let _tmp$4 = len > 1;
  while (true) {
    const i = _tmp$3;
    const _more = _tmp$4;
    if (_more) {
      _M0MPC15array12MutArrayView4swapGiE(arr, 0, i);
      _M0FPB17fixed__sift__downGiE(_M0MPC15array12MutArrayView5sliceGiE(arr, 0, i), 0);
      _tmp$3 = i - 1 | 0;
      _tmp$4 = i > 1;
      continue;
    } else {
      return;
    }
  }
}
function _M0FPB16fixed__partitionGiE(arr, pivot_index) {
  _M0MPC15array12MutArrayView4swapGiE(arr, pivot_index, (arr.end - arr.start | 0) - 1 | 0);
  const pivot = arr.buf[arr.start + ((arr.end - arr.start | 0) - 1 | 0) | 0];
  const _bind$2 = (arr.end - arr.start | 0) - 1 | 0;
  let _tmp = 0;
  let _tmp$2 = 0;
  let _tmp$3 = true;
  while (true) {
    const j = _tmp;
    const i = _tmp$2;
    const partitioned = _tmp$3;
    if (j < _bind$2) {
      if (arr.buf[arr.start + j | 0] < pivot) {
        if (i !== j) {
          _M0MPC15array12MutArrayView4swapGiE(arr, i, j);
          _tmp = j + 1 | 0;
          _tmp$2 = i + 1 | 0;
          _tmp$3 = false;
          continue;
        } else {
          _tmp = j + 1 | 0;
          _tmp$2 = i + 1 | 0;
          continue;
        }
      } else {
        _tmp = j + 1 | 0;
        continue;
      }
    } else {
      _M0MPC15array12MutArrayView4swapGiE(arr, i, (arr.end - arr.start | 0) - 1 | 0);
      return { _0: i, _1: partitioned };
    }
  }
}
function _M0FPB24fixed__try__bubble__sortGiE(arr) {
  const _bind$2 = arr.end - arr.start | 0;
  let _tmp = 1;
  let _tmp$2 = 0;
  while (true) {
    const i = _tmp;
    const tries = _tmp$2;
    if (i < _bind$2) {
      let sorted;
      let _tmp$3 = i;
      let _tmp$4 = true;
      while (true) {
        const j = _tmp$3;
        const sorted$2 = _tmp$4;
        if (j > 0 && arr.buf[arr.start + (j - 1 | 0) | 0] > arr.buf[arr.start + j | 0]) {
          _M0MPC15array12MutArrayView4swapGiE(arr, j, j - 1 | 0);
          _tmp$3 = j - 1 | 0;
          _tmp$4 = false;
          continue;
        } else {
          sorted = sorted$2;
          break;
        }
      }
      if (!sorted) {
        const tries$2 = tries + 1 | 0;
        if (tries$2 > 8) {
          return false;
        }
        _tmp = i + 1 | 0;
        _tmp$2 = tries$2;
        continue;
      } else {
        _tmp = i + 1 | 0;
        continue;
      }
    } else {
      return true;
    }
  }
}
function _M0FPB18fixed__quick__sortGiE(arr, pred, limit) {
  let _tmp = limit;
  let _tmp$2 = arr;
  let _tmp$3 = pred;
  let _tmp$4 = true;
  let _tmp$5 = true;
  while (true) {
    const limit$2 = _tmp;
    const arr$2 = _tmp$2;
    const pred$2 = _tmp$3;
    const was_partitioned = _tmp$4;
    const balanced = _tmp$5;
    const len = arr$2.end - arr$2.start | 0;
    if (len <= 16) {
      if (len >= 2) {
        _M0FPB19fixed__bubble__sortGiE(arr$2);
      }
      return undefined;
    }
    if (limit$2 === 0) {
      _M0FPB17fixed__heap__sortGiE(arr$2);
      return undefined;
    }
    const _bind$2 = _M0FPB20fixed__choose__pivotGiE(arr$2);
    const _pivot_index = _bind$2._0;
    const _likely_sorted = _bind$2._1;
    if (was_partitioned && (balanced && _likely_sorted)) {
      if (_M0FPB24fixed__try__bubble__sortGiE(arr$2)) {
        return undefined;
      }
    }
    const _bind$3 = _M0FPB16fixed__partitionGiE(arr$2, _pivot_index);
    const _pivot = _bind$3._0;
    const _partitioned = _bind$3._1;
    const _p = len - _pivot | 0;
    const balanced$2 = (_pivot > _p ? _p : _pivot) >= (len / 8 | 0);
    const limit$3 = !balanced$2 ? limit$2 - 1 | 0 : limit$2;
    if (pred$2 === undefined) {
    } else {
      const _Some = pred$2;
      const _p$2 = _Some;
      if (_p$2 === arr$2.buf[arr$2.start + _pivot | 0]) {
        let i;
        let _tmp$6 = _pivot;
        while (true) {
          const i$2 = _tmp$6;
          if (i$2 < len && _p$2 === arr$2.buf[arr$2.start + i$2 | 0]) {
            _tmp$6 = i$2 + 1 | 0;
            continue;
          } else {
            i = i$2;
            break;
          }
        }
        _tmp = limit$3;
        _tmp$2 = _M0MPC15array12MutArrayView5sliceGiE(arr$2, i, len);
        _tmp$4 = _partitioned;
        _tmp$5 = balanced$2;
        continue;
      }
    }
    const left = _M0MPC15array12MutArrayView5sliceGiE(arr$2, 0, _pivot);
    const right = _M0MPC15array12MutArrayView5sliceGiE(arr$2, _pivot + 1 | 0, len);
    if ((left.end - left.start | 0) < (right.end - right.start | 0)) {
      _M0FPB18fixed__quick__sortGiE(left, pred$2, limit$3);
      _tmp = limit$3;
      _tmp$2 = right;
      _tmp$3 = arr$2.buf[arr$2.start + _pivot | 0];
      _tmp$4 = _partitioned;
      _tmp$5 = balanced$2;
      continue;
    } else {
      _M0FPB18fixed__quick__sortGiE(right, arr$2.buf[arr$2.start + _pivot | 0], limit$3);
      _tmp = limit$3;
      _tmp$2 = left;
      _tmp$4 = _partitioned;
      _tmp$5 = balanced$2;
      continue;
    }
  }
}
function _M0MPC15array12MutArrayView4sortGiE(self) {
  _M0FPB18fixed__quick__sortGiE(self, undefined, _M0FPB17fixed__get__limit(self.end - self.start | 0));
}
function _M0FPB23fixed__bubble__sort__byGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(arr, cmp) {
  const _bind$2 = arr.end - arr.start | 0;
  let _tmp = 1;
  while (true) {
    const i = _tmp;
    if (i < _bind$2) {
      let _tmp$2 = i;
      while (true) {
        const j = _tmp$2;
        if (j > 0 && cmp(arr.buf[arr.start + (j - 1 | 0) | 0], arr.buf[arr.start + j | 0]) > 0) {
          _M0MPC15array12MutArrayView4swapGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(arr, j, j - 1 | 0);
          _tmp$2 = j - 1 | 0;
          continue;
        } else {
          break;
        }
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      return;
    }
  }
}
function _M0FPB24fixed__choose__pivot__byN7sort__2S1248GRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(_env, a, b) {
  const swaps = _env._2;
  const cmp = _env._1;
  const arr = _env._0;
  if (cmp(arr.buf[arr.start + a | 0], arr.buf[arr.start + b | 0]) > 0) {
    _M0MPC15array12MutArrayView4swapGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(arr, a, b);
    swaps.val = swaps.val + 1 | 0;
    return;
  } else {
    return;
  }
}
function _M0FPB24fixed__choose__pivot__byN7sort__3S1249GRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(_env, a, b, c) {
  _M0FPB24fixed__choose__pivot__byN7sort__2S1248GRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(_env, a, b);
  _M0FPB24fixed__choose__pivot__byN7sort__2S1248GRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(_env, b, c);
  _M0FPB24fixed__choose__pivot__byN7sort__2S1248GRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(_env, a, b);
}
function _M0FPB24fixed__choose__pivot__byGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(arr, cmp) {
  const len = arr.end - arr.start | 0;
  const swaps = new _M0TPB8MutLocalGiE(0);
  const b = Math.imul(len / 4 | 0, 2) | 0;
  if (len >= 8) {
    const a = Math.imul(len / 4 | 0, 1) | 0;
    const c = Math.imul(len / 4 | 0, 3) | 0;
    const _env = { _0: arr, _1: cmp, _2: swaps };
    if (len > 50) {
      _M0FPB24fixed__choose__pivot__byN7sort__3S1249GRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(_env, a - 1 | 0, a, a + 1 | 0);
      _M0FPB24fixed__choose__pivot__byN7sort__3S1249GRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(_env, b - 1 | 0, b, b + 1 | 0);
      _M0FPB24fixed__choose__pivot__byN7sort__3S1249GRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(_env, c - 1 | 0, c, c + 1 | 0);
    }
    _M0FPB24fixed__choose__pivot__byN7sort__3S1249GRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(_env, a, b, c);
  }
  if (swaps.val === 12) {
    _M0MPC15array12MutArrayView14rev__in__placeGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(arr);
    return { _0: (len - b | 0) - 1 | 0, _1: true };
  } else {
    return { _0: b, _1: swaps.val === 0 };
  }
}
function _M0FPB21fixed__sift__down__byGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(arr, index, cmp) {
  const len = arr.end - arr.start | 0;
  let _tmp = index;
  let _tmp$2 = (Math.imul(index, 2) | 0) + 1 | 0;
  while (true) {
    const index$2 = _tmp;
    const child = _tmp$2;
    if (child < len) {
      const child$2 = (child + 1 | 0) < len && cmp(arr.buf[arr.start + child | 0], arr.buf[arr.start + (child + 1 | 0) | 0]) < 0 ? child + 1 | 0 : child;
      if (cmp(arr.buf[arr.start + index$2 | 0], arr.buf[arr.start + child$2 | 0]) >= 0) {
        return undefined;
      }
      _M0MPC15array12MutArrayView4swapGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(arr, index$2, child$2);
      _tmp = child$2;
      _tmp$2 = (Math.imul(child$2, 2) | 0) + 1 | 0;
      continue;
    } else {
      return;
    }
  }
}
function _M0FPB21fixed__heap__sort__byGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(arr, cmp) {
  const len = arr.end - arr.start | 0;
  const _bind$2 = len / 2 | 0;
  let _tmp = _bind$2 - 1 | 0;
  let _tmp$2 = _bind$2 > 0;
  while (true) {
    const i = _tmp;
    const _more = _tmp$2;
    if (_more) {
      _M0FPB21fixed__sift__down__byGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(arr, i, cmp);
      _tmp = i - 1 | 0;
      _tmp$2 = i > 0;
      continue;
    } else {
      break;
    }
  }
  let _tmp$3 = len - 1 | 0;
  let _tmp$4 = len > 1;
  while (true) {
    const i = _tmp$3;
    const _more = _tmp$4;
    if (_more) {
      _M0MPC15array12MutArrayView4swapGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(arr, 0, i);
      _M0FPB21fixed__sift__down__byGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(_M0MPC15array12MutArrayView5sliceGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(arr, 0, i), 0, cmp);
      _tmp$3 = i - 1 | 0;
      _tmp$4 = i > 1;
      continue;
    } else {
      return;
    }
  }
}
function _M0FPB20fixed__partition__byGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(arr, cmp, pivot_index) {
  _M0MPC15array12MutArrayView4swapGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(arr, pivot_index, (arr.end - arr.start | 0) - 1 | 0);
  const pivot = arr.buf[arr.start + ((arr.end - arr.start | 0) - 1 | 0) | 0];
  const _bind$2 = (arr.end - arr.start | 0) - 1 | 0;
  let _tmp = 0;
  let _tmp$2 = 0;
  let _tmp$3 = true;
  while (true) {
    const j = _tmp;
    const i = _tmp$2;
    const partitioned = _tmp$3;
    if (j < _bind$2) {
      if (cmp(arr.buf[arr.start + j | 0], pivot) < 0) {
        if (i !== j) {
          _M0MPC15array12MutArrayView4swapGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(arr, i, j);
          _tmp = j + 1 | 0;
          _tmp$2 = i + 1 | 0;
          _tmp$3 = false;
          continue;
        } else {
          _tmp = j + 1 | 0;
          _tmp$2 = i + 1 | 0;
          continue;
        }
      } else {
        _tmp = j + 1 | 0;
        continue;
      }
    } else {
      _M0MPC15array12MutArrayView4swapGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(arr, i, (arr.end - arr.start | 0) - 1 | 0);
      return { _0: i, _1: partitioned };
    }
  }
}
function _M0FPB28fixed__try__bubble__sort__byGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(arr, cmp) {
  const _bind$2 = arr.end - arr.start | 0;
  let _tmp = 1;
  let _tmp$2 = 0;
  while (true) {
    const i = _tmp;
    const tries = _tmp$2;
    if (i < _bind$2) {
      let sorted;
      let _tmp$3 = i;
      let _tmp$4 = true;
      while (true) {
        const j = _tmp$3;
        const sorted$2 = _tmp$4;
        if (j > 0 && cmp(arr.buf[arr.start + (j - 1 | 0) | 0], arr.buf[arr.start + j | 0]) > 0) {
          _M0MPC15array12MutArrayView4swapGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(arr, j, j - 1 | 0);
          _tmp$3 = j - 1 | 0;
          _tmp$4 = false;
          continue;
        } else {
          sorted = sorted$2;
          break;
        }
      }
      if (!sorted) {
        const tries$2 = tries + 1 | 0;
        if (tries$2 > 8) {
          return false;
        }
        _tmp = i + 1 | 0;
        _tmp$2 = tries$2;
        continue;
      } else {
        _tmp = i + 1 | 0;
        continue;
      }
    } else {
      return true;
    }
  }
}
function _M0FPB22fixed__quick__sort__byGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(arr, cmp, pred, limit) {
  let _tmp = limit;
  let _tmp$2 = arr;
  let _tmp$3 = pred;
  let _tmp$4 = true;
  let _tmp$5 = true;
  while (true) {
    const limit$2 = _tmp;
    const arr$2 = _tmp$2;
    const pred$2 = _tmp$3;
    const was_partitioned = _tmp$4;
    const balanced = _tmp$5;
    const len = arr$2.end - arr$2.start | 0;
    if (len <= 16) {
      if (len >= 2) {
        _M0FPB23fixed__bubble__sort__byGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(arr$2, cmp);
      }
      return undefined;
    }
    if (limit$2 === 0) {
      _M0FPB21fixed__heap__sort__byGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(arr$2, cmp);
      return undefined;
    }
    const _bind$2 = _M0FPB24fixed__choose__pivot__byGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(arr$2, cmp);
    const _pivot_index = _bind$2._0;
    const _likely_sorted = _bind$2._1;
    if (was_partitioned && (balanced && _likely_sorted)) {
      if (_M0FPB28fixed__try__bubble__sort__byGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(arr$2, cmp)) {
        return undefined;
      }
    }
    const _bind$3 = _M0FPB20fixed__partition__byGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(arr$2, cmp, _pivot_index);
    const _pivot = _bind$3._0;
    const _partitioned = _bind$3._1;
    const _p = len - _pivot | 0;
    const balanced$2 = (_pivot > _p ? _p : _pivot) >= (len / 8 | 0);
    const limit$3 = !balanced$2 ? limit$2 - 1 | 0 : limit$2;
    if (pred$2 === undefined) {
    } else {
      const _Some = pred$2;
      const _p$2 = _Some;
      if (cmp(_p$2, arr$2.buf[arr$2.start + _pivot | 0]) === 0) {
        let i;
        let _tmp$6 = _pivot;
        while (true) {
          const i$2 = _tmp$6;
          if (i$2 < len && cmp(_p$2, arr$2.buf[arr$2.start + i$2 | 0]) === 0) {
            _tmp$6 = i$2 + 1 | 0;
            continue;
          } else {
            i = i$2;
            break;
          }
        }
        _tmp = limit$3;
        _tmp$2 = _M0MPC15array12MutArrayView5sliceGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(arr$2, i, len);
        _tmp$4 = _partitioned;
        _tmp$5 = balanced$2;
        continue;
      }
    }
    const left = _M0MPC15array12MutArrayView5sliceGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(arr$2, 0, _pivot);
    const right = _M0MPC15array12MutArrayView5sliceGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(arr$2, _pivot + 1 | 0, len);
    if ((left.end - left.start | 0) < (right.end - right.start | 0)) {
      _M0FPB22fixed__quick__sort__byGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(left, cmp, pred$2, limit$3);
      _tmp = limit$3;
      _tmp$2 = right;
      _tmp$3 = arr$2.buf[arr$2.start + _pivot | 0];
      _tmp$4 = _partitioned;
      _tmp$5 = balanced$2;
      continue;
    } else {
      _M0FPB22fixed__quick__sort__byGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(right, cmp, arr$2.buf[arr$2.start + _pivot | 0], limit$3);
      _tmp = limit$3;
      _tmp$2 = left;
      _tmp$4 = _partitioned;
      _tmp$5 = balanced$2;
      continue;
    }
  }
}
function _M0MPC15array12MutArrayView8sort__byGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(self, cmp) {
  _M0FPB22fixed__quick__sort__byGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(self, cmp, undefined, _M0FPB17fixed__get__limit(self.end - self.start | 0));
}
function _M0MPC15array5Array4sortGiE(self) {
  const _bind$2 = self.len;
  _M0MPC15array12MutArrayView4sortGiE(new _M0TPB12MutArrayViewGiE(self.buf, 0, _bind$2));
}
function _M0MPC15array5Array8sort__byGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(self, cmp) {
  const _bind$2 = self.len;
  _M0MPC15array12MutArrayView8sort__byGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(new _M0TPB12MutArrayViewGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(self.buf, 0, _bind$2), cmp);
}
function _M0MPC16bigint6BigInt18to__string_2einner(self, radix) {
  if (radix < 2 || radix > 36) {
    $panic("radix must be between 2 and 36");
  }
  return _M0MPC16bigint6BigInt21js__to__string__radix(self, radix);
}
function _M0IPC16bigint6BigIntPB7Compare7compare(self, other) {
  return _M0MPC16bigint6BigInt11compare__js(self, other);
}
function _M0IPC16bigint6BigIntPB2Eq5equal(self, other) {
  return _M0MPC16bigint6BigInt9equal__js(self, other);
}
function _M0IPC16bigint6BigIntPB3Neg3neg(self) {
  return _M0MPC16bigint6BigInt12op__neg__ffi(self);
}
function _M0IPC16bigint6BigIntPB3Add3add(self, other) {
  return _M0MPC16bigint6BigInt12op__add__ffi(self, other);
}
function _M0IPC16bigint6BigIntPB3Sub3sub(self, other) {
  return _M0MPC16bigint6BigInt12op__sub__ffi(self, other);
}
function _M0IPC16bigint6BigIntPB3Mul3mul(self, other) {
  return _M0MPC16bigint6BigInt12op__mul__ffi(self, other);
}
function _M0IPC16bigint6BigIntPB3Div3div(self, other) {
  return _M0MPC16bigint6BigInt12op__div__ffi(self, other);
}
function _M0IPC16bigint6BigIntPB3Mod3mod(self, other) {
  return _M0MPC16bigint6BigInt12op__mod__ffi(self, other);
}
function _M0IPC16bigint6BigIntPB3Shr3shr(self, n) {
  if (n < 0) {
    $panic("negative shift count");
  }
  return _M0MPC16bigint6BigInt7js__shr(self, n);
}
function _M0MPC16bigint6BigInt9to__int64(self) {
  const hi = _M0MPC16bigint6BigInt8to__uint(_M0IPC16bigint6BigIntPB3Shr3shr(self, 32));
  const lo = _M0MPC16bigint6BigInt8to__uint(self);
  return BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, BigInt(hi >>> 0)) << BigInt(32 & 63)) | BigInt.asUintN(64, BigInt(lo >>> 0)));
}
function _M0FP39hoskinson9jenevelle6canvas15floor__div__i64(n, d) {
  if (BigInt.asIntN(64, d) <= BigInt.asIntN(64, 0n)) {
    return 0n;
  }
  if (d === 0n) {
    $panic();
  }
  const q = BigInt.asUintN(64, BigInt.asIntN(64, n) / BigInt.asIntN(64, d));
  if (d === 0n) {
    $panic();
  }
  const r = BigInt.asUintN(64, BigInt.asIntN(64, n) % BigInt.asIntN(64, d));
  return BigInt.asIntN(64, r) < BigInt.asIntN(64, 0n) ? BigInt.asUintN(64, q - 1n) : q;
}
function _M0FP39hoskinson9jenevelle6canvas15floor__mod__i64(n, d) {
  if (BigInt.asIntN(64, d) <= BigInt.asIntN(64, 0n)) {
    return 0n;
  }
  if (d === 0n) {
    $panic();
  }
  const r = BigInt.asUintN(64, BigInt.asIntN(64, n) % BigInt.asIntN(64, d));
  return BigInt.asIntN(64, r) < BigInt.asIntN(64, 0n) ? BigInt.asUintN(64, r + d) : r;
}
function _M0FP39hoskinson9jenevelle6canvas27compute__viewport__snapshot(css_width, css_height, raw_dpr, next_snapshot_id) {
  if (css_width <= 0 || css_height <= 0) {
    return _M0FP39hoskinson9jenevelle6canvas27compute__viewport__snapshotN6constrS1370;
  }
  if (raw_dpr !== raw_dpr || (raw_dpr > _M0FPB18double__max__value || raw_dpr < _M0FPB18double__min__value || raw_dpr <= 0)) {
    return _M0FP39hoskinson9jenevelle6canvas27compute__viewport__snapshotN6constrS1372;
  }
  const dpr = raw_dpr < 0.5 ? 0.5 : raw_dpr > 4 ? 4 : raw_dpr;
  const bw_d = _M0MPC16double6Double5floor((css_width + 0) * dpr + 0.5);
  const bh_d = _M0MPC16double6Double5floor((css_height + 0) * dpr + 0.5);
  if (bw_d < 1 || (bh_d < 1 || (bw_d > 4096 + 0 || bh_d > 4096 + 0))) {
    return _M0FP39hoskinson9jenevelle6canvas27compute__viewport__snapshotN6constrS1374;
  }
  return new _M0DTPB6ResultGRP39hoskinson9jenevelle6canvas16ViewportSnapshotRP39hoskinson9jenevelle6canvas11CanvasErrorE2Ok(new _M0TP39hoskinson9jenevelle6canvas16ViewportSnapshot(css_width, css_height, dpr, _M0MPC16double6Double7to__int(bw_d), _M0MPC16double6Double7to__int(bh_d), next_snapshot_id));
}
function _M0FP39hoskinson9jenevelle20v5__parallax__proofs28euclidean__div__mod__checked(x, period) {
  if (period <= 0 || (period > 1073741823 || (x < -1073741823 || x > 1073741823))) {
    return _M0FP39hoskinson9jenevelle20v5__parallax__proofs28euclidean__div__mod__checkedN5tupleS1382;
  } else {
    const q0 = x / period | 0;
    const r0 = x % period | 0;
    return r0 < 0 ? { _0: true, _1: q0 - 1 | 0, _2: r0 + period | 0 } : { _0: true, _1: q0, _2: r0 };
  }
}
function _M0FP39hoskinson9jenevelle20v5__parallax__proofs39wit__euclidean__positive__and__negative() {
  const _bind$2 = _M0FP39hoskinson9jenevelle20v5__parallax__proofs28euclidean__div__mod__checked(135, 64);
  const _ok1 = _bind$2._0;
  const _q1 = _bind$2._1;
  const _r1 = _bind$2._2;
  const _bind$3 = _M0FP39hoskinson9jenevelle20v5__parallax__proofs28euclidean__div__mod__checked(-1, 64);
  const _ok2 = _bind$3._0;
  const _q2 = _bind$3._1;
  const _r2 = _bind$3._2;
  const _bind$4 = _M0FP39hoskinson9jenevelle20v5__parallax__proofs28euclidean__div__mod__checked(-64, 64);
  const _ok3 = _bind$4._0;
  const _q3 = _bind$4._1;
  const _r3 = _bind$4._2;
  return _ok1 && (_q1 === 2 && (_r1 === 7 && (_ok2 && (_q2 === -1 && (_r2 === 63 && (_ok3 && (_q3 === -1 && _r3 === 0)))))));
}
function _M0FP39hoskinson9jenevelle20v5__parallax__proofs29drop__euclidean__zero__period() {
  const _bind$2 = _M0FP39hoskinson9jenevelle20v5__parallax__proofs28euclidean__div__mod__checked(10, 0);
  return _bind$2._0;
}
function _M0FP39hoskinson9jenevelle20v5__parallax__proofs33drop__euclidean__negative__period() {
  const _bind$2 = _M0FP39hoskinson9jenevelle20v5__parallax__proofs28euclidean__div__mod__checked(10, -64);
  return _bind$2._0;
}
function _M0FP39hoskinson9jenevelle20v5__parallax__proofs23strip__chunk__divisible(strip_w, chunk_w) {
  return strip_w >= 1 && (strip_w <= 1073741823 && (chunk_w >= 1 && chunk_w <= 1073741823)) ? (strip_w % chunk_w | 0) === 0 : false;
}
function _M0FP39hoskinson9jenevelle20v5__parallax__proofs38wit__strip__chunk__divisible__positive() {
  return _M0FP39hoskinson9jenevelle20v5__parallax__proofs23strip__chunk__divisible(384, 64);
}
function _M0FP39hoskinson9jenevelle20v5__parallax__proofs31drop__strip__chunk__nondividing() {
  return _M0FP39hoskinson9jenevelle20v5__parallax__proofs23strip__chunk__divisible(380, 64);
}
function _M0FP39hoskinson9jenevelle20v5__parallax__proofs29chunk__strip__offset__checked(chunk_idx, strip_w, chunk_w) {
  if (!_M0FP39hoskinson9jenevelle20v5__parallax__proofs23strip__chunk__divisible(strip_w, chunk_w) || (chunk_idx < -1073741823 || chunk_idx > 1073741823)) {
    return _M0FP39hoskinson9jenevelle20v5__parallax__proofs29chunk__strip__offset__checkedN5tupleS1403;
  } else {
    const count = strip_w / chunk_w | 0;
    const _bind$2 = _M0FP39hoskinson9jenevelle20v5__parallax__proofs28euclidean__div__mod__checked(chunk_idx, count);
    const _ok = _bind$2._0;
    const _wrap_q = _bind$2._1;
    const _slot = _bind$2._2;
    return _ok ? { _0: true, _1: _wrap_q, _2: _slot, _3: Math.imul(_slot, chunk_w) | 0 } : _M0FP39hoskinson9jenevelle20v5__parallax__proofs29chunk__strip__offset__checkedN5tupleS1404;
  }
}
function _M0FP39hoskinson9jenevelle20v5__parallax__proofs40wit__chunk__strip__offset__negative__idx() {
  const _bind$2 = _M0FP39hoskinson9jenevelle20v5__parallax__proofs29chunk__strip__offset__checked(-1, 384, 64);
  const _ok = _bind$2._0;
  const _wrap_q = _bind$2._1;
  const _slot = _bind$2._2;
  const _off = _bind$2._3;
  return _ok && (_wrap_q === -1 && (_slot === 5 && _off === 320));
}
function _M0FP39hoskinson9jenevelle20v5__parallax__proofs39drop__chunk__strip__offset__nondividing() {
  const _bind$2 = _M0FP39hoskinson9jenevelle20v5__parallax__proofs29chunk__strip__offset__checked(3, 380, 64);
  return _bind$2._0;
}
function _M0FP39hoskinson9jenevelle20v5__parallax__proofs33inclusive__chunk__window__checked(layer_left, vis_w, chunk_w, ahead) {
  if (chunk_w <= 0 || (chunk_w > 1073741823 || (vis_w < 0 || (vis_w > 536870911 || (ahead < 2 || (ahead > 268435455 || (layer_left < -536870911 || layer_left > 536870911))))))) {
    return _M0FP39hoskinson9jenevelle20v5__parallax__proofs33inclusive__chunk__window__checkedN5tupleS1419;
  } else {
    const _bind$2 = _M0FP39hoskinson9jenevelle20v5__parallax__proofs28euclidean__div__mod__checked(layer_left, chunk_w);
    const _ok0 = _bind$2._0;
    const _q0 = _bind$2._1;
    const _bind$3 = _M0FP39hoskinson9jenevelle20v5__parallax__proofs28euclidean__div__mod__checked(layer_left + vis_w | 0, chunk_w);
    const _ok1 = _bind$3._0;
    const _q1 = _bind$3._1;
    return _ok0 && _ok1 ? { _0: true, _1: _q0 - ahead | 0, _2: _q1 + ahead | 0 } : _M0FP39hoskinson9jenevelle20v5__parallax__proofs33inclusive__chunk__window__checkedN5tupleS1420;
  }
}
function _M0FP39hoskinson9jenevelle20v5__parallax__proofs41wit__inclusive__chunk__window__spritecook() {
  const _bind$2 = _M0FP39hoskinson9jenevelle20v5__parallax__proofs33inclusive__chunk__window__checked(-160, 320, 64, 2);
  const _ok = _bind$2._0;
  const _first = _bind$2._1;
  const _last = _bind$2._2;
  return _ok && (_first === -5 && (_last === 4 && ((_last - _first | 0) + 1 | 0) === 10));
}
function _M0FP39hoskinson9jenevelle20v5__parallax__proofs47drop__inclusive__chunk__window__ahead__below__2() {
  const _bind$2 = _M0FP39hoskinson9jenevelle20v5__parallax__proofs33inclusive__chunk__window__checked(0, 320, 64, 1);
  return _bind$2._0;
}
function _M0FP39hoskinson9jenevelle20v5__parallax__proofs46drop__inclusive__chunk__window__zero__chunk__w() {
  const _bind$2 = _M0FP39hoskinson9jenevelle20v5__parallax__proofs33inclusive__chunk__window__checked(0, 320, 0, 2);
  return _bind$2._0;
}
function _M0FP39hoskinson9jenevelle20v5__parallax__proofs30max__window__capacity__checked(max_vis_w, chunk_w, max_ahead) {
  if (max_vis_w < 0 || (max_vis_w > 536870911 || (chunk_w <= 0 || (max_ahead < 2 || max_ahead > 268435455)))) {
    return _M0FP39hoskinson9jenevelle20v5__parallax__proofs30max__window__capacity__checkedN5tupleS1437;
  } else {
    const tiles = max_vis_w === 0 ? 0 : ((max_vis_w - 1 | 0) / chunk_w | 0) + 1 | 0;
    return { _0: true, _1: (tiles + 1 | 0) + (Math.imul(2, max_ahead) | 0) | 0 };
  }
}
function _M0FP39hoskinson9jenevelle20v5__parallax__proofs38wit__max__window__capacity__spritecook() {
  const _bind$2 = _M0FP39hoskinson9jenevelle20v5__parallax__proofs30max__window__capacity__checked(320, 64, 2);
  const _ok = _bind$2._0;
  const _bound = _bind$2._1;
  return _ok && _bound === 10;
}
function _M0FP39hoskinson9jenevelle20v5__parallax__proofs44drop__max__window__capacity__ahead__below__2() {
  const _bind$2 = _M0FP39hoskinson9jenevelle20v5__parallax__proofs30max__window__capacity__checked(320, 64, 1);
  return _bind$2._0;
}
function _M0FP39hoskinson9jenevelle20v5__parallax__proofs22window__fits__capacity(first, last, max_cap) {
  return max_cap >= 1 && (first >= -1073741823 && (last <= 1073741823 && first <= last)) ? (last - first | 0) <= (max_cap - 1 | 0) : false;
}
function _M0FP39hoskinson9jenevelle20v5__parallax__proofs37wit__window__fits__capacity__positive() {
  return _M0FP39hoskinson9jenevelle20v5__parallax__proofs22window__fits__capacity(-5, 4, 10);
}
function _M0FP39hoskinson9jenevelle20v5__parallax__proofs38drop__window__fits__capacity__exceeded() {
  return _M0FP39hoskinson9jenevelle20v5__parallax__proofs22window__fits__capacity(-5, 5, 10);
}
function _M0FP39hoskinson9jenevelle20v5__parallax__proofs37foreground__depth__and__margin__valid(is_foreground_scroll, z_order, gameplay_z, gameplay_ahead, layer_ahead) {
  return gameplay_ahead < 2 || layer_ahead < 2 ? false : is_foreground_scroll ? z_order > gameplay_z && layer_ahead > gameplay_ahead : true;
}
function _M0FP39hoskinson9jenevelle20v5__parallax__proofs33wit__foreground__policy__positive() {
  return _M0FP39hoskinson9jenevelle20v5__parallax__proofs37foreground__depth__and__margin__valid(true, 10, 0, 2, 4) && _M0FP39hoskinson9jenevelle20v5__parallax__proofs37foreground__depth__and__margin__valid(false, -10, 0, 2, 2);
}
function _M0FP39hoskinson9jenevelle20v5__parallax__proofs36drop__foreground__policy__bad__depth() {
  return _M0FP39hoskinson9jenevelle20v5__parallax__proofs37foreground__depth__and__margin__valid(true, 0, 0, 2, 4);
}
function _M0FP39hoskinson9jenevelle20v5__parallax__proofs47drop__foreground__policy__non__elevated__margin() {
  return _M0FP39hoskinson9jenevelle20v5__parallax__proofs37foreground__depth__and__margin__valid(true, 10, 0, 2, 2);
}
function _M0FP39hoskinson9jenevelle10v5__proofs18align__up__checked(value, align, limit) {
  if (value < 0 || (align <= 0 || (limit < 0 || value > limit))) {
    return _M0FP39hoskinson9jenevelle10v5__proofs18align__up__checkedN5tupleS1454;
  } else {
    const rem = value % align | 0;
    if (rem === 0) {
      return { _0: true, _1: value };
    } else {
      const pad = align - rem | 0;
      const headroom = limit - value | 0;
      return pad <= headroom ? { _0: true, _1: value + pad | 0 } : _M0FP39hoskinson9jenevelle10v5__proofs18align__up__checkedN5tupleS1455;
    }
  }
}
function _M0FP39hoskinson9jenevelle10v5__proofs33wit__align__up__checked__positive() {
  const _bind$2 = _M0FP39hoskinson9jenevelle10v5__proofs18align__up__checked(256, 256, 1024);
  const _ok1 = _bind$2._0;
  const _v1 = _bind$2._1;
  const _bind$3 = _M0FP39hoskinson9jenevelle10v5__proofs18align__up__checked(257, 256, 1024);
  const _ok2 = _bind$3._0;
  const _v2 = _bind$3._1;
  return _ok1 && (_v1 === 256 && (_ok2 && _v2 === 512));
}
function _M0FP39hoskinson9jenevelle10v5__proofs41drop__align__up__checked__zero__alignment() {
  const _bind$2 = _M0FP39hoskinson9jenevelle10v5__proofs18align__up__checked(256, 0, 1024);
  return _bind$2._0;
}
function _M0FP39hoskinson9jenevelle10v5__proofs41drop__align__up__checked__limit__exceeded() {
  const _bind$2 = _M0FP39hoskinson9jenevelle10v5__proofs18align__up__checked(1023, 16, 1023);
  return _bind$2._0;
}
function _M0FP39hoskinson9jenevelle10v5__proofs34drop__align__up__checked__overflow() {
  const _bind$2 = _M0FP39hoskinson9jenevelle10v5__proofs18align__up__checked(2147483647, 16, 2147483647);
  return _bind$2._0;
}
function _M0FP39hoskinson9jenevelle10v5__proofs23checked__record__offset(base, index, stride, record_len, cap) {
  if (base < 0 || (index < 0 || (record_len <= 0 || (stride < record_len || (cap < 0 || base > cap))))) {
    return _M0FP39hoskinson9jenevelle10v5__proofs23checked__record__offsetN5tupleS1471;
  } else {
    const rem_after_base = cap - base | 0;
    if (record_len > rem_after_base) {
      return _M0FP39hoskinson9jenevelle10v5__proofs23checked__record__offsetN5tupleS1472;
    } else {
      const avail_for_step = rem_after_base - record_len | 0;
      if (index <= (avail_for_step / stride | 0)) {
        const step_bytes = Math.imul(index, stride) | 0;
        return { _0: true, _1: base + step_bytes | 0 };
      } else {
        return _M0FP39hoskinson9jenevelle10v5__proofs23checked__record__offsetN5tupleS1473;
      }
    }
  }
}
function _M0FP39hoskinson9jenevelle10v5__proofs38wit__checked__record__offset__positive() {
  const _bind$2 = _M0FP39hoskinson9jenevelle10v5__proofs23checked__record__offset(0, 1, 256, 256, 512);
  const _ok = _bind$2._0;
  const _off = _bind$2._1;
  return _ok && _off === 256;
}
function _M0FP39hoskinson9jenevelle10v5__proofs39drop__checked__record__offset__cap__511() {
  const _bind$2 = _M0FP39hoskinson9jenevelle10v5__proofs23checked__record__offset(0, 1, 256, 256, 511);
  return _bind$2._0;
}
function _M0FP39hoskinson9jenevelle10v5__proofs48drop__checked__record__offset__product__overflow() {
  const _bind$2 = _M0FP39hoskinson9jenevelle10v5__proofs23checked__record__offset(0, 10000000, 256, 256, 2147483647);
  return _bind$2._0;
}
function _M0FP39hoskinson9jenevelle10v5__proofs42drop__checked__record__offset__bad__stride() {
  const _bind$2 = _M0FP39hoskinson9jenevelle10v5__proofs23checked__record__offset(0, 1, 128, 256, 512);
  return _bind$2._0;
}
function _M0FP39hoskinson9jenevelle10v5__proofs21owns__disjoint__slice(active_gen, owner_a_gen, owner_b_gen, offset_a, len_a, offset_b, len_b, cap) {
  if (active_gen < 1 || (owner_a_gen !== active_gen || (owner_b_gen !== active_gen || (cap < 0 || (offset_a < 0 || (len_a < 1 || (offset_b < 0 || (len_b < 1 || (offset_a > cap || offset_b > cap))))))))) {
    return false;
  } else {
    if (len_a > (cap - offset_a | 0) || len_b > (cap - offset_b | 0)) {
      return false;
    } else {
      const end_a = offset_a + len_a | 0;
      const end_b = offset_b + len_b | 0;
      return end_a <= offset_b || end_b <= offset_a;
    }
  }
}
function _M0FP39hoskinson9jenevelle10v5__proofs36wit__owns__disjoint__slice__positive() {
  return _M0FP39hoskinson9jenevelle10v5__proofs21owns__disjoint__slice(1, 1, 1, 0, 16, 16, 16, 64);
}
function _M0FP39hoskinson9jenevelle10v5__proofs36drop__owns__disjoint__slice__overlap() {
  return _M0FP39hoskinson9jenevelle10v5__proofs21owns__disjoint__slice(1, 1, 1, 0, 16, 15, 16, 64);
}
function _M0FP39hoskinson9jenevelle10v5__proofs41drop__owns__disjoint__slice__stale__owner() {
  return _M0FP39hoskinson9jenevelle10v5__proofs21owns__disjoint__slice(2, 1, 2, 0, 16, 16, 16, 64);
}
function _M0FP39hoskinson9jenevelle10v5__proofs40drop__owns__disjoint__slice__exceed__cap() {
  return _M0FP39hoskinson9jenevelle10v5__proofs21owns__disjoint__slice(1, 1, 1, 0, 16, 16, 16, 31);
}
function _M0FP39hoskinson9jenevelle10v5__proofs18fits__byte__budget(used, requested, limit) {
  return used < 0 || (requested < 0 || (limit < 0 || used > limit)) ? false : requested <= (limit - used | 0);
}
function _M0FP39hoskinson9jenevelle10v5__proofs33wit__fits__byte__budget__positive() {
  return _M0FP39hoskinson9jenevelle10v5__proofs18fits__byte__budget(256, 256, 512);
}
function _M0FP39hoskinson9jenevelle10v5__proofs39drop__fits__byte__budget__over__by__one() {
  return _M0FP39hoskinson9jenevelle10v5__proofs18fits__byte__budget(256, 257, 512);
}
function _M0FP39hoskinson9jenevelle10v5__proofs34drop__fits__byte__budget__negative() {
  return _M0FP39hoskinson9jenevelle10v5__proofs18fits__byte__budget(-1, 256, 512) || _M0FP39hoskinson9jenevelle10v5__proofs18fits__byte__budget(256, -1, 512);
}
function _M0FP39hoskinson9jenevelle10v5__proofs34drop__fits__byte__budget__overflow() {
  return _M0FP39hoskinson9jenevelle10v5__proofs18fits__byte__budget(2147483640, 16, 2147483647);
}
function _M0FP39hoskinson9jenevelle10v5__proofs17graph__admissible(profile_supported, active_gen, target_gen, msaa_enabled, has_final_resolve, keeps_msaa_depth, ssao_enabled, ssao_single_sample_replay, opaque_order, snapshot_resolve_order, foreground_order, final_resolve_order, post_order, producers_compatible, acyclic, distinct_write_attachments, has_rw_feedback) {
  return profile_supported && (active_gen >= 1 && (target_gen === active_gen && (0 <= opaque_order && (opaque_order < snapshot_resolve_order && (snapshot_resolve_order < foreground_order && (foreground_order < final_resolve_order && (final_resolve_order < post_order && ((!msaa_enabled || has_final_resolve && keeps_msaa_depth) && ((!ssao_enabled || ssao_single_sample_replay) && (producers_compatible && (acyclic && (distinct_write_attachments && !has_rw_feedback))))))))))));
}
function _M0FP39hoskinson9jenevelle10v5__proofs32wit__graph__admissible__positive() {
  return _M0FP39hoskinson9jenevelle10v5__proofs17graph__admissible(true, 1, 1, true, true, true, true, true, 0, 1, 2, 3, 4, true, true, true, false);
}
function _M0FP39hoskinson9jenevelle10v5__proofs43drop__graph__admissible__no__final__resolve() {
  return _M0FP39hoskinson9jenevelle10v5__proofs17graph__admissible(true, 1, 1, true, false, true, true, true, 0, 1, 2, 3, 4, true, true, true, false);
}
function _M0FP39hoskinson9jenevelle10v5__proofs37drop__graph__admissible__rw__feedback() {
  return _M0FP39hoskinson9jenevelle10v5__proofs17graph__admissible(true, 1, 1, true, true, true, true, true, 0, 1, 2, 3, 4, true, true, true, true);
}
function _M0FP39hoskinson9jenevelle10v5__proofs43drop__graph__admissible__stale__target__gen() {
  return _M0FP39hoskinson9jenevelle10v5__proofs17graph__admissible(true, 2, 1, true, true, true, true, true, 0, 1, 2, 3, 4, true, true, true, false);
}
function _M0FP39hoskinson9jenevelle10v5__proofs45drop__graph__admissible__unsupported__profile() {
  return _M0FP39hoskinson9jenevelle10v5__proofs17graph__admissible(false, 1, 1, true, true, true, true, true, 0, 1, 2, 3, 4, true, true, true, false);
}
function _M0FP39hoskinson9jenevelle10v5__proofs24capture__identity__equal(lhs_asset_id, lhs_profile_id, lhs_fixture_id, lhs_clip_id, lhs_sample_num, lhs_sample_den, lhs_scene_setup_id, lhs_color_profile_id, rhs_asset_id, rhs_profile_id, rhs_fixture_id, rhs_clip_id, rhs_sample_num, rhs_sample_den, rhs_scene_setup_id, rhs_color_profile_id) {
  return lhs_asset_id >= 1 && (lhs_profile_id >= 1 && (lhs_fixture_id >= 1 && (lhs_clip_id >= 0 && (lhs_sample_num >= 0 && (lhs_sample_den >= 1 && (lhs_scene_setup_id >= 1 && (lhs_color_profile_id >= 1 && (lhs_asset_id === rhs_asset_id && (lhs_profile_id === rhs_profile_id && (lhs_fixture_id === rhs_fixture_id && (lhs_clip_id === rhs_clip_id && (lhs_sample_num === rhs_sample_num && (lhs_sample_den === rhs_sample_den && (lhs_scene_setup_id === rhs_scene_setup_id && lhs_color_profile_id === rhs_color_profile_id))))))))))))));
}
function _M0FP39hoskinson9jenevelle10v5__proofs39wit__capture__identity__equal__positive() {
  return _M0FP39hoskinson9jenevelle10v5__proofs24capture__identity__equal(101, 201, 301, 1, 12, 24, 401, 501, 101, 201, 301, 1, 12, 24, 401, 501);
}
function _M0FP39hoskinson9jenevelle10v5__proofs36drop__capture__identity__equal__clip() {
  return _M0FP39hoskinson9jenevelle10v5__proofs24capture__identity__equal(101, 201, 301, 1, 12, 24, 401, 501, 101, 201, 301, 2, 12, 24, 401, 501);
}
function _M0FP39hoskinson9jenevelle10v5__proofs38drop__capture__identity__equal__sample() {
  return _M0FP39hoskinson9jenevelle10v5__proofs24capture__identity__equal(101, 201, 301, 1, 12, 24, 401, 501, 101, 201, 301, 1, 13, 24, 401, 501);
}
function _M0FP39hoskinson9jenevelle10v5__proofs45drop__capture__identity__equal__asset__digest() {
  return _M0FP39hoskinson9jenevelle10v5__proofs24capture__identity__equal(101, 201, 301, 1, 12, 24, 401, 501, 102, 201, 301, 1, 12, 24, 401, 501);
}
function _M0FP39hoskinson9jenevelle10v5__proofs46drop__capture__identity__equal__color__profile() {
  return _M0FP39hoskinson9jenevelle10v5__proofs24capture__identity__equal(101, 201, 301, 1, 12, 24, 401, 501, 101, 201, 301, 1, 12, 24, 401, 502);
}
function _M0FP39hoskinson9jenevelle10v5__proofs32wit__generation__equal__positive() {
  return true && true;
}
function _M0FP39hoskinson9jenevelle10v5__proofs34drop__generation__equal__preceding() {
  return true && false;
}
function _M0FP39hoskinson9jenevelle10v5__proofs21can__attach__evidence(candidate_tree_id, receipt_tree_id, expected_scope, receipt_scope, observed_verdict, claimed_verdict, observed_tier, claimed_tier) {
  return candidate_tree_id >= 1 && (receipt_tree_id === candidate_tree_id && (expected_scope >= 1 && (expected_scope <= 3 && (receipt_scope === expected_scope && (observed_verdict >= 0 && (observed_verdict <= 9 && (claimed_verdict === observed_verdict && (observed_tier >= 0 && (observed_tier <= 3 && (claimed_tier >= 0 && (claimed_tier <= observed_tier && (claimed_verdict !== 0 || observed_tier >= 2))))))))))));
}
function _M0FP39hoskinson9jenevelle10v5__proofs36wit__can__attach__evidence__positive() {
  return _M0FP39hoskinson9jenevelle10v5__proofs21can__attach__evidence(1001, 1001, 1, 1, 1, 1, 1, 1);
}
function _M0FP39hoskinson9jenevelle10v5__proofs33drop__can__attach__evidence__tree() {
  return _M0FP39hoskinson9jenevelle10v5__proofs21can__attach__evidence(1001, 1002, 1, 1, 1, 1, 1, 1);
}
function _M0FP39hoskinson9jenevelle10v5__proofs42drop__can__attach__evidence__tier__upgrade() {
  return _M0FP39hoskinson9jenevelle10v5__proofs21can__attach__evidence(1001, 1001, 1, 1, 1, 1, 1, 3);
}
function _M0FP39hoskinson9jenevelle10v5__proofs34drop__can__attach__evidence__scope() {
  return _M0FP39hoskinson9jenevelle10v5__proofs21can__attach__evidence(1001, 1001, 2, 1, 1, 1, 1, 1);
}
function _M0FP39hoskinson9jenevelle10v5__proofs45drop__can__attach__evidence__verdict__upgrade() {
  return _M0FP39hoskinson9jenevelle10v5__proofs21can__attach__evidence(1001, 1001, 1, 1, 6, 1, 1, 1);
}
function _M0FPC14math13math__pow__js(_tmp, _tmp$2) {
  return Math.pow(_tmp, _tmp$2);
}
function _M0FPC14math3pow(base, exponent) {
  if (base === 1) {
    return 1;
  }
  if (base === -1 && (exponent === _M0FPC16double8infinity || exponent === _M0FPC16double13neg__infinity)) {
    return 1;
  }
  return _M0FPC14math13math__pow__js(base, exponent);
}
function _M0MP39hoskinson9jenevelle10v5__postfx10LinearRgba3new(r, g, b, a) {
  return new _M0TP39hoskinson9jenevelle10v5__postfx10LinearRgba(r, g, b, a);
}
function _M0FP39hoskinson9jenevelle10v5__postfx7clamp01(x) {
  return x < 0 ? 0 : x > 1 ? 1 : x;
}
function _M0FP39hoskinson9jenevelle10v5__postfx25linear__to__srgb__channel(c) {
  const v = _M0FP39hoskinson9jenevelle10v5__postfx7clamp01(c);
  return v <= 0.0031308 ? v * 12.92 : _M0FP39hoskinson9jenevelle10v5__postfx7clamp01(1.055 * _M0FPC14math3pow(v, 0.41666) - 0.055);
}
function _M0FP39hoskinson9jenevelle10v5__postfx16quantize__unorm8(c) {
  const scaled = _M0FP39hoskinson9jenevelle10v5__postfx7clamp01(c) * 255 + 0.5;
  const q = _M0MPC16double6Double7to__int(scaled);
  return q < 0 ? 0 : q > 255 ? 255 : q;
}
function _M0FP39hoskinson9jenevelle3idb26sha256__compress__schedule(state, w) {
  let _tmp = 16;
  while (true) {
    const i = _tmp;
    if (i < 64) {
      const _tmp$2 = i - 15 | 0;
      const w15 = _tmp$2 >>> 0 < w.length ? w[_tmp$2] : $oob();
      const _tmp$3 = i - 2 | 0;
      const w2 = _tmp$3 >>> 0 < w.length ? w[_tmp$3] : $oob();
      const s0 = (w15 >>> 7 | w15 << 25) ^ (w15 >>> 18 | w15 << 14) ^ (w15 >>> 3 | 0);
      const s1 = (w2 >>> 17 | w2 << 15) ^ (w2 >>> 19 | w2 << 13) ^ (w2 >>> 10 | 0);
      const _tmp$4 = i - 16 | 0;
      const _tmp$5 = ((_tmp$4 >>> 0 < w.length ? w[_tmp$4] : $oob()) >>> 0) + (s0 >>> 0) | 0;
      const _tmp$6 = i - 7 | 0;
      if (i >>> 0 < w.length) {
        w[i] = (((_tmp$5 >>> 0) + ((_tmp$6 >>> 0 < w.length ? w[_tmp$6] : $oob()) >>> 0) | 0) >>> 0) + (s1 >>> 0) | 0;
      } else {
        $oob();
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  let a = 0 >>> 0 < state.length ? state[0] : $oob();
  let b = 1 >>> 0 < state.length ? state[1] : $oob();
  let c = 2 >>> 0 < state.length ? state[2] : $oob();
  let d = 3 >>> 0 < state.length ? state[3] : $oob();
  let e = 4 >>> 0 < state.length ? state[4] : $oob();
  let f = 5 >>> 0 < state.length ? state[5] : $oob();
  let g = 6 >>> 0 < state.length ? state[6] : $oob();
  let h = 7 >>> 0 < state.length ? state[7] : $oob();
  let _tmp$2 = 0;
  while (true) {
    const i = _tmp$2;
    if (i < 64) {
      const _p = e;
      const _tmp$3 = _p >>> 6 | _p << 26;
      const _p$2 = e;
      const _tmp$4 = _tmp$3 ^ (_p$2 >>> 11 | _p$2 << 21);
      const _p$3 = e;
      const s1 = _tmp$4 ^ (_p$3 >>> 25 | _p$3 << 7);
      const ch = e & f ^ ~e & g;
      const temp1 = (((((((h >>> 0) + (s1 >>> 0) | 0) >>> 0) + (ch >>> 0) | 0) >>> 0) + ((i >>> 0 < _M0FP39hoskinson9jenevelle3idb9sha256__k.length ? _M0FP39hoskinson9jenevelle3idb9sha256__k[i] : $oob()) >>> 0) | 0) >>> 0) + ((i >>> 0 < w.length ? w[i] : $oob()) >>> 0) | 0;
      const _p$4 = a;
      const _tmp$5 = _p$4 >>> 2 | _p$4 << 30;
      const _p$5 = a;
      const _tmp$6 = _tmp$5 ^ (_p$5 >>> 13 | _p$5 << 19);
      const _p$6 = a;
      const s0 = _tmp$6 ^ (_p$6 >>> 22 | _p$6 << 10);
      const maj = a & b ^ a & c ^ b & c;
      const temp2 = (s0 >>> 0) + (maj >>> 0) | 0;
      h = g;
      g = f;
      f = e;
      e = (d >>> 0) + (temp1 >>> 0) | 0;
      d = c;
      c = b;
      b = a;
      a = (temp1 >>> 0) + (temp2 >>> 0) | 0;
      _tmp$2 = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  if (0 >>> 0 < state.length) {
    state[0] = ((0 >>> 0 < state.length ? state[0] : $oob()) >>> 0) + (a >>> 0) | 0;
  } else {
    $oob();
  }
  if (1 >>> 0 < state.length) {
    state[1] = ((1 >>> 0 < state.length ? state[1] : $oob()) >>> 0) + (b >>> 0) | 0;
  } else {
    $oob();
  }
  if (2 >>> 0 < state.length) {
    state[2] = ((2 >>> 0 < state.length ? state[2] : $oob()) >>> 0) + (c >>> 0) | 0;
  } else {
    $oob();
  }
  if (3 >>> 0 < state.length) {
    state[3] = ((3 >>> 0 < state.length ? state[3] : $oob()) >>> 0) + (d >>> 0) | 0;
  } else {
    $oob();
  }
  if (4 >>> 0 < state.length) {
    state[4] = ((4 >>> 0 < state.length ? state[4] : $oob()) >>> 0) + (e >>> 0) | 0;
  } else {
    $oob();
  }
  if (5 >>> 0 < state.length) {
    state[5] = ((5 >>> 0 < state.length ? state[5] : $oob()) >>> 0) + (f >>> 0) | 0;
  } else {
    $oob();
  }
  if (6 >>> 0 < state.length) {
    state[6] = ((6 >>> 0 < state.length ? state[6] : $oob()) >>> 0) + (g >>> 0) | 0;
  } else {
    $oob();
  }
  if (7 >>> 0 < state.length) {
    state[7] = ((7 >>> 0 < state.length ? state[7] : $oob()) >>> 0) + (h >>> 0) | 0;
  } else {
    $oob();
  }
}
function _M0FP39hoskinson9jenevelle3idb23sha256__compress__block(state, w, block_bytes, offset) {
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < 16) {
      const j = offset + (Math.imul(i, 4) | 0) | 0;
      const b0 = (j >>> 0 < block_bytes.length ? block_bytes[j] : $oob()) & 255;
      const _tmp$2 = j + 1 | 0;
      const b1 = (_tmp$2 >>> 0 < block_bytes.length ? block_bytes[_tmp$2] : $oob()) & 255;
      const _tmp$3 = j + 2 | 0;
      const b2 = (_tmp$3 >>> 0 < block_bytes.length ? block_bytes[_tmp$3] : $oob()) & 255;
      const _tmp$4 = j + 3 | 0;
      const b3 = (_tmp$4 >>> 0 < block_bytes.length ? block_bytes[_tmp$4] : $oob()) & 255;
      if (i >>> 0 < w.length) {
        w[i] = b0 << 24 | b1 << 16 | b2 << 8 | b3;
      } else {
        $oob();
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  _M0FP39hoskinson9jenevelle3idb26sha256__compress__schedule(state, w);
}
function _M0FP39hoskinson9jenevelle3idb30sha256__compress__bytes__slice(state, w, data, offset) {
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < 16) {
      const j = offset + (Math.imul(i, 4) | 0) | 0;
      const b0 = (j >>> 0 < data.length ? data[j] : $oob()) & 255;
      const _tmp$2 = j + 1 | 0;
      const b1 = (_tmp$2 >>> 0 < data.length ? data[_tmp$2] : $oob()) & 255;
      const _tmp$3 = j + 2 | 0;
      const b2 = (_tmp$3 >>> 0 < data.length ? data[_tmp$3] : $oob()) & 255;
      const _tmp$4 = j + 3 | 0;
      const b3 = (_tmp$4 >>> 0 < data.length ? data[_tmp$4] : $oob()) & 255;
      if (i >>> 0 < w.length) {
        w[i] = b0 << 24 | b1 << 16 | b2 << 8 | b3;
      } else {
        $oob();
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  _M0FP39hoskinson9jenevelle3idb26sha256__compress__schedule(state, w);
}
function _M0FP39hoskinson9jenevelle3idb20sha256__bytes__range(data, start, end) {
  const state = [1779033703, -1150833019, 1013904242, -1521486534, 1359893119, -1694144372, 528734635, 1541459225];
  const w = $make_array_len_and_init(64, 0);
  const safe_start = start < 0 ? 0 : start > data.length ? data.length : start;
  const safe_end = end < safe_start ? safe_start : end > data.length ? data.length : end;
  const total_len = safe_end - safe_start | 0;
  let pos = safe_start;
  while (true) {
    if ((pos + 64 | 0) <= safe_end) {
      _M0FP39hoskinson9jenevelle3idb30sha256__compress__bytes__slice(state, w, data, pos);
      pos = pos + 64 | 0;
      continue;
    } else {
      break;
    }
  }
  const rem = safe_end - pos | 0;
  const pad_len = rem < 56 ? 64 : 128;
  const tail = $makebytes(pad_len, 0);
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < rem) {
      const _tmp$2 = pos + i | 0;
      if (i >>> 0 < tail.length) {
        tail[i] = _tmp$2 >>> 0 < data.length ? data[_tmp$2] : $oob();
      } else {
        $oob();
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  if (rem >>> 0 < tail.length) {
    tail[rem] = 128;
  } else {
    $oob();
  }
  const bit_len = BigInt.asUintN(64, BigInt.asUintN(64, BigInt(total_len)) << BigInt(3 & 63));
  const len_off = pad_len - 8 | 0;
  if (len_off >>> 0 < tail.length) {
    tail[len_off] = (Number(BigInt.asIntN(32, BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, bit_len) >> BigInt(56 & 63)) & 255n))) | 0) & 255;
  } else {
    $oob();
  }
  const _tmp$2 = len_off + 1 | 0;
  if (_tmp$2 >>> 0 < tail.length) {
    tail[_tmp$2] = (Number(BigInt.asIntN(32, BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, bit_len) >> BigInt(48 & 63)) & 255n))) | 0) & 255;
  } else {
    $oob();
  }
  const _tmp$3 = len_off + 2 | 0;
  if (_tmp$3 >>> 0 < tail.length) {
    tail[_tmp$3] = (Number(BigInt.asIntN(32, BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, bit_len) >> BigInt(40 & 63)) & 255n))) | 0) & 255;
  } else {
    $oob();
  }
  const _tmp$4 = len_off + 3 | 0;
  if (_tmp$4 >>> 0 < tail.length) {
    tail[_tmp$4] = (Number(BigInt.asIntN(32, BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, bit_len) >> BigInt(32 & 63)) & 255n))) | 0) & 255;
  } else {
    $oob();
  }
  const _tmp$5 = len_off + 4 | 0;
  if (_tmp$5 >>> 0 < tail.length) {
    tail[_tmp$5] = (Number(BigInt.asIntN(32, BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, bit_len) >> BigInt(24 & 63)) & 255n))) | 0) & 255;
  } else {
    $oob();
  }
  const _tmp$6 = len_off + 5 | 0;
  if (_tmp$6 >>> 0 < tail.length) {
    tail[_tmp$6] = (Number(BigInt.asIntN(32, BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, bit_len) >> BigInt(16 & 63)) & 255n))) | 0) & 255;
  } else {
    $oob();
  }
  const _tmp$7 = len_off + 6 | 0;
  if (_tmp$7 >>> 0 < tail.length) {
    tail[_tmp$7] = (Number(BigInt.asIntN(32, BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, bit_len) >> BigInt(8 & 63)) & 255n))) | 0) & 255;
  } else {
    $oob();
  }
  const _tmp$8 = len_off + 7 | 0;
  if (_tmp$8 >>> 0 < tail.length) {
    tail[_tmp$8] = (Number(BigInt.asIntN(32, BigInt.asUintN(64, bit_len & 255n))) | 0) & 255;
  } else {
    $oob();
  }
  _M0FP39hoskinson9jenevelle3idb23sha256__compress__block(state, w, tail, 0);
  if (pad_len === 128) {
    _M0FP39hoskinson9jenevelle3idb23sha256__compress__block(state, w, tail, 64);
  }
  const out = _M0MPB13StringBuilder21StringBuilder_2einner(64);
  let _tmp$9 = 0;
  while (true) {
    const i = _tmp$9;
    if (i < 8) {
      const word = i >>> 0 < state.length ? state[i] : $oob();
      let shift = 28;
      while (true) {
        if (shift >= 0) {
          const nib = word >>> shift & 15;
          if (nib < 0 || nib >= _M0FP39hoskinson9jenevelle3idb19sha256__hex__digits.len) {
            $panic();
          }
          const _p = _M0FP39hoskinson9jenevelle3idb19sha256__hex__digits.buf[nib];
          out.val = `${out.val}${_p}`;
          shift = shift - 4 | 0;
          continue;
        } else {
          break;
        }
      }
      _tmp$9 = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return out.val;
}
function _M0FP39hoskinson9jenevelle3idb13sha256__bytes(data) {
  return _M0FP39hoskinson9jenevelle3idb20sha256__bytes__range(data, 0, data.length);
}
function _M0FP39hoskinson9jenevelle3idb23string__to__utf8__bytes(s) {
  const len = s.length;
  const buf = new _M0TPB5ArrayGyE(new Uint8Array([]), 0);
  let i = 0;
  while (true) {
    if (i < len) {
      const _tmp = i;
      const cu = _tmp >>> 0 < s.length ? s.charCodeAt(_tmp) : $oob();
      if (cu < 128) {
        _M0MPC15array5Array4pushGyE(buf, cu & 255);
        i = i + 1 | 0;
      } else {
        if (cu < 2048) {
          _M0MPC15array5Array4pushGyE(buf, (192 | cu >> 6) & 255);
          _M0MPC15array5Array4pushGyE(buf, (128 | cu & 63) & 255);
          i = i + 1 | 0;
        } else {
          if (cu >= 55296 && (cu <= 56319 && (i + 1 | 0) < len)) {
            const _tmp$2 = i + 1 | 0;
            const lo = _tmp$2 >>> 0 < s.length ? s.charCodeAt(_tmp$2) : $oob();
            if (lo >= 56320 && lo <= 57343) {
              const cp = 65536 + (cu - 55296 << 10 | (lo - 56320 | 0)) | 0;
              _M0MPC15array5Array4pushGyE(buf, (240 | cp >> 18) & 255);
              _M0MPC15array5Array4pushGyE(buf, (128 | cp >> 12 & 63) & 255);
              _M0MPC15array5Array4pushGyE(buf, (128 | cp >> 6 & 63) & 255);
              _M0MPC15array5Array4pushGyE(buf, (128 | cp & 63) & 255);
              i = i + 2 | 0;
            } else {
              _M0MPC15array5Array4pushGyE(buf, (224 | cu >> 12) & 255);
              _M0MPC15array5Array4pushGyE(buf, (128 | cu >> 6 & 63) & 255);
              _M0MPC15array5Array4pushGyE(buf, (128 | cu & 63) & 255);
              i = i + 1 | 0;
            }
          } else {
            _M0MPC15array5Array4pushGyE(buf, (224 | cu >> 12) & 255);
            _M0MPC15array5Array4pushGyE(buf, (128 | cu >> 6 & 63) & 255);
            _M0MPC15array5Array4pushGyE(buf, (128 | cu & 63) & 255);
            i = i + 1 | 0;
          }
        }
      }
      continue;
    } else {
      break;
    }
  }
  return _M0MPC15bytes5Bytes11from__array(new _M0TPB9ArrayViewGyE(buf.buf, 0, buf.len));
}
function _M0FP39hoskinson9jenevelle3idb14sha256__string(s) {
  return _M0FP39hoskinson9jenevelle3idb13sha256__bytes(_M0FP39hoskinson9jenevelle3idb23string__to__utf8__bytes(s));
}
function _M0FP39hoskinson9jenevelle10v5__shader31portable__webgpu__stage__limits() {
  return new _M0TP39hoskinson9jenevelle10v5__shader19ObservedStageLimits(0, _M0FP39hoskinson9jenevelle10v5__shader31portable__webgpu__stage__limitsN6constrS1642, _M0FP39hoskinson9jenevelle10v5__shader31portable__webgpu__stage__limitsN6constrS1643, undefined, "MAX_TEXTURE_IMAGE_UNITS is a WebGL2-only parameter unavailable in WebGPU");
}
function _M0FP39hoskinson9jenevelle10v5__shader31portable__webgl2__stage__limits() {
  return new _M0TP39hoskinson9jenevelle10v5__shader19ObservedStageLimits(1, undefined, undefined, _M0FP39hoskinson9jenevelle10v5__shader31portable__webgl2__stage__limitsN6constrS1644, "maxSampledTexturesPerShaderStage and maxSamplersPerShaderStage are WebGPU-only limits unavailable in WebGL2");
}
function _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limits(limits) {
  if (limits.null_reason.length === 0) {
    return _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS1646;
  }
  const _bind$2 = limits.backend;
  if (_bind$2 === 0) {
    const _bind$3 = limits.gl_max_texture_image_units;
    if (_bind$3 === undefined) {
    } else {
      return _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS1648;
    }
    _L: {
      const _bind$4 = limits.max_sampled_textures_per_shader_stage;
      const _bind$5 = limits.max_samplers_per_shader_stage;
      if (_bind$4 === undefined) {
        break _L;
      } else {
        const _Some = _bind$4;
        const _tex_lim = _Some;
        if (_bind$5 === undefined) {
          break _L;
        } else {
          const _Some$2 = _bind$5;
          const _samp_lim = _Some$2;
          if (_tex_lim < 16) {
            return new _M0DTPB6ResultGUiiERP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError29ObservedLimitBelowPortableCap("maxSampledTexturesPerShaderStage", _tex_lim, 16));
          }
          if (_samp_lim < 16) {
            return new _M0DTPB6ResultGUiiERP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError29ObservedLimitBelowPortableCap("maxSamplersPerShaderStage", _samp_lim, 16));
          }
          return _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS1652;
        }
      }
    }
    return _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS1650;
  } else {
    _L: {
      _L$2: {
        const _bind$3 = limits.max_sampled_textures_per_shader_stage;
        if (_bind$3 === undefined) {
          const _bind$4 = limits.max_samplers_per_shader_stage;
          if (_bind$4 === undefined) {
          } else {
            break _L$2;
          }
        } else {
          break _L$2;
        }
        break _L;
      }
      return _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS1654;
    }
    const _bind$3 = limits.gl_max_texture_image_units;
    if (_bind$3 === undefined) {
      return _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS1658;
    } else {
      const _Some = _bind$3;
      const _gl_lim = _Some;
      if (_gl_lim < 16) {
        return new _M0DTPB6ResultGUiiERP39hoskinson9jenevelle10v5__shader15UnitBudgetErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader15UnitBudgetError29ObservedLimitBelowPortableCap("MAX_TEXTURE_IMAGE_UNITS", _gl_lim, 16));
      }
      return _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limitsN6constrS1656;
    }
  }
}
function _M0FP39hoskinson9jenevelle10v5__shader19sha256__string__hex(text) {
  return _M0FP39hoskinson9jenevelle3idb14sha256__string(text);
}
function _M0FP39hoskinson9jenevelle10v5__shader18double__is__finite(x) {
  return !(x !== x || (x > _M0FPB18double__max__value || x < _M0FPB18double__min__value));
}
function _M0FP39hoskinson9jenevelle10v5__shader28canonical__f32__from__double(field, v) {
  if (!_M0FP39hoskinson9jenevelle10v5__shader18double__is__finite(v)) {
    return new _M0DTPB6ResultGfRP39hoskinson9jenevelle10v5__shader8AbiErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader8AbiError14NonFiniteFloat(field));
  }
  const f = Math.fround(v);
  if (!(f >= _M0FPC15float10min__value && f <= _M0FPC15float10max__value)) {
    return new _M0DTPB6ResultGfRP39hoskinson9jenevelle10v5__shader8AbiErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__shader8AbiError14NonFiniteFloat(field));
  }
  const norm = f === Math.fround(0) ? Math.fround(0) : f;
  return new _M0DTPB6ResultGfRP39hoskinson9jenevelle10v5__shader8AbiErrorE2Ok(norm);
}
function _M0IP39hoskinson9jenevelle10v5__render13EvidenceScopePB2Eq5equal(_x_371, _x_372) {
  switch (_x_371) {
    case 0: {
      if (_x_372 === 0) {
        return true;
      } else {
        return false;
      }
    }
    case 1: {
      if (_x_372 === 1) {
        return true;
      } else {
        return false;
      }
    }
    default: {
      if (_x_372 === 2) {
        return true;
      } else {
        return false;
      }
    }
  }
}
function _M0IP39hoskinson9jenevelle10v5__render15EvidenceVerdictPB2Eq5equal(_x_365, _x_366) {
  switch (_x_365) {
    case 0: {
      if (_x_366 === 0) {
        return true;
      } else {
        return false;
      }
    }
    case 1: {
      if (_x_366 === 1) {
        return true;
      } else {
        return false;
      }
    }
    case 2: {
      if (_x_366 === 2) {
        return true;
      } else {
        return false;
      }
    }
    case 3: {
      if (_x_366 === 3) {
        return true;
      } else {
        return false;
      }
    }
    case 4: {
      if (_x_366 === 4) {
        return true;
      } else {
        return false;
      }
    }
    case 5: {
      if (_x_366 === 5) {
        return true;
      } else {
        return false;
      }
    }
    case 6: {
      if (_x_366 === 6) {
        return true;
      } else {
        return false;
      }
    }
    case 7: {
      if (_x_366 === 7) {
        return true;
      } else {
        return false;
      }
    }
    case 8: {
      if (_x_366 === 8) {
        return true;
      } else {
        return false;
      }
    }
    default: {
      if (_x_366 === 9) {
        return true;
      } else {
        return false;
      }
    }
  }
}
function _M0IP39hoskinson9jenevelle10v5__render21BackendExecutionClassPB2Eq5equal(_x_305, _x_306) {
  switch (_x_305) {
    case 0: {
      if (_x_306 === 0) {
        return true;
      } else {
        return false;
      }
    }
    case 1: {
      if (_x_306 === 1) {
        return true;
      } else {
        return false;
      }
    }
    case 2: {
      if (_x_306 === 2) {
        return true;
      } else {
        return false;
      }
    }
    case 3: {
      if (_x_306 === 3) {
        return true;
      } else {
        return false;
      }
    }
    case 4: {
      if (_x_306 === 4) {
        return true;
      } else {
        return false;
      }
    }
    default: {
      if (_x_306 === 5) {
        return true;
      } else {
        return false;
      }
    }
  }
}
function _M0MP39hoskinson9jenevelle10v5__render12EvidenceTier4rank(self) {
  switch (self) {
    case 0: {
      return 0;
    }
    case 1: {
      return 1;
    }
    case 2: {
      return 2;
    }
    default: {
      return 3;
    }
  }
}
function _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parse(raw) {
  switch (raw) {
    case "proved": {
      return _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS1688;
    }
    case "passed": {
      return _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS1689;
    }
    case "failed": {
      return _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS1690;
    }
    case "disproved": {
      return _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS1691;
    }
    case "counterexample": {
      return _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS1692;
    }
    case "timeout": {
      return _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS1693;
    }
    case "unknown": {
      return _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS1694;
    }
    case "unsupported": {
      return _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS1695;
    }
    case "cancelled": {
      return _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS1696;
    }
    case "tool-error": {
      return _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parseN6constrS1697;
    }
    default: {
      return undefined;
    }
  }
}
function _M0MP39hoskinson9jenevelle10v5__render21BackendExecutionClass5label(self) {
  switch (self) {
    case 0: {
      return "hardware_webgpu";
    }
    case 1: {
      return "software_webgpu";
    }
    case 2: {
      return "webgl2_fallback";
    }
    case 3: {
      return "static_checkpoint";
    }
    case 4: {
      return "unknown";
    }
    default: {
      return "unsupported";
    }
  }
}
function _M0FP39hoskinson9jenevelle10v5__render28classify__backend__execution(obs) {
  if (obs.adapter_present) {
    if (obs.known_software_renderer) {
      return 1;
    }
    const _bind$2 = obs.is_fallback_adapter;
    if (_bind$2 === -1) {
      return 4;
    } else {
      const _Some = _bind$2;
      const _x = _Some;
      if (_x === true) {
        return 1;
      } else {
        if (obs.vendor.length > 0 && (obs.architecture.length > 0 && (obs.native_submit_verified && obs.host_graphics_corroborated))) {
          return 0;
        }
        if (obs.webgl2_live) {
          return 2;
        }
        return 4;
      }
    }
  }
  if (obs.webgl2_live) {
    return 2;
  }
  if (obs.static_checkpoint_rendered) {
    return 3;
  }
  return 5;
}
function _M0FP39hoskinson9jenevelle10v5__render22is__lower__hex__string(s, exact_len) {
  if (s.length !== exact_len) {
    return false;
  }
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < s.length) {
      const cu = i >>> 0 < s.length ? s.charCodeAt(i) : $oob();
      const is_digit = cu >= 48 && cu <= 57;
      const is_hex = cu >= 97 && cu <= 102;
      if (!is_digit && !is_hex) {
        return false;
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return true;
}
function _M0FP39hoskinson9jenevelle10v5__render22is__valid__sha256__hex(s) {
  return _M0FP39hoskinson9jenevelle10v5__render22is__lower__hex__string(s, 64);
}
function _M0FP39hoskinson9jenevelle10v5__render25is__valid__git__tree__hex(s) {
  return _M0FP39hoskinson9jenevelle10v5__render22is__lower__hex__string(s, 40) || _M0FP39hoskinson9jenevelle10v5__render22is__lower__hex__string(s, 64);
}
function _M0FP39hoskinson9jenevelle10v5__render22validate__frame__input(frame) {
  if (!_M0FP39hoskinson9jenevelle10v5__render25is__valid__git__tree__hex(frame.tree)) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render10FrameInputRP39hoskinson9jenevelle10v5__render20FrameValidationErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError11InvalidTree(frame.tree));
  }
  if (!_M0FP39hoskinson9jenevelle10v5__render22is__valid__sha256__hex(frame.scene_revision)) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render10FrameInputRP39hoskinson9jenevelle10v5__render20FrameValidationErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError26InvalidSceneRevisionDigest(frame.scene_revision));
  }
  if (!_M0FP39hoskinson9jenevelle10v5__render22is__valid__sha256__hex(frame.artifact_sha256)) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render10FrameInputRP39hoskinson9jenevelle10v5__render20FrameValidationErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError21InvalidArtifactDigest(frame.artifact_sha256));
  }
  if (frame.clip.length === 0) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render10FrameInputRP39hoskinson9jenevelle10v5__render20FrameValidationErrorE3Err(_M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError9EmptyClip__);
  }
  const _p = frame.rational_sample;
  if (!(_p.num >= 0 && _p.den > 0)) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render10FrameInputRP39hoskinson9jenevelle10v5__render20FrameValidationErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError21InvalidRationalSample(frame.rational_sample.num, frame.rational_sample.den));
  }
  if (frame.scene_ticket < 0) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render10FrameInputRP39hoskinson9jenevelle10v5__render20FrameValidationErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError19NegativeSceneTicket(frame.scene_ticket));
  }
  if (frame.renderer_generation < 0) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render10FrameInputRP39hoskinson9jenevelle10v5__render20FrameValidationErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError26NegativeRendererGeneration(frame.renderer_generation));
  }
  if (!_M0FP39hoskinson9jenevelle10v5__render22is__valid__sha256__hex(frame.profile_sha256)) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render10FrameInputRP39hoskinson9jenevelle10v5__render20FrameValidationErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render20FrameValidationError20InvalidProfileDigest(frame.profile_sha256));
  }
  return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render10FrameInputRP39hoskinson9jenevelle10v5__render20FrameValidationErrorE2Ok(frame);
}
function _M0MP39hoskinson9jenevelle10v5__render13EvidenceScope4code(self) {
  switch (self) {
    case 0: {
      return 1;
    }
    case 1: {
      return 2;
    }
    default: {
      return 3;
    }
  }
}
function _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict4code(self) {
  switch (self) {
    case 0: {
      return 0;
    }
    case 1: {
      return 1;
    }
    case 2: {
      return 2;
    }
    case 3: {
      return 3;
    }
    case 4: {
      return 4;
    }
    case 5: {
      return 5;
    }
    case 6: {
      return 6;
    }
    case 7: {
      return 7;
    }
    case 8: {
      return 8;
    }
    default: {
      return 9;
    }
  }
}
function _M0FP39hoskinson9jenevelle10v5__render20path__has__traversal(p) {
  if (p.length === 0) {
    return true;
  }
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if ((i + 1 | 0) < p.length) {
      let _tmp$2;
      if ((i >>> 0 < p.length ? p.charCodeAt(i) : $oob()) === 46) {
        const _tmp$3 = i + 1 | 0;
        _tmp$2 = (_tmp$3 >>> 0 < p.length ? p.charCodeAt(_tmp$3) : $oob()) === 46;
      } else {
        _tmp$2 = false;
      }
      if (_tmp$2) {
        return true;
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return false;
}
function _M0FP39hoskinson9jenevelle10v5__render29classify__attachment__refusal(req) {
  let _tmp;
  if (!_M0FP39hoskinson9jenevelle10v5__render25is__valid__git__tree__hex(req.candidate_tree)) {
    _tmp = true;
  } else {
    let _tmp$2;
    if (!_M0FP39hoskinson9jenevelle10v5__render25is__valid__git__tree__hex(req.receipt_tree)) {
      _tmp$2 = true;
    } else {
      const _p = req.candidate_tree;
      const _p$2 = req.receipt_tree;
      _tmp$2 = !(_p === _p$2);
    }
    _tmp = _tmp$2;
  }
  if (_tmp) {
    return "tree_mismatch_or_invalid";
  }
  if (_M0IP016_24default__implPB2Eq10not__equalGRP39hoskinson9jenevelle10v5__render13EvidenceScopeE(req.expected_scope, req.receipt_scope)) {
    return "scope_mismatch";
  }
  if (_M0IP016_24default__implPB2Eq10not__equalGRP39hoskinson9jenevelle10v5__render15EvidenceVerdictE(req.observed_verdict, req.claimed_verdict)) {
    return "verdict_inflation_or_mismatch";
  }
  if (_M0MP39hoskinson9jenevelle10v5__render12EvidenceTier4rank(req.claimed_tier) > _M0MP39hoskinson9jenevelle10v5__render12EvidenceTier4rank(req.observed_tier)) {
    return "evidence_tier_upgrade_forbidden";
  }
  if (_M0IP39hoskinson9jenevelle10v5__render15EvidenceVerdictPB2Eq5equal(req.claimed_verdict, 0) && _M0MP39hoskinson9jenevelle10v5__render12EvidenceTier4rank(req.observed_tier) < 2) {
    return "proved_below_l2_forbidden";
  }
  return "kernel_can_attach_evidence_refused";
}
function _M0FP39hoskinson9jenevelle10v5__render24admit__evidence__receipt(req) {
  if (req.requirement_id.length === 0) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordRP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE3Err(_M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError18EmptyRequirementId__);
  }
  if (req.receipt_path.length === 0 || _M0FP39hoskinson9jenevelle10v5__render20path__has__traversal(req.receipt_path)) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordRP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE3Err(_M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError16EmptyReceiptPath__);
  }
  if (!_M0FP39hoskinson9jenevelle10v5__render22is__valid__sha256__hex(req.receipt_sha256)) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordRP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError20InvalidReceiptSha256(req.receipt_sha256));
  }
  const candidate_tree_id = _M0FP39hoskinson9jenevelle10v5__render25is__valid__git__tree__hex(req.candidate_tree) ? 1 : 0;
  const receipt_tree_id = _M0FP39hoskinson9jenevelle10v5__render25is__valid__git__tree__hex(req.receipt_tree) && req.receipt_tree === req.candidate_tree ? 1 : 2;
  const ok = _M0FP39hoskinson9jenevelle10v5__proofs21can__attach__evidence(candidate_tree_id, receipt_tree_id, _M0MP39hoskinson9jenevelle10v5__render13EvidenceScope4code(req.expected_scope), _M0MP39hoskinson9jenevelle10v5__render13EvidenceScope4code(req.receipt_scope), _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict4code(req.observed_verdict), _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict4code(req.claimed_verdict), _M0MP39hoskinson9jenevelle10v5__render12EvidenceTier4rank(req.observed_tier), _M0MP39hoskinson9jenevelle10v5__render12EvidenceTier4rank(req.claimed_tier));
  if (!ok) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordRP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError23KernelAttachmentRefused(req.requirement_id, _M0FP39hoskinson9jenevelle10v5__render29classify__attachment__refusal(req)));
  }
  return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordRP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE2Ok(new _M0TP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecord(req.requirement_id, req.candidate_tree, req.receipt_scope, req.claimed_verdict, req.claimed_tier, req.receipt_path, req.receipt_sha256));
}
function _M0FP39hoskinson9jenevelle10v5__render34admit__verified__evidence__receipt(item) {
  if (item.request.requirement_id.length === 0 || item.observed_requirement_id.length === 0) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordRP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE3Err(_M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError18EmptyRequirementId__);
  }
  const _p = item.observed_requirement_id;
  const _p$2 = item.request.requirement_id;
  if (!(_p === _p$2)) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordRP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError21RequirementIdMismatch(item.request.requirement_id, item.observed_requirement_id));
  }
  if (item.expected_receipt_path.length === 0 || _M0FP39hoskinson9jenevelle10v5__render20path__has__traversal(item.expected_receipt_path)) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordRP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE3Err(_M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError16EmptyReceiptPath__);
  }
  const _p$3 = item.request.receipt_path;
  const _p$4 = item.expected_receipt_path;
  if (!(_p$3 === _p$4)) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordRP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError19ReceiptPathMismatch(item.expected_receipt_path, item.request.receipt_path));
  }
  if (!_M0FP39hoskinson9jenevelle10v5__render22is__valid__sha256__hex(item.rehashed_receipt_sha256)) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordRP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError20InvalidReceiptSha256(item.rehashed_receipt_sha256));
  }
  if (!_M0FP39hoskinson9jenevelle10v5__render22is__valid__sha256__hex(item.request.receipt_sha256)) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordRP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError20InvalidReceiptSha256(item.request.receipt_sha256));
  }
  const _p$5 = item.request.receipt_sha256;
  const _p$6 = item.rehashed_receipt_sha256;
  if (!(_p$5 === _p$6)) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordRP39hoskinson9jenevelle10v5__render17EvidenceGateErrorE3Err(new _M0DTP39hoskinson9jenevelle10v5__render17EvidenceGateError21ReceiptDigestMismatch(item.request.receipt_sha256, item.rehashed_receipt_sha256));
  }
  return _M0FP39hoskinson9jenevelle10v5__render24admit__evidence__receipt(item.request);
}
function _M0IP39hoskinson9jenevelle12v5__parallax13ParallaxPlanePB2Eq5equal(_x_1130, _x_1131) {
  switch (_x_1130) {
    case 0: {
      if (_x_1131 === 0) {
        return true;
      } else {
        return false;
      }
    }
    case 1: {
      if (_x_1131 === 1) {
        return true;
      } else {
        return false;
      }
    }
    case 2: {
      if (_x_1131 === 2) {
        return true;
      } else {
        return false;
      }
    }
    default: {
      if (_x_1131 === 3) {
        return true;
      } else {
        return false;
      }
    }
  }
}
function _M0IP39hoskinson9jenevelle12v5__parallax11HazeRowModePB2Eq5equal(_x_1110, _x_1111) {
  switch (_x_1110) {
    case 0: {
      if (_x_1111 === 0) {
        return true;
      } else {
        return false;
      }
    }
    case 1: {
      if (_x_1111 === 1) {
        return true;
      } else {
        return false;
      }
    }
    default: {
      if (_x_1111 === 2) {
        return true;
      } else {
        return false;
      }
    }
  }
}
function _M0MP39hoskinson9jenevelle12v5__parallax13ParallaxPlane7ordinal(self) {
  switch (self) {
    case 0: {
      return 0;
    }
    case 1: {
      return 1;
    }
    case 2: {
      return 2;
    }
    default: {
      return 3;
    }
  }
}
function _M0MP39hoskinson9jenevelle12v5__parallax13ParallaxPlane5label(self) {
  switch (self) {
    case 0: {
      return "sky";
    }
    case 1: {
      return "background";
    }
    case 2: {
      return "gameplay";
    }
    default: {
      return "foreground";
    }
  }
}
function _M0MP39hoskinson9jenevelle12v5__parallax11HazeRowMode4code(self) {
  switch (self) {
    case 0: {
      return 0;
    }
    case 1: {
      return 1;
    }
    default: {
      return 2;
    }
  }
}
function _M0MP39hoskinson9jenevelle12v5__parallax15LayerHazeConfig16disabled_2einner(art_height) {
  return new _M0TP39hoskinson9jenevelle12v5__parallax15LayerHazeConfig(0, 0, 0, 0, 0, art_height, art_height, 0, art_height, true);
}
function _M0MP39hoskinson9jenevelle12v5__parallax13ParallaxError4code(self) {
  switch (self.$tag) {
    case 0: {
      return "NON_FINITE_INPUT";
    }
    case 1: {
      return "INVALID_RATIONAL";
    }
    case 2: {
      return "INVALID_ZOOM";
    }
    case 3: {
      return "NON_POSITIVE_GROWTH";
    }
    case 4: {
      return "FOREGROUND_DEPTH_VIOLATION";
    }
    case 5: {
      return "FOREGROUND_MARGIN_NOT_ELEVATED";
    }
    case 6: {
      return "INVALID_DIMENSION";
    }
    case 7: {
      return "NON_DIVIDING_CHUNK_WIDTH";
    }
    case 8: {
      return "AHEAD_BELOW_MINIMUM";
    }
    case 9: {
      return "CAPACITY_EXCEEDED";
    }
    case 10: {
      return "STALE_FRAME_REVISION";
    }
    case 11: {
      return "STALE_RENDERER_GENERATION";
    }
    case 12: {
      return "STALE_VIEWPORT_SNAPSHOT";
    }
    case 13: {
      return "INVALID_FRAME_INPUT";
    }
    case 14: {
      return "INVALID_HAZE_PARAMETER";
    }
    case 15: {
      return "EMPTY_SKY_IMAGE";
    }
    case 16: {
      return "DUPLICATE_LAYER_ID";
    }
    case 17: {
      return "STAGING_ALLOCATION_FAILED";
    }
    case 18: {
      return "SHADER_ABI_VIOLATION";
    }
    default: {
      return "EVIDENCE_GATE_REJECTED";
    }
  }
}
function _M0FP39hoskinson9jenevelle12v5__parallax13push__u32__le(out, v) {
  const _p = v & 255;
  _M0MPC15array5Array4pushGyE(out, _p & 255);
  const _p$2 = v >>> 8 & 255;
  _M0MPC15array5Array4pushGyE(out, _p$2 & 255);
  const _p$3 = v >>> 16 & 255;
  _M0MPC15array5Array4pushGyE(out, _p$3 & 255);
  const _p$4 = v >>> 24 & 255;
  _M0MPC15array5Array4pushGyE(out, _p$4 & 255);
}
function _M0FP39hoskinson9jenevelle12v5__parallax13push__f32__le(out, field, v) {
  const _bind$2 = _M0FP39hoskinson9jenevelle10v5__shader28canonical__f32__from__double(field, v);
  if (_bind$2.$tag === 0) {
    return new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError14NonFiniteInput(field));
  } else {
    const _Ok = _bind$2;
    const _f = _Ok._0;
    _M0FP39hoskinson9jenevelle12v5__parallax13push__u32__le(out, $i32_reinterpret_f32(_f));
    return new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(undefined);
  }
}
function _M0FP39hoskinson9jenevelle12v5__parallax26pack__parallax__layer__ubo(local_x, local_y, draw_w, draw_h, uv_off_x, uv_off_y, uv_scale_x, uv_scale_y, haze_amount, haze_mist, haze_strength, haze_mode, art_top, art_bottom, art_height, repeat_flags) {
  const out = new _M0TPB5ArrayGyE(new Uint8Array([]), 0);
  let vals_buf = [{ _0: "local_x", _1: local_x }, { _0: "local_y", _1: local_y }, { _0: "draw_w", _1: draw_w }, { _0: "draw_h", _1: draw_h }, { _0: "uv_off_x", _1: uv_off_x }, { _0: "uv_off_y", _1: uv_off_y }, { _0: "uv_scale_x", _1: uv_scale_x }, { _0: "uv_scale_y", _1: uv_scale_y }, { _0: "haze_amount", _1: haze_amount }, { _0: "haze_mist", _1: haze_mist }, { _0: "haze_strength", _1: haze_strength }, { _0: "haze_mode", _1: _M0MP39hoskinson9jenevelle12v5__parallax11HazeRowMode4code(haze_mode) + 0 }, { _0: "art_top", _1: art_top + 0 }, { _0: "art_bottom", _1: art_bottom + 0 }, { _0: "art_height", _1: art_height + 0 }, { _0: "repeat_flags", _1: repeat_flags + 0 }];
  let vals_len = 16;
  const _bind$2 = vals_len;
  const _bind$3 = vals_buf;
  let _tmp = 0;
  while (true) {
    const _ = _tmp;
    if (_ < _bind$2) {
      const pair = _bind$3[_];
      const _name = pair._0;
      const _v = pair._1;
      const _bind$4 = _M0FP39hoskinson9jenevelle12v5__parallax13push__f32__le(out, _name, _v);
      if (_bind$4.$tag === 0) {
        const _Err = _bind$4;
        const _e = _Err._0;
        return new _M0DTPB6ResultGzRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
      }
      _tmp = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return new _M0DTPB6ResultGzRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(_M0MPC15bytes5Bytes11from__array(new _M0TPB9ArrayViewGyE(out.buf, 0, out.len)));
}
function _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__program(emitted) {
  const _p = emitted.abi_descriptor_sha256;
  const _p$2 = "3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146";
  if (!(_p === _p$2)) {
    return _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6constrS1774;
  }
  if (emitted.frame_ubo_bytes !== 64 || emitted.layer_ubo_bytes !== 64) {
    return _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6constrS1776;
  }
  if (emitted.layer_ubo_wgsl_group !== 1 || (emitted.layer_ubo_wgsl_binding !== 0 || emitted.layer_ubo_glsl_point !== 4)) {
    return _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6constrS1778;
  }
  if (emitted.texture_count > 16 || emitted.sampler_count > 16) {
    return _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6constrS1780;
  }
  if (_M0MPC16string6String8contains(emitted.fragment_source, _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6recordS1781)) {
    return _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6constrS1783;
  }
  const _bind$2 = emitted.backend;
  if (_bind$2 === 0) {
    if (!_M0MPC16string6String8contains(emitted.vertex_source, _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6recordS1784) || (!_M0MPC16string6String8contains(emitted.fragment_source, _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6recordS1785) || !_M0MPC16string6String8contains(emitted.display_fragment_source, _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6recordS1786))) {
      return _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6constrS1788;
    }
  } else {
    if (!_M0MPC16string6String8contains(emitted.vertex_source, _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6recordS1789) || (!_M0MPC16string6String8contains(emitted.fragment_source, _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6recordS1790) || (!_M0MPC16string6String8contains(emitted.fragment_source, _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6recordS1791) || !_M0MPC16string6String8contains(emitted.display_fragment_source, _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6recordS1792)))) {
      return _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__programN6constrS1794;
    }
  }
  return new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(undefined);
}
function _M0FP39hoskinson9jenevelle12v5__parallax31emit__parallax__shader__program(backend, limits) {
  const _bind$2 = _M0FP39hoskinson9jenevelle10v5__shader33validate__observed__stage__limits(limits);
  if (_bind$2.$tag === 0) {
    return _M0FP39hoskinson9jenevelle12v5__parallax31emit__parallax__shader__programN6constrS1798;
  } else {
    const _Ok = _bind$2;
    const _x = _Ok._0;
    const _max_tex = _x._0;
    const _max_samp = _x._1;
    if (2 > _max_tex || 2 > _max_samp) {
      return _M0FP39hoskinson9jenevelle12v5__parallax31emit__parallax__shader__programN6constrS1800;
    }
  }
  let vs;
  let fs;
  let dvs;
  let dfs;
  _L: {
    if (backend === 0) {
      vs = "// Jenevelle v5 Parallax Layer Vertex Shader (WGSL, linear working space, v5 ABI)\nstruct ParallaxFrameUniforms {\n  viewport_inv : vec4<f32>, // (width, height, 1/width, 1/height)\n  sky_meta : vec4<f32>,     // (sky_lut_height, origin_v_flip, reserved_linear_only, clip_z)\n  reserved0 : vec4<f32>,\n  reserved1 : vec4<f32>,\n};\nstruct ParallaxLayerUniforms {\n  quad_rect_px : vec4<f32>,   // offset 0: (local_x, local_y, draw_w, draw_h)\n  uv_phase_scale : vec4<f32>, // offset 16: (uv_off_x, uv_off_y, uv_scale_x, uv_scale_y)\n  haze_params : vec4<f32>,    // offset 32: (amount, mist, strength, mode_code)\n  bounds_flags : vec4<f32>,   // offset 48: (art_top, art_bottom, art_height, repeat_flags)\n};\n@group(0) @binding(0) var<uniform> u_frame : ParallaxFrameUniforms;\n@group(1) @binding(0) var<uniform> u_layer : ParallaxLayerUniforms;\nstruct VsOut {\n  @builtin(position) pos : vec4<f32>,\n  @location(0) local_uv : vec2<f32>,\n  @location(1) screen_px : vec2<f32>,\n};\n@vertex\nfn vs_main(@builtin(vertex_index) vid : u32) -> VsOut {\n  var corners = array<vec2<f32>, 6>(\n    vec2<f32>(0.0, 0.0), vec2<f32>(1.0, 0.0), vec2<f32>(0.0, 1.0),\n    vec2<f32>(0.0, 1.0), vec2<f32>(1.0, 0.0), vec2<f32>(1.0, 1.0)\n  );\n  let c = corners[vid];\n  let px = u_layer.quad_rect_px.xy + c * u_layer.quad_rect_px.zw;\n  let ndc_x = (px.x * u_frame.viewport_inv.z) * 2.0 - 1.0;\n  let ndc_y = 1.0 - (px.y * u_frame.viewport_inv.w) * 2.0;\n  var out : VsOut;\n  out.pos = vec4<f32>(ndc_x, ndc_y, u_frame.sky_meta.w, 1.0);\n  out.local_uv = c;\n  out.screen_px = px;\n  return out;\n}";
      fs = "// Jenevelle v5 Parallax Layer Fragment Shader (WGSL, strictly linear premultiplied output)\nstruct ParallaxFrameUniforms {\n  viewport_inv : vec4<f32>,\n  sky_meta : vec4<f32>,\n  reserved0 : vec4<f32>,\n  reserved1 : vec4<f32>,\n};\nstruct ParallaxLayerUniforms {\n  quad_rect_px : vec4<f32>,\n  uv_phase_scale : vec4<f32>,\n  haze_params : vec4<f32>,\n  bounds_flags : vec4<f32>,\n};\n@group(0) @binding(0) var<uniform> u_frame : ParallaxFrameUniforms;\n@group(1) @binding(0) var<uniform> u_layer : ParallaxLayerUniforms;\n@group(2) @binding(0) var t_layer : texture_2d<f32>;\n@group(2) @binding(1) var s_nearest : sampler;\n@group(2) @binding(2) var t_sky_lut : texture_2d<f32>;\n@group(2) @binding(3) var s_sky_nearest : sampler;\n@fragment\nfn fs_main(@location(0) local_uv : vec2<f32>, @location(1) screen_px : vec2<f32>) -> @location(0) vec4<f32> {\n  let flags = i32(u_layer.bounds_flags.w + 0.5);\n  var uv = u_layer.uv_phase_scale.xy + local_uv * u_layer.uv_phase_scale.zw;\n  if ((flags & 1) != 0) { uv.x = uv.x - floor(uv.x); }\n  if ((flags & 2) != 0) { uv.y = uv.y - floor(uv.y); }\n  let src = textureSampleLevel(t_layer, s_nearest, uv, 0.0);\n  let mode = i32(u_layer.haze_params.w + 0.5);\n  var rgb = src.rgb;\n  if (mode != 0) {\n    let art_top = u_layer.bounds_flags.x;\n    let art_bottom = max(u_layer.bounds_flags.y, art_top + 1.0);\n    let art_h = max(u_layer.bounds_flags.z, 1.0);\n    let art_row_v = select(clamp(local_uv.y, 0.0, 0.999999), clamp(uv.y, 0.0, 0.999999), (flags & 2) != 0);\n    let art_row = floor(art_row_v * art_h);\n    let y_grad = clamp((art_row + 0.5 - art_top) / (art_bottom - art_top), 0.0, 1.0);\n    let amount = clamp(u_layer.haze_params.x, 0.0, 1.0);\n    let mist = clamp(u_layer.haze_params.y, 0.0, 1.0);\n    let strength = clamp(u_layer.haze_params.z, 0.0, 1.0);\n    let k = strength * clamp(amount + mist * y_grad, 0.0, 1.0);\n    if (k > 0.0) {\n      let sky_h = max(u_frame.sky_meta.x, 1.0);\n      let sky_row = select(art_row, floor(clamp(screen_px.y, 0.0, sky_h - 1.0)), mode == 2);\n      let sky_v = (clamp(sky_row, 0.0, sky_h - 1.0) + 0.5) / sky_h;\n      let sky_rgb = textureSampleLevel(t_sky_lut, s_sky_nearest, vec2<f32>(0.5, sky_v), 0.0).rgb;\n      if ((amount >= 1.0 && strength >= 1.0) || k >= 1.0) {\n        rgb = sky_rgb;\n      } else {\n        rgb = mix(src.rgb, sky_rgb, k);\n      }\n    }\n  }\n  return vec4<f32>(rgb * src.a, src.a);\n}";
      dvs = "// Jenevelle v5 Parallax Final Display-Transfer Vertex Shader (WGSL)\nstruct DispOut {\n  @builtin(position) pos : vec4<f32>,\n  @location(0) uv : vec2<f32>,\n};\n@vertex\nfn vs_display(@builtin(vertex_index) vid : u32) -> DispOut {\n  var corners = array<vec2<f32>, 6>(\n    vec2<f32>(0.0, 0.0), vec2<f32>(1.0, 0.0), vec2<f32>(0.0, 1.0),\n    vec2<f32>(0.0, 1.0), vec2<f32>(1.0, 0.0), vec2<f32>(1.0, 1.0)\n  );\n  let c = corners[vid];\n  var out : DispOut;\n  out.pos = vec4<f32>(c.x * 2.0 - 1.0, 1.0 - c.y * 2.0, 0.0, 1.0);\n  out.uv = c;\n  return out;\n}";
      dfs = "// Jenevelle v5 Parallax Final Display-Transfer Fragment Shader (WGSL, single sRGB encode)\n@group(0) @binding(0) var t_linear_scene : texture_2d<f32>;\n@group(0) @binding(1) var s_linear_nearest : sampler;\nfn linear_to_srgb_ch(c : f32) -> f32 {\n  let x = clamp(c, 0.0, 1.0);\n  if (x <= 0.0031308) { return x * 12.92; }\n  return 1.055 * pow(x, 1.0 / 2.4) - 0.055;\n}\n@fragment\nfn fs_display(@location(0) uv : vec2<f32>) -> @location(0) vec4<f32> {\n  let lin = textureSampleLevel(t_linear_scene, s_linear_nearest, uv, 0.0);\n  return vec4<f32>(\n    linear_to_srgb_ch(lin.r),\n    linear_to_srgb_ch(lin.g),\n    linear_to_srgb_ch(lin.b),\n    clamp(lin.a, 0.0, 1.0)\n  );\n}";
      break _L;
    } else {
      vs = "#version 300 es\nprecision highp float;\n// Jenevelle v5 Parallax Layer Vertex Shader (GLSL ES 3.00, linear working space, v5 ABI)\nlayout(std140) uniform ParallaxFrameUniforms {\n  vec4 u_viewport_inv; // (width, height, 1/width, 1/height)\n  vec4 u_sky_meta;     // (sky_lut_height, origin_v_flip, reserved_linear_only, clip_z)\n  vec4 u_reserved0;\n  vec4 u_reserved1;\n};\nlayout(std140) uniform ParallaxLayerUniforms {\n  vec4 u_quad_rect_px;   // offset 0: (local_x, local_y, draw_w, draw_h)\n  vec4 u_uv_phase_scale; // offset 16: (uv_off_x, uv_off_y, uv_scale_x, uv_scale_y)\n  vec4 u_haze_params;    // offset 32: (amount, mist, strength, mode_code)\n  vec4 u_bounds_flags;   // offset 48: (art_top, art_bottom, art_height, repeat_flags)\n};\nout vec2 v_local_uv;\nout vec2 v_screen_px;\nvoid main() {\n  vec2 corners[6] = vec2[6](\n    vec2(0.0, 0.0), vec2(1.0, 0.0), vec2(0.0, 1.0),\n    vec2(0.0, 1.0), vec2(1.0, 0.0), vec2(1.0, 1.0)\n  );\n  vec2 c = corners[gl_VertexID];\n  vec2 px = u_quad_rect_px.xy + c * u_quad_rect_px.zw;\n  float ndc_x = (px.x * u_viewport_inv.z) * 2.0 - 1.0;\n  float ndc_y = 1.0 - (px.y * u_viewport_inv.w) * 2.0;\n  gl_Position = vec4(ndc_x, ndc_y, u_sky_meta.w, 1.0);\n  v_local_uv = c;\n  v_screen_px = px;\n}";
      fs = "#version 300 es\nprecision highp float;\n// Jenevelle v5 Parallax Layer Fragment Shader (GLSL ES 3.00, strictly linear premultiplied output)\nlayout(std140) uniform ParallaxFrameUniforms {\n  vec4 u_viewport_inv;\n  vec4 u_sky_meta;\n  vec4 u_reserved0;\n  vec4 u_reserved1;\n};\nlayout(std140) uniform ParallaxLayerUniforms {\n  vec4 u_quad_rect_px;\n  vec4 u_uv_phase_scale;\n  vec4 u_haze_params;\n  vec4 u_bounds_flags;\n};\nuniform sampler2D u_layer_tex;   // unit 0, nearest\nuniform sampler2D u_sky_lut_tex; // unit 1, 1px linear RGB LUT, nearest\nin vec2 v_local_uv;\nin vec2 v_screen_px;\nout vec4 fragColor;\nvoid main() {\n  int flags = int(u_bounds_flags.w + 0.5);\n  vec2 uv = u_uv_phase_scale.xy + v_local_uv * u_uv_phase_scale.zw;\n  if ((flags & 1) != 0) { uv.x = uv.x - floor(uv.x); }\n  if ((flags & 2) != 0) { uv.y = uv.y - floor(uv.y); }\n  vec4 src = texture(u_layer_tex, uv);\n  int mode = int(u_haze_params.w + 0.5);\n  vec3 rgb = src.rgb;\n  if (mode != 0) {\n    float art_top = u_bounds_flags.x;\n    float art_bottom = max(u_bounds_flags.y, art_top + 1.0);\n    float art_h = max(u_bounds_flags.z, 1.0);\n    float art_row_v = ((flags & 2) != 0) ? clamp(uv.y, 0.0, 0.999999) : clamp(v_local_uv.y, 0.0, 0.999999);\n    float art_row = floor(art_row_v * art_h);\n    float y_grad = clamp((art_row + 0.5 - art_top) / (art_bottom - art_top), 0.0, 1.0);\n    float amount = clamp(u_haze_params.x, 0.0, 1.0);\n    float mist = clamp(u_haze_params.y, 0.0, 1.0);\n    float strength = clamp(u_haze_params.z, 0.0, 1.0);\n    float k = strength * clamp(amount + mist * y_grad, 0.0, 1.0);\n    if (k > 0.0) {\n      float sky_h = max(u_sky_meta.x, 1.0);\n      float sky_row = (mode == 2) ? floor(clamp(v_screen_px.y, 0.0, sky_h - 1.0)) : art_row;\n      float sky_v = (clamp(sky_row, 0.0, sky_h - 1.0) + 0.5) / sky_h;\n      vec3 sky_rgb = texture(u_sky_lut_tex, vec2(0.5, sky_v)).rgb;\n      if ((amount >= 1.0 && strength >= 1.0) || k >= 1.0) {\n        rgb = sky_rgb;\n      } else {\n        rgb = mix(src.rgb, sky_rgb, k);\n      }\n    }\n  }\n  fragColor = vec4(rgb * src.a, src.a);\n}";
      dvs = "#version 300 es\nprecision highp float;\n// Jenevelle v5 Parallax Final Display-Transfer Vertex Shader (GLSL ES 3.00)\nout vec2 v_uv;\nvoid main() {\n  vec2 corners[6] = vec2[6](\n    vec2(0.0, 0.0), vec2(1.0, 0.0), vec2(0.0, 1.0),\n    vec2(0.0, 1.0), vec2(1.0, 0.0), vec2(1.0, 1.0)\n  );\n  vec2 c = corners[gl_VertexID];\n  gl_Position = vec4(c.x * 2.0 - 1.0, c.y * 2.0 - 1.0, 0.0, 1.0);\n  v_uv = c;\n}";
      dfs = "#version 300 es\nprecision highp float;\n// Jenevelle v5 Parallax Final Display-Transfer Fragment Shader (GLSL ES 3.00, single sRGB encode)\nuniform sampler2D u_linear_scene;\nin vec2 v_uv;\nout vec4 fragColor;\nfloat linear_to_srgb_ch(float c) {\n  float x = clamp(c, 0.0, 1.0);\n  if (x <= 0.0031308) { return x * 12.92; }\n  return 1.055 * pow(x, 1.0 / 2.4) - 0.055;\n}\nvoid main() {\n  vec4 lin = texture(u_linear_scene, v_uv);\n  fragColor = vec4(\n    linear_to_srgb_ch(lin.r),\n    linear_to_srgb_ch(lin.g),\n    linear_to_srgb_ch(lin.b),\n    clamp(lin.a, 0.0, 1.0)\n  );\n}";
      break _L;
    }
  }
  const emitted = new _M0TP39hoskinson9jenevelle12v5__parallax22EmittedParallaxShaders(backend, "3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146", 64, 64, 1, 0, 4, 2, 2, vs, fs, _M0FP39hoskinson9jenevelle10v5__shader19sha256__string__hex(vs), _M0FP39hoskinson9jenevelle10v5__shader19sha256__string__hex(fs), dvs, dfs, _M0FP39hoskinson9jenevelle10v5__shader19sha256__string__hex(dvs), _M0FP39hoskinson9jenevelle10v5__shader19sha256__string__hex(dfs));
  const _bind$3 = _M0FP39hoskinson9jenevelle12v5__parallax35validate__parallax__shader__program(emitted);
  if (_bind$3.$tag === 0) {
    const _Err = _bind$3;
    const _e = _Err._0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax22EmittedParallaxShadersRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
  } else {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax22EmittedParallaxShadersRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(emitted);
  }
}
function _M0MP39hoskinson9jenevelle12v5__parallax8Rational3cmp(self, other) {
  const lhs = _M0IPC16bigint6BigIntPB3Mul3mul(self.num, other.den);
  const rhs = _M0IPC16bigint6BigIntPB3Mul3mul(other.num, self.den);
  return _M0IP016_24default__implPB7Compare2ltGRPC16bigint6BigIntE(lhs, rhs) ? -1 : _M0IP016_24default__implPB7Compare2gtGRPC16bigint6BigIntE(lhs, rhs) ? 1 : 0;
}
function _M0MP39hoskinson9jenevelle12v5__parallax8Rational3one() {
  return new _M0TP39hoskinson9jenevelle12v5__parallax8Rational(_M0FP39hoskinson9jenevelle12v5__parallax7bi__one, _M0FP39hoskinson9jenevelle12v5__parallax7bi__one);
}
function _M0FP39hoskinson9jenevelle12v5__parallax23is__faster__than__world(layer) {
  const one = _M0MP39hoskinson9jenevelle12v5__parallax8Rational3one();
  return _M0MP39hoskinson9jenevelle12v5__parallax8Rational3cmp(layer.scroll_x, one) > 0 || _M0MP39hoskinson9jenevelle12v5__parallax8Rational3cmp(layer.scroll_y, one) > 0;
}
function _M0FP39hoskinson9jenevelle12v5__parallax16layer__sort__cmp(a, b) {
  const _p = _M0MP39hoskinson9jenevelle12v5__parallax13ParallaxPlane7ordinal(a.plane);
  const _p$2 = _M0MP39hoskinson9jenevelle12v5__parallax13ParallaxPlane7ordinal(b.plane);
  const po = _p < _p$2 ? -1 : _p > _p$2 ? 1 : 0;
  if (po !== 0) {
    return po;
  }
  const _p$3 = a.z_order;
  const _p$4 = b.z_order;
  const zo = _p$3 < _p$4 ? -1 : _p$3 > _p$4 ? 1 : 0;
  if (zo !== 0) {
    return zo;
  }
  const _p$5 = a.authored_ordinal;
  const _p$6 = b.authored_ordinal;
  return _p$5 < _p$6 ? -1 : _p$5 > _p$6 ? 1 : 0;
}
function _M0FP39hoskinson9jenevelle12v5__parallax23resolve__atlas__v__rect(layer) {
  const tex_h = layer.haze.atlas_tex_height > 0 ? layer.haze.atlas_tex_height : layer.art_height;
  const uv_off_y = (layer.haze.atlas_offset_y + 0) / (tex_h + 0);
  const uv_scale_y = (layer.art_height + 0) / (tex_h + 0);
  return { _0: uv_off_y, _1: uv_scale_y, _2: tex_h };
}
function _M0FP39hoskinson9jenevelle12v5__parallax25check__foreground__policy(is_fg_scroll, z_order, gameplay_z, gameplay_margin, layer_margin) {
  return _M0FP39hoskinson9jenevelle20v5__parallax__proofs37foreground__depth__and__margin__valid(is_fg_scroll, z_order, gameplay_z, gameplay_margin, layer_margin);
}
function _M0FP39hoskinson9jenevelle12v5__parallax30compute__max__window__capacity(layer_id, max_vis_w, chunk_w, max_ahead) {
  if (chunk_w <= 0) {
    return new _M0DTPB6ResultGiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16InvalidDimension(layer_id, "chunk_w", chunk_w));
  }
  if (max_vis_w < 0) {
    return new _M0DTPB6ResultGiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16InvalidDimension(layer_id, "max_vis_w", max_vis_w));
  }
  if (max_ahead < 2) {
    return new _M0DTPB6ResultGiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError17AheadBelowMinimum(layer_id, max_ahead));
  }
  const _bind$2 = _M0FP39hoskinson9jenevelle20v5__parallax__proofs30max__window__capacity__checked(max_vis_w, chunk_w, max_ahead);
  const _ok = _bind$2._0;
  const _bound = _bind$2._1;
  return _ok ? new _M0DTPB6ResultGiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(_bound) : new _M0DTPB6ResultGiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16InvalidDimension(layer_id, "max_capacity", max_vis_w));
}
function _M0FP39hoskinson9jenevelle12v5__parallax18is__finite__double(x) {
  return !(x !== x) && !(x > _M0FPB18double__max__value || x < _M0FPB18double__min__value);
}
function _M0FP39hoskinson9jenevelle12v5__parallax29validate__layer__haze__config(layer_id, cfg) {
  if (!_M0FP39hoskinson9jenevelle12v5__parallax18is__finite__double(cfg.amount)) {
    return _M0FP39hoskinson9jenevelle12v5__parallax29validate__layer__haze__configN6constrS1847;
  }
  if (!_M0FP39hoskinson9jenevelle12v5__parallax18is__finite__double(cfg.mist)) {
    return _M0FP39hoskinson9jenevelle12v5__parallax29validate__layer__haze__configN6constrS1849;
  }
  if (!_M0FP39hoskinson9jenevelle12v5__parallax18is__finite__double(cfg.strength)) {
    return _M0FP39hoskinson9jenevelle12v5__parallax29validate__layer__haze__configN6constrS1851;
  }
  if (cfg.amount < 0 || cfg.amount > 1) {
    return new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError20InvalidHazeParameter(layer_id, "amount", "amount must lie in [0, 1]"));
  }
  if (cfg.mist < 0 || cfg.mist > 1) {
    return new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError20InvalidHazeParameter(layer_id, "mist", "mist must lie in [0, 1]"));
  }
  if (cfg.art_height <= 0) {
    return new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16InvalidDimension(layer_id, "art_height", cfg.art_height));
  }
  const tex_h = cfg.atlas_tex_height > 0 ? cfg.atlas_tex_height : cfg.art_height;
  if (cfg.atlas_offset_y < 0 || (cfg.atlas_offset_y + cfg.art_height | 0) > tex_h) {
    return new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError20InvalidHazeParameter(layer_id, "atlas_offset_y", "atlas crop [atlas_offset_y, atlas_offset_y + art_height] must fit inside atlas_tex_height"));
  }
  if (cfg.has_visible_art && _M0IP016_24default__implPB2Eq10not__equalGRP39hoskinson9jenevelle12v5__parallax11HazeRowModeE(cfg.mode, 0)) {
    if (cfg.art_top < 0 || (cfg.art_bottom <= cfg.art_top || cfg.art_bottom > cfg.art_height)) {
      return new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError20InvalidHazeParameter(layer_id, "art_bounds", "half-open [art_top, art_bottom) must be nonempty inside [0, art_height]"));
    }
  }
  return new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(undefined);
}
function _M0FP39hoskinson9jenevelle12v5__parallax27validate__layer__descriptor(layer, profile) {
  if (layer.art_scale <= 0) {
    return new _M0DTPB6ResultGOiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16InvalidDimension(layer.layer_id, "art_scale", layer.art_scale));
  }
  if (layer.art_width <= 0) {
    return new _M0DTPB6ResultGOiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16InvalidDimension(layer.layer_id, "art_width", layer.art_width));
  }
  if (layer.art_height <= 0) {
    return new _M0DTPB6ResultGOiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16InvalidDimension(layer.layer_id, "art_height", layer.art_height));
  }
  const _bind$2 = _M0FP39hoskinson9jenevelle12v5__parallax29validate__layer__haze__config(layer.layer_id, layer.haze);
  if (_bind$2.$tag === 0) {
    const _Err = _bind$2;
    const _e = _Err._0;
    return new _M0DTPB6ResultGOiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
  }
  const fg_scroll = _M0FP39hoskinson9jenevelle12v5__parallax23is__faster__than__world(layer);
  if (fg_scroll) {
    if (layer.z_order <= profile.gameplay_z || _M0IP016_24default__implPB2Eq10not__equalGRP39hoskinson9jenevelle12v5__parallax13ParallaxPlaneE(layer.plane, 3)) {
      return new _M0DTPB6ResultGOiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError24ForegroundDepthViolation(layer.layer_id, layer.z_order, profile.gameplay_z));
    }
  }
  const _bind$3 = layer.mode;
  switch (_bind$3.$tag) {
    case 0: {
      if (fg_scroll) {
        return new _M0DTPB6ResultGOiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError27ForegroundMarginNotElevated(layer.layer_id, 0, profile.gameplay_ahead));
      }
      return new _M0DTPB6ResultGOiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(undefined);
    }
    case 1: {
      const _Repeat = _bind$3;
      const _period_x = _Repeat._0;
      const _period_y = _Repeat._1;
      const _repeat_x = _Repeat._2;
      const _repeat_y = _Repeat._3;
      const _spare_copies = _Repeat._4;
      if (_repeat_x && _period_x <= 0) {
        return new _M0DTPB6ResultGOiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16InvalidDimension(layer.layer_id, "period_x", _period_x));
      }
      if (_repeat_y && _period_y <= 0) {
        return new _M0DTPB6ResultGOiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16InvalidDimension(layer.layer_id, "period_y", _period_y));
      }
      if (_spare_copies < 2) {
        return new _M0DTPB6ResultGOiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError17AheadBelowMinimum(layer.layer_id, _spare_copies));
      }
      if (!_M0FP39hoskinson9jenevelle12v5__parallax25check__foreground__policy(fg_scroll, layer.z_order, profile.gameplay_z, profile.gameplay_repeat_spares, _spare_copies)) {
        return new _M0DTPB6ResultGOiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError27ForegroundMarginNotElevated(layer.layer_id, _spare_copies, profile.gameplay_repeat_spares));
      }
      return new _M0DTPB6ResultGOiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(undefined);
    }
    case 2: {
      const _StripChunks = _bind$3;
      const _strip_w = _StripChunks._0;
      const _chunk_w = _StripChunks._1;
      const _ahead = _StripChunks._2;
      const _repeat_y$2 = _StripChunks._3;
      const _period_y$2 = _StripChunks._4;
      if (_strip_w <= 0) {
        return new _M0DTPB6ResultGOiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16InvalidDimension(layer.layer_id, "strip_w", _strip_w));
      }
      if (_chunk_w <= 0) {
        return new _M0DTPB6ResultGOiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16InvalidDimension(layer.layer_id, "chunk_w", _chunk_w));
      }
      if (!_M0FP39hoskinson9jenevelle20v5__parallax__proofs23strip__chunk__divisible(_strip_w, _chunk_w)) {
        return new _M0DTPB6ResultGOiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError21NonDividingChunkWidth(layer.layer_id, _strip_w, _chunk_w));
      }
      if (_repeat_y$2 && _period_y$2 <= 0) {
        return new _M0DTPB6ResultGOiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16InvalidDimension(layer.layer_id, "period_y", _period_y$2));
      }
      if (_ahead < 2) {
        return new _M0DTPB6ResultGOiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError17AheadBelowMinimum(layer.layer_id, _ahead));
      }
      if (!_M0FP39hoskinson9jenevelle12v5__parallax25check__foreground__policy(fg_scroll, layer.z_order, profile.gameplay_z, profile.gameplay_ahead, _ahead)) {
        return new _M0DTPB6ResultGOiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError27ForegroundMarginNotElevated(layer.layer_id, _ahead, profile.gameplay_ahead));
      }
      const max_ah = _ahead > profile.max_ahead ? _ahead : profile.max_ahead;
      const _bind$4 = _M0FP39hoskinson9jenevelle12v5__parallax30compute__max__window__capacity(layer.layer_id, profile.max_visible_width, _chunk_w, max_ah);
      if (_bind$4.$tag === 0) {
        const _Err = _bind$4;
        const _e = _Err._0;
        return new _M0DTPB6ResultGOiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
      } else {
        const _Ok = _bind$4;
        const _cap = _Ok._0;
        return new _M0DTPB6ResultGOiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(_cap);
      }
    }
    default: {
      const _SparseChunks = _bind$3;
      const _chunk_w$2 = _SparseChunks._0;
      const _ahead$2 = _SparseChunks._1;
      const _density_den = _SparseChunks._4;
      const _variant_count = _SparseChunks._5;
      if (_chunk_w$2 <= 0) {
        return new _M0DTPB6ResultGOiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16InvalidDimension(layer.layer_id, "chunk_w", _chunk_w$2));
      }
      if (_density_den <= 0) {
        return new _M0DTPB6ResultGOiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16InvalidDimension(layer.layer_id, "density_den", _density_den));
      }
      if (_variant_count <= 0) {
        return new _M0DTPB6ResultGOiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16InvalidDimension(layer.layer_id, "variant_count", _variant_count));
      }
      if (_ahead$2 < 2) {
        return new _M0DTPB6ResultGOiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError17AheadBelowMinimum(layer.layer_id, _ahead$2));
      }
      if (!_M0FP39hoskinson9jenevelle12v5__parallax25check__foreground__policy(fg_scroll, layer.z_order, profile.gameplay_z, profile.gameplay_ahead, _ahead$2)) {
        return new _M0DTPB6ResultGOiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError27ForegroundMarginNotElevated(layer.layer_id, _ahead$2, profile.gameplay_ahead));
      }
      const max_ah$2 = _ahead$2 > profile.max_ahead ? _ahead$2 : profile.max_ahead;
      const _bind$5 = _M0FP39hoskinson9jenevelle12v5__parallax30compute__max__window__capacity(layer.layer_id, profile.max_visible_width, _chunk_w$2, max_ah$2);
      if (_bind$5.$tag === 0) {
        const _Err = _bind$5;
        const _e = _Err._0;
        return new _M0DTPB6ResultGOiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
      } else {
        const _Ok = _bind$5;
        const _cap = _Ok._0;
        return new _M0DTPB6ResultGOiRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(_cap);
      }
    }
  }
}
function _M0MP39hoskinson9jenevelle12v5__parallax14ChunkPoolState3new(layer_id, max_capacity) {
  if (max_capacity < 1) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16InvalidDimension(layer_id, "max_capacity", max_capacity));
  }
  const _bind$2 = [];
  const _tmp = _M0MPB3Map3MapGiiE(new _M0TPB9ArrayViewGUiiEE(_bind$2, 0, 0), undefined);
  const _bind$3 = [];
  const _tmp$2 = _M0MPB3Map3MapGiiE(new _M0TPB9ArrayViewGUiiEE(_bind$3, 0, 0), undefined);
  const _tmp$3 = new _M0TPB5ArrayGiE([], 0);
  const _bind$4 = [];
  const _tmp$4 = _M0MPB3Map3MapGibE(new _M0TPB9ArrayViewGUibEE(_bind$4, 0, 0), undefined);
  const _bind$5 = [];
  return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(new _M0TP39hoskinson9jenevelle12v5__parallax14ChunkPoolState(layer_id, max_capacity, _tmp, _tmp$2, 1, 1, false, _tmp$3, _tmp$4, _M0MPB3Map3MapGibE(new _M0TPB9ArrayViewGUibEE(_bind$5, 0, 0), undefined), 0, 0, 0, 0, 0, 0, 0, 0, undefined));
}
function _M0MP39hoskinson9jenevelle12v5__parallax15ParallaxPlanner3new(profile, layers) {
  if (profile.max_visible_width <= 0) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16InvalidDimension("", "max_visible_width", profile.max_visible_width));
  }
  if (profile.max_ahead < 2) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError17AheadBelowMinimum("", profile.max_ahead));
  }
  const _bind$2 = [];
  const seen = _M0MPB3Map3MapGsbE(new _M0TPB9ArrayViewGUsbEE(_bind$2, 0, 0), undefined);
  const _bind$3 = [];
  const pools = _M0MPB3Map3MapGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(new _M0TPB9ArrayViewGUsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateEE(_bind$3, 0, 0), undefined);
  const sorted_layers = new _M0TPB5ArrayGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE([], 0);
  const _bind$4 = layers.len;
  const _bind$5 = layers.buf;
  let _tmp = 0;
  while (true) {
    const _ = _tmp;
    if (_ < _bind$4) {
      const layer = _bind$5[_];
      if (_M0MPB3Map8containsGsbE(seen, layer.layer_id)) {
        return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16DuplicateLayerId(layer.layer_id));
      }
      _M0MPB3Map3setGsbE(seen, layer.layer_id, true);
      const _bind$6 = _M0FP39hoskinson9jenevelle12v5__parallax27validate__layer__descriptor(layer, profile);
      if (_bind$6.$tag === 0) {
        const _Err = _bind$6;
        const _e = _Err._0;
        return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
      } else {
        const _Ok = _bind$6;
        const _x = _Ok._0;
        if (_x === undefined) {
        } else {
          const _Some = _x;
          const _cap = _Some;
          const _bind$7 = _M0MP39hoskinson9jenevelle12v5__parallax14ChunkPoolState3new(layer.layer_id, _cap);
          if (_bind$7.$tag === 0) {
            const _Err = _bind$7;
            const _e = _Err._0;
            return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
          } else {
            const _Ok$2 = _bind$7;
            const _pool = _Ok$2._0;
            _M0MPB3Map3setGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(pools, layer.layer_id, _pool);
          }
        }
      }
      _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__parallax22ParallaxLayerPlacementE(sorted_layers, layer);
      _tmp = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  _M0MPC15array5Array8sort__byGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE(sorted_layers, _M0FP39hoskinson9jenevelle12v5__parallax16layer__sort__cmp);
  return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(new _M0TP39hoskinson9jenevelle12v5__parallax15ParallaxPlanner(profile, sorted_layers, pools, -1, -1, -1, undefined));
}
function _M0MP39hoskinson9jenevelle12v5__parallax15ParallaxPlanner9pool__for(self, layer_id) {
  return _M0MPB3Map3getGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(self.chunk_pools, layer_id);
}
function _M0FP39hoskinson9jenevelle12v5__parallax21compute__plan__digest(snapshot, sky_lut_sha256, placements, draws) {
  const buf = _M0MPB13StringBuilder21StringBuilder_2einner(8);
  const _p = "jenevelle.v5.parallax/1";
  buf.val = `${buf.val}${_p}`;
  const _p$2 = "|";
  buf.val = `${buf.val}${_p$2}`;
  const _p$3 = snapshot.frame.tree;
  buf.val = `${buf.val}${_p$3}`;
  const _p$4 = "|";
  buf.val = `${buf.val}${_p$4}`;
  const _p$5 = _M0MPC13int3Int18to__string_2einner(snapshot.frame.scene_ticket, 10);
  buf.val = `${buf.val}${_p$5}`;
  const _p$6 = "|";
  buf.val = `${buf.val}${_p$6}`;
  const _p$7 = _M0MPC13int3Int18to__string_2einner(snapshot.frame.renderer_generation, 10);
  buf.val = `${buf.val}${_p$7}`;
  const _p$8 = "|";
  buf.val = `${buf.val}${_p$8}`;
  const _p$9 = _M0MPC13int3Int18to__string_2einner(snapshot.viewport.snapshot_id, 10);
  buf.val = `${buf.val}${_p$9}`;
  const _p$10 = "|";
  buf.val = `${buf.val}${_p$10}`;
  buf.val = `${buf.val}${sky_lut_sha256}`;
  const _p$11 = "|";
  buf.val = `${buf.val}${_p$11}`;
  const _p$12 = _M0MPC13int3Int18to__string_2einner(placements.len, 10);
  buf.val = `${buf.val}${_p$12}`;
  const _p$13 = "|";
  buf.val = `${buf.val}${_p$13}`;
  const _p$14 = _M0MPC13int3Int18to__string_2einner(draws.len, 10);
  buf.val = `${buf.val}${_p$14}`;
  const _bind$2 = draws.len;
  const _bind$3 = draws.buf;
  let _tmp = 0;
  while (true) {
    const _ = _tmp;
    if (_ < _bind$2) {
      const d = _bind$3[_];
      const _p$15 = "|";
      buf.val = `${buf.val}${_p$15}`;
      const _p$16 = d.layer_id;
      buf.val = `${buf.val}${_p$16}`;
      const _p$17 = ":";
      buf.val = `${buf.val}${_p$17}`;
      const _p$18 = _M0MPC13int3Int18to__string_2einner(_M0MP39hoskinson9jenevelle12v5__parallax13ParallaxPlane7ordinal(d.plane), 10);
      buf.val = `${buf.val}${_p$18}`;
      const _p$19 = ":";
      buf.val = `${buf.val}${_p$19}`;
      const _p$20 = _M0MPC13int3Int18to__string_2einner(d.z_order, 10);
      buf.val = `${buf.val}${_p$20}`;
      const _p$21 = ":";
      buf.val = `${buf.val}${_p$21}`;
      const _bind$4 = d.chunk_idx;
      if (_bind$4 === undefined) {
        const _p$22 = "_";
        buf.val = `${buf.val}${_p$22}`;
      } else {
        const _Some = _bind$4;
        const _ci = _Some;
        const _p$22 = _M0MPC13int3Int18to__string_2einner(_ci, 10);
        buf.val = `${buf.val}${_p$22}`;
      }
      _tmp = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return _M0FP39hoskinson9jenevelle10v5__shader19sha256__string__hex(buf.val);
}
function _M0FP39hoskinson9jenevelle12v5__parallax29check__window__fits__capacity(first, last, max_cap) {
  return _M0FP39hoskinson9jenevelle20v5__parallax__proofs22window__fits__capacity(first, last, max_cap);
}
function _M0FP39hoskinson9jenevelle12v5__parallax11bigint__abs(x) {
  return _M0IP016_24default__implPB7Compare2ltGRPC16bigint6BigIntE(x, _M0FP39hoskinson9jenevelle12v5__parallax8bi__zero) ? _M0IPC16bigint6BigIntPB3Neg3neg(x) : x;
}
function _M0FP39hoskinson9jenevelle12v5__parallax11bigint__gcd(a, b) {
  let x = _M0FP39hoskinson9jenevelle12v5__parallax11bigint__abs(a);
  let y = _M0FP39hoskinson9jenevelle12v5__parallax11bigint__abs(b);
  while (true) {
    if (_M0IP016_24default__implPB2Eq10not__equalGRPC16bigint6BigIntE(y, _M0FP39hoskinson9jenevelle12v5__parallax8bi__zero)) {
      const r = _M0IPC16bigint6BigIntPB3Mod3mod(x, y);
      x = y;
      y = r;
      continue;
    } else {
      break;
    }
  }
  return _M0IPC16bigint6BigIntPB2Eq5equal(x, _M0FP39hoskinson9jenevelle12v5__parallax8bi__zero) ? _M0FP39hoskinson9jenevelle12v5__parallax7bi__one : x;
}
function _M0MP39hoskinson9jenevelle12v5__parallax8Rational3add(self, other) {
  const n = _M0IPC16bigint6BigIntPB3Add3add(_M0IPC16bigint6BigIntPB3Mul3mul(self.num, other.den), _M0IPC16bigint6BigIntPB3Mul3mul(other.num, self.den));
  const d = _M0IPC16bigint6BigIntPB3Mul3mul(self.den, other.den);
  const g = _M0FP39hoskinson9jenevelle12v5__parallax11bigint__gcd(n, d);
  return new _M0TP39hoskinson9jenevelle12v5__parallax8Rational(_M0IPC16bigint6BigIntPB3Div3div(n, g), _M0IPC16bigint6BigIntPB3Div3div(d, g));
}
function _M0FP39hoskinson9jenevelle12v5__parallax19rational__normalize(num, den) {
  if (_M0IPC16bigint6BigIntPB2Eq5equal(den, _M0FP39hoskinson9jenevelle12v5__parallax8bi__zero)) {
    return _M0FP39hoskinson9jenevelle12v5__parallax19rational__normalizeN6constrS1953;
  }
  if (_M0IPC16bigint6BigIntPB2Eq5equal(num, _M0FP39hoskinson9jenevelle12v5__parallax8bi__zero)) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(new _M0TP39hoskinson9jenevelle12v5__parallax8Rational(_M0FP39hoskinson9jenevelle12v5__parallax8bi__zero, _M0FP39hoskinson9jenevelle12v5__parallax7bi__one));
  }
  let n;
  let d;
  _L: {
    if (_M0IP016_24default__implPB7Compare2ltGRPC16bigint6BigIntE(den, _M0FP39hoskinson9jenevelle12v5__parallax8bi__zero)) {
      n = _M0IPC16bigint6BigIntPB3Neg3neg(num);
      d = _M0IPC16bigint6BigIntPB3Neg3neg(den);
      break _L;
    } else {
      n = num;
      d = den;
      break _L;
    }
  }
  const g = _M0FP39hoskinson9jenevelle12v5__parallax11bigint__gcd(n, d);
  return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(new _M0TP39hoskinson9jenevelle12v5__parallax8Rational(_M0IPC16bigint6BigIntPB3Div3div(n, g), _M0IPC16bigint6BigIntPB3Div3div(d, g)));
}
function _M0MP39hoskinson9jenevelle12v5__parallax8Rational3div(self, other) {
  if (_M0IPC16bigint6BigIntPB2Eq5equal(other.num, _M0FP39hoskinson9jenevelle12v5__parallax8bi__zero)) {
    return _M0MP39hoskinson9jenevelle12v5__parallax8Rational3divN6constrS1961;
  }
  return _M0FP39hoskinson9jenevelle12v5__parallax19rational__normalize(_M0IPC16bigint6BigIntPB3Mul3mul(self.num, other.den), _M0IPC16bigint6BigIntPB3Mul3mul(self.den, other.num));
}
function _M0MP39hoskinson9jenevelle12v5__parallax8Rational9from__int(v) {
  return new _M0TP39hoskinson9jenevelle12v5__parallax8Rational(_M0MPC16bigint6BigInt9from__int(v), _M0FP39hoskinson9jenevelle12v5__parallax7bi__one);
}
function _M0MP39hoskinson9jenevelle12v5__parallax8Rational12is__positive(self) {
  return _M0IP016_24default__implPB7Compare2gtGRPC16bigint6BigIntE(self.num, _M0FP39hoskinson9jenevelle12v5__parallax8bi__zero);
}
function _M0MP39hoskinson9jenevelle12v5__parallax8Rational3mul(self, other) {
  const n = _M0IPC16bigint6BigIntPB3Mul3mul(self.num, other.num);
  const d = _M0IPC16bigint6BigIntPB3Mul3mul(self.den, other.den);
  const g = _M0FP39hoskinson9jenevelle12v5__parallax11bigint__gcd(n, d);
  return new _M0TP39hoskinson9jenevelle12v5__parallax8Rational(_M0IPC16bigint6BigIntPB3Div3div(n, g), _M0IPC16bigint6BigIntPB3Div3div(d, g));
}
function _M0MP39hoskinson9jenevelle12v5__parallax8Rational3neg(self) {
  return new _M0TP39hoskinson9jenevelle12v5__parallax8Rational(_M0IPC16bigint6BigIntPB3Neg3neg(self.num), self.den);
}
function _M0MP39hoskinson9jenevelle12v5__parallax8Rational3sub(self, other) {
  return _M0MP39hoskinson9jenevelle12v5__parallax8Rational3add(self, _M0MP39hoskinson9jenevelle12v5__parallax8Rational3neg(other));
}
function _M0FP39hoskinson9jenevelle12v5__parallax32compute__axis__visible__interval(layer_id, cam_center, viewport_extent, scroll_axis, grow) {
  if (!_M0MP39hoskinson9jenevelle12v5__parallax8Rational12is__positive(viewport_extent)) {
    return new _M0DTPB6ResultGURP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax8RationalERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16InvalidDimension(layer_id, "viewport_extent", 0));
  }
  if (!_M0MP39hoskinson9jenevelle12v5__parallax8Rational12is__positive(grow)) {
    return new _M0DTPB6ResultGURP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax8RationalERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError17NonPositiveGrowth(layer_id, "growth must be positive"));
  }
  const two = _M0MP39hoskinson9jenevelle12v5__parallax8Rational9from__int(2);
  const _bind$2 = _M0MP39hoskinson9jenevelle12v5__parallax8Rational3div(viewport_extent, two);
  let half_v;
  if (_bind$2.$tag === 1) {
    const _Ok = _bind$2;
    half_v = _Ok._0;
  } else {
    const _Err = _bind$2;
    const _e = _Err._0;
    return new _M0DTPB6ResultGURP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax8RationalERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
  }
  const one_minus_s = _M0MP39hoskinson9jenevelle12v5__parallax8Rational3sub(_M0MP39hoskinson9jenevelle12v5__parallax8Rational3one(), scroll_axis);
  const mid = _M0MP39hoskinson9jenevelle12v5__parallax8Rational3add(_M0MP39hoskinson9jenevelle12v5__parallax8Rational3mul(cam_center, scroll_axis), _M0MP39hoskinson9jenevelle12v5__parallax8Rational3mul(half_v, one_minus_s));
  const _bind$3 = _M0MP39hoskinson9jenevelle12v5__parallax8Rational3div(viewport_extent, _M0MP39hoskinson9jenevelle12v5__parallax8Rational3mul(two, grow));
  let half_vis;
  if (_bind$3.$tag === 1) {
    const _Ok = _bind$3;
    half_vis = _Ok._0;
  } else {
    const _Err = _bind$3;
    const _e = _Err._0;
    return new _M0DTPB6ResultGURP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax8RationalERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
  }
  return new _M0DTPB6ResultGURP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax8RationalERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok({ _0: mid, _1: _M0MP39hoskinson9jenevelle12v5__parallax8Rational3sub(mid, half_vis), _2: _M0MP39hoskinson9jenevelle12v5__parallax8Rational3add(mid, half_vis) });
}
function _M0FP39hoskinson9jenevelle12v5__parallax27euclidean__div__mod__bigint(x, period) {
  if (_M0IP016_24default__implPB7Compare2leGRPC16bigint6BigIntE(period, _M0FP39hoskinson9jenevelle12v5__parallax8bi__zero)) {
    return new _M0DTPB6ResultGURPC16bigint6BigIntRPC16bigint6BigIntERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16InvalidDimension("", "period", _M0MPC16bigint6BigInt7to__int(period)));
  }
  if (_M0IP016_24default__implPB7Compare2geGRPC16bigint6BigIntE(x, _M0FP39hoskinson9jenevelle12v5__parallax14bi__proof__min) && (_M0IP016_24default__implPB7Compare2leGRPC16bigint6BigIntE(x, _M0FP39hoskinson9jenevelle12v5__parallax14bi__proof__max) && (_M0IP016_24default__implPB7Compare2geGRPC16bigint6BigIntE(period, _M0FP39hoskinson9jenevelle12v5__parallax7bi__one) && _M0IP016_24default__implPB7Compare2leGRPC16bigint6BigIntE(period, _M0FP39hoskinson9jenevelle12v5__parallax14bi__proof__max)))) {
    const _bind$2 = _M0FP39hoskinson9jenevelle20v5__parallax__proofs28euclidean__div__mod__checked(_M0MPC16bigint6BigInt7to__int(x), _M0MPC16bigint6BigInt7to__int(period));
    const _ok = _bind$2._0;
    const _q = _bind$2._1;
    const _r = _bind$2._2;
    if (_ok) {
      return new _M0DTPB6ResultGURPC16bigint6BigIntRPC16bigint6BigIntERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok({ _0: _M0MPC16bigint6BigInt9from__int(_q), _1: _M0MPC16bigint6BigInt9from__int(_r) });
    }
    return _M0FP39hoskinson9jenevelle12v5__parallax27euclidean__div__mod__bigintN6constrS1993;
  }
  if (_M0IP016_24default__implPB7Compare2geGRPC16bigint6BigIntE(x, _M0FP39hoskinson9jenevelle12v5__parallax12bi__i64__min) && (_M0IP016_24default__implPB7Compare2leGRPC16bigint6BigIntE(x, _M0FP39hoskinson9jenevelle12v5__parallax12bi__i64__max) && _M0IP016_24default__implPB7Compare2leGRPC16bigint6BigIntE(period, _M0FP39hoskinson9jenevelle12v5__parallax12bi__i64__max))) {
    const xi = _M0MPC16bigint6BigInt9to__int64(x);
    const pi = _M0MPC16bigint6BigInt9to__int64(period);
    const q = _M0FP39hoskinson9jenevelle6canvas15floor__div__i64(xi, pi);
    const r = _M0FP39hoskinson9jenevelle6canvas15floor__mod__i64(xi, pi);
    return new _M0DTPB6ResultGURPC16bigint6BigIntRPC16bigint6BigIntERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok({ _0: _M0MPC16bigint6BigInt11from__int64(q), _1: _M0MPC16bigint6BigInt11from__int64(r) });
  }
  const q0 = _M0IPC16bigint6BigIntPB3Div3div(x, period);
  const r0 = _M0IPC16bigint6BigIntPB3Mod3mod(x, period);
  return _M0IP016_24default__implPB7Compare2ltGRPC16bigint6BigIntE(r0, _M0FP39hoskinson9jenevelle12v5__parallax8bi__zero) ? new _M0DTPB6ResultGURPC16bigint6BigIntRPC16bigint6BigIntERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok({ _0: _M0IPC16bigint6BigIntPB3Sub3sub(q0, _M0FP39hoskinson9jenevelle12v5__parallax7bi__one), _1: _M0IPC16bigint6BigIntPB3Add3add(r0, period) }) : new _M0DTPB6ResultGURPC16bigint6BigIntRPC16bigint6BigIntERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok({ _0: q0, _1: r0 });
}
function _M0MP39hoskinson9jenevelle12v5__parallax8Rational13floor__bigint(self) {
  const q = _M0IPC16bigint6BigIntPB3Div3div(self.num, self.den);
  const r = _M0IPC16bigint6BigIntPB3Mod3mod(self.num, self.den);
  return _M0IP016_24default__implPB7Compare2ltGRPC16bigint6BigIntE(r, _M0FP39hoskinson9jenevelle12v5__parallax8bi__zero) ? _M0IPC16bigint6BigIntPB3Sub3sub(q, _M0FP39hoskinson9jenevelle12v5__parallax7bi__one) : q;
}
function _M0MP39hoskinson9jenevelle12v5__parallax8Rational12is__negative(self) {
  return _M0IP016_24default__implPB7Compare2ltGRPC16bigint6BigIntE(self.num, _M0FP39hoskinson9jenevelle12v5__parallax8bi__zero);
}
function _M0FP39hoskinson9jenevelle12v5__parallax33compute__inclusive__chunk__window(layer_id, layer_left, vis_w, chunk_w, ahead) {
  if (chunk_w <= 0) {
    return new _M0DTPB6ResultGUiiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16InvalidDimension(layer_id, "chunk_w", chunk_w));
  }
  if (ahead < 2) {
    return new _M0DTPB6ResultGUiiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError17AheadBelowMinimum(layer_id, ahead));
  }
  if (_M0MP39hoskinson9jenevelle12v5__parallax8Rational12is__negative(vis_w)) {
    return new _M0DTPB6ResultGUiiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16InvalidDimension(layer_id, "vis_w", -1));
  }
  const left_int = _M0MP39hoskinson9jenevelle12v5__parallax8Rational13floor__bigint(layer_left);
  const right_int = _M0MP39hoskinson9jenevelle12v5__parallax8Rational13floor__bigint(_M0MP39hoskinson9jenevelle12v5__parallax8Rational3add(layer_left, vis_w));
  const span_int = _M0IPC16bigint6BigIntPB3Sub3sub(right_int, left_int);
  if (_M0IP016_24default__implPB7Compare2geGRPC16bigint6BigIntE(left_int, _M0FP39hoskinson9jenevelle12v5__parallax12bi__win__min) && (_M0IP016_24default__implPB7Compare2leGRPC16bigint6BigIntE(left_int, _M0FP39hoskinson9jenevelle12v5__parallax12bi__win__max) && (_M0IP016_24default__implPB7Compare2geGRPC16bigint6BigIntE(span_int, _M0FP39hoskinson9jenevelle12v5__parallax8bi__zero) && (_M0IP016_24default__implPB7Compare2leGRPC16bigint6BigIntE(span_int, _M0FP39hoskinson9jenevelle12v5__parallax12bi__win__max) && (chunk_w <= 1073741823 && ahead <= 268435455))))) {
    const _bind$2 = _M0FP39hoskinson9jenevelle20v5__parallax__proofs33inclusive__chunk__window__checked(_M0MPC16bigint6BigInt7to__int(left_int), _M0MPC16bigint6BigInt7to__int(span_int), chunk_w, ahead);
    const _ok = _bind$2._0;
    const _first = _bind$2._1;
    const _last = _bind$2._2;
    if (_ok) {
      return new _M0DTPB6ResultGUiiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok({ _0: _first, _1: _last });
    }
    return new _M0DTPB6ResultGUiiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16InvalidDimension(layer_id, "chunk_window", chunk_w));
  }
  const cw = _M0MPC16bigint6BigInt9from__int(chunk_w);
  const ah = _M0MPC16bigint6BigInt9from__int(ahead);
  const _bind$2 = _M0FP39hoskinson9jenevelle12v5__parallax27euclidean__div__mod__bigint(left_int, cw);
  const _bind$3 = _M0FP39hoskinson9jenevelle12v5__parallax27euclidean__div__mod__bigint(right_int, cw);
  if (_bind$2.$tag === 1) {
    const _Ok = _bind$2;
    const _x = _Ok._0;
    const _q0 = _x._0;
    if (_bind$3.$tag === 1) {
      const _Ok$2 = _bind$3;
      const _x$2 = _Ok$2._0;
      const _q1 = _x$2._0;
      const first_bi = _M0IPC16bigint6BigIntPB3Sub3sub(_q0, ah);
      const last_bi = _M0IPC16bigint6BigIntPB3Add3add(_q1, ah);
      return _M0IP016_24default__implPB7Compare2ltGRPC16bigint6BigIntE(first_bi, _M0FP39hoskinson9jenevelle12v5__parallax14bi__proof__min) || _M0IP016_24default__implPB7Compare2gtGRPC16bigint6BigIntE(last_bi, _M0FP39hoskinson9jenevelle12v5__parallax14bi__proof__max) ? new _M0DTPB6ResultGUiiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16CapacityExceeded(layer_id, _M0MPC16bigint6BigInt7to__int(_M0IPC16bigint6BigIntPB3Add3add(_M0IPC16bigint6BigIntPB3Sub3sub(last_bi, first_bi), _M0FP39hoskinson9jenevelle12v5__parallax7bi__one)), 0)) : new _M0DTPB6ResultGUiiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok({ _0: _M0MPC16bigint6BigInt7to__int(first_bi), _1: _M0MPC16bigint6BigInt7to__int(last_bi) });
    } else {
      const _Err = _bind$3;
      const _e = _Err._0;
      return new _M0DTPB6ResultGUiiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
    }
  } else {
    const _Err = _bind$2;
    const _e = _Err._0;
    return new _M0DTPB6ResultGUiiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
  }
}
function _M0FP39hoskinson9jenevelle12v5__parallax43compute__layer__origin__and__screen__offset(cam_center, viewport_extent, scroll_axis) {
  const half_v_num = viewport_extent.num;
  const half_v_den = _M0IPC16bigint6BigIntPB3Mul3mul(viewport_extent.den, _M0FP39hoskinson9jenevelle12v5__parallax7bi__two);
  const g = _M0FP39hoskinson9jenevelle12v5__parallax11bigint__gcd(half_v_num, half_v_den);
  const half_v_norm = new _M0TP39hoskinson9jenevelle12v5__parallax8Rational(_M0IPC16bigint6BigIntPB3Div3div(half_v_num, g), _M0IPC16bigint6BigIntPB3Div3div(half_v_den, g));
  const cam_edge = _M0MP39hoskinson9jenevelle12v5__parallax8Rational3sub(cam_center, half_v_norm);
  const layer_edge = _M0MP39hoskinson9jenevelle12v5__parallax8Rational3mul(cam_edge, scroll_axis);
  const layer_origin = _M0MP39hoskinson9jenevelle12v5__parallax8Rational3sub(cam_edge, layer_edge);
  const screen_offset = _M0MP39hoskinson9jenevelle12v5__parallax8Rational3neg(layer_edge);
  return { _0: layer_origin, _1: screen_offset };
}
function _M0FP39hoskinson9jenevelle12v5__parallax21compute__zoom__growth(layer_id, zoom, scroll_x) {
  if (!_M0MP39hoskinson9jenevelle12v5__parallax8Rational12is__positive(zoom)) {
    return _M0FP39hoskinson9jenevelle12v5__parallax21compute__zoom__growthN6constrS2050;
  }
  const grow = _M0MP39hoskinson9jenevelle12v5__parallax8Rational3add(_M0MP39hoskinson9jenevelle12v5__parallax8Rational3one(), _M0MP39hoskinson9jenevelle12v5__parallax8Rational3mul(_M0MP39hoskinson9jenevelle12v5__parallax8Rational3sub(zoom, _M0MP39hoskinson9jenevelle12v5__parallax8Rational3one()), scroll_x));
  if (!_M0MP39hoskinson9jenevelle12v5__parallax8Rational12is__positive(grow)) {
    return new _M0DTPB6ResultGURP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax8RationalERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError17NonPositiveGrowth(layer_id, "computed layer growth must be strictly positive"));
  }
  const _bind$2 = _M0MP39hoskinson9jenevelle12v5__parallax8Rational3div(grow, zoom);
  if (_bind$2.$tag === 0) {
    const _Err = _bind$2;
    const _e = _Err._0;
    return new _M0DTPB6ResultGURP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax8RationalERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
  } else {
    const _Ok = _bind$2;
    const _layer_scale = _Ok._0;
    return new _M0DTPB6ResultGURP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax8RationalERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok({ _0: grow, _1: _layer_scale });
  }
}
function _M0FP39hoskinson9jenevelle12v5__parallax11hex__nibble(ch) {
  return ch >= 48 && ch <= 57 ? ch - 48 | 0 : ch >= 97 && ch <= 102 ? 10 + (ch - 97 | 0) | 0 : ch >= 65 && ch <= 70 ? 10 + (ch - 65 | 0) | 0 : 0;
}
function _M0FP39hoskinson9jenevelle12v5__parallax16hex__prefix__u31(hex, start) {
  const arr = _M0MPC16string6String9to__array(hex);
  let acc = 0;
  let i = 0;
  while (true) {
    if (i < 7 && (start + i | 0) < arr.len) {
      const _tmp = acc << 4;
      const _bind$2 = start + i | 0;
      if (_bind$2 < 0 || _bind$2 >= arr.len) {
        $panic();
      }
      acc = _tmp | _M0FP39hoskinson9jenevelle12v5__parallax11hex__nibble(arr.buf[_bind$2]);
      i = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return acc < 0 ? -acc | 0 : acc;
}
function _M0FP39hoskinson9jenevelle12v5__parallax28deterministic__sparse__piece(layer_id, seed, chunk_idx, density_num, density_den, variant_count) {
  if (density_num <= 0 || (density_den <= 0 || variant_count <= 0)) {
    return _M0DTP39hoskinson9jenevelle12v5__parallax17SparseSlotContent5Empty__;
  }
  const key = `${layer_id}|${_M0MPC15int645Int6418to__string_2einner(seed, 10)}|${_M0MPC13int3Int18to__string_2einner(chunk_idx, 10)}`;
  const digest = _M0FP39hoskinson9jenevelle10v5__shader19sha256__string__hex(key);
  const h0 = _M0FP39hoskinson9jenevelle12v5__parallax16hex__prefix__u31(digest, 0);
  const h1 = _M0FP39hoskinson9jenevelle12v5__parallax16hex__prefix__u31(digest, 8);
  return density_num >= density_den || (h0 % density_den | 0) < density_num ? new _M0DTP39hoskinson9jenevelle12v5__parallax17SparseSlotContent5Piece(h1 % variant_count | 0) : _M0DTP39hoskinson9jenevelle12v5__parallax17SparseSlotContent5Empty__;
}
function _M0MP39hoskinson9jenevelle12v5__parallax8Rational12from__bigint(v) {
  return new _M0TP39hoskinson9jenevelle12v5__parallax8Rational(v, _M0FP39hoskinson9jenevelle12v5__parallax7bi__one);
}
function _M0FP39hoskinson9jenevelle12v5__parallax26euclidean__phase__rational(x, period) {
  if (_M0IP016_24default__implPB7Compare2leGRPC16bigint6BigIntE(period, _M0FP39hoskinson9jenevelle12v5__parallax8bi__zero)) {
    return new _M0DTPB6ResultGURPC16bigint6BigIntRP39hoskinson9jenevelle12v5__parallax8RationalERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16InvalidDimension("", "period", _M0MPC16bigint6BigInt7to__int(period)));
  }
  const floor_int = _M0MP39hoskinson9jenevelle12v5__parallax8Rational13floor__bigint(x);
  const frac = _M0MP39hoskinson9jenevelle12v5__parallax8Rational3sub(x, _M0MP39hoskinson9jenevelle12v5__parallax8Rational12from__bigint(floor_int));
  const _bind$2 = _M0FP39hoskinson9jenevelle12v5__parallax27euclidean__div__mod__bigint(floor_int, period);
  if (_bind$2.$tag === 0) {
    const _Err = _bind$2;
    const _e = _Err._0;
    return new _M0DTPB6ResultGURPC16bigint6BigIntRP39hoskinson9jenevelle12v5__parallax8RationalERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
  } else {
    const _Ok = _bind$2;
    const _x = _Ok._0;
    const _q = _x._0;
    const _rem_int = _x._1;
    return new _M0DTPB6ResultGURPC16bigint6BigIntRP39hoskinson9jenevelle12v5__parallax8RationalERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok({ _0: _q, _1: _M0MP39hoskinson9jenevelle12v5__parallax8Rational3add(_M0MP39hoskinson9jenevelle12v5__parallax8Rational12from__bigint(_rem_int), frac) });
  }
}
function _M0MP39hoskinson9jenevelle12v5__parallax14ChunkPoolState21live__sorted__indices(self) {
  const out = new _M0TPB5ArrayGiE([], 0);
  const _p = self.active_slots;
  let _tmp = _p.head;
  while (true) {
    const _p$2 = _tmp;
    if (_p$2 === undefined) {
      break;
    } else {
      const _p$3 = _p$2;
      const _p$4 = _p$3;
      const _p$5 = _p$4.key;
      const _p$6 = _p$4.next;
      _M0MPC15array5Array4pushGiE(out, _p$5);
      _tmp = _p$6;
      continue;
    }
  }
  _M0MPC15array5Array4sortGiE(out);
  return out;
}
function _M0FP39hoskinson9jenevelle12v5__parallax24reconcile__chunk__window(pool, first, last, mode) {
  if (!_M0FP39hoskinson9jenevelle12v5__parallax29check__window__fits__capacity(first, last, pool.max_capacity)) {
    const needed = last >= first ? (last - first | 0) + 1 | 0 : 0;
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax19ChunkReconcileDeltaRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16CapacityExceeded(pool.layer_id, needed, pool.max_capacity));
  }
  const staged_slots = new _M0TPB5ArrayGUiiEE([], 0);
  const staged_sprites = new _M0TPB5ArrayGUiiEE([], 0);
  const retained_slots = new _M0TPB5ArrayGiE([], 0);
  let temp_next_slot = pool.next_slot_id;
  let temp_next_sprite = pool.next_sprite_id;
  let staged_count = 0;
  let idx = first;
  while (true) {
    if (idx <= last) {
      if (_M0MPB3Map8containsGiiE(pool.active_slots, idx)) {
        _M0MPC15array5Array4pushGiE(retained_slots, idx);
      } else {
        const _bind$2 = pool.staging_fault_after;
        if (_bind$2 === undefined) {
        } else {
          const _Some = _bind$2;
          const _limit = _Some;
          if (staged_count >= _limit) {
            pool.rolled_back_stagings = pool.rolled_back_stagings + staged_slots.len | 0;
            return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax19ChunkReconcileDeltaRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError23StagingAllocationFailed(pool.layer_id, idx));
          }
        }
        const slot_id = temp_next_slot;
        temp_next_slot = temp_next_slot + 1 | 0;
        _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__parallax22ParallaxLayerPlacementE(staged_slots, { _0: idx, _1: slot_id });
        staged_count = staged_count + 1 | 0;
        let needs_sprite;
        switch (mode.$tag) {
          case 2: {
            needs_sprite = true;
            break;
          }
          case 3: {
            const _SparseChunks = mode;
            const _seed = _SparseChunks._2;
            const _density_num = _SparseChunks._3;
            const _density_den = _SparseChunks._4;
            const _variant_count = _SparseChunks._5;
            const _bind$3 = _M0FP39hoskinson9jenevelle12v5__parallax28deterministic__sparse__piece(pool.layer_id, _seed, idx, _density_num, _density_den, _variant_count);
            if (_bind$3.$tag === 1) {
              needs_sprite = true;
            } else {
              needs_sprite = false;
            }
            break;
          }
          default: {
            needs_sprite = false;
          }
        }
        if (needs_sprite) {
          const sprite_id = temp_next_sprite;
          temp_next_sprite = temp_next_sprite + 1 | 0;
          _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__parallax22ParallaxLayerPlacementE(staged_sprites, { _0: idx, _1: sprite_id });
        }
      }
      idx = idx + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const exiting = new _M0TPB5ArrayGiE([], 0);
  const _p = pool.active_slots;
  let _tmp = _p.head;
  while (true) {
    const _p$2 = _tmp;
    if (_p$2 === undefined) {
      break;
    } else {
      const _p$3 = _p$2;
      const _p$4 = _p$3;
      const _p$5 = _p$4.key;
      const _p$6 = _p$4.next;
      if (_p$5 < first || _p$5 > last) {
        _M0MPC15array5Array4pushGiE(exiting, _p$5);
      }
      _tmp = _p$6;
      continue;
    }
  }
  _M0MPC15array5Array4sortGiE(exiting);
  const freed_slots = new _M0TPB5ArrayGiE([], 0);
  const freed_sprites = new _M0TPB5ArrayGiE([], 0);
  const _bind$2 = exiting.len;
  const _bind$3 = exiting.buf;
  let _tmp$2 = 0;
  while (true) {
    const _ = _tmp$2;
    if (_ < _bind$2) {
      const old_idx = _bind$3[_];
      const _bind$4 = _M0MPB3Map3getGiiE(pool.active_slots, old_idx);
      if (_bind$4 === undefined) {
        pool.double_free_violations = pool.double_free_violations + 1 | 0;
      } else {
        const _Some = _bind$4;
        const _slot_id = _Some;
        _M0MPB3Map6removeGiiE(pool.active_slots, old_idx);
        _M0MPB3Map6removeGibE(pool.outbound_live_slot_ids, _slot_id);
        _M0MPC15array5Array4pushGiE(freed_slots, old_idx);
        if (pool.initial_filled) {
          pool.post_fill_slot_frees = pool.post_fill_slot_frees + 1 | 0;
        }
      }
      const _bind$5 = _M0MPB3Map3getGiiE(pool.active_sprites, old_idx);
      if (_bind$5 === undefined) {
      } else {
        _M0MPB3Map6removeGiiE(pool.active_sprites, old_idx);
        _M0MPC15array5Array4pushGiE(freed_sprites, old_idx);
        if (pool.initial_filled) {
          pool.post_fill_sprite_frees = pool.post_fill_sprite_frees + 1 | 0;
        }
      }
      _tmp$2 = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const spawned_slots = new _M0TPB5ArrayGiE([], 0);
  const spawned_sprites = new _M0TPB5ArrayGiE([], 0);
  pool.next_slot_id = temp_next_slot;
  pool.next_sprite_id = temp_next_sprite;
  const _bind$4 = staged_slots.len;
  const _bind$5 = staged_slots.buf;
  let _tmp$3 = 0;
  while (true) {
    const _ = _tmp$3;
    if (_ < _bind$4) {
      const pair = _bind$5[_];
      const _new_idx = pair._0;
      const _slot_id = pair._1;
      _M0MPB3Map3setGiiE(pool.active_slots, _new_idx, _slot_id);
      _M0MPC15array5Array4pushGiE(spawned_slots, _new_idx);
      pool.total_slot_allocations = pool.total_slot_allocations + 1 | 0;
      if (pool.initial_filled) {
        pool.post_fill_slot_spawns = pool.post_fill_slot_spawns + 1 | 0;
        _M0MPB3Map3setGibE(pool.outbound_live_slot_ids, _slot_id, true);
      } else {
        _M0MPB3Map3setGibE(pool.initial_slot_ids, _slot_id, true);
      }
      _tmp$3 = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const _bind$6 = staged_sprites.len;
  const _bind$7 = staged_sprites.buf;
  let _tmp$4 = 0;
  while (true) {
    const _ = _tmp$4;
    if (_ < _bind$6) {
      const pair = _bind$7[_];
      const _new_idx = pair._0;
      const _sprite_id = pair._1;
      _M0MPB3Map3setGiiE(pool.active_sprites, _new_idx, _sprite_id);
      _M0MPC15array5Array4pushGiE(spawned_sprites, _new_idx);
      pool.total_sprite_allocations = pool.total_sprite_allocations + 1 | 0;
      if (pool.initial_filled) {
        pool.post_fill_sprite_spawns = pool.post_fill_sprite_spawns + 1 | 0;
      }
      _tmp$4 = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  if (!pool.initial_filled) {
    pool.initial_filled = true;
    pool.initial_indices = _M0MP39hoskinson9jenevelle12v5__parallax14ChunkPoolState21live__sorted__indices(pool);
  }
  const _p$2 = pool.active_slots;
  const _tmp$5 = _p$2.size;
  const _p$3 = pool.active_sprites;
  return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax19ChunkReconcileDeltaRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(new _M0TP39hoskinson9jenevelle12v5__parallax19ChunkReconcileDelta(first, last, _tmp$5, _p$3.size, retained_slots, spawned_slots, freed_slots, spawned_sprites, freed_sprites));
}
function _M0FP39hoskinson9jenevelle12v5__parallax27strip__chunk__offset__exact(layer_id, chunk_idx, strip_w, chunk_w) {
  if (strip_w <= 0) {
    return new _M0DTPB6ResultGURPC16bigint6BigIntiiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16InvalidDimension(layer_id, "strip_w", strip_w));
  }
  if (chunk_w <= 0) {
    return new _M0DTPB6ResultGURPC16bigint6BigIntiiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16InvalidDimension(layer_id, "chunk_w", chunk_w));
  }
  if (!_M0FP39hoskinson9jenevelle20v5__parallax__proofs23strip__chunk__divisible(strip_w, chunk_w)) {
    return new _M0DTPB6ResultGURPC16bigint6BigIntiiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError21NonDividingChunkWidth(layer_id, strip_w, chunk_w));
  }
  if (_M0IP016_24default__implPB7Compare2geGRPC16bigint6BigIntE(chunk_idx, _M0FP39hoskinson9jenevelle12v5__parallax14bi__proof__min) && _M0IP016_24default__implPB7Compare2leGRPC16bigint6BigIntE(chunk_idx, _M0FP39hoskinson9jenevelle12v5__parallax14bi__proof__max)) {
    const _bind$2 = _M0FP39hoskinson9jenevelle20v5__parallax__proofs29chunk__strip__offset__checked(_M0MPC16bigint6BigInt7to__int(chunk_idx), strip_w, chunk_w);
    const _ok = _bind$2._0;
    const _wrap_q = _bind$2._1;
    const _slot = _bind$2._2;
    const _offset = _bind$2._3;
    if (_ok) {
      return new _M0DTPB6ResultGURPC16bigint6BigIntiiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok({ _0: _M0MPC16bigint6BigInt9from__int(_wrap_q), _1: _slot, _2: _offset });
    }
    return new _M0DTPB6ResultGURPC16bigint6BigIntiiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError21NonDividingChunkWidth(layer_id, strip_w, chunk_w));
  }
  const count = _M0MPC16bigint6BigInt9from__int(strip_w / chunk_w | 0);
  const _bind$2 = _M0FP39hoskinson9jenevelle12v5__parallax27euclidean__div__mod__bigint(chunk_idx, count);
  if (_bind$2.$tag === 0) {
    const _Err = _bind$2;
    const _e = _Err._0;
    return new _M0DTPB6ResultGURPC16bigint6BigIntiiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
  } else {
    const _Ok = _bind$2;
    const _x = _Ok._0;
    const _wrap_q = _x._0;
    const _slot_bi = _x._1;
    const _bind$3 = _M0FP39hoskinson9jenevelle20v5__parallax__proofs29chunk__strip__offset__checked(_M0MPC16bigint6BigInt7to__int(_slot_bi), strip_w, chunk_w);
    const _ok = _bind$3._0;
    const _slot = _bind$3._2;
    const _offset = _bind$3._3;
    return _ok ? new _M0DTPB6ResultGURPC16bigint6BigIntiiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok({ _0: _wrap_q, _1: _slot, _2: _offset }) : new _M0DTPB6ResultGURPC16bigint6BigIntiiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError21NonDividingChunkWidth(layer_id, strip_w, chunk_w));
  }
}
function _M0MP39hoskinson9jenevelle12v5__parallax14ChunkPoolState18can__stage__window(self, first, last) {
  if (!_M0FP39hoskinson9jenevelle12v5__parallax29check__window__fits__capacity(first, last, self.max_capacity)) {
    const needed = last >= first ? (last - first | 0) + 1 | 0 : 0;
    return new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16CapacityExceeded(self.layer_id, needed, self.max_capacity));
  }
  const _bind$2 = self.staging_fault_after;
  if (_bind$2 === undefined) {
    return new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(undefined);
  } else {
    const _Some = _bind$2;
    const _limit = _Some;
    let needed_new = 0;
    let idx = first;
    while (true) {
      if (idx <= last) {
        if (!_M0MPB3Map8containsGiiE(self.active_slots, idx)) {
          if (needed_new >= _limit) {
            self.rolled_back_stagings = self.rolled_back_stagings + needed_new | 0;
            return new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError23StagingAllocationFailed(self.layer_id, idx));
          }
          needed_new = needed_new + 1 | 0;
        }
        idx = idx + 1 | 0;
        continue;
      } else {
        break;
      }
    }
    return new _M0DTPB6ResultGuRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(undefined);
  }
}
function _M0MP39hoskinson9jenevelle12v5__parallax8Rational12ceil__bigint(self) {
  const q = _M0IPC16bigint6BigIntPB3Div3div(self.num, self.den);
  const r = _M0IPC16bigint6BigIntPB3Mod3mod(self.num, self.den);
  return _M0IP016_24default__implPB7Compare2gtGRPC16bigint6BigIntE(r, _M0FP39hoskinson9jenevelle12v5__parallax8bi__zero) ? _M0IPC16bigint6BigIntPB3Add3add(q, _M0FP39hoskinson9jenevelle12v5__parallax7bi__one) : q;
}
function _M0FP39hoskinson9jenevelle12v5__parallax13bigint__pow10(exp) {
  let acc = _M0FP39hoskinson9jenevelle12v5__parallax7bi__one;
  let base = _M0FP39hoskinson9jenevelle12v5__parallax7bi__ten;
  let e = exp;
  while (true) {
    if (e > 0) {
      if ((e % 2 | 0) === 1) {
        acc = _M0IPC16bigint6BigIntPB3Mul3mul(acc, base);
      }
      base = _M0IPC16bigint6BigIntPB3Mul3mul(base, base);
      e = e / 2 | 0;
      continue;
    } else {
      break;
    }
  }
  return acc;
}
function _M0FP39hoskinson9jenevelle12v5__parallax27bigint__to__double__checked(field, v) {
  if (_M0IPC16bigint6BigIntPB2Eq5equal(v, _M0FP39hoskinson9jenevelle12v5__parallax8bi__zero)) {
    return _M0FP39hoskinson9jenevelle12v5__parallax27bigint__to__double__checkedN6constrS2188;
  }
  const neg = _M0IP016_24default__implPB7Compare2ltGRPC16bigint6BigIntE(v, _M0FP39hoskinson9jenevelle12v5__parallax8bi__zero);
  let rem = _M0FP39hoskinson9jenevelle12v5__parallax11bigint__abs(v);
  const base_bi = _M0MPC16bigint6BigInt9from__int(1000000000);
  const chunks = new _M0TPB5ArrayGiE([], 0);
  while (true) {
    if (_M0IP016_24default__implPB7Compare2gtGRPC16bigint6BigIntE(rem, _M0FP39hoskinson9jenevelle12v5__parallax8bi__zero)) {
      const c = _M0MPC16bigint6BigInt7to__int(_M0IPC16bigint6BigIntPB3Mod3mod(rem, base_bi));
      _M0MPC15array5Array4pushGiE(chunks, c);
      rem = _M0IPC16bigint6BigIntPB3Div3div(rem, base_bi);
      if (chunks.len > 35) {
        return new _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError14NonFiniteInput(field));
      }
      continue;
    } else {
      break;
    }
  }
  let acc = 0;
  let i = chunks.len - 1 | 0;
  while (true) {
    if (i >= 0) {
      const _tmp = acc * 1000000000;
      const _bind$2 = i;
      if (_bind$2 < 0 || _bind$2 >= chunks.len) {
        $panic();
      }
      acc = _tmp + (chunks.buf[_bind$2] + 0);
      if (!_M0FP39hoskinson9jenevelle12v5__parallax18is__finite__double(acc)) {
        return new _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError14NonFiniteInput(field));
      }
      i = i - 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return new _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(neg ? -acc : acc);
}
function _M0MP39hoskinson9jenevelle12v5__parallax8Rational19to__double__checked(self, field) {
  const q = _M0IPC16bigint6BigIntPB3Div3div(self.num, self.den);
  const r = _M0IPC16bigint6BigIntPB3Mod3mod(self.num, self.den);
  const _bind$2 = _M0FP39hoskinson9jenevelle12v5__parallax27bigint__to__double__checked(field, q);
  let q_f;
  if (_bind$2.$tag === 1) {
    const _Ok = _bind$2;
    q_f = _Ok._0;
  } else {
    const _Err = _bind$2;
    const _e = _Err._0;
    return new _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
  }
  if (_M0IPC16bigint6BigIntPB2Eq5equal(r, _M0FP39hoskinson9jenevelle12v5__parallax8bi__zero)) {
    return new _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(q_f);
  }
  const scale = _M0FP39hoskinson9jenevelle12v5__parallax13bigint__pow10(15);
  const scaled = _M0IPC16bigint6BigIntPB3Div3div(_M0IPC16bigint6BigIntPB3Mul3mul(r, scale), self.den);
  const _bind$3 = _M0FP39hoskinson9jenevelle12v5__parallax27bigint__to__double__checked(field, scaled);
  let frac_f;
  if (_bind$3.$tag === 1) {
    const _Ok = _bind$3;
    const _v = _Ok._0;
    frac_f = _v / 1e+15;
  } else {
    const _Err = _bind$3;
    const _e = _Err._0;
    return new _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
  }
  const out = q_f + frac_f;
  return !_M0FP39hoskinson9jenevelle12v5__parallax18is__finite__double(out) ? new _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError14NonFiniteInput(field)) : new _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(out);
}
function _M0MP39hoskinson9jenevelle12v5__parallax8Rational4zero() {
  return new _M0TP39hoskinson9jenevelle12v5__parallax8Rational(_M0FP39hoskinson9jenevelle12v5__parallax8bi__zero, _M0FP39hoskinson9jenevelle12v5__parallax7bi__one);
}
function _M0MP39hoskinson9jenevelle12v5__parallax15ParallaxPlanner13commit__frame(self, snapshot, sky_lut) {
  const _bind$2 = _M0FP39hoskinson9jenevelle10v5__render22validate__frame__input(snapshot.frame);
  if (_bind$2.$tag === 0) {
    return _M0MP39hoskinson9jenevelle12v5__parallax15ParallaxPlanner13commit__frameN6constrS2220;
  }
  if (snapshot.frame.scene_ticket < self.last_scene_ticket) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError18StaleFrameRevision(self.last_scene_ticket, snapshot.frame.scene_ticket));
  }
  if (snapshot.frame.renderer_generation < self.last_renderer_generation) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError23StaleRendererGeneration(self.last_renderer_generation, snapshot.frame.renderer_generation));
  }
  if (snapshot.viewport.snapshot_id < self.last_viewport_snapshot_id) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError21StaleViewportSnapshot(self.last_viewport_snapshot_id, snapshot.viewport.snapshot_id));
  }
  if (snapshot.viewport.css_width <= 0 || (snapshot.viewport.css_height <= 0 || (snapshot.viewport.backing_width <= 0 || (snapshot.viewport.backing_height <= 0 || (!_M0FP39hoskinson9jenevelle12v5__parallax18is__finite__double(snapshot.viewport.dpr) || snapshot.viewport.dpr <= 0))))) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16InvalidDimension("", "viewport", snapshot.viewport.backing_width));
  }
  const _bind$3 = snapshot.haze_strength_override;
  if (_bind$3.$tag === 1) {
    const _Some = _bind$3;
    const _s = _Some._0;
    if (!_M0FP39hoskinson9jenevelle12v5__parallax18is__finite__double(_s)) {
      return _M0MP39hoskinson9jenevelle12v5__parallax15ParallaxPlanner13commit__frameN6constrS2222;
    }
  }
  if (!_M0MP39hoskinson9jenevelle12v5__parallax8Rational12is__positive(snapshot.zoom)) {
    return _M0MP39hoskinson9jenevelle12v5__parallax15ParallaxPlanner13commit__frameN6constrS2224;
  }
  const view_w = _M0MP39hoskinson9jenevelle12v5__parallax8Rational9from__int(snapshot.viewport.css_width);
  const view_h = _M0MP39hoskinson9jenevelle12v5__parallax8Rational9from__int(snapshot.viewport.css_height);
  const dpr = snapshot.viewport.dpr;
  const placements = new _M0TPB5ArrayGRP39hoskinson9jenevelle12v5__parallax22ParallaxLayerPlacementE([], 0);
  const pending_windows = new _M0TPB5ArrayGUsiiRP39hoskinson9jenevelle12v5__parallax12ParallaxModeEE([], 0);
  const _bind$4 = self.layers;
  const _bind$5 = _bind$4.len;
  const _bind$6 = _bind$4.buf;
  let _tmp = 0;
  while (true) {
    const _ = _tmp;
    if (_ < _bind$5) {
      const layer = _bind$6[_];
      const _bind$7 = _M0FP39hoskinson9jenevelle12v5__parallax21compute__zoom__growth(layer.layer_id, snapshot.zoom, layer.scroll_x);
      let _bind$8;
      if (_bind$7.$tag === 1) {
        const _Ok = _bind$7;
        _bind$8 = _Ok._0;
      } else {
        const _Err = _bind$7;
        const _e = _Err._0;
        return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
      }
      const _grow = _bind$8._0;
      const _layer_scale = _bind$8._1;
      const _bind$9 = _M0FP39hoskinson9jenevelle12v5__parallax32compute__axis__visible__interval(layer.layer_id, snapshot.center_x, view_w, layer.scroll_x, _grow);
      let _bind$10;
      if (_bind$9.$tag === 1) {
        const _Ok = _bind$9;
        _bind$10 = _Ok._0;
      } else {
        const _Err = _bind$9;
        const _e = _Err._0;
        return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
      }
      const _pivot_x = _bind$10._0;
      const _vis_left_x = _bind$10._1;
      const _vis_right_x = _bind$10._2;
      const _bind$11 = _M0FP39hoskinson9jenevelle12v5__parallax32compute__axis__visible__interval(layer.layer_id, snapshot.center_y, view_h, layer.scroll_y, _grow);
      let _bind$12;
      if (_bind$11.$tag === 1) {
        const _Ok = _bind$11;
        _bind$12 = _Ok._0;
      } else {
        const _Err = _bind$11;
        const _e = _Err._0;
        return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
      }
      const _pivot_y = _bind$12._0;
      const _vis_top_y = _bind$12._1;
      const _vis_bottom_y = _bind$12._2;
      const vis_w = _M0MP39hoskinson9jenevelle12v5__parallax8Rational3sub(_vis_right_x, _vis_left_x);
      const _bind$13 = _M0FP39hoskinson9jenevelle12v5__parallax43compute__layer__origin__and__screen__offset(snapshot.center_x, view_w, layer.scroll_x);
      const _layer_origin_x = _bind$13._0;
      const _screen_offset_x = _bind$13._1;
      const _bind$14 = _M0FP39hoskinson9jenevelle12v5__parallax43compute__layer__origin__and__screen__offset(snapshot.center_y, view_h, layer.scroll_y);
      const _layer_origin_y = _bind$14._0;
      const _screen_offset_y = _bind$14._1;
      const _bind$15 = _M0MP39hoskinson9jenevelle12v5__parallax8Rational19to__double__checked(_screen_offset_x, "screen_offset_x");
      let screen_off_x_f;
      if (_bind$15.$tag === 1) {
        const _Ok = _bind$15;
        screen_off_x_f = _Ok._0;
      } else {
        const _Err = _bind$15;
        const _e = _Err._0;
        return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
      }
      const _bind$16 = _M0MP39hoskinson9jenevelle12v5__parallax8Rational19to__double__checked(_screen_offset_y, "screen_offset_y");
      let screen_off_y_f;
      if (_bind$16.$tag === 1) {
        const _Ok = _bind$16;
        screen_off_y_f = _Ok._0;
      } else {
        const _Err = _bind$16;
        const _e = _Err._0;
        return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
      }
      const backing_offset_x = screen_off_x_f * dpr;
      const backing_offset_y = screen_off_y_f * dpr;
      if (!_M0FP39hoskinson9jenevelle12v5__parallax18is__finite__double(backing_offset_x) || !_M0FP39hoskinson9jenevelle12v5__parallax18is__finite__double(backing_offset_y)) {
        return _M0MP39hoskinson9jenevelle12v5__parallax15ParallaxPlanner13commit__frameN6constrS2226;
      }
      let phase_x_q = _M0FP39hoskinson9jenevelle12v5__parallax8bi__zero;
      let phase_x_r = _M0MP39hoskinson9jenevelle12v5__parallax8Rational4zero();
      let phase_y_q = _M0FP39hoskinson9jenevelle12v5__parallax8bi__zero;
      let phase_y_r = _M0MP39hoskinson9jenevelle12v5__parallax8Rational4zero();
      let chunk_first = undefined;
      let chunk_last = undefined;
      let cap_bound = undefined;
      let repeat_spans_x = undefined;
      const _bind$17 = layer.mode;
      switch (_bind$17.$tag) {
        case 0: {
          break;
        }
        case 1: {
          const _Repeat = _bind$17;
          const _period_x = _Repeat._0;
          const _period_y = _Repeat._1;
          const _repeat_x = _Repeat._2;
          const _repeat_y = _Repeat._3;
          const _spare_copies = _Repeat._4;
          if (_repeat_x) {
            const _bind$18 = _M0FP39hoskinson9jenevelle12v5__parallax26euclidean__phase__rational(_vis_left_x, _M0MPC16bigint6BigInt9from__int(_period_x));
            if (_bind$18.$tag === 0) {
              const _Err = _bind$18;
              const _e = _Err._0;
              return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
            } else {
              const _Ok = _bind$18;
              const _x = _Ok._0;
              const _q = _x._0;
              const _r = _x._1;
              phase_x_q = _q;
              phase_x_r = _r;
            }
            const _bind$19 = _M0MP39hoskinson9jenevelle12v5__parallax8Rational3div(vis_w, _M0MP39hoskinson9jenevelle12v5__parallax8Rational9from__int(_period_x));
            let tiles_needed_bi;
            if (_bind$19.$tag === 1) {
              const _Ok = _bind$19;
              const _q = _Ok._0;
              tiles_needed_bi = _M0MP39hoskinson9jenevelle12v5__parallax8Rational12ceil__bigint(_q);
            } else {
              const _Err = _bind$19;
              const _e = _Err._0;
              return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
            }
            if (_M0IP016_24default__implPB7Compare2gtGRPC16bigint6BigIntE(tiles_needed_bi, _M0FP39hoskinson9jenevelle12v5__parallax12bi__win__max)) {
              return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16CapacityExceeded(layer.layer_id, 536870911, self.profile.max_visible_width));
            }
            repeat_spans_x = (_M0MPC16bigint6BigInt7to__int(tiles_needed_bi) + 1 | 0) + (Math.imul(2, _spare_copies) | 0) | 0;
          }
          if (_repeat_y) {
            const _bind$18 = _M0FP39hoskinson9jenevelle12v5__parallax26euclidean__phase__rational(_M0MP39hoskinson9jenevelle12v5__parallax8Rational3add(_vis_top_y, layer.vertical_offset_px), _M0MPC16bigint6BigInt9from__int(_period_y));
            if (_bind$18.$tag === 0) {
              const _Err = _bind$18;
              const _e = _Err._0;
              return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
            } else {
              const _Ok = _bind$18;
              const _x = _Ok._0;
              const _q = _x._0;
              const _r = _x._1;
              phase_y_q = _q;
              phase_y_r = _r;
            }
          }
          break;
        }
        case 2: {
          const _StripChunks = _bind$17;
          const _strip_w = _StripChunks._0;
          const _chunk_w = _StripChunks._1;
          const _ahead = _StripChunks._2;
          const _repeat_y$2 = _StripChunks._3;
          const _period_y$2 = _StripChunks._4;
          const _bind$18 = _M0FP39hoskinson9jenevelle12v5__parallax26euclidean__phase__rational(_vis_left_x, _M0MPC16bigint6BigInt9from__int(_strip_w));
          if (_bind$18.$tag === 0) {
            const _Err = _bind$18;
            const _e = _Err._0;
            return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
          } else {
            const _Ok = _bind$18;
            const _x = _Ok._0;
            const _q = _x._0;
            const _r = _x._1;
            phase_x_q = _q;
            phase_x_r = _r;
          }
          if (_repeat_y$2) {
            const _bind$19 = _M0FP39hoskinson9jenevelle12v5__parallax26euclidean__phase__rational(_M0MP39hoskinson9jenevelle12v5__parallax8Rational3add(_vis_top_y, layer.vertical_offset_px), _M0MPC16bigint6BigInt9from__int(_period_y$2));
            if (_bind$19.$tag === 0) {
              const _Err = _bind$19;
              const _e = _Err._0;
              return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
            } else {
              const _Ok = _bind$19;
              const _x = _Ok._0;
              const _q = _x._0;
              const _r = _x._1;
              phase_y_q = _q;
              phase_y_r = _r;
            }
          }
          const _bind$19 = _M0FP39hoskinson9jenevelle12v5__parallax33compute__inclusive__chunk__window(layer.layer_id, _vis_left_x, vis_w, _chunk_w, _ahead);
          let _bind$20;
          if (_bind$19.$tag === 1) {
            const _Ok = _bind$19;
            _bind$20 = _Ok._0;
          } else {
            const _Err = _bind$19;
            const _e = _Err._0;
            return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
          }
          const _first = _bind$20._0;
          const _last = _bind$20._1;
          const _bind$21 = _M0MPB3Map3getGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(self.chunk_pools, layer.layer_id);
          let pool;
          if (_bind$21 === undefined) {
            return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16CapacityExceeded(layer.layer_id, 0, 0));
          } else {
            const _Some = _bind$21;
            pool = _Some;
          }
          if (!_M0FP39hoskinson9jenevelle12v5__parallax29check__window__fits__capacity(_first, _last, pool.max_capacity)) {
            return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16CapacityExceeded(layer.layer_id, (_last - _first | 0) + 1 | 0, pool.max_capacity));
          }
          chunk_first = _first;
          chunk_last = _last;
          cap_bound = pool.max_capacity;
          _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__parallax22ParallaxLayerPlacementE(pending_windows, { _0: layer.layer_id, _1: _first, _2: _last, _3: layer.mode });
          break;
        }
        default: {
          const _SparseChunks = _bind$17;
          const _chunk_w$2 = _SparseChunks._0;
          const _ahead$2 = _SparseChunks._1;
          const _bind$22 = _M0FP39hoskinson9jenevelle12v5__parallax26euclidean__phase__rational(_vis_left_x, _M0MPC16bigint6BigInt9from__int(_chunk_w$2));
          if (_bind$22.$tag === 0) {
            const _Err = _bind$22;
            const _e = _Err._0;
            return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
          } else {
            const _Ok = _bind$22;
            const _x = _Ok._0;
            const _q = _x._0;
            const _r = _x._1;
            phase_x_q = _q;
            phase_x_r = _r;
          }
          const _bind$23 = _M0FP39hoskinson9jenevelle12v5__parallax33compute__inclusive__chunk__window(layer.layer_id, _vis_left_x, vis_w, _chunk_w$2, _ahead$2);
          let _bind$24;
          if (_bind$23.$tag === 1) {
            const _Ok = _bind$23;
            _bind$24 = _Ok._0;
          } else {
            const _Err = _bind$23;
            const _e = _Err._0;
            return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
          }
          const _first$2 = _bind$24._0;
          const _last$2 = _bind$24._1;
          const _bind$25 = _M0MPB3Map3getGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(self.chunk_pools, layer.layer_id);
          let pool$2;
          if (_bind$25 === undefined) {
            return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16CapacityExceeded(layer.layer_id, 0, 0));
          } else {
            const _Some = _bind$25;
            pool$2 = _Some;
          }
          if (!_M0FP39hoskinson9jenevelle12v5__parallax29check__window__fits__capacity(_first$2, _last$2, pool$2.max_capacity)) {
            return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError16CapacityExceeded(layer.layer_id, (_last$2 - _first$2 | 0) + 1 | 0, pool$2.max_capacity));
          }
          chunk_first = _first$2;
          chunk_last = _last$2;
          cap_bound = pool$2.max_capacity;
          _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__parallax22ParallaxLayerPlacementE(pending_windows, { _0: layer.layer_id, _1: _first$2, _2: _last$2, _3: layer.mode });
        }
      }
      const skip_draw = !layer.haze.has_visible_art;
      _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__parallax22ParallaxLayerPlacementE(placements, new _M0TP39hoskinson9jenevelle12v5__parallax22ParallaxLayerPlacement(layer.layer_id, layer.plane, layer.z_order, layer.authored_ordinal, _grow, _layer_scale, _pivot_x, _pivot_y, _vis_left_x, _vis_right_x, _vis_top_y, _vis_bottom_y, _layer_origin_x, _layer_origin_y, _screen_offset_x, _screen_offset_y, backing_offset_x, backing_offset_y, phase_x_q, phase_x_r, phase_y_q, phase_y_r, chunk_first, chunk_last, cap_bound, repeat_spans_x, skip_draw));
      _tmp = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const draws = new _M0TPB5ArrayGRP39hoskinson9jenevelle12v5__parallax18ParallaxDrawRecordE([], 0);
  const view_w_f = snapshot.viewport.css_width + 0;
  const view_h_f = snapshot.viewport.css_height + 0;
  let li = 0;
  while (true) {
    if (li < self.layers.len) {
      const _bind$7 = self.layers;
      const _bind$8 = li;
      if (_bind$8 < 0 || _bind$8 >= _bind$7.len) {
        $panic();
      }
      const layer = _bind$7.buf[_bind$8];
      const _bind$9 = li;
      if (_bind$9 < 0 || _bind$9 >= placements.len) {
        $panic();
      }
      const place = placements.buf[_bind$9];
      li = li + 1 | 0;
      if (place.skip_draw) {
        continue;
      }
      const bypass = layer.bypass_haze || _M0IP39hoskinson9jenevelle12v5__parallax13ParallaxPlanePB2Eq5equal(layer.plane, 2);
      let eff_strength;
      if (bypass) {
        eff_strength = 0;
      } else {
        const _bind$10 = snapshot.haze_strength_override;
        if (_bind$10.$tag === 1) {
          const _Some = _bind$10;
          eff_strength = _Some._0;
        } else {
          eff_strength = layer.haze.strength;
        }
      }
      const eff_mode = bypass ? 0 : layer.haze.mode;
      const _bind$10 = _M0MP39hoskinson9jenevelle12v5__parallax8Rational19to__double__checked(place.grow_exact, "grow");
      let grow_f;
      if (_bind$10.$tag === 1) {
        const _Ok = _bind$10;
        grow_f = _Ok._0;
      } else {
        const _Err = _bind$10;
        const _e = _Err._0;
        return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
      }
      const _bind$11 = _M0MP39hoskinson9jenevelle12v5__parallax8Rational19to__double__checked(layer.vertical_offset_px, "vertical_offset_px");
      let vert_off_f;
      if (_bind$11.$tag === 1) {
        const _Ok = _bind$11;
        vert_off_f = _Ok._0;
      } else {
        const _Err = _bind$11;
        const _e = _Err._0;
        return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
      }
      const _bind$12 = _M0FP39hoskinson9jenevelle12v5__parallax23resolve__atlas__v__rect(layer);
      const _atlas_uv_off_y = _bind$12._0;
      const _atlas_uv_scale_y = _bind$12._1;
      const _atlas_tex_h = _bind$12._2;
      const _bind$13 = layer.mode;
      switch (_bind$13.$tag) {
        case 0: {
          const _bind$14 = _M0MP39hoskinson9jenevelle12v5__parallax8Rational19to__double__checked(place.visible_left_x, "visible_left_x");
          let vis_left_f;
          if (_bind$14.$tag === 1) {
            const _Ok = _bind$14;
            vis_left_f = _Ok._0;
          } else {
            const _Err = _bind$14;
            const _e = _Err._0;
            return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
          }
          const _bind$15 = _M0MP39hoskinson9jenevelle12v5__parallax8Rational19to__double__checked(place.visible_top_y, "visible_top_y");
          let vis_top_f;
          if (_bind$15.$tag === 1) {
            const _Ok = _bind$15;
            vis_top_f = _Ok._0;
          } else {
            const _Err = _bind$15;
            const _e = _Err._0;
            return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
          }
          const local_x = -vis_left_f * grow_f;
          const local_y = (-vis_top_f + vert_off_f) * grow_f;
          const draw_h = layer.haze.atlas_offset_y > 0 || _atlas_tex_h > layer.art_height ? (layer.art_height + 0) * (layer.art_scale + 0) * grow_f : view_h_f;
          const _bind$16 = _M0FP39hoskinson9jenevelle12v5__parallax26pack__parallax__layer__ubo(local_x, local_y, view_w_f, draw_h, 0, _atlas_uv_off_y, 1, _atlas_uv_scale_y, layer.haze.amount, layer.haze.mist, eff_strength, eff_mode, layer.haze.art_top, layer.haze.art_bottom, layer.haze.art_height, 0);
          let ubo;
          if (_bind$16.$tag === 1) {
            const _Ok = _bind$16;
            ubo = _Ok._0;
          } else {
            const _Err = _bind$16;
            const _e = _Err._0;
            return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
          }
          _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__parallax22ParallaxLayerPlacementE(draws, new _M0TP39hoskinson9jenevelle12v5__parallax18ParallaxDrawRecord(layer.layer_id, layer.asset_id, layer.asset_sha256, layer.plane, layer.z_order, layer.authored_ordinal, layer.art_scale, Math.fround(local_x), Math.fround(local_y), Math.fround(view_w_f), Math.fround(draw_h), Math.fround(0), Math.fround(_atlas_uv_off_y), Math.fround(1), Math.fround(_atlas_uv_scale_y), false, false, eff_mode, Math.fround(layer.haze.amount), Math.fround(layer.haze.mist), Math.fround(eff_strength), layer.haze.art_top, layer.haze.art_bottom, layer.haze.art_height, layer.haze.atlas_offset_y, _atlas_tex_h, undefined, undefined, ubo));
          break;
        }
        case 1: {
          const _Repeat = _bind$13;
          const _period_x = _Repeat._0;
          const _period_y = _Repeat._1;
          const _repeat_x = _Repeat._2;
          const _repeat_y = _Repeat._3;
          const _bind$17 = _M0MP39hoskinson9jenevelle12v5__parallax8Rational19to__double__checked(place.phase_x_r, "phase_x_r");
          let phase_x_f;
          if (_bind$17.$tag === 1) {
            const _Ok = _bind$17;
            phase_x_f = _Ok._0;
          } else {
            const _Err = _bind$17;
            const _e = _Err._0;
            return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
          }
          const _bind$18 = _M0MP39hoskinson9jenevelle12v5__parallax8Rational19to__double__checked(place.phase_y_r, "phase_y_r");
          let phase_y_f;
          if (_bind$18.$tag === 1) {
            const _Ok = _bind$18;
            phase_y_f = _Ok._0;
          } else {
            const _Err = _bind$18;
            const _e = _Err._0;
            return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
          }
          const uv_off_x = _repeat_x ? phase_x_f / (_period_x + 0) : 0;
          const uv_scale_x = _repeat_x ? view_w_f / grow_f / (_period_x + 0) : 1;
          const uv_off_y = _repeat_y ? phase_y_f / (_period_y + 0) : _atlas_uv_off_y;
          const uv_scale_y = _repeat_y ? view_h_f / grow_f / (_period_y + 0) : _atlas_uv_scale_y;
          const rflags = (_repeat_x ? 1 : 0) | (_repeat_y ? 2 : 0);
          const local_y$2 = _repeat_y ? 0 : vert_off_f * grow_f;
          const draw_h$2 = _repeat_y ? view_h_f : (layer.art_height + 0) * (layer.art_scale + 0) * grow_f;
          const _bind$19 = _M0FP39hoskinson9jenevelle12v5__parallax26pack__parallax__layer__ubo(0, local_y$2, view_w_f, draw_h$2, uv_off_x, uv_off_y, uv_scale_x, uv_scale_y, layer.haze.amount, layer.haze.mist, eff_strength, eff_mode, layer.haze.art_top, layer.haze.art_bottom, layer.haze.art_height, rflags);
          let ubo$2;
          if (_bind$19.$tag === 1) {
            const _Ok = _bind$19;
            ubo$2 = _Ok._0;
          } else {
            const _Err = _bind$19;
            const _e = _Err._0;
            return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
          }
          _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__parallax22ParallaxLayerPlacementE(draws, new _M0TP39hoskinson9jenevelle12v5__parallax18ParallaxDrawRecord(layer.layer_id, layer.asset_id, layer.asset_sha256, layer.plane, layer.z_order, layer.authored_ordinal, layer.art_scale, Math.fround(0), Math.fround(local_y$2), Math.fround(view_w_f), Math.fround(draw_h$2), Math.fround(uv_off_x), Math.fround(uv_off_y), Math.fround(uv_scale_x), Math.fround(uv_scale_y), _repeat_x, _repeat_y, eff_mode, Math.fround(layer.haze.amount), Math.fround(layer.haze.mist), Math.fround(eff_strength), layer.haze.art_top, layer.haze.art_bottom, layer.haze.art_height, layer.haze.atlas_offset_y, _atlas_tex_h, undefined, undefined, ubo$2));
          break;
        }
        case 2: {
          const _StripChunks = _bind$13;
          const _strip_w = _StripChunks._0;
          const _chunk_w = _StripChunks._1;
          const _repeat_y$2 = _StripChunks._3;
          const _period_y$2 = _StripChunks._4;
          const _bind$20 = _M0MP39hoskinson9jenevelle12v5__parallax8Rational19to__double__checked(place.phase_y_r, "phase_y_r");
          let phase_y_f$2;
          if (_bind$20.$tag === 1) {
            const _Ok = _bind$20;
            phase_y_f$2 = _Ok._0;
          } else {
            const _Err = _bind$20;
            const _e = _Err._0;
            return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
          }
          const first = _M0MPC16option6Option10unwrap__orGiE(place.chunk_first, 0);
          const last = _M0MPC16option6Option10unwrap__orGiE(place.chunk_last, -1);
          let cidx = first;
          while (true) {
            if (cidx <= last) {
              const _bind$21 = _M0FP39hoskinson9jenevelle12v5__parallax27strip__chunk__offset__exact(layer.layer_id, _M0MPC16bigint6BigInt9from__int(cidx), _strip_w, _chunk_w);
              let _bind$22;
              if (_bind$21.$tag === 1) {
                const _Ok = _bind$21;
                _bind$22 = _Ok._0;
              } else {
                const _Err = _bind$21;
                const _e = _Err._0;
                return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
              }
              const _strip_off = _bind$22._2;
              const chunk_world_x = _M0MP39hoskinson9jenevelle12v5__parallax8Rational12from__bigint(_M0IPC16bigint6BigIntPB3Mul3mul(_M0MPC16bigint6BigInt9from__int(cidx), _M0MPC16bigint6BigInt9from__int(_chunk_w)));
              const _bind$23 = _M0MP39hoskinson9jenevelle12v5__parallax8Rational19to__double__checked(_M0MP39hoskinson9jenevelle12v5__parallax8Rational3sub(chunk_world_x, place.visible_left_x), "chunk_dx");
              let local_dx;
              if (_bind$23.$tag === 1) {
                const _Ok = _bind$23;
                local_dx = _Ok._0;
              } else {
                const _Err = _bind$23;
                const _e = _Err._0;
                return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
              }
              const local_x$2 = local_dx * grow_f;
              const draw_w = (_chunk_w + 0) * grow_f;
              const local_y$3 = _repeat_y$2 ? 0 : vert_off_f * grow_f;
              const draw_h$3 = _repeat_y$2 ? view_h_f : (layer.art_height + 0) * (layer.art_scale + 0) * grow_f;
              const uv_off_x$2 = (_strip_off + 0) / (_strip_w + 0);
              const uv_scale_x$2 = (_chunk_w + 0) / (_strip_w + 0);
              const uv_off_y$2 = _repeat_y$2 ? phase_y_f$2 / (_period_y$2 + 0) : _atlas_uv_off_y;
              const uv_scale_y$2 = _repeat_y$2 ? view_h_f / grow_f / (_period_y$2 + 0) : _atlas_uv_scale_y;
              const rflags$2 = _repeat_y$2 ? 2 : 0;
              const _bind$24 = _M0FP39hoskinson9jenevelle12v5__parallax26pack__parallax__layer__ubo(local_x$2, local_y$3, draw_w, draw_h$3, uv_off_x$2, uv_off_y$2, uv_scale_x$2, uv_scale_y$2, layer.haze.amount, layer.haze.mist, eff_strength, eff_mode, layer.haze.art_top, layer.haze.art_bottom, layer.haze.art_height, rflags$2);
              let ubo$3;
              if (_bind$24.$tag === 1) {
                const _Ok = _bind$24;
                ubo$3 = _Ok._0;
              } else {
                const _Err = _bind$24;
                const _e = _Err._0;
                return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
              }
              _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__parallax22ParallaxLayerPlacementE(draws, new _M0TP39hoskinson9jenevelle12v5__parallax18ParallaxDrawRecord(layer.layer_id, layer.asset_id, layer.asset_sha256, layer.plane, layer.z_order, layer.authored_ordinal, layer.art_scale, Math.fround(local_x$2), Math.fround(local_y$3), Math.fround(draw_w), Math.fround(draw_h$3), Math.fround(uv_off_x$2), Math.fround(uv_off_y$2), Math.fround(uv_scale_x$2), Math.fround(uv_scale_y$2), false, _repeat_y$2, eff_mode, Math.fround(layer.haze.amount), Math.fround(layer.haze.mist), Math.fround(eff_strength), layer.haze.art_top, layer.haze.art_bottom, layer.haze.art_height, layer.haze.atlas_offset_y, _atlas_tex_h, cidx, undefined, ubo$3));
              cidx = cidx + 1 | 0;
              continue;
            } else {
              break;
            }
          }
          break;
        }
        default: {
          const _SparseChunks = _bind$13;
          const _chunk_w$2 = _SparseChunks._0;
          const _seed = _SparseChunks._2;
          const _density_num = _SparseChunks._3;
          const _density_den = _SparseChunks._4;
          const _variant_count = _SparseChunks._5;
          const first$2 = _M0MPC16option6Option10unwrap__orGiE(place.chunk_first, 0);
          const last$2 = _M0MPC16option6Option10unwrap__orGiE(place.chunk_last, -1);
          let cidx$2 = first$2;
          while (true) {
            if (cidx$2 <= last$2) {
              const _bind$21 = _M0FP39hoskinson9jenevelle12v5__parallax28deterministic__sparse__piece(layer.layer_id, _seed, cidx$2, _density_num, _density_den, _variant_count);
              if (_bind$21.$tag === 0) {
              } else {
                const _Piece = _bind$21;
                const _variant = _Piece._0;
                const chunk_world_x = _M0MP39hoskinson9jenevelle12v5__parallax8Rational12from__bigint(_M0IPC16bigint6BigIntPB3Mul3mul(_M0MPC16bigint6BigInt9from__int(cidx$2), _M0MPC16bigint6BigInt9from__int(_chunk_w$2)));
                const _bind$22 = _M0MP39hoskinson9jenevelle12v5__parallax8Rational19to__double__checked(_M0MP39hoskinson9jenevelle12v5__parallax8Rational3sub(chunk_world_x, place.visible_left_x), "sparse_dx");
                let local_dx;
                if (_bind$22.$tag === 1) {
                  const _Ok = _bind$22;
                  local_dx = _Ok._0;
                } else {
                  const _Err = _bind$22;
                  const _e = _Err._0;
                  return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
                }
                const local_x$2 = local_dx * grow_f;
                const draw_w = (_chunk_w$2 + 0) * grow_f;
                const local_y$3 = vert_off_f * grow_f;
                const draw_h$3 = (layer.art_height + 0) * (layer.art_scale + 0) * grow_f;
                const _bind$23 = _M0FP39hoskinson9jenevelle12v5__parallax26pack__parallax__layer__ubo(local_x$2, local_y$3, draw_w, draw_h$3, 0, _atlas_uv_off_y, 1, _atlas_uv_scale_y, layer.haze.amount, layer.haze.mist, eff_strength, eff_mode, layer.haze.art_top, layer.haze.art_bottom, layer.haze.art_height, 0);
                let ubo$3;
                if (_bind$23.$tag === 1) {
                  const _Ok = _bind$23;
                  ubo$3 = _Ok._0;
                } else {
                  const _Err = _bind$23;
                  const _e = _Err._0;
                  return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
                }
                _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__parallax22ParallaxLayerPlacementE(draws, new _M0TP39hoskinson9jenevelle12v5__parallax18ParallaxDrawRecord(layer.layer_id, layer.asset_id, layer.asset_sha256, layer.plane, layer.z_order, layer.authored_ordinal, layer.art_scale, Math.fround(local_x$2), Math.fround(local_y$3), Math.fround(draw_w), Math.fround(draw_h$3), Math.fround(0), Math.fround(_atlas_uv_off_y), Math.fround(1), Math.fround(_atlas_uv_scale_y), false, false, eff_mode, Math.fround(layer.haze.amount), Math.fround(layer.haze.mist), Math.fround(eff_strength), layer.haze.art_top, layer.haze.art_bottom, layer.haze.art_height, layer.haze.atlas_offset_y, _atlas_tex_h, cidx$2, _variant, ubo$3));
              }
              cidx$2 = cidx$2 + 1 | 0;
              continue;
            } else {
              break;
            }
          }
        }
      }
      continue;
    } else {
      break;
    }
  }
  const _bind$7 = pending_windows.len;
  const _bind$8 = pending_windows.buf;
  let _tmp$2 = 0;
  while (true) {
    const _ = _tmp$2;
    if (_ < _bind$7) {
      const item = _bind$8[_];
      const _lid = item._0;
      const _first = item._1;
      const _last = item._2;
      const _bind$9 = _M0MPB3Map3getGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(self.chunk_pools, _lid);
      if (_bind$9 === undefined) {
      } else {
        const _Some = _bind$9;
        const _pool = _Some;
        const _bind$10 = _M0MP39hoskinson9jenevelle12v5__parallax14ChunkPoolState18can__stage__window(_pool, _first, _last);
        if (_bind$10.$tag === 0) {
          const _Err = _bind$10;
          const _e = _Err._0;
          return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
        }
      }
      _tmp$2 = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const _bind$9 = pending_windows.len;
  const _bind$10 = pending_windows.buf;
  let _tmp$3 = 0;
  while (true) {
    const _ = _tmp$3;
    if (_ < _bind$9) {
      const item = _bind$10[_];
      const _lid = item._0;
      const _first = item._1;
      const _last = item._2;
      const _mode = item._3;
      const _bind$11 = _M0MPB3Map3getGsRP39hoskinson9jenevelle12v5__parallax14ChunkPoolStateE(self.chunk_pools, _lid);
      if (_bind$11 === undefined) {
      } else {
        const _Some = _bind$11;
        const _pool = _Some;
        const _bind$12 = _M0FP39hoskinson9jenevelle12v5__parallax24reconcile__chunk__window(_pool, _first, _last, _mode);
        if (_bind$12.$tag === 0) {
          const _Err = _bind$12;
          const _e = _Err._0;
          return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
        }
      }
      _tmp$3 = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const plan_digest = _M0FP39hoskinson9jenevelle12v5__parallax21compute__plan__digest(snapshot, sky_lut.lut_sha256, placements, draws);
  const plan = new _M0TP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlan("jenevelle.v5.parallax/1", snapshot, sky_lut.lut_sha256, placements, draws, plan_digest);
  self.last_scene_ticket = snapshot.frame.scene_ticket;
  self.last_renderer_generation = snapshot.frame.renderer_generation;
  self.last_viewport_snapshot_id = snapshot.viewport.snapshot_id;
  self.active_plan = plan;
  return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax17ParallaxFramePlanRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(plan);
}
function _M0FP39hoskinson9jenevelle12v5__parallax35admit__verified__parallax__evidence(active_plan, observed_generation, adapter_obs, require_hardware_webgpu, receipt_body_utf8, expected_receipt_path, observed_requirement_id, receipt_req) {
  if (receipt_body_utf8.length === 0) {
    return _M0FP39hoskinson9jenevelle12v5__parallax35admit__verified__parallax__evidenceN6constrS2548;
  }
  if (observed_generation !== active_plan.snapshot.frame.renderer_generation) {
    return new _M0DTPB6ResultGURP39hoskinson9jenevelle10v5__render21BackendExecutionClassRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError23StaleRendererGeneration(active_plan.snapshot.frame.renderer_generation, observed_generation));
  }
  let _tmp;
  const _p = receipt_req.candidate_tree;
  const _p$2 = active_plan.snapshot.frame.tree;
  if (!(_p === _p$2)) {
    _tmp = true;
  } else {
    const _p$3 = receipt_req.receipt_tree;
    const _p$4 = active_plan.snapshot.frame.tree;
    _tmp = !(_p$3 === _p$4);
  }
  if (_tmp) {
    return _M0FP39hoskinson9jenevelle12v5__parallax35admit__verified__parallax__evidenceN6constrS2550;
  }
  const _bind$2 = active_plan.snapshot.frame.tree;
  if (!_M0MPC16string6String8contains(receipt_body_utf8, new _M0TPC16string10StringView(_bind$2, 0, _bind$2.length))) {
    return _M0FP39hoskinson9jenevelle12v5__parallax35admit__verified__parallax__evidenceN6constrS2552;
  }
  const gen_marker = `\"renderer_generation\": ${_M0MPC13int3Int18to__string_2einner(observed_generation, 10)}`;
  const gen_marker_compact = `\"renderer_generation\":${_M0MPC13int3Int18to__string_2einner(observed_generation, 10)}`;
  if (!_M0MPC16string6String8contains(receipt_body_utf8, new _M0TPC16string10StringView(gen_marker, 0, gen_marker.length)) && !_M0MPC16string6String8contains(receipt_body_utf8, new _M0TPC16string10StringView(gen_marker_compact, 0, gen_marker_compact.length))) {
    return _M0FP39hoskinson9jenevelle12v5__parallax35admit__verified__parallax__evidenceN6constrS2554;
  }
  const exec_class = _M0FP39hoskinson9jenevelle10v5__render28classify__backend__execution(adapter_obs);
  if (require_hardware_webgpu && _M0IP016_24default__implPB2Eq10not__equalGRP39hoskinson9jenevelle10v5__render21BackendExecutionClassE(exec_class, 0)) {
    return new _M0DTPB6ResultGURP39hoskinson9jenevelle10v5__render21BackendExecutionClassRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError20EvidenceGateRejected(`backend execution class ${_M0MP39hoskinson9jenevelle10v5__render21BackendExecutionClass5label(exec_class)} cannot claim HardwareWebGPU`));
  }
  if (_M0IP39hoskinson9jenevelle10v5__render21BackendExecutionClassPB2Eq5equal(exec_class, 3) || (_M0IP39hoskinson9jenevelle10v5__render21BackendExecutionClassPB2Eq5equal(exec_class, 4) || _M0IP39hoskinson9jenevelle10v5__render21BackendExecutionClassPB2Eq5equal(exec_class, 5))) {
    if (_M0IP39hoskinson9jenevelle10v5__render15EvidenceVerdictPB2Eq5equal(receipt_req.claimed_verdict, 1) || _M0IP39hoskinson9jenevelle10v5__render15EvidenceVerdictPB2Eq5equal(receipt_req.claimed_verdict, 0)) {
      return new _M0DTPB6ResultGURP39hoskinson9jenevelle10v5__render21BackendExecutionClassRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError20EvidenceGateRejected(`non-live backend execution class ${_M0MP39hoskinson9jenevelle10v5__render21BackendExecutionClass5label(exec_class)} cannot claim live pixel pass`));
    }
  }
  const rehashed = _M0FP39hoskinson9jenevelle10v5__shader19sha256__string__hex(receipt_body_utf8);
  const verified = new _M0TP39hoskinson9jenevelle10v5__render25VerifiedReceiptAttachment(receipt_req, observed_requirement_id, expected_receipt_path, rehashed);
  const _bind$3 = _M0FP39hoskinson9jenevelle10v5__render34admit__verified__evidence__receipt(verified);
  if (_bind$3.$tag === 0) {
    return _M0FP39hoskinson9jenevelle12v5__parallax35admit__verified__parallax__evidenceN6constrS2556;
  } else {
    const _Ok = _bind$3;
    const _admitted = _Ok._0;
    return new _M0DTPB6ResultGURP39hoskinson9jenevelle10v5__render21BackendExecutionClassRP39hoskinson9jenevelle10v5__render22AdmittedEvidenceRecordERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok({ _0: exec_class, _1: _admitted });
  }
}
function _M0MP39hoskinson9jenevelle12v5__parallax8Rational21from__decimal__string(s) {
  const chars = _M0MPC16string6String9to__array(s);
  const n = chars.len;
  if (n === 0) {
    return _M0MP39hoskinson9jenevelle12v5__parallax8Rational21from__decimal__stringN6constrS2575;
  }
  let idx = 0;
  let neg = false;
  const _bind$2 = idx;
  if (_bind$2 < 0 || _bind$2 >= chars.len) {
    $panic();
  }
  if (chars.buf[_bind$2] === 45) {
    neg = true;
    idx = idx + 1 | 0;
  } else {
    const _bind$3 = idx;
    if (_bind$3 < 0 || _bind$3 >= chars.len) {
      $panic();
    }
    if (chars.buf[_bind$3] === 43) {
      idx = idx + 1 | 0;
    }
  }
  let mantissa = _M0FP39hoskinson9jenevelle12v5__parallax8bi__zero;
  let digits = 0;
  let seen_dot = false;
  let frac_digits = 0;
  let exp_sign = 1;
  let exp_val = 0;
  let in_exp = false;
  let exp_digits = 0;
  while (true) {
    if (idx < n) {
      const _bind$3 = idx;
      if (_bind$3 < 0 || _bind$3 >= chars.len) {
        $panic();
      }
      const ch = chars.buf[_bind$3];
      if (!in_exp) {
        if (ch >= 48 && ch <= 57) {
          const d = ch - 48 | 0;
          mantissa = _M0IPC16bigint6BigIntPB3Add3add(_M0IPC16bigint6BigIntPB3Mul3mul(mantissa, _M0FP39hoskinson9jenevelle12v5__parallax7bi__ten), _M0MPC16bigint6BigInt9from__int(d));
          digits = digits + 1 | 0;
          if (seen_dot) {
            frac_digits = frac_digits + 1 | 0;
          }
        } else {
          if (ch === 46 && !seen_dot) {
            seen_dot = true;
          } else {
            if (ch === 101 || ch === 69) {
              in_exp = true;
              let _tmp;
              if ((idx + 1 | 0) < n) {
                let _tmp$2;
                const _bind$4 = idx + 1 | 0;
                if (_bind$4 < 0 || _bind$4 >= chars.len) {
                  $panic();
                }
                if (chars.buf[_bind$4] === 43) {
                  _tmp$2 = true;
                } else {
                  const _bind$5 = idx + 1 | 0;
                  if (_bind$5 < 0 || _bind$5 >= chars.len) {
                    $panic();
                  }
                  _tmp$2 = chars.buf[_bind$5] === 45;
                }
                _tmp = _tmp$2;
              } else {
                _tmp = false;
              }
              if (_tmp) {
                const _bind$4 = idx + 1 | 0;
                if (_bind$4 < 0 || _bind$4 >= chars.len) {
                  $panic();
                }
                if (chars.buf[_bind$4] === 45) {
                  exp_sign = -1;
                }
                idx = idx + 1 | 0;
              }
            } else {
              return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError15InvalidRational(`invalid decimal syntax: ${s}`));
            }
          }
        }
      } else {
        if (ch >= 48 && ch <= 57) {
          const d = ch - 48 | 0;
          exp_val = (Math.imul(exp_val, 10) | 0) + d | 0;
          exp_digits = exp_digits + 1 | 0;
          if (exp_val > 10000) {
            return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError15InvalidRational(`exponent out of range: ${s}`));
          }
        } else {
          return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError15InvalidRational(`invalid exponent syntax: ${s}`));
        }
      }
      idx = idx + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  if (digits === 0 || in_exp && exp_digits === 0) {
    return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax8RationalRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(new _M0DTP39hoskinson9jenevelle12v5__parallax13ParallaxError15InvalidRational(`missing digits in decimal: ${s}`));
  }
  const net_exp = (Math.imul(exp_sign, exp_val) | 0) - frac_digits | 0;
  const signed_m = neg ? _M0IPC16bigint6BigIntPB3Neg3neg(mantissa) : mantissa;
  return net_exp >= 0 ? _M0FP39hoskinson9jenevelle12v5__parallax19rational__normalize(_M0IPC16bigint6BigIntPB3Mul3mul(signed_m, _M0FP39hoskinson9jenevelle12v5__parallax13bigint__pow10(net_exp)), _M0FP39hoskinson9jenevelle12v5__parallax7bi__one) : _M0FP39hoskinson9jenevelle12v5__parallax19rational__normalize(signed_m, _M0FP39hoskinson9jenevelle12v5__parallax13bigint__pow10(-net_exp | 0));
}
function _M0MP39hoskinson9jenevelle12v5__parallax8Rational10to__double(self) {
  const _bind$2 = _M0MP39hoskinson9jenevelle12v5__parallax8Rational19to__double__checked(self, "rational");
  if (_bind$2.$tag === 1) {
    const _Ok = _bind$2;
    return _Ok._0;
  } else {
    return _M0IP016_24default__implPB7Compare2ltGRPC16bigint6BigIntE(self.num, _M0FP39hoskinson9jenevelle12v5__parallax8bi__zero) ? -1 / 0 : 1 / 0;
  }
}
function _M0FP39hoskinson9jenevelle12v5__parallax19display__round__2dp(r) {
  const neg = _M0IP016_24default__implPB7Compare2ltGRPC16bigint6BigIntE(r.num, _M0FP39hoskinson9jenevelle12v5__parallax8bi__zero);
  const abs_num = _M0FP39hoskinson9jenevelle12v5__parallax11bigint__abs(r.num);
  const hundred = _M0MPC16bigint6BigInt9from__int(100);
  const scaled = _M0IPC16bigint6BigIntPB3Div3div(_M0IPC16bigint6BigIntPB3Add3add(_M0IPC16bigint6BigIntPB3Mul3mul(_M0IPC16bigint6BigIntPB3Mul3mul(abs_num, hundred), _M0FP39hoskinson9jenevelle12v5__parallax7bi__two), r.den), _M0IPC16bigint6BigIntPB3Mul3mul(_M0FP39hoskinson9jenevelle12v5__parallax7bi__two, r.den));
  const whole = _M0IPC16bigint6BigIntPB3Div3div(scaled, hundred);
  const frac = _M0MPC16bigint6BigInt7to__int(_M0IPC16bigint6BigIntPB3Mod3mod(scaled, hundred));
  const frac_str = frac < 10 ? `0${_M0MPC13int3Int18to__string_2einner(frac, 10)}` : _M0MPC13int3Int18to__string_2einner(frac, 10);
  const prefix = neg && _M0IP016_24default__implPB2Eq10not__equalGRPC16bigint6BigIntE(scaled, _M0FP39hoskinson9jenevelle12v5__parallax8bi__zero) ? "-" : "";
  return `${prefix}${_M0MPC16bigint6BigInt18to__string_2einner(whole, 10)}.${frac_str}`;
}
function _M0FP39hoskinson9jenevelle12v5__parallax25compute__sky__lut__digest(asset_id, rows) {
  const buf = _M0MPB13StringBuilder21StringBuilder_2einner(8);
  const _p = "sky_lut/1|";
  buf.val = `${buf.val}${_p}`;
  buf.val = `${buf.val}${asset_id}`;
  const _p$2 = "|";
  buf.val = `${buf.val}${_p$2}`;
  const _p$3 = _M0MPC13int3Int18to__string_2einner(rows.len, 10);
  buf.val = `${buf.val}${_p$3}`;
  const _bind$2 = rows.len;
  const _bind$3 = rows.buf;
  let _tmp = 0;
  while (true) {
    const _ = _tmp;
    if (_ < _bind$2) {
      const row = _bind$3[_];
      const _p$4 = row.r;
      const rq = _M0FP39hoskinson9jenevelle10v5__postfx16quantize__unorm8(_p$4 <= 0 ? 0 : _p$4 >= 1 ? 1 : _p$4);
      const _p$5 = row.g;
      const gq = _M0FP39hoskinson9jenevelle10v5__postfx16quantize__unorm8(_p$5 <= 0 ? 0 : _p$5 >= 1 ? 1 : _p$5);
      const _p$6 = row.b;
      const bq = _M0FP39hoskinson9jenevelle10v5__postfx16quantize__unorm8(_p$6 <= 0 ? 0 : _p$6 >= 1 ? 1 : _p$6);
      const _p$7 = "|";
      buf.val = `${buf.val}${_p$7}`;
      const _p$8 = _M0MPC13int3Int18to__string_2einner(rq, 10);
      buf.val = `${buf.val}${_p$8}`;
      const _p$9 = ",";
      buf.val = `${buf.val}${_p$9}`;
      const _p$10 = _M0MPC13int3Int18to__string_2einner(gq, 10);
      buf.val = `${buf.val}${_p$10}`;
      const _p$11 = ",";
      buf.val = `${buf.val}${_p$11}`;
      const _p$12 = _M0MPC13int3Int18to__string_2einner(bq, 10);
      buf.val = `${buf.val}${_p$12}`;
      _tmp = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return _M0FP39hoskinson9jenevelle10v5__shader19sha256__string__hex(buf.val);
}
function _M0FP39hoskinson9jenevelle12v5__parallax28build__sky__row__lut__linear(asset_id, width, height, pixels) {
  if (width <= 0 || height <= 0) {
    return _M0FP39hoskinson9jenevelle12v5__parallax28build__sky__row__lut__linearN6constrS2626;
  }
  if (pixels.len !== (Math.imul(width, height) | 0)) {
    return _M0FP39hoskinson9jenevelle12v5__parallax28build__sky__row__lut__linearN6constrS2628;
  }
  const rows = new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__postfx10LinearRgbaE([], 0);
  const inv_w = 1 / (width + 0);
  let y = 0;
  while (true) {
    if (y < height) {
      let sr = 0;
      let sg = 0;
      let sb = 0;
      let x = 0;
      while (true) {
        if (x < width) {
          const _bind$2 = (Math.imul(y, width) | 0) + x | 0;
          if (_bind$2 < 0 || _bind$2 >= pixels.len) {
            $panic();
          }
          const px = pixels.buf[_bind$2];
          if (!_M0FP39hoskinson9jenevelle12v5__parallax18is__finite__double(px.r) || (!_M0FP39hoskinson9jenevelle12v5__parallax18is__finite__double(px.g) || !_M0FP39hoskinson9jenevelle12v5__parallax18is__finite__double(px.b))) {
            return _M0FP39hoskinson9jenevelle12v5__parallax28build__sky__row__lut__linearN6constrS2630;
          }
          sr = sr + px.r;
          sg = sg + px.g;
          sb = sb + px.b;
          x = x + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__parallax22ParallaxLayerPlacementE(rows, _M0MP39hoskinson9jenevelle10v5__postfx10LinearRgba3new(sr * inv_w, sg * inv_w, sb * inv_w, 1));
      y = y + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const lut_sha256 = _M0FP39hoskinson9jenevelle12v5__parallax25compute__sky__lut__digest(asset_id, rows);
  return new _M0DTPB6ResultGRP39hoskinson9jenevelle12v5__parallax9SkyRowLutRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(new _M0TP39hoskinson9jenevelle12v5__parallax9SkyRowLut(asset_id, height, rows, lut_sha256));
}
function _M0FP39hoskinson9jenevelle12v5__parallax25sample__sky__row__nearest(lut, sky_row) {
  if (lut.height <= 0 || lut.rows.len === 0) {
    return _M0MP39hoskinson9jenevelle10v5__postfx10LinearRgba5blackN6recordS1550;
  }
  const clamped = sky_row < 0 ? 0 : sky_row >= lut.height ? lut.height - 1 | 0 : sky_row;
  const _bind$2 = lut.rows;
  if (clamped < 0 || clamped >= _bind$2.len) {
    $panic();
  }
  return _bind$2.buf[clamped];
}
function _M0FP39hoskinson9jenevelle12v5__parallax21compute__haze__weight(layer_id, art_row, cfg) {
  const _bind$2 = _M0FP39hoskinson9jenevelle12v5__parallax29validate__layer__haze__config(layer_id, cfg);
  if (_bind$2.$tag === 0) {
    const _Err = _bind$2;
    const _e = _Err._0;
    return new _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
  }
  if (_M0IP39hoskinson9jenevelle12v5__parallax11HazeRowModePB2Eq5equal(cfg.mode, 0) || !cfg.has_visible_art) {
    return _M0FP39hoskinson9jenevelle12v5__parallax21compute__haze__weightN6constrS2651;
  }
  const span = (cfg.art_bottom - cfg.art_top | 0) + 0;
  const _p = (art_row + 0 + 0.5 - (cfg.art_top + 0)) / span;
  const y = _p <= 0 ? 0 : _p >= 1 ? 1 : _p;
  const _p$2 = cfg.strength;
  const s = _p$2 <= 0 ? 0 : _p$2 >= 1 ? 1 : _p$2;
  const _p$3 = cfg.amount + cfg.mist * y;
  const base = _p$3 <= 0 ? 0 : _p$3 >= 1 ? 1 : _p$3;
  return new _M0DTPB6ResultGdRP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok(s * base);
}
function _M0FP39hoskinson9jenevelle12v5__parallax18apply__haze__pixel(layer_id, src, src_alpha_u8, art_row, screen_row, sky_lut, cfg, bypass_haze) {
  if (bypass_haze || (_M0IP39hoskinson9jenevelle12v5__parallax11HazeRowModePB2Eq5equal(cfg.mode, 0) || !cfg.has_visible_art)) {
    return new _M0DTPB6ResultGURP39hoskinson9jenevelle10v5__postfx10LinearRgbaiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok({ _0: src, _1: src_alpha_u8 });
  }
  const _bind$2 = _M0FP39hoskinson9jenevelle12v5__parallax21compute__haze__weight(layer_id, art_row, cfg);
  let k;
  if (_bind$2.$tag === 1) {
    const _Ok = _bind$2;
    k = _Ok._0;
  } else {
    const _Err = _bind$2;
    const _e = _Err._0;
    return new _M0DTPB6ResultGURP39hoskinson9jenevelle10v5__postfx10LinearRgbaiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE3Err(_e);
  }
  if (k === 0 || (cfg.strength <= 0 || cfg.amount === 0 && cfg.mist === 0)) {
    return new _M0DTPB6ResultGURP39hoskinson9jenevelle10v5__postfx10LinearRgbaiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok({ _0: src, _1: src_alpha_u8 });
  }
  const _bind$3 = cfg.mode;
  let sky_row;
  switch (_bind$3) {
    case 1: {
      sky_row = art_row;
      break;
    }
    case 2: {
      sky_row = screen_row;
      break;
    }
    default: {
      sky_row = art_row;
    }
  }
  const sky = _M0FP39hoskinson9jenevelle12v5__parallax25sample__sky__row__nearest(sky_lut, sky_row);
  if (cfg.strength >= 1 && cfg.amount >= 1 || k === 1) {
    return new _M0DTPB6ResultGURP39hoskinson9jenevelle10v5__postfx10LinearRgbaiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok({ _0: _M0MP39hoskinson9jenevelle10v5__postfx10LinearRgba3new(sky.r, sky.g, sky.b, src.a), _1: src_alpha_u8 });
  }
  const inv_k = 1 - k;
  const r = src.r * inv_k + sky.r * k;
  const g = src.g * inv_k + sky.g * k;
  const b = src.b * inv_k + sky.b * k;
  return new _M0DTPB6ResultGURP39hoskinson9jenevelle10v5__postfx10LinearRgbaiERP39hoskinson9jenevelle12v5__parallax13ParallaxErrorE2Ok({ _0: _M0MP39hoskinson9jenevelle10v5__postfx10LinearRgba3new(r, g, b, src.a), _1: src_alpha_u8 });
}
function _M0MP39hoskinson9jenevelle12v5__parallax14ChunkPoolState17live__slot__count(self) {
  const _p = self.active_slots;
  return _p.size;
}
function _M0MP39hoskinson9jenevelle12v5__parallax14ChunkPoolState22retained__map__entries(self) {
  const _p = self.active_slots;
  const _tmp = _p.size;
  const _p$2 = self.active_sprites;
  const _tmp$2 = _tmp + _p$2.size | 0;
  const _p$3 = self.initial_slot_ids;
  const _tmp$3 = _tmp$2 + _p$3.size | 0;
  const _p$4 = self.outbound_live_slot_ids;
  return _tmp$3 + _p$4.size | 0;
}
function _M0FP49hoskinson9jenevelle12v5__parallax10js__export21parallax__abi__sha256() {
  return "3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146";
}
function _M0FP49hoskinson9jenevelle12v5__parallax10js__export22parallax__wgsl__vertex() {
  const _bind$2 = _M0FP39hoskinson9jenevelle12v5__parallax31emit__parallax__shader__program(0, _M0FP39hoskinson9jenevelle10v5__shader31portable__webgpu__stage__limits());
  if (_bind$2.$tag === 1) {
    const _Ok = _bind$2;
    const _s = _Ok._0;
    return _s.vertex_source;
  } else {
    return "";
  }
}
function _M0FP49hoskinson9jenevelle12v5__parallax10js__export24parallax__wgsl__fragment() {
  const _bind$2 = _M0FP39hoskinson9jenevelle12v5__parallax31emit__parallax__shader__program(0, _M0FP39hoskinson9jenevelle10v5__shader31portable__webgpu__stage__limits());
  if (_bind$2.$tag === 1) {
    const _Ok = _bind$2;
    const _s = _Ok._0;
    return _s.fragment_source;
  } else {
    return "";
  }
}
function _M0FP49hoskinson9jenevelle12v5__parallax10js__export31parallax__wgsl__display__vertex() {
  const _bind$2 = _M0FP39hoskinson9jenevelle12v5__parallax31emit__parallax__shader__program(0, _M0FP39hoskinson9jenevelle10v5__shader31portable__webgpu__stage__limits());
  if (_bind$2.$tag === 1) {
    const _Ok = _bind$2;
    const _s = _Ok._0;
    return _s.display_vertex_source;
  } else {
    return "";
  }
}
function _M0FP49hoskinson9jenevelle12v5__parallax10js__export33parallax__wgsl__display__fragment() {
  const _bind$2 = _M0FP39hoskinson9jenevelle12v5__parallax31emit__parallax__shader__program(0, _M0FP39hoskinson9jenevelle10v5__shader31portable__webgpu__stage__limits());
  if (_bind$2.$tag === 1) {
    const _Ok = _bind$2;
    const _s = _Ok._0;
    return _s.display_fragment_source;
  } else {
    return "";
  }
}
function _M0FP49hoskinson9jenevelle12v5__parallax10js__export22parallax__glsl__vertex() {
  const _bind$2 = _M0FP39hoskinson9jenevelle12v5__parallax31emit__parallax__shader__program(1, _M0FP39hoskinson9jenevelle10v5__shader31portable__webgl2__stage__limits());
  if (_bind$2.$tag === 1) {
    const _Ok = _bind$2;
    const _s = _Ok._0;
    return _s.vertex_source;
  } else {
    return "";
  }
}
function _M0FP49hoskinson9jenevelle12v5__parallax10js__export24parallax__glsl__fragment() {
  const _bind$2 = _M0FP39hoskinson9jenevelle12v5__parallax31emit__parallax__shader__program(1, _M0FP39hoskinson9jenevelle10v5__shader31portable__webgl2__stage__limits());
  if (_bind$2.$tag === 1) {
    const _Ok = _bind$2;
    const _s = _Ok._0;
    return _s.fragment_source;
  } else {
    return "";
  }
}
function _M0FP49hoskinson9jenevelle12v5__parallax10js__export31parallax__glsl__display__vertex() {
  const _bind$2 = _M0FP39hoskinson9jenevelle12v5__parallax31emit__parallax__shader__program(1, _M0FP39hoskinson9jenevelle10v5__shader31portable__webgl2__stage__limits());
  if (_bind$2.$tag === 1) {
    const _Ok = _bind$2;
    const _s = _Ok._0;
    return _s.display_vertex_source;
  } else {
    return "";
  }
}
function _M0FP49hoskinson9jenevelle12v5__parallax10js__export33parallax__glsl__display__fragment() {
  const _bind$2 = _M0FP39hoskinson9jenevelle12v5__parallax31emit__parallax__shader__program(1, _M0FP39hoskinson9jenevelle10v5__shader31portable__webgl2__stage__limits());
  if (_bind$2.$tag === 1) {
    const _Ok = _bind$2;
    const _s = _Ok._0;
    return _s.display_fragment_source;
  } else {
    return "";
  }
}
function _M0FP49hoskinson9jenevelle12v5__parallax10js__export13rat__or__zero(s) {
  const _bind$2 = _M0MP39hoskinson9jenevelle12v5__parallax8Rational21from__decimal__string(s);
  if (_bind$2.$tag === 1) {
    const _Ok = _bind$2;
    return _Ok._0;
  } else {
    return _M0MP39hoskinson9jenevelle12v5__parallax8Rational4zero();
  }
}
function _M0FP49hoskinson9jenevelle12v5__parallax10js__export27make__bridge__scene__layers(include_atlas) {
  const sky_haze = _M0MP39hoskinson9jenevelle12v5__parallax15LayerHazeConfig16disabled_2einner(180);
  const fg_haze = _M0MP39hoskinson9jenevelle12v5__parallax15LayerHazeConfig16disabled_2einner(180);
  const out = new _M0TPB5ArrayGRP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfigE([new _M0TP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfig("sky", "sky-grad", _M0FP49hoskinson9jenevelle12v5__parallax10js__export16bridge__sha__hex, 0, -100, 0, _M0FP49hoskinson9jenevelle12v5__parallax10js__export13rat__or__zero("0"), _M0FP49hoskinson9jenevelle12v5__parallax10js__export13rat__or__zero("0"), 1, 320, 180, _M0MP39hoskinson9jenevelle12v5__parallax8Rational4zero(), _M0DTP39hoskinson9jenevelle12v5__parallax12ParallaxMode8Anchored__, sky_haze, true), new _M0TP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfig("far_mountains", "far-mtn", _M0FP49hoskinson9jenevelle12v5__parallax10js__export16bridge__sha__hex, 1, -30, 1, _M0FP49hoskinson9jenevelle12v5__parallax10js__export13rat__or__zero("0.08"), _M0FP49hoskinson9jenevelle12v5__parallax10js__export13rat__or__zero("0.02"), 3, 256, 180, _M0MP39hoskinson9jenevelle12v5__parallax8Rational4zero(), _M0FP49hoskinson9jenevelle12v5__parallax10js__export27make__bridge__scene__layersN6constrS2715, _M0FP49hoskinson9jenevelle12v5__parallax10js__export27make__bridge__scene__layersN9far__hazeS2712, false), new _M0TP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfig("mid_hills", "mid-hills", _M0FP49hoskinson9jenevelle12v5__parallax10js__export16bridge__sha__hex, 1, -20, 2, _M0FP49hoskinson9jenevelle12v5__parallax10js__export13rat__or__zero("0.27"), _M0FP49hoskinson9jenevelle12v5__parallax10js__export13rat__or__zero("0.10"), 1, 256, 180, _M0MP39hoskinson9jenevelle12v5__parallax8Rational4zero(), _M0FP49hoskinson9jenevelle12v5__parallax10js__export27make__bridge__scene__layersN6constrS2716, _M0FP49hoskinson9jenevelle12v5__parallax10js__export27make__bridge__scene__layersN9mid__hazeS2713, false), new _M0TP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfig("near_forest", "near-forest", _M0FP49hoskinson9jenevelle12v5__parallax10js__export16bridge__sha__hex, 1, -10, 3, _M0FP49hoskinson9jenevelle12v5__parallax10js__export13rat__or__zero("0.60"), _M0FP49hoskinson9jenevelle12v5__parallax10js__export13rat__or__zero("0.25"), 1, 384, 180, _M0MP39hoskinson9jenevelle12v5__parallax8Rational4zero(), _M0FP49hoskinson9jenevelle12v5__parallax10js__export27make__bridge__scene__layersN6constrS2717, _M0FP49hoskinson9jenevelle12v5__parallax10js__export27make__bridge__scene__layersN10near__hazeS2714, false), new _M0TP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfig("gameplay", "gameplay-world", _M0FP49hoskinson9jenevelle12v5__parallax10js__export16bridge__sha__hex, 2, 0, 4, _M0FP49hoskinson9jenevelle12v5__parallax10js__export13rat__or__zero("1.00"), _M0FP49hoskinson9jenevelle12v5__parallax10js__export13rat__or__zero("1.00"), 1, 256, 180, _M0MP39hoskinson9jenevelle12v5__parallax8Rational4zero(), _M0FP49hoskinson9jenevelle12v5__parallax10js__export27make__bridge__scene__layersN6constrS2718, sky_haze, true), new _M0TP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfig("fg_canopy", "fg-canopy", _M0FP49hoskinson9jenevelle12v5__parallax10js__export16bridge__sha__hex, 3, 10, 5, _M0FP49hoskinson9jenevelle12v5__parallax10js__export13rat__or__zero("1.45"), _M0FP49hoskinson9jenevelle12v5__parallax10js__export13rat__or__zero("1.10"), 1, 256, 180, _M0MP39hoskinson9jenevelle12v5__parallax8Rational4zero(), _M0FP49hoskinson9jenevelle12v5__parallax10js__export27make__bridge__scene__layersN6constrS2719, fg_haze, true)], 6);
  if (include_atlas) {
    _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__parallax22ParallaxLayerPlacementE(out, new _M0TP39hoskinson9jenevelle12v5__parallax19ParallaxLayerConfig("atlas_cloud", "atlas-160", _M0FP49hoskinson9jenevelle12v5__parallax10js__export16bridge__sha__hex, 1, -15, 6, _M0FP49hoskinson9jenevelle12v5__parallax10js__export13rat__or__zero("0"), _M0FP49hoskinson9jenevelle12v5__parallax10js__export13rat__or__zero("0"), 1, 320, 40, _M0FP49hoskinson9jenevelle12v5__parallax10js__export13rat__or__zero("120"), _M0DTP39hoskinson9jenevelle12v5__parallax12ParallaxMode8Anchored__, _M0FP49hoskinson9jenevelle12v5__parallax10js__export27make__bridge__scene__layersN11atlas__hazeS2720, false));
  }
  return out;
}
function _M0FP49hoskinson9jenevelle12v5__parallax10js__export22make__bridge__sky__lut(height) {
  const pixels = new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__postfx10LinearRgbaE([], 0);
  let y = 0;
  while (true) {
    if (y < height) {
      const t = (y + 0) / (height + 0);
      _M0MPC15array5Array4pushGRP39hoskinson9jenevelle12v5__parallax22ParallaxLayerPlacementE(pixels, _M0MP39hoskinson9jenevelle10v5__postfx10LinearRgba3new(0.08 + 0.42 * t, 0.16 + 0.44 * t, 0.55 + 0.35 * t, 1));
      y = y + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const _bind$2 = _M0FP39hoskinson9jenevelle12v5__parallax28build__sky__row__lut__linear("sky-grad", 1, height, pixels);
  if (_bind$2.$tag === 1) {
    const _Ok = _bind$2;
    return _Ok._0;
  } else {
    return $panic("sky lut failed");
  }
}
function _M0FP49hoskinson9jenevelle12v5__parallax10js__export21serialize__plan__json(planner, plan) {
  const sb = _M0MPB13StringBuilder21StringBuilder_2einner(8);
  const _p = "{\"ok\":true,\"plan_digest\":\"";
  sb.val = `${sb.val}${_p}`;
  const _p$2 = plan.plan_digest_sha256;
  sb.val = `${sb.val}${_p$2}`;
  const _p$3 = "\",\"scene_ticket\":";
  sb.val = `${sb.val}${_p$3}`;
  const _p$4 = _M0MPC13int3Int18to__string_2einner(plan.snapshot.frame.scene_ticket, 10);
  sb.val = `${sb.val}${_p$4}`;
  const _p$5 = ",\"renderer_generation\":";
  sb.val = `${sb.val}${_p$5}`;
  const _p$6 = _M0MPC13int3Int18to__string_2einner(plan.snapshot.frame.renderer_generation, 10);
  sb.val = `${sb.val}${_p$6}`;
  const _p$7 = ",\"viewport_snapshot_id\":";
  sb.val = `${sb.val}${_p$7}`;
  const _p$8 = _M0MPC13int3Int18to__string_2einner(plan.snapshot.viewport.snapshot_id, 10);
  sb.val = `${sb.val}${_p$8}`;
  const _p$9 = ",\"pool_near_forest\":";
  sb.val = `${sb.val}${_p$9}`;
  const _bind$2 = _M0MP39hoskinson9jenevelle12v5__parallax15ParallaxPlanner9pool__for(planner, "near_forest");
  if (_bind$2 === undefined) {
    const _p$10 = "null";
    sb.val = `${sb.val}${_p$10}`;
  } else {
    const _Some = _bind$2;
    const _pool = _Some;
    const _p$10 = "{\"live_slots\":";
    sb.val = `${sb.val}${_p$10}`;
    const _p$11 = _M0MPC13int3Int18to__string_2einner(_M0MP39hoskinson9jenevelle12v5__parallax14ChunkPoolState17live__slot__count(_pool), 10);
    sb.val = `${sb.val}${_p$11}`;
    const _p$12 = ",\"post_fill_spawns\":";
    sb.val = `${sb.val}${_p$12}`;
    const _p$13 = _M0MPC13int3Int18to__string_2einner(_pool.post_fill_slot_spawns, 10);
    sb.val = `${sb.val}${_p$13}`;
    const _p$14 = ",\"post_fill_frees\":";
    sb.val = `${sb.val}${_p$14}`;
    const _p$15 = _M0MPC13int3Int18to__string_2einner(_pool.post_fill_slot_frees, 10);
    sb.val = `${sb.val}${_p$15}`;
    const _p$16 = ",\"retained_map_entries\":";
    sb.val = `${sb.val}${_p$16}`;
    const _p$17 = _M0MPC13int3Int18to__string_2einner(_M0MP39hoskinson9jenevelle12v5__parallax14ChunkPoolState22retained__map__entries(_pool), 10);
    sb.val = `${sb.val}${_p$17}`;
    const _p$18 = ",\"indices\":[";
    sb.val = `${sb.val}${_p$18}`;
    const indices = _M0MP39hoskinson9jenevelle12v5__parallax14ChunkPoolState21live__sorted__indices(_pool);
    let ii = 0;
    while (true) {
      if (ii < indices.len) {
        if (ii > 0) {
          const _p$19 = ",";
          sb.val = `${sb.val}${_p$19}`;
        }
        const _bind$3 = ii;
        if (_bind$3 < 0 || _bind$3 >= indices.len) {
          $panic();
        }
        const _p$19 = _M0MPC13int3Int18to__string_2einner(indices.buf[_bind$3], 10);
        sb.val = `${sb.val}${_p$19}`;
        ii = ii + 1 | 0;
        continue;
      } else {
        break;
      }
    }
    const _p$19 = "]}";
    sb.val = `${sb.val}${_p$19}`;
  }
  const _p$10 = ",\"placements\":[";
  sb.val = `${sb.val}${_p$10}`;
  let pi = 0;
  while (true) {
    if (pi < plan.placements.len) {
      const _bind$3 = plan.placements;
      const _bind$4 = pi;
      if (_bind$4 < 0 || _bind$4 >= _bind$3.len) {
        $panic();
      }
      const pl = _bind$3.buf[_bind$4];
      if (pi > 0) {
        const _p$11 = ",";
        sb.val = `${sb.val}${_p$11}`;
      }
      const _p$11 = "{\"layer_id\":\"";
      sb.val = `${sb.val}${_p$11}`;
      const _p$12 = pl.layer_id;
      sb.val = `${sb.val}${_p$12}`;
      const _p$13 = "\",\"plane\":\"";
      sb.val = `${sb.val}${_p$13}`;
      const _p$14 = _M0MP39hoskinson9jenevelle12v5__parallax13ParallaxPlane5label(pl.plane);
      sb.val = `${sb.val}${_p$14}`;
      const _p$15 = "\",\"z\":";
      sb.val = `${sb.val}${_p$15}`;
      const _p$16 = _M0MPC13int3Int18to__string_2einner(pl.z_order, 10);
      sb.val = `${sb.val}${_p$16}`;
      const _p$17 = ",\"grow\":";
      sb.val = `${sb.val}${_p$17}`;
      const _p$18 = String(_M0MP39hoskinson9jenevelle12v5__parallax8Rational10to__double(pl.grow_exact));
      sb.val = `${sb.val}${_p$18}`;
      const _p$19 = ",\"grow_2dp\":\"";
      sb.val = `${sb.val}${_p$19}`;
      const _p$20 = _M0FP39hoskinson9jenevelle12v5__parallax19display__round__2dp(pl.grow_exact);
      sb.val = `${sb.val}${_p$20}`;
      const _p$21 = "\",\"pivot_x\":";
      sb.val = `${sb.val}${_p$21}`;
      const _p$22 = String(_M0MP39hoskinson9jenevelle12v5__parallax8Rational10to__double(pl.pivot_x));
      sb.val = `${sb.val}${_p$22}`;
      const _p$23 = ",\"screen_offset_x\":";
      sb.val = `${sb.val}${_p$23}`;
      const _p$24 = String(_M0MP39hoskinson9jenevelle12v5__parallax8Rational10to__double(pl.screen_offset_x));
      sb.val = `${sb.val}${_p$24}`;
      const _p$25 = ",\"backing_offset_x\":";
      sb.val = `${sb.val}${_p$25}`;
      const _p$26 = String(pl.backing_offset_x);
      sb.val = `${sb.val}${_p$26}`;
      const _p$27 = ",\"vis_left_x\":";
      sb.val = `${sb.val}${_p$27}`;
      const _p$28 = String(_M0MP39hoskinson9jenevelle12v5__parallax8Rational10to__double(pl.visible_left_x));
      sb.val = `${sb.val}${_p$28}`;
      const _p$29 = ",\"vis_right_x\":";
      sb.val = `${sb.val}${_p$29}`;
      const _p$30 = String(_M0MP39hoskinson9jenevelle12v5__parallax8Rational10to__double(pl.visible_right_x));
      sb.val = `${sb.val}${_p$30}`;
      const _p$31 = ",\"phase_x_r\":";
      sb.val = `${sb.val}${_p$31}`;
      const _p$32 = String(_M0MP39hoskinson9jenevelle12v5__parallax8Rational10to__double(pl.phase_x_r));
      sb.val = `${sb.val}${_p$32}`;
      const _p$33 = "}";
      sb.val = `${sb.val}${_p$33}`;
      pi = pi + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const _p$11 = "],\"draws\":[";
  sb.val = `${sb.val}${_p$11}`;
  let di = 0;
  while (true) {
    if (di < plan.draws.len) {
      const _bind$3 = plan.draws;
      const _bind$4 = di;
      if (_bind$4 < 0 || _bind$4 >= _bind$3.len) {
        $panic();
      }
      const d = _bind$3.buf[_bind$4];
      if (di > 0) {
        const _p$12 = ",";
        sb.val = `${sb.val}${_p$12}`;
      }
      const rf = (d.repeat_x ? 1 : 0) | (d.repeat_y ? 2 : 0);
      const _p$12 = "{\"layer_id\":\"";
      sb.val = `${sb.val}${_p$12}`;
      const _p$13 = d.layer_id;
      sb.val = `${sb.val}${_p$13}`;
      const _p$14 = "\",\"local_x\":";
      sb.val = `${sb.val}${_p$14}`;
      const _p$15 = String(d.viewport_local_x);
      sb.val = `${sb.val}${_p$15}`;
      const _p$16 = ",\"local_y\":";
      sb.val = `${sb.val}${_p$16}`;
      const _p$17 = String(d.viewport_local_y);
      sb.val = `${sb.val}${_p$17}`;
      const _p$18 = ",\"draw_w\":";
      sb.val = `${sb.val}${_p$18}`;
      const _p$19 = String(d.draw_width);
      sb.val = `${sb.val}${_p$19}`;
      const _p$20 = ",\"draw_h\":";
      sb.val = `${sb.val}${_p$20}`;
      const _p$21 = String(d.draw_height);
      sb.val = `${sb.val}${_p$21}`;
      const _p$22 = ",\"uv_off_x\":";
      sb.val = `${sb.val}${_p$22}`;
      const _p$23 = String(d.uv_offset_x);
      sb.val = `${sb.val}${_p$23}`;
      const _p$24 = ",\"uv_off_y\":";
      sb.val = `${sb.val}${_p$24}`;
      const _p$25 = String(d.uv_offset_y);
      sb.val = `${sb.val}${_p$25}`;
      const _p$26 = ",\"uv_scale_x\":";
      sb.val = `${sb.val}${_p$26}`;
      const _p$27 = String(d.uv_scale_x);
      sb.val = `${sb.val}${_p$27}`;
      const _p$28 = ",\"uv_scale_y\":";
      sb.val = `${sb.val}${_p$28}`;
      const _p$29 = String(d.uv_scale_y);
      sb.val = `${sb.val}${_p$29}`;
      const _p$30 = ",\"repeat_flags\":";
      sb.val = `${sb.val}${_p$30}`;
      const _p$31 = _M0MPC13int3Int18to__string_2einner(rf, 10);
      sb.val = `${sb.val}${_p$31}`;
      const _p$32 = ",\"haze_mode\":";
      sb.val = `${sb.val}${_p$32}`;
      const _p$33 = _M0MPC13int3Int18to__string_2einner(_M0MP39hoskinson9jenevelle12v5__parallax11HazeRowMode4code(d.haze_mode), 10);
      sb.val = `${sb.val}${_p$33}`;
      const _p$34 = ",\"haze_amount\":";
      sb.val = `${sb.val}${_p$34}`;
      const _p$35 = String(d.haze_amount);
      sb.val = `${sb.val}${_p$35}`;
      const _p$36 = ",\"haze_mist\":";
      sb.val = `${sb.val}${_p$36}`;
      const _p$37 = String(d.haze_mist);
      sb.val = `${sb.val}${_p$37}`;
      const _p$38 = ",\"haze_strength\":";
      sb.val = `${sb.val}${_p$38}`;
      const _p$39 = String(d.haze_strength);
      sb.val = `${sb.val}${_p$39}`;
      const _p$40 = ",\"art_top\":";
      sb.val = `${sb.val}${_p$40}`;
      const _p$41 = _M0MPC13int3Int18to__string_2einner(d.art_top, 10);
      sb.val = `${sb.val}${_p$41}`;
      const _p$42 = ",\"art_bottom\":";
      sb.val = `${sb.val}${_p$42}`;
      const _p$43 = _M0MPC13int3Int18to__string_2einner(d.art_bottom, 10);
      sb.val = `${sb.val}${_p$43}`;
      const _p$44 = ",\"art_height\":";
      sb.val = `${sb.val}${_p$44}`;
      const _p$45 = _M0MPC13int3Int18to__string_2einner(d.art_height, 10);
      sb.val = `${sb.val}${_p$45}`;
      const _p$46 = ",\"atlas_offset_y\":";
      sb.val = `${sb.val}${_p$46}`;
      const _p$47 = _M0MPC13int3Int18to__string_2einner(d.atlas_offset_y, 10);
      sb.val = `${sb.val}${_p$47}`;
      const _p$48 = ",\"atlas_tex_height\":";
      sb.val = `${sb.val}${_p$48}`;
      const _p$49 = _M0MPC13int3Int18to__string_2einner(d.atlas_tex_height, 10);
      sb.val = `${sb.val}${_p$49}`;
      const _p$50 = ",\"ubo_len\":";
      sb.val = `${sb.val}${_p$50}`;
      const _p$51 = _M0MPC13int3Int18to__string_2einner(d.layer_ubo_bytes.length, 10);
      sb.val = `${sb.val}${_p$51}`;
      const _p$52 = ",\"ubo_floats\":[";
      sb.val = `${sb.val}${_p$52}`;
      const _p$53 = String(d.viewport_local_x);
      sb.val = `${sb.val}${_p$53}`;
      const _p$54 = ",";
      sb.val = `${sb.val}${_p$54}`;
      const _p$55 = String(d.viewport_local_y);
      sb.val = `${sb.val}${_p$55}`;
      const _p$56 = ",";
      sb.val = `${sb.val}${_p$56}`;
      const _p$57 = String(d.draw_width);
      sb.val = `${sb.val}${_p$57}`;
      const _p$58 = ",";
      sb.val = `${sb.val}${_p$58}`;
      const _p$59 = String(d.draw_height);
      sb.val = `${sb.val}${_p$59}`;
      const _p$60 = ",";
      sb.val = `${sb.val}${_p$60}`;
      const _p$61 = String(d.uv_offset_x);
      sb.val = `${sb.val}${_p$61}`;
      const _p$62 = ",";
      sb.val = `${sb.val}${_p$62}`;
      const _p$63 = String(d.uv_offset_y);
      sb.val = `${sb.val}${_p$63}`;
      const _p$64 = ",";
      sb.val = `${sb.val}${_p$64}`;
      const _p$65 = String(d.uv_scale_x);
      sb.val = `${sb.val}${_p$65}`;
      const _p$66 = ",";
      sb.val = `${sb.val}${_p$66}`;
      const _p$67 = String(d.uv_scale_y);
      sb.val = `${sb.val}${_p$67}`;
      const _p$68 = ",";
      sb.val = `${sb.val}${_p$68}`;
      const _p$69 = String(d.haze_amount);
      sb.val = `${sb.val}${_p$69}`;
      const _p$70 = ",";
      sb.val = `${sb.val}${_p$70}`;
      const _p$71 = String(d.haze_mist);
      sb.val = `${sb.val}${_p$71}`;
      const _p$72 = ",";
      sb.val = `${sb.val}${_p$72}`;
      const _p$73 = String(d.haze_strength);
      sb.val = `${sb.val}${_p$73}`;
      const _p$74 = ",";
      sb.val = `${sb.val}${_p$74}`;
      const _p$75 = _M0MPC13int3Int18to__string_2einner(_M0MP39hoskinson9jenevelle12v5__parallax11HazeRowMode4code(d.haze_mode), 10);
      sb.val = `${sb.val}${_p$75}`;
      const _p$76 = ",";
      sb.val = `${sb.val}${_p$76}`;
      const _p$77 = _M0MPC13int3Int18to__string_2einner(d.art_top, 10);
      sb.val = `${sb.val}${_p$77}`;
      const _p$78 = ",";
      sb.val = `${sb.val}${_p$78}`;
      const _p$79 = _M0MPC13int3Int18to__string_2einner(d.art_bottom, 10);
      sb.val = `${sb.val}${_p$79}`;
      const _p$80 = ",";
      sb.val = `${sb.val}${_p$80}`;
      const _p$81 = _M0MPC13int3Int18to__string_2einner(d.art_height, 10);
      sb.val = `${sb.val}${_p$81}`;
      const _p$82 = ",";
      sb.val = `${sb.val}${_p$82}`;
      const _p$83 = _M0MPC13int3Int18to__string_2einner(rf, 10);
      sb.val = `${sb.val}${_p$83}`;
      const _p$84 = "]}";
      sb.val = `${sb.val}${_p$84}`;
      di = di + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const _p$12 = "]}";
  sb.val = `${sb.val}${_p$12}`;
  return sb.val;
}
function _M0FP49hoskinson9jenevelle12v5__parallax10js__export25parallax__session__create(include_atlas) {
  const profile = _M0MP39hoskinson9jenevelle12v5__parallax23ParallaxViewportProfile7defaultN6recordS1734;
  const _bind$2 = _M0MP39hoskinson9jenevelle12v5__parallax15ParallaxPlanner3new(profile, _M0FP49hoskinson9jenevelle12v5__parallax10js__export27make__bridge__scene__layers(include_atlas));
  if (_bind$2.$tag === 0) {
    return -1;
  } else {
    const _Ok = _bind$2;
    const _planner = _Ok._0;
    const sid = _M0FP49hoskinson9jenevelle12v5__parallax10js__export17next__session__id.val;
    _M0FP49hoskinson9jenevelle12v5__parallax10js__export17next__session__id.val = sid + 1 | 0;
    _M0MPB3Map3setGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(_M0FP49hoskinson9jenevelle12v5__parallax10js__export16active__sessions, sid, _planner);
    return sid;
  }
}
function _M0FP49hoskinson9jenevelle12v5__parallax10js__export25parallax__session__commit(session_id, tree_hex, cam_cx_str, cam_cy_str, zoom_str, haze_strength, view_w, view_h, viewport_snap_id, ticket, gen) {
  const _bind$2 = _M0MPB3Map3getGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(_M0FP49hoskinson9jenevelle12v5__parallax10js__export16active__sessions, session_id);
  let planner;
  if (_bind$2 === undefined) {
    return "{\"ok\":false,\"error\":\"UNKNOWN_SESSION\"}";
  } else {
    const _Some = _bind$2;
    planner = _Some;
  }
  const _bind$3 = _M0MP39hoskinson9jenevelle12v5__parallax8Rational21from__decimal__string(cam_cx_str);
  let cx;
  if (_bind$3.$tag === 1) {
    const _Ok = _bind$3;
    cx = _Ok._0;
  } else {
    const _Err = _bind$3;
    const _e = _Err._0;
    return `{\"ok\":false,\"error\":\"${_M0MP39hoskinson9jenevelle12v5__parallax13ParallaxError4code(_e)}\"}`;
  }
  const _bind$4 = _M0MP39hoskinson9jenevelle12v5__parallax8Rational21from__decimal__string(cam_cy_str);
  let cy;
  if (_bind$4.$tag === 1) {
    const _Ok = _bind$4;
    cy = _Ok._0;
  } else {
    const _Err = _bind$4;
    const _e = _Err._0;
    return `{\"ok\":false,\"error\":\"${_M0MP39hoskinson9jenevelle12v5__parallax13ParallaxError4code(_e)}\"}`;
  }
  const _bind$5 = _M0MP39hoskinson9jenevelle12v5__parallax8Rational21from__decimal__string(zoom_str);
  let zm;
  if (_bind$5.$tag === 1) {
    const _Ok = _bind$5;
    zm = _Ok._0;
  } else {
    const _Err = _bind$5;
    const _e = _Err._0;
    return `{\"ok\":false,\"error\":\"${_M0MP39hoskinson9jenevelle12v5__parallax13ParallaxError4code(_e)}\"}`;
  }
  const _bind$6 = _M0FP39hoskinson9jenevelle6canvas27compute__viewport__snapshot(view_w, view_h, 1, viewport_snap_id);
  let vp;
  if (_bind$6.$tag === 1) {
    const _Ok = _bind$6;
    vp = _Ok._0;
  } else {
    return "{\"ok\":false,\"error\":\"INVALID_VIEWPORT\"}";
  }
  const snap = new _M0TP39hoskinson9jenevelle12v5__parallax22ParallaxCameraSnapshot(new _M0TP39hoskinson9jenevelle10v5__render10FrameInput(tree_hex, _M0FP49hoskinson9jenevelle12v5__parallax10js__export16bridge__sha__hex, _M0FP49hoskinson9jenevelle12v5__parallax10js__export16bridge__sha__hex, "parallax-live", _M0FP49hoskinson9jenevelle12v5__parallax10js__export25parallax__session__commitN6recordS2759, ticket, gen, _M0FP49hoskinson9jenevelle12v5__parallax10js__export16bridge__sha__hex), vp, cx, cy, zm, new _M0DTPC16option6OptionGdE4Some(haze_strength));
  const _bind$7 = _M0MP39hoskinson9jenevelle12v5__parallax15ParallaxPlanner13commit__frame(planner, snap, _M0FP49hoskinson9jenevelle12v5__parallax10js__export22make__bridge__sky__lut(view_h));
  if (_bind$7.$tag === 0) {
    const _Err = _bind$7;
    const _e = _Err._0;
    return `{\"ok\":false,\"error\":\"${_M0MP39hoskinson9jenevelle12v5__parallax13ParallaxError4code(_e)}\"}`;
  } else {
    const _Ok = _bind$7;
    const _plan = _Ok._0;
    return _M0FP49hoskinson9jenevelle12v5__parallax10js__export21serialize__plan__json(planner, _plan);
  }
}
function _M0FP49hoskinson9jenevelle12v5__parallax10js__export43parallax__session__admit__verified__receipt(session_id, receipt_path, receipt_body_utf8, claimed_receipt_sha256, receipt_tree_hex, obs_gen, adapter_present, is_fallback_code, known_sw, native_submit_verified, host_graphics_corroborated, webgl2_live, static_cp, req_hw, observed_verdict, claimed_verdict) {
  const _bind$2 = _M0MPB3Map3getGiRP39hoskinson9jenevelle12v5__parallax15ParallaxPlannerE(_M0FP49hoskinson9jenevelle12v5__parallax10js__export16active__sessions, session_id);
  let planner;
  if (_bind$2 === undefined) {
    return "{\"ok\":false,\"error\":\"UNKNOWN_SESSION\"}";
  } else {
    const _Some = _bind$2;
    planner = _Some;
  }
  const _bind$3 = planner.active_plan;
  let plan;
  if (_bind$3 === undefined) {
    return "{\"ok\":false,\"error\":\"NO_ACTIVE_PLAN\"}";
  } else {
    const _Some = _bind$3;
    plan = _Some;
  }
  const fb = is_fallback_code === 1 ? _M0FP49hoskinson9jenevelle12v5__parallax10js__export43parallax__session__admit__verified__receiptN6constrS2798 : is_fallback_code === 0 ? _M0FP49hoskinson9jenevelle12v5__parallax10js__export43parallax__session__admit__verified__receiptN6constrS2799 : -1;
  const obs = new _M0TP39hoskinson9jenevelle10v5__render26HardwareAdapterObservation(adapter_present, fb, known_sw ? "google" : adapter_present ? "gpu" : "", known_sw ? "swiftshader" : adapter_present ? "hw" : "", known_sw ? "swiftshader" : "", known_sw ? "SwiftShader" : "", native_submit_verified, host_graphics_corroborated, known_sw, webgl2_live, static_cp);
  const _bind$4 = _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parse(observed_verdict);
  let obs_v;
  if (_bind$4 === undefined) {
    return "{\"ok\":false,\"error\":\"INVALID_OBSERVED_VERDICT\"}";
  } else {
    const _Some = _bind$4;
    obs_v = _Some;
  }
  const _bind$5 = _M0MP39hoskinson9jenevelle10v5__render15EvidenceVerdict5parse(claimed_verdict);
  let clm_v;
  if (_bind$5 === undefined) {
    return "{\"ok\":false,\"error\":\"INVALID_CLAIMED_VERDICT\"}";
  } else {
    const _Some = _bind$5;
    clm_v = _Some;
  }
  const req = new _M0TP39hoskinson9jenevelle10v5__render24ReceiptAttachmentRequest("SWBP-045", plan.snapshot.frame.tree, receipt_tree_hex, 2, 2, obs_v, clm_v, 0, 0, receipt_path, claimed_receipt_sha256);
  const _bind$6 = _M0FP39hoskinson9jenevelle12v5__parallax35admit__verified__parallax__evidence(plan, obs_gen, obs, req_hw, receipt_body_utf8, receipt_path, "SWBP-045", req);
  if (_bind$6.$tag === 1) {
    const _Ok = _bind$6;
    const _x = _Ok._0;
    const _cls = _x._0;
    const _admitted = _x._1;
    return `{\"ok\":true,\"classification\":\"${_M0MP39hoskinson9jenevelle10v5__render21BackendExecutionClass5label(_cls)}\",\"rehashed_sha256\":\"${_admitted.receipt_sha256}\"}`;
  } else {
    const _Err = _bind$6;
    const _e = _Err._0;
    return `{\"ok\":false,\"error\":\"${_M0MP39hoskinson9jenevelle12v5__parallax13ParallaxError4code(_e)}\"}`;
  }
}
function _M0FP49hoskinson9jenevelle12v5__parallax10js__export26parallax__eval__haze__json(src_r, src_g, src_b, src_a, src_a_u8, art_row, screen_row, sky_r, sky_g, sky_b, amount, mist, strength, art_top, art_bottom, art_height, mode_code, bypass) {
  const _bind$2 = _M0FP39hoskinson9jenevelle12v5__parallax28build__sky__row__lut__linear("single", 1, 1, new _M0TPB5ArrayGRP39hoskinson9jenevelle10v5__postfx10LinearRgbaE([_M0MP39hoskinson9jenevelle10v5__postfx10LinearRgba3new(sky_r, sky_g, sky_b, 1)], 1));
  let lut;
  if (_bind$2.$tag === 1) {
    const _Ok = _bind$2;
    lut = _Ok._0;
  } else {
    const _Err = _bind$2;
    const _e = _Err._0;
    return `{\"ok\":false,\"error\":\"${_M0MP39hoskinson9jenevelle12v5__parallax13ParallaxError4code(_e)}\"}`;
  }
  const mode = mode_code === 2 ? 2 : mode_code === 1 ? 1 : 0;
  const cfg = new _M0TP39hoskinson9jenevelle12v5__parallax15LayerHazeConfig(mode, amount, mist, strength, art_top, art_bottom, art_height, 0, art_height, true);
  const _bind$3 = _M0FP39hoskinson9jenevelle12v5__parallax18apply__haze__pixel("eval", _M0MP39hoskinson9jenevelle10v5__postfx10LinearRgba3new(src_r, src_g, src_b, src_a), src_a_u8, art_row, screen_row, lut, cfg, bypass);
  if (_bind$3.$tag === 0) {
    const _Err = _bind$3;
    const _e = _Err._0;
    return `{\"ok\":false,\"error\":\"${_M0MP39hoskinson9jenevelle12v5__parallax13ParallaxError4code(_e)}\"}`;
  } else {
    const _Ok = _bind$3;
    const _x = _Ok._0;
    const _px = _x._0;
    const _a_u8 = _x._1;
    const sr = _M0FP39hoskinson9jenevelle10v5__postfx16quantize__unorm8(_M0FP39hoskinson9jenevelle10v5__postfx25linear__to__srgb__channel(_px.r));
    const sg = _M0FP39hoskinson9jenevelle10v5__postfx16quantize__unorm8(_M0FP39hoskinson9jenevelle10v5__postfx25linear__to__srgb__channel(_px.g));
    const sb = _M0FP39hoskinson9jenevelle10v5__postfx16quantize__unorm8(_M0FP39hoskinson9jenevelle10v5__postfx25linear__to__srgb__channel(_px.b));
    return `{\"ok\":true,\"r\":${String(_px.r)},\"g\":${String(_px.g)},\"b\":${String(_px.b)},\"a\":${String(_px.a)},\"a_u8\":${_M0MPC13int3Int18to__string_2einner(_a_u8, 10)},\"srgb_r\":${_M0MPC13int3Int18to__string_2einner(sr, 10)},\"srgb_g\":${_M0MPC13int3Int18to__string_2einner(sg, 10)},\"srgb_b\":${_M0MPC13int3Int18to__string_2einner(sb, 10)}}`;
  }
}
export { _M0FP49hoskinson9jenevelle12v5__parallax10js__export21parallax__abi__sha256 as parallax_abi_sha256, _M0FP49hoskinson9jenevelle12v5__parallax10js__export22parallax__wgsl__vertex as parallax_wgsl_vertex, _M0FP49hoskinson9jenevelle12v5__parallax10js__export24parallax__wgsl__fragment as parallax_wgsl_fragment, _M0FP49hoskinson9jenevelle12v5__parallax10js__export31parallax__wgsl__display__vertex as parallax_wgsl_display_vertex, _M0FP49hoskinson9jenevelle12v5__parallax10js__export33parallax__wgsl__display__fragment as parallax_wgsl_display_fragment, _M0FP49hoskinson9jenevelle12v5__parallax10js__export22parallax__glsl__vertex as parallax_glsl_vertex, _M0FP49hoskinson9jenevelle12v5__parallax10js__export24parallax__glsl__fragment as parallax_glsl_fragment, _M0FP49hoskinson9jenevelle12v5__parallax10js__export31parallax__glsl__display__vertex as parallax_glsl_display_vertex, _M0FP49hoskinson9jenevelle12v5__parallax10js__export33parallax__glsl__display__fragment as parallax_glsl_display_fragment, _M0FP49hoskinson9jenevelle12v5__parallax10js__export25parallax__session__create as parallax_session_create, _M0FP49hoskinson9jenevelle12v5__parallax10js__export25parallax__session__commit as parallax_session_commit, _M0FP49hoskinson9jenevelle12v5__parallax10js__export43parallax__session__admit__verified__receipt as parallax_session_admit_verified_receipt, _M0FP49hoskinson9jenevelle12v5__parallax10js__export26parallax__eval__haze__json as parallax_eval_haze_json }
